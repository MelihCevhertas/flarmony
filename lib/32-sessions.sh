# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). sessions.

# ---------------------------------------------------------------------------------------------------- interactive sessions

# The app's "Executor'ı başlat" opens rollout/<p>/start_session.command in Terminal: claude inside a small zsh loop.
# A restart (the app's "Oturumu yenile", or SESSION_MAX_HOURS) ends claude at its first idle moment and the loop starts a
# fresh session in the same window: an empty context instead of the whole day's history. In headless and off mode the
# session is ended at its first idle moment and not started again. `flarmony dispatch` (launchd, every 2 min) does it.

sess_file() { echo "$STATE/sessions/$1"; }

session_pid() {  # session_pid <project>: pid of the project's Claude Code session (its scheduled_tasks.lock), if alive
  local lockf pid pp cwd
  pp="$(proj_path "$1")"; lockf="$pp/.claude/scheduled_tasks.lock"
  [ -f "$lockf" ] || return 1
  pid="$(sed -n 's/.*"pid":\([0-9]*\).*/\1/p' "$lockf" | head -n 1)"
  is_num "$pid" || return 1
  ps -p "$pid" -o command= 2>/dev/null | grep -qi claude || return 1
  # a lock left behind, its number now another project's Claude (3.0.143): the session works in this project's folder
  cwd="$(plat_pid_cwd "$pid")"
  if [ -n "$cwd" ] && ! [ "$cwd" -ef "$pp" ]; then case "$cwd/" in "$(cd "$pp" 2> /dev/null && pwd -P)"/*) ;; *) return 1 ;; esac; fi
  echo "$pid"
}

etime_sec() {  # etime_sec <pid>: seconds the process has been running
  local e d=0 a b c
  e="$(ps -p "$1" -o etime= 2>/dev/null | tr -d ' ')"
  [ -n "$e" ] || return 1
  case "$e" in *-*) d="${e%%-*}"; e="${e#*-}" ;; esac
  IFS=: read -r a b c <<EOF
$e
EOF
  if [ -n "${c:-}" ]; then echo $(( 10#$d * 86400 + 10#$a * 3600 + 10#$b * 60 + 10#$c ))
  else echo $(( 10#$d * 86400 + 10#$a * 60 + 10#${b:-0} )); fi
}

session_ours() {  # session_ours <project> <pid>: the session runs inside our start_session.command loop
  local w pp
  w="$(kv_get "$(sess_file "$1")" wrapper 2>/dev/null)"
  is_num "$w" || return 1
  pp="$(ps -p "$2" -o ppid= 2>/dev/null | tr -d ' ')"
  [ "$pp" = "$w" ]
}

session_idle() {  # session_idle <project>: not on a task, not holding the heavy lock, nothing of it left running
  local f rf lt
  f="$EXECS/$1"
  [ "$(kv_get "$f" state 2>/dev/null)" = working ] && return 1
  if [ "$(kv_get "$f" directive 2>/dev/null)" = TAKE ]; then  # between TAKE and task start
    lt="$(kv_get "$f" last_tick)"; is_num "$lt" && [ $(( $(now) - lt )) -lt 300 ] && return 1
  fi
  [ -d "$LOCK" ] && [ "$(field project "$(lock_line)")" = "$1" ] && return 1
  for rf in "$RESID/$1"__*; do [ -f "$rf" ] && [ "$(kv_get "$rf" project)" = "$1" ] && return 1; done   # not web__api's for web
  return 0
}

session_files() {  # session_files <project>: write rollout/<p>/start_session.command (rewritten every time)
  local p="$1" dir sq_path sq_self sq_dir sq_env sq_claude sh
  dir="$CONF_DIR/rollout/$p"
  sqz() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }
  sq_path="$(sqz "$(proj_path "$p")")"; sq_self="$(sqz "$SELF")"; sq_dir="$(sqz "$dir")"
  # what the window does not know by itself (3.0.143): this install's folders, the claude the headless runs use, and a
  # shell that is there (a Linux without zsh)
  sq_env="$(sched_env | while IFS= read -r sh; do printf 'export %s=%s; ' "${sh%%=*}" "$(sqz "${sh#*=}")"; done)"
  sq_claude="$(sqz "$(claude_bin 2> /dev/null)")"
  sh="$(plat_zsh)"; [ -x "$sh" ] || sh=/bin/bash
  cat <<CMD | put_whole "$dir/start_session.command" || return 1
#!$sh
# flarmony: the interactive executor session of "$p" (written by flarmony; do not edit).
# When flarmony restarts the session (the app's "Oturumu yenile", or every $SESSION_MAX_HOURS hours) claude ends at an idle
# moment and this loop starts a fresh one in this window. Quitting claude yourself ends the loop.
cd $sq_path || { echo "folder not found:" $sq_path; exit 1; }
${sq_env}CS=$sq_self
DIR=$sq_dir
[ -z "\${ZSH_VERSION:-}" ] || setopt shwordsplit   # \$ARGS is split at its spaces in zsh too; Windows Terminal runs this in bash
CLAUDE_BIN="\$(command -v claude 2>/dev/null)"
if [ -z "\$CLAUDE_BIN" ]; then
  for c in $sq_claude "\$HOME/.local/bin/claude" "\$HOME/.claude/local/claude" $(plat_claude_paths | tr '\n' ' ' | sed 's/ $//'); do
    if [ -x "\$c" ]; then CLAUDE_BIN="\$c"; break; fi
  done
fi
if [ -z "\$CLAUDE_BIN" ]; then echo "claude not found in PATH"; exec \${SHELL:-/bin/sh} -il; fi
while true; do
  /bin/bash "\$CS" _session-start $p \$\$
  ARGS="\$(cat "\$DIR/start_args.txt" 2>/dev/null)"
  PROMPT="\$(/bin/bash "\$CS" _render $p start_prompt.txt)"
  "\$CLAUDE_BIN" \$ARGS "\$PROMPT"
  rc=\$?
  if /bin/bash "\$CS" _session-ended $p \$\$ \$rc; then
    echo
    echo "flarmony: a fresh session for $p in 5 seconds (Ctrl+C stops)"
    sleep 5
  else
    break
  fi
done
CMD
  chmod +x "$dir/start_session.command"
}

cmd_session() {  # session <project> [status|open|restart|stop]: the project's interactive Claude Code session
  local p="${1:-}" sub="${2:-status}" pid sf a
  need_proj "$p"
  sf="$(sess_file "$p")"
  case "$sub" in
    status)
      if [ -n "${FLARMONY_MOUNT_ROOT:-}" ]; then printf 'unknown'   # a mounted view sees no process of the Mac (3.0.143)
      elif pid="$(session_pid "$p")"; then
        a="$(etime_sec "$pid")"
        printf 'running pid=%s age=%s ours=%s' "$pid" "${a:--}" "$(session_ours "$p" "$pid" && echo 1 || echo 0)"
      else
        printf 'none'
      fi
      [ -n "$(kv_get "$sf" pending 2>/dev/null)" ] && printf ' pending=%s' "$(kv_get "$sf" pending)"
      echo ;;
    open)
      # 3.0.115: the app's "Oturumu başlat" on every platform (the Mac app opened start_session.command itself; the
      # Windows app cannot): Terminal on macOS, Windows Terminal on WSL; plain Linux has no window to open
      [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "not from a mounted view"
      session_open "$p" || die "could not open a terminal window here: start rollout/$p/start_session.command by hand"
      echo "OPENED $p (Claude Code in a terminal window)" ;;
    restart|stop)
      [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "not from a mounted view"
      # nothing to end: written down, it ended the next session hours later (3.0.143)
      session_pid "$p" > /dev/null || die "$(tl "$p projesinin açık bir oturumu yok" "$p has no session running")"
      mkdir -p "$STATE/sessions"
      kv_set "$sf" pending "$sub" pending_since "$(now)" pending_reason manual || die "could not write $sf: nothing was asked"
      log_ev SESSION-REQUEST "project=$p action=$sub"
      echo "REQUESTED $sub $p (at its first idle moment; flarmony dispatch checks every ${DISPATCH_SEC}s)" ;;
    *) die "usage: flarmony session <project> [status|open|restart|stop]" ;;
  esac
}

cmd_session_start() {  # _session-start <project> <wrapper pid> (start_session.command, before each claude)
  local p="${1:-}" w="${2:-}" sf n
  need_proj "$p"; is_num "$w" || die "bad wrapper pid"
  mkdir -p "$STATE/sessions"; sf="$(sess_file "$p")"
  n="$(kv_get "$sf" count 2>/dev/null)"; is_num "$n" || n=0
  [ "$(kv_get "$sf" wrapper 2>/dev/null)" = "$w" ] || n=0
  n=$(( n + 1 ))
  # a wish from before this session was not about it (3.0.143)
  kv_set "$sf" wrapper "$w" started "$(now)" count "$n" pending "" pending_since "" killed ""
  log_ev SESSION-START "project=$p wrapper=$w n=$n"
}

cmd_session_ended() {  # _session-ended <project> <wrapper pid> <rc>: exit 0 = start a fresh session
  local p="${1:-}" sf pend
  need_proj "$p"
  sf="$(sess_file "$p")"
  pend="$(kv_get "$sf" pending 2>/dev/null)"
  # an older window's end is not this session's (3.0.143): the wish stays with the newer one
  if [ "$(kv_get "$sf" wrapper 2> /dev/null)" = "${2:-}" ]; then kv_set "$sf" pending "" pending_since ""; else pend=""; fi
  log_ev SESSION-END "project=$p rc=${3:-?} next=$([ "$pend" = restart ] && echo restart || echo none)"
  [ "$pend" = restart ] && [ "$(mode_of "$p")" = interactive ]
}

session_tend() {  # session_tend <project> (dispatch): restart or stop the interactive session at its first idle moment
  local p="$1" sf pid mode a want="" reason="" ps_
  sf="$(sess_file "$p")"; mode="$(mode_of "$p")"
  if ! pid="$(session_pid "$p")"; then
    # restart asked, the old session is gone and nothing started a new one (no loop): open a new window
    # (the loop of start_session.command clears "pending" itself when it starts the fresh session)
    if [ "$(kv_get "$sf" pending 2>/dev/null)" = restart ] && [ "$mode" = interactive ]; then
      ps_="$(kv_get "$sf" pending_since)"
      if is_num "$ps_" && [ $(( $(now) - ps_ )) -ge "${FLARMONY_REOPEN_SEC:-60}" ] && [ "$(kv_get "$sf" killed 2>/dev/null)" = 1 ]; then
        kv_set "$sf" pending ""; kv_set "$sf" killed ""
        session_open "$p"
      fi
    fi
    return 0
  fi
  case "$mode" in
    headless|off) want=stop; reason="mode-$mode" ;;
    *)
      if [ "$(kv_get "$sf" pending 2>/dev/null)" = restart ]; then want=restart; reason="$(kv_get "$sf" pending_reason)"
      elif [ "$(kv_get "$sf" pending 2>/dev/null)" = stop ]; then want=stop; reason=manual
      else
        a="$(etime_sec "$pid")"
        if is_num "$a" && [ "$a" -ge $(( SESSION_MAX_HOURS * 3600 )) ]; then want=restart; reason=age; fi
      fi ;;
  esac
  [ -n "$want" ] || return 0
  session_idle "$p" || return 0
  # a session that is not in our loop, where no window can be opened (plain Linux): ended, nothing would start again (3.0.143)
  if [ "$want" = restart ] && ! session_ours "$p" "$pid" && ! plat_can_open; then
    if [ -n "$(kv_get "$sf" pending 2> /dev/null)" ]; then kv_set "$sf" pending ""; log_ev SESSION-OPEN-FAILED "project=$p"; fi
    return 0
  fi
  mkdir -p "$STATE/sessions"
  kv_set "$sf" pending "$want" pending_since "$(now)" pending_reason "${reason:-manual}" || return 0   # not ended without a note of why
  a="$(etime_sec "$pid")"
  if session_ours "$p" "$pid"; then
    kill -TERM "$pid" 2>/dev/null || return 0
    log_ev "SESSION-$(echo "$want" | tr '[:lower:]' '[:upper:]')" "project=$p reason=${reason:-manual} age=${a:-?} pid=$pid loop=1"
  else
    # not in our loop: a restart opens a new Terminal window at the next dispatch, once this session is gone
    kill -TERM "$pid" 2>/dev/null || return 0
    log_ev "SESSION-$(echo "$want" | tr '[:lower:]' '[:upper:]')" "project=$p reason=${reason:-manual} age=${a:-?} pid=$pid loop=0"
    [ "$want" = stop ] && kv_set "$sf" pending ""
  fi
  kv_set "$sf" killed 1
}

session_open() {  # session_open <project>: a new Terminal window with start_session.command
  # In the foreground: launchd ends what a job leaves in the background when the job exits. `open` returns at once;
  # Terminal is started by LaunchServices, outside this job.
  project_files "$1" > /dev/null || return 1
  if plat_open_terminal "$CONF_DIR/rollout/$1/start_session.command" > /dev/null 2>&1; then
    log_ev SESSION-OPEN "project=$1"
  else
    log_ev SESSION-OPEN-FAILED "project=$1"
    return 1
  fi
}

# 3.0.115: a terminal window that watches something, for the app's "Terminal'de izle" and "Kaydı aç" (the Mac app wrote
# these .command files itself; the Windows app cannot): the live status, the event log, or a run's log
term_sq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }   # term_sq <text>: in single quotes, for a script

cmd_term() {  # term status|events|log <file>
  local what="${1:-}" f="${2:-}" d s n
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "not from a mounted view"
  d="$STATE/term"; mkdir -p "$d" || die "cannot write $d"; n="$what"
  case "$what" in
    status) s="$(printf '#!/bin/bash\nwhile true; do clear; /bin/bash %s status; sleep 15; done\n' "$(term_sq "$ROOT/bin/flarmony")")" ;;
    events) s="$(printf '#!/bin/bash\nexec tail -n 40 -F %s\n' "$(term_sq "$LOG")")" ;;
    log)
      [ -n "$f" ] && [ -f "$f" ] || die "term log: no such file: $f"
      case "$f" in /*) ;; *) f="$PWD/$f" ;; esac   # the window opens in another folder (3.0.143)
      find "$d" -name 'log-*.command' -mtime +1 -delete 2> /dev/null
      n="log-$$"   # each window its own (two at once read one file)
      s="$(printf '#!/bin/bash\nexec tail -n 60 -f %s\n' "$(term_sq "$f")")" ;;
    *) die "usage: flarmony term status|events|log <file>" ;;
  esac
  { printf '%s\n' "$s" > "$d/$n.command" && chmod +x "$d/$n.command"; } || die "cannot write $d/$n.command"
  plat_open_terminal "$d/$n.command" > /dev/null 2>&1 || die "could not open a terminal window here"
  echo "OPENED $what"
}
