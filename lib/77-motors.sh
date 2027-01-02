# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). motors.

# ---- motors (M1, 5 Dec 2026, architecture §6; the owner 15:32 and 15:54: is Claude a must for the
# first install, can the roles be the other way round, "set the install up to work with other models").
# A motor is an AI command-line tool that does one role of a project's work: its executor (the tasks), its reviewer,
# its second opinion, its auditor. Each has an adapter here: its command, how it says it is logged in, whether a guard
# stops a step before it runs (Claude Code's PreToolUse hook, architecture §5; agy's workspace hook, M3) and the roles it
# can take in this version. Since 3.0.99 (the owner, 6 Dec 16:54: "why must Codex be the auditor … maybe a user
# wants to develop with Codex and audit with Claude Code") every role is chosen per project among the motors that can take
# it; a motor with no guard is no longer switched off for the whole machine (CODEX_EXECUTOR, CODEX_REVIEWER are gone):
# choosing it for a project is the owner's consent, and the app says what that leaves out before it is set.
MOTOR_NAMES="claude codex agy"
motor_known() { case " $MOTOR_NAMES " in *" ${1:-} "*) [ -n "${1:-}" ] ;; *) return 1 ;; esac; }
motor_label() { case "$1" in claude) echo "Claude Code" ;; codex) echo Codex ;; agy) echo "Antigravity CLI" ;; *) echo "$1" ;; esac; }
motor_bin() {
  case "$1" in
    claude) claude_bin ;;
    codex) codex_bin 2> /dev/null ;;
    agy) if [ -n "${FLARMONY_MOUNT_ROOT:-}" ] || [ "${MOTOR_CACHED:-}" = 1 ]; then
           if [ -x "${FLARMONY_AGY:-/nonexistent}" ]; then echo "$FLARMONY_AGY"; else head -n 1 "$STATE/agy_bin" 2> /dev/null | grep .; fi
         else agy_bin 2> /dev/null; fi ;;
    *) return 1 ;;
  esac
}
motor_guarded() {  # a check before each step (protected files, other projects, production): Claude Code's hook; agy's
  # workspace hook once its probe passed for the version here (M3)
  case "$1" in claude) return 0 ;; agy) [ "$(agy_state)" = ready ] ;; *) return 1 ;; esac
}
motor_roles() {  # what it can do in this version (3.0.99: Claude Code and agy give second opinions, agy audits)
  case "$1" in
    claude) echo "executor reviewer second-opinion auditor" ;;
    codex) echo "executor reviewer second-opinion auditor appraisal" ;;
    agy) echo "executor second-opinion auditor" ;;
  esac
}
motor_can() { case " $(motor_roles "$1") " in *" $2 "*) return 0 ;; *) return 1 ;; esac; }   # motor_can <motor> <role>
motor_install_hint() {
  case "$1" in
    claude) echo "install Claude Code (docs.claude.com/en/docs/claude-code), log in once (claude), then: flarmony init" ;;
    codex) echo "install Codex (npm install -g @openai/codex), log in once (codex login), then: flarmony init" ;;
    agy) echo "install the Antigravity CLI (antigravity.google/cli), sign in once (agy), then: flarmony _agy-probe" ;;
  esac
}
motor_login_hint() { case "$1" in claude) echo "claude auth login" ;; codex) echo "codex login" ;; agy) echo "agy (sign in once in a terminal), then: flarmony _agy-probe --again" ;; esac; }
motor_login() {  # motor_login <motor>: "in <the login's end, epoch, or ->", "out", "missing" or "unknown"
  case "$1" in claude) claude_auth ;; codex) codex_auth ;; agy) agy_auth ;; *) echo unknown ;; esac
}

