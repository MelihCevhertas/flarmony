# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). a project's folder made ready.

# ---- what a new project needs from git and from macOS, done or said by Flarmony itself (3.0.144; a friend's Mac with Codex
# alone, 1 Jan 2027: its reviewer could not write in .git, and asked the owner how to do Flarmony's own git steps; and the
# dispatch job could not open the project, which was in ~/Documents, so nothing started until the app's own button did it)

git_who() {  # git_who <folder>: commits there have an author: git's own settings, else the owner's name for this process and
  # what it starts (a machine where nobody set user.name: git refuses the commit). Never written into a config
  if [ -n "${GIT_WHO_SET:-}" ]; then unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL GIT_WHO_SET; fi
  git -C "$1" rev-parse --git-dir > /dev/null 2>&1 || return 0
  git -C "$1" var GIT_COMMITTER_IDENT > /dev/null 2>&1 && return 0
  export GIT_AUTHOR_NAME="$OWNER_NAME" GIT_AUTHOR_EMAIL=owner@localhost GIT_COMMITTER_NAME="$OWNER_NAME" GIT_COMMITTER_EMAIL=owner@localhost GIT_WHO_SET=1
}

project_git_ready() {  # project_git_ready <project>: its reports folder out of git (.git/info/exclude, no file of the
  # project's), Flarmony's section in its CLAUDE.md, and that file committed alone when nobody else had changed it. Prints
  # what it did: none (no git), or excluded|kept,committed|clean|left|failed. Done before its reviewer's first run, outside
  # every sandbox; the reviewer then has no git step of its own (rollout/reviewer_setup_prompt.md)
  local p="$1" d rep ex line cm sec did=kept st
  d="$(proj_path "$p")"; rep="$(rep_name "$p")"; cm="$d/CLAUDE.md"; sec="$CONF_DIR/rollout/$p/CLAUDE_section.md"
  st=""; git -C "$d" rev-parse --is-inside-work-tree > /dev/null 2>&1 && st="$(git -C "$d" status --porcelain -- CLAUDE.md 2> /dev/null)" || st=none
  # shellcheck disable=SC2094  # the test reads the file's last byte before the write begins
  if [ -f "$cm" ] && [ -s "$sec" ] && ! grep -q '^## Executor scheduling and the heavy-step lock' "$cm"; then
    { [ -z "$(tail -c 1 "$cm")" ] || echo; echo; cat "$sec"; } >> "$cm" || { echo failed; return 0; }
  fi
  [ "$st" != none ] || { echo none; return 0; }
  if ! git -C "$d" check-ignore -q "$rep/x" 2> /dev/null; then
    ex="$(git -C "$d" rev-parse --git-path info/exclude 2> /dev/null)"; case "$ex" in /*) ;; *) ex="$d/$ex" ;; esac
    line="/$(git -C "$d" rev-parse --show-prefix 2> /dev/null)$rep/"
    mkdir -p "$(dirname "$ex")" 2> /dev/null
    # shellcheck disable=SC2094
    { [ ! -s "$ex" ] || [ -z "$(tail -c 1 "$ex")" ] || echo; printf '%s\n' "$line"; } >> "$ex" 2> /dev/null && did=excluded || did=failed
  fi
  case "$st" in
    ""|"?? "*) ;;   # as it was committed, or new to git: what is in it now is Flarmony's own doing
    *) echo "$did,left"; return 0 ;;   # with changes of the owner's: theirs to commit
  esac
  [ -n "$(git -C "$d" status --porcelain -- CLAUDE.md 2> /dev/null)" ] || { echo "$did,clean"; return 0; }
  git_who "$d"
  if git -C "$d" add -- CLAUDE.md > /dev/null 2>&1 && git -C "$d" commit -q -m "Join Flarmony: its section in CLAUDE.md" -- CLAUDE.md > /dev/null 2>&1; then echo "$did,committed"
  else echo "$did,failed"; fi
}

# ---- a folder macOS keeps from the dispatch job: ~/Documents, ~/Desktop, ~/Downloads, iCloud Drive, another disk. The app,
# which the owner let in, opens it; a job launchd started is refused ("Operation not permitted") and then reads no question,
# answer or message there. Nothing is started for such a project by the job: what it cannot read it would take for "nothing
# there". The app runs the dispatch for it while it is open (<state>/access/<project> tells it: brief's access|)
folder_refused() {  # folder_refused <project>: this process may not read its folder, though it is there
  local d; d="$(proj_path "$1")"
  plat_folder_guarded "$d" || return 1
  case ":${FLARMONY_REFUSED:-}:" in *":$1:"*) return 0 ;; esac   # tests
  [ "$(plat_os)" = macos ] && [ -d "$d" ] || return 1
  ! /bin/ls "$d/" > /dev/null 2>&1
}
access_tend() {  # access_tend [app]: the projects this dispatch may not read, into BG_REFUSED (" a b "). The job's own word is kept
  # for the app; the app's dispatch (which reads them) never clears it
  local p f; BG_REFUSED=""
  for p in $(proj_names); do
    f="$STATE/access/$p"
    if folder_refused "$p"; then
      BG_REFUSED="$BG_REFUSED $p "
      [ "${1:-}" = app ] && continue
      [ -f "$f" ] || { mkdir -p "$STATE/access"; log_ev FOLDER-REFUSED "project=$p path=$(clean "$(proj_path "$p")")"; }
      echo "refused=$(now)" > "$f"
    elif [ "${1:-}" != app ] && [ -f "$f" ]; then rm -f "$f"; log_ev FOLDER-OPEN "project=$p"; fi
  done
}
bg_refused() { case "${BG_REFUSED:-}" in *" $1 "*) return 0 ;; esac; return 1; }

# ---- the prompt for a chat (3.0.144; until 3.0.41 the app gave one, and with it a whole project was set up in the desktop app)
cmd_project_prompt() {  # project prompt [<name>]: what the owner pastes into a chat of Claude Code or Codex on this machine: it
  # sets a project up with them (no name: a new one from the start) and goes through its open questions in their language
  local bin="$ROOT/bin/flarmony"
  plat_wsl && bin="wsl.exe -d $(wsl_distro) -e $bin"   # the chat's app is on Windows, Flarmony in its Linux
  if [ -n "${1:-}" ]; then need_proj "$1"; fill_template "$ROOT/rollout/chat_prompt.md" "$1" | FP_BIN="$bin" chat_bin
  else owner_text < "$ROOT/rollout/chat_new_prompt.md" | FP_BIN="$bin" chat_bin; fi
}
chat_bin() { awk '{ while ((i = index($0, "<flarmony>")) > 0) $0 = substr($0, 1, i - 1) ENVIRON["FP_BIN"] substr($0, i + 10); print }'; }
