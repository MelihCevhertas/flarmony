# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). init.

# ---- a new Mac or Linux machine (2.7.1, plan task 38): `flarmony init` after the repo is in place (install.sh
# clones it). It makes the state folder, checks the motors (claude, codex), installs the dispatch job (and the subagents of
# agents/ where this folder has one: the owner's own; the public tree has none, 3.0.102), runs
# doctor and says what is left: the projects, their reviewer tasks, the app. Running it again changes nothing that
# is already right. The owner's own work (projects.conf, policy.conf) comes with the repo; nothing in it is overwritten.
init_link() {  # the app and every project's rules call Flarmony as ~/flarmony: an install in another folder (install.sh --to)
  # gets a link of that name (3.0.139: the app found no Flarmony there); a folder that is there is never touched
  local d="$HOME/flarmony" here
  here="$(cd "$ROOT" && pwd -P)"
  [ "$(cd "$d" 2> /dev/null && pwd -P)" = "$here" ] && return 0
  if [ -e "$d" ]; then
    echo "WARN  $d is not this Flarmony ($here): the app and the projects' rules use $d. Keep one of the two"
  else
    [ -L "$d" ] && rm -f "$d"   # a link to a folder that is gone
    if ln -s "$here" "$d" 2> /dev/null; then echo "OK    link: $d -> $here (the app and the projects' rules use this name)"
    else echo "WARN  no link $d -> $here: the app and the projects' rules look for Flarmony there"; fi
  fi
}
cmd_init() {  # init [--no-scheduler] [--no-agents] [--app]
  local sched=1 agents=1 app="" t0 cb cx n w rc l bd
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "init runs on the machine itself (not from a mounted view)"
  while [ $# -gt 0 ]; do
    case "$1" in --no-scheduler) sched=""; shift ;; --no-agents) agents=""; shift ;; --app) app=1; shift ;;
      *) die "init [--no-scheduler] [--no-agents] [--app]" ;; esac
  done
  t0="$(date +%s)"
  echo "Flarmony $VERSION on $(plat_os): $ROOT"
  mkdir -p "$STATE" || die "cannot make $STATE"; echo "OK    state: $STATE"
  init_link
  if [ ! -f "$PROJECTS" ]; then
    if { : >> "$PROJECTS"; } 2> /dev/null; then echo "OK    projects: a new, empty $PROJECTS"; else echo "ERROR cannot write $PROJECTS"; fi
  fi
  lang_of_machine
  w="$(public_origin_tend)"; [ -n "$w" ] && echo "OK    repo: Flarmony's public repository moved; updates come from $w"
  n="$(proj_names | grep -c .)"; [ "$n" -gt 0 ] && echo "OK    projects: $n registered ($(proj_names | tr '\n' ' ' | sed 's/ $//'))"
  # the motors (M1, architecture §6): each one found and its login. The dispatch job goes in when at least one is found
  # (Codex alone too: "left to do" then says what still needs Claude Code); with none, nothing could ever run
  local found=""
  # 3.0.114: Codex here, no Claude Code, no policy.conf yet: new projects start on Codex. A Mac set up that way was told
  # "ERROR claude not found" (a friend's Mac, 17 Dec 2026); the Windows setup writes these two lines when Codex alone is chosen
  if [ -d "$CONF_DIR" ] && [ ! -e "$CONF_DIR/policy.conf" ] && ! claude_bin > /dev/null 2>&1 && codex_bin > /dev/null 2>&1; then
    if { echo "# Written by flarmony init $VERSION: Codex was found here and Claude Code was not, so new projects start on Codex"
         echo "EXECUTOR_DEFAULT=codex"; echo "REVIEWER_DEFAULT=codex"; } > "$CONF_DIR/policy.conf"; then
      EXECUTOR_DEFAULT=codex; REVIEWER_DEFAULT=codex
      echo "OK    policy: $CONF_DIR/policy.conf (new projects start on Codex: it is here, Claude Code is not)"
    fi
  fi
  if cb="$(claude_bin)"; then echo "$cb" > "$STATE/claude_bin"; echo "OK    claude: $cb ($(motor_login_text claude))"; found=1
  elif motor_in_use claude; then echo "WARN  claude not found: install Claude Code and log in once (claude), then run flarmony init again"
  else echo "INFO  claude not found: no project here needs it (a new one starts on $(motor_label "${EXECUTOR_DEFAULT:-claude}")); install it to use it"; fi
  if cx="$(codex_bin 2>/dev/null)"; then echo "OK    codex: $cx ($(motor_login_text codex); a project's tasks, reviewer, second opinion or audit, where chosen)"; found=1
  elif motor_in_use codex; then echo "WARN  codex not found: $(motor_install_hint codex)"
  else echo "INFO  codex not found: Claude Code runs the tasks, the owner rates the weekly picks (that is fine)"; fi
  if cx="$(agy_bin 2> /dev/null)"; then echo "OK    agy: $cx"; found=1; fi   # alone is enough (3.0.143)
  [ -n "$found" ] || sched=""
  # an npm-installed one needs its interpreter (node) where the dispatch job runs (3.0.85)
  w="$(motor_path_record)"; [ -n "$w" ] && echo "OK    the dispatch job finds node (or the interpreter an AI tool needs) in: $w"
  # installed and running (W1, 5 Dec: unit files that systemctl could not start were "already installed" the next time)
  if [ -n "$sched" ]; then
    if sched_installed && sched_current && sched_active; then echo "OK    dispatch job: $(sched_file) (already installed, running)"
    else
      w="$( ( cmd_scheduler install ) 2>&1)"; rc=$?; w="$(printf '%s\n' "$w" | tail -n 1)"
      if [ "$rc" = 0 ] && sched_installed && sched_current && sched_active; then echo "OK    dispatch job: $(sched_file) (every ${DISPATCH_SEC}s)"
      else echo "ERROR dispatch job not running: ${w:-flarmony scheduler install}"; fi
    fi
  else echo "SKIP  dispatch job (--no-scheduler, or neither claude nor codex found)"; fi
  bd="$(init_path)"
  if [ -n "$agents" ] && [ -d "$ROOT/agents" ]; then
    if ( cmd_agents install ) > /dev/null 2>&1; then echo "OK    subagents: in ${FLARMONY_AGENTS_DIR:-$HOME/.claude/agents}"
    else echo "WARN  subagents not copied: flarmony agents install"; fi
  fi
  # the app (3.0.75, the public install: install.sh --app): into ~/Applications and opened (MAC_APP=flutter: the release's
  # ready app; built here only where it cannot be had, 3.0.137). Only when asked: it stops a running Flarmony app first
  # (the self-test's install runs without it)
  if [ -n "$app" ]; then
    w="$(plat_app_build "$STATE/app-build.log")"; rc=$?
    l="$STATE/app-build.log"
    if [ "$rc" = 0 ]; then
      rm -f "$(app_dir)/wanted"; app=built
      w="built here"; grep -q '^fetched: ' "$l" 2> /dev/null && w="the release's ready app"
      if grep -qE '^not (re)?opened: ' "$l" 2> /dev/null; then echo "OK    app: $w, in ~/Applications; it did not open by itself: open it from there"
      else echo "OK    app: $w, in ~/Applications and opened"; fi
    elif [ "$rc" = 2 ] && [ "$w" = "macOS only" ]; then echo "SKIP  app: macOS only"
    elif [ "$rc" = 2 ]; then echo "WARN  app not built: $w"
    elif [ "$rc" = 3 ]; then   # not to be had now: the dispatch brings it (app_tend), or the same command again
      w="$(sed -nE 's/^not (yet|now): //p' "$l" 2> /dev/null | tail -n 1)"
      if [ -n "$sched" ] && sched_active && [ "$APP_UPDATE" = on ] && mkdir -p "$(app_dir)" 2> /dev/null && { : > "$(app_dir)/wanted"; } 2> /dev/null; then
        app=built
        echo "WARN  app: ${w:-not to be had now}. Flarmony's background job tries again and opens it when it is here"
      else echo "WARN  app: ${w:-not to be had now}. Run the same command again in a few minutes"; fi
    else echo "ERROR app not built: $l"; fi
  fi
  log_ev INIT "version=$VERSION os=$(plat_os) took=$(( $(date +%s) - t0 ))"
  echo "--- doctor"
  ( cmd_doctor ) | grep -v '^OK ' || true
  echo "--- left to do"
  # what keeps the loop from running (W1: "left to do" was empty after an ERROR, and named no Claude Code to install)
  while IFS= read -r l; do
    [ -n "$l" ] && echo "- ${l%%|*}: ${l#*|}"
  done <<EOF_LB