# ---- a motor's interpreter (3.0.85). An AI tool installed with npm (`npm install -g @openai/codex`, an older Claude Code)
# is a script that starts "#!/usr/bin/env node": the dispatch job's short PATH (launchd, systemd, the Windows task) may
# hold no node, and then every run of it would end at once. Where the owner's PATH is (`init`, `scheduler install`
# from their terminal), the folders of such interpreters are kept in $STATE/guard/path.extra (a folder no run may
# write: both sandboxes deny it); bin/flarmony puts them after the PATH it has, never before it.
motor_interp() {  # motor_interp <command>: what a "#!/usr/bin/env X" script needs (X), else nothing
  local l
  [ -f "$1" ] || return 0
  l="$(head -n 1 "$1" 2> /dev/null | LC_ALL=C tr -d '\000' | LC_ALL=C cut -c1-200)"   # C for cut too: a binary in a UTF-8 locale (3.0.103: macOS cut said "Illegal byte sequence")
  case "$l" in
    '#!'*/env\ *) l="${l#*/env }"; l="${l#-S }"; printf '%s\n' "${l%% *}" ;;
  esac
}
motor_path_record() {  # keep the folders of the interpreters the motors here need; prints them (a:b), or nothing
  local m b i w d l=""
  for m in $MOTOR_NAMES; do
    b="$(motor_bin "$m")" || continue
    i="$(motor_interp "$b")"; [ -n "$i" ] || continue
    w="$(command -v "$i" 2> /dev/null)" || continue
    d="$(dirname "$w")"
    case ":/usr/bin:/bin:/usr/sbin:/sbin:$l:" in *":$d:"*) ;; *) l="$l${l:+:}$d" ;; esac
  done
  mkdir -p "$STATE/guard"
  if [ -n "$l" ]; then printf '%s\n' "$l" | put_whole "$STATE/guard/path.extra" || return 1; else rm -f "$STATE/guard/path.extra"; fi
  printf '%s' "$l"
}
motor_interp_missing() {  # motor_interp_missing <motor>: the interpreter its script needs that the dispatch job may not
  # find (the usual folders and the kept ones), else fails
  local b i d rest
  b="$(motor_bin "$1")" || return 1
  i="$(motor_interp "$b")"; [ -n "$i" ] || return 1
  rest="$(plat_job_path):$(head -n 1 "$STATE/guard/path.extra" 2> /dev/null):"
  while [ -n "$rest" ]; do
    d="${rest%%:*}"; rest="${rest#*:}"
    [ -n "$d" ] && [ -x "$d/$i" ] && return 1
  done
  echo "$i"
}

codex_auth_file() { printf '%s/codex_auth' "$STATE"; }
codex_auth_refresh() {  # `codex login status`: "Logged in using ChatGPT" (or an API key) and exit 0; "Not logged in" and
  # exit 1. Kept in $STATE/codex_auth: state=in|out|missing|unknown (unknown: a Codex without the command), checked=<epoch>
  local cb o rc st=unknown f
  f="$(codex_auth_file)"; mkdir -p "$STATE"
  if ! cb="$(codex_bin 2> /dev/null)"; then st=missing
  # asked only of a Codex whose help lists login (as claude auth, W1: anything else could start a session)
  elif "$cb" --help < /dev/null 2>&1 | grep -qE '^[[:space:]]+login[[:space:]]'; then
    o="$("$cb" login status < /dev/null 2>&1)"; rc=$?
    case "$o" in
      *"Not logged in"*) st=out ;;
      *"Logged in"*) st=in ;;
      *) [ "$rc" = 0 ] && st=in ;;
    esac
  fi
  printf 'state=%s\nchecked=%s\n' "$st" "$(now)" > "$f.tmp.$$" && mv "$f.tmp.$$" "$f"
  rm -f "$f.tmp.$$"
}
codex_auth() {  # as claude_auth: asked each time on the machine, read from its last answer in a mounted view (and with
  # MOTOR_CACHED=1: the snapshot an app reads every few seconds starts no codex)
  local s
  [ -n "${FLARMONY_MOUNT_ROOT:-}" ] || [ "${MOTOR_CACHED:-}" = 1 ] || codex_auth_refresh
  s="$(kv_get "$(codex_auth_file)" state 2> /dev/null)"
  case "$s" in in) echo "in -" ;; out|missing) echo "$s" ;; *) echo unknown ;; esac
}

