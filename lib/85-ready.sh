# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). ready.

# ---- can the loop run here? (W1, 5 Dec 2026, the clean-install test on a new Ubuntu: doctor said "0 errors" while
# nothing could run — no claude, a dispatch job that never started, no sandbox tools — project add promised a setup
# that never came, and the reviewer ended in a second with nothing in the events to say why. "Executors never wait
# silently": every one of these is now said by doctor, init, project add, the hourly health (the app, the digest) and
# the run's own end event.)

claude_auth_file() { printf '%s/claude_auth' "$STATE"; }
claude_auth_refresh() {  # `claude auth status` (JSON): logged in, and when the login ends. Kept in $STATE/claude_auth:
  # state=in|out|missing|unknown (unknown: a Claude Code without the command), ends=<epoch or empty>, from=<the
  # earliest it may end, epoch or empty>, checked=<epoch>
  local cb o st=unknown ends="" from="" e f
  f="$(claude_auth_file)"; mkdir -p "$STATE"
  if ! cb="$(claude_bin)"; then st=missing
  elif claude_has_auth "$cb"; then
    o="$("$cb" auth status 2> /dev/null)"
    case "$o" in *'"loggedIn": true'*|*'"loggedIn":true'*) st=in ;; *'"loggedIn": false'*|*'"loggedIn":false'*) st=out ;; esac
    e="$(printf '%s\n' "$o" | sed -n 's/.*"loginExpiresAt": *"\{0,1\}\([^",}]*\)"\{0,1\}.*/\1/p' | head -n 1)"
    case "$e" in
      null|"") ;;
      *[!0-9]*) ends="$(plat_epoch_of "$e")" ;;
      *) if [ "${#e}" -ge 13 ]; then ends=$(( e / 1000 )); else ends="$e"; fi ;;   # milliseconds or seconds
    esac
    # 3.0.128 (28 Dec: the app said 4 January, Claude Code's own warning "between 2027-01-01 and 2027-01-04"): the JSON
    # has only the latest day it may end; the earliest is in --text (Claude Code 2.1.318), on its "Sign-in" line
    if [ "$st" = in ] && is_num "$ends"; then
      o="$("$cb" auth status --text 2> /dev/null | grep -m 1 '^[^A-Za-z]*Sign-in ')"
      case "$o" in
        *"any day now"*|*"may have ended"*) from="$(now)" ;;
        *)
          e="$(printf '%s\n' "$o" | sed -n 's/^[^0-9]*\([0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]\).*/\1/p')"
          e="$(plat_epoch_of "${e}T00:00:00Z")" && is_num "$e" && from=$(( e - TZ_OFFSET_SEC )) ;;   # that day begins, here
      esac
      # the same day, or later than the last one: one date is enough
      is_num "$from" && { [ "$from" -ge "$ends" ] || [ "$(fmt_day "$from")" = "$(fmt_day "$ends")" ]; } && from=""
    fi
  fi
  printf 'state=%s\nends=%s\nfrom=%s\nchecked=%s\n' "$st" "$ends" "$from" "$(now)" > "$f.tmp.$$" && mv "$f.tmp.$$" "$f"
  rm -f "$f.tmp.$$"
}
claude_auth() {  # claude_auth: "in <ends or ->", "out", "missing" or "unknown"; asked each time on the machine (a new
  # login shows at once), read from its last answer in a mounted view
  local f s c
  f="$(claude_auth_file)"
  [ -n "${FLARMONY_MOUNT_ROOT:-}" ] || [ "${MOTOR_CACHED:-}" = 1 ] || claude_auth_refresh   # M5: the snapshot reads it
  s="$(kv_get "$f" state 2> /dev/null)"
  case "$s" in
    in) c="$(kv_get "$f" ends 2> /dev/null)"; echo "in ${c:--}" ;;
    out|missing) echo "$s" ;;
    *) echo unknown ;;
  esac
}
login_days_left() {  # login_days_left <ends epoch>: whole days, rounded down
  echo $(( ($1 - $(now)) / 86400 ))
}
login_from() {  # login_from <motor> <its login's end>: the earliest it may end (3.0.128: Claude Code names two days and
  # asks for a new login before the first), as claude_auth_refresh kept it; else that end. Warnings count from it; that
  # a login has ended is said only after the last day
  local f=""
  [ "$1" = claude ] && f="$(kv_get "$(claude_auth_file)" from 2> /dev/null)"
  if is_num "$f" && [ "$f" -lt "$2" ]; then echo "$f"; else echo "$2"; fi
}

