# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). headless.

# ---------------------------------------------------------------------------------------------------- modes and headless runs

mode_of() {  # interactive (default: a Claude Code session with the tick cron) | headless (flarmony dispatch) | off
  local m=interactive
  [ -f "$STATE/mode/$1" ] && line1_v m "$STATE/mode/$1"   # no head (3.0.109: the app's read asks it for each project)
  case "$m" in interactive|headless|off) ;; *) m=interactive ;; esac
  echo "$m"
}

cmd_mode() {
  local p="${1:-}" m="${2:-}" old
  need_proj "$p"
  if [ -z "$m" ]; then mode_of "$p"; return 0; fi
  case "$m" in interactive|headless|off) ;; *) die "usage: flarmony mode <project> [interactive|headless|off]" ;; esac
  old="$(mode_of "$p")"
  mkdir -p "$STATE/mode" && echo "$m" > "$STATE/mode/$p"
  rm -f "$(runs_dir "$p")/fails"
  [ "$old" != "$m" ] && log_ev MODE "project=$p mode=$m from=$old"
  echo "mode $p $m"
}

runs_dir() { echo "$STATE/runs/$1"; }

run_active() {  # a headless run of $1 is going (its wrapper writes runs/<p>/current; it is removed when the run ends)
  local f pid
  f="$(runs_dir "$1")/current"
  [ -f "$f" ] || return 1
  pid="$(kv_get "$f" pid)"
  if is_num "$pid"; then
    # in a mounted view (cloud reviewer) the Mac's processes are not visible: the file is the truth
    [ -n "${FLARMONY_MOUNT_ROOT:-}" ] && return 0
    kill -0 "$pid" 2>/dev/null && return 0
    # claude is gone but its wrapper is still recording the end (_run-ended): not over yet (2.6.0, a race on the Mac)
    local wp; wp="$(kv_get "$f" wpid)"
    is_num "$wp" && kill -0 "$wp" 2>/dev/null && return 0
    return 1
  fi
  [ "$(age "$f")" -lt 120 ]  # "starting": the wrapper has not written its pid yet
}

claude_bin() {
  local c
  if [ -n "${FLARMONY_CLAUDE:-}" ]; then echo "$FLARMONY_CLAUDE"; return 0; fi
  if [ -f "$STATE/claude_bin" ]; then c="$(head -n 1 "$STATE/claude_bin")"; [ -x "$c" ] && { echo "$c"; return 0; }; fi
  c="$(command -v claude 2>/dev/null)"
  [ -n "$c" ] && { echo "$c"; return 0; }
  while IFS= read -r c; do
    [ -x "$c" ] && { echo "$c"; return 0; }
  done <<EOF_CB
$(plat_claude_paths)
EOF_CB
  return 1
}

gen_uuid() {  # a random (version 4) UUID in lower case
  local h
  if command -v uuidgen > /dev/null 2>&1; then uuidgen | tr 'A-F' 'a-f'; return 0; fi
  h="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
  printf '%s-%s-4%s-%x%s-%s\n' "${h:0:8}" "${h:8:4}" "${h:13:3}" $(( 8 + 0x${h:16:1} % 4 )) "${h:17:3}" "${h:20:12}"
}

claude_flags() {  # claude_flags <claude binary>: which flags it takes (looked up once per binary and version)
  local cb="$1" f="$STATE/claude_flags" key h
  key="$(printf '%s %s' "$cb" "$(mtime "$cb")" | tr '=' '_')"
  if [ "$(kv_get "$f" key 2>/dev/null)" != "$key" ] || [ -z "$(kv_get "$f" settings 2>/dev/null)" ] || [ -z "$(kv_get "$f" auth 2>/dev/null)" ] \
    || [ -z "$(kv_get "$f" notools 2>/dev/null)" ]; then
    mkdir -p "$STATE"; h="$("$cb" --help 2>/dev/null)"
    if printf '%s\n' "$h" | grep -q -- '--session-id'; then kv_set "$f" sid 1; else kv_set "$f" sid 0; fi
    if printf '%s\n' "$h" | grep -q -- '--settings'; then kv_set "$f" settings 1; else kv_set "$f" settings 0; fi
    if printf '%s\n' "$h" | grep -q -E '^  auth  '; then kv_set "$f" auth 1; else kv_set "$f" auth 0; fi   # W1
    # a run with no tool at all (M2, the Claude auditor): --tools "", no MCP server, no skill
    if printf '%s\n' "$h" | grep -q -E '(^|[[:space:],])--tools([[:space:],=<]|$)' && printf '%s\n' "$h" | grep -q -- '--strict-mcp-config' \
      && printf '%s\n' "$h" | grep -q -- '--disable-slash-commands'; then kv_set "$f" notools 1; else kv_set "$f" notools 0; fi
    kv_set "$f" key "$key"
  fi
}
claude_has_sid() { claude_flags "$1"; [ "$(kv_get "$STATE/claude_flags" sid)" = 1 ]; }            # --session-id
claude_has_settings() { claude_flags "$1"; [ "$(kv_get "$STATE/claude_flags" settings)" = 1 ]; }  # --settings
claude_has_auth() { claude_flags "$1"; [ "$(kv_get "$STATE/claude_flags" auth)" = 1 ]; }  # claude auth status (W1)
claude_has_notools() { claude_flags "$1"; [ "$(kv_get "$STATE/claude_flags" notools)" = 1 ]; }  # --tools "" (M2)