role_motor() {  # role_motor <project> executor|reviewer: the motor that does it here (its auditor: proj_auditor)
  case "$2" in
    executor) agent_of "$1" ;;
    reviewer) reviewer_motor "$1" ;;
    *) return 1 ;;
  esac
}
proj_exec_model() {  # proj_exec_model <project> <motor>: the model the owner chose for the project's tasks on that motor, or
  # nothing (3.0.133, the owner 30 Dec 2026: "we choose a model for the auditor, why not for who does the task"). With
  # none the reviewer chooses per task ("Model:" in the prompt, Claude Code only), else the tool's own default. A model
  # is kept with the motor it was chosen for: Claude's never goes to Codex, and it is there again when the motor is
  local m w
  kv_get_v m "$STATE/projset/$1" executor_model; kv_get_v w "$STATE/projset/$1" executor_model_for
  [ -z "$m" ] || [ "$w" != "$2" ] || printf '%s\n' "$m"
  return 0
}
# ---- the models a role can be given (3.0.136; the owner, 30 Dec 2026: "for Codex it even says astra 6.2, for Claude only
# opus"). Codex keeps the list of its own picker on this machine (audit_models). Claude Code has no command and no file
# that lists its models, so the versions in use are here, each with the Claude Code it needs ("-": no newer than any in
# use; code.claude.com/docs/en/model-config and its changelog, 30 Dec 2026). A new model is added here with a release;
# any other name can be typed. The aliases come first: each is the newest of its family that this Claude Code knows.
CLAUDE_ALIASES="opus sonnet haiku fable"
CLAUDE_MODELS="claude-opus-5-6 2.1.354
claude-opus-5-5 -
claude-sonnet-5-6 2.1.354
claude-sonnet-5-5 -
claude-haiku-5-5 2.1.293
claude-fable-5-2 2.1.321"
ver_ge() {  # ver_ge <a> <b>: version a (1.2.3) is b or newer
  local a="$1." b="$2." x y
  while [ -n "$a$b" ]; do
    x="${a%%.*}"; y="${b%%.*}"; a="${a#*.}"; b="${b#*.}"
    is_num "$x" || x=0; is_num "$y" || y=0
    [ "$x" -eq "$y" ] || { [ "$x" -gt "$y" ]; return; }
  done
  return 0
}
claude_version() {  # this machine's Claude Code (2.1.326), or nothing; asked once per installed binary
  local cb f="$STATE/claude_version" key v
  if [ -z "${FLARMONY_MOUNT_ROOT:-}" ] && cb="$(claude_bin)"; then
    key="$(printf '%s %s' "$cb" "$(mtime "$cb")" | tr '=' '_')"
    if [ "$(kv_get "$f" key 2>/dev/null)" != "$key" ]; then
      v="$("$cb" --version < /dev/null 2>/dev/null | head -n 1 | sed -n 's/^\([0-9][0-9.]*\).*/\1/p')"
      mkdir -p "$STATE"
      if [ -n "$v" ]; then kv_set "$f" version "$v" key "$key"; else echo ""; return 0; fi   # it did not say: asked again (3.0.146)
    fi
  fi
  kv_get "$f" version 2>/dev/null
}
cmd_models() {  # models claude|codex: M|<model>|alias|-, M|<model>|ok|-, or M|<model>|old|<the Claude Code it needs>;
  # then V|<this machine's version>, when known (Claude Code)
  local m need v
  case "${1:-}" in
    codex) audit_models | sed 's/$/|ok|-/' ;;
    claude)
      v="$(claude_version)"
      for m in $CLAUDE_ALIASES; do printf 'M|%s|alias|-\n' "$m"; done
      while read -r m need; do
        if [ "$need" = - ] || [ -z "$v" ] || ver_ge "$v" "$need"; then printf 'M|%s|ok|-\n' "$m"; else printf 'M|%s|old|%s\n' "$m" "$need"; fi
      done <<EOF_CM
$CLAUDE_MODELS
EOF_CM
      [ -z "$v" ] || printf 'V|%s\n' "$v" ;;
    *) die "usage: flarmony models claude|codex" ;;
  esac
}

