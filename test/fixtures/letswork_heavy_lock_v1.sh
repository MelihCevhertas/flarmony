#!/usr/bin/env bash
# L41b (KARARLAR 51): the heavy-step lock shared by the two executors on this Mac (Let's Work and qrdump; same protocol
# on both sides). Heavy step = booting or using an Android emulator / iOS simulator; Docker-heavy work (local Supabase
# start / db reset / restoring a backup / pgTAP runs / rehearsals); flutter build (web, apk, ipa); e2e runs.
#
#   tool/heavy_lock.sh acquire <task> <step>   ACQUIRED (exit 0); held by someone else: their owner line (exit 1);
#                                              owner.txt older than 20 minutes: STALE-TAKEN <old owner line> (exit 0)
#   tool/heavy_lock.sh refresh <task> <step>   touch owner.txt if the lock is ours (project=letswork), else exit 1
#   tool/heavy_lock.sh release <task> <step>   remove the lock if it is ours, else exit 1 (never qrdump's)
#   tool/heavy_lock.sh status                  the owner line, or FREE
#
# The lock is the directory ~/.flarmony-state/heavy.lock (mkdir is atomic); owner.txt holds
# "project=letswork task=<task> step=<step> since=<UTC ISO time>". Waiting (the caller's job): poll every 2 minutes,
# at most 20 minutes, then a Progress line "waiting for heavy lock held by <owner line>" and other work; refresh at
# least every 10 minutes during a long step; release right after it. macOS bash 3.2.
set -u
PROJECT=letswork
DIR="$HOME/.flarmony-state"
LOCK="$DIR/heavy.lock"
OWNER="$LOCK/owner.txt"
STALE_MIN="${HEAVY_LOCK_STALE_MIN:-20}"

cmd="${1:-}"
task="${2:-}"
step="${3:-}"

owner_line() {
  if [ -f "$OWNER" ]; then
    cat "$OWNER"
  else
    echo "(lock without owner.txt)"
  fi
}

ours() {
  [ -f "$OWNER" ] || return 1
  grep -q "^project=$PROJECT " "$OWNER"
}

take() {
  if ! mkdir "$LOCK" 2>/dev/null; then
    return 1
  fi
  since="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  if ! printf 'project=%s task=%s step=%s since=%s\n' "$PROJECT" "$task" "$step" "$since" > "$OWNER"; then
    rmdir "$LOCK" 2>/dev/null
    return 1
  fi
  return 0
}

case "$cmd" in
  acquire)
    if [ -z "$task" ] || [ -z "$step" ]; then echo "usage: $0 acquire <task> <step>" >&2; exit 2; fi
    if ! mkdir -p "$DIR"; then echo "cannot create $DIR" >&2; exit 2; fi
    if take; then
      echo "ACQUIRED"
      exit 0
    fi
    # held: stale when owner.txt has not been touched for STALE_MIN minutes (or is missing on an old lock dir)
    stale=""
    if [ -f "$OWNER" ]; then
      stale="$(find "$OWNER" -mmin "+$STALE_MIN" 2>/dev/null)"
    else
      stale="$(find "$LOCK" -maxdepth 0 -mmin "+$STALE_MIN" 2>/dev/null)"
    fi
    if [ -n "$stale" ]; then
      old="$(owner_line)"
      rm -rf "$LOCK"
      if take; then
        echo "STALE-TAKEN $old"
        exit 0
      fi
      # someone else took it between the removal and our mkdir
      owner_line
      exit 1
    fi
    owner_line
    exit 1
    ;;
  refresh)
    if ours; then
      touch "$OWNER"
      exit 0
    fi
    echo "not ours: $(owner_line 2>/dev/null)" >&2
    exit 1
    ;;
  release)
    if ours; then
      rm -rf "$LOCK"
      echo "RELEASED"
      exit 0
    fi
    if [ -d "$LOCK" ]; then
      echo "not ours: $(owner_line)" >&2
    else
      echo "not held" >&2
    fi
    exit 1
    ;;
  status)
    if [ -d "$LOCK" ]; then
      owner_line
    else
      echo "FREE"
    fi
    exit 0
    ;;
  *)
    echo "usage: $0 acquire|refresh|release <task> <step> | status" >&2
    exit 2
    ;;
esac
