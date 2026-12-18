#!/bin/bash
# macapp/install-app.sh <new app> <final app> <process name> [version] [commit]: puts a newly built app in place of the
# old one (build.sh --update, 3.0.35; its own script since 3.0.38 so that its failure branch is tested, Codex: the
# app update test stood in for the builder). It quits the app if it runs, moves the old one aside (hidden:
# .Flarmony.app.previous beside it), moves the new one in; when that second move fails the old one goes back. It opens
# the app again if it was running, and checks that it runs (3.0.42). Exit 0 only when the new app is in place.
set -u
NEW="${1:?new app}"; FINAL="${2:?final app}"; NAME="${3:?process name}"; VER="${4:-?}"; SHA="${5:-?}"
RUNNING=no; pgrep -x "$NAME" >/dev/null 2>&1 && RUNNING=yes
runs() { pgrep -x "$NAME" > /dev/null 2>&1; }
if [ "$RUNNING" = yes ]; then
  # 3.0.42 (the owner, 29 Nov: the app was gone after 3.0.41's update): pkill only asks it to quit; an open while it was
  # still quitting found it running, brought it forward, and nothing was left. Wait until it is gone (10 s, then -9).
  pkill -x "$NAME" 2>/dev/null || true
  i=0; while runs && [ "$i" -lt 20 ]; do sleep 0.5; i=$((i + 1)); done
  runs && pkill -9 -x "$NAME" 2>/dev/null
fi
# hidden: Finder and Spotlight show one Flarmony (.Flarmony.app.previous; 3.0.120: the Flutter app beside it, PLAN-FLUTTER
# D3, keeps its own: .Flarmony Flutter.app.previous)
OLD="$(dirname "$FINAL")/.$(basename "$FINAL").previous"
rm -rf "$OLD"
OK=yes
if [ -d "$FINAL" ]; then   # "moved aside" (3.0.47, r16): only an update that did this may put the old one back
  if mv "$FINAL" "$OLD"; then echo "moved aside: $OLD"; else OK=no; fi
fi
if [ "$OK" = yes ] && ! mv "$NEW" "$FINAL"; then
  OK=no
  if [ -d "$OLD" ] && [ ! -e "$FINAL" ] && ! mv "$OLD" "$FINAL"; then
    echo "error: the old app could not be put back either: it is at $OLD (move it to $FINAL)" >&2   # 3.0.40, Codex
  fi
fi
if [ "$OK" = yes ]; then echo "updated: $FINAL ($VER, $SHA; the old one: $OLD)"
else echo "error: the new app could not be put in place; the old one stays (the new build: $NEW)" >&2; fi
if [ "$RUNNING" = yes ]; then   # it was running: it runs again, checked (10 s, then once more as a new instance)
  open "$FINAL" || true
  i=0; while ! runs && [ "$i" -lt 20 ]; do sleep 0.5; i=$((i + 1)); done
  if ! runs; then open -n "$FINAL" || true; i=0; while ! runs && [ "$i" -lt 20 ]; do sleep 0.5; i=$((i + 1)); done; fi
  if runs; then echo "reopened: $NAME runs again"
  else echo "not reopened: $NAME was running and did not open again (open $FINAL)" >&2; fi
fi
[ "$OK" = yes ]