reviewer_motor() {  # reviewer_motor <project>: claude, or codex where the owner set it (M2; 3.0.99 without a switch of
  # its own). On this machine only: a reviewer in Claude's cloud is Claude
  case "$(projset_get "$1" reviewer)" in
    codex) if [ "$(reviewer_runner "$1")" = local ]; then echo codex; else echo claude; fi ;;
    *) echo claude ;;
  esac
}
motors_in_use() {  # the motors the projects' executors and reviewers need on this machine, one a line; with no project
  # yet, what a new one starts on: EXECUTOR_DEFAULT and REVIEWER_DEFAULT (3.0.112: Claude Code always, so a Codex-only
  # Windows install read "ERROR claude not found" from its first doctor)
  local p l=""
  for p in $(proj_names); do
    l="$l $(role_motor "$p" executor)"
    [ "$(reviewer_runner "$p")" != local ] || l="$l $(role_motor "$p" reviewer)"   # one in Claude's cloud needs nothing here (3.0.146)
  done
  [ -n "$l" ] || l="${EXECUTOR_DEFAULT:-claude} ${REVIEWER_DEFAULT:-claude}"
  # shellcheck disable=SC2086  # one word a motor
  printf '%s\n' $l | sort -u
}
motor_in_use() { motors_in_use | grep -qx "$1"; }
motor_roles_table() {  # each project's motor in each role, one line each: "<executor> <reviewer> <second> <auditor>
  # <appraisal interval or ->" (drills left out); read once for all the motors (the snapshot asks every few seconds)
  local p a
  for p in $(proj_names); do
    [ "$p" = drill ] && continue
    a="$(projset_get "$p" appraise)"
    printf '%s %s %s %s %s\n' "$(role_motor "$p" executor)" "$(role_motor "$p" reviewer)" "$(second_motor "$p")" "$(proj_auditor "$p")" "${a:--}"
  done
}
motor_uses() {  # motor_uses <motor> [roles table]: how many projects it does each role for here, "executor:N reviewer:N
  # second:N auditor:N appraisal:N" (appraisal: the projects Codex appraises on a schedule)
  local t="${2-}" more=0
  [ $# -ge 2 ] || t="$(motor_roles_table)"
  printf '%s\n' "$t" | awk -v m="$1" -v more="$more" '
    NF >= 5 { if ($1 == m) e++; if ($2 == m) r++; if ($3 == m) s++; if ($4 == m) a++; if (m == "codex" && $5 != "-") p++ }
    END { printf "executor:%d reviewer:%d second:%d auditor:%d appraisal:%d\n", e, r, s, a, p + more }'
}
motor_side_use() {  # motor_side_use <motor>: what else it does here (audits, second opinions, appraisals), space-separated;
  # fails when nothing
  local u l=""
  u=" $(motor_uses "$1") "
  case "$u" in *" auditor:0 "*) ;; *) l="$l audits" ;; esac
  case "$u" in *" second:0 "*) ;; *) l="$l second-opinions" ;; esac
  case "$u" in *" appraisal:0 "*) ;; *) l="$l appraisals" ;; esac
  [ -n "$l" ] || return 1
  printf '%s' "${l# }"
}

motor_login_text() {  # motor_login_text <motor>: its login in a few words, for init, doctor and `flarmony motors`
  local a e
  a="$(motor_login "$1")"
  case "$a" in
    in\ -) echo "logged in" ;;
    in\ *) e="${a#in }"
      if is_num "$e" && [ "$e" -le "$(now)" ]; then echo "the login has ended"; else echo "logged in (the login ends $(fmt_day "$(login_from "$1" "$e")"))"; fi ;;
    out) echo "not logged in" ;;
    missing) echo "not found" ;;
    *) echo "its login could not be read" ;;
  esac
}

