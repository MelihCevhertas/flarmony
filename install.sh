#!/bin/bash
# install.sh [--from URL|DIR] [--to DIR] [init options]: Flarmony on a new Mac, Linux machine or WSL 2, in one step.
# Clones the repo (default: the public github.com/letsworktr/flarmony; --from for a fork or a private copy) into ~/flarmony,
# then runs bin/flarmony init (state folder, claude check, dispatch job, doctor; --app: the app too).
# Needs git and bash. From the web: curl -fsSL <raw install.sh> -o /tmp/flarmony-install.sh && bash /tmp/flarmony-install.sh --app
# (a file, not a pipe: a failed download stops there, W1; a pipe into bash ended with 0 and the error scrolled by)
# A second run on a machine that has it brings it to the newest release (a fast-forward; 3.0.114) and changes nothing
# else that is already right.
set -eu
from="https://github.com/letsworktr/flarmony.git"; to="$HOME/flarmony"
# shellcheck disable=SC2034  # read by flarmony (public_addresses, lib/70): the public repository's address until 30 Dec 2026
was="https://github.com/MelihCevhertas/flarmony.git"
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
    # its git, not /usr/bin/git: that one opens Apple's window again while they are still going in
    clt() { local d; d="$("$xs" -p 2> /dev/null)" && [ -x "$d/usr/bin/git" ]; }
    if ! clt; then
      "$xs" --install > /dev/null 2>&1 || true
      echo "install.sh: Apple's Command Line Tools are not installed (git comes with them)." >&2
      if [ -t 1 ] || [ -n "${FLARMONY_INSTALL_WAIT:-}" ]; then   # 3.0.137: one command is enough: it waits for them
        echo "  A window to install them should be open now (if not: xcode-select --install). Say Install there; this" >&2
        echo "  goes on by itself when they are in (usually 5 to 15 minutes; Ctrl-C stops it)." >&2
        i=0; until clt || [ "$i" -ge "${FLARMONY_INSTALL_WAIT:-720}" ]; do sleep "${FLARMONY_INSTALL_STEP:-5}"; i=$((i + 1)); done
      fi
      clt || { echo "  When they are in, run this again." >&2; exit 1; }
      echo "OK    Apple's Command Line Tools are in"
    fi ;;
esac
command -v git > /dev/null 2>&1 || { echo "install.sh: git not found (macOS: xcode-select --install; Linux and WSL: sudo apt install git)" >&2; exit 1; }
# 3.0.137: a git that is there and does not run (Xcode's license not agreed to yet, a moved Xcode): its own words, not
# "check the network" after a clone that never began
if ! g="$(git --version 2>&1)"; then
  echo "install.sh: git does not run on this machine:" >&2; printf '%s\n' "$g" | sed '/^[[:space:]]*$/d; s/^/  /' >&2
  case "$g" in *icense*) echo "  Agree to it once (sudo xcodebuild -license accept), then run this again." >&2 ;;
    *) echo "  Mend that first (on a Mac often: xcode-select --install), then run this again." >&2 ;; esac
  exit 1
fi
ver() { git -C "$to" describe --tags 2> /dev/null || git -C "$to" rev-parse --short=10 HEAD; }
if [ -d "$to/.git" ]; then
  # 3.0.114 (the owner, 17 Dec 2026: "if I installed an old one, does the same command update it?"): a second run brings
  # it to the newest release, as a fast-forward only. A tree with changes of its own is left as it is
  old="$(ver)"
  if [ -n "$(git -C "$to" status --porcelain --untracked-files=no 2> /dev/null)" ]; then
    echo "WARN  repo: $to ($old) has changes of its own: not updated (commit or put them aside, then run this again)"
  elif err="$(GIT_HTTP_LOW_SPEED_LIMIT=1000 GIT_HTTP_LOW_SPEED_TIME=30 git -C "$to" pull -q --ff-only 2>&1)"; then
    new="$(ver)"
    if [ "$new" = "$old" ]; then echo "OK    repo: $to ($new, the newest)"; else echo "OK    repo: $to updated, $old -> $new"; fi
  else
    echo "WARN  repo: $to not updated, it stays at $old (git: $(printf '%s\n' "$err" | sed '/^[[:space:]]*$/d' | tail -n 1))"
  fi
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
  echo "OK    repo: $to ($(ver))"
fi
exec /bin/bash "$to/bin/flarmony" init "$@"