# A headless run gets its own session id (claude --session-id): its transcript is then
# <claude dir>/projects/<folder>/<id>.jsonl, so its task's cost is read from that session alone, start-up included,
# and never mixed with another session working in the same 10 minutes (the owner's, or a subagent's of another task).
launch_run() {  # launch_run <project>: start the project's agent (claude -p, or codex exec) on its next prompt, in the background
  local p="$1" dir runs ts log cb shell sid="" kind
  dir="$CONF_DIR/rollout/$p"; runs="$(runs_dir "$p")"
  project_files "$p" > /dev/null || { echo "cannot write $dir"; return 1; }
  kind="$(agent_of "$p")"
  if [ "$kind" = codex ]; then launch_codex "$p"; return $?; fi
  if [ "$kind" = agy ]; then launch_agy "$p"; return $?; fi
  if ! cb="$(claude_bin)"; then
    log_ev RUN-FAILED "project=$p reason=claude-not-found"
    echo "claude not found (install it, or run: flarmony launchd install from a terminal where claude works)"
    return 1
  fi
  mkdir -p "$runs"
  ts="$(date -u +%Y%m%dT%H%M%SZ)"; log="$runs/$ts.log"
  render_prompt "$p" "$dir/headless_prompt.txt" > "$runs/$ts.prompt"
  # a sandboxed run is told how to ask for what the sandbox keeps from it (3.0.22, lib/86-permissions.sh)
  sandbox_on "$p" && sandbox_note "$p" >> "$runs/$ts.prompt"
  shell="$(plat_run_shell)"
  local args mdl
  args="$(head -n 1 "$dir/headless_args.txt" 2>/dev/null)"; mdl="$(proj_exec_model "$p" claude)"
  if [ -n "$mdl" ]; then   # the owner's model for the project's tasks (3.0.133): before the prompt's and the flags' own
    args="$(printf '%s' "$args" | sed -E 's/(^| +)--model[ =]+[^ ]+//g; s/^ +//')"
  else
    mdl="$(prompt_model "$(prompt_file "$p")")"
    case " $args " in *" --model "*) mdl="" ;; esac
  fi
  [ -n "$mdl" ] && args="$args --model $mdl"
  case " $args " in
    *" --session-id "*|*" --resume "*|*" -r "*|*" --continue "*|*" -c "*|*" --no-session-persistence "*) ;;
    *) claude_has_sid "$cb" && sid="$(gen_uuid)" && [ -n "$sid" ] && args="$args --session-id $sid" ;;
  esac
  # the guard (architecture §5): Flarmony's own settings file with the PreToolUse hook, never the project's or ~/.claude
  # An unattended run starts only with it (3.0.52: a claude without --settings, or a settings file that
  # could not be written, started the run with no guard): RUN-FAILED, the task waits for the next dispatch
  local gs=""
  if [ "$GUARD" = on ]; then
    if ! claude_has_settings "$cb"; then
      log_ev RUN-FAILED "project=$p reason=guard-unsupported"; echo "not started: this claude has no --settings, so no guard"; return 1
    fi
    case " $args " in
      *" --settings "*)   # the project's own settings in headless_args.txt would leave the guard out: not started
        # (3.0.53: it only had doctor's warning)
        log_ev RUN-FAILED "project=$p reason=own-settings"; echo "not started: rollout/$p/headless_args.txt has --settings, which would leave the guard out"; return 1 ;;
      *) gs="$(guard_settings "$p" "$(prompt_file "$p")")" || gs=""
         [ -n "$gs" ] && [ -f "$gs" ] || { log_ev RUN-FAILED "project=$p reason=guard-setup"; echo "not started: the guard's settings could not be written"; return 1; }
         args="$args --settings $gs" ;;
    esac
  fi
  printf 'pid=starting\nts=%s\nstarted=%s\nlog=%s\nsid=%s\n' "$ts" "$(now)" "$log" "$sid" > "$runs/current"
  if halted; then rm -f "$runs/current"; echo "not started: everything is stopped"; return 1; fi   # halt came meanwhile (3.0.140)
  # The run goes through the user's login shell so PATH (flutter, npx, docker, supabase) is the one a terminal has;
  # the wrapper records the pid, waits, and reports the exit status to `flarmony _run-ended`.
  # shellcheck disable=SC2016,SC2094  # the inner scripts expand their own variables; the log path is only written
  FL_P="$p" FL_PATH="$(proj_path "$p")" FL_BIN="$cb" FL_ARGS="$args" \
  FL_PROMPT_FILE="$runs/$ts.prompt" FL_RUNS="$runs" FL_TS="$ts" FL_SELF="$SELF" FL_SHELL="$shell" FL_ZSH="$(plat_zsh)" \
  FL_LOG="$log" FL_SID="$sid" nohup /bin/bash -c '
    cd "$FL_PATH" || { "$FL_SELF" _run-ended "$FL_P" "$FL_TS" 66; exit 66; }
    if [ "$FL_SHELL" = zsh ]; then
      "$FL_ZSH" -lic '\''cd "$FL_PATH" && exec "$FL_BIN" -p "$(cat "$FL_PROMPT_FILE")" ${=FL_ARGS}'\'' &
    else
      # shellcheck disable=SC2086
      "$FL_BIN" -p "$(cat "$FL_PROMPT_FILE")" $FL_ARGS &
    fi
    cpid=$!
    printf "pid=%s\nwpid=%s\nts=%s\nstarted=%s\nlog=%s\nsid=%s\n" "$cpid" "$$" "$FL_TS" "$(date -u +%s)" "$FL_LOG" "$FL_SID" > "$FL_RUNS/current"
    # the machine does not go to sleep while the run goes (a closed lid still does): lib/04-platform.sh
    "$FL_SELF" _awake "$cpid" > /dev/null 2>&1 &
    wait "$cpid"; rc=$?
    "$FL_SELF" _run-ended "$FL_P" "$FL_TS" "$rc"
  ' > "$log" 2>&1 < /dev/null &
  log_ev RUN-START "project=$p run=$ts${mdl:+ model=$mdl}${sid:+ session=$sid}${gs:+ guard=on}$( [ -n "$gs" ] && sandbox_on "$p" && echo " sandbox=on")"
  echo "LAUNCHED $p run=$ts log=$log"
}