cmd_motors() {  # motors [--records]: each motor here (command, login, guard, what it can do) and each project's roles
  local m b a e r g p ex rv au rt
  if [ "${1:-}" = --records ]; then
    rt="$(motor_roles_table)"
    # M|motor|label|command or -|in|out|missing|unknown|login end (epoch) or -|guard yes|no|roles|in use yes|no
    #   |what it does here (3.0.99: motor_uses, "executor:N reviewer:N second:N auditor:N appraisal:N")
    # R|project|executor|reviewer|auditor (owner|<AI>|off)|its own auditor setting (- : none)|reviewer runner
    #   |second opinion (off|<AI>, 3.0.99)|audit share (percent, 3.0.99)
    for m in $MOTOR_NAMES; do
      b="$(motor_bin "$m")" || b=-; a="$(motor_login "$m")"; e=-
      case "$a" in in\ *) e="${a#in }"; a=in; is_num "$e" && e="$(login_from "$m" "$e")" ;; esac   # 3.0.128: the earliest day
      motor_guarded "$m" && g=yes || g=no
      motor_in_use "$m" && r=yes || r=no
      printf 'M|%s|%s|%s|%s|%s|%s|%s|%s|%s\n' "$m" "$(motor_label "$m")" "$b" "$a" "$e" "$g" "$(motor_roles "$m")" "$r" "$(motor_uses "$m" "$rt")"
    done
    for p in $(proj_names); do
      a="$(projset_get "$p" auditor)"
      printf 'R|%s|%s|%s|%s|%s|%s|%s|%s\n' "$p" "$(role_motor "$p" executor)" "$(role_motor "$p" reviewer)" "$(proj_auditor "$p")" "${a:--}" "$(reviewer_runner "$p")" "$(second_motor "$p")" "$(proj_audit_pct "$p")"
    done
    return 0
  fi
  [ "${1:-}" = "" ] || die "usage: flarmony motors [--records]"
  for m in $MOTOR_NAMES; do
    if b="$(motor_bin "$m")"; then b="$b; $(motor_login_text "$m")"; else b="not found"; fi
    if motor_guarded "$m"; then g="Flarmony checks each step before it runs"
    elif [ "$m" = agy ]; then g="Flarmony's check is not proven on this version: no run starts on it (flarmony _agy-probe)"
    else g="Flarmony cannot check its steps before they run (its own sandbox only)"; fi
    printf '%-7s %s: %s; %s; can be: %s%s\n' "$m" "$(motor_label "$m")" "$b" "$g" \
      "$(motor_roles "$m" | sed 's/ /, /g')" "$(motor_in_use "$m" && echo "; in use here")"
  done
  for p in $(proj_names); do
    ex="$(role_motor "$p" executor)"; rv="$(role_motor "$p" reviewer)"; au="$(proj_auditor "$p")"
    [ "$au" = off ] || au="$au, $(proj_audit_pct "$p")% of its accepted tasks"
    printf '%s: executor %s, reviewer %s, second opinion %s, auditor %s\n' "$p" "$ex" "$rv" "$(second_motor "$p")" "$au"
  done
  return 0
}

