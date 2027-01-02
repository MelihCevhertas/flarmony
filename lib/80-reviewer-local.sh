# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). reviewer-local.

# ---- the local reviewer (2.6.0, architecture §8): the same reviewer prompt, run on this Mac by dispatch (claude -p)
# `reviewer runner <p> local` makes dispatch start the project's reviewer itself at its minute of every reviewer hour
# (REVIEWER_HOURS), instead of a scheduled task in Claude's cloud (that task then ends at once). The prompt is the
# reviewer template filled for the project as it is now (its folder may have moved: a monthly drill), with the mounted
# paths turned into this Mac's own. Its tokens are measured (session
# id), it gets the guard, and it never waits: REVIEWER_LOCAL_MAX_MIN stops one that runs too long.
REVIEWER_LOCAL_MAX_MIN=45

reviewer_runner() { local rn; kv_get_v rn "$STATE/projset/$1" runner; case "$rn" in local) echo local ;; *) echo cloud ;; esac; }

reviewer_minute() {  # the project's minute in the hour (its own, else one from its name, spread over the hour)
  # 3.0.126: never later than two dispatches before the hour ends (:55 with DISPATCH_SEC=120). A reviewer starts from
  # its minute to the end of its hour; at :58 that left one dispatch's time, and dispatches at :57:30 and :00:30
  # missed the hour; at night (every second hour) a reviewer at :58 was silent for 4 hours (19 and 20 Dec:
  # "reviewersilent")
  local m cap; m="$(projset_get "$1" runner_minute)"
  is_num "$m" || m=$(( $(printf '%s' "$1" | cksum | cut -d' ' -f1) % 60 ))
  cap=$(( 59 - 2 * ((DISPATCH_SEC + 59) / 60) )); [ "$cap" -ge 0 ] || cap=0
  [ "$m" -le "$cap" ] || m="$cap"
  echo "$m"
}

in_reviewer_hours() {  # in_reviewer_hours <local hour>: REVIEWER_HOURS like "0,2,4,6,8-23"
  local h="$1" part a b IFS=,
  for part in $REVIEWER_HOURS; do
    case "$part" in
      *-*) a="${part%-*}"; b="${part#*-}"; { is_num "$a" && is_num "$b" && [ "$h" -ge "$a" ] && [ "$h" -le "$b" ]; } && return 0 ;;
      *) [ "$part" = "$h" ] && return 0 ;;
    esac
  done
  return 1
}