$(loop_blockers)
EOF_LB
  case ":$PATH:" in
    *":$bd:"*) ;;
    *) echo "- flarmony on your PATH: echo 'export PATH=\"$bd:\$PATH\"' >> $(init_rc_file), then open a new terminal (until then: $bd/flarmony)" ;;
  esac
  [ "$n" -gt 0 ] || echo "- add each project: flarmony project add <name> --path <folder> (it sets itself up: its reviewer asks you in the app)"
  [ "$(plat_os)" = macos ] && [ "$app" != built ] && echo "- the app: $ROOT/$(app_builder)"
  echo "INIT DONE in $(( $(date +%s) - t0 ))s"
}

init_path() {  # `flarmony` on the PATH (W1, 5 Dec: after install.sh the README's next command was "command not found"):
  # a small launcher in ~/.local/bin (FLARMONY_BIN_DIR), never over someone else's file; prints the folder
  local d="${FLARMONY_BIN_DIR:-$HOME/.local/bin}" f
  f="$d/flarmony"
  if [ -e "$f" ] && ! grep -q '^# written by flarmony init' "$f" 2> /dev/null; then
    echo "WARN  $f is not Flarmony's launcher: left as it is" >&2
  # whole or not at all, and its path quoted (3.0.146: a full disk left an empty one in place of a working one)
  elif mkdir -p "$d" 2> /dev/null && printf '#!/bin/bash\n# written by flarmony init: runs the flarmony in %s\nexec /bin/bash %q "$@"\n' "$ROOT" "$SELF" > "$f.$$" && chmod +x "$f.$$" && mv "$f.$$" "$f"; then
    echo "OK    command: $f" >&2
  else rm -f "$f.$$"; echo "WARN  could not write $f: call $SELF by its path" >&2; fi
  echo "$d"
}
# shellcheck disable=SC2088  # the file is named for the owner to read, with its ~
init_rc_file() {  # the file a login shell of the owner's reads its PATH from
  case "${SHELL:-}" in */zsh) echo '~/.zprofile' ;; */bash) if [ "$(plat_os)" = macos ]; then echo '~/.bash_profile'; else echo '~/.bashrc'; fi ;; *) echo '~/.profile' ;; esac
}