# ---- Claude's usage limit (5-hour or weekly): the account is out of usage, every run would fail until it resets.
# A run whose log ends with Claude's limit message sets a hold for all headless runs until the reset time in the
# message (local time); the run does not count as a failure. `dispatch --now` or `limit clear` lifts it.
usage_hold_file() { printf '%s/usage_hold' "$STATE"; }
usage_held() {
  local u tn
  kv_get_v u "$STATE/usage_hold" until; now_v tn   # usage_hold_file, no subshell (3.0.109)
  is_num "$u" && [ "$tn" -lt "$u" ]
}
# each motor its own hold (3.0.86): Codex's limit stops Codex's runs, never Claude's (before: one hold for all, and
# Codex's "You've hit your usage limit" stopped every project). Claude's is usage_hold, as it always was.
motor_hold_file() { case "$1" in claude|"") usage_hold_file ;; *) printf '%s/usage_hold.%s' "$STATE" "$1" ;; esac; }
motor_held() {  # motor_held <motor>
  local u tn f
  case "$1" in claude|"") f="$STATE/usage_hold" ;; *) f="$STATE/usage_hold.$1" ;; esac   # motor_hold_file (3.0.109)
  kv_get_v u "$f" until; now_v tn
  is_num "$u" && [ "$tn" -lt "$u" ]
}
codex_reset_epoch() {  # codex_reset_epoch <message>: "try again in 2 hours 5 minutes", or "try again at Dec 31st, 2026 3:50 AM"
  # (this machine's time, "at 3:50 AM" on the same day; a field case of 30 Dec 2026, codex 0.180), as an epoch, else nothing
  local at
  at="$(printf '%s\n' "$1" | sed -nE 's/.*[Tt]ry again at (([A-Za-z]{3})[a-z]* ([0-9]{1,2})(st|nd|rd|th)?,? ([0-9]{4},? )?(at )?)?([0-9]{1,2}(:[0-9]{2})? ?[AaPp][Mm]).*/resets \2 \3 \7/p' | tail -n 1)"
  [ -z "$at" ] || { reset_epoch "$at"; return 0; }
  printf '%s\n' "$1" | awk -v now="$(now)" '
    { s = s " " tolower($0) }
    END {
      i = index(s, "try again in "); if (!i) exit
      n = split(substr(s, i + 13), w, /[^a-z0-9]+/); t = 0
      for (k = 1; k < n; k++) if (w[k] ~ /^[0-9]+$/) {
        u = w[k + 1]
        if (u ~ /^day/) t += w[k] * 86400; else if (u ~ /^h/) t += w[k] * 3600
        else if (u ~ /^min/) t += w[k] * 60; else if (u ~ /^s/) t += w[k]
      }
      if (t > 0) print now + t
    }'
}
limit_line() {  # limit_line <log>: Claude's or Codex's usage-limit message among the log's last lines, if there is one
  # (Codex writes "You’ve" with a typographic apostrophe: its limit was not seen until 3.0.139)
  tail -n "${LIMIT_TAIL:-60}" "$1" 2>/dev/null | sed "s/’/'/g" | grep -i -E \
    "you've hit your [a-z0-9 -]*limit|you've reached your [a-z0-9 -]*limit|[0-9]-hour limit reached|claude (ai )?usage limit reached|^usage limit reached|out of extra usage|^api error: rate limit reached" \
    | tail -n 1
}
limit_hold() {  # limit_hold <motor> <project, or -> <log>: when the log ends with the motor's usage-limit message, the motor is
  # held until the time it names (USAGE-LIMIT) and LIMIT_LINE is the message; else 1. A task's run, and since 3.0.139 an
  # audit and an appraisal: those failed until they gave up, and nothing said why
  local until
  LIMIT_LINE="$(limit_line "$3")"; [ -n "$LIMIT_LINE" ] || return 1
  if [ "$1" = codex ]; then until="$(codex_reset_epoch "$(tail -n "${LIMIT_TAIL:-60}" "$3" 2>/dev/null)")"; else until="$(reset_epoch "$LIMIT_LINE")"; fi
  if ! is_num "$until" || [ "$until" -gt $(( $(now) + 8 * 86400 )) ]; then until=$(( $(now) + USAGE_HOLD_MIN * 60 )); fi
  mkdir -p "$STATE"
  printf 'until=%s\nsince=%s\nproject=%s\nmessage=%s\n' "$until" "$(now)" "$2" \
    "$(printf '%s' "$LIMIT_LINE" | tr '|\r\n' '/  ' | cut_text 160)" > "$(motor_hold_file "$1")"
  if [ "$1" = codex ]; then log_ev USAGE-LIMIT "project=$2 until=$until motor=codex"; else log_ev USAGE-LIMIT "project=$2 until=$until"; fi
}
reset_epoch() {  # reset_epoch <message>: the reset time it names ("resets 3:45pm", "resets Mon 12:00am"); empty if none
  printf '%s\n' "$1" | awk -v now="$(now)" -v off="$TZ_OFFSET_SEC" '
    { s = s " " tolower($0) }
    END {
      # "resets Nov 19 at 4am": a month and a day before the time
      mo = 0; md = 0
      if (match(s, /resets? +(on +)?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]* +[0-9][0-9]?(,)?( at)? +[0-9]/)) {
        u = substr(s, RSTART, RLENGTH); sub(/^resets? +(on +)?/, "", u)
        mo = index("janfebmaraprmayjunjulaugsepoctnovdec", substr(u, 1, 3)); mo = (mo + 2) / 3
        sub(/^[a-z]+ +/, "", u); md = u + 0
        s = substr(s, 1, RSTART - 1) "resets " substr(s, RSTART + RLENGTH - 1)
      }
      if (!match(s, /resets?( at)? +((mon|tue|wed|thu|fri|sat|sun)[a-z]* +)?[0-9][0-9]?(:[0-9][0-9])? *(am|pm)?/)) exit
      t = substr(s, RSTART, RLENGTH); sub(/^resets? +(at +)?/, "", t)
      split("sun mon tue wed thu fri sat", D, " "); wd = -1
      for (i = 1; i <= 7; i++) if (index(t, D[i]) == 1) { wd = i - 1; sub(/^[a-z]+ +/, "", t) }
      ap = ""; if (t ~ /am$/) ap = "am"; if (t ~ /pm$/) ap = "pm"; sub(/ *(am|pm)$/, "", t)
      h = t + 0; mi = 0
      if (index(t, ":")) { split(t, hm, ":"); h = hm[1] + 0; mi = hm[2] + 0 }
      if (ap == "pm" && h < 12) h += 12
      if (ap == "am" && h == 12) h = 0
      if (h > 23 || mi > 59) exit
      loc = now + off; day0 = loc - (loc % 86400); cand = day0 + h * 3600 + mi * 60
      if (mo > 0 && md > 0) {
        # days from the civil date (UTC calendar, local midnight); this year, or next year if it has passed
        y = 1970 + int(day0 / 86400 / 365.2425) - 1
        for (k = 0; k < 3; k++) {
          yy = y + k; a = int((14 - mo) / 12); yb = yy + 4800 - a; mb = mo + 12 * a - 3
          jdn = md + int((153 * mb + 2) / 5) + 365 * yb + int(yb / 4) - int(yb / 100) + int(yb / 400) - 32045
          cand = (jdn - 2440588) * 86400 + h * 3600 + mi * 60
          if (cand > loc) break
        }
        printf "%d\n", cand - off + 120; exit
      }
      if (wd >= 0) { cwd = (int(day0 / 86400) + 4) % 7; cand += ((wd - cwd + 7) % 7) * 86400; if (cand <= loc) cand += 7 * 86400 }
      else if (cand <= loc) cand += 86400
      printf "%d\n", cand - off + 120
    }'
}
cmd_agents() {  # agents [status] | agents install: the subagents in <repo>/agents → ~/.claude/agents (all projects).
  # The owner's own (3.0.102, the owner 7 Dec 2026: "herkes kendi ajanlarını yüklesin"): the public tree has no agents/
  local sub="${1:-status}" src="$ROOT/agents" dst="${FLARMONY_AGENTS_DIR:-$HOME/.claude/agents}" f n ts
  if [ ! -d "$src" ]; then
    echo "Flarmony ships no subagents: put your own in ${dst} (Claude Code reads them there for every project)"; return 0
  fi
  case "$sub" in
    install)
      [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "run this on the Mac (not from a mounted view)"
      mkdir -p "$dst" || die "cannot create $dst"
      ts="$(date -u +%Y%m%dT%H%M%SZ)"
      for f in "$src"/*.md; do
        n="$(basename "$f")"; [ "$n" = README.md ] && continue
        if [ -f "$dst/$n" ] && ! cmp -s "$f" "$dst/$n"; then
          cp -p "$dst/$n" "$dst/$n.bak-$ts" && echo "BACKUP $n.bak-$ts"
        fi
        cmp -s "$f" "$dst/$n" 2>/dev/null && { echo "SAME $n"; continue; }
        cp "$f" "$dst/$n" && echo "INSTALLED $n"
      done
      log_ev AGENTS-INSTALLED "dir=$(clean "$dst")" ;;
    status)
      for f in "$src"/*.md; do
        n="$(basename "$f")"; [ "$n" = README.md ] && continue
        if [ ! -f "$dst/$n" ]; then echo "MISSING $n"
        elif cmp -s "$f" "$dst/$n"; then echo "OK $n"
        else echo "DIFFERENT $n"; fi
      done ;;
    *) die "usage: flarmony agents [status|install]" ;;
  esac
}

cmd_limit() {  # limit [clear]: the usage-limit hold
  case "${1:-}" in
    clear)
      [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "not from a mounted view"
      rm -f "$(usage_hold_file)" "$(motor_hold_file codex)"; log_ev USAGE-LIMIT-CLEARED ""; echo "CLEARED" ;;
    "")
      if usage_held; then echo "HELD|$(kv_get "$(usage_hold_file)" until)|$(kv_get "$(usage_hold_file)" message)"
      else echo "FREE"; fi ;;
    *) die "usage: flarmony limit [clear]" ;;
  esac
}

# ---- no network (3.0.5): a run whose log ends with Claude Code's "Can't reach the API server" (ENOTFOUND and the like)
# holds every headless run and local reviewer for NET_HOLD_MIN minutes: the network is the Mac's, not the project's.
# NET-DOWN is logged once per outage, NET-UP when a run gets through again. On 19 Nov 2026 an outage made qrdump start
# 33 runs in two hours, each failing after three minutes of retries (too slow for RUN-BACKOFF's two-minute rule).
net_hold_file() { printf '%s/net_hold' "$STATE"; }
net_held() {
  local u
  u="$(kv_get "$(net_hold_file)" until 2>/dev/null)"
  is_num "$u" && [ "$(now)" -lt "$u" ]
}
net_line() {  # net_line <log>: Claude Code's no-network message among the log's last lines, if there is one
  tail -n 60 "$1" 2>/dev/null | grep -i -E \
    "can't reach the api server|getaddrinfo|ENOTFOUND|EAI_AGAIN|ENETUNREACH|ECONNREFUSED|network is unreachable" | tail -n 1
}
net_seen() {  # net_seen <project> <exit status> <log>: a run ended; set, extend or lift the network hold
  local m s
  if [ "$2" != 0 ] && m="$(net_line "$3")" && [ -n "$m" ]; then
    s="$(kv_get "$(net_hold_file)" since 2>/dev/null)"
    if ! is_num "$s"; then s="$(now)"; log_ev NET-DOWN "project=$1"; fi
    mkdir -p "$STATE"
    printf 'until=%s\nsince=%s\nproject=%s\nmessage=%s\n' "$(( $(now) + NET_HOLD_MIN * 60 ))" "$s" "$1" \
      "$(printf '%s' "$m" | tr '|\r\n' '/  ' | cut_text 160)" > "$(net_hold_file)"
    return 0
  fi
  if [ -f "$(net_hold_file)" ]; then
    s="$(kv_get "$(net_hold_file)" since 2>/dev/null)"; is_num "$s" || s="$(now)"
    rm -f "$(net_hold_file)"; log_ev NET-UP "project=$1 after=$(( $(now) - s ))"
  fi
  return 1
}
run_fails() { local v; line1_v v "$STATE/runs/$1/fails"; is_num "$v" || v=0; echo "$v"; }   # runs_dir/fails, no program (3.0.109)

cmd_run_ended() {  # _run-ended <project> <run ts> <exit status> (called by the run wrapper)
  local p="${1:-}" ts="${2:-}" rc="${3:-}" runs f st task started="" took="" logf="" lim="" ag=claude tree0=""
  need_proj "$p"
  runs="$(runs_dir "$p")"; f="$EXECS/$p"
  if [ -f "$runs/current" ]; then
    logf="$(kv_get "$runs/current" log)"
    case "$(kv_get "$runs/current" agent 2>/dev/null)" in codex) ag=codex ;; agy) ag=agy ;; esac   # whose limit it is (3.0.86)
    tree0="$(kv_get "$runs/current" tree 2>/dev/null)"
    started="$(kv_get "$runs/current" started)"
    is_num "$started" && took=" took=$(( $(now) - started ))"
    rm -f "$runs/last"   # until the new one is written, neither current nor last: the run is not over (wait_run_end)
    mv "$runs/current" "$runs/last.tmp.$$" 2>/dev/null
  else
    : > "$runs/last.tmp.$$"
  fi
  kv_set "$runs/last.tmp.$$" rc "$rc"; kv_set "$runs/last.tmp.$$" ended "$(now)"; kv_set "$runs/last.tmp.$$" ts "$ts"
  [ -n "$logf" ] || logf="$runs/$ts.log"
  local fw=""; [ "$rc" != 0 ] && fw="$(fail_why "$logf")"   # why it stopped (W1)
  log_ev RUN-END "project=$p run=$ts rc=$rc$took${fw:+ why=$fw}"
  if [ "$ag" = agy ]; then
    agy_run_check "$p" "$ts" "$tree0"   # did its guard see the run's calls (M3)
    if [ "$fw" = not-logged-in ]; then agy_auth_set out; elif [ "$rc" = 0 ]; then agy_auth_set in; fi
  fi
  limit_hold "$ag" "$p" "$logf" && lim="$LIMIT_LINE"
  # agy's weekly limit (3.0.96): a failed run may have used it up; then its task goes back as for a limit
  [ -z "$lim" ] && [ "$ag" = agy ] && [ "$rc" != 0 ] && agy_quota_hold "$p" && lim="agy: no weekly limit left"
  st="$(kv_get "$f" state 2>/dev/null)"
  local TOTAL_BY_RUN=1   # what it did is counted here, once: not again by its unfinished task's end below (3.0.135)
  total_add "$p" task "$started" "$(now)" "$(kv_get "$runs/last.tmp.$$" sid 2> /dev/null)" "$logf" "$ag"
  local net=""; [ -z "$lim" ] && net_seen "$p" "$rc" "$logf" && net=1
  # a run that failed within 2 minutes without starting a task (bad flags, no login): count it, stop retrying at the max
  if [ -z "$lim" ] && [ -z "$net" ] && [ "$rc" != 0 ] && [ "$st" != working ] && is_num "$started" && [ $(( $(now) - started )) -lt 120 ] \
     && ! { is_num "$(kv_get "$f" since 2>/dev/null)" && [ "$(kv_get "$f" since)" -ge "$started" ]; }; then
    echo $(( $(run_fails "$p") + 1 )) > "$runs/fails"
    [ "$(run_fails "$p")" -ge "$RUN_FAILS_MAX" ] && log_ev RUN-BACKOFF "project=$p fails=$(run_fails "$p")"
  else
    rm -f "$runs/fails"
  fi
  if [ "$st" = working ]; then
    task="$(kv_get "$f" task)"
    if [ -n "$lim" ] && limit_requeue "$p" "$task"; then :
    else
      log_ev RUN-INCOMPLETE "project=$p run=$ts task=$task rc=$rc"
      cmd_task "done" "$p" "$task" --status incomplete > /dev/null
    fi
  fi
  mv "$runs/last.tmp.$$" "$runs/last"   # last: the run and its task are fully recorded (wait_run_end, brief)
  return 0
}

# 3.0.59 (the owner, 2 Dec: letswork waited 28 hours): Claude's usage limit stopped L84 54 s after it started; it was
# closed as incomplete with no report, and the queue waited for a reviewer that never listed it. A task the limit
# stops before it did anything (no report, no commit on any branch, nothing changed in its folder since it started,
# not in a heavy step) did not fail: its prompt goes back to the front of the queue and it starts again when the
# limit resets. Anything it did leaves it incomplete, for the reviewer (noreport_of lists it when it has no report).
limit_requeue() {  # limit_requeue <project> <task>: 0 when its prompt went back to the queue (TASK-REQUEUED)
  local p="$1" id="$2" f="$EXECS/$1" rd dir h0 h1 s br t0 tk q n
  [ -n "$id" ] || return 1
  rd="$(reports_dir "$p")"; dir="$(proj_path "$p")"; n="$(now)"
  [ -f "$rd/task_$id.md" ] && return 1
  [ -n "$(task_status "$p" "$id")" ] && return 1
  [ -d "$LOCK" ] && [ "$(field project "$(lock_line)")" = "$p" ] && return 1
  h0="$(kv_get "$f" start_head)"; h1="$(task_head "$dir")"
  [ "$h0" = "$h1" ] || return 1
  s="$(kv_get "$f" since)"
  if is_num "$s"; then
    br="$(range_between "$dir" "$s" "$n")"
    [ -n "$br" ] && [ "${br%|*}" != "${br#*|}" ] && return 1
  fi
  t0="$(kv_get "$f" start_tree)"
  [ -n "$t0" ] && [ "$t0" = "$(task_tree "$dir" "$rd")" ] || return 1
  tk="$rd/prompt_$id.taken.md"; q="$rd/queue/00_$id.md"
  if [ -f "$tk" ]; then
    [ -e "$q" ] && return 1
    mkdir -p "$rd/queue" && mv "$tk" "$q" || return 1
  elif [ "$(sed -n 's/^# Task \([A-Za-z0-9]*\).*/\1/p' "$rd/next_prompt.md" 2>/dev/null | head -n 1)" != "$id" ]; then
    return 1   # its prompt is neither taken nor waiting: the reviewer decides
  fi
  kv_set "$f" state idle; kv_set "$f" task ""; kv_set "$f" session ""; kv_set "$f" last_activity "$n"
  is_num "$s" || s="$n"
  log_ev TASK-REQUEUED "project=$p task=$id reason=limit took=$(( n - s ))"
  return 0
}

