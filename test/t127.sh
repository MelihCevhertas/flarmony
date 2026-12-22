# shellcheck shell=bash
# Part of test/run_tests.sh, sourced by it (its check, reset, cs, at, $DAY, $T, $LOGF): 3.0.126, a local reviewer's
# minute is never later than :55 (two dispatches before the hour ends), so a dispatch every 2 minutes cannot miss it.
echo "== 3.0.126: a local reviewer's minute is at most :55"
reset; mkdir -p "$FLARMONY_STATE_DIR"
cat > "$T/fake-claude-127" <<'FAKE'
#!/bin/bash
[ "${1:-}" = --help ] && { echo "  --session-id"; echo "  --settings"; exit 0; }
exit 0
FAKE
chmod +x "$T/fake-claude-127"
O127="$FLARMONY_CLAUDE"; export FLARMONY_CLAUDE="$T/fake-claude-127"
cs mode gamma headless > /dev/null
check "minute 59 asked: it runs at :55"                     0 'minute=55$' sh -c "'$CS' reviewer runner gamma local --minute 59 > /dev/null && '$CS' reviewer runner gamma"
check "… said so"                                           0 'at :55 of every reviewer hour' cs reviewer runner gamma local --minute 59
check "minute 30: as asked"                                  0 'minute=30$' sh -c "'$CS' reviewer runner gamma local --minute 30 > /dev/null && '$CS' reviewer runner gamma"
cs reviewer runner gamma local --minute 59 > /dev/null
at $(( DAY + 54 * 60 )) dispatch > /dev/null 2>&1; sleep 1
check "12:54: not yet"                                      0 '^0$' sh -c "grep -c 'REVIEWER-LOCAL-START project=gamma' '$LOGF' || true"
at $(( DAY + 56 * 60 )) dispatch > /dev/null 2>&1; sleep 1
check "12:56 (a dispatch that :58 would not have seen): started" 0 '^1$' sh -c "grep -c 'REVIEWER-LOCAL-START project=gamma' '$LOGF'"
cs reviewer runner gamma cloud > /dev/null
export FLARMONY_CLAUDE="$O127"
reset
