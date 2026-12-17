#!/bin/bash
# install.sh [--from URL|DIR] [--to DIR] [init options]: Flarmony on a new Mac, Linux machine or WSL 2, in one step.
# Clones the repo (default: the public github.com/MelihCevhertas/flarmony; --from for a fork or a private copy) into ~/flarmony,
# then runs bin/flarmony init (state folder, claude check, dispatch job, doctor; --app: the app too).
# Needs git and bash. From the web: curl -fsSL <raw install.sh> -o /tmp/flarmony-install.sh && bash /tmp/flarmony-install.sh --app
# (a file, not a pipe: a failed download stops there, W1; a pipe into bash ended with 0 and the error scrolled by)
# A second run on a machine that has it changes nothing that is already right.
set -eu
from="https://github.com/MelihCevhertas/flarmony.git"; to="$HOME/flarmony"
while [ $# -gt 0 ]; do
  case "$1" in
    --from) from="${2:?--from needs a URL or a folder}"; shift 2 ;;
    --to) to="${2:?--to needs a folder}"; shift 2 ;;
    *) break ;;
  esac
done
# 3.0.113: on a Mac without Apple's Command Line Tools, /usr/bin/git is only a stand-in that asks for them and fails;
# the clone then said "log in once: gh auth login" (a Mac at work, 17 Dec 2026). git and the app's compiler come with them
case "${FLARMONY_PLATFORM:-$(uname -s 2> /dev/null)}" in
  macos|Darwin)
    xs="${FLARMONY_XCODE_SELECT:-xcode-select}"
    if ! "$xs" -p > /dev/null 2>&1; then
      "$xs" --install > /dev/null 2>&1 || true
      echo "install.sh: Apple's Command Line Tools are not installed (git and the app's compiler come with them)." >&2
      echo "  A window to install them should be open now (if not: xcode-select --install); when they are in, run this again." >&2
      exit 1
    fi ;;
esac
command -v git > /dev/null 2>&1 || { echo "install.sh: git not found (macOS: xcode-select --install; Linux and WSL: sudo apt install git)" >&2; exit 1; }
if [ -d "$to/.git" ]; then
  echo "OK    repo: $to is there already (updates: $to/tools/update.sh, then tools/promote.sh)"
elif [ -e "$to" ]; then
  echo "install.sh: $to exists and is no git repo: move it away or give --to" >&2; exit 1
else
  # 3.0.113: git's own words when it fails (they were thrown away), and gh only for a private copy it is logged in to
  if ! err="$(git clone -q "$from" "$to" 2>&1)"; then
    why="$(printf '%s\n' "$err" | sed '/^[[:space:]]*$/d' | tail -n 1)"
    case "$from" in
      https://github.com/*)
        if ! { command -v gh > /dev/null 2>&1 && gh auth status > /dev/null 2>&1 &&
               gh repo clone "${from#https://github.com/}" "$to" -- -q; }; then
          echo "install.sh: could not clone $from (git: ${why:-no message})" >&2
          echo "  The public repository needs no login: check the network (github.com). A private copy: gh auth login, then again." >&2
          exit 1
        fi ;;
      *) echo "install.sh: could not clone $from (git: ${why:-no message})" >&2; exit 1 ;;
    esac
  fi
  echo "OK    repo: $to ($(git -C "$to" describe --tags 2>/dev/null || git -C "$to" rev-parse --short=10 HEAD))"
fi
exec /bin/bash "$to/bin/flarmony" init "$@"