fire_tend() {  # fire_tend <project>: a message that came while its reviewer was busy starts the reviewer once it is free
  local cf
  cf="$(fire_conf "$1")"
  [ "$(kv_get "$cf" pending 2>/dev/null)" = 1 ] || return 0
  reviewer_busy "$1" && return 0
  # an open message, or one taken in whose reply did not land (msgs_reply_check, 3.0.66)
  if [ -z "$(msgs_ids "$1" open)$(msgs_noreply "$1")" ]; then kv_set "$cf" pending ""; return 0; fi
  reviewer_fire "$1" > /dev/null || true
}

review_tend() {  # review_tend <project>: with the API trigger set, start the reviewer as soon as something waits for it
  local p="$1" cf last e st rd fresh=0 m id nr ds
  can_fire "$p" || return 0
  [ "$(mode_of "$p")" = off ] && return 0
  reviewer_busy "$p" && return 0
  cf="$(fire_conf "$p")"
  last="$(kv_get "$cf" fired 2>/dev/null)"
  is_num "$last" && [ $(( $(now) - last )) -lt "$REVIEW_FIRE_GAP_SEC" ] && return 0
  e="$(kv_get "$STATE/reviewer/$p" ended 2>/dev/null)"; is_num "$e" || e=0
  st="$(kv_get "$STATE/reviewer/$p" started 2>/dev/null)"; { is_num "$st" && [ "$st" -le "$e" ]; } || st="$e"
  rd="$(reports_dir "$p")"
  # only what changed after the last reviewer run: a run that could not settle something is not restarted.
  # A report counts from the run's start (3.0.16: FU36's report came 1 s before the run ended, the run never
  # saw it, and FU37 waited an hour for the hourly turn); the reviewer never writes reports. ASK_<OWNER>.md and
  # INBOX.md it does write, so those count from the run's end.
  for id in $(unreviewed_reports "$p"); do
    m="$(mtime "$rd/task_$id.md")"; is_num "$m" && [ "$m" -gt "$st" ] && fresh=1
  done
  # a task the queue waits for that has no report: once, however old (3.0.59: no file's time to compare)
  nr="$(noreport_of "$p")"
  [ -n "$nr" ] && [ "$(kv_get "$cf" noreport 2>/dev/null)" != "$nr" ] && fresh=1
  # a queued prompt that waits for a task nobody will finish: once for each such set (3.0.107: two queued tasks waited
  # on an accepted task whose report said blocked while every reviewer turn ended at once, "backlog-waiting")
  ds="$(deps_stuck "$p" | tr '\n' ',' | sed 's/,$//')"
  [ -n "$ds" ] && [ "$(kv_get "$cf" depstuck 2>/dev/null)" != "$ds" ] && fresh=1
  if [ -n "$(asks_in "$p" replied noaudit)" ]; then
    m="$(mtime "$rd/$ASK_FILE")"; is_num "$m" && [ "$m" -gt "$e" ] && fresh=1
  fi
  if [ -n "$(msgs_ids "$p" open)" ]; then
    m="$(mtime "$(inbox_file "$p")")"; is_num "$m" && [ "$m" -gt "$e" ] && fresh=1
  fi
  if [ "$fresh" = 0 ]; then
    # or the executor ran dry: nothing queued or going, approved work in the backlog, the reviewer quiet a while
    [ "$(mode_of "$p")" = headless ] || return 0
    [ $(( $(now) - e )) -ge "$REVIEW_IDLE_SEC" ] || return 0
    [ -e "$(prompt_file "$p")" ] && return 0
    [ -n "$(queue_files "$p")" ] && return 0
    run_active "$p" && return 0
    [ "$(kv_get "$EXECS/$p" state 2>/dev/null)" = working ] && return 0
    grep -q '^- \[ \]' "$rd/BACKLOG.md" 2>/dev/null || return 0
    # 3.0.75: open items that all wait (a question, a date, a partner) gave a reviewer run every half hour that ended
    # at once (quick yes): 250 a day. Started only when its review would give it work; looked at once per
    # REVIEW_IDLE_SEC, not at every dispatch
    m="$(kv_get "$cf" drylook 2>/dev/null)"
    is_num "$m" && [ $(( $(now) - m )) -lt "$REVIEW_IDLE_SEC" ] && return 0
    kv_set "$cf" drylook "$(now)" || :
    case "$(reviewer_quick "$p")" in yes*) return 0 ;; esac
  fi
  reviewer_fire "$p" > /dev/null && { log_ev REVIEWER-AUTO "project=$p"; [ -n "$nr" ] && kv_set "$cf" noreport "$nr"; [ -n "$ds" ] && kv_set "$cf" depstuck "$ds"; }
  return 0
}