# ---- a motor asked for text only (3.0.99): the auditor and the second opinion of Claude Code and the Antigravity CLI.
# The whole input is in the prompt; the run has no tool at all, in an empty temporary folder, so it reads and writes
# nothing: Claude Code with --tools "" (no MCP server, no slash command; M2's auditor); agy with a hook in that folder
# that denies every call, as its probe proved for the version here (a deny holds while every permission is granted).
# Codex keeps its own read-only runs (audit_run_codex, the second opinion in the project with git).
TEXT_MAX_BYTES=400000   # agy takes its prompt as an argument: well under the 1 MB a macOS command line may carry
case "$(plat_os)" in macos) ;; *) TEXT_MAX_BYTES=120000 ;; esac   # Linux and WSL take at most 128 KB in one argument (3.0.146)
motor_text_start() {  # motor_text_start <motor> <folder> <prompt file> <out file> <model> <KEY> <command> [args…]
  # starts it in the background and prints its pid, or why not (and fails). When it ends <out file> holds its answer, or
  # "<KEY>: failed (<motor> exit N)" and its last words, and `flarmony <command> [args…]` is called. The folder is the run's own (empty
  # but for the prompt file): the caller removes it afterwards.
  local m="$1" d="$2" pf="$3" out="$4" model="$5" key="$6" b
  shift 6
  case "$m" in
    claude)
      b="$(claude_bin)" || { echo claude-not-found; return 1; }
      claude_has_notools "$b" || { echo claude-has-no-tools-flag; return 1; }
      # shellcheck disable=SC2016  # the inner script expands its own variables
      FL_BIN="$b" FL_DIR="$d" FL_PF="$pf" FL_OUT="$out" FL_MODEL="$model" FL_KEY="$key" FL_SELF="$SELF" \
        nohup /bin/bash -c 'end=("$@"); cd "$FL_DIR" || exit 66
          set -- -p --tools "" --strict-mcp-config --disable-slash-commands --output-format text
          [ -n "$FL_MODEL" ] && set -- "$@" --model "$FL_MODEL"
          "$FL_BIN" "$@" < "$FL_PF" > "$FL_OUT.tmp" 2> /dev/null; rc=$?
          if [ "$rc" = 0 ] && [ -s "$FL_OUT.tmp" ]; then mv "$FL_OUT.tmp" "$FL_OUT" || { sleep 2; cp "$FL_OUT.tmp" "$FL_OUT" || exit 74; }; else { printf "%s: failed (claude exit %s)\n" "$FL_KEY" "$rc"; tail -n 5 "$FL_OUT.tmp" 2> /dev/null; } > "$FL_OUT"; rm -f "$FL_OUT.tmp"; fi
          "$FL_SELF" "${end[@]}"' _ "$@" > /dev/null 2>&1 < /dev/null &
      echo "$!" ;;
    agy)
      b="$(agy_bin 2> /dev/null)" || { echo agy-not-found; return 1; }
      [ "$(agy_state)" = ready ] || { echo agy-check-unproven; return 1; }   # its deny is what the probe proved
      motor_held agy && { echo agy-limit; return 1; }
      [ "$(wc -c < "$pf" | tr -d ' ')" -le "$TEXT_MAX_BYTES" ] || { head -c "$TEXT_MAX_BYTES" "$pf" | sed '$d' > "$pf.cut" && mv "$pf.cut" "$pf"; }
      case "$d" in *[!A-Za-z0-9._/+-]*) echo agy-folder-name; return 1 ;; esac   # its path goes into the hook's command
      mkdir -p "$d/ws/.agents" || { echo agy-folder; return 1; }
      printf '#!/bin/sh\ncat > /dev/null\nprintf "{\\"decision\\": \\"deny\\", \\"reason\\": \\"Flarmony: this run has no tools; answer from the prompt alone\\"}\\n"\nexit 0\n' > "$d/deny.sh"
      printf '{\n  "flarmony-text": {\n    "PreToolUse": [\n      { "matcher": "", "hooks": [ { "type": "command", "command": "/bin/sh %s/deny.sh", "timeout": 20 } ] }\n    ]\n  }\n}\n' \
        "$d" > "$d/ws/.agents/hooks.json" || { echo agy-folder; return 1; }
      # shellcheck disable=SC2016  # the inner script expands its own variables
      FL_BIN="$b" FL_DIR="$d" FL_PF="$pf" FL_OUT="$out" FL_KEY="$key" FL_SELF="$SELF" \
        nohup /bin/bash -c 'end=("$@"); cd "$FL_DIR/ws" || exit 66
          "$FL_BIN" -p "$(cat "$FL_PF")" --dangerously-skip-permissions --disable-slash-commands --print-timeout 900s < /dev/null > "$FL_OUT.tmp" 2> /dev/null; rc=$?
          # an answer (it starts with its key) may speak of a login of its own (3.0.146)
          if ! grep -q "^[*#_ ]*$FL_KEY" "$FL_OUT.tmp" 2> /dev/null && grep -qi "authentication required\|not logged in\|please sign in\|login required" "$FL_OUT.tmp" 2> /dev/null; then rc=77; fi
          if [ "$rc" = 0 ] && [ -s "$FL_OUT.tmp" ]; then mv "$FL_OUT.tmp" "$FL_OUT" || { sleep 2; cp "$FL_OUT.tmp" "$FL_OUT" || exit 74; }; else { printf "%s: failed (agy exit %s)\n" "$FL_KEY" "$rc"; tail -n 5 "$FL_OUT.tmp" 2> /dev/null; } > "$FL_OUT"; rm -f "$FL_OUT.tmp"; fi
          "$FL_SELF" "${end[@]}"' _ "$@" > /dev/null 2>&1 < /dev/null &
      echo "$!" ;;
    *) echo "$m-has-no-text-adapter"; return 1 ;;
  esac
}