project_autosetup() {  # a project just added (3.0.42): the skill, headless, its reviewer on this Mac started at once;
  # that first run finds no HANDOFF_reviewer.md and sets the project up (rollout/reviewer_setup_prompt.md), asking the owner
  # in the app what is their to decide. No task starts before the owner answers: its BACKLOG items wait for their questions.
  local p="$1" sk="$HOME/.claude/skills/reviewer-executor-loop" cm cmd=kept
  [ -e "$sk" ] || { mkdir -p "$HOME/.claude/skills" && ln -s "$ROOT/skills/reviewer-executor-loop" "$sk"; } 2> /dev/null || true
  # no CLAUDE.md: Flarmony writes it, its title and the Flarmony section; the reviewer adds the project's part (the owner)
  cm="$(proj_path "$p")/CLAUDE.md"
  if [ ! -e "$cm" ]; then
    [ -f "$CONF_DIR/rollout/$p/CLAUDE_section.md" ] || project_files "$p" > /dev/null
    { printf '# %s\n\n' "$p"; cat "$CONF_DIR/rollout/$p/CLAUDE_section.md"; } > "$cm.tmp.$$" && mv "$cm.tmp.$$" "$cm" && cmd=written
  fi
  # its reports folder at once, not at the reviewer's first run (3.0.48: doctor saw a project added 40 s
  # before without one; the owner, 30 Nov: whatever a new or chosen project lacks is set up at its setup)
  mkdir -p "$(reports_dir "$p")" 2> /dev/null || true
  mkdir -p "$STATE/mode" "$STATE/projset" "$STATE/reviewer"
  echo headless > "$STATE/mode/$p"
  kv_set "$(projset_file "$p")" runner local
  # in the OS sandbox from the start, as the four active projects (3.0.43: a new project without it had only the
  # guard's reading of commands between it and the other projects)
  # (not where its tasks go to the Antigravity CLI, which has none: 3.0.146, every task was refused)
  [ "${EXECUTOR_DEFAULT:-claude}" = agy ] || cmd_project_set "$p" sandbox on > /dev/null 2>&1 || true
  # its git steps, by Flarmony itself: no run's sandbox lets a reviewer do them everywhere (3.0.144)
  local gr; gr="$(project_git_ready "$p")"
  # its motors (3.0.85): the owner's defaults for a new project (3.0.99: no switch of their own); no auditor until the owner picks one
  case "${EXECUTOR_DEFAULT:-claude}" in codex|agy) kv_set "$(projset_file "$p")" agent "$EXECUTOR_DEFAULT" ;; esac
  [ "${REVIEWER_DEFAULT:-claude}" = codex ] && kv_set "$(projset_file "$p")" reviewer codex
  kv_set "$(reviewer_local_file "$p")" asap 1
  log_ev PROJECT-SETUP "project=$p mode=headless runner=local sandbox=$(projset_get "$p" sandbox) claude_md=$cmd git=$gr executor=$(role_motor "$p" executor) reviewer=$(role_motor "$p" reviewer)"
  echo "setup=auto: the reviewer on $(plat_machine) sets $p up within minutes and asks its questions in the app"
}

reviewer_set_up() {  # reviewer_set_up <project>: it has a reviewer handoff (in its reports folder, or the old one)
  [ -f "$(reports_dir "$1")/HANDOFF_reviewer.md" ] || [ -f "$(proj_path "$1")/.cc-reports/HANDOFF_reviewer.md" ]
}

reviewer_local_prompt() {  # reviewer_local_prompt <project>: the reviewer prompt with this Mac's paths
  local p="$1" path folder tpl="$ROOT/rollout/reviewer_scheduled_prompt.md"
  path="$(proj_path "$p")"; folder="$(basename "$path")"
  reviewer_set_up "$p" || tpl="$ROOT/rollout/reviewer_setup_prompt.md"   # its first run sets it up (3.0.42)
  mkdir -p "$CONF_DIR/rollout/$p" && fill_template "$ROOT/rollout/ci_setup_task.md" "$p" > "$CONF_DIR/rollout/$p/ci_setup_task.md"   # the prompt points at it (3.0.68)
  local mk=Mac; [ "$(plat_os)" = macos ] || mk=machine   # W1: Linux and WSL
  printf '%s\n\n' "You run on $OWNER_NAME's $mk itself, started by Flarmony (not in Claude's cloud): every path below is a folder on $(plat_machine) and \"the device shell\" is your own shell. Flarmony's commands below are its full ones (not the mounted view): use only the ones this prompt names."
  # a whole folder name only: ~/mnt/flarmony is not the start of ~/mnt/flarmony-drill
  FR_ROOT="$ROOT" FR_STATE="$STATE" FR_PATH="$path" FR_FOLDER="$folder" awk '
    function rep(s, from, to,   out, i, nx) {
      out = ""
      while ((i = index(s, from)) > 0) {
        nx = substr(s, i + length(from), 1)
        if (nx ~ /[A-Za-z0-9_-]/) { out = out substr(s, 1, i + length(from) - 1) }
        else { out = out substr(s, 1, i - 1) to }
        s = substr(s, i + length(from))
      }
      return out s }
    { l = $0
      l = rep(l, "~/mnt/flarmony/bin/flarmony-mnt", ENVIRON["FR_ROOT"] "/bin/flarmony")
      l = rep(l, "~/mnt/.flarmony-state", ENVIRON["FR_STATE"])
      l = rep(l, "~/mnt/" ENVIRON["FR_FOLDER"], ENVIRON["FR_PATH"])
      l = rep(l, "~/mnt/flarmony", ENVIRON["FR_ROOT"])
      print l }' <<EOF_RLP
$(fill_template "$tpl" "$p")
EOF_RLP
}