held_fire() {  # held_fire <project> [why]: "Şimdi başlat" on a queue that waits for the reviewer starts the reviewer (3.0.59;
  # why "deps" since 3.0.107, a queued prompt that waits for a task nobody will finish): fired, busy (a run is going), none
  # (no way to start it) or failed
  if ! can_fire "$1"; then echo none
  elif reviewer_busy "$1"; then echo busy
  elif reviewer_fire "$1" > /dev/null; then log_ev REVIEWER-AUTO "project=$1 why=${2:-held}"; echo fired
  else echo failed; fi
}

dispatch_order() {  # the projects in the order dispatch offers them a free slot (3.0.5): a P1 prompt first, then the
  # ready prompt that has waited longest (its file's age: a queued prompt keeps its time when it moves up), then the
  # rest in projects.conf order. Before, projects.conf's order alone decided, and with every slot contested the last
  # projects waited behind the first ones' next tasks for hours.
  local p f k
  for p in $(proj_names); do
    f="$(prompt_file "$p")"; k="2 9999999999"
    if [ -f "$f" ]; then
      k="$(mtime "$f")"; is_num "$k" || k=9999999999
      if [ "$(prompt_prio "$f" "$p")" = 1 ]; then k="0 $k"; else k="1 $k"; fi
    fi
    printf '%s %s\n' "$k" "$p"
  done | sort -s -n -k1,1 -k2,2 | awk '{ print $3 }'
}

