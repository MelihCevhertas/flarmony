# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, cs, $T, $CS, $LOGF): 3.0.125, a local
# reviewer starts at once when something waits for it (the owner, 13 Dec: the app said "started now" and it began 100 s
# later, at the next dispatch; "Şimdi başlat" said "no work queued" while it was about to answer his message).
echo "== 3.0.125: the local reviewer starts at once"
reset; mkdir -p "$FLARMONY_STATE_DIR"
cat > "$T/fake-claude-126" <<'FAKE'
#!/bin/bash
[ "${1:-}" = --help ] && { echo "  --session-id"; echo "  --settings"; exit 0; }
echo "ARGS: $*" >> "$FAKE_LOG"
[ -f "$FAKE_HOLD" ] && sleep 3
exit 0
FAKE
chmod +x "$T/fake-claude-126"
O126="$FLARMONY_CLAUDE"; OL126="${FAKE_LOG:-}"
export FLARMONY_CLAUDE="$T/fake-claude-126" FAKE_LOG="$T/fake-126.log" FAKE_HOLD="$T/hold-126"
: > "$FAKE_LOG"; rm -f "$FAKE_HOLD"
cs reviewer runner gamma local --minute 0 > /dev/null; cs mode gamma headless > /dev/null
# a fire within two minutes of the last waits for it (PENDING|just-fired, 2.x): each case here comes later than that
unfire() { printf 'fired=1\n' > "$FLARMONY_STATE_DIR/reviewer/gamma.fire"; }
starts() { grep -c 'REVIEWER-LOCAL-START project=gamma' "$LOGF" 2>/dev/null || true; }
ended() { local i=0; while [ "$i" -lt 40 ]; do [ "$(grep -c 'REVIEWER-LOCAL-END project=gamma' "$LOGF")" -ge "$1" ] && return 0; sleep 0.25; i=$((i + 1)); done; return 1; }
check "a message: the reviewer starts now, not at the next dispatch" 0 '^FIRED\|local$' cs msg add gamma "Where are we?"
check "… REVIEWER-LOCAL-START already"                      0 '^1$' starts
ended 1
check "brief: its reviewer runs here (fire|…|local)"       0 '^fire\|gamma\|1\|0\|[0-9]+\|[01]\|local$' cs brief
# something holds it: said, and the dispatch starts it once that clears
cs halt > /dev/null 2>&1; unfire
check "halted: the message waits (FIRED|local-next)"        0 '^FIRED\|local-next$' cs msg add gamma "And the tests?"
check "… no start"                                          0 '^1$' starts
cs resume > /dev/null 2>&1
cs dispatch > /dev/null 2>&1
check "… resumed: the next dispatch starts it"              0 '^2$' starts
ended 2
# one start at a time: a start in hand elsewhere (the lock of a live process) is not doubled
unfire; mkdir -p "$FLARMONY_STATE_DIR/reviewer/gamma.starting"; printf '%s\n' "$$" > "$FLARMONY_STATE_DIR/reviewer/gamma.starting/pid"
check "another start under way: not doubled"                0 '^FIRED\|local-next$' cs reviewer fire gamma
check "… no start of its own"                               0 '^2$' starts
rm -rf "$FLARMONY_STATE_DIR/reviewer/gamma.starting"
cs dispatch > /dev/null 2>&1; ended 3
check "… the dispatch after it: started once"               0 '^3$' starts
# "Şimdi başlat" on an empty queue
: > "$FAKE_HOLD"
check "dispatch --now, nothing queued, a message open: the reviewer starts" 1 '^gamma: IDLE interval=[0-9]+ reviewer=started msg=M[0-9,M]+$' cs dispatch --now gamma
check "… while it runs: busy"                               1 '^gamma: IDLE interval=[0-9]+ reviewer=busy msg=' cs dispatch --now gamma
rm -f "$FAKE_HOLD"; ended 4
for m in $(cs msg list gamma | awk -F'|' '$5 == "open" { print $3 }'); do printf 'done\n' | cs msg reply gamma "$m" > /dev/null; done
kv_f="$FLARMONY_STATE_DIR/reviewer/gamma.local"; sed 's/^asap=.*/asap=/' "$kv_f" > "$kv_f.x" && mv "$kv_f.x" "$kv_f"
check "… nothing waits for it: as before"                   1 '^gamma: IDLE interval=[0-9]+$' cs dispatch --now gamma
cs reviewer runner gamma cloud > /dev/null
check "a reviewer in the cloud: the brief says so"          0 '^fire\|gamma\|[01]\|[01]\|[0-9-]*\|[01]\|cloud$' cs brief
export FLARMONY_CLAUDE="$O126" FAKE_LOG="$OL126"; unset FAKE_HOLD
reset