loop_blockers() {  # what keeps the loop from running here, one "what|how" a line (nothing: it can run)
  local a e d m t n u
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || return 0
  # each motor the projects' roles need here (M1: Claude Code, or Codex as a project's executor), found and logged in
  u="$(motors_in_use)"
  for m in $u; do
    a="$(motor_login "$m")"
    case "$a" in
      missing) echo "$m not found|$(motor_install_hint "$m")" ;;
      out) echo "$(motor_label "$m") is not logged in|$(motor_login_hint "$m")" ;;
      in\ *)
        e="${a#in }"
        if is_num "$e" && [ "$e" -le "$(now)" ]; then echo "the $(motor_label "$m") login has ended|$(motor_login_hint "$m")"; fi ;;
    esac
  done
  # Claude Code's own sandbox (bubblewrap and socat on Linux; WSL 2): only where Claude Code runs
  case " $(printf '%s' "$u" | tr '\n' ' ') " in
    *" claude "*)
      if plat_wsl && [ "$(wsl_version)" = 1 ]; then echo "WSL 1 has no sandbox for Claude Code|wsl --set-version $(wsl_distro) 2 (in PowerShell)"; fi
      m="$(plat_sandbox_missing | tr '\n' ' ' | sed 's/ $//')"
      [ -n "$m" ] && echo "Claude Code's sandbox needs $m|$(plat_install_hint "$m")" ;;
  esac
  if [ "${FLARMONY_ASSUME_SCHEDULER:-}" = running ]; then :   # tests: a machine whose dispatch job runs
  elif ! sched_installed; then echo "the dispatch job is not installed|flarmony scheduler install"
  elif ! sched_active; then
    case "$(plat_scheduler)" in
      systemd) echo "the dispatch job is installed but not running (no systemd user manager?)|$(plat_sched_hint)" ;;
      *) echo "the dispatch job is installed but not running|$(plat_sched_hint)" ;;
    esac
  else
    # it runs: the dispatch wrote its time lately (a new install: its first run within ten minutes of init)
    t="$(head -n 1 "$STATE/dispatch.last" 2> /dev/null)"; n="$(now)"; d=$(( DISPATCH_SEC * 3 )); [ "$d" -ge 600 ] || d=600
    if is_num "$t"; then
      [ $(( n - t )) -gt "$d" ] && echo "the dispatch has not run for $(fmt_dur $(( n - t )))|flarmony scheduler install (and flarmony doctor)"
    else
      t="$(grep ' INIT ' "$LOG" 2> /dev/null | tail -n 1 | sed 's/.* t=\([0-9]*\) .*/\1/')"
      is_num "$t" && [ $(( n - t )) -gt "$d" ] && echo "the dispatch has never run|flarmony scheduler install (and flarmony doctor)"
    fi
  fi
  return 0
}

ready_note() {  # after project add and setup: what keeps it from starting here (W1, 5 Dec: a clean install promised a
  # setup "within minutes" while nothing could start)
  local l
  while IFS= read -r l; do
    [ -n "$l" ] && echo "NOT YET: ${l%%|*}: ${l#*|}"
  done <<EOF_LB
$(loop_blockers)
EOF_LB
  return 0
}