cmd_dispatch() {  # dispatch [--now <project>]: start headless runs where a prompt is ready (launchd every 2 minutes)
  local only="" p d out=0 rl
  if [ "${1:-}" = --now ]; then only="${2:-}"; need_proj "$only"; fi
  local prev; prev="$(head -n 1 "$STATE/dispatch.last" 2>/dev/null)"
  mkdir -p "$STATE" && now > "$STATE/dispatch.last"
  [ -n "$only" ] || sleep_tend "$prev"
  quota_tend > /dev/null 2>&1 || true   # Claude's limits for the app (at most every QUOTA_SEC)
  if [ -z "$only" ]; then
    halt_tend; gone_tend; pilot_tend; totals_tend; shares_tend; health_tend; resident_tend
    for p in $(proj_names); do lost_tend "$p"; overdue_tend "$p"; gate_tend "$p"; ci_tend "$p"; asks_tend_locked "$p"; section_tend "$p"; done
    drill_tend; selftest_tend; backup_tend; second_tend; preview_tend; attention_tend; reasons_backfill; reasons_backfill_tasks; ranges_backfill; status_backfill; perms_tend; audit_tend; asks_pending_tend; app_tend; fapp_tend; deploy_verify_tend; appraise_tend; probe_tend
  fi
  if [ -n "$only" ]; then
    usage_held && { rm -f "$(usage_hold_file)"; log_ev USAGE-LIMIT-CLEARED "by=dispatch-now"; }
    motor_held "$(agent_of "$only")" && { rm -f "$(motor_hold_file "$(agent_of "$only")")"; log_ev USAGE-LIMIT-CLEARED "by=dispatch-now motor=$(agent_of "$only")"; }
    net_held && kv_set "$(net_hold_file)" until "$(now)"   # "Şimdi başlat" tries the network once more
  elif net_held; then
    for p in $(proj_names); do session_tend "$p"; done
    return 0   # no network: nothing starts (runs, reviewers) until it comes back
  fi
  # a motor's usage limit (3.0.86: each its own): what runs on it waits until it resets; Claude's cloud reviewers are
  # Claude's, a local reviewer its own motor's (reviewer_local_tend)
  [ -n "$only" ] || { for p in $(proj_names); do session_tend "$p"; usage_held || { fire_tend "$p"; review_tend "$p"; }; done; reviewer_local_tend; }
  for p in $(dispatch_order); do
    [ -n "$only" ] && [ "$p" != "$only" ] && continue
    if [ "$(mode_of "$p")" != headless ]; then
      [ -n "$only" ] && { echo "$p: mode is $(mode_of "$p"), not headless"; out=1; }
      continue
    fi
    if run_active "$p"; then
      [ -n "$only" ] && { echo "$p: a run is already going"; out=1; }
      continue
    fi
    motor_held "$(agent_of "$p")" && continue   # its motor's limit (never with --now: cleared above)
    if [ -n "$only" ]; then
      rm -f "$(runs_dir "$p")/fails"
    elif [ "$(run_fails "$p")" -ge "$RUN_FAILS_MAX" ]; then
      continue  # RUN-BACKOFF was logged; "Şimdi başlat" (dispatch --now) or a mode change tries again
    fi
    # one start at a time (3.0.141): "Şimdi başlat" and the dispatch job in the same second both found the project free and
    # started its prompt twice. The one that holds <runs>/starting looks again whether a run goes
    rl="$(runs_dir "$p")/starting"; mkdir -p "$(runs_dir "$p")"
    if ! { mkdir_excl "$rl" || { lock_reclaim "$rl"; mkdir_excl "$rl"; }; } || run_active "$p"; then
      [ "$(cat "$rl/pid" 2> /dev/null)" = "$$" ] && lock_rm "$rl"
      [ -n "$only" ] && { echo "$p: a run is already going"; out=1; }
      continue
    fi
    d="$(cmd_tick "$p" --dispatch)"
    case "$d" in
      TAKE*) launch_run "$p" || out=1 ;;
      *"reason=held "*) [ -n "$only" ] && { echo "$p: $d reviewer=$(held_fire "$p")"; out=1; } ;;
      # 3.0.107: a queue that waits for a task nobody will finish: the reviewer settles it (deps_stuck)
      *"reason=depends "*" stuck=1 "*) [ -n "$only" ] && { echo "$p: $d reviewer=$(held_fire "$p" deps)"; out=1; } ;;
      # 3.0.125: nothing queued, but its local reviewer has something to do (a message, a finished task): it starts now
      "IDLE interval="*) [ -n "$only" ] && { echo "$p: $d$(now_reviewer "$p")"; out=1; } ;;
      *) [ -n "$only" ] && { echo "$p: $d"; out=1; } ;;
    esac
    lock_rm "$rl"
  done
  return "$out"
}