reviewer_local_file() { printf '%s/reviewer/%s.local' "$STATE" "$1"; }

reviewer_local_runs() {  # reviewer_local_runs <project>: its local reviewer runs now
  local f; f="$(reviewer_local_file "$1")"
  [ "$(kv_get "$f" running 2>/dev/null)" = 1 ] && run_is_own "$f"   # (its process, not one that got its number since: 3.0.146)
}
reviewer_local_stop() {  # reviewer_local_stop <project> [again]: end its turn with all it started (a halt, a turn that went on too
  # long); again: what it left waits for its next turn, which starts as soon as it may (3.0.146)
  local p="$1" f pid st e r
  f="$(reviewer_local_file "$p")"; reviewer_local_runs "$p" || return 0
  pid="$(kv_get "$f" pid)"; st="$(kv_get "$f" started 2>/dev/null)"; is_num "$st" || st=$(( $(now) - $(age "$f") ))
  if [ "${2:-}" = again ]; then kv_set "$f" running 0 asap 1; else kv_set "$f" running 0; fi
  stop_tree "$pid" 5
  log_ev RUN-STOP "project=$p pid=$pid what=reviewer"
  e="$(kv_get "$STATE/reviewer/$p" ended 2> /dev/null)"; r="$(kv_get "$STATE/reviewer/$p" started 2> /dev/null)"
  if [ -z "$e" ] && is_num "$r" && [ "$r" -ge "$st" ]; then kv_set "$STATE/reviewer/$p" ended "$(now)"; fi
  reviewer_local_total "$p" "$st"
}
in_agent_shell() { [ -n "${CODEX_SANDBOX:-}${CLAUDECODE:-}" ]; }   # a command Codex or Claude Code runs for a chat: what it starts would be inside its sandbox, or refused as a session in a session
reviewer_local_now() {  # reviewer_local_now <project> (3.0.125): start its local reviewer now (asap is set); 0 when this
  # started it (its start time changed; a quick run may already have ended) or one runs, 1 when something holds it
  local f s0
  in_agent_shell && return 1   # from a chat's own shell: the dispatch starts it (3.0.144)
  f="$(reviewer_local_file "$1")"; s0="$(kv_get "$f" started 2>/dev/null)"
  reviewer_local_tend "$1" > /dev/null 2>&1 || true
  [ "$(kv_get "$f" started 2>/dev/null)" != "$s0" ] || reviewer_local_runs "$1"
}
now_reviewer() {  # now_reviewer <project>: " reviewer=started|busy|next[ msg=Mn,…]" for dispatch --now on an empty queue
  # (3.0.125, the owner 13 Dec: "Şimdi başlat" said "no work queued" while the reviewer was about to answer his message):
  # its local reviewer starts when something waits for it; nothing when nothing does or it runs in the cloud
  local o lf
  [ "$(reviewer_runner "$1")" = local ] || return 0
  o="$(msgs_ids "$1" open)"; lf="$(reviewer_local_file "$1")"
  if reviewer_local_runs "$1"; then printf ' reviewer=busy%s' "${o:+ msg=$o}"; return 0; fi
  [ -n "$o" ] || [ "$(kv_get "$lf" asap 2>/dev/null)" = 1 ] || return 0
  mkdir -p "$STATE/reviewer"; [ -f "$lf" ] || : > "$lf"; kv_set "$lf" asap 1
  if reviewer_local_now "$1"; then printf ' reviewer=started%s' "${o:+ msg=$o}"; else printf ' reviewer=next%s' "${o:+ msg=$o}"; fi
}
reviewer_missed() {  # reviewer_missed <the slot of its last turn (YYYYMMDDHH)> <now>: it had no turn in the reviewer
  # hour before this one, nor since (3.0.127). Never without a turn on record: a new project starts by asap
  local ls="$1" n="$2" k=1 t h ps
  case "$ls" in [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]) ;; *) return 1 ;; esac
  while [ "$k" -le 24 ]; do
    t=$(( n - k * 3600 )); h=$(( (t + TZ_OFFSET_SEC) % 86400 / 3600 )); k=$(( k + 1 ))
    in_reviewer_hours "$h" || continue
    ps="$(plat_date $(( t + TZ_OFFSET_SEC )) +%Y%m%d%H)"
    is_num "$ps" && [ "$ls" -lt "$ps" ]
    return $?
  done
  return 1
}
reviewer_silent_v() {  # reviewer_silent_v <var> <project> <its reviewer's last start> <now>: the seconds since then in
  # which its reviewer could have run, into a variable (3.0.127; the brief's "reviewersilent"; no subshell: the app
  # reads the brief). Not the time this machine slept (asleep_since_v). A reviewer on this machine is Flarmony's own
  # to start: 0 while Flarmony holds it (a halt, the network, its motor's limit: halted, net_held, motor_held), and
  # counted from the end of such a hold; one in Claude's cloud runs by Claude's schedule, whatever is held here
  local _rs_s="$3" _rs_r _rs_u _rs_a _rs_f _rs_m
  kv_get_v _rs_r "$STATE/projset/$2" runner
  if [ "$_rs_r" = local ]; then
    if [ -f "$STATE/halt" ]; then printf -v "$1" '%s' 0; return 0; fi
    kv_get_v _rs_m "$STATE/projset/$2" reviewer   # reviewer_motor, and its motor_hold_file
    case "$_rs_m" in codex) _rs_m="$STATE/usage_hold.codex" ;; *) _rs_m="$STATE/usage_hold" ;; esac
    for _rs_f in "$_rs_m" "$STATE/net_hold"; do
      kv_get_v _rs_u "$_rs_f" until
      is_num "$_rs_u" || continue
      if [ "$4" -lt "$_rs_u" ]; then printf -v "$1" '%s' 0; return 0; fi
      [ "$_rs_u" -gt "$_rs_s" ] && _rs_s="$_rs_u"
    done
  fi
  asleep_since_v _rs_a "$_rs_s" "$4"
  _rs_a=$(( $4 - _rs_s - _rs_a )); [ "$_rs_a" -ge 0 ] || _rs_a=0
  printf -v "$1" '%s' "$_rs_a"
}
reviewer_local_tend() {  # reviewer_local_tend [project]: dispatch (every project), and reviewer_fire for one (3.0.125):
  # start a local reviewer when its minute has come or something waits for it; stop one that runs too long
  local p f pid n lh slot cb sid args gs log st qk v ls_v ls_t ps rl late lc=0 ls_s
  n="$(now)"; lh=$(( (n + TZ_OFFSET_SEC) % 86400 / 3600 ))
  if [ -n "${1:-}" ]; then ps="$1"; else ps="$(proj_names)"; fi
  for p in $ps; do
    [ "$(reviewer_runner "$p")" = local ] || continue
    bg_refused "$p" && continue
    f="$(reviewer_local_file "$p")"; pid="$(kv_get "$f" pid 2>/dev/null)"
    if reviewer_local_runs "$p"; then
      # timed from its start, never from the file's time: an "asap 1" written meanwhile (a task finished) reset that
      # and a hung reviewer ran on (3.0.47)
      st="$(kv_get "$f" started 2>/dev/null)"; is_num "$st" || st=$(( n - $(age "$f") ))
      asleep_since_v v "$st" "$n"   # the time the machine slept is no work of it (3.0.146)
      if [ $(( n - st - v )) -gt $(( REVIEWER_LOCAL_MAX_MIN * 60 )) ]; then
        reviewer_local_stop "$p"; log_ev REVIEWER-LOCAL-TIMEOUT "project=$p after=${REVIEWER_LOCAL_MAX_MIN}m"
      fi
      continue
    fi
    [ "$(mode_of "$p")" = off ] && continue
    halted && continue
    motor_held "$(reviewer_motor "$p")" && continue   # its own motor's limit (3.0.86)
    net_held && continue
    slot="$(plat_date $(( n + TZ_OFFSET_SEC )) +%Y%m%d%H)"
    # started at once when something waits for it (reviewer_fire: a finished task, a failed gate, a message);
    # otherwise at its minute of every reviewer hour, once. 3.0.127 (the owner, 28 Dec: after 20 hours of sleep the
    # reviewers with a late minute, :47 and :55, were still silent when he looked): one that missed its last hour (the
    # machine slept, a limit or the network held it) does not wait for its minute; its turn is this hour's, so it has
    # no second one at its minute
    late=""
    if [ "$(kv_get "$f" asap 2>/dev/null)" != 1 ]; then
      in_reviewer_hours "$lh" || continue
      ls_s="$(kv_get "$f" slot 2>/dev/null)"
      [ "$ls_s" = "$slot" ] && continue
      if [ $(( (n + TZ_OFFSET_SEC) % 3600 / 60 )) -lt "$(reviewer_minute "$p")" ]; then
        reviewer_missed "$ls_s" "$n" || continue
        late=1
      fi
    fi
    # its motor (M2): Claude Code, or Codex where the owner set it (reviewer_motor)
    if [ "$(reviewer_motor "$p")" = codex ]; then
      codex_bin > /dev/null 2>&1 || { log_ev REVIEWER-LOCAL-FAILED "project=$p reason=codex-not-found motor=codex"; continue; }
    else
      cb="$(claude_bin)" || { log_ev REVIEWER-LOCAL-FAILED "project=$p reason=claude-not-found"; continue; }
    fi
    mkdir -p "$STATE/reviewer" "$(runs_dir "$p")"
    # 3.0.75: a turn whose review says quick yes would only start, read "nothing new" and end (an Opus session for
    # nothing): Flarmony reads the same line and starts no session. The turn is kept (slot, asap cleared); the reviewer's
    # clock moves as if it had run, so what came before it is not "fresh" again. Logged when the verdict changes or once
    # in REVIEWER_SKIP_LOG_H hours, never silently
    if [ "$REVIEWER_SKIP_EMPTY" = on ] && reviewer_set_up "$p" && qk="$(reviewer_quick "$p")" && [ "${qk%% *}" = yes ]; then
      kv_set "$f" slot "$slot"; kv_set "$f" asap ""; kv_set "$f" running 0
      kv_set "$STATE/reviewer/$p" started "$n"; kv_set "$STATE/reviewer/$p" ended "$n"
      v="$(clean "${qk#yes }")"; ls_v="$(kv_get "$f" skip_verdict 2>/dev/null)"; ls_t="$(kv_get "$f" skip_logged 2>/dev/null)"; is_num "$ls_t" || ls_t=0
      kv_set "$f" skips $(( $(kv_get "$f" skips 2>/dev/null | grep -E '^[0-9]+$' || echo 0) + 1 ))
      if [ "$v" != "$ls_v" ] || [ $(( n - ls_t )) -ge $(( REVIEWER_SKIP_LOG_H * 3600 )) ]; then
        log_ev REVIEWER-SKIPPED "project=$p why=quick skips=$(kv_get "$f" skips) verdict=$v"
        kv_set "$f" skip_verdict "$v"; kv_set "$f" skip_logged "$n"; kv_set "$f" skips 0
      fi
      continue
    fi
    # a late turn that needs a session: one a tend, the next at the next dispatch (their minutes are apart so that
    # they do not all start together; a turn with nothing to do, above, costs nothing and is not counted)
    if [ -n "$late" ]; then [ "$lc" -lt 1 ] || continue; lc=1; fi
    # one start at a time (3.0.125: the app's message starts it while the dispatch may be at the same point): the
    # one that holds the lock looks again whether it runs
    rl="$STATE/reviewer/$p.starting"; git_who "$(proj_path "$p")"
    mkdir_excl "$rl" || { lock_reclaim "$rl"; mkdir_excl "$rl"; } || continue
    if reviewer_local_runs "$p" || halted; then rm -rf "$rl"; continue; fi   # (a stop came while it was made ready)
    if [ "$(reviewer_motor "$p")" = codex ]; then reviewer_codex_start "$p" "$f" "$slot" "$n" "$late"; rm -rf "$rl"; continue; fi
    reviewer_local_prompt "$p" > "$(runs_dir "$p")/reviewer.prompt"
    args="--permission-mode auto --permission-prompts none"; sid=""; gs=""
    # the same model as the cloud tasks had (3.0.13, the owner: "if the limit spend stays the same"), so the spend stays the same
    [ -n "$REVIEWER_LOCAL_MODEL" ] && args="$args --model $REVIEWER_LOCAL_MODEL"
    claude_has_sid "$cb" && sid="$(gen_uuid)" && [ -n "$sid" ] && args="$args --session-id $sid"
    # never without the guard (3.0.53: the 3.0.52 check covered executors, not local reviewers)
    if [ "$GUARD" = on ]; then
      if ! claude_has_settings "$cb"; then log_ev REVIEWER-LOCAL-FAILED "project=$p reason=guard-unsupported"; rm -rf "$rl"; continue; fi
      gs="$(guard_settings "$p" "" reviewer)" || gs=""
      [ -n "$gs" ] && [ -f "$gs" ] || { log_ev REVIEWER-LOCAL-FAILED "project=$p reason=guard-setup"; rm -rf "$rl"; continue; }
    fi
    log="$(runs_dir "$p")/reviewer-$(date -u +%Y%m%dT%H%M%SZ).log"
    # shellcheck disable=SC2016  # the inner script expands its own variables
    FL_BIN="$cb" FL_ARGS="$args" FL_GS="$gs" FL_DIR="$(proj_path "$p")" FL_PR="$(runs_dir "$p")/reviewer.prompt" FL_SELF="$SELF" FL_P="$p" \
      nohup /bin/bash -c 'cd "$FL_DIR" || exit 66
        # shellcheck disable=SC2086
        "$FL_BIN" -p "$(cat "$FL_PR")" $FL_ARGS ${FL_GS:+--settings "$FL_GS"} < /dev/null; rc=$?
        "$FL_SELF" _reviewer-local-ended "$FL_P" "$rc"' > "$log" 2>&1 < /dev/null &
    pid="$!"
    printf 'pid=%s\nrunning=1\nslot=%s\nstarted=%s\nsid=%s\nlog=%s\nasap=\npst=%s\n' "$pid" "$slot" "$n" "$sid" "$log" "$(pid_started "$pid")" > "$f" || { stop_tree "$pid" 5; log_ev REVIEWER-LOCAL-FAILED "project=$p reason=state-not-written"; rm -rf "$rl"; continue; }
    rm -rf "$rl"
    log_ev REVIEWER-LOCAL-START "project=$p${sid:+ session=$sid}${late:+ late=1}"
  done
}

# ---- the reviewer on Codex (M2, architecture §6; the owner 5 Dec 15:32: "can it be the other way round"): the same prompt with
# a note on what differs, `codex exec` in the project folder under the write profile (lib/78-agents.sh): its project
# and the state, never the project settings, the guard's files or Flarmony's code, never another project; no approval
# asked. It has no pre-tool guard: it runs only where the owner chose it for the project (3.0.99: no machine-wide
# switch) and with a write profile this Codex held.
codex_reviewer_note() {
  owner_text <<'EOF_CODEX_REVIEWER'
You are Codex, running as this project's reviewer in place of Claude Code. Where the prompt below names Claude Code's own things, use yours: the project's CLAUDE.md is your instructions file (read it as you would AGENTS.md; never write an AGENTS.md); edit files with your own patch tool where it says "the Edit tool"; git works here (commits too), only .git/config and the hooks are closed; there are no subagents and no skills, so do that work yourself. Write questions for <owner> into the questions file it names and never answer one: only <owner> answers. Never change Flarmony's settings (flarmony project set, policy.conf) or its code. Nothing stops a step before it runs here, so keep to the prompt's rules yourself; your sandbox lets you write only this project and Flarmony's state folder.

EOF_CODEX_REVIEWER
}
reviewer_codex_start() {  # reviewer_codex_start <project> <its .local file> <slot> <now> [late]: the reviewer's turn on Codex
  local p="$1" f="$2" slot="$3" n="$4" late="${5:-}" cx wm cargs="" log
  cx="$(codex_bin 2>/dev/null)" || { log_ev REVIEWER-LOCAL-FAILED "project=$p reason=codex-not-found motor=codex"; return 0; }
  wm="$(codex_write_mode)"
  if [ "${wm%% *}" != profile ] && [ "${CODEX_WRITE_SCOPE:-required}" != off ]; then
    log_ev REVIEWER-LOCAL-FAILED "project=$p reason=write-scope-${wm#legacy } motor=codex"; return 0
  fi
  { codex_reviewer_note; reviewer_local_prompt "$p"; } > "$(runs_dir "$p")/reviewer.prompt"
  if [ "${wm%% *}" = profile ]; then cargs="$(runs_dir "$p")/reviewer.cargs"; { codex_write_args "$p" > "$cargs" && [ "$(grep -c . "$cargs")" -ge 3 ]; } 2> /dev/null || { log_ev REVIEWER-LOCAL-FAILED "project=$p reason=profile-not-written motor=codex"; return 0; }; fi   # never without it (3.0.146)
  log="$(runs_dir "$p")/reviewer-$(date -u +%Y%m%dT%H%M%SZ).log"
  # shellcheck disable=SC2016  # the inner script expands its own variables
  FL_BIN="$cx" FL_DIR="$(proj_path "$p")" FL_PR="$(runs_dir "$p")/reviewer.prompt" FL_SELF="$SELF" FL_P="$p" \
    FL_CARGS="$cargs" FL_STATE="$STATE" \
    nohup /bin/bash -c 'cd "$FL_DIR" || exit 66
      if [ -n "$FL_CARGS" ]; then
        [ -s "$FL_CARGS" ] || exit 66
        set -- -c "approval_policy=\"never\""
        while IFS= read -r a; do [ -n "$a" ] && set -- "$@" -c "$a"; done < "$FL_CARGS"
      else
        set -- --approve-for-me --add-dir "$FL_STATE" -c sandbox_workspace_write.network_access=true
      fi
      set -- --skip-git-repo-check "$@"   # a project without git too (3.0.144)
      "$FL_BIN" exec --cd "$FL_DIR" "$@" "$(cat "$FL_PR")" < /dev/null; rc=$?
      "$FL_SELF" _reviewer-local-ended "$FL_P" "$rc"' > "$log" 2>&1 < /dev/null &
  cx="$!"
  printf 'pid=%s\nrunning=1\nslot=%s\nstarted=%s\nsid=\nlog=%s\nasap=\nmotor=codex\npst=%s\n' "$cx" "$slot" "$n" "$log" "$(pid_started "$cx")" > "$f" || { stop_tree "$cx" 5; log_ev REVIEWER-LOCAL-FAILED "project=$p reason=state-not-written motor=codex"; return 0; }
  log_ev REVIEWER-LOCAL-START "project=$p motor=codex scope=$([ "${wm%% *}" = profile ] && echo profile || echo off)${late:+ late=1}"
}

reviewer_local_total() {  # reviewer_local_total <project> <start>: a turn ended: its time and tokens (3.0.135)
  local f m; f="$(reviewer_local_file "$1")"
  m=claude; [ "$(kv_get "$f" motor 2> /dev/null)" = codex ] && m=codex
  total_add "$1" review "$2" "$(now)" "$(kv_get "$f" sid 2> /dev/null)" "$(kv_get "$f" log 2> /dev/null)" "$m"
}
cmd_reviewer_local_ended() {  # _reviewer-local-ended <project> <exit status>
  local p="$1" rc="${2:-}" f s w was e r
  need_proj "$p"; f="$(reviewer_local_file "$p")"
  s="$(kv_get "$f" started 2>/dev/null)"; is_num "$s" || s="$(now)"
  was="$(kv_get "$f" running 2> /dev/null)"
  kv_set "$f" running 0
  # why it stopped, when it did not end well (W1: "rc=1 took=1" said nothing; its log said the sandbox lacked bubblewrap)
  w=""; [ "$rc" != 0 ] && w="$(fail_why "$(kv_get "$f" log 2>/dev/null)")"
  log_ev REVIEWER-LOCAL-END "project=$p rc=$rc took=$(( $(now) - s ))${w:+ why=$w}"
  # a run that never said its end is over with its process: the app said "the reviewer is running" for 45 minutes (3.0.144)
  e="$(kv_get "$STATE/reviewer/$p" ended 2> /dev/null)"; r="$(kv_get "$STATE/reviewer/$p" started 2> /dev/null)"
  if [ -z "$e" ] && is_num "$r" && [ "$r" -ge "$s" ]; then kv_set "$STATE/reviewer/$p" ended "$(now)"; fi
  if ! folder_refused "$p"; then   # else the app's dispatch does both
    msgs_reply_check "$p"   # also when the run stopped before its reviewer end (3.0.66)
    fire_tend "$p"          # a message that came meanwhile: at once, not at the next dispatch (3.0.144)
  fi
  [ "$was" != 1 ] || reviewer_local_total "$p" "$s"   # once: a turn stopped as too long was counted then
}

cmd_reviewer_runner() {  # reviewer runner <project> [local|cloud] [--minute M]
  local p="${1:-}" v="${2:-}" m=""
  need_proj "$p"
  [ "${3:-}" = --minute ] && m="${4:-}"
  if [ -z "$v" ]; then echo "$(reviewer_runner "$p") minute=$(reviewer_minute "$p")"; return 0; fi
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "the reviewer's runner is set on the Mac"
  case "$v" in local|cloud) ;; *) die "reviewer runner <project> local|cloud [--minute M]" ;; esac
  # both looked at first, and both in one write (3.0.146: a minute of 60 was refused after the runner had changed; "08" was 0)
  if [ "${3:-}" = --minute ]; then { is_num "$m" && m=$((10#$m)) && [ "$m" -lt 60 ]; } || die "--minute: 0-59"; fi
  mkdir -p "$STATE/projset"
  if [ -n "$m" ]; then kv_must "$(projset_file "$p")" runner "$v" runner_minute "$m"; else kv_must "$(projset_file "$p")" runner "$v"; fi
  log_ev REVIEWER-RUNNER "project=$p runner=$v"
  echo "REVIEWER $p runs $( [ "$v" = local ] && echo "on $(plat_machine) at :$(printf '%02d' "$(reviewer_minute "$p")") of every reviewer hour (pause its scheduled task)" || echo "as a scheduled task in Claude's cloud")"
}
