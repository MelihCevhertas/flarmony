#!/usr/bin/env bash
# The heavy-step lock shared with Let's Work on this Mac (the owner, 13 Nov 2026; CLAUDE.md "Heavy steps"): one heavy step
# at a time across both projects, first come, first served. macOS bash 3.2.
#   tool/heavy_lock.sh acquire <step>     wait for the lock (poll every 2 min; a lock not refreshed for 20 min is stale and
#                                         taken over, its owner line printed), then hold it
#   tool/heavy_lock.sh refresh            touch the owner line (at least every 10 minutes while holding it)
#   tool/heavy_lock.sh release            give it back
#   tool/heavy_lock.sh run <step> <cmd…>  acquire, run the command while refreshing every 5 minutes in the background,
#                                         release (also on failure); exits with the command's status
# QRDUMP_TASK names the task in the owner line. Messages go to stderr, one line each, never silent while waiting.
set -u
dir="$HOME/.flarmony-state/heavy.lock"
owner="$dir/owner.txt"
say() { printf '%s heavy lock: %s\n' "$(date -u +%H:%M:%SZ)" "$*" >&2; }

acquire() {
  local step="$1" waited=0
  mkdir -p "$HOME/.flarmony-state"
  while ! mkdir "$dir" 2>/dev/null; do
    if [ -n "$(find "$owner" -mmin +20 2>/dev/null)" ]; then
      say "stale (no refresh for 20 min), taken over from: $(cat "$owner" 2>/dev/null)"
      rm -rf "$dir"
      continue
    fi
    [ "$waited" -ge 20 ] && say "waiting for heavy lock held by $(cat "$owner" 2>/dev/null) (${waited} min)"
    sleep 120
    waited=$((waited + 2))
  done
  printf '%s\n' "project=qrdump task=${QRDUMP_TASK:-none} step=$step since=$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$owner"
  say "taken for $step"
}

release() { rm -rf "$dir"; say "released"; }

case "${1:-}" in
  acquire) acquire "${2:?step}" ;;
  refresh) touch "$owner" ;;
  release) release ;;
  run)
    step="${2:?step}"; shift 2
    acquire "$step"
    ( while sleep 300; do touch "$owner" 2>/dev/null || exit 0; done ) & keeper=$!
    "$@"; rc=$?
    kill "$keeper" 2>/dev/null; wait "$keeper" 2>/dev/null
    release
    exit "$rc" ;;
  *) echo "usage: $0 acquire <step> | refresh | release | run <step> <command…>" >&2; exit 64 ;;
esac