cmd_stop() {  # stop <project>: end its headless run (SIGTERM; claude kills its running commands and exits 143)
  local p="${1:-}" pid i=0
  need_proj "$p"
  pid="$(kv_get "$(runs_dir "$p")/current" pid 2>/dev/null)"
  while [ "$pid" = starting ] && [ "$i" -lt "${FLARMONY_START_TRIES:-25}" ]; do   # its wrapper writes the pid in a moment (3.0.140)
    sleep 0.2; i=$(( i + 1 )); pid="$(kv_get "$(runs_dir "$p")/current" pid 2>/dev/null)"
  done
  if ! is_num "$pid" || ! kill -0 "$pid" 2>/dev/null; then echo "no run going for $p" >&2; return 1; fi
  kill -TERM "$pid" && log_ev RUN-STOP "project=$p pid=$pid" && echo "STOPPING $p (pid $pid)"
}

cmd_scheduler() {  # scheduler install|uninstall|status [launchd|systemd]: the dispatch job every DISPATCH_SEC
  local sub="${1:-status}" be="${2:-}" cb last f
  [ -n "$be" ] || be="$(plat_scheduler)"
  f="$(sched_file "$be")"
  case "$sub" in
    install)
      # the motors' commands are found here, where the owner's PATH is, and kept for the job (M1: Codex alone too)
      mkdir -p "$STATE"
      if cb="$(claude_bin)"; then echo "$cb" > "$STATE/claude_bin"
      elif ! codex_bin > /dev/null 2>&1; then die "neither claude nor codex found: run this from a terminal where 'claude' (or 'codex') works"
      fi
      motor_path_record > /dev/null   # an npm-installed AI tool's node, where the job runs (3.0.85)
      sched_install "$be"
      log_ev LAUNCHD "action=install every=${DISPATCH_SEC}s backend=$be"
      echo "INSTALLED $f (dispatch every ${DISPATCH_SEC}s; claude: ${cb:-not found}$(cx="$(codex_bin 2> /dev/null)" && echo "; codex: $cx"))" ;;
    uninstall)
      sched_installed "$be" || { echo "not installed"; return 0; }
      sched_uninstall "$be"
      log_ev LAUNCHD "action=uninstall backend=$be"
      echo "UNINSTALLED" ;;
    status)
      last="$(head -n 1 "$STATE/dispatch.last" 2>/dev/null)"
      if sched_installed "$be"; then printf 'installed'; else printf 'not installed'; fi
      sched_installed "$be" && ! sched_current "$be" && printf ' (outdated: run flarmony scheduler install again)'
      if is_num "$last"; then echo " · last dispatch $(fmt_dur $(( $(now) - last ))) ago"; else echo " · never dispatched"; fi ;;
    *) die "usage: flarmony scheduler install|uninstall|status" ;;
  esac
}
cmd_launchd() { cmd_scheduler "${1:-status}" launchd; }   # launchd install|uninstall|status (macOS; before 2.7.0)