fail_why() {  # fail_why <log>: why a run ended at once, in a word, else nothing (W1; only for a nonzero exit)
  local l
  [ -f "$1" ] || return 0
  l="$(grep -m 1 -E 'sandbox required but unavailable|Not logged in|Please run /login|Invalid API key|OAuth token has expired|authentication required|^Error: ' "$1" 2> /dev/null)"
  case "$l" in
    "") ;;
    *"sandbox required but unavailable"*) echo sandbox-unavailable ;;
    *"Not logged in"*|*"Please run /login"*|*"Invalid API key"*|*"OAuth token has expired"*|*"authentication required"*) echo not-logged-in ;;
    *) clean "$(printf '%s' "${l#Error: }" | cut -c1-60)" ;;
  esac
}

doctor_loop() {  # doctor's part: the loop can run here (ok/bad/wrn are cmd_doctor's)
  local a e b d l p m
  if [ -n "${FLARMONY_MOUNT_ROOT:-}" ]; then inf "loop: claude, its login and the dispatch job are checked by the machine's own doctor"; return 0; fi
  # WSL (W1): which, and the projects on WSL's own disk (/mnt/c is slow, and git's file modes break there)
  if plat_wsl; then
    inf "wsl: WSL $(wsl_version), $(wsl_distro); the dispatch job is a Windows scheduled task"
    case "$ROOT" in /mnt/[a-z]/*) wrn "$ROOT is on a Windows drive: keep Flarmony on WSL's own disk (~/flarmony)" ;; esac
    for p in $(proj_names); do
      case "$(proj_path "$p")" in /mnt/[a-z]/*) wrn "$p: on a Windows drive ($(proj_path "$p")): slow, and git's file modes break there; move it under ~/" ;; esac
    done
  fi
  # each motor (M1): its login; one a role needs here and cannot run is an ERROR below (loop_blockers)
  for m in $MOTOR_NAMES; do
    a="$(motor_login "$m")"
    case "$a" in
      in\ *)
        e="${a#in }"
        if is_num "$e"; then
          b="$(login_from "$m" "$e")"; d="$(login_days_left "$b")"
          if [ "$e" -le "$(now)" ]; then :   # loop_blockers says it
          elif [ "$d" -ge 7 ]; then ok "$m: logged in (the login ends $(fmt_day "$b"))"
          elif [ "$b" = "$e" ]; then wrn "$m: logged in, but the login ends in $d day(s) ($(fmt_day "$e")): $(motor_login_hint "$m") before then"
          elif [ "$d" -lt 1 ]; then wrn "$m: logged in, but the login may end any time now ($(fmt_day "$e") at the latest): $(motor_login_hint "$m")"
          else wrn "$m: logged in, but the login may end in $d day(s) ($(fmt_day "$b"), $(fmt_day "$e") at the latest): $(motor_login_hint "$m") before then"; fi
        else ok "$m: logged in"; fi ;;
      unknown)
        case "$m" in
          claude) inf "claude: its login could not be read (claude auth status: a Claude Code before 2.1?)" ;;
          agy) inf "agy: its login is known only after a run or the probe (agy has no command that says it): flarmony _agy-probe" ;;
          *) inf "$m: its login could not be read ($m login status)" ;;
        esac ;;
      out)   # one a role needs is an ERROR (loop_blockers); one only the audit or a second opinion uses, a warning
        motor_in_use "$m" && continue
        if l="$(motor_side_use "$m")"; then wrn "$m: not logged in: its $l fail until then: $(motor_login_hint "$m")"
        else inf "$m: not logged in ($(motor_login_hint "$m"))"; fi ;;
    esac
  done
  # switches gone in 3.0.99 (each project chooses its motors): left in policy.conf, they do nothing
  grep -Eq '^[[:space:]]*CODEX_(EXECUTOR|REVIEWER)=' "$CONF_DIR/policy.conf" 2> /dev/null &&
    inf "policy.conf: CODEX_EXECUTOR and CODEX_REVIEWER do nothing since 3.0.99 (each project chooses its motors on its Settings tab, or: flarmony project set <p> executor|reviewer …)"
  # one installed with npm: its interpreter where the dispatch job runs (3.0.85)
  for m in $(motors_in_use); do
    l="$(motor_interp_missing "$m")" && wrn "$m is a $l script, and the dispatch job may not find $l: flarmony scheduler install (from a terminal where $m works)"
  done
  l="$(for p in $(proj_names); do printf '%s %s/%s, ' "$p" "$(role_motor "$p" executor)" "$(role_motor "$p" reviewer)"; done | sed 's/, $//')"
  [ -n "$l" ] || l="no project yet; a new one starts on $(motor_label "${EXECUTOR_DEFAULT:-claude}"), its reviewer on $(motor_label "${REVIEWER_DEFAULT:-claude}")"
  inf "motors (executor/reviewer): $l (flarmony motors)"
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    bad "${l%%|*}: ${l#*|}"
  done <<EOF_LB
$(loop_blockers)
EOF_LB
  # a run that ended with a known reason, since the last one that went well (per project and kind)
  while read -r p k w; do
    [ -n "$w" ] && wrn "$p: its $k stopped ($w)"
  done <<EOF_FW
$(awk '
    function v(k,   i) { for (i = 4; i <= NF; i++) if (index($i, k "=") == 1) return substr($i, length(k) + 2); return "" }
    $3 == "REVIEWER-LOCAL-END" || $3 == "RUN-END" {
      k = v("project") " " ($3 == "RUN-END" ? "executor" : "reviewer")
      if (v("rc") == "0") delete W[k]; else if (v("why") != "") W[k] = v("why")
    }
    END { for (k in W) print k " " W[k] }' "$LOG" 2> /dev/null | sort)
EOF_FW
  return 0
}

# ---- WSL: the distribution stays up while work goes (W1, 3.0.78). WSL stops a distribution soon after its last session
# ends, and the runs a dispatch starts in the background are no session of their own: the Windows task starts this hold
# with every dispatch; it lives while a run or a local reviewer goes, and WSL_HOLD_IDLE_SEC after (one at a time).
work_going() {  # a headless run or a reviewer on this machine is going, or an audit, a second opinion, an appraisal (3.0.146:
  # WSL stopped under a long one)
  local p f
  for f in "$STATE"/audit/current "$STATE"/second.current "$STATE"/appraise/current "$STATE"/appraise/*/current "$STATE"/selftest/current; do
    [ -f "$f" ] && run_is_own "$f" && return 0
  done
  for p in $(proj_names); do
    run_active "$p" && return 0
    reviewer_local_runs "$p" && return 0
  done
  return 1
}
cmd_wsl_hold() {  # _wsl-hold
  local f="$STATE/wsl-hold.pid" o l idle=0 poll="${FLARMONY_WSL_HOLD_POLL:-30}" max="${FLARMONY_WSL_HOLD_IDLE:-$WSL_HOLD_IDLE_SEC}"
  plat_wsl || return 0
  o="$(head -n 1 "$f" 2> /dev/null)"
  # its own process (a start of WSL gives the numbers again); a dispatch that comes says so: what it starts is looked at
  # before this ends (3.0.146: it ended just as a run began)
  if is_num "$o" && [ "$o" != "$$" ] && kill -0 "$o" 2> /dev/null && { l="$(sed -n 2p "$f")"; [ -z "$l" ] || [ "$l" = "$(pid_started "$o")" ]; }; then : > "$f.again"; return 0; fi
  mkdir -p "$STATE"; printf '%s\n%s\n' "$$" "$(pid_started "$$")" > "$f"; rm -f "$f.again"
  while :; do
    if work_going; then idle=0
    elif [ "$idle" -ge "$max" ]; then { [ -f "$f.again" ] && [ "$(age "$f.again")" -lt 90 ]; } || break
    fi
    sleep "$poll"; idle=$(( idle + poll ))
  done
  [ "$(head -n 1 "$f" 2> /dev/null)" = "$$" ] && rm -f "$f" "$f.again"
  return 0
}
