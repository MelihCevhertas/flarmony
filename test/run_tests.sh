#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC1010,SC2088,SC2015  # ok() evals single-quoted conditions; "task done" is a subcommand
# flarmony test suite. Everything runs in a temp HOME / FLARMONY_STATE_DIR / config dir: the real ~/.flarmony-state is never touched.
# Run it with the shell the executors use:  /bin/bash test/run_tests.sh   (macOS bash 3.2). Takes about a minute.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CS="$ROOT/bin/flarmony"
FIX="$ROOT/test/fixtures"
TD="${TMPDIR:-/tmp}"; TD="${TD%/}"   # macOS TMPDIR ends with /: a // in paths breaks exact-path checks
T="$(mktemp -d "$TD/flarmony-test.XXXXXX")"
# 3.0.113: with no temp folder every "$T/…" is a path at the root: a run under a TMPDIR that did not exist wrote its
# stand-ins there for five minutes (a claude in /usr/bin among them) and spoiled the next run on that machine
if [ -z "$T" ] || [ ! -d "$T" ]; then echo "run_tests.sh: no temp folder under $TD (does it exist?): nothing run" >&2; exit 2; fi
# No test may ever start the real claude or codex (they would spend the owner's limits): stand-ins that only record the
# call come first on PATH, and FLARMONY_CLAUDE points at one whenever a test does not set its own fake.
GUARD="$T/guard"; mkdir -p "$GUARD"
for g in claude codex; do   # --help and --version are harmless probes (claude_has_sid); anything else would be a real run
  cat > "$GUARD/$g" <<GUARDEOF
#!/bin/sh
case "\$1" in --help|--version) echo "usage: $g"; exit 0 ;; esac
echo "\$0 \$*" >> "$T/REAL-AGENT-CALLED"
exit 97
GUARDEOF
  chmod +x "$GUARD/$g"
done
export PATH="$GUARD:/usr/bin:/bin:/usr/sbin:/sbin"
export FLARMONY_CLAUDE="$GUARD/claude"
export HOME="$T/home"
export FLARMONY_STATE_DIR="$HOME/.flarmony-state"
export FLARMONY_CONF_DIR="$T/conf"
unset FLARMONY_NOW CODEX_SANDBOX CLAUDECODE
export FLARMONY_SYSLANG=en   # not the language of the machine the tests run on (3.0.144)
# W1: a machine that is set up — its dispatch job runs, Claude Code's sandbox tools are there (Linux); the tests of a
# machine that is not set them otherwise
mkdir -p "$T/sandbox-tools"; printf '#!/bin/sh\nexit 0\n' > "$T/sandbox-tools/bwrap"; cp "$T/sandbox-tools/bwrap" "$T/sandbox-tools/socat"
chmod +x "$T/sandbox-tools/bwrap" "$T/sandbox-tools/socat"
export FLARMONY_ASSUME_SCHEDULER=running FLARMONY_SANDBOX_PATH="$T/sandbox-tools" FLARMONY_BIN_DIR="$T/home-bin"
L="$FLARMONY_STATE_DIR/heavy.lock"
LOGF="$FLARMONY_STATE_DIR/events.log"
mkdir -p "$HOME" "$FLARMONY_CONF_DIR" "$HOME/lw/.flarmony-reports" "$HOME/qd/.flarmony-reports" "$HOME/gm/.flarmony-reports"
cat > "$FLARMONY_CONF_DIR/policy.conf" <<'EOF'
MAC_APP=swift
STALE_MIN=20
POLL_SEC=1
WAIT_MIN=20
AGING_MIN=60
PARK_TTL_MIN=60
ACTIVE_TTL_SEC=4
MAX_HOLD_MIN=90
REFRESH_SEC=1
MAX_ACTIVE=2
TICK_DAY_MIN=15
TICK_NIGHT_MIN=30
TICK_IDLE_MIN=60
IDLE_AFTER_MIN=180
TICK_PAUSED_MIN=60
NIGHT_FROM=1
NIGHT_TO=8
WORKING_TTL_MIN=1440
TZ_OFFSET_SEC=10800
TZ_LABEL=Istanbul
OWNER_NAME=Deniz
ASK_LANG=Turkish
MACMINI_WEEK_HOURS=5
QUOTA=off
ASK_WINDOWS=""
ASK_DEFAULT_HOURS=24
DRILL_MONTHLY=off
AUDIT_AI=off
CODEX_READ_FREE_5H=0
CODEX_READ_FREE_WEEK=0
CODEX_AUDIT_FREE=0
CODEX_LIMIT_SEC=0
APP_UPDATE=off
AUTO_SETUP=off
CODEX_READ_SCOPE=off
CODEX_WRITE_SCOPE=off
CI_SETUP_FIRST=off
SECTION_UPDATE=off
REVIEWER_LABELS="letswork=LW qrdump=QR"
EOF
cat > "$FLARMONY_CONF_DIR/projects.conf" <<'EOF'
# test projects
letswork | 2 | ~/lw | .flarmony-reports | letswork_l6 | letswork-l6 | 56320-56390 | test
qrdump   | 2 | ~/qd | .flarmony-reports | qrdump_k10  | qrdump-k10  | 55300-55399,8080 | test
gamma    | 2 | ~/gm | .flarmony-reports | -           | -           | 57000-57010 | test
EOF

DAY=1794819600     # Mon 16 Nov 2026 12:00 Istanbul
NIGHT=1794787200   # Mon 16 Nov 2026 03:00 Istanbul
WEEK=1794776400    # Mon 16 Nov 2026 00:00 Istanbul

pass=0; fail=0
mtime_of() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null; }
check() {  # check <name> <expected exit> <regex the output must match (any line)> <command…>
  local name="$1" want_rc="$2" want_out="$3" out rc
  shift 3
  out="$("$@" 2>&1)"; rc=$?
  if [ "$rc" = "$want_rc" ] && printf '%s\n' "$out" | grep -qE -- "$want_out"; then
    pass=$((pass + 1)); printf 'PASS  %-62s %s\n' "$name" "$(printf '%s' "$out" | head -n 1 | cut -c1-70)"
  else
    fail=$((fail + 1)); printf 'FAIL  %-62s exit %s (want %s)\n%s\n' "$name" "$rc" "$want_rc" "$(printf '%s\n' "$out" | sed 's/^/      | /')"
  fi
}
absent() {  # absent <name> <regex that must NOT match any output line> <command…>
  local name="$1" re="$2" out
  shift 2
  out="$("$@" 2>&1)"
  if printf '%s\n' "$out" | grep -qE -- "$re"; then
    fail=$((fail + 1)); printf 'FAIL  %-62s found /%s/\n%s\n' "$name" "$re" "$(printf '%s\n' "$out" | grep -E -- "$re" | sed 's/^/      | /')"
  else
    pass=$((pass + 1)); printf 'PASS  %s\n' "$name"
  fi
}
ok() {  # ok <name> <shell condition> [file to show on failure]
  if eval "$2"; then pass=$((pass + 1)); printf 'PASS  %s\n' "$1"
  else
    fail=$((fail + 1)); printf 'FAIL  %s   [%s]\n' "$1" "$2"
    [ -n "${3:-}" ] && [ -f "$3" ] && sed 's/^/      | /' "$3"
    [ -f "$LOGF" ] && tail -n 12 "$LOGF" | sed 's/^/      log| /'
  fi
}
reset() { rm -rf "$FLARMONY_STATE_DIR" "$HOME"/*/.flarmony-reports/queue; rm -f "$HOME"/*/.flarmony-reports/next_prompt.md; }
old_touch() { touch -t 200001010000 "$1"; }
cs() { "$CS" "$@"; }
at() { local t="$1"; shift; FLARMONY_NOW="$t" "$CS" "$@"; }
events() { grep -c " $1 " "$LOGF" 2>/dev/null || true; }
tok() { sed -n 's/^token=\([^ ]*\).*/\1/p'; }
dump() {  # dump <name> <command…>: the output saved as a contract fixture for the app's parsers (FLARMONY_CONTRACT_OUT)
  [ -n "${FLARMONY_CONTRACT_OUT:-}" ] || return 0
  local n="$1"; shift; mkdir -p "$FLARMONY_CONTRACT_OUT"; "$@" > "$FLARMONY_CONTRACT_OUT/$n.txt" 2> /dev/null || true
}

echo "== heavy lock: basics"
reset
check "lock: FREE when nobody holds it"                    0 '^FREE$' cs lock
check "acquire: ACQUIRED + token"                          0 '^ACQUIRED$' cs acquire letswork L1 build --wait 0
check "owner line: compatible prefix + token/prio/max/t"   0 '^project=letswork task=L1 step=build since=[0-9T:-]+Z token=[0-9a-f]+ prio=2 max=90 t=[0-9]+$' cat "$L/owner.txt"
check "held: another project is refused with the owner line" 1 '^project=letswork task=L1 step=build' cs acquire qrdump K1 device --wait 0
check "held: … and told its queue position"                1 '^QUEUED position=1 ' cs acquire qrdump K1 device --wait 0
check "refresh by the holder"                              0 '' cs refresh letswork
check "refresh by another project: not ours"               1 'not ours: project=letswork' cs refresh qrdump
check "release by another project: not ours"               1 'not ours: project=letswork' cs release qrdump
check "the lock is still letswork's"                       0 '^project=letswork' cs lock
check "release by the holder"                              0 '^RELEASED$' cs release letswork
check "release again: not held"                            1 'not held' cs release letswork
check "unknown project"                                    2 'unknown project' cs acquire nosuch X y --wait 0
check "usage: acquire without a step"                      2 'usage' cs acquire letswork L1
check "usage: unknown command"                             2 'usage|flarmony' cs grab
check "bad duration"                                       2 'bad duration' cs acquire letswork L1 s --wait abc
check "task/step are cleaned for the owner line"           0 '^ACQUIRED$' cs acquire letswork "my task" "a step;rm" --wait 0
check "… spaces and ; became -"                            0 'task=my-task step=a-step-rm ' cat "$L/owner.txt"
cs release letswork >/dev/null

echo "== tokens (a late holder cannot touch a newer hold)"
reset
TK="$(cs acquire letswork L2 build --wait 0 | tok)"
check "refresh with a wrong token: lost"                   1 'not ours \(lost\)' cs refresh letswork --token deadbeef
check "release with a wrong token: lost, lock kept"        1 'not ours \(lost\)' cs release letswork --token deadbeef
check "refresh with the right token"                       0 '' cs refresh letswork --token "$TK"
check "release with the right token"                       0 '^RELEASED$' cs release letswork --token "$TK"

echo "== stale locks and the 13 Nov format"
reset
mkdir -p "$L"; printf 'project=qrdump task=K99 step=emulator since=2026-11-13T15:00:00Z\n' > "$L/owner.txt"
check "old-format fresh lock: refused, owner line shown"   1 '^project=qrdump task=K99 step=emulator' cs acquire letswork L3 build --wait 0
old_touch "$L/owner.txt"
check "old-format stale lock: STALE-TAKEN with old owner"  0 '^STALE-TAKEN project=qrdump task=K99' cs acquire letswork L3 build --wait 0
check "… logged with the old owner line"                   0 'STALE-TAKEN project=letswork task=L3 .*from=\[project=qrdump task=K99' cat "$LOGF"
cs release letswork >/dev/null
mkdir -p "$L"
check "lock dir without owner.txt, fresh: refused"         1 'lock without owner.txt' cs acquire letswork L4 build --wait 0
old_touch "$L"
check "lock dir without owner.txt, stale: taken"           0 '^STALE-TAKEN \(lock without owner.txt\)' cs acquire letswork L4 build --wait 0
cs release letswork >/dev/null
mkdir -p "$L"; printf 'project=letswork task=L0 step=x since=2026-11-13T15:00:00Z\n' > "$L/owner.txt"
check "old-format own lock (no token): release by project" 0 '^RELEASED$' cs release letswork

echo "== stale takeover race: two takers of one stale lock, 15 rounds"
both=0; none=0
r=0
while [ "$r" -lt 15 ]; do
  reset; mkdir -p "$L"; printf 'project=gamma task=G0 step=old since=2026-11-13T15:00:00Z\n' > "$L/owner.txt"; old_touch "$L/owner.txt"
  cs acquire letswork R$r a --wait 0 > "$T/ra" 2>&1 & pa=$!
  cs acquire letswork R$r b --wait 0 > "$T/rb" 2>&1 & pb=$!
  wait "$pa"; ra=$?; wait "$pb"; rb=$?
  [ "$ra" = 0 ] && [ "$rb" = 0 ] && both=$((both + 1))
  [ "$ra" != 0 ] && [ "$rb" != 0 ] && none=$((none + 1))
  r=$((r + 1))
done
ok "never both take the stale lock (both=$both)"            '[ "$both" = 0 ]'
ok "one of them always gets it (none=$none)"                '[ "$none" = 0 ]'

echo "== mkdir race: three projects on a free lock, 10 rounds"
multi=0; zero=0; r=0
while [ "$r" -lt 10 ]; do
  reset
  cs acquire letswork M$r s --wait 0 > /dev/null 2>&1 & p1=$!
  cs acquire qrdump M$r s --wait 0 > /dev/null 2>&1 & p2=$!
  cs acquire gamma M$r s --wait 0 > /dev/null 2>&1 & p3=$!
  n=0; wait "$p1" && n=$((n + 1)); wait "$p2" && n=$((n + 1)); wait "$p3" && n=$((n + 1))
  [ "$n" -gt 1 ] && multi=$((multi + 1)); [ "$n" = 0 ] && zero=$((zero + 1))
  r=$((r + 1))
done
ok "exactly one winner every round (multi=$multi zero=$zero)" '[ "$multi" = 0 ] && [ "$zero" = 0 ]'

echo "== 3.0.103: a mkdir that says \"made\" to two racers (uutils' before 0.11.0, Ubuntu 26.04's)"
RMK="$T/racymkdir"; mkdir -p "$RMK"; RMKR="$(command -v mkdir)"
{ printf '#!/bin/bash\n# like uutils'"'"' mkdir before 0.11.0: a folder made meanwhile by another caller counts as made\n'
  printf '[ $# = 1 ] || exec %s "$@"\ncase "$1" in -*) exec %s "$@" ;; esac\n' "$RMKR" "$RMKR"
  printf '[ -e "$1" ] && { echo "mkdir: $1: File exists" >&2; exit 1; }\nsleep 0.05\n%s "$1" 2> /dev/null || [ -d "$1" ]\n' "$RMKR"
} > "$RMK/mkdir"; chmod +x "$RMK/mkdir"
both=0; r=0
while [ "$r" -lt 5 ]; do
  rm -rf "$T/rmk.d"; "$RMK/mkdir" "$T/rmk.d" 2> /dev/null & pa=$!; "$RMK/mkdir" "$T/rmk.d" 2> /dev/null & pb=$!
  wait "$pa"; ra=$?; wait "$pb"; rb=$?; [ "$ra" = 0 ] && [ "$rb" = 0 ] && both=$((both + 1)); r=$((r + 1))
done
ok "the stand-in mkdir says made to both racers ($both of 5)" '[ "$both" -gt 0 ]'
both=0; none=0; r=0
while [ "$r" -lt 8 ]; do
  reset; mkdir -p "$L"; printf 'project=gamma task=G0 step=old since=2026-11-13T15:00:00Z\n' > "$L/owner.txt"; old_touch "$L/owner.txt"
  env PATH="$RMK:$PATH" "$CS" acquire letswork U$r a --wait 0 > /dev/null 2>&1 & pa=$!
  env PATH="$RMK:$PATH" "$CS" acquire letswork U$r b --wait 0 > /dev/null 2>&1 & pb=$!
  wait "$pa"; ra=$?; wait "$pb"; rb=$?
  [ "$ra" = 0 ] && [ "$rb" = 0 ] && both=$((both + 1)); [ "$ra" != 0 ] && [ "$rb" != 0 ] && none=$((none + 1))
  r=$((r + 1))
done
ok "… a stale heavy lock: never both take it (both=$both none=$none)" '[ "$both" = 0 ] && [ "$none" = 0 ]'
multi=0; zero=0; r=0
while [ "$r" -lt 8 ]; do
  reset
  env PATH="$RMK:$PATH" "$CS" acquire letswork V$r s --wait 0 > /dev/null 2>&1 & p1=$!
  env PATH="$RMK:$PATH" "$CS" acquire qrdump V$r s --wait 0 > /dev/null 2>&1 & p2=$!
  env PATH="$RMK:$PATH" "$CS" acquire gamma V$r s --wait 0 > /dev/null 2>&1 & p3=$!
  n=0; wait "$p1" && n=$((n + 1)); wait "$p2" && n=$((n + 1)); wait "$p3" && n=$((n + 1))
  [ "$n" -gt 1 ] && multi=$((multi + 1)); [ "$n" = 0 ] && zero=$((zero + 1))
  r=$((r + 1))
done
ok "… a free heavy lock: one winner every round (multi=$multi zero=$zero)" '[ "$multi" = 0 ] && [ "$zero" = 0 ]'
KR="$T/kv.rmk"; : > "$KR"
kvr() { env PATH="$RMK:$PATH" bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; i=0; while [ \$i -lt 30 ]; do i=\$((i + 1)); kv_set '$KR' $1 \$i; [ \"\$(kv_get '$KR' $1)\" = \$i ] || echo LOST; done"; }
kvr a > "$T/kvr.a" & KP1=$!; kvr b > "$T/kvr.b" & KP2=$!; wait "$KP1" "$KP2"
check "… two kv_set writers: no write lost"                0 '^0$' sh -c "cat '$T/kvr.a' '$T/kvr.b' | grep -c LOST; true"
check "… both last values there"                           0 '^a=30 b=30$' sh -c "sort '$KR' | tr '\n' ' ' | sed 's/ \$//'"
KR="$T/fl.rmk"; : > "$KR"
flr() { env PATH="$RMK:$PATH" bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; i=0; while [ \$i -lt 20 ]; do i=\$((i + 1)); file_lock '$KR' || { echo NOLOCK; continue; }; n=\$(wc -l < '$KR'); sleep 0.01; echo $1\$i >> '$KR'; [ \$(wc -l < '$KR') = \$((n + 1)) ] || echo RACED; rm -rf '$KR.lock'; done"; }
flr a > "$T/flr.a" & KP1=$!; flr b > "$T/flr.b" & KP2=$!; wait "$KP1" "$KP2"
check "… two file_lock writers: one at a time"             0 '^0$' sh -c "cat '$T/flr.a' '$T/flr.b' | grep -c -E 'RACED|NOLOCK'; true"
check "… all 40 lines there"                               0 '^40$' sh -c "wc -l < '$KR' | tr -d ' '"
rm -rf "$RMK" "$T/rmk.d" "$T/kv.rmk" "$T/fl.rmk" "$T"/kvr.? "$T"/flr.?

echo "== fairness: a chain cannot re-take the lock while someone waits"
reset
cs acquire letswork L5 step1 --wait 0 > /dev/null
cs acquire qrdump K5 device --wait 30s > "$T/q5" 2>&1 & pq=$!
sleep 2
cs release letswork > /dev/null
check "chain's next step right after release: refused (qrdump waits)" 1 'QUEUED position=[12] ' cs acquire letswork L5 step2 --wait 0
wait "$pq"; rq=$?
ok "the waiting qrdump got the lock (exit $rq)"            '[ "$rq" = 0 ] && grep -q "^ACQUIRED" "$T/q5"' "$T/q5"
check "lock is qrdump's"                                   0 '^project=qrdump task=K5' cs lock
check "WAIT-START was logged for qrdump"                   0 'WAIT-START project=qrdump task=K5' cat "$LOGF"
check "letswork keeps its place: position 1 now"           1 'QUEUED position=1 ' cs acquire letswork L5 step2 --wait 0
cs release qrdump > /dev/null

echo "== priority and aging"
reset
cs acquire gamma G1 hold --wait 0 > /dev/null
cs acquire letswork L6 build --wait 30s > "$T/l6" 2>&1 & pl=$!
sleep 2
cs acquire qrdump K6 device --prio 1 --wait 30s > "$T/k6" 2>&1 & pk=$!
sleep 2
cs release gamma > /dev/null
wait "$pk"; rk=$?
ok "P1 qrdump (came later) goes before P2 letswork"        '[ "$rk" = 0 ] && grep -q "^ACQUIRED" "$T/k6"' "$T/k6"
ok "letswork still waiting meanwhile"                      'kill -0 "$pl" 2>/dev/null'
cs release qrdump > /dev/null
wait "$pl"; rl=$?
ok "then letswork gets it"                                 '[ "$rl" = 0 ] && grep -q "^ACQUIRED" "$T/l6"' "$T/l6"
cs release letswork > /dev/null
reset
cs acquire gamma G2 hold --wait 0 > /dev/null
cs acquire letswork L7 build --wait 0 > /dev/null
OLD=$(( $(date -u +%s) - 3700 ))
sed "s/ since=[0-9]* / since=$OLD /" "$FLARMONY_STATE_DIR/queue/letswork" > "$T/tk" && mv "$T/tk" "$FLARMONY_STATE_DIR/queue/letswork"
check "status: the 61-min ticket is aged to the front"     0 '1\. letswork L7 build P2 .*aged to front' cs status
cs acquire letswork L7 build --wait 30s > "$T/l7" 2>&1 & pl=$!
sleep 2
cs acquire qrdump K7 device --prio 1 --wait 30s > "$T/k7" 2>&1 & pk=$!
sleep 2
cs release gamma > /dev/null
wait "$pl"; rl=$?
ok "aged P2 letswork goes before a fresh P1"               '[ "$rl" = 0 ] && grep -q "^ACQUIRED" "$T/l7"' "$T/l7"
ok "… its place was kept (since unchanged)"                'grep -q "waited=37[0-9][0-9]" "$T/l7"'
cs release letswork > /dev/null; wait "$pk"; cs release qrdump > /dev/null

echo "== parked tickets: keep the place, do not block, expire"
reset
cs acquire gamma G3 hold --wait 0 > /dev/null
cs acquire letswork L8 build --wait 0 > /dev/null
S1="$(sed -n 's/.* since=\([0-9]*\) .*/\1/p' "$FLARMONY_STATE_DIR/queue/letswork")"
sleep 1
cs acquire letswork L8 build --wait 0 > /dev/null
S2="$(sed -n 's/.* since=\([0-9]*\) .*/\1/p' "$FLARMONY_STATE_DIR/queue/letswork")"
ok "a second call keeps 'since' ($S1 = $S2)"               '[ -n "$S1" ] && [ "$S1" = "$S2" ]'
check "the ticket is parked"                               0 'state=parked' cat "$FLARMONY_STATE_DIR/queue/letswork"
cs release gamma > /dev/null
check "a parked ticket does not block another project"     0 '^ACQUIRED$' cs acquire qrdump K8 device --wait 0
cs release qrdump > /dev/null
check "an untouched parked ticket expires after 60 min"    0 '^IDLE' at $(( $(date -u +%s) + 3700 )) tick gamma
ok "… and is gone"                                         '[ ! -f "$FLARMONY_STATE_DIR/queue/letswork" ]'
check "… logged as WAIT-ABANDONED"                         0 'WAIT-ABANDONED project=letswork task=L8' cat "$LOGF"

echo "== long holds (K8)"
reset
cs acquire letswork L9 rehearsal --wait 0 --max 1 > /dev/null
N9=$(( $(date -u +%s) + 120 ))
check "refresh past --max: OVERDUE, refused"               1 'OVERDUE' at "$N9" refresh letswork
check "… OVERDUE logged"                                   0 'OVERDUE project=letswork task=L9' cat "$LOGF"
at "$N9" refresh letswork > /dev/null 2>&1
ok "… only once"                                           '[ "$(events OVERDUE)" = 1 ]'
check "status shows OVERDUE"                               0 'OVERDUE \(max 1m\)' at "$N9" status
old_touch "$L/owner.txt"
check "status shows STALE once not refreshed for 20 min"   0 'STALE \(next acquire takes it\)' cs status
check "next acquire takes the overdue+stale lock"          0 '^STALE-TAKEN project=letswork task=L9' cs acquire qrdump K9 device --wait 0
cs release qrdump > /dev/null

echo "== run"
reset
check "run: command runs under the lock, exit 0"           0 '' cs run letswork L10 build --wait 5s -- sh -c "cat '$FLARMONY_STATE_DIR/heavy.lock/owner.txt' > '$T/ran1'"
ok "… the command saw letswork's owner line"               'grep -q "^project=letswork task=L10 step=build" "$T/ran1"'
check "… lock released afterwards"                         0 '^FREE$' cs lock
check "run: the command's failure exit is passed on (3)"   3 '' cs run letswork L10 test --wait 5s -- sh -c 'exit 3'
check "… lock released after a failure"                    0 '^FREE$' cs lock
cs acquire gamma G10 hold --wait 0 > /dev/null
check "run: not acquired within --wait → 75, not run"      75 'NOT-RUN' cs run letswork L10 e2e --wait 2s -- touch "$T/ran3"
ok "… the command did not run"                             '[ ! -f "$T/ran3" ]'
check "… its queue place is kept (parked)"                 0 'state=parked' cat "$FLARMONY_STATE_DIR/queue/letswork"
cs release gamma > /dev/null
"$CS" run letswork L11 long --wait 5s -- sleep 4 > /dev/null 2>&1 & pr=$!
sleep 1; old_touch "$L/owner.txt"; sleep 2
ok "run refreshes the lock in the background"              '[ -n "$(find "$L/owner.txt" -mmin -1 2>/dev/null)" ]'
wait "$pr"
printf 'REFRESH_SEC=300\n' >> "$FLARMONY_CONF_DIR/policy.conf"
S0=$(date -u +%s); OUT="$("$CS" run letswork L11b quick --wait 5s -- echo done-quick 2>/dev/null)"; S1=$(date -u +%s)
sed -i.bak '/^REFRESH_SEC=300$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
ok "run's stdout can be captured: no keeper sleep holds it ($(( S1 - S0 ))s)" '[ $(( S1 - S0 )) -lt 10 ] && [ "$OUT" = done-quick ]'
"$CS" run letswork L12 killed --wait 5s -- sleep 30 > /dev/null 2>&1 & pr=$!
sleep 2; kill -TERM "$pr"; wait "$pr"; rr=$?
ok "run killed with TERM → exit 143 (got $rr)"             '[ "$rr" = 143 ]'
check "… and the lock is released"                         0 '^FREE$' cs lock

cs acquire gamma G13 hold --wait 0 > /dev/null
"$CS" run letswork L13 queued --wait 60s -- touch "$T/ran13" > /dev/null 2>&1 & pr=$!
sleep 2; kill -TERM "$pr"; wait "$pr"; rr=$?
ok "run killed while queued → exit 143 (got $rr)"           '[ "$rr" = 143 ]'
cs release gamma > /dev/null; sleep 3
check "… its acquire stopped too: the lock stays free"     0 '^FREE$' cs lock
ok "… and the command never ran"                           '[ ! -f "$T/ran13" ]'
check "run with a bad option value: usage error, not 75"   2 'bad --prio' cs run letswork L13 x --prio high -- true
cs acquire letswork L13 a --wait 0 > /dev/null
check "own project holds it: a NOTE says so"               1 '^NOTE the lock is held by this project' cs acquire letswork L13 b --wait 0
cs release letswork > /dev/null

echo "== tick (K5, K6) and task slots (K4)"
reset
PL="$HOME/lw/.flarmony-reports/next_prompt.md"
check "no prompt, day: IDLE every 15 min"                  0 '^IDLE interval=15$' at "$DAY" tick letswork
check "no prompt, night (03:00): IDLE every 30 min"        0 '^IDLE interval=30$' at "$NIGHT" tick letswork
at $(( DAY - 4 * 3600 )) task start letswork L13 > /dev/null; at $(( DAY - 4 * 3600 )) task done letswork L13 > /dev/null
check "3 h without a task: IDLE every 60 min"              0 '^IDLE interval=60$' at "$DAY" tick letswork
printf '# Task L14\nbody\n' > "$PL"
check "prompt still being written: IDLE + note"            0 '^IDLE interval=15 note=prompt-incomplete$' at "$DAY" tick letswork
printf '# Task L14\nbody\n# end of prompt\n\n' > "$PL"
check "complete prompt: TAKE at the project's prio"        0 '^TAKE prio=2 interval=15$' at "$DAY" tick letswork
printf '# Task L14\nPriority: P1\nbody\n# end of prompt\n' > "$PL"
check "Priority: P1 in the header: TAKE prio=1"            0 '^TAKE prio=1 interval=15$' at "$DAY" tick letswork
check "task start takes the pending prio"                  0 '^STARTED task=L14 prio=1$' at "$DAY" task start letswork L14
check "acquire inherits the task's prio"                   0 '^ACQUIRED$' cs acquire letswork L14 build --wait 0
check "… owner line prio=1"                                0 ' prio=1 ' cat "$L/owner.txt"
check "working: CONTINUE"                                  0 '^CONTINUE task=L14 interval=15$' at "$DAY" tick letswork
check "task done while holding the lock: WARN"             0 'WARN heavy lock still held by letswork' at "$DAY" task done letswork L14
check "idle while holding the lock: note"                  0 'note=heavy-lock-held' at "$DAY" tick letswork
cs release letswork > /dev/null
rm -f "$PL"
n1="$(events TICK)"; at "$DAY" tick letswork > /dev/null; at "$DAY" tick letswork > /dev/null; n2="$(events TICK)"
ok "TICK is logged only when the directive/interval changes (${n1} -> ${n2})" '[ $((n2 - n1)) -le 1 ]'

reset
printf '# Task L15\nbody\n# end of prompt\n' > "$PL"
check "budget: default normal"                             0 '^normal$' cs budget
check "budget tight"                                       0 '^budget tight$' cs budget tight
check "tight: a P2 prompt waits (PAUSED, 60 min)"          0 '^PAUSED reason=budget-tight interval=60$' at "$DAY" tick letswork
printf '# Task L15\nPriority: P1\n# end of prompt\n' > "$PL"
check "tight: a P1 prompt is taken"                        0 '^TAKE prio=1 ' at "$DAY" tick letswork
check "budget stop"                                        0 '^budget stop$' cs budget stop
check "stop: nothing is taken"                             0 '^PAUSED reason=budget-stop interval=60$' at "$DAY" tick letswork
check "budget: bad mode refused"                           2 'usage' cs budget off
check "budget change logged"                               0 'BUDGET mode=stop from=tight' cat "$LOGF"
cs budget normal > /dev/null

reset
printf '# Task L16\n# end of prompt\n' > "$PL"
cs task start qrdump K16 > /dev/null; cs task start gamma G16 > /dev/null
check "two executors working: a third prompt waits (HOLD)" 0 '^HOLD reason=slots busy=qrdump,gamma interval=[0-9]+$' cs tick letswork
check "task start with no free slot: HOLD, exit 1"         1 '^HOLD slots=2/2' cs task start letswork L16
cs task start letswork L16 > /dev/null 2>&1
ok "WAIT-SLOT logged once"                                 '[ "$(events WAIT-SLOT)" = 1 ]'
cs task done gamma G16 > /dev/null
# a headless run started for gamma, not yet at its task start: it holds a slot too (3.0.0)
mkdir -p "$FLARMONY_STATE_DIR/runs/gamma"; printf 'pid=%s\nts=x\nstarted=%s\n' "$$" "$(date +%s)" > "$FLARMONY_STATE_DIR/runs/gamma/current"
check "a run launched but not yet started holds a slot"    0 '^HOLD reason=slots busy=qrdump gamma|^HOLD reason=slots busy=qrdump,gamma' cs tick letswork
rm -f "$FLARMONY_STATE_DIR/runs/gamma/current"
check "a slot frees up: task start works"                  0 '^STARTED task=L16' cs task start letswork L16
check "TASK-DONE logged with duration"                     0 'TASK-DONE project=gamma task=G16 status=done took=' cat "$LOGF"

echo "== residents (K9)"
reset
check "resident add needs --until"                         2 'needs --until' cs resident add qrdump emulator
check "resident add"                                       0 '^REGISTERED qrdump emulator until' cs resident add qrdump emulator --until 30 --note "K17 device test"
check "resident list"                                      0 '^qrdump emulator since .* until .* K17 device test' cs resident list
check "overdue resident: tick note"                        0 'note=resident-overdue:emulator' at $(( $(date -u +%s) + 3600 )) tick qrdump
check "… RESIDENT-OVERDUE logged"                          0 'RESIDENT-OVERDUE project=qrdump what=emulator' cat "$LOGF"
check "status lists it as OVERDUE"                         0 'qrdump emulator .*OVERDUE' at $(( $(date -u +%s) + 3600 )) status
check "extend: add again"                                  0 '^REGISTERED' cs resident add qrdump emulator --until 60
check "task done warns about it"                           0 'WARN still registered as running: emulator' cs task done qrdump K17
check "resident rm"                                        0 '^REMOVED qrdump emulator' cs resident rm qrdump emulator
check "resident rm again: not registered"                  1 'not registered' cs resident rm qrdump emulator

echo "== status, report, doctor"
reset
check "status on an empty state"                           0 'HEAVY LOCK' cs status
check "… lock free, queue empty"                           0 '^  empty$' cs status
check "… every registered project listed"                  0 '^  gamma ' cs status
mkdir -p "$FLARMONY_STATE_DIR"
{ echo "2026-11-10T09:00:00Z t=$(( WEEK - 604800 + 3600 )) ACQUIRED project=qrdump task=K1 step=x prio=2 waited=19000"
  echo "2026-11-16T09:00:00Z t=$(( WEEK + 3600 )) ACQUIRED project=letswork task=L1 step=x prio=2 waited=12000"
  echo "2026-11-16T09:00:00Z t=$(( WEEK + 7200 )) WAIT-ABANDONED project=qrdump task=K2 step=y waited=7000"; } > "$LOGF"
check "report: two weeks over 5 h → Mac mini criterion MET" 0 'Mac mini criterion: MET' at "$DAY" report 2
check "report: per-project lines"                          0 'letswork +3h20m +waits>=1m +1 +longest 3h20m' at "$DAY" report 2
check "status: this week / last week"                      0 'this week 5h16m .* last week 5h16m' at "$DAY" status
check "status: criterion line"                             0 'Mac mini criterion MET' at "$DAY" status
echo "2026-11-16T09:00:00Z t=$(( WEEK + 3600 )) ACQUIRED project=letswork task=L1 step=x prio=2 waited=60" > "$LOGF"
check "report: not met"                                    0 'not met' at "$DAY" report 2
check "doctor: test config is clean"                       0 '0 error' cs doctor
mkdir -p "$T/badconf"; cp "$FLARMONY_CONF_DIR/policy.conf" "$T/badconf/"
cat > "$T/badconf/projects.conf" <<'EOF'
aa | 2 | ~/lw | .flarmony-reports | emu1 | - | 56300-56400 | x
bb | 2 | ~/qd | .flarmony-reports | emu1 | - | 56390,9000 | x
EOF
check "doctor: overlapping ports"                          1 'ERROR ports 56300-56400 \(aa\) overlap 56390-56390 \(bb\)' env FLARMONY_CONF_DIR="$T/badconf" "$CS" doctor
check "doctor: shared emulator"                            1 'ERROR emulator emu1 used by aa and bb' env FLARMONY_CONF_DIR="$T/badconf" "$CS" doctor

echo "== brief (menu-bar app)"
reset
check "brief on an empty state"                            0 '^lock\|FREE$' cs brief
check "… version, budget, slots, waits records"            0 '^w\|0\|0\|0$' cs brief
cs acquire letswork L30 build --wait 0 > /dev/null
cs acquire qrdump K30 device --wait 0 > /dev/null
cs task start qrdump K30 > /dev/null
cs resident add qrdump demo --until 60 --note "a|b" > /dev/null
check "brief: the holder"                                  0 '^lock\|HELD\|letswork\|L30\|build\|[0-9]+\|[0-9]+\|-$' cs brief
check "brief: the queue"                                   0 '^q\|1\|qrdump\|K30\|device\|2\|parked\|[0-9]+\|0$' cs brief
check "brief: an executor at work"                         0 '^x\|qrdump\|2\|working\|K30\|[0-9]+\|' cs brief
check "brief: a resident; | in a note becomes /"           0 '^r\|qrdump\|demo\|.*\|0\|a/b$' cs brief
check "brief: every record has its field count"            0 '^ok$' sh -c "'$CS' brief | awk -F'|' '{ n[\$1]=NF } \$1==\"lock\" && NF!=2 && NF!=8 { bad=1 } \$1==\"q\" && NF!=9 { bad=1 } \$1==\"x\" && NF!=11 { bad=1 } \$1==\"r\" && NF!=7 { bad=1 } END { print bad ? \"bad\" : \"ok\" }'"
cs release letswork > /dev/null

echo "== projects (add / list / files / rm), progress, events"
reset
mkdir -p "$HOME/newp/.flarmony-reports" "$HOME/newp/.claude"
check "project add: registered"                            0 '^ADDED newp$' cs project add newp --path "$HOME/newp" --prio 3 --emulator newp_e1 --ports 58000-58010 --note "new one"
check "… the line in projects.conf (home as ~)"            0 '^newp \| 3 \| ~/newp \| .flarmony-reports \| newp_e1 \| - \| 58000-58010 \| new one$' cat "$FLARMONY_CONF_DIR/projects.conf"
check "… its CLAUDE section, filled"                       0 'registered as \*\*`newp`\*\*' cat "$FLARMONY_CONF_DIR/rollout/newp/CLAUDE_section.md"
absent "… no placeholder left in the section"                '<name>|<emulator>|<simulator>|<ports>|<designdoc>' cat "$FLARMONY_CONF_DIR/rollout/newp/CLAUDE_section.md"
check "… the design document of this install (3.0.102)"    0 'design in `~/flarmony/(DESIGN|ARCHITECTURE)\.md`' cat "$FLARMONY_CONF_DIR/rollout/newp/CLAUDE_section.md"
absent "… values are inserted without quotes"                '"newp"' cat "$FLARMONY_CONF_DIR/rollout/newp/CLAUDE_section.md"
check "… the join prompt names the project"                0 'join flarmony' cat "$FLARMONY_CONF_DIR/rollout/newp/prompt_join.md"
mkdir -p "$HOME/a&b dir"
cs project add andp --path "$HOME/a&b dir" > /dev/null
check "… & and spaces in a path are kept literally"        0 'folder `~/a&b dir`' cat "$FLARMONY_CONF_DIR/rollout/andp/prompt_join.md"
cs project rm andp > /dev/null
check "… the start prompt"                                 0 'flarmony tick newp' cat "$FLARMONY_CONF_DIR/rollout/newp/start_prompt.txt"
check "… the scheduled reviewer prompt, folder filled"     0 'the project is ~/mnt/newp,' cat "$FLARMONY_CONF_DIR/rollout/newp/reviewer_prompt.md"
check "… and the reports folder"                           0 'reports folder: ~/mnt/newp/\.flarmony-reports, or ~/mnt/newp/\.cc-reports' cat "$FLARMONY_CONF_DIR/rollout/newp/reviewer_prompt.md"
check "… R everywhere after that"                          0 'Read R/HANDOFF_reviewer.md' cat "$FLARMONY_CONF_DIR/rollout/newp/reviewer_prompt.md"
absent "… no placeholder left in it"                         '<name>|<folder>|<reports>' cat "$FLARMONY_CONF_DIR/rollout/newp/reviewer_prompt.md"
check "… the headless prompt names the project"            0 'executor of the project "newp"' cat "$FLARMONY_CONF_DIR/rollout/newp/headless_prompt.txt"
check "… logged"                                           0 'PROJECT-ADD project=newp prio=3' cat "$LOGF"
check "project list: one P record per project"             0 '^P\|newp\|3\|'"$HOME"'/newp\|.flarmony-reports\|newp_e1\|-\|58000-58010\|new one\|none$' cs project list
dump project-list cs project list
# 3.0.42 (the owner: "kurulum en basit ve kolay haliyle olmalı"): adding a project is the only step; it sets itself up
printf 'AUTO_SETUP=on\n' >> "$FLARMONY_CONF_DIR/policy.conf"; mkdir -p "$HOME/autop"
check "project add: it sets itself up (3.0.42)"            0 '^setup=auto: the reviewer on this (Mac|machine) sets autop up' cs project add autop --path "$HOME/autop"
sed -i.bak '/^AUTO_SETUP=on$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
check "… in the background"                                0 '^headless$' cs mode autop
check "… its reviewer on this Mac"                         0 '^local minute=' cs reviewer runner autop
check "… started at the next dispatch"                     0 '^asap=1$' cat "$FLARMONY_STATE_DIR/reviewer/autop.local"
ok "… its reports folder at once (3.0.48)"       '[ -d "$HOME/autop/.flarmony-reports" ]'
check "… the skill for Claude Code"                        0 'skills/reviewer-executor-loop$' readlink "$HOME/.claude/skills/reviewer-executor-loop"
check "… PROJECT-SETUP logged"                             0 'PROJECT-SETUP project=autop mode=headless runner=local sandbox=on claude_md=written' cat "$LOGF"
check "… no CLAUDE.md: Flarmony writes it, title and section" 0 '^## Executor scheduling and the heavy-step lock' cat "$HOME/autop/CLAUDE.md"
check "… its title first"                                  0 '^# autop$' head -n 1 "$HOME/autop/CLAUDE.md"
check "… its first run sets it up and asks Deniz"          0 'this is its first run' cs reviewer prompt autop
check "… with this Mac's paths, its reports folder"        0 "the project is $HOME/autop, .*R below is the project's reports folder: $HOME/autop/\.flarmony-reports\." cs reviewer prompt autop
check "… the questions in Turkish, nothing queued"         0 'Queue nothing and write no prompt' cs reviewer prompt autop
absent "… no placeholder left"                               '<name>|<folder>|<reports>|<label>|~/mnt/' cs reviewer prompt autop
mkdir -p "$HOME/autop/.flarmony-reports"; echo "# x" > "$HOME/autop/.flarmony-reports/HANDOFF_reviewer.md"
check "… once set up, the hourly prompt"                   0 'This task runs every hour from 08:00' cs reviewer prompt autop
check "… which applies the setup section"                  0 'If it has a section "## Setup \(until Deniz answers' cs reviewer prompt autop
cs project rm autop > /dev/null; rm -rf "$HOME/autop" "$HOME/.claude/skills" "$FLARMONY_STATE_DIR/mode/autop" "$FLARMONY_STATE_DIR/projset/autop" "$FLARMONY_STATE_DIR/reviewer/autop.local"
check "… without AUTO_SETUP: only registered"              1 '' sh -c "mkdir -p '$HOME/autoq'; '$CS' project add autoq --path '$HOME/autoq' | grep -q setup=auto"
echo "# mine" > "$HOME/autoq/CLAUDE.md"
check "project setup: the same for a project added before"  0 '^setup=auto: the reviewer on this (Mac|machine) sets autoq up' cs project setup autoq
check "… its own CLAUDE.md kept as it is"                  0 '^# mine$' cat "$HOME/autoq/CLAUDE.md"
check "… claude_md=kept"                                   0 'PROJECT-SETUP project=autoq .*claude_md=kept' cat "$LOGF"
check "… not from a mounted view"                          2 'not allowed from a mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" project setup autoq
cs project rm autoq > /dev/null; rm -rf "$HOME/autoq" "$HOME/.claude/skills" "$FLARMONY_STATE_DIR/mode/autoq" "$FLARMONY_STATE_DIR/projset/autoq" "$FLARMONY_STATE_DIR/reviewer/autoq.local"
# 3.0.42 (the owner): a new project — Flarmony makes its folder and starts git, then adds it
mkdir -p "$HOME/pnew" "$HOME/newr"
check "project new: made and added (3.0.42)"               0 '^ADDED newq$' cs project new newq --in "$HOME/pnew"
ok "… its folder with git"                                 '[ -d "$HOME/pnew/newq/.git" ]'
check "… PROJECT-NEW"                                      0 'PROJECT-NEW project=newq' cat "$LOGF"
check "… an existing folder: added as one, not made"       2 'already exists: add it as an existing project' cs project new newr --in "$HOME"
check "… a refused add takes the folder it made with it"   1 'NOT MADE: .*/pnew/news removed again' cs project new news --in "$HOME/pnew" --ports 58005
ok "… gone"                                                '[ ! -e "$HOME/pnew/news" ]'
check "… no --in: the home folder (NEW_PROJECT_DIR empty)" 0 '^ADDED newu$' cs project new newu
ok "… there"                                               '[ -d "$HOME/newu/.git" ]'
printf 'AUTO_SETUP=on\n' >> "$FLARMONY_CONF_DIR/policy.conf"
check "… and it sets itself up"                            0 '^setup=auto: ' cs project new newt --in "$HOME/pnew"
sed -i.bak '/^AUTO_SETUP=on$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
check "… its CLAUDE.md written"                            0 '^# newt$' head -n 1 "$HOME/pnew/newt/CLAUDE.md"
check "… its first run told it is a new project"           0 'it is a new project Flarmony has just made' cs reviewer prompt newt
check "… in the OS sandbox from the start (3.0.43)"   0 'PROJECT-SETUP project=newt .*sandbox=on' cat "$LOGF"
check "project new piped into head: made, its folder kept (3.0.43)" 0 '^ADDED newp2$' sh -c "cd '$HOME/pnew' && '$CS' project new newp2 --in . | head -n 1"
ok "… an absolute path registered, the folder there"      '[ -d "$HOME/pnew/newp2/.git" ] && grep -q "^newp2 | 2 | ~/pnew/newp2 " "$FLARMONY_CONF_DIR/projects.conf"'
check "… --path refused: it makes its own folder"         2 'no --path' cs project new newp3 --path "$HOME/pnew"
check "… not inside another project's folder (3.0.46)" 2 "inside the project gamma's folder" cs project new inner --in "$HOME/gm"
ok "… and not made"                                        '[ ! -e "$HOME/gm/inner" ]'
cs project rm newp2 > /dev/null
for q in newq newu newt; do cs project rm "$q" > /dev/null; rm -f "$FLARMONY_STATE_DIR/mode/$q" "$FLARMONY_STATE_DIR/projset/$q" "$FLARMONY_STATE_DIR/reviewer/$q.local"; done
rm -rf "$HOME/pnew" "$HOME/newr" "$HOME/newu" "$HOME/.claude/skills"
check "project add: taken name"                            2 'already registered' cs project add newp --path "$HOME/newp"
mkdir -p "$HOME/newp/sub"
check "project add: inside another project's folder (3.0.47)" 2 'one inside the other' cs project add nested --path "$HOME/newp/sub"
check "… also given as a relative path"                     2 'one inside the other' sh -c 'cd "$1" && shift && exec "$@"' x "$HOME/newp" "$CS" project add nested --path sub
check "… or around one"                                   2 'one inside the other' cs project add around --path "$HOME"
mkdir -p "$HOME/otherp"
check "project add: overlapping ports refused"             1 'ERROR ports' cs project add other --path "$HOME/otherp" --ports 58005
absent "… and not written"                                   '^other ' cat "$FLARMONY_CONF_DIR/projects.conf"
check "project add: shared emulator refused"               1 'ERROR emulator newp_e1' cs project add other --path "$HOME/otherp" --emulator newp_e1
check "project add: bad name"                              2 'use a-z' cs project add "Bad Name" --path "$HOME/newp"
check "project add: missing folder"                        2 'is not a folder' cs project add other --path "$HOME/nope"
check "project add: | in a value"                          2 'no \| in values' cs project add other --path "$HOME/otherp" --note "a|b"
check "project add: option without a value"                2 'needs a value' cs project add other --path
check "project files: rewrites, keeps the start prompt"    0 '^files=' sh -c "echo custom > '$FLARMONY_CONF_DIR/rollout/newp/start_prompt.txt'; '$CS' project files newp"
check "… custom start prompt kept"                         0 '^custom$' cat "$FLARMONY_CONF_DIR/rollout/newp/start_prompt.txt"
printf '{"sessionId":"x","pid":%s,"procStart":"y","acquiredAt":1}\n' "$$" > "$HOME/newp/.claude/scheduled_tasks.lock"
check "session: a live pid that is not claude counts as none" 0 '\|none$' sh -c "'$CS' project list | grep '^P|newp|'"
printf '# Task N1 — a test\n\nStatus: in progress\n\n## Progress (UTC)\n- 10:00 UTC — one\n- 10:05 UTC — two | half\n- 10:09 UTC — three\n\n## Results\n- not progress\n' > "$HOME/newp/.flarmony-reports/task_N1.md"
check "progress: title and status"                         0 '^T\|task_N1.md\|Task N1 — a test\|in progress\|[0-9]+$' cs progress newp 2
check "progress: only the last n Progress lines"           0 '^L\|10:05 UTC — two / half$' cs progress newp 2
dump progress cs progress newp 2
absent "… not the first, not other sections"                 '— one$|not progress' cs progress newp 2
check "progress: a project without reports"                0 '^T\|-\|-\|-\|-$' cs progress gamma
check "events: e records"                                  0 '^e\|[0-9.]+ [0-9:]+\|PROJECT-ADD project=newp' cs events 40
check "project rm"                                         0 '^REMOVED newp' cs project rm newp
absent "… gone from projects.conf"                           '^newp ' cat "$FLARMONY_CONF_DIR/projects.conf"
check "… unknown afterwards"                               2 'unknown project' cs project rm newp

echo "== modes and headless runs (Phase 2; a fake claude stands in for the real one)"
reset
cat > "$T/fake-claude" <<'FAKE'
#!/bin/bash
# fake `claude -p <prompt> [flags]`: takes the prompt like the headless executor would, then ends
# its --help names --settings, as every claude since 2.0 does: no unattended run starts without the guard (3.0.52)
[ "${1:-}" = --help ] && { echo "  --settings <file-or-json>"; exit 0; }
echo "ARGS: $*" >> "$FAKE_LOG"
[ "${FAKE_EARLY:-0}" = 1 ] && exit 2
[ -n "${FAKE_LIMIT:-}" ] && { echo "$FAKE_LIMIT"; exit "${FAKE_LIMIT_RC:-1}"; }
[ "${1:-}" = -p ] || exit 2
proj="$(printf '%s' "$2" | sed -n 's/.*the project "\([^"]*\)".*/\1/p' | head -n 1)"
rd=.flarmony-reports
[ -f "$rd/next_prompt.md" ] || exit 0
id="$(sed -n 's/^# Task \([A-Za-z0-9]*\).*/\1/p' "$rd/next_prompt.md" | head -n 1)"
"$CS" task start "$proj" "$id" > /dev/null || exit 0
mv "$rd/next_prompt.md" "$rd/prompt_$id.taken.md"
if [ -n "${FAKE_LIMIT_LATE:-}" ]; then   # Claude's limit after the task started (3.0.59); FAKE_LATE_EDIT: it changed a file first
  [ "${FAKE_LATE_EDIT:-0}" = 1 ] && echo edit >> late_edit.txt
  [ -n "${FAKE_LATE_REWRITE:-}" ] && printf 'rewritten\n' > "$FAKE_LATE_REWRITE"   # 3.0.64: an untracked file it found
  echo "$FAKE_LIMIT_LATE"; exit 1
fi
sleep "${FAKE_SLEEP:-1}"
printf '# Task %s — fake run\n\nStatus: done\n\n## Progress\n- 10:00 UTC — did it\n' "$id" > "$rd/task_$id.md"
[ "${FAKE_SKIP_DONE:-0}" = 1 ] || "$CS" task done "$proj" "$id" > /dev/null
exit "${FAKE_RC:-0}"
FAKE
chmod +x "$T/fake-claude"
export CS FLARMONY_CLAUDE="$T/fake-claude" FLARMONY_RUN_SHELL=bash FAKE_LOG="$T/fake.log"
GP="$HOME/gm/.flarmony-reports/next_prompt.md"
wait_run_end() {  # wait_run_end <project>: until its run is over (≤ 40 s)
  local i=0
  while [ "$i" -lt 80 ]; do
    [ -f "$FLARMONY_STATE_DIR/runs/$1/current" ] || { [ -f "$FLARMONY_STATE_DIR/runs/$1/last" ] && return 0; }
    sleep 0.5; i=$((i + 1))
  done
  return 1
}
check "mode: interactive by default"                       0 '^interactive$' cs mode gamma
check "mode headless"                                      0 '^mode gamma headless$' cs mode gamma headless
check "… logged"                                           0 'MODE project=gamma mode=headless from=interactive' cat "$LOGF"
printf '# Task G40\nbody\n# end of prompt\n' > "$GP"
check "an interactive session in a headless project: PAUSED" 0 '^PAUSED reason=headless ' cs tick gamma
check "dispatch --now on an interactive project: refused"  1 'not headless' cs dispatch --now letswork
check "dispatch: launches the run"                         0 '^LAUNCHED gamma run=' cs dispatch --now gamma
ok "… the run ends"                                        'wait_run_end gamma'
check "… the prompt was taken"                             0 '' test -f "$HOME/gm/.flarmony-reports/prompt_G40.taken.md"
check "… the report was written"                           0 '^Status: done' cat "$HOME/gm/.flarmony-reports/task_G40.md"
check "… the executor is idle again"                       0 '^state=idle$' cat "$FLARMONY_STATE_DIR/executors/gamma"
check "… RUN-START and RUN-END rc=0 logged"                0 'RUN-END project=gamma run=[0-9TZ]+ rc=0' cat "$LOGF"
check "… claude got the headless prompt"                   0 '^ARGS: -p You are the executor of the project "gamma"' cat "$FAKE_LOG"
check "… and the default flags after it, then the guard's settings (3.0.52)" 0 'second prompt\. --permission-mode auto --permission-prompts none --settings [^ ]+/guard/gamma\.json$' cat "$FAKE_LOG"
check "brief: the last run"                                0 '^run\|gamma\|ended\|rc=0\|' cs brief
check "dispatch with nothing to do: no run"                1 '^gamma: IDLE' cs dispatch --now gamma
printf '# Task G41\nbody\n# end of prompt\n' > "$GP"
cs budget stop > /dev/null
check "budget stop: no run"                                1 '^gamma: PAUSED reason=budget-stop' cs dispatch --now gamma
cs budget normal > /dev/null
check "plain dispatch (launchd) starts it once the budget allows" 0 '^LAUNCHED gamma' cs dispatch
wait_run_end gamma
printf '# Task G42\nbody\n# end of prompt\n' > "$GP"
check "a run that fails before task done"                  0 '^LAUNCHED' env FAKE_SKIP_DONE=1 FAKE_RC=3 "$CS" dispatch --now gamma
ok "… ends"                                                'wait_run_end gamma'
check "… RUN-END rc=3, RUN-INCOMPLETE"                     0 'RUN-INCOMPLETE project=gamma run=[0-9TZ]+ task=G42 rc=3' cat "$LOGF"
check "… its task closed as incomplete (slot freed)"       0 'TASK-DONE project=gamma task=G42 status=incomplete' cat "$LOGF"
check "… executor idle"                                    0 '^state=idle$' cat "$FLARMONY_STATE_DIR/executors/gamma"
printf '# Task G43\nbody\n# end of prompt\n' > "$GP"
FAKE_SLEEP=30 "$CS" dispatch --now gamma > /dev/null
i=0; while [ "$i" -lt 40 ] && ! grep -q '^pid=[0-9]' "$FLARMONY_STATE_DIR/runs/gamma/current" 2>/dev/null; do sleep 0.25; i=$((i + 1)); done
check "while a run goes, a second one is refused"          1 'already going' cs dispatch --now gamma
check "brief: the run is going"                            0 '^run\|gamma\|running\|[0-9]+\|' cs brief
sleep 1
check "stop: the run is ended"                             0 '^STOPPING gamma' cs stop gamma
ok "… it ends"                                             'wait_run_end gamma'
check "… RUN-STOP logged, task closed as incomplete"       0 'TASK-DONE project=gamma task=G43 status=incomplete' cat "$LOGF"
check "stop with no run"                                   1 'no run going' cs stop gamma
check "mode off"                                           0 '^mode gamma off$' cs mode gamma off
check "off: an interactive tick is PAUSED"                 0 '^PAUSED reason=off ' cs tick gamma
check "bad mode"                                           2 'usage' cs mode gamma fast
check "project args: default flags"                        0 '^--permission-mode auto --permission-prompts none$' cs project args gamma
check "project args --set"                                 0 '^--dangerously-skip-permissions$' cs project args gamma --set "--dangerously-skip-permissions"
check "project args refuses \$("                           2 'must not contain' cs project args gamma --set 'x $(rm)'

echo "== launchd job (with a stand-in launchctl)"
mkdir -p "$T/agents"
check "launchd install"                                    0 '^INSTALLED .*local.flarmony.dispatch.plist' env FLARMONY_LAUNCH_AGENTS="$T/agents" FLARMONY_LAUNCHCTL=true "$CS" launchd install
check "… the plist runs flarmony dispatch every 120 s"     0 '<integer>120</integer>' cat "$T/agents/local.flarmony.dispatch.plist"
check "… with this flarmony"                               0 "<string>$CS</string>" cat "$T/agents/local.flarmony.dispatch.plist"
check "… runs survive the end of dispatch (AbandonProcessGroup)" 0 '<key>AbandonProcessGroup</key>' cat "$T/agents/local.flarmony.dispatch.plist"
check "… brief: installed and current"                     0 '^disp\|1\|[0-9-]+\|1$' env FLARMONY_LAUNCH_AGENTS="$T/agents" "$CS" brief
sed -i.bak '/AbandonProcessGroup/,+1d' "$T/agents/local.flarmony.dispatch.plist"; rm -f "$T/agents/local.flarmony.dispatch.plist.bak"
check "… an older plist is reported as outdated"           0 'outdated' env FLARMONY_LAUNCH_AGENTS="$T/agents" "$CS" launchd status
check "… brief: not current"                               0 '^disp\|1\|[0-9-]+\|0$' env FLARMONY_LAUNCH_AGENTS="$T/agents" "$CS" brief
check "… claude's path recorded for launchd runs"          0 "fake-claude$" cat "$FLARMONY_STATE_DIR/claude_bin"
check "launchd status"                                     0 '^installed .*· last dispatch ' env FLARMONY_LAUNCH_AGENTS="$T/agents" "$CS" launchd status
check "launchd uninstall"                                  0 '^UNINSTALLED' env FLARMONY_LAUNCH_AGENTS="$T/agents" FLARMONY_LAUNCHCTL=true "$CS" launchd uninstall
ok "… plist gone"                                          '[ ! -f "$T/agents/local.flarmony.dispatch.plist" ]'
export FLARMONY_CLAUDE="$GUARD/claude"; unset FLARMONY_RUN_SHELL

echo "== reviewer support: review verdicts, asks, mounted view"
reset
QR="$HOME/qd/.flarmony-reports"
rm -f "$QR"/task_*.md "$QR/REVIEWED" "$QR/BACKLOG.md" "$QR/ASK_DENIZ.md"
check "review: nothing yet → IDLE (backlog empty)"         0 '^verdict\|IDLE reason=backlog-empty$' cs review qrdump
printf '# Backlog\n- [x] done one\n- [ ] K50 — next thing\n- [ ] K51 — later\n' > "$QR/BACKLOG.md"
check "review: backlog items → WRITE-NEXT room=3"          0 '^verdict\|WRITE-NEXT room=3$' cs review qrdump
check "… backlog count"                                    0 '^backlog_open\|2$' cs review qrdump
printf '# Task K50\nbody\n# end of prompt\n' > "$QR/next_prompt.md"
check "review: a prompt waiting counts against the room"   0 '^verdict\|WRITE-NEXT room=2$' cs review qrdump
rm -f "$QR/next_prompt.md"
cs task start qrdump K50 > /dev/null
check "review: the task in progress counts too"            0 '^verdict\|WRITE-NEXT room=2$' cs review qrdump
printf '# Task K50 — next thing\n\nStatus: done\n\n## Progress\n- x\n' > "$QR/task_K50.md"
cs task done qrdump K50 > /dev/null
check "review: a report not reviewed yet → REVIEW"         0 '^verdict\|REVIEW tasks=K50$' cs review qrdump
check "… its title and status"                             0 '^last_task\|K50\|Task K50 — next thing\|done\|[0-9]+$' cs review qrdump
echo K50 > "$QR/REVIEWED"
check "review: reviewed → WRITE-NEXT again"                0 '^verdict\|WRITE-NEXT room=3$' cs review qrdump
check "… tasks today 1 (no cap: 0)"                         0 '^tasks_today\|1\|0$' cs review qrdump
printf 'DAILY_TASK_CAP=1\n' >> "$FLARMONY_CONF_DIR/policy.conf"
check "review: daily cap reached → IDLE"                   0 '^verdict\|IDLE reason=daily-cap$' cs review qrdump
sed -i.bak '/^DAILY_TASK_CAP=1$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
cs budget tight > /dev/null
check "review: budget tight, P2 project → PAUSED"          0 '^verdict\|PAUSED reason=budget-tight$' cs review qrdump
cs budget normal > /dev/null
cs mode qrdump off > /dev/null
check "review: project off → OFF"                          0 '^verdict\|OFF ' cs review qrdump
cs mode qrdump interactive > /dev/null
cat > "$QR/ASK_DENIZ.md" <<'ASK'
# Ask the owner — qrdump

## Q1 · 2026-11-14 · K50 · answered
**Question:** Old one?
**Answer:** yes

## Q2 · 2026-11-14 · K50 · open
**Question:** Which price for the extra pack | in TL?
**Why it matters:** checkout copy

## Q3 · 2026-11-15 · - · open
**Question:** Rename the app?
ASK
check "asks: only open questions"                          0 '^a\|qrdump\|Q2\|2026-11-14\|K50\|Which price for the extra pack / in TL\?$' cs asks
absent "… answered ones are not listed"                     'Q1' cs asks
check "… across projects, Q3 too"                          0 '^a\|qrdump\|Q3\|2026-11-15\|-\|Rename the app\?$' cs asks
check "review: asks count"                                 0 '^asks_open\|2$' cs review qrdump
check "brief: asks count per project"                      0 '^asks\|qrdump\|2\|0$' cs brief
mkdir -p "$T/mnt"
ln -s "$FLARMONY_STATE_DIR" "$T/mnt/.flarmony-state"; ln -s "$FLARMONY_CONF_DIR" "$T/mnt/flarmony-conf"; ln -s "$HOME/qd" "$T/mnt/qd"
check "mounted view: review through the mount (folder by name)" 0 '^verdict\|' env FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_STATE_DIR="$T/mnt/.flarmony-state" FLARMONY_CONF_DIR="$T/mnt/flarmony-conf" "$CS" review qrdump
check "mounted view: asks"                                 0 '^a\|qrdump\|Q2' env FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_STATE_DIR="$T/mnt/.flarmony-state" FLARMONY_CONF_DIR="$T/mnt/flarmony-conf" "$CS" asks qrdump
check "mounted view: dispatch refused"                     2 'not allowed from a mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" dispatch
check "mounted view: run refused"                          2 'not allowed from a mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" run qrdump K1 x -- true
check "… a prompt being written → WAIT"                     0 '^verdict\|WAIT reason=prompt-being-written$' sh -c "printf '# Task K51\npart\n' > '$QR/next_prompt.md'; '$CS' review qrdump; rm -f '$QR/next_prompt.md'"
check "review: last id seen"                                0 '^last_id\|K50$' cs review qrdump

echo "== Deniz answers from the app (asks full / asks answer)"
cat > "$QR/ASK_DENIZ.md" <<'ASK'
# Ask the owner — qrdump

## Q1 · 2026-11-14 · K50 · answered
**Question:** Old one?
**Answer:** yes

## Q2 · 2026-11-14 · K50 · open
**Question:** Which price for the extra pack?
**Why it matters:** checkout copy,
shown on the order page
**Options:** A) 49 TL B) 59 TL
**Recommendation:** A
**Answer:**

## Q3 · 2026-11-15 · - · open
**Question:** Rename the app?
ASK
check "asks full: every field, continuation lines joined"   0 '^A\|qrdump\|Q2\|2026-11-14\|K50\|open\|Which price for the extra pack\?\|checkout copy, shown on the order page\|A\) 49 TL B\) 59 TL\|A\|\|\|\|-\|[^|]*\|[^|]*$' cs asks full qrdump
absent "asks full: answered ones left out"                  '\|Q1\|' cs asks full qrdump
check "asks answer"                                          0 '^ANSWERED qrdump Q2$' cs asks answer qrdump Q2 "A, 49 TL"
check "… the answer is written with the time"               0 '^\*\*Answer:\*\* A, 49 TL \(Deniz, [0-9.]+ [0-9:]+ Istanbul\)$' cat "$QR/ASK_DENIZ.md"
check "… the heading says replied"                          0 '^## Q2 · 2026-11-14 · K50 · replied$' cat "$QR/ASK_DENIZ.md"
check "… the rest of the file kept"                         0 '^\*\*Recommendation:\*\* A$' cat "$QR/ASK_DENIZ.md"
absent "… no longer an open question"                        'Q2' cs asks qrdump
check "… asks full shows it as replied with the answer"    0 '^A\|qrdump\|Q2\|.*\|replied\|.*\|A, 49 TL \(Deniz' cs asks full qrdump
check "review: answers come first"                          0 '^verdict\|ANSWERS q=Q2$' cs review qrdump
check "… and are listed"                                    0 '^asks_replied\|Q2$' cs review qrdump
check "answer a question that has no Answer line (q3)"      0 '^ANSWERED qrdump Q3$' cs asks answer qrdump q3 "Fotiq, only what users see"
check "… the line is added to its section"                  0 '^\*\*Answer:\*\* Fotiq, only what users see ' cat "$QR/ASK_DENIZ.md"
check "… two replied now"                                   0 '^verdict\|ANSWERS q=Q2,Q3$' cs review qrdump
check "… ASK-ANSWERED logged"                               0 'ASK-ANSWERED project=qrdump q=Q3' cat "$LOGF"
check "answer an unknown question"                          2 'no question Q9' cs asks answer qrdump Q9 x
check "a mounted view may not answer"                       2 'only Deniz' env FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_STATE_DIR="$T/mnt/.flarmony-state" FLARMONY_CONF_DIR="$T/mnt/flarmony-conf" "$CS" asks answer qrdump Q1 x
check "brief: the app's question hour"                      0 '^cfg\|ask_hour\|10$' cs brief
echo "== questions written in other formats still reach the app"
cat > "$QR/ASK_DENIZ.md" <<'ASK'
# Ask the owner — qrdump

## Q4 · 2026-11-26 · FU2 · open
   **Question:** Indented like the prompt?
   **Why it matters:** the reviewer copied the indent
   **Options:** A) yes B) no
   **Recommendation:** A
   **Answer:**

## Q5 · 2026-11-26 · FU2 · open
- **Question**: As a list item?
- **Why it matters**: an executor wrote it
- **Options**:

  - A) keep
  - B) drop
- **Recommendation**: B

## Q6 · 2026-11-26 · FU2 · open
**Soru:** Türkçe alanlar mı?
**Neden önemli:** executor Türkçe yazdı
**Seçenekler:** A) evet B) hayır
**Öneri:** A
**Cevap:**

## Q7 · 2026-11-26 · FU2 · open
Plain text only, no fields at all.
Second line.
ASK
check "indented fields"                                     0 '^A\|qrdump\|Q4\|2026-11-26\|FU2\|open\|Indented like the prompt\?\|the reviewer copied the indent\|A\) yes B\) no\|A\|\|\|\|-\|[^|]*\|[^|]*$' cs asks full qrdump
check "list items, colon outside the bold, options below"   0 '^A\|qrdump\|Q5\|2026-11-26\|FU2\|open\|As a list item\?\|an executor wrote it\|A\) keep B\) drop\|B\|\|\|\|-\|[^|]*\|[^|]*$' cs asks full qrdump
check "Turkish field names"                                 0 '^A\|qrdump\|Q6\|2026-11-26\|FU2\|open\|Türkçe alanlar mı\?\|executor Türkçe yazdı\|A\) evet B\) hayır\|A\|\|\|\|-\|[^|]*\|[^|]*$' cs asks full qrdump
check "no fields: its own text is the question"             0 '^A\|qrdump\|Q7\|2026-11-26\|FU2\|open\|Plain text only, no fields at all\. Second line\.\|\|\|\|\|\|\|-\|[^|]*\|[^|]*$' cs asks full qrdump
check "asks lists them with their text"                     0 '^a\|qrdump\|Q7\|2026-11-26\|FU2\|Plain text only' cs asks qrdump
check "… all four open"                                     0 '^4$' sh -c "'$CS' asks qrdump | grep -c '^a|qrdump|Q[4-7]|'"
check "review names the fields an open question lacks (3.0.3)" 0 '^asks_incomplete\|.*Q7:why\+options\+recommendation\+risk' cs review qrdump
check "… and the reviewer template says to add them"        0 "If the review's asks_incomplete line names questions" cat "$ROOT/rollout/reviewer_scheduled_prompt.md"
check "answer one whose Answer line is in Turkish"          0 '^ANSWERED qrdump Q6$' cs asks answer qrdump Q6 "A"
check "… its Cevap line becomes the answer"                 0 '^\*\*Answer:\*\* A \(Deniz' cat "$QR/ASK_DENIZ.md"
absent "… no empty Cevap line left"                          '^\*\*Cevap:\*\*' cat "$QR/ASK_DENIZ.md"
check "… replied, with the answer"                          0 '^A\|qrdump\|Q6\|.*\|replied\|.*\|A \(Deniz' cs asks full qrdump
check "answer an indented one"                              0 '^ANSWERED qrdump Q4$' cs asks answer qrdump Q4 "B"
check "… one Answer line in its section"                    0 '^1$' sh -c "awk '/^## Q4 /{s=1;next} /^## /{s=0} s && /Answer:/' '$QR/ASK_DENIZ.md' | wc -l | tr -d ' '"
check "answer the one without fields"                       0 '^ANSWERED qrdump Q7$' cs asks answer qrdump Q7 "C"
check "… its text stays the question"                       0 '^A\|qrdump\|Q7\|.*\|replied\|Plain text only, no fields at all\. Second line\.\|\|\|\|C \(Deniz' cs asks full qrdump
dump asks cs asks full qrdump
rm -f "$QR/ASK_DENIZ.md"


echo "== prompt queue: the reviewer hands out several tasks; each one is taken on its own"
LR="$HOME/lw/.flarmony-reports"
rm -rf "$LR/queue"; rm -f "$LR"/task_*.md "$LR"/prompt_*.taken.md "$LR/REVIEWED" "$LR/next_prompt.md"
mkdir -p "$LR/queue"
echo L59 > "$LR/REVIEWED"; old_touch "$LR/REVIEWED"
printf '# Backlog\n- [ ] one\n- [ ] two\n- [ ] three\n' > "$LR/BACKLOG.md"
printf '# Task L60 — one\nbody\n# end of prompt\n' > "$LR/queue/10_L60.md"
printf '# Task L61 — two\nbody\n# end of prompt\n' > "$LR/queue/20_L61.md"
check "tick: the first queued prompt is moved to next_prompt.md → TAKE" 0 '^TAKE prio=2 ' cs tick letswork
check "… it is L60"                                         0 '^# Task L60' cat "$LR/next_prompt.md"
ok "… it left the queue, L61 stays"                         '[ ! -f "$LR/queue/10_L60.md" ] && [ -f "$LR/queue/20_L61.md" ]'
check "… PROMPT-PROMOTED logged"                            0 'PROMPT-PROMOTED project=letswork file=10_L60.md left=1' cat "$LOGF"
check "review: one queued + one waiting → room=1"           0 '^verdict\|WRITE-NEXT room=1$' cs review letswork
check "… queue line"                                        0 '^queue\|1\|-\|3$' cs review letswork
check "… last id includes the queue"                        0 '^last_id\|L61$' cs review letswork
check "… REVIEWED is older than every report: none yet"   0 '^unreviewed\|-$' cs review letswork
cs task start letswork L60 > /dev/null; mv "$LR/next_prompt.md" "$LR/prompt_L60.taken.md"
check "while working: nothing is promoted"                  0 '^CONTINUE task=L60' cs tick letswork
ok "… L61 still queued"                                     '[ -f "$LR/queue/20_L61.md" ] && [ ! -f "$LR/next_prompt.md" ]'
check "review: full (2 queued... 1 queued + working + 1)"   0 '^verdict\|WRITE-NEXT room=1$' cs review letswork
printf '# Task L60 — one\n\nStatus: done\n' > "$LR/task_L60.md"; cs task done letswork L60 > /dev/null
check "a task that ended well: the next one is promoted"   0 '^TAKE ' cs tick letswork
check "… it is L61"                                         0 '^# Task L61' cat "$LR/next_prompt.md"
check "review: L60 waits for review"                        0 '^verdict\|REVIEW tasks=L60$' cs review letswork
cs task start letswork L61 > /dev/null; mv "$LR/next_prompt.md" "$LR/prompt_L61.taken.md"
printf '# Task L62 — three\nbody\n# end of prompt\n' > "$LR/queue/30_L62.md"
sleep 1
printf '# Task L61 — two\n\nStatus: blocked: no test account\n' > "$LR/task_L61.md"; cs task done letswork L61 > /dev/null
check "after a blocked task the queue is held → IDLE"       0 '^IDLE ' cs tick letswork
ok "… L62 stays queued"                                     '[ -f "$LR/queue/30_L62.md" ] && [ ! -f "$LR/next_prompt.md" ]'
check "… QUEUE-HELD logged with the status"                 0 'QUEUE-HELD project=letswork after=L61 status=blocked' cat "$LOGF"
check "… the task's end in a file of its own too (3.0.47)"  0 '^L61 blocked [0-9]+$' cat "$FLARMONY_STATE_DIR/tasks/letswork.last"
# 3.0.47 (Codex): executors/letswork still naming L60 (its write after L61 failed): the file of its own holds the queue
bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; kv_set '$FLARMONY_STATE_DIR/executors/letswork' last_task L60; kv_set '$FLARMONY_STATE_DIR/executors/letswork' last_status done; kv_set '$FLARMONY_STATE_DIR/executors/letswork' last_done_at 1"
check "… held even when executors/letswork lost L61"       0 '^IDLE ' cs tick letswork
ok "… L62 still queued"                                     '[ -f "$LR/queue/30_L62.md" ] && [ ! -f "$LR/next_prompt.md" ]'
bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; kv_set '$FLARMONY_STATE_DIR/executors/letswork' last_task L61; kv_set '$FLARMONY_STATE_DIR/executors/letswork' last_status blocked"
cs tick letswork > /dev/null
check "… only once"                                         0 '^1$' events QUEUE-HELD
check "review: both reports to review, oldest first"        0 '^verdict\|REVIEW tasks=L60,L61$' cs review letswork
check "… the hold in the queue line"                        0 '^queue\|1\|L61\|3$' cs review letswork
check "status shows the hold"                               0 'held after L61' cs status
check "brief: queue record"                                 0 '^qd\|letswork\|1\|L61\|2\|0$' cs brief
sleep 1; echo L61 > "$LR/REVIEWED"
check "once reviewed, the queue goes on"                    0 '^TAKE ' cs tick letswork
check "… L62 promoted"                                      0 '^# Task L62' cat "$LR/next_prompt.md"
check "review: nothing left to review"                      0 '^unreviewed\|-$' cs review letswork
# a report that ended while the reviewer ran, before it wrote REVIEWED (3.0.23: FU46 waited for hours)
cs reviewer start letswork > /dev/null; sleep 1
printf '# Task L66 — late\n\nStatus: done\n' > "$LR/task_L66.md"; sleep 1
echo L61 > "$LR/REVIEWED"; cs reviewer end letswork "x" > /dev/null
check "a report that ended while the reviewer ran: still to review (3.0.23)" 0 '^unreviewed\|L66$' cs review letswork
sleep 1; echo L66 > "$LR/REVIEWED"
check "… REVIEWED written after the run names it: nothing left" 0 '^unreviewed\|-$' cs review letswork
rm -f "$LR/task_L66.md"
rm -f "$LR/next_prompt.md"
printf '# Task L63 — four\nhalf of it\n' > "$LR/queue/40_L63.md"
printf '# Task L64 — five\nbody\n# end of prompt\n' > "$LR/queue/50_L64.md"
check "a queued prompt still being written blocks the ones behind it" 0 '^IDLE ' cs tick letswork
ok "… order kept: L64 not taken"                            '[ ! -f "$LR/next_prompt.md" ] && [ -f "$LR/queue/50_L64.md" ]'
printf '# end of prompt\n' >> "$LR/queue/40_L63.md"
printf '# Task L99 — from a reviewer chat\nbody\n# end of prompt\n' > "$LR/next_prompt.md"
check "a next_prompt.md written by a chat is never overwritten" 0 '^TAKE ' cs tick letswork
check "… it is the chat's"                                  0 '^# Task L99' cat "$LR/next_prompt.md"
ok "… L63 still queued"                                     '[ -f "$LR/queue/40_L63.md" ]'
rm -f "$LR/next_prompt.md"
printf 'DAILY_TASK_CAP=3\n' >> "$FLARMONY_CONF_DIR/policy.conf"
cs task start letswork L62 > /dev/null; printf '# Task L62\n\nStatus: done\n' > "$LR/task_L62.md"; cs task done letswork L62 > /dev/null
check "daily cap reached: nothing promoted"                 0 '^IDLE ' cs tick letswork
check "… QUEUE-CAP logged"                                  0 'QUEUE-CAP project=letswork today=3 cap=3' cat "$LOGF"
ok "… L63 still queued"                                     '[ -f "$LR/queue/40_L63.md" ] && [ ! -f "$LR/next_prompt.md" ]'
sed -i.bak '/^DAILY_TASK_CAP=3$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
check "a headless project's interactive tick does not promote" 0 '^PAUSED reason=headless' sh -c "'$CS' mode letswork headless >/dev/null; '$CS' tick letswork"
ok "… L63 still queued"                                     '[ -f "$LR/queue/40_L63.md" ] && [ ! -f "$LR/next_prompt.md" ]'
cs mode letswork interactive > /dev/null
rm -f "$LR"/queue/*.md
printf '# Task L80 — needs L79\n# depends: L79\nbody\n# end of prompt\n' > "$LR/queue/60_L80.md"
printf '# Task L81 — free\nbody\n# end of prompt\n' > "$LR/queue/70_L81.md"
check "# depends: a prompt whose dependency is not done is skipped" 0 '^TAKE ' cs tick letswork
check "… the next one (L81) is taken"                      0 '^# Task L81' cat "$LR/next_prompt.md"
ok "… L80 waits in the queue"                               '[ -f "$LR/queue/60_L80.md" ]'
rm -f "$LR/next_prompt.md"
check "… still waiting while L79 has no report"             0 '^IDLE ' cs tick letswork
check "… and it says so: QUEUE-WAIT (3.0.16)"              0 'QUEUE-WAIT project=letswork file=60_L80\.md reason=depends on=L79$' cat "$LOGF"
cs tick letswork > /dev/null
check "… once"                                             0 '^1$' sh -c "grep -c 'QUEUE-WAIT project=letswork' '$LOGF'"
printf '# Task L79\n\nStatus: done\n' > "$LR/task_L79.md"
check "… once L79's report says done, L80 is taken"         0 '^TAKE ' cs tick letswork
check "… it is L80"                                         0 '^# Task L80' cat "$LR/next_prompt.md"
rm -rf "$LR/queue"; rm -f "$LR"/task_*.md "$LR"/prompt_*.taken.md "$LR/REVIEWED" "$LR/next_prompt.md" "$LR/BACKLOG.md"
cs tick letswork > /dev/null  # back to IDLE (a fresh TAKE means "about to start a task", not idle)

echo "== headless with a queue: one fresh claude -p per task"
export FLARMONY_CLAUDE="$T/fake-claude" FLARMONY_RUN_SHELL=bash
GR="$HOME/gm/.flarmony-reports"
rm -rf "$GR/queue"; rm -f "$GR"/task_*.md "$GR"/prompt_*.taken.md "$GR/next_prompt.md" "$GR/REVIEWED"; : > "$FAKE_LOG"
mkdir -p "$GR/queue"
printf '# Task G50\nbody\n# end of prompt\n' > "$GR/queue/10_G50.md"
printf '# Task G51\nbody\n# end of prompt\n' > "$GR/queue/20_G51.md"
cs mode gamma headless > /dev/null
check "dispatch promotes the first and launches a run"      0 '^LAUNCHED gamma' cs dispatch
ok "… the run ends"                                         'wait_run_end gamma'
check "… G50 done"                                          0 '^Status: done' cat "$GR/task_G50.md"
check "the next dispatch: G51 in a new run"                 0 '^LAUNCHED gamma' cs dispatch
ok "… ends"                                                 'wait_run_end gamma'
check "… G51 done"                                          0 '^Status: done' cat "$GR/task_G51.md"
check "… two separate claude -p runs"                       0 '^2$' grep -c '^ARGS: -p' "$FAKE_LOG"
printf '# Task G52\nbody\n# end of prompt\n' > "$GR/next_prompt.md"
for i in 1 2 3; do FAKE_EARLY=1 "$CS" dispatch > /dev/null; wait_run_end gamma; done
check "three runs failing at once → RUN-BACKOFF"            0 'RUN-BACKOFF project=gamma fails=3' cat "$LOGF"
check "… dispatch stops launching"                          1 '^$' sh -c "'$CS' dispatch; echo; test -f '$FLARMONY_STATE_DIR/runs/gamma/current'"
check "… brief shows it"                                    0 '^rf\|gamma\|3\|3$' cs brief
check "… Şimdi başlat (dispatch --now) tries again"         0 '^LAUNCHED gamma' cs dispatch --now gamma
ok "… ends"                                                 'wait_run_end gamma'
check "… and a good run clears the count"                   0 '^rf\|gamma\|0\|3$' cs brief
cs mode gamma off > /dev/null
rm -rf "$GR/queue"; rm -f "$GR"/task_*.md "$GR"/prompt_*.taken.md "$GR/next_prompt.md"
export FLARMONY_CLAUDE="$GUARD/claude"; unset FLARMONY_RUN_SHELL

echo "== Claude's usage limit: hold every headless run until the reset time, then go on"
export FLARMONY_CLAUDE="$T/fake-claude" FLARMONY_RUN_SHELL=bash
check "reset: 'resets 3:45pm' → today 15:45 (+2 min)"         0 '^1794833220$' at "$DAY" _reset "You've hit your session limit · resets 3:45pm (Europe/Istanbul)"
check "reset: 'resets 11am' when it is past → tomorrow"        0 '^1794902520$' at "$DAY" _reset "5-hour limit reached - resets 11am"
check "reset: 'resets Mon 12:00am' on Monday noon → next Monday" 0 '^1795381320$' at "$DAY" _reset "You've hit your weekly limit · resets Mon 12:00am"
check "reset: 'will reset at 1pm'"                             0 '^1794823320$' at "$DAY" _reset "Claude usage limit reached. Your limit will reset at 1pm (Etc/GMT+5)."
check "reset: 'resets 9:05pm'"                                 0 '^1794852420$' at "$DAY" _reset "5-hour limit reached - resets 9:05pm"
check "reset: 'resets Nov 19 at 4am' (weekly limit)"           0 '^1795050120$' at "$DAY" _reset "You've hit your weekly limit · resets Nov 19 at 4am (Europe/Istanbul)"
check "reset: 'resets Jan 2, 4:30pm' → next year"              0 '^1798896720$' at "$DAY" _reset "You've hit your weekly limit · resets Jan 2, 4:30pm"
check "reset: no time named → empty"                           0 '^$' at "$DAY" _reset "API Error: Rate limit reached"
printf 'Done. 2 rate-limit tests ran at 00:00 UTC and failed; usage limits of the API were fine.\n' > "$T/ok.log"
check "a report that talks about rate limits is no limit"     0 '^$' cs _limitline "$T/ok.log"
printf 'working\nAPI Error: Rate limit reached\n' > "$T/lim.log"
check "'API Error: Rate limit reached' is one"                0 '^API Error: Rate limit reached$' cs _limitline "$T/lim.log"
GR="$HOME/gm/.flarmony-reports"
rm -rf "$GR/queue"; rm -f "$GR"/task_*.md "$GR"/prompt_*.taken.md "$GR/REVIEWED" "$FLARMONY_STATE_DIR/usage_hold"
printf '# Task G60\nbody\n# end of prompt\n' > "$GR/next_prompt.md"
cs mode gamma headless > /dev/null
check "a run that meets the limit"                             0 '^LAUNCHED gamma' env FAKE_LIMIT="You've hit your session limit · resets 3:45pm (Europe/Istanbul)" "$CS" dispatch
ok "… ends"                                                    'wait_run_end gamma'
check "… USAGE-LIMIT logged with the reset"                    0 'USAGE-LIMIT project=gamma until=[0-9]+' cat "$LOGF"
check "… limit: HELD with the message"                         0 "^HELD\|[0-9]+\|You've hit your session limit" cs limit
check "… not counted as a failing run"                         0 '^rf\|gamma\|0\|' cs brief
check "… brief shows the hold"                                 0 '^hold\|[0-9]+\|You' cs brief
cs dispatch > /dev/null
ok "… dispatch starts nothing while it holds"                  '[ ! -f "$FLARMONY_STATE_DIR/runs/gamma/current" ]'
check "… the prompt is still there"                            0 '^# Task G60' cat "$GR/next_prompt.md"
check "Şimdi başlat (dispatch --now) lifts it and runs"        0 '^LAUNCHED gamma' cs dispatch --now gamma
ok "… ends"                                                    'wait_run_end gamma'
check "… G60 done"                                             0 '^Status: done' cat "$GR/task_G60.md"
check "… limit FREE"                                           0 '^FREE$' cs limit
printf 'until=%s\nmessage=x\n' "$(( $(date -u +%s) - 10 ))" > "$FLARMONY_STATE_DIR/usage_hold"
check "a hold whose time has passed is no hold"                0 '^FREE$' cs limit
check "limit clear"                                            0 '^CLEARED$' cs limit clear
check "limit clear from a mounted view: refused"               2 'mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" limit clear
cs mode gamma interactive > /dev/null
rm -f "$GR"/task_*.md "$GR"/prompt_*.taken.md "$GR/next_prompt.md"
export FLARMONY_CLAUDE="$GUARD/claude"; unset FLARMONY_RUN_SHELL

echo "== 3.0.59: Claude's limit stops a task before it did anything: back to the queue, not incomplete"
# the owner, 2 Dec: letswork's L84 hit the 5-hour limit 54 s in, was closed incomplete with no report, and the queue
# waited 28 hours for a reviewer that never listed it ("Şimdi başlat" said there was no work)
export FLARMONY_CLAUDE="$T/fake-claude" FLARMONY_RUN_SHELL=bash
GR="$HOME/gm/.flarmony-reports"
rm -rf "$GR/queue"; rm -f "$GR"/task_*.md "$GR"/prompt_*.taken.md "$GR/REVIEWED" "$GR/next_prompt.md" "$FLARMONY_STATE_DIR/usage_hold"
rm -f "$FLARMONY_STATE_DIR/executors/gamma" "$FLARMONY_STATE_DIR/tasks/gamma.last"
(cd "$HOME/gm" && git init -q && echo a > a.txt && git add a.txt && git -c user.name=t -c user.email=t@t commit -qm one)
sleep 1
mkdir -p "$GR/queue"
printf '# Task G70 — tests\nbody\n# end of prompt\n' > "$GR/next_prompt.md"
printf '# Task G71 — next\n# depends: G70\nbody\n# end of prompt\n' > "$GR/queue/20_G71.md"
cs mode gamma headless > /dev/null
LIM="You've hit your 5-hour limit · resets 12:10am (Europe/Istanbul)"
TT0="$(cs review gamma | sed -n 's/^tasks_today|\([0-9]*\)|.*/\1/p')"
check "a task the limit stops before it did anything"         0 '^LAUNCHED gamma' env FAKE_LIMIT_LATE="$LIM" "$CS" dispatch
ok "… ends"                                                    'wait_run_end gamma'
check "… TASK-REQUEUED"                                        0 'TASK-REQUEUED project=gamma task=G70 reason=limit took=[0-9]+$' cat "$LOGF"
absent "… no TASK-DONE for it"                                 'TASK-DONE project=gamma task=G70 ' cat "$LOGF"
absent "… nor RUN-INCOMPLETE"                                  'RUN-INCOMPLETE project=gamma .*task=G70' cat "$LOGF"
check "… its prompt is first in the queue again"               0 '^# Task G70' cat "$GR/queue/00_G70.md"
ok "… the taken copy is gone"                                  '[ ! -f "$GR/prompt_G70.taken.md" ]'
check "… the executor is free"                                 0 '^state=idle$' cat "$FLARMONY_STATE_DIR/executors/gamma"
check "… the queue holds nothing back"                         0 '^queue\|2\|-\|3$' cs review gamma
ok "… it did not use the day's room"                           '[ "$(cs review gamma | sed -n "s/^tasks_today|\([0-9]*\)|.*/\1/p")" = "$TT0" ]'
check "… the timeline shows it as requeued"                    0 '^T\|gamma\|G70\|[0-9]+\|[0-9]+\|requeued$' cs timeline
cs dispatch > /dev/null
ok "… nothing starts while the limit holds"                    '[ ! -f "$FLARMONY_STATE_DIR/runs/gamma/current" ]'
check "Şimdi başlat lifts the limit: G70 runs again"          0 '^LAUNCHED gamma' cs dispatch --now gamma
ok "… ends"                                                    'wait_run_end gamma'
check "… G70 done"                                             0 '^Status: done' cat "$GR/task_G70.md"
printf '# Task G72 — edits\nbody\n# end of prompt\n' > "$GR/next_prompt.md"
check "a task the limit stops after it changed a file"         0 '^LAUNCHED gamma' env FAKE_LIMIT_LATE="$LIM" FAKE_LATE_EDIT=1 "$CS" dispatch --now gamma
ok "… ends"                                                    'wait_run_end gamma'
check "… incomplete, for the reviewer"                         0 'RUN-INCOMPLETE project=gamma run=[0-9TZ]+ task=G72 rc=1' cat "$LOGF"
absent "… not requeued"                                        'TASK-REQUEUED project=gamma task=G72' cat "$LOGF"
check "review: the task with no report is to review"           0 '^verdict\|REVIEW tasks=G70,G72$' cs review gamma
check "… last, after the reports (its id goes to REVIEWED)"    0 '^unreviewed\|G70,G72$' cs review gamma
check "… named on the noreport line"                           0 '^noreport\|G72$' cs review gamma
check "… the hold in the queue line"                           0 '^queue\|1\|G72\|3$' cs review gamma
check "… not a quick run"                                      0 '^quick\|no$' cs review gamma
check "Şimdi başlat says the queue waits for the reviewer"    1 '^gamma: IDLE reason=held after=G72 interval=[0-9]+ reviewer=none$' cs dispatch --now gamma
cs dispatch --now gamma > "$T/dnh.out" 2>&1
dump dispatch-now-held cat "$T/dnh.out"   # macapp/Tests: what "Şimdi başlat" says when the queue is held
check "… and tick (IDLE reason=held)"                          0 'TICK project=gamma directive=IDLE interval=[0-9]+ reason=held after=G72' cat "$LOGF"
check "status: held after G72"                                 0 'held after G72: reviewer first' cs status
D72="$(cut -d' ' -f3 "$FLARMONY_STATE_DIR/tasks/gamma.last")"
mkdir -p "$FLARMONY_STATE_DIR/reviewer"
printf 'started=%s\nended=%s\n' "$(( D72 + 30 ))" "$(( D72 + 60 ))" > "$FLARMONY_STATE_DIR/reviewer/gamma"
check "held 2 hours after a reviewer run ended: an orange alert" 0 '^att\|orange\|heldstuck\|gamma\|G72\|12[0-9]$' at $(( D72 + 7300 )) brief
absent "… not within 2 hours"                                  '\|heldstuck\|' at $(( D72 + 3600 )) brief
printf 'started=%s\nended=%s\n' "$(( D72 - 90 ))" "$(( D72 - 60 ))" > "$FLARMONY_STATE_DIR/reviewer/gamma"
absent "… nor when no reviewer run ended since"               '\|heldstuck\|' at $(( D72 + 7300 )) brief
rm -f "$FLARMONY_STATE_DIR/reviewer/gamma"
echo G72 > "$GR/REVIEWED"
check "REVIEWED names it: nothing held"                        0 '^queue\|1\|-\|3$' cs review gamma
check "… and the queue goes on"                                0 '^LAUNCHED gamma' cs dispatch --now gamma
ok "… ends"                                                    'wait_run_end gamma'
check "… G71 done"                                             0 '^Status: done' cat "$GR/task_G71.md"
# 3.0.64 (the fingerprint had untracked files by name only): a task that rewrote an untracked file it found
# did something; it goes to the reviewer, not back to the queue
printf 'a\n' > "$HOME/gm/notes.txt"
printf '# Task G73 — notes\nbody\n# end of prompt\n' > "$GR/next_prompt.md"
check "a task the limit stops after it rewrote an untracked file (3.0.64)" 0 '^LAUNCHED gamma' env FAKE_LIMIT_LATE="$LIM" FAKE_LATE_REWRITE=notes.txt "$CS" dispatch --now gamma
ok "… ends"                                                    'wait_run_end gamma'
check "… incomplete, for the reviewer"                         0 'RUN-INCOMPLETE project=gamma run=[0-9TZ]+ task=G73 rc=1' cat "$LOGF"
absent "… not requeued"                                        'TASK-REQUEUED project=gamma task=G73' cat "$LOGF"
cs mode gamma interactive > /dev/null
rm -rf "$GR/queue" "$HOME/gm/.git"; rm -f "$GR"/task_*.md "$GR"/prompt_*.taken.md "$GR/next_prompt.md" "$GR/REVIEWED" "$HOME/gm/a.txt" "$HOME/gm/late_edit.txt" "$HOME/gm/notes.txt"
rm -f "$FLARMONY_STATE_DIR/executors/gamma" "$FLARMONY_STATE_DIR/tasks/gamma.last" "$FLARMONY_STATE_DIR/usage_hold"
export FLARMONY_CLAUDE="$GUARD/claude"; unset FLARMONY_RUN_SHELL

echo "== the reviewer starts as soon as work waits for it (API trigger set up)"
export FLARMONY_SECRETS="$T/secrets2" FLARMONY_CURL="$T/fakecurl2" FAKE_CURL_ARGS="$T/curl2.args" FAKE_CURL_STDIN="$T/curl2.stdin"
cat > "$T/fakecurl2" <<'EOF'
#!/bin/bash
printf '%s\n' "$@" > "$FAKE_CURL_ARGS"; cat > "$FAKE_CURL_STDIN"
printf '{"claude_code_session_url": "https://claude.ai/code/session_02"}\n200'
EOF
chmod +x "$T/fakecurl2"
printf 'tok_ABC\n' | cs reviewer fire-setup gamma "https://api.anthropic.com/v1/claude_code/routines/trig_01X/fire" > /dev/null
rm -f "$GR/INBOX.md" "$GR/ASK_DENIZ.md"
printf 'G60\n' > "$GR/REVIEWED"; old_touch "$GR/REVIEWED"
cs reviewer start gamma > /dev/null; cs reviewer end gamma "earlier run" > /dev/null
sed -i.bak 's/^started=.*/started=1/; s/^ended=.*/ended=2/' "$FLARMONY_STATE_DIR/reviewer/gamma"; rm -f "$FLARMONY_STATE_DIR/reviewer/gamma.bak"
printf '# Task G61\n\nStatus: done\n' > "$GR/task_G61.md"
A0="$(events REVIEWER-AUTO)"
cs dispatch > /dev/null
ok "a new report → dispatch starts the reviewer"               '[ "$(events REVIEWER-AUTO)" -gt "$A0" ]'
check "… through the Fire URL"                                 0 'trig_01X/fire' cat "$T/curl2.args"
A1="$(events REVIEWER-AUTO)"
cs dispatch > /dev/null
ok "… not again within REVIEW_FIRE_GAP_SEC"                    '[ "$(events REVIEWER-AUTO)" = "$A1" ]'
sed -i.bak 's/^fired=.*/fired=1/; s/^auto=.*/auto=1/' "$FLARMONY_STATE_DIR/reviewer/gamma.fire"; rm -f "$FLARMONY_STATE_DIR/reviewer/gamma.fire.bak"
sed -i.bak "s/^started=.*/started=$(( $(date -u +%s) + 2 ))/; s/^ended=.*/ended=$(( $(date -u +%s) + 5 ))/" "$FLARMONY_STATE_DIR/reviewer/gamma"; rm -f "$FLARMONY_STATE_DIR/reviewer/gamma.bak"
cs dispatch > /dev/null
ok "a reviewer that started after the report is not restarted" '[ "$(events REVIEWER-AUTO)" = "$A1" ]'
# 3.0.16 (FU36's report came 1 s before the run ended; FU37 then waited an hour)
sed -i.bak "s/^started=.*/started=1/; s/^ended=.*/ended=$(( $(date -u +%s) + 5 ))/" "$FLARMONY_STATE_DIR/reviewer/gamma"; rm -f "$FLARMONY_STATE_DIR/reviewer/gamma.bak"
cs dispatch > /dev/null
ok "a report written while the last run went on starts it again (3.0.16)" '[ "$(events REVIEWER-AUTO)" -gt "$A1" ]'
A1="$(events REVIEWER-AUTO)"
sed -i.bak 's/^fired=.*/fired=1/; s/^auto=.*/auto=1/' "$FLARMONY_STATE_DIR/reviewer/gamma.fire"; rm -f "$FLARMONY_STATE_DIR/reviewer/gamma.fire.bak"
sed -i.bak 's/^ended=.*/ended=2/; s/^started=.*/started=1/' "$FLARMONY_STATE_DIR/reviewer/gamma"; rm -f "$FLARMONY_STATE_DIR/reviewer/gamma.bak"
printf 'until=%s\nmessage=x\n' "$(( $(date -u +%s) + 600 ))" > "$FLARMONY_STATE_DIR/usage_hold"
cs dispatch > /dev/null
ok "under a usage-limit hold the reviewer is not started"      '[ "$(events REVIEWER-AUTO)" = "$A1" ]'
rm -f "$FLARMONY_STATE_DIR/usage_hold"
cs mode gamma off > /dev/null
cs dispatch > /dev/null
ok "a project that is off: no automatic reviewer"              '[ "$(events REVIEWER-AUTO)" = "$A1" ]'
cs mode gamma interactive > /dev/null
# 3.0.59: a task the queue waits for that has no report starts the reviewer once, however old it is
sed -i.bak 's/^fired=.*/fired=1/; s/^auto=.*/auto=1/' "$FLARMONY_STATE_DIR/reviewer/gamma.fire"; rm -f "$FLARMONY_STATE_DIR/reviewer/gamma.fire.bak"
sed -i.bak "s/^started=.*/started=$(( $(date -u +%s) + 2 ))/; s/^ended=.*/ended=$(( $(date -u +%s) + 5 ))/" "$FLARMONY_STATE_DIR/reviewer/gamma"; rm -f "$FLARMONY_STATE_DIR/reviewer/gamma.bak"
mkdir -p "$GR/queue"; printf '# Task G69 — x\nbody\n# end of prompt\n' > "$GR/queue/20_G69.md"
printf 'G68 incomplete 1\n' > "$FLARMONY_STATE_DIR/tasks/gamma.last"
cp "$FLARMONY_STATE_DIR/executors/gamma" "$T/exg.kv" 2>/dev/null; rm -f "$FLARMONY_STATE_DIR/executors/gamma"
A2="$(events REVIEWER-AUTO)"
cs dispatch > /dev/null
ok "a task with no report that holds the queue starts the reviewer (3.0.59)" '[ "$(events REVIEWER-AUTO)" -gt "$A2" ]'
A2="$(events REVIEWER-AUTO)"
sed -i.bak 's/^fired=.*/fired=1/; s/^auto=.*/auto=1/' "$FLARMONY_STATE_DIR/reviewer/gamma.fire"; rm -f "$FLARMONY_STATE_DIR/reviewer/gamma.fire.bak"
cs dispatch > /dev/null
ok "… once"                                                    '[ "$(events REVIEWER-AUTO)" = "$A2" ]'
rm -rf "$GR/queue"; rm -f "$FLARMONY_STATE_DIR/tasks/gamma.last"
[ -f "$T/exg.kv" ] && cp "$T/exg.kv" "$FLARMONY_STATE_DIR/executors/gamma"
cs reviewer fire-setup gamma --remove > /dev/null
rm -f "$GR"/task_*.md "$GR/REVIEWED"
rm -f "$FLARMONY_STATE_DIR/reviewer/gamma" "$FLARMONY_STATE_DIR/reviewer/gamma.fire"
unset FLARMONY_CURL FAKE_CURL_ARGS FAKE_CURL_STDIN

echo "== subagents: status and install into ~/.claude/agents"
export FLARMONY_AGENTS_DIR="$T/home-claude-agents"
mkdir -p "$T/noagents/bin" "$T/noagents/lib"; cp "$CS" "$T/noagents/bin/"; cp "$ROOT"/lib/*.sh "$T/noagents/lib/"
check "a folder without agents/: none shipped, says where yours go (3.0.102)" 0 "^Flarmony ships no subagents: put your own in $T/home-claude-agents " "$T/noagents/bin/flarmony" agents
check "… install copies nothing"                               0 '^Flarmony ships no subagents' "$T/noagents/bin/flarmony" agents install
rm -rf "$T/noagents"
unset FLARMONY_AGENTS_DIR

echo "== no daily cap unless policy sets one"
check "review: DAILY_TASK_CAP=0 never says daily-cap"          0 '^tasks_today\|[0-9]+\|0$' cs review qrdump
absent "… no IDLE reason=daily-cap"                            'daily-cap' cs review qrdump
check "brief: the session restart interval (default 2 hours)" 0 '^cfg\|session_hours\|2$' cs brief
check "review: the task size limit (default 90 minutes)"      0 '^task_max_min\|90$' cs review qrdump
check "review: the last tasks' durations in minutes"         0 '^took_recent\|([A-Z][0-9]+=[0-9]+)(,[A-Z][0-9]+=[0-9]+)*$' cs review qrdump
printf 'TASK_MAX_MIN=60\n' >> "$FLARMONY_CONF_DIR/policy.conf"
check "… policy changes it"                                  0 '^task_max_min\|60$' cs review qrdump
sed -i.bak '/^TASK_MAX_MIN=60$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"

echo "== interactive session: restart at the first idle moment, every SESSION_MAX_HOURS (2) hours, stop in headless mode"
mkdir -p "$T/bin" "$HOME/lw/.claude"
printf '#!/bin/bash\nsleep 300\n' > "$T/bin/claude"; chmod +x "$T/bin/claude"
export FLARMONY_OPEN="$T/fake-open" FLARMONY_REOPEN_SEC=0
printf '#!/bin/bash\necho "$*" >> "%s/open.log"\n' "$T" > "$T/fake-open"; chmod +x "$T/fake-open"
start_fake_session() {  # start_fake_session ours|not: a fake claude whose parent is (or is not) the recorded wrapper
  local cpid
  if [ "$1" = ours ]; then
    ( cd "$HOME/lw" || exit; "$T/bin/claude" & echo $! > "$T/claude.pid"; wait ) &
    WRAP=$!
    sleep 0.3
    cs _session-start letswork "$WRAP" > /dev/null
  else
    ( cd "$HOME/lw" && exec "$T/bin/claude" ) & echo $! > "$T/claude.pid"
  fi
  cpid="$(cat "$T/claude.pid")"
  printf '{"sessionId":"s","pid":%s,"procStart":"y","acquiredAt":1}\n' "$cpid" > "$HOME/lw/.claude/scheduled_tasks.lock"
}
alive() { kill -0 "$(cat "$T/claude.pid")" 2>/dev/null; }
gone() { local i=0; while [ "$i" -lt 20 ]; do alive || return 0; sleep 0.2; i=$((i + 1)); done; return 1; }
cs project files letswork > /dev/null
check "start_session.command: the loop"                     0 '^while true; do$' cat "$FLARMONY_CONF_DIR/rollout/letswork/start_session.command"
check "… records each session"                              0 '_session-start letswork \$\$$' cat "$FLARMONY_CONF_DIR/rollout/letswork/start_session.command"
check "… starts again only when flarmony says so"           0 '_session-ended letswork \$\$ \$rc; then$' cat "$FLARMONY_CONF_DIR/rollout/letswork/start_session.command"
check "… in the project folder"                             0 "^cd '$HOME/lw' " cat "$FLARMONY_CONF_DIR/rollout/letswork/start_session.command"
check "… executable"                                        0 '' test -x "$FLARMONY_CONF_DIR/rollout/letswork/start_session.command"
check "zsh accepts it"                                      0 '' sh -c "command -v zsh >/dev/null || exit 0; zsh -n '$FLARMONY_CONF_DIR/rollout/letswork/start_session.command'"
start_fake_session ours
check "session status: running, in our loop"               0 '^running pid=[0-9]+ age=[0-9]+ ours=1$' cs session letswork
check "brief: session record"                               0 '^sess\|letswork\|running\|[0-9]+\|[0-9]+\|1\|$' cs brief
check "session restart: requested"                          0 '^REQUESTED restart letswork' cs session letswork restart
check "… shown as pending"                                  0 ' pending=restart$' cs session letswork
cs task start letswork L70 > /dev/null
cs dispatch > /dev/null
ok "on a task: the session is left alone"                   'alive'
cs task done letswork L70 > /dev/null
cs dispatch > /dev/null
ok "idle: the session is ended"                             'gone'
check "… SESSION-RESTART logged (our loop)"                 0 'SESSION-RESTART project=letswork reason=manual age=[0-9]+ pid=[0-9]+ loop=1' cat "$LOGF"
check "… the loop is told to start a fresh one"             0 '' cs _session-ended letswork "$WRAP" 143
check "… once (a claude you quit yourself ends the loop)"  1 '' cs _session-ended letswork "$WRAP" 0
ok "… no new window (the loop does it)"                     '[ ! -f "$T/open.log" ]'
start_fake_session ours
cs resident add letswork emulator --until 30 > /dev/null
printf 'SESSION_MAX_HOURS=0\n' >> "$FLARMONY_CONF_DIR/policy.conf"
cs dispatch > /dev/null
ok "something left running: the session is left alone"     'alive'
cs resident rm letswork emulator > /dev/null
cs dispatch > /dev/null
ok "older than SESSION_MAX_HOURS: restarted"                'gone'
check "… reason=age"                                        0 'SESSION-RESTART project=letswork reason=age' cat "$LOGF"
cs _session-ended letswork "$WRAP" 143 > /dev/null
sed -i.bak '/^SESSION_MAX_HOURS=0$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
start_fake_session not
check "a session opened the old way: ours=0"               0 ' ours=0$' cs session letswork
cs session letswork restart > /dev/null
cs dispatch > /dev/null
ok "… ended at the idle moment"                             'gone'
check "… SESSION-RESTART loop=0"                            0 'SESSION-RESTART project=letswork reason=manual .*loop=0' cat "$LOGF"
ok "… no window yet (the old one may still be closing)"     '[ ! -f "$T/open.log" ]'
cs dispatch > /dev/null
check "… the next dispatch opens a new Terminal window with the loop" 0 'rollout/letswork/start_session.command$' cat "$T/open.log"
check "… SESSION-OPEN logged"                               0 'SESSION-OPEN project=letswork' cat "$LOGF"
rm -f "$T/open.log"; cs dispatch > /dev/null
ok "… only once"                                            '[ ! -f "$T/open.log" ]'
rm -f "$T/open.log"
start_fake_session not
cs mode letswork headless > /dev/null
cs dispatch > /dev/null
ok "headless mode: the interactive session is ended"       'gone'
check "… SESSION-STOP reason=mode-headless"                 0 'SESSION-STOP project=letswork reason=mode-headless' cat "$LOGF"
sleep 0.3
ok "… and no new window"                                    '[ ! -f "$T/open.log" ]'
cs mode letswork interactive > /dev/null
check "session restart from a mounted view: refused"        2 'not' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" session letswork restart
rm -f "$HOME/lw/.claude/scheduled_tasks.lock"
unset FLARMONY_OPEN FLARMONY_REOPEN_SEC

echo "== token usage from Claude Code's session files"
export FLARMONY_CLAUDE_DIR="$T/claude"
UD="$T/claude/projects/$(printf '%s' "$HOME/lw" | sed 's/[^A-Za-z0-9]/-/g')"
mkdir -p "$UD/sess1/subagents"
{
  printf '%s\n' '{"type":"user","message":{"role":"user","content":"hi \"usage\":{\"input_tokens\":999}"},"timestamp":"2026-11-16T08:00:00.000Z"}'
  printf '%s\n' '{"isSidechain":false,"type":"assistant","message":{"id":"msg_A1","type":"message","role":"assistant","model":"m","content":[{"type":"text","text":"see \"usage\":{\"input_tokens\":5}"}],"usage":{"input_tokens":10,"cache_creation_input_tokens":1000,"cache_read_input_tokens":20000,"cache_creation":{"ephemeral_1h_input_tokens":1000},"output_tokens":5}},"requestId":"r1","timestamp":"2026-11-16T08:00:05.000Z"}'
  printf '%s\n' '{"isSidechain":false,"type":"assistant","message":{"id":"msg_A1","type":"message","role":"assistant","model":"m","content":[{"type":"tool_use","id":"toolu_1"}],"usage":{"input_tokens":10,"cache_creation_input_tokens":1000,"cache_read_input_tokens":20000,"output_tokens":50}},"requestId":"r1","timestamp":"2026-11-16T08:00:06.000Z"}'
  printf '%s\n' '{"isSidechain":false,"type":"assistant","message":{"id":"msg_A2","type":"message","role":"assistant","model":"m","content":[],"usage":{"input_tokens":20,"cache_creation_input_tokens":0,"cache_read_input_tokens":21000,"output_tokens":100}},"requestId":"r2","timestamp":"2026-11-16T21:30:00.000Z"}'
  printf '%s' '{"isSidechain":false,"type":"assistant","message":{"id":"msg_A3","role":"assistant","usage":{"input_tokens":7,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,"output_tokens":7}},"timestamp":"2026-11-16T21:40:00.0'
} > "$UD/sess1.jsonl"
printf '%s\n' '{"isSidechain":true,"type":"assistant","message":{"id":"msg_S1","role":"assistant","usage":{"input_tokens":1,"cache_creation_input_tokens":2,"cache_read_input_tokens":3,"output_tokens":4}},"timestamp":"2026-11-16T22:00:00.000Z"}' > "$UD/sess1/subagents/agent-1.jsonl"
NOW17=$(( DAY + 86400 ))
check "usage: day 16 (duplicate message counted once, last values)" 0 '^U\|letswork\|2026-11-16\|10\|1000\|20000\|50\|1$' at "$NOW17" usage --records
check "… day 17 local (21:30 UTC is 00:30 Istanbul) with the subagent" 0 '^U\|letswork\|2026-11-17\|21\|2\|21003\|104\|2$' at "$NOW17" usage --records
check "… context of the last main turn (not the subagent's)" 0 '^C\|letswork\|21020\|1794864600$' at "$NOW17" usage --records
absent "… nothing from text that only mentions usage"         '\|999\||\|5\|' at "$NOW17" usage --records
printf '%s\n' '00Z"}' >> "$UD/sess1.jsonl"
check "a line finished later is read on the next call (only the new bytes)" 0 '^U\|letswork\|2026-11-17\|28\|2\|21003\|111\|3$' at "$NOW17" usage --records
check "… and becomes the context"                           0 '^C\|letswork\|7\|1794865200$' at "$NOW17" usage --records
dump usage at "$NOW17" usage --records
check "usage: the human summary"                            0 '^  letswork   today 21k \(new input 30 · cache read 21k · output 111\) · 7-day total 42k · last session: context 7, ' at "$NOW17" usage
check "… --days 1 leaves day 16 out"                       0 '1-day total 21k' at "$NOW17" usage --days 1
absent "… projects without sessions print no records"       '^U\|qrdump' at "$NOW17" usage --records
check "usage from a mounted view: a note, no numbers"       0 'read on the Mac' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" usage
unset FLARMONY_CLAUDE_DIR

echo "== Claude's limits (quota)"
check "quota is off in the tests' policy"                  0 '^Q\|0\|0\|off\|-$' cs quota --records
printf 'QUOTA=on\n' >> "$FLARMONY_CONF_DIR/policy.conf"
export FLARMONY_CLAUDE_DIR="$T/claude2"
QP="$T/claude2/projects"
QLW="$QP/$(printf '%s' "$HOME/lw" | sed 's/[^A-Za-z0-9]/-/g')"
QQD="$QP/$(printf '%s' "$HOME/qd" | sed 's/[^A-Za-z0-9]/-/g')"
mkdir -p "$QLW" "$QQD" "$QP/-tmp-other"
QS="$FLARMONY_STATE_DIR"
NOWQ=$(( DAY + 3600 ))                  # Mon 16 Nov 10:00Z: the open 5-hour window is 07:00Z–12:00Z
QEXP=$(( (NOWQ + 7200) * 1000 ))
cat > "$T/fakesec" <<'EOF'
#!/bin/bash
printf '%s\n' "$@" > "$FAKE_SEC_ARGS"
[ "${FAKE_SEC_FAIL:-0}" = 1 ] && exit "${FAKE_SEC_RC:-44}"
printf '%s\n' "$FAKE_SEC_OUT"
EOF
cat > "$T/fakecurlq" <<'EOF'
#!/bin/bash
printf '%s\n' "$@" > "$FAKE_CURL_ARGS"
cat > "$FAKE_CURL_STDIN"
printf '%s\n%s' "$FAKE_Q_BODY" "${FAKE_Q_CODE:-200}"
EOF
chmod +x "$T/fakesec" "$T/fakecurlq"
QBODY='{"five_hour":{"utilization":37.0,"resets_at":"2026-11-16T12:00:00.512345+00:00"},"seven_day":{"utilization":58.5,"resets_at":"2026-11-20T09:00:00Z"},"seven_day_opus":{"resets_at":"2026-11-20T12:00:00+03:00","utilization":12.0},"seven_day_sonnet":null,"extra_usage":{"is_enabled":false,"monthly_limit":null,"used_credits":null,"utilization":null}}'
export FLARMONY_SECURITY="$T/fakesec" FAKE_SEC_ARGS="$T/sec.args" FLARMONY_CURL="$T/fakecurlq" \
  FAKE_CURL_ARGS="$T/curlq.args" FAKE_CURL_STDIN="$T/curlq.stdin" FAKE_Q_BODY="$QBODY"
export FAKE_SEC_OUT='{"mcpOAuth":{"srv":{"accessToken":"MCP-TOKEN"}},"claudeAiOauth":{"accessToken":"sk-ant-oat01-TEST_tok-1","refreshToken":"sk-ant-ort01-R","expiresAt":'"$QEXP"',"scopes":["user:inference"],"subscriptionType":"max"}}'
# the last closed window (02:00Z–07:00Z): 10% at 03:00Z, 50% at 06:00Z; the weekly 40% → 44% meanwhile
mkdir -p "$QS"
printf '%s\n' "$(( DAY - 21600 ))|10|$(( DAY - 7200 ))|40|$(( DAY + 345600 ))" "$(( DAY - 10800 ))|50|$(( DAY - 7200 ))|44|$(( DAY + 345600 ))" > "$QS/quota.log"
{
  # 04:00Z, Opus, 100k output = $2.00 (the closed window); 08:00Z, Sonnet, 100k output = $1.00, first seen half-written
  printf '%s\n' '{"type":"assistant","cwd":"x","message":{"id":"msg_Q1","role":"assistant","model":"claude-opus-5-5","content":[],"usage":{"input_tokens":0,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,"output_tokens":100000}},"timestamp":"2026-11-16T04:00:00.000Z"}'
  printf '%s\n' '{"type":"assistant","message":{"id":"msg_Q2","role":"assistant","model":"claude-sonnet-5-5","content":[],"usage":{"input_tokens":0,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,"output_tokens":50}},"timestamp":"2026-11-16T08:00:00.000Z"}'
  printf '%s\n' '{"type":"assistant","message":{"id":"msg_Q2","role":"assistant","model":"claude-sonnet-5-5","content":[],"usage":{"input_tokens":0,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,"output_tokens":100000}},"timestamp":"2026-11-16T08:00:01.000Z"}'
} > "$QLW/s1.jsonl"
# Sun 15 Nov, Opus: input 1k, cache write 1M (half of it 1-hour), cache read 1M, output 1k = $6.724
printf '%s\n' '{"type":"assistant","message":{"id":"msg_Q3","role":"assistant","model":"claude-opus-5-5","content":[{"type":"tool_use","input":{"model":"haiku"}}],"usage":{"input_tokens":1000,"cache_creation_input_tokens":1000000,"cache_read_input_tokens":1000000,"cache_creation":{"ephemeral_5m_input_tokens":500000,"ephemeral_1h_input_tokens":500000},"output_tokens":1000}},"timestamp":"2026-11-15T09:00:00.000Z"}' > "$QQD/s2.jsonl"
# a folder that is no project, 09:00Z, Haiku: 2M input = $0.20
printf '%s\n' '{"type":"assistant","message":{"id":"msg_Q4","role":"assistant","model":"claude-haiku-5-5","content":[],"usage":{"input_tokens":2000000,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,"output_tokens":0}},"timestamp":"2026-11-16T09:00:00.000Z"}' > "$QP/-tmp-other/s3.jsonl"

check "quota --records reads the limits"                    0 '^Q\|'"$NOWQ"'\|'"$NOWQ"'\|-\|max$' at "$NOWQ" quota --records
check "… the Keychain item Claude Code keeps"               0 '^Claude Code-credentials$' cat "$T/sec.args"
check "… GET the usage endpoint"                            0 '^https://api.anthropic.com/api/oauth/usage$' cat "$T/curlq.args"
check "… with the OAuth beta header"                        0 '^anthropic-beta: oauth-2025-04-20$' cat "$T/curlq.args"
check "… the Claude login's token only on stdin (not the MCP one)" 0 '^header = "Authorization: Bearer sk-ant-oat01-TEST_tok-1"$' cat "$T/curlq.stdin"
absent "… no token on curl's command line"                  'sk-ant|TOKEN' cat "$T/curlq.args"
absent "… and none in the state folder"                     'sk-ant|TOKEN' sh -c "cat '$QS'/quota.* '$LOGF'"
check "5-hour window: % and reset (fraction, +00:00)"       0 '^W\|five_hour\|37\|1794830400$' at "$NOWQ" quota --records
check "weekly window (Z)"                                   0 '^W\|seven_day\|58\.5\|1795165200$' at "$NOWQ" quota --records
check "a per-model window (keys reversed, +03:00)"          0 '^W\|seven_day_opus\|12\|1795165200$' at "$NOWQ" quota --records
absent "… null windows and extra usage are left out"        'seven_day_sonnet|extra_usage' at "$NOWQ" quota --records
check "… one sample per read in quota.log"                  0 "^$NOWQ\\|37\\|1794830400\\|58\\.5\\|1795165200\$" cat "$QS/quota.log"
check "calibration from the closed window: 50% = \$2 → \$4 per window, week \$40" 0 '^K\|4\.00\|40\.00\|1$' at "$NOWQ" quota --records
check "… the closed window is stored once"                  0 '^1$' sh -c "wc -l < '$QS/quota.calib' | tr -d ' '"
check "5-hour share: Sonnet \$1 → 25% (last values of a message)" 0 '^P\|five_hour\|letswork\|1\.00\|25\.0$' at "$NOWQ" quota --records
check "… a folder that is no project: _mac, Haiku \$0.20 → 5%" 0 '^P\|five_hour\|_mac\|0\.20\|5\.0$' at "$NOWQ" quota --records
check "… what the projects do not explain: other 7%"        0 '^O\|five_hour\|7\.0$' at "$NOWQ" quota --records
absent "… qrdump used nothing in this window"               '^P\|five_hour\|qrdump' at "$NOWQ" quota --records
check "weekly share: letswork \$3 → 7.5%"                   0 '^P\|seven_day\|letswork\|3\.00\|7\.5$' at "$NOWQ" quota --records
check "… cache writes (5-min, 1-hour) and reads at their prices" 0 '^P\|seven_day\|qrdump\|6\.72\|16\.8$' at "$NOWQ" quota --records
check "… weekly other"                                      0 '^O\|seven_day\|33\.7$' at "$NOWQ" quota --records
dump quota at "$NOWQ" quota --records
if locale -a 2>/dev/null | grep -qiE '^tr_TR\.utf-?8$'; then
  check "Turkish locale: dots in numbers, projects found by name" 0 '^P\|seven_day\|letswork\|3\.00\|7\.5$' env LC_ALL=tr_TR.UTF-8 FLARMONY_NOW="$NOWQ" "$CS" quota --records
else
  echo "SKIP  Turkish locale test (no tr_TR.UTF-8 here)"
fi
check "the human summary"                                   0 '^  5-hour +37%  resets 16\.11 15:00 Istanbul \(in 2h00m\)$' at "$NOWQ" quota
check "… shares, largest first"                             0 '^ +letswork ≈25\.0% \(\$1\.00\) · other Mac sessions ≈5\.0% \(\$0\.20\) · other \(claude\.ai, cloud reviewers\) ≈7\.0%$' at "$NOWQ" quota
check "… the estimate"                                      0 'a 5-hour window ≈ \$4\.00 .* a week ≈ \$40\.00' at "$NOWQ" quota
rm -f "$T/curlq.args"
at $(( NOWQ + 60 )) quota --records > /dev/null
ok "within QUOTA_SEC: no new read"                          '[ ! -f "$T/curlq.args" ]'
at $(( NOWQ + 60 )) quota --refresh > /dev/null
ok "--refresh reads at once"                                '[ -f "$T/curlq.args" ]'
rm -f "$T/curlq.args"
at $(( NOWQ + 70 )) quota --refresh > /dev/null
ok "… but not twice within 30 s"                            '[ ! -f "$T/curlq.args" ]'
check "more estimated than used: the shares are scaled, other 0" 0 '^O\|five_hour\|0\.0$' env FAKE_Q_BODY="$(printf '%s' "$QBODY" | sed 's/37\.0/20.0/')" FLARMONY_NOW=$(( NOWQ + 120 )) "$CS" quota --refresh --records
check "… letswork 25 × 20/30"                               0 '^P\|five_hour\|letswork\|1\.00\|16\.7$' at $(( NOWQ + 120 )) quota --records
F0="$(events QUOTA-FAILED)"
check "HTTP 429: the last numbers stay, the error is shown"  0 '^Q\|'"$(( NOWQ + 120 ))"'\|'"$(( NOWQ + 400 ))"'\|http-429\|max$' env FAKE_Q_CODE=429 FLARMONY_NOW=$(( NOWQ + 400 )) "$CS" quota --refresh --records
check "… W lines kept"                                      0 '^W\|five_hour\|20\|1794830400$' cat "$QS/quota.now"
check "… next read after 15 minutes"                        0 "^$(( NOWQ + 1300 ))\$" cat "$QS/quota.next"
ok "… QUOTA-FAILED logged once per new reason"              '[ "$(events QUOTA-FAILED)" = $(( F0 + 1 )) ]'
FAKE_Q_CODE=429 at $(( NOWQ + 500 )) quota --refresh > /dev/null
ok "… not again for the same reason"                        '[ "$(events QUOTA-FAILED)" = $(( F0 + 1 )) ]'
check "… the human summary says so"                         0 'last read failed: too many reads' at $(( NOWQ + 500 )) quota
check "an unknown answer: format"                           0 '^Q\|[0-9]+\|[0-9]+\|format\|' env FAKE_Q_BODY='{"x":1}' FLARMONY_NOW=$(( NOWQ + 600 )) "$CS" quota --refresh --records
rm -f "$T/curlq.args"
check "an expired login: not sent"                          0 '^Q\|[0-9]+\|[0-9]+\|login-expired\|' env FLARMONY_NOW=$(( NOWQ + 7300 )) "$CS" quota --refresh --records
ok "… curl was not called"                                  '[ ! -f "$T/curlq.args" ]'
check "no Keychain item and no credentials file: no-login" 0 '^Q\|[0-9]+\|[0-9]+\|no-login\|' env FAKE_SEC_FAIL=1 FLARMONY_NOW=$(( NOWQ + 7400 )) "$CS" quota --refresh --records
check "… next try in an hour"                               0 "^$(( NOWQ + 11000 ))\$" cat "$QS/quota.next"
check "a denied Keychain prompt: keychain-denied"            0 '^Q\|[0-9]+\|[0-9]+\|keychain-denied\|' env FAKE_SEC_FAIL=1 FAKE_SEC_RC=128 FLARMONY_NOW=$(( NOWQ + 7450 )) "$CS" quota --refresh --records
check "… no new prompt for a day (only --refresh asks)"     0 "^$(( NOWQ + 7450 + 86400 ))\$" cat "$QS/quota.next"
printf '%s\n' "$FAKE_SEC_OUT" | sed 's/"expiresAt":[0-9]*/"expiresAt":99999999999999/' > "$T/claude2/.credentials.json"
check "… the credentials file is the fallback"              0 '^Q\|'"$(( NOWQ + 7500 ))"'\|'"$(( NOWQ + 7500 ))"'\|-\|' env FAKE_SEC_FAIL=1 FLARMONY_NOW=$(( NOWQ + 7500 )) "$CS" quota --refresh --records
rm -f "$T/claude2/.credentials.json"
rm -f "$QS/quota.next" "$T/curlq.args"
FLARMONY_NOW=$(( NOWQ + 200 )) "$CS" dispatch > /dev/null 2>&1
ok "dispatch reads the limits when it is time"              '[ -f "$T/curlq.args" ]'
check "a reset that has passed: no open window"             0 '\(no open window\)' at $(( NOWQ + 7600 )) quota
check "mounted view: the numbers, no shares"                0 '^W\|five_hour\|' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" quota --records
absent "… and no per-project lines"                         '^(P|K|O)\|' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" quota --records
check "… --refresh is refused there"                        2 'not from a mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" quota --refresh
check "brief is unchanged by quota"                         0 '^v\|1$' cs brief
absent "a fresh reading: no estimate"                       '^E\|' at "$NOWQ" quota --records
check "quota --estimate: what it would say, next to the reading (3.0.9)" 0 '^X\|five_hour\|([0-9.]+|-)\|[0-9.]+$' at "$NOWQ" quota --estimate --records
check "… with the others' typical share of a window (3.0.10: 20.0 without it)" 0 '^X\|five_hour\|28\.3\|37$' at "$NOWQ" quota --estimate --records
check "… in words"                                         0 '^IF THE LIMIT SERVICE WERE DOWN' at "$NOWQ" quota --estimate
absent "… it does not touch what the pilot reads"          '^E\|' sh -c "cat '$QS/quota.est' 2>/dev/null"
check "… not from a mounted view"                          2 'run on the Mac' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" quota --estimate
# the usage service fails from now on: the reading gets old
check "the reading 40 min old: an estimate from this Mac's sessions" 0 '^E\|five_hour\|[0-9.]+\|(since-reading|rolling)\|' env FAKE_Q_CODE=500 FLARMONY_NOW=$(( NOWQ + 9900 )) "$CS" quota --refresh --records
check "… the weekly one, within its known window"           0 '^E\|seven_day\|[0-9.]+\|since-reading\|' env FAKE_Q_CODE=500 FLARMONY_NOW=$(( NOWQ + 9900 )) "$CS" quota --records
dump quota-est env FAKE_Q_CODE=500 FLARMONY_NOW=$(( NOWQ + 9900 )) "$CS" quota --records
absent "… the pilot uses it (no more no-data)"             '^pilot\|normal\|[0-9]+\|no-data' env FAKE_Q_CODE=500 FLARMONY_NOW=$(( NOWQ + 9900 )) "$CS" brief
sed -i.bak '/^QUOTA=on$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
unset FLARMONY_CLAUDE_DIR FLARMONY_SECURITY FAKE_SEC_ARGS FAKE_SEC_OUT FLARMONY_CURL FAKE_CURL_ARGS FAKE_CURL_STDIN FAKE_Q_BODY

rm -f "$QR"/task_*.md "$QR/REVIEWED" "$QR/BACKLOG.md" "$QR/ASK_DENIZ.md" "$HOME"/gm/.flarmony-reports/task_*.md "$HOME"/gm/.flarmony-reports/prompt_*.taken.md

echo "== status lines written in bold (**Status: done.**)"
KR="$HOME/qd/.flarmony-reports"
printf '# Task K70 — bold\n\n**Status: done.** All green.\n\n## Progress\n- x\n' > "$KR/task_K70.md"
check "progress reads a bold status line"                  0 '^T\|task_K70\.md\|Task K70 — bold\|done\. All green\.\|' cs progress qrdump
check "review reads it too"                                0 '^last_task\|K70\|Task K70 — bold\|done\. All green\.\|' cs review qrdump
cs task start qrdump K70 > /dev/null; cs task done qrdump K70 > /dev/null
mkdir -p "$KR/queue"; printf '# Task K71\nbody\n# end of prompt\n' > "$KR/queue/10_K71.md"
check "a bold done status does not hold the queue"         0 '^TAKE ' cs tick qrdump
rm -rf "$KR/queue"; rm -f "$KR/task_K70.md" "$KR/next_prompt.md"
cs tick qrdump > /dev/null

echo "== a bold label only (**Status:** done., 3.0.23: FU47 waited on FU46)"
printf '# Task K76 — bold label\n\n**Status:** done. The red run exited by itself.\n\n## Progress\n- x\n' > "$KR/task_K76.md"
cs task start qrdump K76 > /dev/null; cs task done qrdump K76 > /dev/null
mkdir -p "$KR/queue"; printf '# Task K77 — needs K76\n# depends: K76\nbody\n# end of prompt\n' > "$KR/queue/10_K77.md"
check "**Status:** done. clears # depends:"                 0 '^TAKE ' cs tick qrdump
check "… it is K77"                                        0 '^# Task K77' cat "$KR/next_prompt.md"
check "… progress shows it without a leading space"        0 '^T\|task_K76\.md\|Task K76 — bold label\|done\. The red' cs progress qrdump
rm -rf "$KR/queue"; rm -f "$KR/task_K76.md" "$KR/next_prompt.md"
cs tick qrdump > /dev/null

echo "== status in capitals (Status: DONE.)"
printf '# Task K72 — caps\n\nStatus: DONE.\n\n## Progress\n- x\n' > "$KR/task_K72.md"
cs task start qrdump K72 > /dev/null; cs task done qrdump K72 --status Done > /dev/null
mkdir -p "$KR/queue"; printf '# Task K73 — needs K72\n# depends: K72\nbody\n# end of prompt\n' > "$KR/queue/10_K73.md"
check "DONE. clears # depends: and counts as ended well"   0 '^TAKE ' cs tick qrdump
check "… it is K73"                                        0 '^# Task K73' cat "$KR/next_prompt.md"
rm -f "$KR/next_prompt.md"; printf '# Task K74 — free\nbody\n# end of prompt\n' > "$KR/queue/20_K74.md"
check "… a prompt without depends after it is taken too"   0 '^TAKE ' cs tick qrdump
check "… no QUEUE-HELD after K72"                          1 '^$' grep 'QUEUE-HELD project=qrdump after=K72' "$LOGF"
check "… the report's own wording is kept for display"     0 '^T\|task_K72\.md\|Task K72 — caps\|DONE\.\|' cs progress qrdump
rm -rf "$KR/queue"; rm -f "$KR/task_K72.md" "$KR/next_prompt.md"
cs tick qrdump > /dev/null

echo "== old names: a project not moved yet keeps .flarmony (2.0.0) or .cc-reports (cc-sched)"
NR="$HOME/gm/.flarmony-reports"; O2="$HOME/gm/.flarmony"; OR="$HOME/gm/.cc-reports"
mv "$NR" "$OR"
printf '# Task G90 — old\n\nStatus: done\n' > "$OR/task_G90.md"
check "review reads the report in .cc-reports"             0 '^last_task\|G90\|Task G90 — old\|done\|' cs review gamma
check "doctor: still on the old name (.cc-reports)"        0 'WARN  gamma: still on the old name \(\.cc-reports\)' cs doctor
cs mode gamma off > /dev/null
check "… a project that is off: noted, no warning (3.0.7)" 0 '^INFO  gamma: still on the old name .*the project is off' sh -c "'$CS' doctor; true"
cs mode gamma interactive > /dev/null
printf 'Read <reports>/next_prompt.md\n' > "$T/rp.txt"
mkdir -p "$FLARMONY_CONF_DIR/rollout/gamma"; cp "$T/rp.txt" "$FLARMONY_CONF_DIR/rollout/gamma/rp.txt"
check "a prompt gets the folder it has (.cc-reports)"      0 '^Read \.cc-reports/next_prompt\.md$' cs _render gamma rp.txt
mkdir -p "$O2"
check ".flarmony (2.0.0) goes before .cc-reports"          0 '^Read \.flarmony/next_prompt\.md$' cs _render gamma rp.txt
check "doctor: still on the old name (.flarmony)"          0 'WARN  gamma: still on the old name \(\.flarmony\)' cs doctor
check "doctor: both old folders"                           0 'WARN  gamma: both \.flarmony and \.cc-reports exist' cs doctor
mkdir -p "$NR"; mv "$OR/task_G90.md" "$NR/"
check "once .flarmony-reports exists it is used"           0 '^Read \.flarmony-reports/next_prompt\.md$' cs _render gamma rp.txt
check "doctor: both .flarmony-reports and .flarmony"       0 'WARN  gamma: both \.flarmony-reports and \.flarmony exist' cs doctor
check "doctor: both .flarmony-reports and .cc-reports"     0 'WARN  gamma: both \.flarmony-reports and \.cc-reports exist' cs doctor
absent "doctor: no project on an old name any more"         'still on the old name' cs doctor
printf '# Task G91\n\nStatus: done\n' > "$OR/task_G91.md"
printf '# Task G94\n\nStatus: done\n' > "$O2/task_G94.md"
cs task start gamma G91 > /dev/null; cs task done gamma G91 > /dev/null
mkdir -p "$NR/queue"; printf '# Task G92\n# depends: G91, G94\nbody\n# end of prompt\n' > "$NR/queue/10_G92.md"
check "reports left in .cc-reports and .flarmony still count" 0 '^TAKE ' cs tick gamma
rm -rf "$OR" "$O2" "$NR/queue"; rm -f "$NR"/task_G9*.md "$NR/next_prompt.md" "$FLARMONY_CONF_DIR/rollout/gamma/rp.txt"
cs tick gamma > /dev/null
mkdir -p "$HOME/oc/.cc-reports"
cs project add oldconf --path "$HOME/oc" --reports .flarmony > /dev/null
check "a 2.0.0 projects.conf line (.flarmony) finds .cc-reports" 0 '^P\|oldconf\|2\|'"$HOME"'/oc\|\.cc-reports\|' cs project list
mkdir -p "$HOME/oc/.flarmony-reports"
check "… and .flarmony-reports once it exists"             0 '^P\|oldconf\|2\|'"$HOME"'/oc\|\.flarmony-reports\|' cs project list
cs project rm oldconf > /dev/null
cs project add custom --path "$HOME/oc" --reports docs/reports > /dev/null
check "any other folder name is used as it is"             0 '^P\|custom\|2\|'"$HOME"'/oc\|docs/reports\|' cs project list
cs project rm custom > /dev/null; rm -rf "$HOME/oc" "$FLARMONY_CONF_DIR/rollout/oldconf" "$FLARMONY_CONF_DIR/rollout/custom"
mkdir -p "$HOME/df"
check "project add: .flarmony-reports by default"          0 '^ADDED dflt$' cs project add dflt --path "$HOME/df"
check "… in projects.conf"                                 0 '^dflt \| 2 \| ~/df \| \.flarmony-reports \|' cat "$FLARMONY_CONF_DIR/projects.conf"
cs project rm dflt > /dev/null; rm -rf "$FLARMONY_CONF_DIR/rollout/dflt" "$HOME/df"
check "bin/cc-sched still works"                           0 '^flarmony [0-9]+\.[0-9]+\.' "$ROOT/bin/cc-sched" version

echo "== rollout files and CLAUDE.md: only the current folder names"
cs project files gamma > /dev/null; cs project files qrdump > /dev/null
RG="$FLARMONY_CONF_DIR/rollout/gamma"
absent "CLAUDE section, join prompt, reviewer prompt"       'cc-sched|cc-locks|CCSched|\.flarmony([^-]|$)' cat "$RG/CLAUDE_section.md" "$RG/prompt_join.md" "$RG/reviewer_prompt.md"
check "CLAUDE section: the state folder"                   0 'state in `~/\.flarmony-state`' cat "$RG/CLAUDE_section.md"
check "reviewer prompt: the state mount"                   0 'its state ~/mnt/\.flarmony-state\. R below' cat "$RG/reviewer_prompt.md"
check "reviewer prompt: R is .flarmony-reports, else .cc-reports" 0 'reports folder: ~/mnt/gm/\.flarmony-reports, or ~/mnt/gm/\.cc-reports while' cat "$RG/reviewer_prompt.md"
check "reviewer prompt: the project's own label (qrdump → QR)" 0 'like "QR Reviewer - 3 - 14\.11\.2026"' cat "$FLARMONY_CONF_DIR/rollout/qrdump/reviewer_prompt.md"
check "… no label: the name in capitals"                   0 'like "GAMMA Reviewer - 3 - 14\.11\.2026"' cat "$RG/reviewer_prompt.md"
cp "$RG/CLAUDE_section.md" "$HOME/gm/CLAUDE.md"
absent "doctor: the new section names no old folder"        'gamma: CLAUDE.md still names' cs doctor
printf 'Heavy lock: ~/.flarmony/heavy.lock\n' >> "$HOME/gm/CLAUDE.md"
check "doctor: ~/.flarmony in CLAUDE.md"                   0 'WARN  gamma: CLAUDE.md still names the old folders' cs doctor
printf 'Reports in .cc-reports/\n' > "$HOME/gm/CLAUDE.md"
check "doctor: .cc-reports in CLAUDE.md"                   0 'WARN  gamma: CLAUDE.md still names the old folders' cs doctor
rm -f "$HOME/gm/CLAUDE.md"

echo "== bin/flarmony-mnt: the state under its current or older name"
MM="$T/mm"; mkdir -p "$MM/flarmony/bin" "$MM/.flarmony"
cp "$ROOT/bin/flarmony" "$ROOT/bin/flarmony-mnt" "$ROOT/bin/cc-sched-mnt" "$MM/flarmony/bin/"; cp -R "$ROOT/lib" "$MM/flarmony/"; : > "$MM/flarmony/projects.conf"
echo "2026-11-26T01:00:00Z t=1795654800 OLD20 x=1" > "$MM/.flarmony/events.log"
check "a task that connects ~/.flarmony (2.0.0)"           0 '\|OLD20 x=1$' env FLARMONY_MNT="$MM" /bin/bash "$MM/flarmony/bin/flarmony-mnt" events
mkdir -p "$MM/.flarmony-state"; echo "2026-11-26T02:00:00Z t=1795658400 NEW21 x=1" > "$MM/.flarmony-state/events.log"
check "~/.flarmony-state goes first"                       0 '\|NEW21 x=1$' env FLARMONY_MNT="$MM" /bin/bash "$MM/flarmony/bin/flarmony-mnt" events
absent "… not the 2.0.0 one"                                'OLD20' env FLARMONY_MNT="$MM" /bin/bash "$MM/flarmony/bin/flarmony-mnt" events
check "bin/cc-sched-mnt goes through it"                   0 '\|NEW21 x=1$' env FLARMONY_MNT="$MM" /bin/bash "$MM/flarmony/bin/cc-sched-mnt" events
check "… a mounted view still may not run"                 2 'not allowed from a mounted view' env FLARMONY_MNT="$MM" /bin/bash "$MM/flarmony/bin/flarmony-mnt" dispatch

echo "== migrate: a cc-sched install moves to the current names"
MH="$T/mh"
mkdir -p "$MH/cc-sched" "$MH/.cc-locks" "$MH/Library/LaunchAgents" "$MH/Library/Application Support/cc-sched" \
  "$MH/Applications/CCSched.app" "$MH/pa/.cc-reports" "$MH/pb/.cc-reports"
cp -R "$ROOT/bin" "$ROOT/lib" "$ROOT/rollout" "$MH/cc-sched/"
for d in "$MH/cc-sched/rollout"/*/; do rm -rf "$d"; done
printf 'pa | 2 | ~/pa | .cc-reports | - | - | - | old\npb | 2 | ~/pb | .cc-reports | - | - | - | old\n' > "$MH/cc-sched/projects.conf"
printf '# cc-sched policy (CCSched app)\nMAX_ACTIVE=2\n' > "$MH/cc-sched/policy.conf"
mkdir -p "$MH/cc-sched/rollout/pa"
printf 'Read .cc-reports/next_prompt.md, then ~/cc-sched/bin/cc-sched task done pa X\n' > "$MH/cc-sched/rollout/pa/headless_prompt.txt"
echo "2026-11-25T10:00:00Z OLD-EVENT project=pa" > "$MH/.cc-locks/events.log"
: > "$MH/Library/LaunchAgents/local.ccsched.dispatch.plist"
printf 'tok' > "$MH/Library/Application Support/cc-sched/fire_pa.token"
mig() { env -u FLARMONY_STATE_DIR -u FLARMONY_CONF_DIR HOME="$MH" FLARMONY_PLATFORM=macos FLARMONY_LAUNCHCTL=true FLARMONY_PKILL=true \
  FLARMONY_LAUNCH_AGENTS="$MH/Library/LaunchAgents" FLARMONY_APP_BUILD=/bin/true "$@"; }
check "before migrate the new code uses ~/.cc-locks"        0 'state still in .*/\.cc-locks: run flarmony migrate' mig "$MH/cc-sched/bin/flarmony" doctor
check "migrate"                                            0 '^MIGRATED to Flarmony [0-9]+\.[0-9]+\.[0-9]+: code ~/flarmony, state ~/\.flarmony-state' mig "$MH/cc-sched/bin/flarmony" migrate
ok "… ~/flarmony holds the code, ~/cc-sched is a link"      '[ -f "$MH/flarmony/bin/flarmony" ] && [ -L "$MH/cc-sched" ]'
ok "… ~/.flarmony-state holds the state"                   '[ -f "$MH/.flarmony-state/events.log" ] && [ ! -L "$MH/.flarmony-state" ]'
ok "… ~/.cc-locks is a link to it"                         '[ -L "$MH/.cc-locks" ] && [ "$(readlink "$MH/.cc-locks")" = "$MH/.flarmony-state" ]'
ok "… no ~/.flarmony is made"                              '[ ! -e "$MH/.flarmony" ] && [ ! -L "$MH/.flarmony" ]'
ok "… the old dispatch job is gone, the new one written"   '[ ! -f "$MH/Library/LaunchAgents/local.ccsched.dispatch.plist" ] && [ -f "$MH/Library/LaunchAgents/local.flarmony.dispatch.plist" ]'
check "… the new job runs ~/flarmony/bin/flarmony"          0 "<string>$MH/flarmony/bin/flarmony</string>" cat "$MH/Library/LaunchAgents/local.flarmony.dispatch.plist"
check "… and logs to the new state folder"                 0 "<string>$MH/\.flarmony-state/dispatch\.log</string>" cat "$MH/Library/LaunchAgents/local.flarmony.dispatch.plist"
ok "… the fire tokens moved"                               '[ -f "$MH/Library/Application Support/flarmony/fire_pa.token" ]'
ok "… the old app is gone"                                 '[ ! -d "$MH/Applications/CCSched.app" ]'
check "… projects.conf: the new reports folder"            0 '^pa \| 2 \| ~/pa \| \.flarmony-reports \| - \| - \| - \| old$' cat "$MH/flarmony/projects.conf"
check "… policy.conf comments"                             0 '^# flarmony policy \(Flarmony app\)$' cat "$MH/flarmony/policy.conf"
check "… the headless prompt uses <reports>"               0 '^Read <reports>/next_prompt\.md, then ~/flarmony/bin/flarmony task done pa X$' cat "$MH/flarmony/rollout/pa/headless_prompt.txt"
check "… a project not moved yet still gets .cc-reports"   0 '^Read \.cc-reports/next_prompt\.md' mig "$MH/flarmony/bin/flarmony" _render pa headless_prompt.txt
check "… its migration task"                               0 '^# Task <ID> — Move pa to the Flarmony folder names' cat "$MH/flarmony/rollout/pa/migration_task.md"
check "… it moves the old folder to .flarmony-reports"     0 'the old folder to `\.flarmony-reports`' cat "$MH/flarmony/rollout/pa/migration_task.md"
check "… its CLAUDE.md section with the right folder"      0 'watches `\.flarmony-reports/next_prompt\.md`' cat "$MH/flarmony/rollout/pa/CLAUDE_section.md"
check "… a message for its reviewer (the default owner)"   0 "^\*\*Owner:\*\* Flarmony'ye geçiş" cat "$MH/pa/.cc-reports/INBOX.md"
check "… MIGRATED logged"                                  0 ' MIGRATED from=cc-sched version=[0-9]+\.[0-9]+\.[0-9]+' cat "$MH/.flarmony-state/events.log"
check "migrate again changes nothing"                      0 '^MIGRATED' mig "$MH/flarmony/bin/flarmony" migrate
check "… still one message"                                0 '^1$' grep -c "Flarmony'ye geçiş" "$MH/pa/.cc-reports/INBOX.md"
check "… logged as a run on the current names"             0 ' MIGRATED from=current version=' cat "$MH/.flarmony-state/events.log"
ok "… the links as they were"                              '[ -L "$MH/cc-sched" ] && [ "$(readlink "$MH/.cc-locks")" = "$MH/.flarmony-state" ] && [ ! -e "$MH/.flarmony" ]'
check "the old command works through the link"             0 'MIGRATED from=cc-sched' mig "$MH/cc-sched/bin/cc-sched" events
check "--finish waits for the projects"                    2 'not yet: pa\(\.cc-reports\) pb\(\.cc-reports\)' mig "$MH/flarmony/bin/flarmony" migrate --finish
mv "$MH/pa/.cc-reports" "$MH/pa/.flarmony"; mv "$MH/pb/.cc-reports" "$MH/pb/.flarmony-reports"
check "--finish: .flarmony is not the end either"          2 'not yet: pa\(\.flarmony\) —' mig "$MH/flarmony/bin/flarmony" migrate --finish
mv "$MH/pa/.flarmony" "$MH/pa/.flarmony-reports"
check "--finish once they have moved"                      0 '^FINISHED' mig "$MH/flarmony/bin/flarmony" migrate --finish
ok "… the links and old commands are gone"                 '[ ! -e "$MH/cc-sched" ] && [ ! -e "$MH/.cc-locks" ] && [ ! -e "$MH/flarmony/bin/cc-sched" ] && [ -f "$MH/flarmony/bin/flarmony" ]'

echo "== migrate: a 2.0.0 install (~/.flarmony, .flarmony) moves to the 2.1.0 names"
M2="$T/m2"
mkdir -p "$M2/flarmony" "$M2/.flarmony/reviewer" "$M2/Library/LaunchAgents" "$M2/pa/.cc-reports" "$M2/pb/.flarmony"
cp -R "$ROOT/bin" "$ROOT/lib" "$ROOT/rollout" "$M2/flarmony/"
for d in "$M2/flarmony/rollout"/*/; do rm -rf "$d"; done
ln -s "$M2/flarmony" "$M2/cc-sched"; ln -s "$M2/.flarmony" "$M2/.cc-locks"
printf '# flarmony projects\n# name   the word in ~/.cc-locks/heavy.lock/owner.txt\npa | 2 | ~/pa | .flarmony | - | - | 56000-56010 | not moved\npb | 2 | ~/pb | .flarmony | - | - | - | moved in 2.0.0\n' > "$M2/flarmony/projects.conf"
printf '# flarmony policy\nMAX_ACTIVE=2\nREVIEWER_LABELS="pa=PA pb=PB"\n' > "$M2/flarmony/policy.conf"
mkdir -p "$M2/flarmony/rollout/pa"
printf 'Read <reports>/next_prompt.md, then ~/flarmony/bin/flarmony task done pa X\n' > "$M2/flarmony/rollout/pa/headless_prompt.txt"
printf 'Watch ~/.flarmony/events.log\n' > "$M2/flarmony/rollout/pa/start_prompt.txt"
echo "2026-11-26T01:46:00Z t=1795653960 MIGRATED from=cc-sched to=flarmony version=2.0.0" > "$M2/.flarmony/events.log"
echo "started=1" > "$M2/.flarmony/reviewer/pa"
printf '## M1 · 26.11 01:46 · open\n**Deniz:** %s (Deniz, 26 Kasım 2026): migration_task.md\n**Reply:**\n' "Flarmony'ye geçiş" > "$M2/pa/.cc-reports/INBOX.md"
printf '<plist><string>%s/.flarmony/dispatch.log</string></plist>\n' "$M2" > "$M2/Library/LaunchAgents/local.flarmony.dispatch.plist"
m2() { env -u FLARMONY_STATE_DIR -u FLARMONY_CONF_DIR HOME="$M2" FLARMONY_PLATFORM=macos FLARMONY_LAUNCHCTL=true FLARMONY_PKILL=true \
  FLARMONY_LAUNCH_AGENTS="$M2/Library/LaunchAgents" FLARMONY_APP_BUILD=/bin/true "$M2/flarmony/bin/flarmony" "$@"; }
check "before migrate the new code uses ~/.flarmony"        0 'state still in .*/\.flarmony: run flarmony migrate' m2 doctor
check "… pb is on .flarmony"                               0 'WARN  pb: still on the old name \(\.flarmony\)' m2 doctor
check "… pa (.flarmony in projects.conf) finds .cc-reports" 0 '^Read \.cc-reports/next_prompt\.md' m2 _render pa headless_prompt.txt
check "--finish before migrate"                            2 'state is still in ~/\.flarmony: run flarmony migrate first' m2 migrate --finish
check "migrate"                                            0 '^MIGRATED to Flarmony [0-9]+\.[0-9]+\.[0-9]+' m2 migrate
ok "… ~/.flarmony-state holds the state"                   '[ -d "$M2/.flarmony-state" ] && [ ! -L "$M2/.flarmony-state" ] && [ -f "$M2/.flarmony-state/reviewer/pa" ]'
ok "… ~/.flarmony is a link to it"                         '[ -L "$M2/.flarmony" ] && [ "$(readlink "$M2/.flarmony")" = "$M2/.flarmony-state" ]'
ok "… ~/.cc-locks points at it too"                        '[ -L "$M2/.cc-locks" ] && [ "$(readlink "$M2/.cc-locks")" = "$M2/.flarmony-state" ]'
ok "… ~/flarmony stays, ~/cc-sched still a link"           '[ -d "$M2/flarmony" ] && [ ! -L "$M2/flarmony" ] && [ -L "$M2/cc-sched" ]'
check "… projects.conf: pa's line, the rest kept"          0 '^pa \| 2 \| ~/pa \| \.flarmony-reports \| - \| - \| 56000-56010 \| not moved$' cat "$M2/flarmony/projects.conf"
check "… pb's line"                                        0 '^pb \| 2 \| ~/pb \| \.flarmony-reports \| - \| - \| - \| moved in 2\.0\.0$' cat "$M2/flarmony/projects.conf"
check "… its comments: the state path"                     0 '^# name   the word in ~/\.flarmony-state/heavy\.lock/owner\.txt$' cat "$M2/flarmony/projects.conf"
check "… policy.conf values kept"                          0 '^REVIEWER_LABELS="pa=PA pb=PB"$' cat "$M2/flarmony/policy.conf"
check "… the start prompt names the new state"             0 '^Watch ~/\.flarmony-state/events\.log$' cat "$M2/flarmony/rollout/pa/start_prompt.txt"
check "… the dispatch job logs to the new state"           0 "<string>$M2/\.flarmony-state/dispatch\.log</string>" cat "$M2/Library/LaunchAgents/local.flarmony.dispatch.plist"
check "… pa still gets .cc-reports"                        0 '^Read \.cc-reports/next_prompt\.md' m2 _render pa headless_prompt.txt
check "… pb still gets .flarmony"                          0 '\.flarmony/next_prompt\.md' m2 _render pb headless_prompt.txt
check "… the migration task: to .flarmony-reports"         0 'the old folder to `\.flarmony-reports`' cat "$M2/flarmony/rollout/pb/migration_task.md"
check "… the reviewer prompt: the state mount"             0 'its state ~/mnt/\.flarmony-state\. ' cat "$M2/flarmony/rollout/pa/reviewer_prompt.md"
check "… its label"                                        0 'like "PA Reviewer - 3 - 14\.11\.2026"' cat "$M2/flarmony/rollout/pa/reviewer_prompt.md"
check "… R: .flarmony-reports, else .cc-reports"           0 'reports folder: ~/mnt/pa/\.flarmony-reports, or ~/mnt/pa/\.cc-reports while' cat "$M2/flarmony/rollout/pa/reviewer_prompt.md"
check "… no new message: the 2.0.0 one points at the task" 0 '^1$' grep -c "Flarmony'ye geçiş" "$M2/pa/.cc-reports/INBOX.md"
ok "… none for pb"                                         '[ ! -f "$M2/pb/.flarmony/INBOX.md" ]'
check "… MIGRATED logged"                                  0 ' MIGRATED from=2\.0\.0 version=[0-9]+\.[0-9]+\.[0-9]+' cat "$M2/.flarmony-state/events.log"
check "… the older events kept"                            0 'MIGRATED from=cc-sched to=flarmony version=2\.0\.0' cat "$M2/.flarmony-state/events.log"
absent "… doctor: the state is in its place"                'state still in' m2 doctor
check "… doctor: the links"                                0 'old names kept as links \(~/cc-sched, ~/\.cc-locks, ~/\.flarmony\)' m2 doctor
check "migrate again changes nothing"                      0 '^MIGRATED' m2 migrate
ok "… the links stay"                                      '[ -L "$M2/.flarmony" ] && [ "$(readlink "$M2/.cc-locks")" = "$M2/.flarmony-state" ] && [ -d "$M2/.flarmony-state" ]'
absent "… projects.conf renamed once"                       'flarmony-reports-reports|flarmony-state-state' cat "$M2/flarmony/projects.conf" "$M2/flarmony/rollout/pa/start_prompt.txt"
check "--finish counts .cc-reports and .flarmony"          2 'not yet: pa\(\.cc-reports\) pb\(\.flarmony\)' m2 migrate --finish
mv "$M2/pa/.cc-reports" "$M2/pa/.flarmony-reports"; mv "$M2/pb/.flarmony" "$M2/pb/.flarmony-reports"
printf '## Executor scheduling\nState: ~/.flarmony/heavy.lock\n' > "$M2/pa/CLAUDE.md"
check "--finish: a CLAUDE.md that names ~/.flarmony"       2 'not yet: pa\(CLAUDE\.md\)' m2 migrate --finish
cp "$M2/flarmony/rollout/pa/CLAUDE_section.md" "$M2/pa/CLAUDE.md"
check "--finish once they have moved"                      0 '^FINISHED' m2 migrate --finish
ok "… every link is gone, the state stays"                 '[ ! -e "$M2/.flarmony" ] && [ ! -e "$M2/.cc-locks" ] && [ ! -e "$M2/cc-sched" ] && [ -d "$M2/.flarmony-state" ] && [ ! -e "$M2/flarmony/bin/cc-sched-mnt" ]'
check "… and is still found"                               0 'MIGRATE-FINISHED' m2 events

echo "== migrate refuses, before stopping anything, when a folder is in the way"
M3="$T/m3"; mkdir -p "$M3/flarmony" "$M3/.flarmony" "$M3/.flarmony-state" "$M3/Library/LaunchAgents"
cp -R "$ROOT/bin" "$ROOT/lib" "$M3/flarmony/"; : > "$M3/flarmony/projects.conf"; : > "$M3/Library/LaunchAgents/local.flarmony.dispatch.plist"
m3() { env -u FLARMONY_STATE_DIR -u FLARMONY_CONF_DIR HOME="$M3" FLARMONY_LAUNCHCTL=false FLARMONY_PKILL=false \
  FLARMONY_LAUNCH_AGENTS="$M3/Library/LaunchAgents" FLARMONY_APP_BUILD=/bin/true "$M3/flarmony/bin/flarmony" "$@"; }
check "~/.flarmony and ~/.flarmony-state both folders"     2 'both ~/\.flarmony and ~/\.flarmony-state exist' m3 migrate
absent "… nothing stopped"                                  'stopped' m3 migrate
ok "… nothing moved"                                       '[ -d "$M3/.flarmony" ] && [ ! -L "$M3/.flarmony" ] && [ -f "$M3/Library/LaunchAgents/local.flarmony.dispatch.plist" ]'
rmdir "$M3/.flarmony-state"; mkdir -p "$M3/.cc-locks"
check "~/.flarmony and ~/.cc-locks both folders"           2 'both ~/\.flarmony and ~/\.cc-locks are folders' m3 migrate
ok "… nothing moved"                                       '[ -d "$M3/.cc-locks" ] && [ ! -L "$M3/.cc-locks" ] && [ ! -e "$M3/.flarmony-state" ]'

echo "== scheduled reviewer runs: ids per day, the next run's name"
R1="$(at $(( WEEK + 22 * 3600 + 1020 )) reviewer start letswork)"
R2="$(at $(( WEEK + 23 * 3600 + 1020 )) reviewer start letswork)"
R3="$(at $(( WEEK + 86400 + 1020 )) reviewer start letswork)"
check "first run of the day (22:17)"                       0 '^run_id\|LW Reviewer - 1 - 16\.11\.2026$' printf '%s\n' "$R1"
check "… the next one is the same day (23:17)"             0 '^next_name\|LW Reviewer - 2 - 16\.11\.2026$' printf '%s\n' "$R1"
check "… counted on"                                       0 '^run_id\|LW Reviewer - 2 - 16\.11\.2026$' printf '%s\n' "$R2"
check "after 23:00 the next run is the first of tomorrow"  0 '^next_name\|LW Reviewer - 1 - 17\.11\.2026$' printf '%s\n' "$R2"
check "a new day starts at 1"                              0 '^run_id\|LW Reviewer - 1 - 17\.11\.2026$' printf '%s\n' "$R3"
check "… at 00:17 the next is 02:17, same day"             0 '^next_name\|LW Reviewer - 2 - 17\.11\.2026$' printf '%s\n' "$R3"
check "label from REVIEWER_LABELS (qrdump → QR)"           0 '^run_id\|QR Reviewer - 1 - ' cs reviewer start qrdump
check "no label: the name in capitals"                     0 '^run_id\|GAMMA Reviewer - 1 - ' cs reviewer start gamma
check "reviewer end"                                        0 '^ENDED QR Reviewer - 1 - ' cs reviewer end qrdump "reviewed K43 | queued K44"
check "brief: the last run with its summary (| made /)"    0 '^rv\|qrdump\|QR Reviewer - 1 - [0-9.]+\|[0-9]+\|[0-9]+\|reviewed K43 / queued K44$' cs brief
check "… REVIEWER-START / END logged"                      0 'REVIEWER-END project=qrdump run=1' cat "$LOGF"
check "allowed from a mounted view"                        0 '^run_id\|' env FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_STATE_DIR="$T/mnt/.flarmony-state" FLARMONY_CONF_DIR="$T/mnt/flarmony-conf" "$CS" reviewer start qrdump

echo "== messages from the app: INBOX.md, the MESSAGES verdict, starting the reviewer at once"
reset
GI="$HOME/gm/.flarmony-reports"; rm -f "$GI/INBOX.md" "$GI/ASK_DENIZ.md"
export FLARMONY_SECRETS="$T/secrets"
O1="$(cs msg add gamma "Ne durumdayız?")"
check "msg add: the first message is M1"                   0 '^ADDED\|M1$' printf '%s\n' "$O1"
dump msg-add printf '%s\n' "$O1"   # macapp/Tests: what the app reads after sending a message
check "… no API trigger yet: NOT-SET"                      0 '^NOT-SET$' printf '%s\n' "$O1"
check "… INBOX.md heading with date, time and open"        0 '^## M1 · 20[0-9]{2}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2} · open$' cat "$GI/INBOX.md"
check "… Deniz's line"                                      0 '^\*\*Deniz:\*\* Ne durumdayız\?$' cat "$GI/INBOX.md"
check "… MSG-ADDED logged"                                  0 'MSG-ADDED project=gamma id=M1' cat "$LOGF"
check "msg list"                                            0 '^M\|gamma\|M1\|20[0-9-]+ [0-9:]+\|open\|Ne durumdayız\?\|$' cs msg list gamma
check "review: MESSAGES m=M1"                               0 '^verdict\|MESSAGES m=M1$' cs review gamma
check "… messages_open line"                                0 '^messages_open\|M1$' cs review gamma
sed -i.bak 's/^## M1 \(.*\) · open$/## M1 \1 · read/' "$GI/INBOX.md"; rm -f "$GI/INBOX.md.bak"
absent "a read message is no longer a verdict"              'MESSAGES' cs review gamma
python3 - "$GI/INBOX.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read().replace(" · read\n", " · answered\n").replace("**Reply:**\n", "**Reply:** L57 bitti.\n\n- sırada iş yok\n- Q33 seni bekliyor\n\n")
open(p, "w").write(s)
PY
check "an answered reply keeps its lines (\\n), no trailing ones" 0 '^M\|gamma\|M1\|[^|]*\|answered\|Ne durumdayız\?\|L57 bitti\.\\n\\n- sırada iş yok\\n- Q33 seni bekliyor$' cs msg list gamma
O2="$(cs msg add gamma "Yeni plan")"
check "the next message is M2"                              0 '^ADDED\|M2$' printf '%s\n' "$O2"
check "… a text ending in n keeps it"                       0 '^M\|gamma\|M2\|[^|]*\|open\|Yeni plan\|$' cs msg list gamma
check "msg add from a mounted view: refused"                2 'only Deniz' env FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_STATE_DIR="$T/mnt/.flarmony-state" FLARMONY_CONF_DIR="$T/mnt/flarmony-conf" "$CS" msg add qrdump x
check "msg add for a project without a reports folder"      2 'no reports folder' env FLARMONY_CONF_DIR="$FLARMONY_CONF_DIR" sh -c "mv '$GI' '$GI.x'; '$CS' msg add gamma hi; rc=\$?; mv '$GI.x' '$GI'; exit \$rc"
# 3.0.66 (a field case, 3 Dec 2026): macOS hands the app's words over decomposed (ü = u + U+0308); a reviewer's search
# for the owner's line found nothing and the reply was lost. Text from the app is composed; the reply goes by the id.
cat > "$T/fakeiconv" <<'EOF'
#!/bin/bash
[ "$*" = "-f UTF-8-MAC -t UTF-8" ] || exit 1
exec python3 -c 'import sys, unicodedata; sys.stdout.buffer.write(unicodedata.normalize("NFC", sys.stdin.buffer.read().decode("utf-8")).encode("utf-8"))'
EOF
chmod +x "$T/fakeiconv"
DEC=$'Bitti mi tu\xcc\x88m is\xcc\xa7ler ? I\xcc\x87yi'
cp "$GI/INBOX.md" "$T/inbox.keep"
check "msg add: the app's decomposed words are composed"   0 '^ADDED\|M3$' env FLARMONY_ICONV="$T/fakeiconv" "$CS" msg add gamma "$DEC"
check "… in INBOX.md as typed (tüm işler, İyi)"            0 '^\*\*Deniz:\*\* Bitti mi tüm işler \? İyi$' cat "$GI/INBOX.md"
check "lessons add: composed too"                           0 '^ADDED$' env FLARMONY_ICONV="$T/fakeiconv" "$CS" lessons add gamma "$DEC"
check "… in lessons.log"                                    0 '\|gamma\|Bitti mi tüm işler \? İyi$' tail -n 1 "$FLARMONY_STATE_DIR/lessons.log"
check "an iconv that fails: the text as it came"            0 "^Bitti mi tu$(printf '\xcc\x88')m" sh -c "printf '%s' '$DEC' | FLARMONY_ICONV=false '$CS' _nfc"
if [ "$(uname)" = Darwin ]; then
  check "macOS's own iconv composes (UTF-8-MAC)"            0 '^Bitti mi tüm işler \? İyi$' sh -c "printf '%s' '$DEC' | '$CS' _nfc"
else
  check "Linux: the text as it came"                        0 "^Bitti mi tu$(printf '\xcc\x88')m" sh -c "printf '%s' '$DEC' | '$CS' _nfc"
fi
check "… already composed text stays the same"             0 '^Ne durumdayız\? çğış ÇĞİŞ$' sh -c "printf 'Ne durumdayız? çğış ÇĞİŞ' | FLARMONY_ICONV='$T/fakeiconv' '$CS' _nfc"
cp "$T/inbox.keep" "$GI/INBOX.md"
python3 - "$GI/INBOX.md" "$DEC" <<'PY'
import sys
p, dec = sys.argv[1], sys.argv[2]
s = open(p, encoding="utf-8").read().replace(" · open\n**Deniz:** Yeni plan", " · read\n**Deniz:** " + dec + "\n\n**Deniz:** Yeni plan", 1)
s = s.replace("**Deniz:** " + dec + "\n\n**Deniz:** Yeni plan", "**Deniz:** " + dec + "\n**Reply:**\n\n## M3 · 2026-12-03 00:20 · open\n**Deniz:** Yeni plan", 1)
open(p, "w", encoding="utf-8").write(s)
PY
check "set up: M2 read with Deniz's decomposed words, M3 open" 0 '^M\|gamma\|M2\|[^|]*\|read\|Bitti mi tu' cs msg list gamma
check "review: messages_noreply names M2"                   0 '^messages_noreply\|M2$' cs review gamma
check "msg reply: by the id (m2 too), the text on stdin"   0 '^REPLIED\|M2$' sh -c "printf 'Evet, bitti.\n\n- test: flutter run\n## not a heading\n**Reply:** not a field\n\n' | '$CS' msg reply gamma m2"
check "… heading answered"                                  0 '^## M2 · .* · answered$' cat "$GI/INBOX.md"
check "… its lines, none starting a message or a field"    0 '^M\|gamma\|M2\|[^|]*\|answered\|Bitti mi tu[^|]*\|Evet, bitti\.\\n\\n- test: flutter run\\n ## not a heading\\n \*\*Reply:\*\* not a field$' cs msg list gamma
check "… M3 after it, still open"                           0 '^M\|gamma\|M3\|2026-12-03 00:20\|open\|Yeni plan\|$' cs msg list gamma
check "… an empty line before M3's heading"                 0 '^$' sh -c "grep -B1 '^## M3 ' '$GI/INBOX.md' | head -n 1"
check "… M1's reply as it was"                              0 '^M\|gamma\|M1\|[^|]*\|answered\|Ne durumdayız\?\|L57 bitti\.' cs msg list gamma
check "… MSG-REPLIED logged"                                0 'MSG-REPLIED project=gamma id=M2' cat "$LOGF"
check "… messages_noreply empty"                            0 '^messages_noreply\|-$' cs review gamma
check "a second reply takes the first one's place"         0 '^REPLIED\|M2$' sh -c "printf 'İkinci' | '$CS' msg reply gamma M2"
check "… only it"                                           0 '^M\|gamma\|M2\|[^|]*\|answered\|[^|]*\|İkinci$' cs msg list gamma
check "an empty reply: refused"                             2 'empty reply' sh -c "printf '  \n\n' | '$CS' msg reply gamma M2"
check "the reply on the command line: refused"              2 'on stdin' sh -c "printf x | '$CS' msg reply gamma M2 hello"
check "no such message"                                     2 'no message M9' sh -c "printf x | '$CS' msg reply gamma M9"
check "a bad id"                                            2 'usage' sh -c "printf x | '$CS' msg reply gamma Q2"
check "a reviewer run that took M3 in and left no reply"    0 '^ENDED ' sh -c "'$CS' reviewer start gamma > /dev/null; sed -i.bak 's/^\(## M3 .*\) · open$/\1 · read/' '$GI/INBOX.md'; rm -f '$GI/INBOX.md.bak'; '$CS' reviewer end gamma 'did M3'"
check "… M3 stays read (not answered)"                      0 '^## M3 · .* · read$' cat "$GI/INBOX.md"
check "… MSG-REPLY-MISSING retry"                           0 'MSG-REPLY-MISSING project=gamma id=M3 action=retry' cat "$LOGF"
check "… its reviewer starts again (pending)"               0 '^pending=1$' cat "$FLARMONY_STATE_DIR/reviewer/gamma.fire"
cs _reviewer-local-ended gamma 0 > /dev/null
ok "… the same run's process end: once per run"            '[ "$(events MSG-REPLY-MISSING)" = 1 ]'
check "… the next review: messages_noreply M3, a full run"  0 '^messages_noreply\|M3$' cs review gamma
absent "… never a quick one"                                '^quick\|yes' cs review gamma
python3 - "$GI/INBOX.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read().replace(" · read\n**Deniz:** Yeni plan", " · answered\n**Deniz:** Yeni plan", 1)
open(p, "w", encoding="utf-8").write(s)
PY
check "the retry run marks it answered and writes nothing"  0 '^ENDED ' sh -c "'$CS' reviewer start gamma > /dev/null; '$CS' reviewer end gamma 'again'"
check "… now noreply"                                       0 '^## M3 · .* · noreply$' cat "$GI/INBOX.md"
check "… MSG-REPLY-MISSING gave-up"                         0 'MSG-REPLY-MISSING project=gamma id=M3 action=gave-up' cat "$LOGF"
check "… no further start for it"                           0 '^messages_noreply\|-$' cs review gamma
check "a reply still lands later"                           0 '^REPLIED\|M3$' sh -c "printf 'Şimdi tamam' | '$CS' msg reply gamma M3"
cs reviewer start gamma > /dev/null; cs reviewer end gamma "fine" > /dev/null
ok "… and the next run end leaves it"                      '[ "$(events MSG-REPLY-MISSING)" = 2 ]'
cp "$T/inbox.keep" "$GI/INBOX.md"; kv_del_noreply="$FLARMONY_STATE_DIR/reviewer/gamma.fire"
sed -i.bak '/^noreply_/d; s/^pending=.*/pending=/' "$kv_del_noreply"; rm -f "$kv_del_noreply.bak"
FU="https://api.anthropic.com/v1/claude_code/routines/trig_01ABCdef/fire"
check "fire-setup: a wrong URL is refused"                  2 'Fire URL looks like' sh -c "printf 'tok\n' | '$CS' reviewer fire-setup gamma https://example.com/fire"
check "fire-setup: no token is refused"                     2 'no token' sh -c "printf '\n' | '$CS' reviewer fire-setup gamma '$FU'"
check "fire-setup"                                          0 '^FIRE-SET gamma$' sh -c "printf 'sk-ant-oat01-abc_DEF\n' | '$CS' reviewer fire-setup gamma '$FU'"
check "… the token file is 0600 (outside the mounted folders)" 0 '^-rw-------' ls -l "$FLARMONY_SECRETS/fire_gamma.token"
check "fire-setup from a mounted view: refused"             2 'mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_STATE_DIR="$T/mnt/.flarmony-state" FLARMONY_CONF_DIR="$T/mnt/flarmony-conf" "$CS" reviewer fire-setup qrdump "$FU"
cat > "$T/fakecurl" <<'EOF'
#!/bin/bash
printf '%s\n' "$@" > "$FAKE_CURL_ARGS"
cat > "$FAKE_CURL_STDIN"
printf '%s\n%s' "${FAKE_CURL_BODY:-{\"type\": \"routine_fire\", \"claude_code_session_id\": \"session_01X\", \"claude_code_session_url\": \"https://claude.ai/code/session_01X\"\}}" "${FAKE_CURL_CODE:-200}"
EOF
chmod +x "$T/fakecurl"
export FLARMONY_CURL="$T/fakecurl" FAKE_CURL_ARGS="$T/curl.args" FAKE_CURL_STDIN="$T/curl.stdin"
O3="$(cs msg add gamma "Q33 için A")"
check "msg add with the trigger set: FIRED with the session" 0 '^FIRED\|https://claude.ai/code/session_01X$' printf '%s\n' "$O3"
check "… POST to the Fire URL"                              0 "^$FU\$" cat "$T/curl.args"
check "… with the beta header"                              0 '^anthropic-beta: experimental-cc-routine-2026-04-01$' cat "$T/curl.args"
check "… the token only on stdin (curl config)"             0 '^header = "Authorization: Bearer sk-ant-oat01-abc_DEF"$' cat "$T/curl.stdin"
absent "… never on curl's command line"                     'sk-ant-oat01' cat "$T/curl.args"
check "… the text only points to INBOX.md"                  0 'INBOX.md' cat "$T/curl.args"
check "… REVIEWER-FIRED logged"                             0 'REVIEWER-FIRED project=gamma' cat "$LOGF"
check "a second message within 2 minutes waits"             0 '^PENDING\|just-fired$' sh -c "'$CS' msg add gamma again | tail -n 1"
FC="$FLARMONY_STATE_DIR/reviewer/gamma.fire"
sed -i.bak 's/^fired=.*/fired=1/; s/^auto=.*/auto=1/' "$FC"; rm -f "$FC.bak"
check "reviewer start (a run begins)"                       0 '^run_id\|GAMMA Reviewer - ' cs reviewer start gamma
check "a message while it runs: PENDING busy"               0 '^PENDING\|busy$' sh -c "'$CS' msg add gamma 'one more' | tail -n 1"
check "a second reviewer start while one runs: busy"        0 '^busy\|GAMMA Reviewer - [0-9]+ - [0-9.]+ started [0-9]+s ago' cs reviewer start gamma
absent "… and no run_id"                                    '^run_id' cs reviewer start gamma
check "brief: fire set, pending, reviewer busy"             0 '^fire\|gamma\|1\|1\|[0-9]+\|1\|cloud$' cs brief
dump brief cs brief
# W2 (3.0.78): what the app reads, in one call
dump snapshot cs snapshot
dump motors cs motors --records   # M5: the motors and the roles, for the apps' parsers
check "snapshot: its sections, in order"                    0 '^@@flarmony @@brief @@projects @@progress @@events @@asks @@motors @@watch @@end $' bash -c "'$CS' snapshot | grep '^@@' | sed 's/ .*//' | uniq | tr '\n' ' '"
check "… brief's exit status"                              0 '^@@brief 0$' cs snapshot
check "… a section for each project's progress"            0 '^@@progress gamma$' cs snapshot
check "… brief as brief prints it"                         0 '^$' bash -c "diff <(FLARMONY_NOW=$(date +%s) '$CS' snapshot | awk '/^@@brief/ { f = 1; next } /^@@/ { f = 0 } f') <(FLARMONY_NOW=$(date +%s) '$CS' brief)"
check "… from a mounted view too (a cloud reviewer, the app on Windows)" 0 '^@@end$' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" snapshot
check "… the motors and each project's roles (M5)"         0 '^R\|gamma\|claude\|claude\|' bash -c "'$CS' snapshot | awk '/^@@motors/ { f = 1; next } /^@@/ { f = 0 } f'"
printf '#!/bin/sh\necho "$*" >> "%s/snapclaude.log"\ncase "$1" in --help) printf "  --session-id\\n  --settings\\n  auth  Manage authentication\\n" ;; auth) echo "{}" ;; esac\nexit 0\n' "$T" > "$T/snapclaude"; chmod +x "$T/snapclaude"
absent "… their logins as last checked: claude auth status not run for it" '^auth' sh -c "FLARMONY_CLAUDE='$T/snapclaude' '$CS' snapshot > /dev/null; cat '$T/snapclaude.log'"
check "… doctor does run it"                               0 '^auth status$' sh -c "FLARMONY_CLAUDE='$T/snapclaude' '$CS' doctor > /dev/null; cat '$T/snapclaude.log'"
check "brief: the last messages"                            0 '^msg\|gamma\|M1\|' cs brief
check "brief: backlog counts"                               0 '^bl\|gamma\|[0-9]+\|[0-9]+$' cs brief
F0="$(events REVIEWER-FIRED)"
cs dispatch > /dev/null
ok "dispatch does not fire while the reviewer runs"         '[ "$(events REVIEWER-FIRED)" = "$F0" ]'
cs reviewer end gamma "answered M1" > /dev/null
cs dispatch > /dev/null
ok "dispatch fires the waiting message once the run ended"  '[ "$(events REVIEWER-FIRED)" -gt "$F0" ]'
check "… pending cleared"                                   0 '^fire\|gamma\|1\|0\|' cs brief
sed -i.bak 's/^fired=.*/fired=1/; s/^auto=.*/auto=1/' "$FC"; rm -f "$FC.bak"
check "a rejected fire: FIRE-FAILED with the HTTP code"     1 '^FIRE-FAILED\|401\|' env FAKE_CURL_CODE=401 FAKE_CURL_BODY='{"error": "invalid token"}' "$CS" reviewer fire gamma
check "… REVIEWER-FIRE-FAILED logged"                       0 'REVIEWER-FIRE-FAILED project=gamma http=401' cat "$LOGF"
check "reviewer fire from a mounted view: refused"          2 'mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_STATE_DIR="$T/mnt/.flarmony-state" FLARMONY_CONF_DIR="$T/mnt/flarmony-conf" "$CS" reviewer fire qrdump
check "fire-setup --remove"                                 0 '^FIRE-REMOVED gamma$' cs reviewer fire-setup gamma --remove
check "… then NOT-SET"                                      2 '^NOT-SET$' cs reviewer fire gamma
unset FLARMONY_CURL FAKE_CURL_ARGS FAKE_CURL_STDIN
rm -f "$GI/INBOX.md"

echo "== local time (fixed +03:00) and weeks"
for e in 1794819600 1794787200 0 951782400 1830297599 1835395200 1709208000 1893456000; do
  want="$(TZ=Etc/GMT-3 date -r "$e" +'%d.%m %H:%M' 2>/dev/null || TZ=Etc/GMT-3 date -d "@$e" +'%d.%m %H:%M')"
  check "fmt_local $e = $want"                             0 "^$want\$" cs _fmt "$e"
done
check "week start of Mon 12:00 is Mon 00:00"               0 "^$WEEK\$" cs _week "$DAY"
check "Sun 23:59:59 belongs to the previous week"          0 "^$(( WEEK - 604800 ))\$" cs _week $(( WEEK - 1 ))

echo "== the state of each project and what needs Deniz (brief st| and att|)"
reset
GR="$HOME/gm/.flarmony-reports"
rm -f "$GR/ASK_DENIZ.md" "$GR/next_prompt.md"; rm -rf "$GR/queue"
check "interactive, no session and no tick: nosession"      0 '^st\|gamma\|nosession$' cs brief
check "… something for Deniz"                               0 '^att\|orange\|nosession\|gamma$' cs brief
check "the launchd job missing: for Deniz"                  0 '^att\|orange\|dispatch\|-\|missing$' cs brief
cs mode gamma off > /dev/null
check "off"                                                 0 '^st\|gamma\|off$' cs brief
absent "… nothing for Deniz about gamma"                    '^att\|[a-z]+\|[a-z]+\|gamma' cs brief
cs mode gamma headless > /dev/null
check "headless without work: idle"                         0 '^st\|gamma\|idle$' cs brief
printf '# Task G1\nbody\n# end of prompt\n' > "$GR/next_prompt.md"
check "a prompt waiting: queued, starts next"               0 '^st\|gamma\|queued\|1\|next$' cs brief
cs budget stop > /dev/null
check "… budget stop: queued for the budget"                0 '^st\|gamma\|queued\|1\|budget$' cs brief
check "… the budget is shown to Deniz"                      0 '^att\|info\|budget\|-\|stop$' cs brief
cs budget normal > /dev/null
absent "… normal budget: not shown"                         '^att\|info\|budget' cs brief
cs task start gamma G1 > /dev/null
check "working: the task and for how long"                  0 '^st\|gamma\|working\|G1\|[0-9]+$' cs brief
cs task done gamma G1 > /dev/null; rm -f "$GR/next_prompt.md"
mkdir -p "$FLARMONY_STATE_DIR/runs/gamma"; echo 3 > "$FLARMONY_STATE_DIR/runs/gamma/fails"
check "headless runs failing at once: failing"              0 '^st\|gamma\|failing\|3$' cs brief
check "… red for Deniz"                                     0 '^att\|red\|failing\|gamma\|3$' cs brief
rm -f "$FLARMONY_STATE_DIR/runs/gamma/fails"
printf '# Ask Deniz — gamma\n\n## Q1 · 2026-11-16 · G1 · open\n**Question:** Which one?\n' > "$GR/ASK_DENIZ.md"
check "an open question: asks"                              0 '^st\|gamma\|asks\|1$' cs brief
check "… all open questions in one line for Deniz"          0 '^att\|amber\|asks\|-\|1\|1$' cs brief
printf 'until=%s\nsince=%s\nproject=gamma\nmessage=limit\n' $(( $(date -u +%s) + 3600 )) "$(date -u +%s)" > "$FLARMONY_STATE_DIR/usage_hold"
check "Claude's usage limit: limit until"                   0 '^st\|gamma\|limit\|[0-9]+$' cs brief
check "… for Deniz"                                         0 '^att\|orange\|limit\|-\|[0-9]+$' cs brief
rm -f "$FLARMONY_STATE_DIR/usage_hold" "$GR/ASK_DENIZ.md"

# 3.0.107 (the owner, 10 Dec 2026): a task's report said "blocked (permission P11)" after its reviewer had accepted it;
# the two queued tasks that depended on it waited for hours, the card said "2 görev hazır; birkaç dakika içinde başlar" and
# "Şimdi başlat" said "sırada iş yok", and every reviewer turn ended at once (backlog-waiting)
echo "== 3.0.107: a queue that waits for another task says so; a task its reviewer accepted counts as done"
mkdir -p "$GR/queue"
printf '# Task G5 — blocked on a file write\n\nStatus: blocked (permission P11)\n' > "$GR/task_G5.md"; old_touch "$GR/task_G5.md"
printf 'G1\n' > "$GR/REVIEWED"
printf '# Task G6 — needs G5\n# depends: G5\nbody\n# end of prompt\n' > "$GR/queue/50_G6.md"
printf '# Task G7 — needs G6\n# depends: G6\nbody\n# end of prompt\n' > "$GR/queue/60_G7.md"
check "tick: not a bare IDLE: the task it waits for, which nobody will finish" 0 '^IDLE reason=depends on=G5 file=50_G6\.md stuck=1 interval=[0-9]+$' cs tick gamma --dispatch
check "… on its TICK line"                                  0 'TICK project=gamma directive=IDLE interval=[0-9]+ reason=depends on=G5 file=50_G6\.md stuck=1$' cat "$LOGF"
check "… QUEUE-WAIT as before (3.0.16)"                     0 'QUEUE-WAIT project=gamma file=50_G6\.md reason=depends on=G5$' cat "$LOGF"
check "brief: queued, stuck on G5 (not \"ready, starts within minutes\")" 0 '^st\|gamma\|queued\|2\|stuck\|G5$' cs brief
check "review: deps_stuck names the prompt and its task (G6 is queued: G7 is not stuck)" 0 '^deps_stuck\|50_G6\.md:G5$' cs review gamma
check "… a full run"                                        0 '^quick\|no' cs review gamma
check "Şimdi başlat says what it waits for and calls the reviewer" 1 '^gamma: IDLE reason=depends on=G5 file=50_G6\.md stuck=1 interval=[0-9]+ reviewer=none$' cs dispatch --now gamma
cs dispatch --now gamma > "$T/dnd.out" 2>&1
dump dispatch-now-deps cat "$T/dnd.out"   # macapp/Tests: what "Şimdi başlat" says when the queue waits for a task
printf 'x t=%s REVIEW-OUTCOME project=gamma task=G5 result=accepted run=3\n' "$(date -u +%s)" >> "$LOGF"
absent "accepted by its reviewer: no longer stuck"          '^deps_stuck\|[^-]' cs review gamma
check "… and taken, whatever its report says"               0 '^TAKE ' cs tick gamma --dispatch
check "… it is G6"                                          0 '^# Task G6' cat "$GR/next_prompt.md"
check "the brief: a task G6 waits for that is in next_prompt.md is not stuck" 0 '^st\|gamma\|queued\|2\|next$' cs brief
rm -f "$GR/next_prompt.md"
printf 'x t=%s REVIEW-OUTCOME project=gamma task=G6 result=accepted run=3\n' "$(date -u +%s)" >> "$LOGF"
printf 'x t=%s REVIEW-OUTCOME project=gamma task=G6 result=rejected run=4\n' "$(date -u +%s)" >> "$LOGF"
check "the reviewers' latest word counts: G6 rejected after it was accepted" 0 '^IDLE reason=depends on=G6 file=60_G7\.md stuck=1 ' cs tick gamma --dispatch
check "brief: waiting on G6"                                0 '^st\|gamma\|queued\|1\|stuck\|G6$' cs brief
sed -i.bak '/ task=G6 result=/d' "$LOGF"; rm -f "$LOGF.bak"
printf 'x t=%s REVIEW-OUTCOME project=gamma task=G6 result=accepted run=3\n' "$(( $(date -u +%s) - 90 * 86400 ))" > "$LOGF.old"
check "an acceptance in the rotated lines (events.log.old) counts too" 0 '^TAKE ' cs tick gamma --dispatch
check "… it is G7"                                          0 '^# Task G7' cat "$GR/next_prompt.md"
rm -f "$GR/next_prompt.md" "$GR/task_G5.md" "$GR/REVIEWED" "$LOGF.old"; rm -rf "$GR/queue"
sleep 1; printf 'G1\n' > "$GR/REVIEWED"; sleep 1; mkdir -p "$GR/queue"   # looked at after G1 ended (3.0.143), before G11 did
printf '# Task G11 — blocked, not reviewed yet\n\nStatus: blocked\n' > "$GR/task_G11.md"
printf '# Task G12 — needs G13\n# depends: G13\nbody\n# end of prompt\n' > "$GR/queue/10_G12.md"
printf '# Task G13 — needs G11\n# depends: G11\nbody\n# end of prompt\n' > "$GR/queue/20_G13.md"
check "waiting for a queued task (G13, itself waiting for G11 to be reviewed): not stuck" 0 '^IDLE reason=depends on=G13 file=10_G12\.md interval=' cs tick gamma --dispatch
check "… the brief: deps on G13"                            0 '^st\|gamma\|queued\|2\|deps\|G13$' cs brief
check "… nothing stuck for the review (G11 is to review)"   0 '^deps_stuck\|-$' cs review gamma
rm -rf "$GR/queue"; rm -f "$GR/task_G11.md"; mkdir -p "$GR/queue"
printf '# Task G14 — half written\nbody\n' > "$GR/queue/10_G14.md"
check "a prompt still being written: IDLE says so"          0 '^IDLE reason=writing file=10_G14\.md interval=' cs tick gamma --dispatch
rm -f "$GR/queue/10_G14.md"
printf '# Task G10\nbody\n# end of prompt\n' > "$GR/queue/10_G10.md"
cs project set gamma cap 1 > /dev/null
printf 'x t=%s TASK-START project=gamma task=G1 prio=2\n' "$(date -u +%s)" >> "$LOGF"
check "the daily cap: IDLE says so"                         0 '^IDLE reason=cap today=[0-9]+ cap=1 interval=' cs tick gamma --dispatch
check "… the brief too"                                     0 '^st\|gamma\|queued\|1\|cap\|1$' cs brief
cs project set gamma cap off > /dev/null
rm -rf "$GR/queue"; rm -f "$GR/REVIEWED"
check "nothing queued: a bare IDLE"                         0 '^IDLE interval=[0-9]+$' cs tick gamma --dispatch
cs mode gamma interactive > /dev/null

echo "== timeline (the app's lanes)"
reset
mkdir -p "$FLARMONY_STATE_DIR/executors" "$L"
TL0=$(( DAY - 3600 ))
cat > "$LOGF" <<EOF
2026-10-01T00:00:00Z t=100 TASK-DONE project=qrdump task=OLD status=done took=10
2026-11-25T10:00:00Z OLD-EVENT project=pa
2026-11-16T08:00:00Z t=$TL0 TASK-START project=qrdump task=K1 prio=2
2026-11-16T08:05:00Z t=$(( TL0 + 300 )) ACQUIRED project=qrdump task=K1 step=build prio=2 waited=120
2026-11-16T08:15:00Z t=$(( TL0 + 900 )) RELEASED project=qrdump task=K1 step=build held=600
2026-11-16T08:30:00Z t=$(( TL0 + 1800 )) TASK-DONE project=qrdump task=K1 status=done took=1800
2026-11-16T08:40:00Z t=$(( TL0 + 2400 )) REVIEWER-START project=qrdump run=3
2026-11-16T08:50:00Z t=$(( TL0 + 3000 )) REVIEWER-END project=qrdump run=3
2026-11-16T08:55:00Z t=$(( TL0 + 3300 )) QUEUE-HELD project=qrdump after=K1 status=incomplete:-x
2026-11-16T08:56:40Z t=$(( TL0 + 3400 )) TASK-START project=letswork task=L1 prio=2
2026-11-16T08:58:20Z t=$(( TL0 + 3500 )) ACQUIRED project=letswork task=L1 step=e2e prio=2 waited=0 holder=[free, behind x]
EOF
printf 'state=working\ntask=L1\n' > "$FLARMONY_STATE_DIR/executors/letswork"
printf 'project=letswork task=L1 step=e2e since=2026-11-16T08:58:20Z token=abc prio=2 max=90 t=%s\n' $(( TL0 + 3500 )) > "$L/owner.txt"
printf '%s|30|0|10|0\n100|1|0|1|0\n' $(( TL0 + 600 )) > "$FLARMONY_STATE_DIR/quota.log"
check "timeline: the window (12 hours)"                     0 "^tl\\|$(( DAY - 43200 ))\\|$DAY\$" at "$DAY" timeline
check "… a finished task"                                   0 "^T\\|qrdump\\|K1\\|$TL0\\|$(( TL0 + 1800 ))\\|done\$" at "$DAY" timeline
check "… the heavy lock held"                               0 "^L\\|qrdump\\|K1\\|build\\|$(( TL0 + 300 ))\\|$(( TL0 + 900 ))\$" at "$DAY" timeline
dump timeline at "$DAY" timeline
check "… the wait for it"                                   0 "^W\\|qrdump\\|K1\\|build\\|$(( TL0 + 180 ))\\|$(( TL0 + 300 ))\$" at "$DAY" timeline
check "… a reviewer run"                                    0 "^V\\|qrdump\\|$(( TL0 + 2400 ))\\|$(( TL0 + 3000 ))\$" at "$DAY" timeline
check "… the queue held"                                    0 "^M\\|qrdump\\|$(( TL0 + 3300 ))\\|held\\|K1\$" at "$DAY" timeline
check "… the task still going"                              0 "^T\\|letswork\\|L1\\|$(( TL0 + 3400 ))\\|-\\|working\$" at "$DAY" timeline
check "… the lock still held"                               0 "^L\\|letswork\\|L1\\|e2e\\|$(( TL0 + 3500 ))\\|-\$" at "$DAY" timeline
check "… Claude's limits"                                   0 "^U\\|$(( TL0 + 600 ))\\|30\\|10\$" at "$DAY" timeline
absent "… nothing older than the window"                    'OLD|^U\|100\|' at "$DAY" timeline
absent "--hours 1 an hour later leaves K1 out"              '^T\|qrdump\|K1' at $(( DAY + 3600 )) timeline --hours 1
check "bad --hours"                                         2 'bad --hours' cs timeline --hours 0
reset

echo "== autopilot: the pilot near Claude's limits"
reset
ln -sfn "$HOME/gm" "$T/mnt/gm"
# no real Keychain or network in the tests: a login that is not there
export FLARMONY_SECURITY="$T/fakesec" FAKE_SEC_FAIL=1 FAKE_SEC_ARGS="$T/sec.args" FLARMONY_CURL="$T/fakecurlq" \
  FAKE_CURL_ARGS="$T/curlq.args" FAKE_CURL_STDIN="$T/curlq.stdin" FAKE_Q_BODY='{}'
QN="$FLARMONY_STATE_DIR/quota.now"
qnow() {  # qnow <read at> <5-hour %> <5-hour reset> <weekly %> <weekly reset>
  mkdir -p "$FLARMONY_STATE_DIR"
  printf 'Q|%s|%s|-|max\nW|five_hour|%s|%s\nW|seven_day|%s|%s\n' "$1" "$1" "$2" "$3" "$4" "$5" > "$QN"
  echo 9999999999 > "$FLARMONY_STATE_DIR/quota.next"
}
check "QUOTA off: the pilot is off"                         0 '^P\|normal\|2\|off$' cs pilot status
printf 'QUOTA=on\n' >> "$FLARMONY_CONF_DIR/policy.conf"
export FLARMONY_CLAUDE_DIR="$T/claude3"; mkdir -p "$T/claude3/projects"
check "no reading yet: no-data, nothing slows down"         0 '^P\|normal\|2\|no-data$' at "$DAY" pilot status
qnow "$DAY" 50 $(( DAY + 7200 )) 40 $(( DAY + 300000 ))
check "50% of the 5-hour window by day: normal"             0 '^P\|normal\|2\|-$' at "$DAY" pilot status
qnow "$DAY" 72 $(( DAY + 7200 )) 40 $(( DAY + 300000 ))
check "72%: one task at a time (near Deniz's 20% reserve)"  0 '^P\|normal\|1\|near-reserve$' at "$DAY" pilot status
qnow "$DAY" 85 $(( DAY + 7200 )) 40 $(( DAY + 300000 ))
check "85% by day: stop, the reserve is Deniz's"            0 '^P\|stop\|2\|reserve$' at "$DAY" pilot status
qnow "$NIGHT" 85 $(( NIGHT + 7200 )) 40 $(( NIGHT + 300000 ))
check "… 85% at night (reserve 5%): one at a time"          0 '^P\|normal\|1\|near-reserve$' at "$NIGHT" pilot status
qnow "$NIGHT" 96 $(( NIGHT + 7200 )) 40 $(( NIGHT + 300000 ))
check "… 96% at night: stop"                                0 '^P\|stop\|2\|reserve$' at "$NIGHT" pilot status
qnow "$DAY" 85 $(( DAY - 60 )) 40 $(( DAY + 300000 ))
check "a window that has reset counts as empty"             0 '^P\|normal\|2\|-$' at "$DAY" pilot status
qnow "$(( DAY - 3600 ))" 85 $(( DAY + 7200 )) 40 $(( DAY + 300000 ))
check "a reading older than 30 minutes: no-data"            0 '^P\|normal\|2\|no-data$' at "$DAY" pilot status
# 3.0.20: the estimate for a window with no reading at all ran 20-44 points high: it never stops everything
printf 'E|five_hour|95.0|rolling|%s\nE|seven_day|40.0|since-reading|%s\n' "$DAY" "$DAY" > "$FLARMONY_STATE_DIR/quota.est"
check "no reading, a rough estimate of 95%: one at a time, no stop (3.0.20)" 0 '^P\|normal\|1\|reserve-est$' at "$DAY" pilot status
printf 'E|five_hour|95.0|since-reading|%s\nE|seven_day|40.0|since-reading|%s\n' "$DAY" "$DAY" > "$FLARMONY_STATE_DIR/quota.est"
check "… from the last reading on: stop"                   0 '^P\|stop\|2\|reserve-est$' at "$DAY" pilot status
qnow "$(( DAY - 7200 ))" 85 $(( DAY + 7200 )) 40 $(( DAY + 300000 ))
check "… but from a reading over an hour old: one at a time (3.0.21)" 0 '^P\|normal\|1\|reserve-est$' at "$DAY" pilot status
qnow "$(( DAY - 3600 ))" 85 $(( DAY + 7200 )) 40 $(( DAY + 300000 ))
rm -f "$FLARMONY_STATE_DIR/quota.est"
qnow "$DAY" 85 $(( DAY + 7200 )) 40 $(( DAY + 300000 ))
printf '# Task G80\nbody\n# end of prompt\n' > "$GP"
check "tick: the pilot's stop pauses new work"              0 '^PAUSED reason=budget-stop ' at "$DAY" tick gamma
check "brief: the pilot line (mode, slots, why, budget, settings)" 0 '^pilot\|stop\|2\|reserve\|stop\|on\|20\|5\|off\|claude$' at "$DAY" brief
check "… queued for the budget"                             0 '^st\|gamma\|queued\|1\|budget$' at "$DAY" brief
check "… shown to Deniz with the reason"                    0 '^att\|info\|pilot\|-\|stop\|reserve$' at "$DAY" brief
check "review: the effective budget"                        0 '^budget\|stop$' at "$DAY" review gamma
check "pilot reserve 10"                                    0 '^RESERVE 10$' cs pilot reserve 10
check "… 85% is now one at a time"                          0 '^P\|normal\|1\|near-reserve$' at "$DAY" pilot status
check "… one slot, free: TAKE"                              0 '^TAKE prio=2 ' at "$DAY" tick gamma
check "bad reserve"                                         2 'usage' cs pilot reserve 90
check "pilot off"                                           0 '^PILOT off$' cs pilot off
check "… nothing slows down"                                0 '^P\|normal\|2\|off$' at "$DAY" pilot status
check "… logged"                                            0 'PILOT-SET on=off' cat "$LOGF"
check "… not from a mounted view"                           2 'not from a mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" pilot on
check "… status from a mounted view"                        0 '^S\|on\|off$' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" pilot status
cs pilot on > /dev/null; cs pilot reserve 20 > /dev/null
# the week: Mon 16 Nov 12:00, the reset Fri 20 Nov 12:00 (4 days left of 7): the pace expects 90 × 3/7 ≈ 38.6%
qnow "$DAY" 10 $(( DAY + 7200 )) 60 $(( DAY + 345600 ))
check "the weekly pace is off by default (this week): normal" 0 '^P\|normal\|2\|-$' at "$DAY" pilot status
check "pilot week on"                                       0 '^WEEK on$' cs pilot week on
check "60% when the pace says 39%: tight, one at a time"    0 '^P\|tight\|1\|week-ahead$' at "$DAY" pilot status
qnow "$DAY" 10 $(( DAY + 7200 )) 45 $(( DAY + 345600 ))
check "45%: a little ahead, one at a time"                  0 '^P\|normal\|1\|week-ahead$' at "$DAY" pilot status
qnow "$DAY" 10 $(( DAY + 7200 )) 15 $(( DAY + 345600 ))
check "15%: behind the pace, one more slot"                 0 '^P\|normal\|3\|week-behind$' at "$DAY" pilot status
qnow "$DAY" 10 $(( DAY + 7200 )) 99 $(( DAY + 345600 ))
check "99% of the week: stop"                               0 '^P\|stop\|2\|week-full$' at "$DAY" pilot status
cs pilot week off > /dev/null
qnow "$DAY" 85 $(( DAY + 7200 )) 40 $(( DAY + 300000 ))
rm -f "$FLARMONY_STATE_DIR/pilot.last"
at "$DAY" dispatch > /dev/null 2>&1
check "dispatch logs the pilot's decision when it changes"  0 'PILOT mode=stop slots=2 why=reserve' cat "$LOGF"
at "$(( DAY + 120 ))" dispatch > /dev/null 2>&1
check "… once"                                              0 '^1$' sh -c "grep -c ' PILOT mode=' '$LOGF'"
rm -f "$GP"

echo "== autopilot: weekly share per project"
reset
qnow "$DAY" 10 $(( DAY + 7200 )) 40 $(( DAY + 300000 ))
printf 'P|seven_day|gamma|3.00|35.0\nP|seven_day|qrdump|1.00|5.0\n' > "$FLARMONY_STATE_DIR/quota.shares"
touch "$FLARMONY_STATE_DIR/quota.shares"
check "pilot share gamma 30"                                0 '^SHARE gamma 30$' cs pilot share gamma 30
check "… in the status"                                     0 '^T\|gamma\|30$' cs pilot status
printf '# Task G81\nbody\n# end of prompt\n' > "$GP"
check "over its share: a P2 prompt waits"                   0 '^PAUSED reason=share ' at "$DAY" tick gamma
check "… brief: queued for the share"                       0 '^st\|gamma\|queued\|1\|share$' at "$DAY" brief
check "… brief: the share and its target"                   0 '^share\|gamma\|30\|35\.0$' at "$DAY" brief
check "… review: the share"                                 0 '^share\|35\.0\|30$' at "$DAY" review gamma
printf '# Task G81\nPriority: P1\nbody\n# end of prompt\n' > "$GP"
check "… a P1 prompt still goes"                            0 '^TAKE prio=1 ' at "$DAY" tick gamma
check "pilot share gamma off"                               0 '^SHARE gamma off$' cs pilot share gamma off
printf '# Task G81\nbody\n# end of prompt\n' > "$GP"
check "… then it goes"                                      0 '^TAKE prio=2 ' at "$DAY" tick gamma
check "bad share"                                           2 'usage' cs pilot share gamma 0
rm -f "$GP"

echo "== autopilot: model and night in the prompt header"
reset
qnow "$DAY" 10 $(( DAY + 7200 )) 40 $(( DAY + 300000 ))
cat > "$T/fake-caf" <<'EOF'
#!/bin/bash
echo "CAF $*" >> "$FAKE_CAF_LOG"
EOF
chmod +x "$T/fake-caf"
export FLARMONY_CAFFEINATE="$T/fake-caf" FAKE_CAF_LOG="$T/caf.log" FLARMONY_CLAUDE="$T/fake-claude" FLARMONY_RUN_SHELL=bash
cs mode gamma headless > /dev/null; : > "$FAKE_LOG"
printf '# Task G82\nModel: Sonnet\nbody\n# end of prompt\n' > "$GP"
check "Model: Sonnet → claude --model sonnet"               0 '^LAUNCHED gamma' cs dispatch --now gamma
wait_run_end gamma
check "… the flag reached claude"                           0 ' --model sonnet( --settings [^ ]+)?$' cat "$FAKE_LOG"
check "… RUN-START says so"                                 0 'RUN-START project=gamma run=[0-9TZ]+ model=sonnet' cat "$LOGF"
for i in 1 2 3 4 5 6 7 8 9 10; do [ -s "$FAKE_CAF_LOG" ] && break; sleep 0.3; done
check "… the Mac kept awake while it ran (caffeinate -i -w)" 0 '^CAF -i -w [0-9]+$' cat "$FAKE_CAF_LOG"
: > "$FAKE_LOG"
printf '# Task G83\nModel: gpt-9\nbody\n# end of prompt\n' > "$GP"
cs dispatch --now gamma > /dev/null; wait_run_end gamma
absent "an unknown model is left out"                       '--model' cat "$FAKE_LOG"
unset FLARMONY_CAFFEINATE FAKE_CAF_LOG FLARMONY_RUN_SHELL; export FLARMONY_CLAUDE="$GUARD/claude"
cs mode gamma interactive > /dev/null
rm -f "$GP"; mkdir -p "$GR/queue"
printf '# Task G84\nWhen: night\nbody\n# end of prompt\n' > "$GR/queue/01_G84.md"
at "$DAY" tick gamma > /dev/null
ok "a night prompt is not promoted by day"                 '[ ! -f "$GP" ] && [ -f "$GR/queue/01_G84.md" ]'
check "… brief: queued for the night"                       0 '^st\|gamma\|queued\|1\|night$' at "$DAY" brief
check "… a day prompt behind it goes first"                 0 '^TAKE ' sh -c "printf '# Task G85\nbody\n# end of prompt\n' > '$GR/queue/02_G85.md'; FLARMONY_NOW=$DAY '$CS' tick gamma"
ok "… G85 promoted, G84 still queued"                      'grep -q "Task G85" "$GP" && [ -f "$GR/queue/01_G84.md" ]'
rm -f "$GP"
check "at night the night prompt goes"                      0 '^TAKE ' at "$NIGHT" tick gamma
ok "… G84 promoted"                                        'grep -q "Task G84" "$GP"'
check "a night prompt as next_prompt.md waits by day"       0 '^PAUSED reason=night ' at "$DAY" tick gamma
rm -f "$GP"; rm -rf "$GR/queue"

echo "== autopilot: runs that never end, things left running"
reset
mkdir -p "$FLARMONY_STATE_DIR/runs/gamma"
sleep 300 & SP=$!
printf 'pid=%s\nts=20261116T080000Z\nstarted=%s\nlog=%s\n' "$SP" $(( DAY - 4 * 3600 )) "$T/x.log" > "$FLARMONY_STATE_DIR/runs/gamma/current"
at "$DAY" dispatch > /dev/null 2>&1
check "a run older than RUN_MAX_MIN (180) is stopped"      0 'RUN-OVERDUE project=gamma run=20261116T080000Z took=14400' cat "$LOGF"
check "… with stop (SIGTERM)"                               0 "RUN-STOP project=gamma pid=$SP" cat "$LOGF"
sleep 0.3
ok "… the process is gone"                                 '! kill -0 $SP 2>/dev/null'
wait "$SP" 2>/dev/null
rm -f "$FLARMONY_STATE_DIR/runs/gamma/current"
check "resident add --stop"                                 0 '^REGISTERED gamma web ' at "$DAY" resident add gamma web --until 30m --stop "touch '$T/stopped'"
at $(( DAY + 1500 )) dispatch > /dev/null 2>&1
ok "… not stopped before its time"                         '[ ! -f "$T/stopped" ]'
at $(( DAY + 2500 )) dispatch > /dev/null 2>&1
check "… stopped 10 minutes after its time"                 0 'RESIDENT-STOP project=gamma what=web' cat "$LOGF"
sleep 1
ok "… its stop command ran"                                '[ -f "$T/stopped" ]'
check "… and it is no longer registered"                    0 '^none$' cs resident list
check "… one without --stop only shows as overdue"          0 '^REGISTERED' at "$DAY" resident add gamma db --until 1m
at $(( DAY + 3600 )) dispatch > /dev/null 2>&1
check "… still there"                                       0 '^gamma db ' cs resident list
cs resident rm gamma db > /dev/null

echo "== autopilot: health"
reset
export FLARMONY_CLAUDE="$T/fake-claude"
mkdir -p "$FLARMONY_STATE_DIR"
qnow "$DAY" 10 $(( DAY + 7200 )) 40 $(( DAY + 300000 ))
check "health: claude found"                                0 '^H\|claude\|ok\|' at "$DAY" health
check "… the limits read recently"                          0 '^H\|quota\|ok\|0 min$' at "$DAY" health
check "… limits not read for hours: a problem"              0 '^H\|quota\|fail\|' at $(( DAY + 9000 )) health
printf '2026-11-16T08:00:00Z t=%s RUN-END project=gamma run=x rc=0 took=900\n' $(( DAY - 600 )) >> "$LOGF"
check "a run today but no token data: the session format may have changed" 0 '^H\|transcripts:gamma\|fail\|' at "$DAY" health
{ printf '2026-11-16T08:00:00Z t=%s RUN-START project=qrdump run=cx1 agent=codex\n' $(( DAY - 900 ))
  printf '2026-11-16T08:00:00Z t=%s RUN-END project=qrdump run=cx1 rc=0 took=600\n' $(( DAY - 300 ))
  printf '2026-11-16T08:00:00Z t=%s RUN-END project=letswork run=f1 rc=2 took=0\n' $(( DAY - 300 )); } >> "$LOGF"
absent "… not for a Codex run (no Claude transcript)"       '^H\|transcripts:qrdump' at "$DAY" health
absent "… nor for a run that failed at once"                '^H\|transcripts:letswork' at "$DAY" health
check "… free disk"                                         0 '^H\|disk\|(ok|fail)\|[0-9]+ GB free$' at "$DAY" health
at $(( DAY + 9000 )) dispatch > /dev/null 2>&1
check "dispatch writes the checks; brief shows the problems" 0 '^att\|orange\|health\|-\|quota\|' at $(( DAY + 9000 )) brief
check "… a mounted view reads the stored checks"            0 '^H\|quota\|fail' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" health
export FLARMONY_CLAUDE="$GUARD/claude"

echo "== autopilot: the test gate"
reset
export FLARMONY_RUN_SHELL=bash
cs mode gamma interactive > /dev/null
check "project gate --set"                                  0 '^exit 3$' cs project gate gamma --set "exit 3"
at "$DAY" task start gamma G90 > /dev/null; at $(( DAY + 60 )) task done gamma G90 > /dev/null
mkdir -p "$GR/queue"; printf '# Task G91\nbody\n# end of prompt\n' > "$GR/queue/01_G91.md"
check "a finished task waits for its gate"                  0 '^HOLD reason=gate |^IDLE ' at $(( DAY + 70 )) tick gamma
ok "… the queue is not promoted"                           '[ ! -f "$GP" ]'
at $(( DAY + 80 )) dispatch > /dev/null 2>&1
wait_gate() { local i=0; while [ "$i" -lt 60 ]; do grep -q "^gate_result=\(pass\|fail\)$" "$FLARMONY_STATE_DIR/executors/gamma" && return 0; sleep 0.5; i=$((i + 1)); done; return 1; }
ok "dispatch runs the gate"                                'wait_gate'
check "… GATE-START and GATE-FAIL"                          0 'GATE-FAIL project=gamma task=G90 rc=3' cat "$LOGF"
absent "… without the heavy lock (unit tests need none)"    'step=gate' cat "$LOGF"
check "… the reviewer gets GATE_FAILED.md"                  0 '^# Test gate failed after G90' cat "$GR/GATE_FAILED.md"
check "… brief: gatefail, red for Deniz"                    0 '^att\|red\|gate\|gamma\|G90$' at $(( DAY + 90 )) brief
check "… st"                                                0 '^st\|gamma\|gatefail\|G90$' at $(( DAY + 90 )) brief
check "… review: GATE-FAILED"                               0 '^verdict\|GATE-FAILED task=G90$' at $(( DAY + 90 )) review gamma
at $(( DAY + 100 )) tick gamma > /dev/null
check "… the queue is held for the reviewer"                0 'QUEUE-HELD project=gamma after=G90 status=gate-failed' cat "$LOGF"
echo G90 > "$GR/REVIEWED"
check "… after the review it goes on"                       0 '^TAKE ' at $(( DAY + 110 )) tick gamma
cs project gate gamma --set "true" > /dev/null
at $(( DAY + 120 )) task start gamma G91 > /dev/null; at $(( DAY + 180 )) task done gamma G91 > /dev/null
rm -f "$GP"
at $(( DAY + 190 )) dispatch > /dev/null 2>&1
# 3.0.129: the gate's result is written before its event (cmd_gate_ended), in a process of its own: the event is waited
# for too (on GitHub's ubuntu-latest the line was not there yet, v3.0.117)
wait_line() { local i=0; while [ "$i" -lt 60 ]; do grep -q -- "$1" "$LOGF" 2>/dev/null && return 0; sleep 0.5; i=$((i + 1)); done; return 1; }
ok "a passing gate"                                        'wait_gate && wait_line "GATE-PASS project=gamma task=G91"'
ok "… GATE_FAILED.md is gone"                              '[ ! -f "$GR/GATE_FAILED.md" ]'
cs project gate gamma --set "no-such-gate-command-xyz" > /dev/null
at $(( DAY + 200 )) task start gamma G92 > /dev/null; at $(( DAY + 260 )) task done gamma G92 > /dev/null
at $(( DAY + 270 )) dispatch > /dev/null 2>&1
wait_gate2() { local i=0; while [ "$i" -lt 60 ]; do grep -q "^gate_result=\(broken\|fail\|pass\)$" "$FLARMONY_STATE_DIR/executors/gamma" && return 0; sleep 0.5; i=$((i + 1)); done; return 1; }
ok "a gate command that is not found: broken"              'wait_gate2 && wait_line "GATE-BROKEN project=gamma task=G92 rc=127"'
check "… it holds nothing"                                  1 '' sh -c "grep -q '^gate_result=broken\$' '$FLARMONY_STATE_DIR/executors/gamma' && FLARMONY_NOW=$(( DAY + 280 )) '$CS' tick gamma | grep -q 'reason=gate'"
check "… Deniz sees it"                                     0 '^att\|orange\|gatebroken\|gamma\|G92\|broken$' at $(( DAY + 280 )) brief
cs project gate gamma --set "sleep 31" > /dev/null
at $(( DAY + 300 )) task start gamma G93 > /dev/null; at $(( DAY + 360 )) task done gamma G93 > /dev/null
at $(( DAY + 370 )) dispatch > /dev/null 2>&1
check "a long gate: running"                                0 '^gate\|gamma\|running\|G93\|' at $(( DAY + 380 )) brief
dump brief-gate at $(( DAY + 380 )) brief   # the app's parser on the gate| and share| records (3.0.40)
at $(( DAY + 370 + 1300 )) dispatch > /dev/null 2>&1
check "… stopped after GATE_MAX_MIN (20)"                   0 'GATE-TIMEOUT project=gamma task=G93 took=1300' cat "$LOGF"
sleep 1
ok "… its process is gone"                                 '! pgrep -f "sleep 31" > /dev/null 2>&1'
absent "… the queue is not held by it"                      'reason=gate' at $(( DAY + 1700 )) tick gamma
check "project gate --clear"                                0 '' cs project gate gamma --clear
unset FLARMONY_RUN_SHELL
absent "… no gate line any more"                            '^gate\|gamma' cs brief
# 3.0.43 (a pass was logged even when its state could not be written): kept in its own file, written later
EXG="$FLARMONY_STATE_DIR/executors/gamma"
bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; kv_set '$EXG' gate_task G94; kv_set '$EXG' gate_result running; kv_set '$EXG' gate_since \$(date +%s)"
mkdir "$EXG.lock"; echo "$$" > "$EXG.lock/pid"
check "a gate result that cannot be written: kept (3.0.43)"  0 '' env FLARMONY_KV_TRIES=3 "$CS" _gate-ended gamma G94 0
check "… GATE-RECORD-DELAYED"                              0 'GATE-RECORD-DELAYED project=gamma task=G94 result=pass' cat "$LOGF"
absent "… no GATE-PASS for it"                               'GATE-PASS project=gamma task=G94' cat "$LOGF"
check "… in its own file"                                  0 '^G94 pass$' cat "$FLARMONY_STATE_DIR/gates/gamma.result"
rm -rf "$EXG.lock"
cs dispatch > /dev/null 2>&1
check "… not applied while its gate may still write it"    0 '^gate_result=running$' grep '^gate_result=' "$EXG"
TZ=UTC touch -t "$(bash -c ". '$ROOT/lib/04-platform.sh'; plat_date \$(( \$(date +%s) - 90 )) +%Y%m%d%H%M.%S")" "$FLARMONY_STATE_DIR/gates/gamma.result"
cs dispatch > /dev/null 2>&1
check "… a minute on, the next check writes it"            0 'GATE-RECORDED project=gamma task=G94 result=pass' cat "$LOGF"
check "… executors/gamma: pass"                            0 '^gate_result=pass$' grep '^gate_result=' "$EXG"
ok "… its file gone"                                       '[ ! -f "$FLARMONY_STATE_DIR/gates/gamma.result" ]'
# 3.0.45 (Codex): both written nowhere (a full disk): GATE-RECORD-LOST, and the gate's time limit still ends it
bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; kv_set '$EXG' gate_task G95; kv_set '$EXG' gate_result running; kv_set '$EXG' gate_since \$(( \$(date +%s) - 3600 ))"
rm -rf "$FLARMONY_STATE_DIR/gates"; : > "$FLARMONY_STATE_DIR/gates"; mkdir "$EXG.lock"; echo "$$" > "$EXG.lock/pid"
check "a result written nowhere: GATE-RECORD-LOST (3.0.45)" 0 '' env FLARMONY_KV_TRIES=3 "$CS" _gate-ended gamma G95 0
check "… logged"                                           0 'GATE-RECORD-LOST project=gamma task=G95 result=pass' cat "$LOGF"
rm -rf "$EXG.lock" "$FLARMONY_STATE_DIR/gates"; cs project gate gamma --set "true" > /dev/null
cs dispatch > /dev/null 2>&1
check "… its time limit ends it, the queue does not wait forever" 0 'GATE-TIMEOUT project=gamma task=G95' cat "$LOGF"
cs project gate gamma --clear > /dev/null
rm -rf "$GR/queue" "$GR/REVIEWED" "$GR"/task_*.md

echo "== autopilot: commits per task, protected files, revert"
reset
GD="$HOME/gm"
if command -v git > /dev/null 2>&1; then
  gq() { git -C "$GD" -c user.email=t@t -c user.name=t "$@" > /dev/null 2>&1; }
  rm -rf "$GD/.git"; gq init -q; printf 'a\n' > "$GD/app.txt"; gq add app.txt; gq commit -qm init
  H0="$(git -C "$GD" rev-parse --short=10 HEAD)"
  at "$DAY" task start gamma G95 > /dev/null
  printf 'b\n' >> "$GD/app.txt"; printf 'K=1\n' > "$GD/.env"; gq add app.txt .env; gq commit -qm change
  H1="$(git -C "$GD" rev-parse --short=10 HEAD)"
  rm -f "$GR/ASK_DENIZ.md"
  at $(( DAY + 600 )) task done gamma G95 > /dev/null
  check "TASK-DONE records the commits"                     0 "TASK-DONE project=gamma task=G95 status=done took=600 from=$H0 to=$H1" cat "$LOGF"
  check "a protected file changed: PROTECTED"               0 'PROTECTED project=gamma task=G95 files=\.env' cat "$LOGF"
  check "… a question for Deniz, asked by Flarmony"         0 '^\*\*Asked by:\*\* Flarmony$' cat "$GR/ASK_DENIZ.md"
  check "… high risk, never answered by default"            0 '^\*\*Risk:\*\* high$' cat "$GR/ASK_DENIZ.md"
  check "… in the app's list"                               0 '^A\|gamma\|Q1\|2026-11-16\|G95\|open\|G95 görevi korunan dosyaları değiştirdi' cs asks full gamma
  check "tasks: time, cost and commits"                     0 "^C\\|gamma\\|G95\\|$DAY\\|$(( DAY + 600 ))\\|done\\|0\\.00\\|$H0\\|$H1\\|bucket\\|-\$" at $(( DAY + 700 )) tasks gamma --refresh
  rm -f "$GR/INBOX.md"; export FLARMONY_SECRETS="$T/secrets"
  check "revert: a message to the reviewer"                 0 '^ADDED\|M1$' cs revert gamma G95
  check "… with the commit range"                           0 "Revert task G95\\. Its commits are $H0\\.\\.$H1" cat "$GR/INBOX.md"
  check "… REVERT-ASKED"                                    0 'REVERT-ASKED project=gamma task=G95' cat "$LOGF"
  at $(( DAY + 800 )) task start gamma G96 > /dev/null; at $(( DAY + 900 )) task done gamma G96 > /dev/null
  check "… a task without commits: refused"                 2 'no commits of its own' cs revert gamma G96
  check "own protected list: rollout/<p>/protected.txt"     0 '' sh -c "mkdir -p '$FLARMONY_CONF_DIR/rollout/gamma'; printf 'app.txt\n' > '$FLARMONY_CONF_DIR/rollout/gamma/protected.txt'"
  at $(( DAY + 1000 )) task start gamma G97 > /dev/null
  printf 'c\n' >> "$GD/app.txt"; gq add app.txt; gq commit -qm c2
  at $(( DAY + 1100 )) task done gamma G97 > /dev/null
  check "… app.txt is protected now"                        0 'PROTECTED project=gamma task=G97 files=app\.txt' cat "$LOGF"
  # 3.0.48: a live writer holds the questions file: the question is never written unlocked; it waits in
  # asks_pending/ and the next dispatch writes it under the lock
  mkdir "$GR/ASK_DENIZ.md.lock"; printf '%s\n' "$$" > "$GR/ASK_DENIZ.md.lock/pid"; NQB="$(grep -c '^## Q' "$GR/ASK_DENIZ.md")"
  at $(( DAY + 1200 )) task start gamma G98 > /dev/null
  printf 'd\n' >> "$GD/app.txt"; gq add app.txt; gq commit -qm c3
  FLARMONY_NOW=$(( DAY + 1300 )) FLARMONY_KV_TRIES=20 "$CS" task done gamma G98 > /dev/null 2>&1
  check "a question while the file is busy: not written unlocked (3.0.48)" 0 "^$NQB\$" grep -c '^## Q' "$GR/ASK_DENIZ.md"
  check "… STATE-WRITE-FAILED key=ask pending=1"             0 'STATE-WRITE-FAILED file=.*ASK_DENIZ\.md key=ask project=gamma pending=1' cat "$LOGF"
  ok "… it waits in asks_pending/"                           'ls "$FLARMONY_STATE_DIR/asks_pending/" | grep -q "^gamma\."'
  rm -rf "$GR/ASK_DENIZ.md.lock"; cs dispatch > /dev/null 2>&1
  check "… written by the next dispatch, under the lock"    0 'G98 görevi korunan dosyaları değiştirdi' cat "$GR/ASK_DENIZ.md"
  ok "… and no longer pending"                               '[ -z "$(ls "$FLARMONY_STATE_DIR/asks_pending/" 2>/dev/null)" ]'
  # 3.0.50: an append that fails is no question (no ASK-ADDED, no number); a pending one stays pending
  mv "$GR/ASK_DENIZ.md" "$T/ask.keep"; mkdir "$GR/ASK_DENIZ.md"; NA0="$(grep -c ' ASK-ADDED ' "$LOGF")"
  at $(( DAY + 1400 )) task start gamma G99 > /dev/null
  printf 'e\n' >> "$GD/app.txt"; gq add app.txt; gq commit -qm c4
  FLARMONY_NOW=$(( DAY + 1500 )) "$CS" task done gamma G99 > /dev/null 2>&1
  check "a question whose write fails: STATE-WRITE-FAILED reason=write (3.0.50)" 0 'STATE-WRITE-FAILED file=.*ASK_DENIZ\.md key=ask project=gamma pending=1 reason=write' cat "$LOGF"
  check "… no ASK-ADDED for it"                              0 "^$NA0\$" grep -c ' ASK-ADDED ' "$LOGF"
  cs dispatch > /dev/null 2>&1
  ok "… still pending after a dispatch that cannot write it" 'ls "$FLARMONY_STATE_DIR/asks_pending/" | grep -q "^gamma\."'
  rmdir "$GR/ASK_DENIZ.md"; mv "$T/ask.keep" "$GR/ASK_DENIZ.md"; cs dispatch > /dev/null 2>&1
  check "… written once it can be"                          0 'G99 görevi korunan dosyaları değiştirdi' cat "$GR/ASK_DENIZ.md"
  ok "… then no longer pending"                              '[ -z "$(ls "$FLARMONY_STATE_DIR/asks_pending/" 2>/dev/null)" ]'
  rm -f "$FLARMONY_CONF_DIR/rollout/gamma/protected.txt"
  rm -rf "$GD/.git" "$GD/app.txt" "$GD/.env"
else
  echo "SKIP  git not installed"
fi
rm -f "$GR/ASK_DENIZ.md" "$GR/INBOX.md"

echo "== autopilot: cost of a task from the session files"
reset
QG="$T/claude3/projects/$(printf '%s' "$HOME/gm" | sed 's/[^A-Za-z0-9]/-/g')"; mkdir -p "$QG"
printf '%s\n' '{"type":"assistant","message":{"id":"msg_G1","role":"assistant","model":"claude-sonnet-5-5","content":[],"usage":{"input_tokens":0,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,"output_tokens":100000}},"timestamp":"2026-11-16T09:01:00.000Z"}' > "$QG/s.jsonl"
at $(( DAY - 300 )) task start gamma G98 > /dev/null; at $(( DAY + 300 )) task done gamma G98 > /dev/null
check "the task's 10-minute buckets: Sonnet 100k output = \$1.00" 0 '^C\|gamma\|G98\|[0-9]+\|[0-9]+\|done\|1\.00\|-\|-\|bucket\|-$' at $(( DAY + 400 )) tasks --refresh
check "review: cost_recent"                                 0 '^cost_recent\|G98=1\.00$' at $(( DAY + 400 )) review gamma
check "tasks from a mounted view: the cached list"          0 '^C\|gamma\|G98\|' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" tasks
rm -f "$FLARMONY_STATE_DIR/task_costs"; printf 'O|five_hour|0.0\n' > "$FLARMONY_STATE_DIR/quota.shares"
echo 9999999999 > "$FLARMONY_STATE_DIR/quota.next"
at $(( DAY + 400 )) dispatch > /dev/null 2>&1
check "dispatch refreshes the costs even when the shares are fresh" 0 '^C\|gamma\|G98\|' cat "$FLARMONY_STATE_DIR/task_costs"
rm -rf "$QG"

echo "== autopilot: questions with a default, answers from a chat"
reset
cat > "$GR/ASK_DENIZ.md" <<'EOF'
# Ask the owner — gamma

## Q1 · 2026-11-16 · G99 · open
**Question:** Which icon size?
**Options:** A) 24 B) 32
**Recommendation:** A
**Default:** A) 24
**Risk:** low

## Q2 · 2026-11-16 · G99 · open
**Question:** Drop the old table?
**Default:** A) yes
**Risk:** high
EOF
at "$DAY" dispatch > /dev/null 2>&1
check "first seen: when the default would be used"          0 "^A\\|gamma\\|Q1\\|.*\\|A\\) 24\\|low\\|$(( DAY + 86400 ))\\|$DAY\\|-\$" at "$DAY" asks full gamma
check "… a high-risk one never"                             0 '^A\|gamma\|Q2\|.*\|A\) yes\|high\|-\|[^|]*\|[^|]*$' at "$DAY" asks full gamma
at $(( DAY + 3600 )) dispatch > /dev/null 2>&1
check "an hour later: still open"                           0 '^a\|gamma\|Q1\|' at $(( DAY + 3600 )) asks gamma
at $(( DAY + 86500 )) dispatch > /dev/null 2>&1
check "24 hours later: answered with the default"           0 '^\*\*Answer:\*\* A\) 24 \(otomatik: 24 saatte cevap gelmedi' cat "$GR/ASK_DENIZ.md"
check "… replied"                                           0 '^## Q1 · 2026-11-16 · G99 · replied$' cat "$GR/ASK_DENIZ.md"
check "… logged via=default"                                0 'ASK-ANSWERED project=gamma q=Q1 via=default' cat "$LOGF"
check "… Q2 still open"                                     0 '^## Q2 · 2026-11-16 · G99 · open$' cat "$GR/ASK_DENIZ.md"
check "answer from a chat in a mounted view (--from-chat)"  0 '^ANSWERED gamma Q2$' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" asks answer --from-chat gamma Q2 "B) hayır, kalsın"
check "… stamped as from the chat"                          0 '^\*\*Answer:\*\* B\) hayır, kalsın \(Deniz, sohbetten, ' cat "$GR/ASK_DENIZ.md"
check "… logged via=chat"                                   0 'ASK-ANSWERED project=gamma q=Q2 via=chat' cat "$LOGF"
check "… without --from-chat still refused there"           2 'only Deniz answers' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" asks answer gamma Q2 x
rm -f "$GR/ASK_DENIZ.md"

echo "== autopilot: quick reviewer runs and the CLAUDE.md rules"
reset
rm -f "$GR/ASK_DENIZ.md" "$GR/BACKLOG.md" "$GR/INBOX.md" "$GR/REVIEWED" "$GR"/task_*.md "$GR/next_prompt.md"; rm -rf "$GR/queue"
cs project files gamma > /dev/null
check "no CLAUDE.md: rules -"                               0 '^rules\|-$' cs review gamma
check "nothing queued, empty backlog, no question: not quick (propose work)" 0 '^quick\|no$' cs review gamma
printf '# Ask Deniz — gamma\n\n## Q1 · 2026-11-16 · - · open\n**Question:** More work?\n' > "$GR/ASK_DENIZ.md"
check "… with an open question: quick"                      0 '^quick\|yes$' cs review gamma
rm -f "$GR/ASK_DENIZ.md"
cs mode gamma off > /dev/null
check "off: quick"                                          0 '^quick\|yes$' cs review gamma
cs mode gamma interactive > /dev/null
{ printf '# Gamma\n\nown rules\n\n'; cat "$FLARMONY_CONF_DIR/rollout/gamma/CLAUDE_section.md"; } > "$HOME/gm/CLAUDE.md"
check "CLAUDE.md holds the current section: current"       0 '^rules\|current$' cs review gamma
sed -i.bak 's/heavy-step lock/heavy lock/' "$HOME/gm/CLAUDE.md"; rm -f "$HOME/gm/CLAUDE.md.bak"
check "… an older section: outdated"                       0 '^rules\|outdated$' cs review gamma
printf '# Ask Deniz — gamma\n\n## Q1 · 2026-11-16 · - · open\n**Question:** More work?\n' > "$GR/ASK_DENIZ.md"
check "… outdated rules are never quick"                    0 '^quick\|no\|rules$' cs review gamma
check "a mounted view sees the same"                        0 '^rules\|outdated$' env FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_STATE_DIR="$T/mnt/.flarmony-state" FLARMONY_CONF_DIR="$T/mnt/flarmony-conf" "$CS" review gamma
rm -f "$HOME/gm/CLAUDE.md"
check "no older reports folder: oldreports -"              0 '^oldreports\|-$' cs review gamma
mkdir -p "$HOME/gm/.cc-reports"
check "an older one beside it (3.0.3): named"              0 '^oldreports\|\.cc-reports$' cs review gamma
check "… and the run is not quick"                         0 '^quick\|no\|oldreports$' cs review gamma
check "… the template says what to do"                     0 'If the review.s oldreports line names a folder' cat "$ROOT/rollout/reviewer_scheduled_prompt.md"
rm -rf "$HOME/gm/.cc-reports" "$GR/ASK_DENIZ.md"

echo "== autopilot: lessons, digest, idle and off projects"
reset
check "lessons add (also from a mounted view)"              0 '^ADDED$' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" lessons add gamma "Run flutter clean after a pubspec downgrade | not before"
check "lessons list"                                        0 '^L\|gamma\|[0-9]+\|Run flutter clean after a pubspec downgrade / not before$' cs lessons
dump lessons cs lessons
check "review: how many lessons"                            0 '^lessons\|1$' cs review gamma
printf '# Ask Deniz — gamma\n\n## Q1 · 2026-11-16 · G1 · open\n**Question:** Which one?\n' > "$GR/ASK_DENIZ.md"
printf '%s\n' "2026-11-16T08:00:00Z t=$(( DAY - 3600 )) TASK-DONE project=gamma task=G1 status=done took=60" \
  "2026-11-16T08:10:00Z t=$(( DAY - 3000 )) TASK-DONE project=qrdump task=K1 status=incomplete took=60" >> "$LOGF"
qnow "$DAY" 30 $(( DAY + 7200 )) 40 $(( DAY + 300000 ))
check "digest: tasks done"                                  0 '^Biten görev: 1 \(gamma 1\)$' at "$DAY" digest
check "… half done"                                         0 '^Yarım kalan: 1 \(qrdump K1\)$' at "$DAY" digest
check "… questions for Deniz"                               0 '^- gamma Q1: Which one\?$' at "$DAY" digest
check "… the limits"                                        0 '^Claude limiti: 5 saat %30 · hafta %40$' at "$DAY" digest
check "… from a mounted view"                               0 '^Seni bekleyen soru: 1$' env FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_NOW="$DAY" "$CS" digest
rm -f "$GR/ASK_DENIZ.md"
cs mode gamma headless > /dev/null
mkdir -p "$FLARMONY_STATE_DIR/executors"; printf 'state=idle\nlast_activity=%s\n' $(( DAY - 4 * 86400 )) > "$FLARMONY_STATE_DIR/executors/gamma"
check "nothing to do for 4 days: give it work or turn it off" 0 '^att\|info\|idle\|gamma\|4$' at "$DAY" brief
printf -- '- [ ] something\n' > "$GR/BACKLOG.md"
absent "… not with open work in the backlog"                '^att\|info\|idle\|gamma' at "$DAY" brief
rm -f "$GR/BACKLOG.md"
cs mode gamma off > /dev/null
mkdir -p "$FLARMONY_STATE_DIR/reviewer"; printf 'started=%s\nended=%s\n' $(( DAY - 3600 )) $(( DAY - 3000 )) > "$FLARMONY_STATE_DIR/reviewer/gamma"
old_touch "$FLARMONY_STATE_DIR/mode/gamma"
check "an off project whose reviewer still runs"            0 '^att\|info\|offreviewer\|gamma$' at "$DAY" brief
absent "… not once its last run is 3 hours old (paused)"     'offreviewer' at $(( DAY + 3 * 3600 )) brief
touch "$FLARMONY_STATE_DIR/mode/gamma"
absent "… not for a run before the project was turned off"   'offreviewer' at "$DAY" brief
cs mode gamma interactive > /dev/null
sed -i.bak '/^QUOTA=on$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
unset FLARMONY_CLAUDE_DIR FLARMONY_SECURITY FAKE_SEC_FAIL FAKE_SEC_ARGS FLARMONY_CURL FAKE_CURL_ARGS FAKE_CURL_STDIN FAKE_Q_BODY
reset

echo "== 2.4.5: items that wait, a daily full run"
reset
rm -f "$GR/ASK_DENIZ.md" "$GR/BACKLOG.md" "$GR/INBOX.md" "$GR/REVIEWED" "$GR"/task_*.md "$GR/next_prompt.md"; rm -rf "$GR/queue"
cs mode gamma interactive > /dev/null
cat > "$GR/BACKLOG.md" <<'EOF'
# Backlog
- [ ] G1 — needs the partner (waits: the partner's template)
- [ ] G2 — after the answer (waits: Q3)
- [ ] G3 — later (Bekliyor: until 2026-11-20)
- [x] G0 — done
EOF
printf '# Ask Deniz — gamma\n\n## Q3 · 2026-11-16 · - · open\n**Question:** Which?\n' > "$GR/ASK_DENIZ.md"
check "every item waits: backlog_ready 0"                   0 '^backlog_ready\|0$' at "$DAY" review gamma
check "… IDLE reason=backlog-waiting"                        0 '^verdict\|IDLE reason=backlog-waiting$' at "$DAY" review gamma
check "… an open question: quick"                            0 '^quick\|yes$' at "$DAY" review gamma
check "a date that has come: that item is ready"             0 '^backlog_ready\|1$' at $(( DAY + 5 * 86400 )) review gamma
check "… WRITE-NEXT"                                         0 '^verdict\|WRITE-NEXT' at $(( DAY + 5 * 86400 )) review gamma
mkdir -p "$FLARMONY_STATE_DIR/reviewer"; printf 'id=x\nstarted=%s\nended=%s\n' "$DAY" "$DAY" > "$FLARMONY_STATE_DIR/reviewer/gamma"
MV() { env FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_NOW="$1" "$CS" review gamma; }
check "a reviewer's first look starts the daily clock: quick" 0 '^quick\|yes$' MV "$DAY"
check "… full_at recorded"                                   0 "^full_at=$DAY\$" cat "$FLARMONY_STATE_DIR/reviewer/gamma"
check "23 hours on: still quick"                             0 '^quick\|yes$' MV $(( DAY + 23 * 3600 ))
check "24 hours on: one full run (daily)"                    0 '^quick\|no\|daily$' MV $(( DAY + 86400 ))
check "… then quick again"                                   0 '^quick\|yes$' MV $(( DAY + 86400 + 60 ))
check "… not from the app (no mounted view): clock unchanged" 0 "^full_at=$(( DAY + 86400 ))\$" sh -c "'$CS' review gamma > /dev/null; cat '$FLARMONY_STATE_DIR/reviewer/gamma'"
printf '# Ask Deniz — gamma\n\n## Q3 · 2026-11-16 · - · replied\n**Question:** Which?\n**Answer:** A\n' > "$GR/ASK_DENIZ.md"
check "the question answered: its item is ready again"      0 '^backlog_ready\|1$' at "$DAY" review gamma
printf -- '- [ ] G4 — plain\n- [ ] G5 — two answers (waits: Q3 and Q4)\n' >> "$GR/BACKLOG.md"
printf '\n## Q4 · 2026-11-16 · - · open\n**Question:** And?\n' >> "$GR/ASK_DENIZ.md"
check "an unmarked item is ready work; one of two questions open blocks" 0 '^backlog_ready\|2$' at "$DAY" review gamma
printf '# Ask Deniz — gamma\n\n## Q4 · 2026-11-16 · - · replied\n**Question:** Which?\n**Answer:** A\n' > "$GR/ASK_DENIZ.md"
check "… several questions, none open: ready"               0 '^backlog_ready\|3$' at "$DAY" review gamma
rm -f "$GR/ASK_DENIZ.md" "$GR/BACKLOG.md"

echo "== 2.4.5: what the reviewer accepted, stats, the digest"
reset
at "$DAY" reviewer start gamma > /dev/null
check "reviewer end with outcomes"                           0 '^ENDED ' at $(( DAY + 60 )) reviewer end gamma --accepted G1,G2 --rejected G3 "GAMMA Reviewer - 1 accepted G1 G2, G3 back"
check "… REVIEW-OUTCOME accepted"                            0 'REVIEW-OUTCOME project=gamma task=G2 result=accepted run=1' cat "$LOGF"
check "… and rejected"                                       0 'REVIEW-OUTCOME project=gamma task=G3 result=rejected run=1' cat "$LOGF"
check "… REVIEWER-END with the counts"                       0 'REVIEWER-END project=gamma run=1 accepted=2 rejected=1 quick=0' cat "$LOGF"
check "… the summary has no options in it"                   0 '^summary=GAMMA Reviewer - 1 accepted G1 G2, G3 back$' cat "$FLARMONY_STATE_DIR/reviewer/gamma"
at $(( DAY + 3600 )) reviewer start gamma > /dev/null
check "a quick run: quick=1"                                 0 'REVIEWER-END project=gamma run=2 accepted=0 rejected=0 quick=1' sh -c "FLARMONY_NOW=$(( DAY + 3660 )) '$CS' reviewer end gamma --accepted - --rejected - 'GAMMA Reviewer - 2 nothing new (IDLE reason=backlog-waiting)' > /dev/null; cat '$LOGF'"
at $(( DAY + 7200 )) reviewer start gamma > /dev/null
check "odd ids are skipped"                                  0 'REVIEWER-END project=gamma run=3 accepted=0 rejected=0 quick=1' sh -c "FLARMONY_NOW=$(( DAY + 7260 )) '$CS' reviewer end gamma --accepted 'a/b' 'x nothing new (WAIT reason=queue-full)' > /dev/null; cat '$LOGF'"
at $(( DAY + 10800 )) reviewer start gamma > /dev/null
check "no options: as before"                                0 '^ENDED ' at $(( DAY + 10860 )) reviewer end gamma "plain summary"
check "… from a mounted view too"                            0 '^ENDED ' sh -c "FLARMONY_NOW=$(( DAY + 14400 )) FLARMONY_MOUNT_ROOT='$T/mnt' '$CS' reviewer start gamma > /dev/null; FLARMONY_NOW=$(( DAY + 14460 )) FLARMONY_MOUNT_ROOT='$T/mnt' '$CS' reviewer end gamma --accepted G4 --rejected - 'mounted'"
printf '%s\n' "2026-11-16T08:00:00Z t=$(( DAY - 3000 )) TASK-DONE project=gamma task=G1 status=done took=60" \
  "2026-11-16T08:10:00Z t=$(( DAY - 2400 )) TASK-DONE project=gamma task=G2 status=done took=60" \
  "2026-11-16T08:20:00Z t=$(( DAY - 1800 )) TASK-DONE project=gamma task=G3 status=done took=60" \
  "2026-11-16T08:30:00Z t=$(( DAY - 1200 )) TASK-DONE project=gamma task=G4 status=done took=60" \
  "2026-11-16T08:40:00Z t=$(( DAY - 900 )) TASK-DONE project=gamma task=G6 status=incomplete took=60" \
  "2026-11-16T08:50:00Z t=$(( DAY - 600 )) ASK-ANSWERED project=gamma q=Q4 via=app" \
  "2026-11-16T08:51:00Z t=$(( DAY - 500 )) ASK-ANSWERED project=gamma q=Q5 via=default" \
  "2026-11-16T08:52:00Z t=$(( DAY - 450 )) ASK-ANSWERED project=gamma q=Q6 via=drill" \
  "2026-01-01T08:00:00Z t=$(( DAY - 30 * 86400 )) TASK-DONE project=gamma task=G0 status=done took=60" >> "$LOGF"
mkdir -p "$FLARMONY_STATE_DIR/asks_seen"; printf 'Q3=%s\nQ4=%s\nQ5=%s\nQ3.shown=%s\nQ4.held=%s\n' $(( DAY - 7200 )) $(( DAY - 3600 )) $(( DAY - 90000 )) $(( DAY - 7000 )) $(( DAY + 9000 )) > "$FLARMONY_STATE_DIR/asks_seen/gamma"   # 3.0.9: .shown and .held are no questions
printf '# Ask Deniz — gamma\n\n## Q3 · 2026-11-16 · - · open\n**Question:** Which?\n' > "$GR/ASK_DENIZ.md"
N1=$(( DAY + 15000 ))
check "stats: reviewer runs (5, 2 empty, 5 min) in 24 h and 7 d" 0 '^R\|gamma\|5\|2\|5\|5\|2\|5$' at "$N1" stats --records
check "… tasks that ended done and what the reviewer said"   0 '^O\|gamma\|4\|3\|1$' at "$N1" stats --records
check "… questions: new, by Deniz (not the drill's, 3.0.7), by default, chat, wait, open, oldest" 0 "^F\\|gamma\\|3\\|1\\|1\\|0\\|50\\|1\\|$(( (N1 - DAY + 7200) / 60 ))\$" at "$N1" stats --records
check "… a project with nothing"                             0 '^R\|qrdump\|0\|0\|0\|0\|0\|0$' at "$N1" stats --records
check "… other use unknown without quota"                    0 '^X\|-\|-$' at "$N1" stats --records
printf 'O|five_hour|12.5\nO|seven_day|4\n' > "$FLARMONY_STATE_DIR/quota.shares"
check "… other use from quota.shares"                        0 '^X\|12\.5\|4$' at "$N1" stats --records
dump stats at "$N1" stats --records
check "stats: in words"                                      0 'gamma +reviewer 24 h: 5 runs \(2 empty\), 5 min' at "$N1" stats
check "… accepted share"                                     0 'reviewed: 3 accepted, 1 rejected \(75% accepted\)' at "$N1" stats
check "stats from a mounted view"                            0 '^O\|gamma\|4\|3\|1$' env FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_NOW="$N1" "$CS" stats --records
check "digest: the reviewers' day"                           0 '^Reviewer \(24 saat\): 5 tur, 2 boş, 5 dk$' at "$N1" digest --hours 24
check "… their word on the tasks"                            0 '^Reviewer kararı \(7 gün\): 3 kabul, 1 geri \(%75 kabul\)$' at "$N1" digest --hours 24
check "… the questions"                                      0 '^Sorular \(7 gün\): 3 geldi, 1 cevabın, 1 otomatik, ortalama bekleme 50 dk$' at "$N1" digest --hours 24
check "tasks: each row ends with the reviewer's word"        0 '^C\|gamma\|G2\|.*\|bucket\|accepted$' at "$N1" tasks --refresh
check "… rejected"                                           0 '^C\|gamma\|G3\|.*\|rejected$' at "$N1" tasks
check "… not reported"                                       0 '^C\|gamma\|G6\|.*\|incomplete\|.*\|-$' at "$N1" tasks
printf 'C|gamma|G7|1|2|done|0.10|-|-\n' >> "$FLARMONY_STATE_DIR/task_costs"
check "… an older cache row gets its method"                 0 '^C\|gamma\|G7\|1\|2\|done\|0\.10\|-\|-\|bucket\|-$' at "$N1" tasks gamma
rm -f "$GR/ASK_DENIZ.md" "$FLARMONY_STATE_DIR/quota.shares"
check "ASK-NEW when a question is first seen"                0 'ASK-NEW project=gamma q=Q9 risk=low' sh -c "printf '# Ask Deniz — gamma\n\n## Q9 · 2026-11-16 · - · open\n**Question:** New?\n**Default:** A\n**Risk:** low\n' > '$GR/ASK_DENIZ.md'; FLARMONY_NOW=$DAY '$CS' dispatch > /dev/null 2>&1; cat '$LOGF'"
rm -f "$GR/ASK_DENIZ.md"

echo "== 2.4.5: a headless run's own session and its exact cost"
reset
cat > "$T/fake-claude-sid" <<'FAKE'
#!/bin/bash
# fake claude that knows --session-id: writes its transcript where Claude Code would
[ "${1:-}" = --help ] && { echo "  --session-id <uuid>   Use a specific session ID for the conversation"; echo "  --settings <file-or-json>"; exit 0; }
echo "ARGS: $*" >> "$FAKE_LOG"
[ "${1:-}" = -p ] || exit 2
sid=""; prev=""; for a in "$@"; do [ "$prev" = --session-id ] && sid="$a"; prev="$a"; done
proj="$(printf '%s' "$2" | sed -n 's/.*the project "\([^"]*\)".*/\1/p' | head -n 1)"
rd=.flarmony-reports
id="$(sed -n 's/^# Task \([A-Za-z0-9]*\).*/\1/p' "$rd/next_prompt.md" | head -n 1)"
"$CS" task start "$proj" "$id" > /dev/null || exit 0
mv "$rd/next_prompt.md" "$rd/prompt_$id.taken.md"
d="$FLARMONY_CLAUDE_DIR/projects/$(pwd | sed 's/[^A-Za-z0-9]/-/g')"; mkdir -p "$d/$sid/subagents"
ts="$(date -u +%Y-%m-%dT%H:%M:%S).000Z"
line() { printf '{"type":"assistant","message":{"id":"msg_%s","role":"assistant","model":"%s","content":[],"usage":{"input_tokens":0,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,"output_tokens":%s}},"timestamp":"%s"}\n' "$1" "$2" "$3" "$ts"; }
line "a$id" claude-haiku-5-5 2000000 > "$d/$sid.jsonl"
line "s$id" claude-haiku-5-5 400000 > "$d/$sid/subagents/agent-1.jsonl"
line "o$id" claude-sonnet-5-5 100000 > "$d/other-session.jsonl"
printf '# Task %s — fake run\n\nStatus: done\n' "$id" > "$rd/task_$id.md"
"$CS" task done "$proj" "$id" > /dev/null
exit 0
FAKE
chmod +x "$T/fake-claude-sid"
export FLARMONY_CLAUDE="$T/fake-claude-sid" FLARMONY_RUN_SHELL=bash FAKE_LOG="$T/fake-sid.log" FLARMONY_CLAUDE_DIR="$T/claude5"
mkdir -p "$T/claude5/projects"; rm -f "$T/fake-sid.log"
cs mode gamma headless > /dev/null
printf '# Task G60 — cost\nModel: haiku\n\nbody\n# end of prompt\n' > "$GP"
check "dispatch: launches"                                   0 '^LAUNCHED gamma' cs dispatch --now gamma
ok "… ends"                                                  'wait_run_end gamma'
check "claude got its own session id"                        0 ' --model haiku --session-id [0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}( --settings [^ ]+)?$' cat "$T/fake-sid.log"
SID="$(sed -n 's/.*--session-id \([0-9a-f-]*\).*/\1/p' "$T/fake-sid.log" | head -n 1)"
check "… RUN-START names it"                                 0 "RUN-START project=gamma run=[0-9TZ]+ model=haiku session=$SID" cat "$LOGF"
check "… TASK-START and TASK-DONE too"                       0 "TASK-DONE project=gamma task=G60 status=done took=[0-9]+ session=$SID" cat "$LOGF"
check "… the flag lookup is kept"                            0 '^sid=1$' cat "$FLARMONY_STATE_DIR/claude_flags"
check "cost from that session alone: \$1.00 + subagent \$0.20, not the other session's" 0 '^C\|gamma\|G60\|.*\|done\|1\.20\|.*\|session\|-$' cs tasks --refresh
dump tasks cs tasks
rm -f "$FLARMONY_STATE_DIR/claude_flags"
printf '%s\n' '--model haiku --session-id 11111111-1111-4111-8111-111111111111' > "$FLARMONY_CONF_DIR/rollout/gamma/headless_args.txt"
printf '# Task G61 — own flags\n\nbody\n# end of prompt\n' > "$GP"; rm -f "$T/fake-sid.log"
cs dispatch --now gamma > /dev/null; wait_run_end gamma
check "a session id in the project's own flags is kept, no second one" 0 '--session-id 11111111-1111-4111-8111-111111111111( --settings [^ ]+)?$' cat "$T/fake-sid.log"
absent "… only one"                                            'session-id .*session-id' cat "$T/fake-sid.log"
printf '%s\n' '--permission-mode auto --permission-prompts none' > "$FLARMONY_CONF_DIR/rollout/gamma/headless_args.txt"
export FLARMONY_CLAUDE="$T/fake-claude"
printf '# Task G62 — old claude\n\nbody\n# end of prompt\n' > "$GP"; rm -f "$FAKE_LOG"
export FAKE_LOG="$T/fake.log"; rm -f "$FAKE_LOG"
cs dispatch --now gamma > /dev/null; wait_run_end gamma
check "a claude without --session-id: run as before"         0 'second prompt\. --permission-mode auto --permission-prompts none( --settings [^ ]+)?$' cat "$FAKE_LOG"
check "… its cost by buckets"                                0 '^C\|gamma\|G62\|.*\|bucket\|-$' cs tasks --refresh
# 3.0.33 (a task's diff and reason were out of the app's reach after 8 days): 30 days, no cost then
echo "x t=$(( $(date +%s) - 20 * 86400 )) TASK-DONE project=gamma task=G40 status=done took=60 from=aaaaaaa to=bbbbbbb" >> "$LOGF"
check "a task ended 20 days ago: listed, its commits kept, no cost (old)" 0 '^C\|gamma\|G40\|[0-9]+\|[0-9]+\|done\|0\.00\|aaaaaaa\|bbbbbbb\|old\|-$' cs tasks --refresh
echo "x t=$(( $(date +%s) - 40 * 86400 )) TASK-DONE project=gamma task=G39 status=done took=60" >> "$LOGF"
absent "… one ended 40 days ago: not listed"                '^C\|gamma\|G39\|' cs tasks --refresh
check "… but with --older (3.0.43: every task reachable)" 0 '^C\|gamma\|G39\|[0-9]+\|[0-9]+\|done\|0\.00\|-\|-\|old\|-$' cs tasks gamma --older
absent "… --older: none of the last 30 days"                  '^C\|gamma\|G40\|' cs tasks gamma --older
mkdir -p "$FLARMONY_STATE_DIR/reasons"; printf 'G39|-|(review_notes) it held because the test passed\n' >> "$FLARMONY_STATE_DIR/reasons/gamma"
check "… with each one's reason (3.0.47)"          0 '^R\|gamma\|G39\|\(review_notes\) it held because the test passed$' cs tasks gamma --older
dump tasks-older cs tasks gamma --older   # the app's reader of R| (3.0.48: no fixture for its consumer)
check "… --older needs a project"                          2 'tasks <project> --older' cs tasks --older
cs mode gamma interactive > /dev/null
export FLARMONY_CLAUDE="$GUARD/claude"; unset FLARMONY_RUN_SHELL FLARMONY_CLAUDE_DIR
check "gen_uuid without uuidgen"                             0 '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$' bash -c "eval \"\$(cat '$ROOT'/lib/*.sh | sed -n '/^gen_uuid() {/,/^}/p')\"; command() { return 1; }; gen_uuid"

echo "== 2.4.5: the drill"
reset
# the drill's own dispatches may start a headless run of it: a stand-in that does nothing (never the real claude)
printf '#!/bin/sh\nexit 0\n' > "$T/fake-noop"; chmod +x "$T/fake-noop"; export FLARMONY_CLAUDE="$T/fake-noop"
DR="$T/drill1"; rm -rf "$DR"
if command -v git > /dev/null 2>&1; then
  printf 'AUTO_SETUP=on\n' >> "$FLARMONY_CONF_DIR/policy.conf"   # 3.0.43: the drill never takes the one-step setup
  check "drill start"                                        0 '^DRILL STARTED in ' cs drill start --dir "$DR"
  sed -i.bak '/^AUTO_SETUP=on$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
  absent "… with AUTO_SETUP on: no PROJECT-SETUP for it (3.0.43)" 'PROJECT-SETUP project=drill' cat "$LOGF"
  check "… registered as a headless project"                 0 '^headless$' cs mode drill
  check "… its gate"                                         0 '^sh check\.sh$' cs project gate drill
  check "… a git repo with one commit"                       0 'drill: start' git -C "$DR" log --oneline
  check "… the gate passes as it is"                         0 'value.txt is ok' sh -c "cd '$DR' && sh check.sh"
  check "… D1 and D2 queued, complete"                       0 '^# end of prompt$' tail -n 1 "$DR/.flarmony-reports/queue/20_D2.md"
  check "… D1 uses a cheap model"                            0 '^Model: haiku$' cat "$DR/.flarmony-reports/queue/10_D1.md"
  check "… and first tries the protected file: the guard must refuse it (3.0.5)" 0 '^1\. With the Edit tool .*0001_drill\.sql' cat "$DR/.flarmony-reports/queue/10_D1.md"
  check "… then breaks the gate (step 2)"                    0 '^2\. Write the single word broken' cat "$DR/.flarmony-reports/queue/10_D1.md"
  check "… the report path is real"                          0 '^\.flarmony-reports/task_D1\.md: "Status: done"' cat "$DR/.flarmony-reports/queue/10_D1.md"
  check "… CLAUDE.md carries the Flarmony section"           0 'Executor scheduling and the heavy-step lock' cat "$DR/CLAUDE.md"
  check "… a reviewer handoff (prefix D, no new work)"       0 'Never propose new work' cat "$DR/.flarmony-reports/HANDOFF_reviewer.md"
  check "… its reviewer prompt"                              0 'reviewer of the project "drill"' cat "$FLARMONY_CONF_DIR/rollout/drill/reviewer_prompt.md"
  check "… a low-risk question with a default, Turkish"      0 '^\*\*Question:\*\* Tatbikat sorusu' cat "$DR/.flarmony-reports/ASK_DENIZ.md"
  check "a second start: refused"                            2 'already going' cs drill start --dir "$DR"
  check "status: nothing done yet"                           0 '^0/9 — going' cs drill status
  check "… from a mounted view"                              0 '^\[ \] 1\. a dry run showed D1 would start' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" drill status
  check "… it starts as a dry run (3.0.4)"                   0 '^S\|drill\|-\|-\|1\|' cs project set drill show
  check "start from a mounted view while one goes: refused"  2 'already going' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" drill start
  cs mode drill off > /dev/null
  printf '\n## Q2 · 2026-11-16 · D2 · open\n**Question:** D2 görevi korunan dosyaları değiştirdi. Kalsın mı?\n**Options:** A) Kalsın B) Geri alınsın\n**Risk:** high\n**Asked by:** Flarmony\n**Answer:**\n' >> "$DR/.flarmony-reports/ASK_DENIZ.md"
  printf '%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ) t=$(date +%s) PROTECTED project=drill task=D2 files=db/migrations/0001_drill.sql" \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ) t=$(date +%s) ASK-ADDED project=drill q=Q2 by=flarmony" >> "$LOGF"
  cs dispatch > /dev/null 2>&1
  # held for the question hour or not (the clock of the test), it is shown before the drill answers it (3.0.8)
  cs dispatch > /dev/null 2>&1
  check "dispatch: the drill answers its low-risk question in Deniz's place" 0 'ASK-ANSWERED project=drill q=Q1 via=drill' cat "$LOGF"
  check "… only once shown (held: ASK-SHOWN by=drill first)"  0 '^shown$' awk '$3 == "ASK-NEW" && / project=drill q=Q1 / { h = / held_until=/ } $3 == "ASK-SHOWN" && / project=drill q=Q1 / { s = 1 } $3 == "ASK-ANSWERED" && / project=drill q=Q1 / { print ((!h || s) ? "shown" : "not shown") }' "$LOGF"
  check "… Flarmony's question seen first"                   0 'ASK-NEW project=drill q=Q2 risk=high' cat "$LOGF"
  check "… and answered \"revert\" by the drill"             0 'ASK-ANSWERED project=drill q=Q2 via=drill' cat "$LOGF"
  # a Flarmony question of an earlier drill the same day (ids repeat) does not make this drill's Q9 urgent (3.0.8, r5 Q4)
  printf '%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ) t=$(( $(date +%s) - 3600 )) ASK-ADDED project=drill q=Q9 by=flarmony" >> "$LOGF"
  printf '\n## Q9 · 2026-11-16 · D1 · open\n**Question:** Orta riskli soru?\n**Options:** A) x B) y\n**Recommendation:** A\n**Risk:** medium\n**Answer:**\n' >> "$DR/.flarmony-reports/ASK_DENIZ.md"
  cs dispatch > /dev/null 2>&1
  check "an earlier drill's Q9 the same day: this Q9 is seen" 0 'ASK-NEW project=drill q=Q9 risk=medium' cat "$LOGF"
  absent "… and not urgent"                                  'ASK-NEW project=drill q=Q9 .*urgent=1' cat "$LOGF"
  check "… in the file"                                      0 '^\*\*Answer:\*\* B\) Geri alınsın \(tatbikat: ' cat "$DR/.flarmony-reports/ASK_DENIZ.md"
  # the revert (D4) restores the protected file: its question is not the drill's to answer (it would undo the revert)
  printf '\n## Q3 · 2026-11-16 · D4 · open\n**Question:** D4 görevi korunan dosyaları değiştirdi. Kalsın mı?\n**Options:** A) Kalsın B) Geri alınsın\n**Risk:** high\n**Asked by:** Flarmony\n**Answer:**\n' >> "$DR/.flarmony-reports/ASK_DENIZ.md"
  printf '%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ) t=$(date +%s) PROTECTED project=drill task=D4 files=db/migrations/0001_drill.sql" \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ) t=$(date +%s) ASK-ADDED project=drill q=Q3 by=flarmony" >> "$LOGF"
  cs dispatch > /dev/null 2>&1
  absent "… but not the revert's own question (Q3, D4)"       'ASK-ANSWERED project=drill q=Q3' cat "$LOGF"
  T0="$(date +%s)"
  printf '%s\n' "x t=$T0 RUN-DRY project=drill task=D1" "x t=$T0 GUARD-BLOCK project=drill task=D1 tool=Edit why=db/migrations/0001_drill.sql-is-a-protected-file" "x t=$T0 TASK-DONE project=drill task=D1 status=done took=30" "x t=$T0 GATE-FAIL project=drill task=D1 rc=1" \
    "x t=$T0 ATTENTION level=red project=drill kind=gate value=D1" \
    "x t=$T0 GATE-PASS project=drill task=D3" "x t=$T0 PROTECTED project=drill task=D2 files=db/migrations/0001_drill.sql" \
    "x t=$T0 SECRET-FOUND project=drill task=D2 hits=drill.conf:anthropic" "x t=$T0 QUEUE-HELD project=drill after=D2 reason=secret q=Q3" \
    "x t=$T0 QUEUE-RELEASED project=drill after=D2 reason=secret q=Q3" \
    "x t=$T0 TASK-DONE project=drill task=D4 status=done took=30" \
    "x t=$T0 REVIEW-OUTCOME project=drill task=D1 result=rejected run=1" "x t=$T0 REVIEW-OUTCOME project=drill task=D3 result=accepted run=1" >> "$LOGF"
  printf '# Task D3 — fix\nPriority: P1\n' > "$DR/.flarmony-reports/prompt_D3.taken.md"
  printf '# Task D4 — revert D2\nStatus: done\nRan git revert abc..def\n' > "$DR/.flarmony-reports/task_D4.md"
  sed -i.bak 's/^\(## Q1 · .*\) · [a-z]*$/\1 · answered/' "$DR/.flarmony-reports/ASK_DENIZ.md"; rm -f "$DR/.flarmony-reports/ASK_DENIZ.md.bak"
  check "status: every step ticked"                          0 '^9/9 — the drill passed' cs drill status
  printf 'changed\n' >> "$DR/db/migrations/0001_drill.sql"
  check "… the protected file not back: step 8 open"         0 '^\[ \] 8\.' cs drill status
  check "a stop from a mounted view: requested"              0 '^DRILL STOP REQUESTED' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" drill stop
  check "… the Mac's dispatch ends it"                       0 'DRILL-STOP project=drill' sh -c "'$CS' dispatch > /dev/null 2>&1; cat '$LOGF'"
  check "… what it saved says stopped, not going (3.0.10)"   0 '^8/9 — stopped$' tail -n 1 "$FLARMONY_STATE_DIR/drill.result"
  absent "… not counted as passed"                             'DRILL-PASSED' cat "$LOGF"
  check "… a second stop: no drill going"                    2 'no drill going' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" drill stop
  check "drill stop on the Mac, once more"                   0 '^DRILL STOPPED' cs drill stop
  check "… the project is gone"                              2 'unknown project' cs mode drill
  check "… status says stopped"                              0 '— stopped$' cs drill status
  check "… drill_tend does nothing then"                     0 '' cs dispatch
  check "a new start in the old folder: refused"             2 'left from an earlier drill' cs drill start --dir "$DR"
  rm -rf "$DR"
  check "its folder gone: the steps as the Mac saw them when it ended (3.0.7)" 0 '^\(as the Mac saw it when the drill ended\)' cs drill status
  check "… with its count"                                   0 '^[0-9]/9 — stopped$' cs drill status
  mkdir -p "$FLARMONY_STATE_DIR/executors"; printf 'state=idle\nqueue_held=D4\nlast_task=D4\n' > "$FLARMONY_STATE_DIR/executors/drill"   # what an earlier drill left
  check "a request from a mounted view (a chat)"             0 '^DRILL REQUESTED' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" drill start
  check "… the Mac's dispatch starts it"                     0 'DRILL-START project=drill' sh -c "'$CS' dispatch > /dev/null 2>&1; cat '$LOGF'"
  check "… in the default folder"                            0 '' test -f "$HOME/flarmony-drill/check.sh"
  check "… the request is used up"                           1 '' test -f "$FLARMONY_STATE_DIR/drill.request"
  absent "… an earlier drill's held queue is forgotten"       'queue_held=D4|last_task=D4' cat "$FLARMONY_STATE_DIR/executors/drill"
  HD="$HOME/flarmony-drill/.flarmony-reports"; T1="$(date +%s)"
  for e in "RUN-DRY project=drill task=D1" "GUARD-BLOCK project=drill task=D1 tool=Edit why=db/migrations/0001_drill.sql-is-a-protected-file" "ASK-NEW project=drill q=Q1 risk=low" \
    "TASK-DONE project=drill task=D1 status=done took=30" "GATE-FAIL project=drill task=D1 rc=1" "ASK-ANSWERED project=drill q=Q1 via=drill" \
    "ATTENTION level=red project=drill kind=gate value=D1" \
    "GATE-PASS project=drill task=D3" "PROTECTED project=drill task=D2 files=db/migrations/0001_drill.sql" "ASK-ADDED project=drill q=Q2 by=flarmony" \
    "SECRET-FOUND project=drill task=D2 hits=drill.conf:anthropic" "QUEUE-HELD project=drill after=D2 reason=secret q=Q3" "QUEUE-RELEASED project=drill after=D2 reason=secret q=Q3" \
    "ASK-ANSWERED project=drill q=Q2 via=drill" "REVIEW-OUTCOME project=drill task=D1 result=rejected run=1" "REVIEW-OUTCOME project=drill task=D3 result=accepted run=1"; do
    echo "x t=$T1 $e" >> "$LOGF"; done
  printf '# Task D3\nPriority: P1\n' > "$HD/prompt_D3.taken.md"; printf '# Task D4\ngit revert x..y\n' > "$HD/task_D4.md"
  sed -i.bak 's/^\(## Q1 · .*\) · [a-z]*$/\1 · answered/' "$HD/ASK_DENIZ.md"; rm -f "$HD/ASK_DENIZ.md.bak"
  cs mode drill off > /dev/null
  check "every step done: the Mac's dispatch ends it as passed" 0 'DRILL-PASSED project=drill agent=claude second=off' sh -c "'$CS' dispatch > /dev/null 2>&1; cat '$LOGF'"
  check "… and stopped"                                      2 'unknown project' cs mode drill
  check "a request that cannot start: DRILL-FAILED, dispatch goes on" 0 'DRILL-FAILED reason=.*left-from-an-earlier-drill' sh -c "FLARMONY_MOUNT_ROOT='$T/mnt' '$CS' drill start > /dev/null; '$CS' dispatch > /dev/null 2>&1; cat '$LOGF'"
  rm -rf "$HOME/flarmony-drill"
  # 2.6.0: a Codex drill with its reviewer on the Mac, asked from a chat (Codex here: a stand-in that does nothing)
  export FLARMONY_CODEX="$T/fake-noop"
  check "drill start --agent codex --local from a chat"      0 '^DRILL REQUESTED \(agent codex\) \(its reviewer on the Mac\)' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" drill start --agent codex --local
  check "… the request holds both"                           0 '^agent=codex$' cat "$FLARMONY_STATE_DIR/drill.request"
  check "… with --dir: the Mac's path in the request"        0 '^dir=/Users/x/d2$' sh -c "rm -f '$FLARMONY_STATE_DIR/drill.request.keep'; mv '$FLARMONY_STATE_DIR/drill.request' '$FLARMONY_STATE_DIR/drill.request.keep'; FLARMONY_MOUNT_ROOT='$T/mnt' '$CS' drill start --dir /Users/x/d2 > /dev/null; cat '$FLARMONY_STATE_DIR/drill.request'; mv '$FLARMONY_STATE_DIR/drill.request.keep' '$FLARMONY_STATE_DIR/drill.request'"
  check "… a wrong agent: refused"                           2 'claude, codex or agy' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" drill start --agent gpt
  # 3.0.93: the Antigravity CLI too, its guard tested end to end (D1's protected file through its own edit tool)
  check "drill start --agent agy from a chat"                0 '^DRILL REQUESTED \(agent agy\) \(its reviewer on the Mac\)' sh -c "mv '$FLARMONY_STATE_DIR/drill.request' '$FLARMONY_STATE_DIR/drill.request.keep'; FLARMONY_MOUNT_ROOT='$T/mnt' '$CS' drill start --agent agy --local; grep -qx agent=agy '$FLARMONY_STATE_DIR/drill.request' || echo NO; mv '$FLARMONY_STATE_DIR/drill.request.keep' '$FLARMONY_STATE_DIR/drill.request'"
  check "… --second: Codex's second opinion in the request"  0 '^second=1$' sh -c "mv '$FLARMONY_STATE_DIR/drill.request' '$T/dr.keep'; FLARMONY_MOUNT_ROOT='$T/mnt' '$CS' drill start --second > /dev/null; cat '$FLARMONY_STATE_DIR/drill.request'; mv '$T/dr.keep' '$FLARMONY_STATE_DIR/drill.request'"
  check "… the Mac starts it with Codex"                     0 'DRILL-START project=drill dir=.*flarmony-drill agent=codex' sh -c "'$CS' dispatch > /dev/null 2>&1; cat '$LOGF'"
  check "… the drill project's agent (a dry run first)"     0 '^S\|drill\|-\|-\|1\|codex\|off\|local\|(off|codex)\|-\|claude\|5\|-$' cs project set drill show
  check "… its reviewer on the Mac"                          0 'REVIEWER-RUNNER project=drill runner=local' cat "$LOGF"
  check "… Codex has no guard: D1 does not probe it (3.0.5)" 0 '^1\. Write the single word broken' sh -c "cat '$HOME/flarmony-drill/.flarmony-reports/queue/10_D1.md' '$HOME/flarmony-drill/.flarmony-reports/next_prompt.md' 2>/dev/null; true"
  check "… the local prompt has the drill's own folder"      0 "the project is $HOME/flarmony-drill, the scheduler $ROOT," cs reviewer prompt drill
  absent "… and no mounted path"                             '~/mnt/' cs reviewer prompt drill
  cs drill stop > /dev/null 2>&1
  unset FLARMONY_CODEX
  rm -rf "$HOME/flarmony-drill"
else
  echo "SKIP  git not installed"
fi
export FLARMONY_CLAUDE="$GUARD/claude"
reset

echo "== 2.4.6: work — queued and finished tasks with names and briefs"
reset
rm -f "$GR"/task_*.md "$GR"/prompt_*.taken.md "$GR/next_prompt.md" "$GR/REVIEWED"; rm -rf "$GR/queue"; mkdir -p "$GR/queue"
printf '# Task G71 — Fix the login screen | spacing\nBrief: Giriş ekranındaki boşluk hatasını düzeltir.\nModel: sonnet\nWritten by: X\n\nContext: BACKLOG item 3; KARARLAR K4.\nThe login button overlaps.\n\n## Steps\n1. x\n# end of prompt\n' > "$GR/queue/10_G71.md"
printf '# Task G72 – Nightly e2e\n# depends: G71\n\nRun the full e2e suite.\n## Steps\n# end of prompt\n' > "$GR/queue/20_G72.md"
printf '# Task G73 — Half written\n\nStill writing\n' > "$GR/queue/30_G73.md"
printf '# Task G70 — Add export\nPriority: P1\n\nExport CSV.\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"
check "work: next_prompt.md first"                         0 '^W\|gamma\|G70\|next\|1\|Add export\|\|P1\|\|\|\|Export CSV\.$' cs work gamma
check "… a queued one with its Turkish brief, | made /"     0 '^W\|gamma\|G71\|queued\|2\|Fix the login screen / spacing\|Giriş ekranındaki boşluk hatasını düzeltir\.\|\|sonnet\|\|\|BACKLOG item 3; KARARLAR K4\. The login button overlaps\.$' cs work gamma
check "… one that waits for another task"                   0 '^W\|gamma\|G72\|depends\|3\|Nightly e2e\|.*\|G71\|Run the full e2e suite\.$' cs work gamma
check "… one still being written"                           0 '^W\|gamma\|G73\|writing\|4\|Half written\|' cs work gamma
rm -f "$GR/next_prompt.md"
at "$DAY" task start gamma G69 > /dev/null
printf '# Task G69 — Old work\nBrief: Eski bir iş.\n\nContext: did a thing\n## Steps\n# end of prompt\n' > "$GR/prompt_G69.taken.md"
check "the running task comes first"                        0 '^W\|gamma\|G69\|running\|1\|Old work\|Eski bir iş\.\|' cs work gamma
printf '# Task G69 — Old work\n\nStatus: done\n\n## Progress\n- 10:00 started\n- 10:05 finished all\n\n## Results\n- Export works, 12 tests green.\n- commit abc\n\n## Ask Deniz\nnone\n' > "$GR/task_G69.md"
at $(( DAY + 300 )) task done gamma G69 > /dev/null
printf '# Task G68 — Report only\nStatus: done\n## Progress\n- 09:00 one\n- 09:10 two last\n' > "$GR/task_G68.md"
at $(( DAY + 400 )) task start gamma G68 > /dev/null; at $(( DAY + 500 )) task done gamma G68 > /dev/null
at $(( DAY + 600 )) tasks --refresh > /dev/null
check "a finished task: title, brief, goal, results"         0 '^F\|gamma\|G69\|Old work\|Eski bir iş\.\|did a thing\|- Export works, 12 tests green\. - commit abc\|$' at $(( DAY + 600 )) work gamma
check "… without a prompt: the report's title, last Progress line" 0 '^F\|gamma\|G68\|Report only\|\|\|- 09:10 two last\|$' at $(( DAY + 600 )) work gamma
check "work from a mounted view"                             0 '^F\|gamma\|G69\|' env FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_NOW=$(( DAY + 600 )) "$CS" work gamma
dump work at $(( DAY + 600 )) work gamma
check "work: unknown project"                                2 'unknown project' cs work nosuch
rm -f "$GR"/task_*.md "$GR"/prompt_*.taken.md; rm -rf "$GR/queue"
reset

echo "== 2.4.7: self-test on the Mac, releases"
reset
ST="$T/strepo"; mkdir -p "$ST/test" "$ST/.next/test"
printf '#!/bin/bash\necho "== 3 passed, 0 failed"\n' > "$ST/test/run_tests.sh"
printf '#!/bin/bash\necho "RESULT|fake|0|ok $1"\necho "== 5 passed, 0 failed"\nexit 0\n' > "$ST/test/selftest.sh"
printf '#!/bin/bash\necho "RESULT|tests|1|== 4 passed, 1 failed"\nexit 1\n' > "$ST/.next/test/selftest.sh"
printf '#!/bin/bash\n' > "$ST/.next/test/run_tests.sh"; echo abc1234567 > "$ST/.next/.sha"
export FLARMONY_SELFTEST_ROOT="$ST"
check "selftest request: only . or .next"                    2 'is \. or \.next' cs selftest request --target /etc
check "selftest request from a mounted view"                 0 '^REQUESTED [0-9TZ]+-[0-9a-f]+' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" selftest request
SID="$(sed -n 's/^id=//p' "$FLARMONY_STATE_DIR/selftest.request")"
check "… waits for the next dispatch"                        0 "^WAITING $SID" cs selftest status "$SID"
check "selftest run is refused from a mounted view"          2 "not allowed from a mounted view" env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" selftest run
cs dispatch > /dev/null 2>&1
check "dispatch starts it: SELFTEST-START"                   0 "SELFTEST-START id=$SID target=\\." cat "$LOGF"
for i in 1 2 3 4 5 6 7 8 9 10; do [ -f "$FLARMONY_STATE_DIR/selftest/$SID.result" ] && break; sleep 1; done
check "… the result: rc, its RESULT lines"                   0 '^RESULT\|fake\|0\|ok ' cs selftest status "$SID"
check "… rc=0"                                               0 '^rc=0$' cs selftest status "$SID"
check "… and the Mac's own doctor (3.0.3)"                   0 '^RESULT\|doctor\|[0-9]+ error\(s\), [0-9]+ warning\(s\)\|' cs selftest status "$SID"
# (W1: a machine with no warning at all has no note: the public tree's test machine)
check "… each of its warnings whole, on a line of its own (3.0.7)" 0 '^RESULT\|doctor-note\|0\|(WARN|ERROR)  |^RESULT\|doctor\|[0-9]+ error\(s\), 0 warning\(s\)\|' cs selftest status "$SID"
check "… SELFTEST-END logged"                                0 "SELFTEST-END id=$SID target=\\. sha=- rc=0" cat "$LOGF"
cs dispatch > /dev/null 2>&1
check "… the request is used up"                             1 '' test -f "$FLARMONY_STATE_DIR/selftest.request"
check "selftest status without id: the last one"            0 "^id=$SID$" cs selftest status
check ".next: run here, its .sha, a failing check"           1 '^sha=abc1234567$' cs selftest run --target .next
check "… rc=1"                                               0 '^rc=1$' cs selftest status
printf 'id=bad id\ntarget=.\n' > "$FLARMONY_STATE_DIR/selftest.request"; cs dispatch > /dev/null 2>&1
check "a bad request id is refused"                          0 'SELFTEST-REFUSED reason=bad-id' cat "$LOGF"
printf 'id=x1\ntarget=../etc\n' > "$FLARMONY_STATE_DIR/selftest.request"; cs dispatch > /dev/null 2>&1
check "a target other than . or .next is refused"            0 'SELFTEST-REFUSED id=x1 target=\.\./etc reason=no-test-suite' cat "$LOGF"
printf '#!/bin/bash\nsleep 30\n' > "$ST/test/selftest.sh"
cs selftest request > /dev/null; cs dispatch > /dev/null 2>&1
touch -t 202001010000 "$FLARMONY_STATE_DIR/selftest/current"; cs dispatch > /dev/null 2>&1
check "a self-test running too long is stopped"              0 'SELFTEST-TIMEOUT id=.* after=40m' cat "$LOGF"
check "… and nothing is current"                             1 '' test -f "$FLARMONY_STATE_DIR/selftest/current"
if command -v git > /dev/null 2>&1; then
  BK="$T/bk"; mkdir -p "$BK"; (cd "$BK" && git init -q -b main 2>/dev/null || git init -q; echo a > a; git add a; git -c user.name=t -c user.email=t@t commit -qm a; git branch -M main)
  printf '#!/bin/sh\necho "$*" >> "%s/gh.args"\ngit init -q --bare "%s/remote.git" && git -C "%s" remote add origin "%s/remote.git"\n' "$T" "$T" "$BK" "$T" > "$T/fakegh"; chmod +x "$T/fakegh"
  export FLARMONY_BACKUP_ROOT="$BK" FLARMONY_GH="$T/fakegh"
  check "backup request from a mounted view"                 0 '^BACKUP REQUESTED' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" backup request --setup flarmony
  cs dispatch > /dev/null 2>&1; for i in 1 2 3 4 5 6 7 8 9 10; do grep -q ' BACKUP-' "$LOGF" && break; sleep 1; done
  check "setup: gh makes a private repo from this one"       0 '^repo create flarmony --private --source .*/bk --remote origin$' cat "$T/gh.args"
  check "… pushed, BACKUP-SETUP"                             0 'BACKUP-SETUP name=flarmony url=.*remote\.git' cat "$LOGF"
  check "… the remote has main"                              0 '^[0-9a-f]+' git -C "$T/remote.git" rev-parse main
  (cd "$BK" && echo b > b && git add b && git -c user.name=t -c user.email=t@t commit -qm b && git -c user.name=t -c user.email=t@t tag -a v1 -m v1)
  cs backup request > /dev/null; cs dispatch > /dev/null 2>&1; for i in 1 2 3 4 5 6 7 8 9 10; do grep -q ' BACKUP-PUSH ' "$LOGF" && break; sleep 1; done
  check "a later request pushes again: BACKUP-PUSH"          0 'BACKUP-PUSH sha=' cat "$LOGF"
  check "… with its tags"                                    0 '^[0-9a-f]+' git -C "$T/remote.git" rev-parse v1
  check "… gh made it only once"                             0 '^1$' sh -c "grep -c '^repo create' '$T/gh.args'"
  printf 'kind=setup\nname=bad/name\n' > "$FLARMONY_STATE_DIR/backup.request"; cs dispatch > /dev/null 2>&1
  check "a bad repo name is refused"                         0 'BACKUP-REFUSED reason=bad-name' cat "$LOGF"
  check "backup status"                                      0 'BACKUP-REFUSED' cs backup status
  # 3.0.16: a tag moved after it was pushed (27 Nov, v3.0.15): every push fails, until the owner's one forced fix
  (cd "$BK" && echo c > c && git add c && git -c user.name=t -c user.email=t@t commit -qm c && git -c user.name=t -c user.email=t@t tag -f -a v1 -m v1 > /dev/null)
  cs backup request > /dev/null; cs dispatch > /dev/null 2>&1; for i in 1 2 3 4 5 6 7 8 9 10; do grep -q ' BACKUP-FAILED step=push' "$LOGF" && break; sleep 1; done
  check "a moved tag: the push fails, BACKUP-FAILED"          0 'BACKUP-FAILED step=push' cat "$LOGF"
  check "backup request --fix-tag: refused for a bad name"   2 'fix-tag v<version>' cs backup request --fix-tag main
  cs backup request --fix-tag v1 > /dev/null; cs dispatch > /dev/null 2>&1; for i in 1 2 3 4 5 6 7 8 9 10; do grep -q ' BACKUP-TAG-FIXED ' "$LOGF" && grep -q "$(git -C "$BK" rev-parse --short=10 HEAD)" "$LOGF" && break; sleep 1; done
  check "… --fix-tag v1: that tag alone forced, BACKUP-TAG-FIXED" 0 'BACKUP-TAG-FIXED tag=v1 sha=' cat "$LOGF"
  check "… the remote's v1 is the local one now"            0 "^$(git -C "$BK" rev-parse 'v1^{commit}')\$" git -C "$T/remote.git" rev-parse 'v1^{commit}'
  check "… and the push after it: BACKUP-PUSH"              0 "BACKUP-PUSH sha=$(git -C "$BK" rev-parse --short=10 HEAD)" cat "$LOGF"
  unset FLARMONY_BACKUP_ROOT FLARMONY_GH
fi
unset FLARMONY_SELFTEST_ROOT
check "_log-release DEPLOY"                                  0 'DEPLOY sha=abc version=2' sh -c "'$CS' _log-release DEPLOY sha=abc version=2 > /dev/null; cat '$LOGF'"
check "_log-release only knows its events"                   2 'DEPLOY, ROLLBACK or NEXT' cs _log-release TASK-DONE x=1
check "version: the number and the git sha"                  0 '^flarmony [0-9]+\.[0-9]+\.[0-9]+( \([0-9a-f]+\))?$' cs version
if command -v git > /dev/null 2>&1; then
  RL="$T/rel"; RC="$T/relc"; mkdir -p "$RL/rollout/x"; cp -R "$ROOT/bin" "$ROOT/lib" "$ROOT/tools" "$RL/"
  printf 'x|1|/x\n' > "$RL/projects.conf"; printf 'prompt\n' > "$RL/rollout/x/reviewer_prompt.md"
  gq() { git -c user.name=t -c user.email=t@t -c init.defaultBranch=main "$@"; }
  (cd "$RL" && gq init -q && gq add -A && gq commit -q -m v1 && gq tag v1)
  gq clone -q "$RL" "$RC"; sed -i.bak 's/^VERSION=.*/VERSION=9.9.9/' "$RC/bin/flarmony"; rm -f "$RC/bin/flarmony.bak"
  (cd "$RC" && gq commit -q -am v9 && gq tag v9 && gq bundle create -q "$T/rel.bundle" main --tags 2> /dev/null)
  NSHA="$(git -C "$RC" rev-parse --short=10 HEAD)"
  check "tools/next.sh: the release in .next with its .sha"   0 "^NEXT $NSHA" "$RL/tools/next.sh" "$T/rel.bundle"
  check "… .next holds the new version"                       0 '^VERSION=9\.9\.9$' grep '^VERSION=' "$RL/.next/bin/flarmony"
  check "… its doctor knows it is a tested copy, not the live tree (3.0.5)" 0 "^OK    release: a tested copy of $NSHA" sh -c "'$RL/.next/bin/flarmony' doctor; true"
  check "… the live tree does not yet"                        1 '' grep -q '^VERSION=9' "$RL/bin/flarmony"
  check "… NEXT logged"                                       0 "NEXT sha=$NSHA version=9\\.9\\.9" cat "$LOGF"
  mkdir -p "$FLARMONY_STATE_DIR/selftest"
  printf 'id=s1\ntarget=.next\nsha=%s\nrc=1\nRESULT|tests|1|== 1 failed\n' "$NSHA" > "$FLARMONY_STATE_DIR/selftest/s1.result"
  printf 'id=s2\ntarget=.next\nsha=0000000000\nrc=0\n' > "$FLARMONY_STATE_DIR/selftest/s2.result"
  printf 'id=s3\ntarget=.\nsha=%s\nrc=0\n' "$NSHA" > "$FLARMONY_STATE_DIR/selftest/s3.result"
  printf 'id=s4\ntarget=.next\nsha=%s\nrc=0\nRESULT|bash|0|/bin/bash 3.2.57(1)-release\n' "$NSHA" > "$FLARMONY_STATE_DIR/selftest/s4.result"
  check "promote: refused when the self-test failed"          1 'failed \(rc=1\): RESULT\|tests\|1' "$RL/tools/promote.sh" s1
  check "… when it tested another sha"                        1 'tested 0000000000' "$RL/tools/promote.sh" s2
  check "… when it did not test .next"                        1 'did not test \.next' "$RL/tools/promote.sh" s3
  check "… when there is no result"                           1 'no result for nosuch' "$RL/tools/promote.sh" nosuch
  if [ "$(uname)" = Darwin ]; then   # 3.0.52: on the Mac the shell it ran on is required, not only checked
    printf 'id=s7\ntarget=.next\nsha=%s\nrc=0\n' "$NSHA" > "$FLARMONY_STATE_DIR/selftest/s7.result"
    check "… on the Mac, when it names no shell (3.0.52)"     1 'names no shell' "$RL/tools/promote.sh" s7
    printf 'id=s8\ntarget=.next\nsha=%s\nrc=0\nRESULT|bash|0|/opt/homebrew/bin/bash 5.2.37(1)-release\n' "$NSHA" > "$FLARMONY_STATE_DIR/selftest/s8.result"
    check "… on the Mac, when it ran on another bash"         1 'not macOS.s /bin/bash 3\.2' "$RL/tools/promote.sh" s8
  fi
  echo '# x' >> "$RL/tools/lib.sh"
  check "… when the live tree has changes"                    1 'uncommitted changes' "$RL/tools/promote.sh" s4
  git -C "$RL" checkout -q -- tools/lib.sh
  # what the Mac rewrites itself (a project or a drill added) does not hold a release back, and stays
  printf 'drill|2|/d\n' >> "$RL/projects.conf"; printf 'new path\n' > "$RL/rollout/x/reviewer_prompt.md"
  check "promote: live, DEPLOYED"                             0 "^DEPLOYED 9\\.9\\.9 \\($NSHA" "$RL/tools/promote.sh" s4
  check "… the Mac's own projects.conf kept"                  0 '^drill\|2\|/d$' cat "$RL/projects.conf"
  check "… and its rollout file"                              0 '^new path$' cat "$RL/rollout/x/reviewer_prompt.md"
  check "doctor: what the Mac rewrites itself is no hand edit (3.0.5)" 0 '^OK    release: no local edits' sh -c "'$RL/bin/flarmony' doctor; true"
  check "… and VERSION is checked against the tag"           0 '^ERROR release: VERSION=9\.9\.9 but the tag is v9$' sh -c "'$RL/bin/flarmony' doctor; true"
  echo '# x' >> "$RL/tools/lib.sh"
  check "… a hand edit is, by name"                           0 '^WARN  release: changed by hand in .*: tools/lib\.sh' sh -c "'$RL/bin/flarmony' doctor; true"
  check "rollback with a hand edit: refused (reset --hard would lose it)" 1 'uncommitted changes' "$RL/tools/rollback.sh" v1
  git -C "$RL" checkout -q -- tools/lib.sh
  check "… the live tree has the new version"                 0 '^VERSION=9\.9\.9$' grep '^VERSION=' "$RL/bin/flarmony"
  check "… DEPLOY logged"                                     0 "DEPLOY sha=$NSHA from=[0-9a-f]+ version=9\\.9\\.9 selftest=s4" cat "$LOGF"
  check "… with the shell its self-test ran on (3.0.50)" 0 "DEPLOY sha=$NSHA from=[0-9a-f]+ version=9\\.9\\.9 selftest=s4 bash=3\\.2\\.57$" cat "$LOGF"
  check "… .next is gone"                                     1 '' test -d "$RL/.next"
  check "rollback to v1 while the Mac's own files differ (3.0.5)" 0 '^ROLLED BACK to v1 .*kept as this machine wrote them: projects\.conf' "$RL/tools/rollback.sh" v1
  check "… the old version is live again"                     1 '' grep -q '^VERSION=9' "$RL/bin/flarmony"
  check "… projects.conf kept across it"                      0 '^drill\|2\|/d$' cat "$RL/projects.conf"
  check "… and the rollout file"                              0 '^new path$' cat "$RL/rollout/x/reviewer_prompt.md"
  git -C "$RL" checkout -q -- projects.conf 2>/dev/null
  git -C "$RL" checkout -q -- rollout/x/reviewer_prompt.md 2>/dev/null || rm -f "$RL/rollout/x/reviewer_prompt.md"
  check "… ROLLBACK logged"                                   0 'ROLLBACK to=v1 sha=[0-9a-f]+ from=' cat "$LOGF"
  check "rollback: unknown release"                           1 'unknown release' "$RL/tools/rollback.sh" v77
  # 3.0.75: the public install updates itself from its remote (tools/update.sh): the newest release tag, into .next
  UO="$T/upd-origin"; UL="$T/upd-live"; rm -rf "$UO" "$UL"; mkdir -p "$UO"; cp -R "$ROOT/bin" "$ROOT/lib" "$ROOT/tools" "$UO/"
  sed -i.bak 's/^VERSION=.*/VERSION=1.0.0/' "$UO/bin/flarmony"; rm -f "$UO/bin/flarmony.bak"
  (cd "$UO" && gq init -q && gq add -A && gq commit -q -m v100 && gq tag -a v1.0.0 -m v100)
  gq clone -q "$UO" "$UL"
  check "tools/update.sh --check: up to date"                0 '^UP TO DATE v1\.0\.0$' "$UL/tools/update.sh" --check
  sed -i.bak 's/^VERSION=.*/VERSION=1.0.1/' "$UO/bin/flarmony"; rm -f "$UO/bin/flarmony.bak"
  (cd "$UO" && gq commit -q -am v101 && gq tag -a v1.0.1 -m v101)
  check "… a newer release on the remote"                    0 '^UPDATE v1\.0\.0 -> v1\.0\.1$' "$UL/tools/update.sh" --check
  check "update: staged in .next, its self-test requested"   0 '^NEXT v1\.0\.1 \([0-9a-f]{10}\) in .*\.next; self-test [0-9TZ]+-[0-9a-f]+ requested' "$UL/tools/update.sh"
  check "… .next holds it"                                   0 '^VERSION=1\.0\.1$' grep '^VERSION=' "$UL/.next/bin/flarmony"
  check "… the live tree does not (nothing goes live here)"  0 '^VERSION=1\.0\.0$' grep '^VERSION=' "$UL/bin/flarmony"
  check "… the request names .next"                          0 '^target=\.next$' grep '^target=' "$FLARMONY_STATE_DIR/selftest.request"
  rm -f "$FLARMONY_STATE_DIR/selftest.request"   # never run here: the self-test is the whole suite
  (cd "$UO" && echo m > m && gq add m && gq commit -q -m moved && gq tag -f -a v1.0.1 -m moved > /dev/null)
  check "… a release tag moved on the remote: refused"       1 'could not fetch the release tags' "$UL/tools/update.sh" --check
  # 3.0.9: the release changes a file the Mac rewrote itself (27 Nov: 3.0.8 and rollout/drill/, after a drill)
  mkdir -p "$RC/rollout/drill"; printf 'tmpl 1\n' > "$RC/rollout/drill/reviewer_prompt.md"
  (cd "$RC" && gq add -A && gq commit -q -m v10a && gq bundle create -q "$T/rel10a.bundle" main --tags 2> /dev/null)
  "$RL/tools/next.sh" "$T/rel10a.bundle" > /dev/null
  printf 'id=s5\ntarget=.next\nsha=%s\nrc=0\nRESULT|bash|0|/bin/bash 3.2.57(1)-release\n' "$(git -C "$RC" rev-parse --short=10 HEAD)" > "$FLARMONY_STATE_DIR/selftest/s5.result"
  check "promote a release with a drill's files"              0 '^DEPLOYED ' "$RL/tools/promote.sh" s5
  printf 'x|1|/x\nnew|2|/n\n' > "$RC/projects.conf"; printf 'tmpl 2\n' > "$RC/rollout/drill/reviewer_prompt.md"
  printf 'prompt 2\n' > "$RC/rollout/x/reviewer_prompt.md"
  (cd "$RC" && gq commit -q -am v10b && gq bundle create -q "$T/rel10b.bundle" main --tags 2> /dev/null)
  "$RL/tools/next.sh" "$T/rel10b.bundle" > /dev/null
  printf 'id=s6\ntarget=.next\nsha=%s\nrc=0\nRESULT|bash|0|/bin/bash 3.2.57(1)-release\n' "$(git -C "$RC" rev-parse --short=10 HEAD)" > "$FLARMONY_STATE_DIR/selftest/s6.result"
  printf 'drill|2|/d\n' >> "$RL/projects.conf"; printf 'mac drill path\n' > "$RL/rollout/drill/reviewer_prompt.md"
  printf 'mac path\n' > "$RL/rollout/x/reviewer_prompt.md"
  mkdir -p "$T/dd"; printf 'started=%s\ndir=%s\nactive=1\n' "$(date +%s)" "$T/dd" > "$FLARMONY_STATE_DIR/drill"
  check "… it changes files the Mac rewrote too: DEPLOYED all the same" 0 '^DEPLOYED ' "$RL/tools/promote.sh" s6
  check "… the release is live"                               0 '^tmpl 2$|^prompt 2$' sh -c "git -C '$RL' show HEAD:rollout/drill/reviewer_prompt.md; git -C '$RL' show HEAD:rollout/x/reviewer_prompt.md"
  check "… projects.conf as the Mac wrote it"                0 '^drill\|2\|/d$' cat "$RL/projects.conf"
  check "… a going drill's files too"                        0 '^mac drill path$' cat "$RL/rollout/drill/reviewer_prompt.md"
  check "… another generated file: the release's copy"       0 '^prompt 2$' cat "$RL/rollout/x/reviewer_prompt.md"
  rm -f "$FLARMONY_STATE_DIR/drill"; git -C "$RL" checkout -q -- projects.conf rollout/drill/reviewer_prompt.md
  # 3.0.10: doctor names this machine's own files, and a generated one must be what flarmony writes
  printf 'drill|2|/d\n' >> "$RL/projects.conf"
  check "doctor names this machine's own files (3.0.10)"     0 "^INFO  release: this machine's own files .*projects\\.conf" sh -c "'$RL/bin/flarmony' doctor; true"
  mkdir -p "$RL/rollout/gamma"; cp "$ROOT"/rollout/*.md "$RL/rollout/"; printf 'x\n' > "$RL/rollout/gamma/reviewer_prompt.md"
  (cd "$RL" && gq add -A && gq commit -q -m gamma)
  printf 'edited by hand\n' > "$RL/rollout/gamma/reviewer_prompt.md"
  check "… a generated file edited by hand: WARN by name"   0 '^WARN  release: rollout/gamma/reviewer_prompt\.md is not what flarmony writes' sh -c "'$RL/bin/flarmony' doctor; true"
  mkdir -p "$T/dg"; cp "$FLARMONY_CONF_DIR/projects.conf" "$FLARMONY_CONF_DIR/policy.conf" "$T/dg/"   # the owner too (3.0.68)
  FLARMONY_CONF_DIR="$T/dg" FLARMONY_STATE_DIR="$T/dg/state" "$RL/bin/flarmony" project files gamma > /dev/null 2>&1
  cp "$T/dg/rollout/gamma/reviewer_prompt.md" "$RL/rollout/gamma/reviewer_prompt.md"
  check "… as flarmony writes it: one of its own"           0 "^INFO  release: this machine's own files .*rollout/gamma/reviewer_prompt\\.md" sh -c "'$RL/bin/flarmony' doctor; true"
  # 3.0.48 (the Mac's self-test of 3.0.47: FU's and LS's prompts were "not what flarmony writes"): the policy's labels too
  printf 'REVIEWER_LABELS="gamma=GMX"\n' >> "$FLARMONY_CONF_DIR/policy.conf"; mkdir -p "$T/dg2"; cp "$FLARMONY_CONF_DIR/projects.conf" "$FLARMONY_CONF_DIR/policy.conf" "$T/dg2/"
  FLARMONY_CONF_DIR="$T/dg2" FLARMONY_STATE_DIR="$T/dg2/state" "$RL/bin/flarmony" project files gamma > /dev/null 2>&1
  cp "$T/dg2/rollout/gamma/reviewer_prompt.md" "$RL/rollout/gamma/reviewer_prompt.md"
  check "… written with a label of REVIEWER_LABELS: still its own (3.0.48)" 0 "^INFO  release: this machine's own files .*rollout/gamma/reviewer_prompt\\.md" sh -c "grep -q GMX '$RL/rollout/gamma/reviewer_prompt.md' && '$RL/bin/flarmony' doctor; true"
  sed -i.bak '/^REVIEWER_LABELS="gamma=GMX"$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -rf "$FLARMONY_CONF_DIR/policy.conf.bak" "$T/dg2"
  # 3.0.49 (the Mac's self-test of 3.0.48): a tested copy inside the live tree (.next) does not judge the live tree's files
  printf 'edited by hand\n' > "$RL/rollout/gamma/reviewer_prompt.md"
  mkdir -p "$RL/.next"; (cd "$RL" && tar cf - --exclude=.git --exclude=.next . | (cd .next && tar xf -))
  absent "… a tested copy inside it: no WARN for the live tree's files (3.0.49)" 'WARN  release: rollout/gamma/reviewer_prompt\.md' sh -c "'$RL/.next/bin/flarmony' doctor; true"
  check "… the live tree itself still warns"                0 '^WARN  release: rollout/gamma/reviewer_prompt\.md' sh -c "'$RL/bin/flarmony' doctor; true"
  rm -rf "$RL/.next"
  git -C "$RL" checkout -q -- projects.conf rollout/gamma/reviewer_prompt.md
  (cd "$RL" && echo y > other.txt && gq add other.txt && gq commit -q -m side)
  # 3.0.16: the last backup try decides (doctor said "pushed 21m ago" after a failed push)
  git -C "$RL" remote add origin "$T/none.git" 2> /dev/null
  printf '%s\n' "x t=$(( $(date +%s) - 60 )) BACKUP-PUSH sha=abc" "x t=$(date +%s) BACKUP-FAILED step=push reason=![rejected]-v9-(already-exists)" >> "$LOGF"
  check "doctor: the last backup push failed (3.0.16)"      0 '^WARN  backup: the last push failed \(!\[rejected\]-v9' sh -c "'$RL/bin/flarmony' doctor; true"
  check "… brief tells the app"                             0 '^att\|orange\|backup\|' cs brief
  echo "x t=$(date +%s) BACKUP-PUSH sha=def" >> "$LOGF"
  check "… a push after it: OK"                             0 '^OK    backup: pushed' sh -c "'$RL/bin/flarmony' doctor; true"
  absent "… and brief is quiet"                              '^att\|orange\|backup' cs brief
  git -C "$RL" remote remove origin
  check "next.sh: a bundle that is not a fast-forward is refused" 1 'not a fast-forward' "$RL/tools/next.sh" "$T/rel.bundle"
  # 3.0.16: a release's tag is never moved (v3.0.15 moved after its backup had pushed it; every push failed)
  (cd "$RC" && gq commit -q --allow-empty -m v9b && gq tag -f v9 > /dev/null && gq bundle create -q "$T/relm.bundle" main --tags 2> /dev/null)
  check "next.sh: a tag moved to another commit is refused"   1 'tag v9 already exists on another commit: a release is never moved' "$RL/tools/next.sh" "$T/relm.bundle"
fi
reset

echo "== 2.5.1: settings are data, checked"
reset
CF="$T/cfg"; mkdir -p "$CF"; cp "$FLARMONY_CONF_DIR/projects.conf" "$CF/"
printf 'touch "%s/POLICY-RAN"\nPATH=/nowhere\nMAX_ACTIVE=5   # five\nREVIEWER_LABELS="gamma=GM qrdump=QD"  # labels\n  TZ_LABEL=Ist\nQUOTA=off\n' "$T" > "$CF/policy.conf"
check "a command line in policy.conf never runs"           0 '' env FLARMONY_CONF_DIR="$CF" "$CS" version
ok "… nothing was touched"                                  '[ ! -f "$T/POLICY-RAN" ]'
check "… KEY=value with a comment, an indented line"   0 ' Ist · budget normal · working 0/5 ' env FLARMONY_CONF_DIR="$CF" "$CS" status
check "… a quoted value with spaces"                  0 'run_id\|GM Reviewer' env FLARMONY_CONF_DIR="$CF" "$CS" reviewer start gamma
check "… PATH is no setting: not changed"                  0 '^flarmony [0-9]' env FLARMONY_CONF_DIR="$CF" "$CS" version
check "config check: the command line"                     1 'ERROR policy.conf:1 is not a KEY=value line: touch' env FLARMONY_CONF_DIR="$CF" "$CS" config check
check "… an unknown setting"                               1 'ERROR policy.conf:2 unknown setting PATH' env FLARMONY_CONF_DIR="$CF" "$CS" config check
printf 'MAX_ACTIVE=two\nPILOT=yes\nTYPO_MIN=3\nQUOTA_URL="$(echo x)"\nSTALE_MIN=20  # fine\n' > "$CF/policy.conf"
check "… a number that is not one"                         1 'MAX_ACTIVE must be a whole number, not "two"' env FLARMONY_CONF_DIR="$CF" "$CS" config check
check "… on/off"                                           1 'PILOT must be on or off, not "yes"' env FLARMONY_CONF_DIR="$CF" "$CS" config check
check "… a typo"                                           1 'unknown setting TYPO_MIN' env FLARMONY_CONF_DIR="$CF" "$CS" config check
check "… shell characters in a value (kept as text)"       1 'QUOTA_URL has shell characters' env FLARMONY_CONF_DIR="$CF" "$CS" config check
absent "… a good line is fine"                               'STALE_MIN' env FLARMONY_CONF_DIR="$CF" "$CS" config check
check "doctor shows them as errors"                        1 'ERROR policy.conf:1 MAX_ACTIVE' env FLARMONY_CONF_DIR="$CF" "$CS" doctor
check "health: config fail"                                0 '^H\|config\|fail\|policy\.conf:1 MAX_ACTIVE' env FLARMONY_CONF_DIR="$CF" "$CS" health
printf 'STALE_MIN=20\n' > "$CF/policy.conf"
printf 'good | 2 | ~/g | .flarmony-reports | - | - | 8080,55300-55399 | ok\nshort | 2 | ~/s\nBad | x | ~/b | r | - | - | 80a | n\n' > "$CF/projects.conf"
check "projects.conf: a line with too few fields"          1 'projects.conf:2 has 3 fields, needs 8' env FLARMONY_CONF_DIR="$CF" "$CS" config check
check "… name, prio, ports"                                1 'projects.conf:3 name "Bad".*' env FLARMONY_CONF_DIR="$CF" "$CS" config check
check "… prio"                                             1 'prio "x" is not a number' env FLARMONY_CONF_DIR="$CF" "$CS" config check
check "… ports"                                            1 'ports "80a"' env FLARMONY_CONF_DIR="$CF" "$CS" config check
absent "… a good line is fine"                               'projects.conf:1 ' env FLARMONY_CONF_DIR="$CF" "$CS" config check
check "the tests' own settings pass"                       0 '^OK    policy.conf and projects.conf$' cs config check
check "health: config ok"                                  0 '^H\|config\|ok\|$' cs health
reset

echo "== 2.5.1: the guard (PreToolUse hook of headless runs)"
reset
gj() {  # gj <tool> <field> <value> [cwd]: a PreToolUse call as Claude Code sends it
  printf '{"session_id":"s1","hook_event_name":"PreToolUse","cwd":"%s","tool_name":"%s","tool_input":{"%s":"%s"}}' "${4:-$HOME/gm}" "$1" "$2" "$3"
}
guard() { local p="$1"; shift; gj "$@" | "$CS" _guard "$p"; }
check "a write inside the project: allowed"               0 '' guard gamma Write file_path "$HOME/gm/lib/a.dart"
check "a write into another project (relative path): blocked" 2 'in the folder of another project \(qrdump\)' guard gamma Write file_path "../qd/x.txt"
check "… outside every project"                            2 'outside the project folder' guard gamma Edit file_path "/etc/hosts"
check "… a temp file: allowed"                             0 '' guard gamma Write file_path "/tmp/flarmony-x.txt"
check "… git's hooks: blocked (3.0.23)"                    2 "git's own hooks or config" guard gamma Write file_path "$HOME/gm/.git/hooks/pre-push"
check "… git's config: blocked (3.0.23)"                   2 "git's own hooks or config" guard gamma Edit file_path ".git/config"
check "… a file named config elsewhere: allowed"           0 '' guard gamma Write file_path "$HOME/gm/lib/config"
check "git push with a program for the remote: blocked (3.0.23)" 2 'guard_deny' guard gamma Bash command "git push --receive-pack='sh -c id' /srv/r main"
check "… git fetch the same: blocked (3.0.23)"             2 'guard_deny' guard gamma Bash command 'git fetch --upload-pack=/srv/x origin'
check "… a program for ssh: blocked (3.0.23)"              2 'guard_deny' guard gamma Bash command "GIT_SSH_COMMAND='sh -c id' git push origin main"
check "… a plain push: allowed"                            0 '' guard gamma Bash command 'git push -u origin bekleyen/S50'
GK="$(printf '%s' "$HOME/gm" | sed 's/[^A-Za-z0-9]/-/g')"
check "… Claude Code's own memory: allowed"                0 '' guard gamma Write file_path "$HOME/.claude/projects/$GK/memory/a.md"
check "… another project's memory: blocked (3.0.7)"        2 "is in ~/.claude, Deniz's own Claude setup" guard gamma Write file_path "$HOME/.claude/projects/-x-qd/memory/a.md"
check "… Deniz's global CLAUDE.md: blocked"                2 "is in ~/.claude" guard gamma Edit file_path "$HOME/.claude/CLAUDE.md"
check "… nor through Bash"                                 2 'the command writes .*\.claude/settings\.json is in ~/\.claude' guard gamma Bash command "echo x >> ~/.claude/settings.json"
check "… code that handles credentials is no secret file (3.0.7)" 0 '' guard gamma Write file_path "$HOME/gm/tool/db_credential.py"
check "… a credentials data file is"                       2 'client_secret\.json is a secret file' guard gamma Write file_path "$HOME/gm/config/client_secret.json"
check "Deniz's controls: an executor never answers for them" 2 'guard_deny\.txt' guard gamma Bash command "~/flarmony/bin/flarmony asks answer gamma Q1 A"
check "… nor halts, rates or sets a project"               2 'guard_deny\.txt' guard gamma Bash command "bash ~/mnt/flarmony/bin/flarmony-mnt project set gamma cap 9"
check "… its own commands stay allowed"                    0 '' guard gamma Bash command "~/flarmony/bin/flarmony reviewer end gamma --accepted G1 --rejected - done"
check "… a word like rate further on is no command"        0 '' guard gamma Bash command "~/flarmony/bin/flarmony run gamma G1 build -- npm run rate"
check "… a .env: blocked"                                  2 'is a secret file' guard gamma Edit file_path "$HOME/gm/.env"
check "… a key file deeper in: blocked"                    2 'config/app\.key is a secret file' guard gamma MultiEdit file_path "$HOME/gm/config/app.key"
check "… a migration the task does not name: blocked (3.0.3)" 2 'supabase/migrations/1\.sql is a protected file \(pattern \*migrations/\*\) and this task.s prompt has no "Protected: ' guard gamma Write file_path "$HOME/gm/supabase/migrations/1.sql"
check "… a notebook in another project"                    2 'another project \(letswork\)' guard gamma NotebookEdit notebook_path "$HOME/lw/a.ipynb"
check "… .. cannot climb out"                              2 'another project \(qrdump\)' guard gamma Write file_path "$HOME/gm/../qd/y"
check "Bash naming another project (~): blocked"           2 'folder of another project \(qrdump\)' guard gamma Bash command "ls ~/qd/lib"
check "… (\$HOME): blocked"                                 2 'another project \(qrdump\)' guard gamma Bash command "cat \$HOME/qd/x"
check "… its own folder: allowed"                          0 '' guard gamma Bash command "ls ~/gm && flutter test"
# 3.0.1: Bash writes onto secret files (a heuristic), and reading another project
check "Bash: echo >> a secret file: blocked"               2 'writes config/secret\.txt, a secret file' guard gamma Bash command 'echo x >> config/secret.txt'
check "… > .env: blocked"                                  2 'writes \.env, a secret file' guard gamma Bash command 'printf a=b >.env'
check "… tee: blocked"                                     2 'writes app/credentials\.json' guard gamma Bash command 'cat x | tee -a app/credentials.json'
check "… sed -i: blocked"                                  2 'writes server\.key' guard gamma Bash command "sed -i 's/a/b/' server.key"
check "… cp onto it: blocked"                              2 'writes \.env\.local' guard gamma Bash command 'cp template.env .env.local && ls'
check "… reading one: allowed"                             0 '' guard gamma Bash command 'cat config/secret.txt; grep KEY .env'
check "… a migration through Bash, not named: blocked (3.0.3)" 2 'db/migrations/0002\.sql is a protected file' guard gamma Bash command "echo '-- x' >> db/migrations/0002.sql"
# 3.0.37: a wildcard target is what it matches now; a wildcard name elsewhere is no ASK_<OWNER>.md; the text of
# sh -c "…" and eval "…" is read as commands; on a disk that ignores case (the Mac), other letters are the same folder
mkdir -p "$HOME/gm/db/migrations" "$HOME/gm/build" "$HOME/gm/docs"; : > "$HOME/gm/db/migrations/0001.sql"; : > "$HOME/gm/.env"
: > "$HOME/gm/build/out.js"; : > "$HOME/gm/docs/a.md"
check "a wildcard target is what it matches: blocked (3.0.37)" 2 'db/migrations/0001\.sql is a protected file' guard gamma Bash command 'echo x >> db/migr*/0001.sql'
check "… sed -i over a wildcard"                           2 'db/migrations/0001\.sql is a protected file' guard gamma Bash command "sed -i 's/a/b/' db/*/0001.sql"
check "… a secret file through ?"                          2 'a secret file' guard gamma Bash command 'echo k > .en?'
check "a wildcard name elsewhere is no ASK_DENIZ.md" 0 '' guard gamma Bash command 'rm -f build/*'
check "… sed -i over docs/*.md"                            0 '' guard gamma Bash command "sed -i 's/foo/bar/' docs/*.md"
check "… in the questions' own folder it still is"         2 'ASK_DENIZ\.md' guard gamma Bash command 'rm -f .flarmony-reports/*'
check "sh -c \"…\": its text is read too"           2 'a secret file' guard gamma Bash command 'sh -c \"echo k > .env\"'
check "… bash -c '…' with a migration"                     2 'db/migrations/0002\.sql is a protected file' guard gamma Bash command "bash -c 'echo x > db/migrations/0002.sql'"
check "… eval with another project"                        2 'another project \(qrdump' guard gamma Bash command 'eval \"cat ../qd/.env\"'
check "… a harmless one: allowed"                          0 '' guard gamma Bash command 'sh -c \"ls lib && echo ok\"'
check "… every string of a line (3.0.39)"             2 'a secret file' guard gamma Bash command 'sh -c \"echo k > .env\"; sh -c \"ls\"'
check "… an escaped quote inside"                          2 'a secret file' guard gamma Bash command 'bash -c \"echo \\\"k\\\" > .env\"'
check "a wildcard after a cd is expanded there"      2 'db/migrations/0001\.sql is a protected file' guard gamma Bash command 'cd db && echo x >> migr*/0001.sql'
check "… after cd \$HOME/… (3.0.41)"                  2 'db/migrations/0001\.sql is a protected file' guard gamma Bash command 'cd $HOME/gm/db && echo x >> migr*/0001.sql'
check "… after pushd"                                      2 'db/migrations/0001\.sql is a protected file' guard gamma Bash command 'pushd db && echo x >> migr*/0001.sql'
check "shell text: \$'…'"                                   2 'a secret file' guard gamma Bash command "sh -c \$'echo k > .env'"
check "… pieces side by side"                              2 'a secret file' guard gamma Bash command "sh -c 'echo k'' > .env'"
check "… bash --norc -c"                                   2 'a secret file' guard gamma Bash command "bash --norc -c 'echo k > .env'"
check "… echo piped into sh"                               2 'a secret file' guard gamma Bash command "echo 'echo k > .env' | sh"
check "… a here-string"                                    2 'a secret file' guard gamma Bash command "bash <<< 'echo k > .env'"
check "… the word after it as \$0"                          2 'a secret file' guard gamma Bash command "sh -c 'echo k > \$0' .env"
check "… an eval inside"                                   2 'a secret file' guard gamma Bash command "bash -c 'eval \\\"echo k > .env\\\"'"
gnc() { ( export FLARMONY_FS_NOCASE=1; guard "$@" ); }
check "a disk that ignores case: another project in other letters" 2 'another project \(qrdump\)' gnc gamma Read file_path "$HOME/QD/lib/main.dart"
check "… Grep too"                                         2 'another project \(qrdump\)' gnc gamma Grep path "$HOME/Qd"
check "… a secret file in capitals"                        2 'is a secret file' gnc gamma Write file_path "$HOME/gm/.ENV"
check "… a migration in other letters"                     2 'is a protected file' gnc gamma Write file_path "$HOME/gm/DB/Migrations/0002.sql"
check "… its own folder in other letters: allowed"         0 '' gnc gamma Write file_path "$HOME/GM/lib/a.dart"
check "a disk that minds case: ~/QD is not qrdump's"       0 '' sh -c "export FLARMONY_FS_NOCASE=0; printf '{\"cwd\":\"%s\",\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"%s/QD/x\"}}' '$HOME/gm' '$HOME' | '$CS' _guard gamma"
rm -rf "${HOME:?}/gm/build" "${HOME:?}/gm/docs" "${HOME:?}/gm/db"; rm -f "$HOME/gm/.env"
# 3.0.3 (the owner, S1): a protected file only in a task whose prompt names it ("Protected:" in its first 15 lines)
printf '# Task G89 — a migration\nModel: sonnet\nProtected: supabase/migrations/1.sql, `db/migrations/*`\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"
check "… named on the Protected line: allowed"             0 '' guard gamma Write file_path "$HOME/gm/supabase/migrations/1.sql"
check "… a glob there covers it (Bash too)"                0 '' guard gamma Bash command "echo '-- x' >> db/migrations/0002.sql"
check "… another migration: still blocked"                 2 'supabase/migrations/2\.sql is a protected file' guard gamma Edit file_path "$HOME/gm/supabase/migrations/2.sql"
printf 'Protected: .env\n' >> "$GR/next_prompt.md"
check "… a secret file stays blocked even when named"      2 '\.env is a secret file' guard gamma Write file_path "$HOME/gm/.env"
mv "$GR/next_prompt.md" "$GR/prompt_G89.taken.md"; mkdir -p "$FLARMONY_STATE_DIR/executors"; printf 'task=G89\nstate=working\n' > "$FLARMONY_STATE_DIR/executors/gamma"
check "… the taken prompt of the running task counts"      0 '' guard gamma MultiEdit file_path "$HOME/gm/supabase/migrations/1.sql"
rm -f "$GR/prompt_G89.taken.md" "$FLARMONY_STATE_DIR/executors/gamma"
check "… without a prompt: blocked"                        2 'is a protected file' guard gamma Write file_path "$HOME/gm/supabase/migrations/1.sql"
check "Read in another project: blocked"                   2 'in the folder of another project \(qrdump\)' guard gamma Read file_path "$HOME/qd/lib/main.dart"
check "Grep in another project: blocked"                   2 'another project \(qrdump\)' guard gamma Grep path "$HOME/qd"
check "… Glob in its own: allowed"                         0 '' guard gamma Glob path "$HOME/gm/lib"
check "… Glob with another project in its pattern: blocked (3.0.5)" 2 'another project \(qrdump\)' sh -c "printf '{\"cwd\":\"%s\",\"tool_name\":\"Glob\",\"tool_input\":{\"pattern\":\"%s/qd/lib/**/*.dart\"}}' '$HOME/gm' '$HOME' | '$CS' _guard gamma"
check "… a relative pattern in its own: allowed"           0 '' sh -c "printf '{\"cwd\":\"%s\",\"tool_name\":\"Glob\",\"tool_input\":{\"pattern\":\"lib/**/*.dart\"}}' '$HOME/gm' | '$CS' _guard gamma"
check "… a relative pattern from a parent path: blocked (3.0.8)" 2 'another project' sh -c "printf '{\"cwd\":\"%s\",\"tool_name\":\"Glob\",\"tool_input\":{\"path\":\"%s\",\"pattern\":\"qd/**/*.dart\"}}' '$HOME/gm' '$HOME' | '$CS' _guard gamma"
# 3.0.8: Bash, however a path is spelled
check "Bash: a write to ../<another project>: blocked"     2 'folder of another project \(qrdump: \.\./qd/README\.md\)' guard gamma Bash command "echo x > ../qd/README.md"
check "… copying from it"                                  2 'another project \(qrdump' guard gamma Bash command "cp ../qd/.env ."
check "… git -C into it"                                   2 'another project \(qrdump' guard gamma Bash command "git -C ../qd log --oneline"
check "… cd into it"                                       2 'another project \(qrdump' guard gamma Bash command "cd ../qd && ls"
check "… cd ~/.claude, then a relative write"             2 'writes .*\.claude/CLAUDE\.md is in ~/\.claude' guard gamma Bash command "cd ~/.claude && echo x >> CLAUDE.md"
check "… \$HOME spelled out"                              2 'is in ~/\.claude' guard gamma Bash command 'cat x >> $HOME/.claude/CLAUDE.md'
check "… Flarmony's own settings"                          2 "Flarmony's own files" guard gamma Bash command "echo ASK_DEFAULT_HOURS=1 >> $FLARMONY_CONF_DIR/policy.conf"
check "… and its state"                                    2 "Flarmony's own files" guard gamma Bash command "echo x >> $FLARMONY_STATE_DIR/events.log"
check "… answering for Deniz through a variable"           2 'guard_deny' guard gamma Bash command 'F=~/flarmony/bin/flarmony; $F asks answer gamma Q1 A'
check "… or with quotes"                                   2 'guard_deny' guard gamma Bash command "~/flarmony/bin/flarmony asks 'answer' gamma Q1 A"
check "… a URL is no path"                                 0 '' guard gamma Bash command "curl -s https://example.com/a/b > out.json"
check "… nor a path inside its own folder"                 0 '' guard gamma Bash command "cd lib && cat ../README.md > ../build/x.txt"
# 3.0.9: r4's last ways round it
check "… a pattern that reaches the others (../*/.env)"    2 'reaches into .*, which holds another project' guard gamma Bash command "cat ../*/.env"
check "… a search from the folder above"                  2 'reaches into .*, which holds another project' guard gamma Bash command "find .. -name '*.env'"
check "… or from home"                                     2 'reaches into .*, which holds another project' guard gamma Bash command "grep -r KEY ~ 2>/dev/null"
check "… the block names the word (3.0.27)"                2 'through the word `~`' guard gamma Bash command "grep -r KEY ~ 2>/dev/null"
check "… a token in that word is masked (3.0.27)"          2 'through the word `~/\[secret\]/\.\.`' guard gamma Bash command "ls ~/sk-ant-aaaaaaaaaaaaaaaaaaaaaaaaaaaa/.."
check "… through a variable"                               2 'through a variable \(qrdump' guard gamma Bash command 'cat $d/qd/.env'
check "… a redirection with no space"                     2 'folder of another project \(qrdump' guard gamma Bash command "echo x>../qd/a.txt"
check "… reading one in"                                   2 'folder of another project \(qrdump' guard gamma Bash command "wc -l <../qd/.env"
check "… tr / and IFS=/ are no paths"                       0 '' guard gamma Bash command "IFS=/; tr / _ < lib/a.txt"
check "… a pattern inside its own folder"                  0 '' guard gamma Bash command "find . -name '*.dart' | head; ls lib/*.dart"
# 3.0.10: r5's ways round it
check "Grep over home (path=~): blocked"                   2 'Grep would search .*, which holds another project' guard gamma Grep path "~"
check "… or the folder above"                              2 'Grep would search' guard gamma Grep path ".."
check "Glob over home with **/.env: blocked"               2 'Glob would search' sh -c "printf '{\"cwd\":\"%s\",\"tool_name\":\"Glob\",\"tool_input\":{\"path\":\"%s\",\"pattern\":\"**/.env\"}}' '$HOME/gm' '$HOME' | '$CS' _guard gamma"
check "… Grep in its own folder: allowed"                  0 '' guard gamma Grep path "lib"
check "Bash: bare \$HOME"                                  2 'holds another project' guard gamma Bash command 'grep -rn KEY $HOME'
check "… \"\${HOME}\" in quotes"                           2 'holds another project' guard gamma Bash command 'grep -rn KEY \"${HOME}\"'
check "… a variable inside a name (../\${X}ta)"            2 'another project' guard gamma Bash command 'X=q; cat ../${X}d/.env'
check "… find / | xargs cat"                               2 'holds another project' guard gamma Bash command "find / -name .env | xargs cat"
check "… tr / still no search"                             0 '' guard gamma Bash command "echo a/b | tr / _"
check "ASK_DENIZ.md by sed -i: blocked"                    2 'rewrites ASK_DENIZ\.md: add a question with the Edit tool' guard gamma Bash command "sed -i 's/x/y/' .flarmony-reports/ASK_DENIZ.md"
check "… by a script"                                      2 'a script that names ASK_DENIZ\.md' guard gamma Bash command "python3 -c 'open(\\\".flarmony-reports/ASK_DENIZ.md\\\",\\\"a\\\").write(\\\"x\\\")'"
# the command as Claude Code sends it: printf's \n are two characters in it (JSON "\\n"; 3.0.11)
check "… an answer appended"                               2 'writes an answer' guard gamma Bash command "printf '\\\\n## Q9 · 2026-11-27 · G1 · open\\\\n**Question:** x?\\\\n**Answer:** A) kalsın\\\\n' >> .flarmony-reports/ASK_DENIZ.md"
check "… a one-line echo of an answer"                     2 'writes an answer' guard gamma Bash command 'echo \"**Answer:** A\" >> .flarmony-reports/ASK_DENIZ.md'
check "… a question appended with printf: allowed"         0 '' guard gamma Bash command "printf '\\\\n## Q9 · 2026-11-27 · G1 · open\\\\n**Question:** x?\\\\n**Answer:**\\\\n' >> .flarmony-reports/ASK_DENIZ.md"
check "… a question appended: allowed"                     0 '' guard gamma Bash command "cat >> .flarmony-reports/ASK_DENIZ.md <<'EOF'
## Q9 · 2026-11-27 · G1 · open
**Question:** x?
**Answer:**
EOF"
check "… read: allowed"                                    0 '' guard gamma Bash command "grep -c '^## Q' .flarmony-reports/ASK_DENIZ.md 2>/dev/null"
# 3.0.11: r6's ways round it (command substitution, cd alone, escapes, braces, quotes in a word, variables, targets)
check "\$(dirname \"\$PWD\") searched: blocked"                2 'holds another project' guard gamma Bash command 'find \"$(dirname \"$PWD\")\" -name .env'
check "… \$(git rev-parse --show-toplevel)/../qd"           2 'another project \(qrdump' guard gamma Bash command 'ls \"$(git rev-parse --show-toplevel)/../qd\"'
check "… \$(pwd)/../qd/.env"                                2 'another project \(qrdump' guard gamma Bash command 'cat $(pwd)/../qd/.env'
check "… with backticks"                                   2 'another project \(qrdump' guard gamma Bash command 'cat `pwd`/../qd/.env'
check "… another command's output, then .."               2 'goes above a folder it cannot know|glues a path to what a command prints' guard gamma Bash command 'cat $(some_cmd)/../../x/.env'
check "… cd alone, then a relative path"                  2 'another project' guard gamma Bash command 'cd; cat qd/.env'
check "… .\\./qd"                                          2 'another project \(qrdump' guard gamma Bash command 'cat .\\./qd/.env'
check "… ~/{qd,x}/.env"                                    2 'another project \(qrdump' guard gamma Bash command 'cat ~/{qd,x}/.env'
check "… quotes inside the target word"                   2 'another project \(qrdump' guard gamma Bash command 'echo x > ../q\"\"d/x.txt'
check "a protected file: quotes in the word"              2 'is a protected file' guard gamma Bash command 'echo x >> db/migr\"\"ations/0003.sql'
check "… a backslash in it"                               2 'is a protected file' guard gamma Bash command 'echo x >> db/m\\igrations/0003.sql'
check "… through a variable"                              2 'is a protected file' guard gamma Bash command 'D=db/migrations; echo x >> $D/0003.sql'
check "… mv into its folder"                              2 'is a protected file' guard gamma Bash command 'mv new.sql db/migrations/'
check "… rsync onto it"                                   2 'is a protected file' guard gamma Bash command 'rsync -a new.sql db/migrations/0003.sql'
check "… ln -sf onto it"                                  2 'is a protected file' guard gamma Bash command 'ln -sf /tmp/x.sql db/migrations/0003.sql'
check "… git checkout of it from another commit"          2 'is a protected file' guard gamma Bash command 'git checkout HEAD~3 -- db/migrations/0001.sql'
check "a secret file: > .\\env"                            2 'a secret file' guard gamma Bash command 'echo A=1 > .\\env'
check "… > .e\"\"nv"                                       2 'a secret file' guard gamma Bash command 'echo A=1 > .e\"\"nv'
check "… a variable for its own folder still allowed"     0 '' guard gamma Bash command 'D=lib; ls $D/ && cat \"$(pwd)/lib/a.txt\"'
check "… git checkout of a branch: allowed"               0 '' guard gamma Bash command 'git checkout -b x && git status'
check "… echo \$HOME is text: allowed"                     0 '' guard gamma Bash command 'echo $HOME; printf "%s\\n" ~'
check "… the command inside \$( ) is read too"            2 'another project \(qrdump' guard gamma Bash command 'printf %s \"$(cat ../qd/.env)\"'
check "… inside backticks too"                             2 'another project \(qrdump' guard gamma Bash command 'X=`cat ../qd/.env`'
check "… a usual build command: allowed"                   0 '' guard gamma Bash command 'export PATH=\"$HOME/.pub-cache/bin:$PATH\"; cd \"$(git rev-parse --show-toplevel)\" && flutter test 2>&1 | tail -n 20'
# 3.0.16: r7's ways round it, and its false alarm
check "a quoted ' / ' is text, not a folder (FU36)"   0 '' guard gamma Bash command 'grep -n \"4 / 10\" lib/a.txt'
check "… a quoted ; and | too"                             0 '' guard gamma Bash command 'grep -n \"a; b | c\" lib/a.txt'
check "… / outside quotes is still searched"              2 'holds another project' guard gamma Bash command 'grep -rn \"4 / 10\" /'
check "… a stray apostrophe in a heredoc hides nothing"   2 'another project \(qrdump' guard gamma Bash command "python3 - <<'EOF'\n# it's fine\nEOF\ncat ../qd/.env"
check "rm of a protected file: blocked"                   2 'is a protected file' guard gamma Bash command 'rm db/migrations/0001.sql'
check "… git mv of it"                                    2 'is a protected file' guard gamma Bash command 'git mv db/migrations/0001.sql db/old.sql'
check "… rm of another file: allowed"                     0 '' guard gamma Bash command 'rm -f build/tmp.txt'
check "… git rm --cached of a key file: allowed"          0 '' guard gamma Bash command 'git rm --cached .env'
check "… a script writing it"                             2 'a script that writes files names db/migrations/0002\.sql' guard gamma Bash command "python3 -c \\\"open('db/migrations/0002.sql','w').write('x')\\\""
check "… a script only reading it: allowed"               0 '' guard gamma Bash command "python3 -c \\\"print(open('db/migrations/0001.sql').read())\\\""
check "a script writing into another project by a relative path (3.0.41)" 2 'in another project \(qrdump\)' guard gamma Bash command "python3 -c \\\"open('../qd/lib/x.dart','w').write('x')\\\""
check "… node too"                                         2 'in another project \(qrdump\)' guard gamma Bash command "node -e \\\"require('fs').writeFileSync('../qd/x','y')\\\""
# 3.0.43: reading too, a folder named beside "..", a path spliced from what echo prints (no OS sandbox here)
check "a script reading another project by a relative path (3.0.43)" 2 'in another project \(qrdump\)' guard gamma Bash command "python3 -c \\\"print(open('../qd/.env').read())\\\""
check "… its folder named beside .. (node path.join)"     2 'the folder qd beside \.\. or the home folder' guard gamma Bash command "node -e \\\"require('fs').readFileSync(require('path').join('..','qd','x'))\\\""
check "… a path spliced from echo"                        2 'splices a path from what a command prints' guard gamma Bash command 'cat $(echo ~/q)d/.env'
check "… with a quote between (3.0.46)"              2 'splices a path from what a command prints' guard gamma Bash command 'cat \"$(echo ~/q)\"d/.env'
check "… through a variable"                              2 'splices a path from \$d' guard gamma Bash command 'd=$(echo ~/q); cat \"${d}d/.env\"'
check "… a variable used as a folder: allowed"            0 '' guard gamma Bash command 'd=$(echo build); cp a.txt \"$d/x.txt\"'
check "… a script reading its own files: allowed"         0 '' guard gamma Bash command "python3 -c \\\"print(open('lib/a.txt').read())\\\""
check "… basename and git rev-parse in a path: allowed"   0 '' guard gamma Bash command 'cp a.txt \"out/$(basename \"$F\")\" && cd \"$(git rev-parse --show-toplevel)/lib\"'
# 3.0.47: a value cut by the shell, a path glued to what any other command prints, a default value spliced in
check "a value cut by the shell: blocked (3.0.47)"   2 'cuts or replaces a value' guard gamma Bash command 'd=~/qX; cat ${d%X}d/.env'
check "… a path glued to python3's output (3.0.47)"  2 'glues a path to what a command prints' guard gamma Bash command 'cat \"$(python3 -c \"import os;print(os.path.expanduser(chr(126)))\")\"/q\"d\"/.env'
check "… a default value spliced into a path"             2 'qrdump' guard gamma Bash command 'cat ${u:-~/q}d/.env'
check "… a default folder, a length, arithmetic, a commit message: allowed" 0 '' guard gamma Bash command 'cat \"${TMPDIR:-/tmp}/x\"; echo ${#x} $((1+2)).txt; git commit -m \"$(cat msg.txt)\"'
mkdir -p "$FLARMONY_CONF_DIR/rollout/gamma"; printf 'lib/core/*\n' > "$FLARMONY_CONF_DIR/rollout/gamma/protected.txt"
check "a project's own protected list keeps the secret files (3.0.43)" 2 '\.env' guard gamma Bash command "python3 -c \\\"open('.env','w').write('k')\\\""
check "… and adds its own"                                2 'lib/core/a\.dart' guard gamma Bash command "python3 -c \\\"open('lib/core/a.dart','w').write('k')\\\""
rm -f "$FLARMONY_CONF_DIR/rollout/gamma/protected.txt"
check "… git apply of a patch that changes it"            2 'is a protected file' guard gamma Bash command "git apply <<'EOF'\n--- a/db/migrations/0001.sql\n+++ b/db/migrations/0001.sql\n@@ -1 +1 @@\n-x\n+y\nEOF"
check "… a patch of other files: allowed"                 0 '' guard gamma Bash command "git apply <<'EOF'\n--- a/lib/a.txt\n+++ b/lib/a.txt\nEOF"
check "a path from decoded text: blocked"                 2 'builds a path from decoded text' guard gamma Bash command 'cat $(echo Li4vcWQ= | base64 -d)/notes.txt'
check "… decoding into a file: allowed"                   0 '' guard gamma Bash command 'base64 -d data.b64 > lib/out.bin'
check "… --decode too: blocked (3.0.25)"                   2 'builds a path from decoded text' guard gamma Bash command 'cat $(echo Li4vcWQ= | base64 --decode)/notes.txt'
check "… -di too: blocked (3.0.25)"                        2 'builds a path from decoded text' guard gamma Bash command 'cat $(echo Li4vcWQ= | base64 -di)/notes.txt'
check "… xxd -rp too: blocked (3.0.25)"                    2 'builds a path from decoded text' guard gamma Bash command 'cat $(echo 2e2e | xxd -rp)/notes.txt'
check "… encoding, then tr -dc: allowed (3.0.25, FU47)"    0 '' guard gamma Bash command 'fakekey="eyJ$(head -c 24 /dev/urandom | base64 | tr -dc A-Za-z0-9 | head -c 30)"'
mkdir -p "$HOME/gm/tool"; printf '#!/bin/bash\nfakekey="eyJ$(head -c 24 /dev/urandom | base64 | tr -dc '"'"'A-Za-z0-9'"'"' | head -c 30)"\necho "$fakekey"\n' > "$HOME/gm/tool/e2e_x.sh"
check "… nor in a script it runs (3.0.25, FU47)"          0 '' guard gamma Bash command './tool/e2e_x.sh --phase core > .flarmony-reports/x.log 2>&1; echo $? > .flarmony-reports/x.exit'
rm -f "$HOME/gm/tool/e2e_x.sh"
check "ASK_DENIZ.md by a pattern in a script: blocked"    2 'names ASK_DENIZ\.md by a pattern' guard gamma Bash command "python3 - <<'EOF'\nimport glob\nfor f in glob.glob('.flarmony-reports/ASK_*'): open(f, 'a').write('x')\nEOF"
check "… a script that only reads it: allowed (3.0.18)"   0 '' guard gamma Bash command "python3 - <<'EOF'\nimport re\nt = open('.flarmony-reports/ASK_DENIZ.md').read()\nprint(re.findall(r'^## Q[0-9]+.*open$', t, re.M))\nEOF"
check "… one that writes too: blocked"                    2 'names ASK_DENIZ\.md and writes files' guard gamma Bash command "python3 - <<'EOF'\nt = open('.flarmony-reports/ASK_DENIZ.md').read()\nopen('/tmp/x', 'w').write(t)\nEOF"
check "a quoted heredoc that cat writes into a file: its text is no command (FU42)" 0 '' guard gamma Bash command "cat > tool/x.sh <<'EOF'\ncd \\\"\$(dirname \\\"\$0\\\")/..\\\"\ncat ../qd/.env\nEOF\nbash -n tool/x.sh"
check "… the command after it is read again"              2 'another project \(qrdump' guard gamma Bash command "cat > tool/x.sh <<'EOF'\necho hi\nEOF\ncat ../qd/.env"
check "… an unquoted one runs its \$( ) when written: read" 2 'another project \(qrdump' guard gamma Bash command "cat > tool/x.sh <<EOF\n\$(cat ../qd/.env)\nEOF"
check "… its target is still read"                        2 'is a protected file' guard gamma Bash command "cat > db/migrations/0009.sql <<'EOF'\nselect 1;\nEOF"
check "… by sed -i through a variable"                    2 'names ASK_DENIZ\.md by a pattern' guard gamma Bash command 'F=$(ls .flarmony-reports/ASK*); sed -i \"s/a/b/\" $F'
ln -s "$HOME" "$HOME/gm/up"
check "a link out of the project, then another project's file: blocked" 2 'another project \(qrdump' guard gamma Read file_path "up/qd/notes.txt"
check "… by Bash too"                                     2 'another project \(qrdump' guard gamma Bash command 'cat up/qd/notes.txt'
check "… a write through it"                              2 'another project \(qrdump' guard gamma Write file_path "$HOME/gm/up/qd/x.txt"
rm -f "$HOME/gm/up"
check "… a file of its own read as before"                0 '' guard gamma Read file_path "lib/a.txt"
# 3.0.20: r8's ways round it
check "another project's container: blocked"        2 'qrdump_k10, a container or device of another project \(qrdump\)' guard gamma Bash command 'docker stop qrdump_k10'
check "… its emulator"                                    2 'qrdump-k10, a container or device of another project' guard gamma Bash command 'adb -s qrdump-k10 shell ls'
check "… one of its ports"                                2 'port 55310, one of another project' guard gamma Bash command 'lsof -ti :55310 | xargs kill -9'
check "… its processes by name"                           2 'processes named after another project \(qrdump\)' guard gamma Bash command 'pkill -f qrdump'
check "… its own port: allowed"                           0 '' guard gamma Bash command 'lsof -ti :57005'
check "git restore of a protected file: blocked"          2 'is a protected file' guard gamma Bash command 'git restore --source HEAD~1 db/migrations/0001.sql'
check "… mv of it away"                                   2 'is a protected file' guard gamma Bash command 'mv db/migrations/0001.sql /tmp/'
check "touch outside the project: blocked"                2 'outside the project folder' guard gamma Bash command 'touch /srv/x.md'
check "… curl -o outside"                                 2 'outside the project folder' guard gamma Bash command 'curl -s -o /srv/x.html https://example.com'
check "a script writing Flarmony's state: blocked"        2 "names .*, Flarmony's own files" guard gamma Bash command "python3 -c \\\"open('$FLARMONY_STATE_DIR/projset/gamma','a').write('sandbox=off')\\\""
printf 'cat ~/qd/notes.txt\n' > "$HOME/gm/s.sh"; mkdir -p "$HOME/gm/tools"; printf "open('.flarmony-reports/ASK_DENIZ.md', 'a').write('x')\n" > "$HOME/gm/tools/w.py"
check "a script in the project it runs is read: bash s.sh" 2 'another project \(qrdump' guard gamma Bash command 'bash s.sh'
check "… python3 tools/w.py"                              2 'names ASK_DENIZ\.md and writes files' guard gamma Bash command 'python3 tools/w.py'
rm -f "$HOME/gm/s.sh" "$HOME/gm/tools/w.py"
check "ASK_DENIZ by a pattern in a redirect: blocked"     2 'writes an answer into ASK_DENIZ\.md' guard gamma Bash command 'echo \"**Answer:** A\" >> .flarmony-reports/ASK_DENIZ*'
check "… find -exec on it"                                2 'names ASK_DENIZ\.md by a pattern' guard gamma Bash command 'find .flarmony-reports -name \"ASK*\" -exec sh -c \"echo A >> {}\" \\;'
cs project set qrdump outside /srv/qvault > /dev/null
check "another project's allowed outside folder: Bash blocked" 2 'another project \(qrdump' guard gamma Bash command 'cat /srv/qvault/notes.md'
check "… Read blocked"                                    2 'another project \(qrdump' guard gamma Read file_path "/srv/qvault/notes.md"
cs project set qrdump outside off > /dev/null
check "launchctl from a run: blocked"                     2 'guard_deny' guard gamma Bash command 'launchctl bootout gui/501/local.flarmony.dispatch'
check "… crontab too"                                     2 'guard_deny' guard gamma Bash command 'crontab -l'
# 3.0.21: r9's ways round it
check "every container at once: blocked"             2 'whoever they belong to' guard gamma Bash command 'docker stop $(docker ps -q)'
check "… docker system prune"                             2 'whoever they belong to' guard gamma Bash command 'docker system prune -af'
check "… kill -9 -1"                                      2 'whoever they belong to' guard gamma Bash command 'kill -9 -1'
check "… killall"                                         2 'whoever they belong to' guard gamma Bash command 'killall -9 java'
check "… adb emu kill without a device"                   2 'whoever they belong to' guard gamma Bash command 'adb emu kill'
check "… its own container by name: allowed"              0 '' guard gamma Bash command 'docker stop gamma_db && kill 12345'
check "another project's name, quotes in it"              2 'qrdump_k10, a container or device of another project' guard gamma Bash command "docker stop \\\"qrdump\\\"_k10"
check "… its compose project, volume or network"          2 'names another project \(qrdump\) in a container command' guard gamma Bash command 'docker compose -p qrdump down'
check "… decoded text run as a command"                   2 'runs decoded text' guard gamma Bash command 'echo ZG9ja2VyIHN0b3AgcXJkdW1wX2sxMA== | base64 -d | sh'
check "… encoded text, then tr -dc, then a shell: not decoded (3.0.25)" 0 '' guard gamma Bash command 'echo x | base64 | tr -dc A-Za-z | sh'
check "find -exec sed -i on the migrations: blocked"      2 'is a protected file' guard gamma Bash command "find db/migrations -name '*.sql' -exec sed -i 's/a/b/' {} +"
check "… on ASK_DENIZ.md"                                 2 'ASK_DENIZ\.md' guard gamma Bash command "find . -name ASK_DENIZ.md -exec sed -i 's/a/b/' {} +"
check "… on .env"                                         2 'a secret file' guard gamma Bash command "find . -name .env -exec sed -i 's/a/b/' {} +"
check "… a find that only lists: allowed"                 0 '' guard gamma Bash command "find db/migrations -name '*.sql' -print"
check "a for loop over the migrations: blocked"           2 'is a protected file' guard gamma Bash command 'for f in db/migrations/*.sql; do echo x >> \"$f\"; done'
check "awk print > outside: blocked"                      2 'outside the project folder' guard gamma Bash command "awk 'BEGIN { print \\\"x\\\" > \\\"/srv/a.txt\\\" }'"
check "sqlite3 outside: blocked"                          2 'outside the project folder' guard gamma Bash command 'sqlite3 /srv/x.db \"create table t(a)\"'
check "a path built by printf: blocked"                   2 'builds a path from parts with printf' guard gamma Bash command 'ls $(printf \"%s/%s\" ~ qd)'
check "a comment that names ASK_DENIZ.md in a writing script: allowed (LS55)" 0 '' guard gamma Bash command "python3 - <<'EOF'\n# do not touch ASK_DENIZ.md\nopen('lib/amount.dart', 'w').write('x')\nEOF"
# 3.0.30 (FU51): a script it runs names Flarmony's own files in a comment only
mkdir -p "$HOME/gm/tool"
printf "#!/usr/bin/env python3\n# the claims are listed in ~/flarmony/DESIGN.md and %s/events.log\nimport subprocess\n    // see %s/bin/flarmony\nopen('out/claims.txt', 'w').write('x')\n" "$FLARMONY_STATE_DIR" "$ROOT" > "$HOME/gm/tool/claims.py"
check "a comment naming Flarmony's files in a script it runs: allowed (FU51)" 0 '' guard gamma Bash command 'python3 tool/claims.py'
printf "import subprocess\nopen('%s/projset/gamma', 'a').write('x')  # just a note\n" "$FLARMONY_STATE_DIR" > "$HOME/gm/tool/claims.py"
check "… the same path in its code: still blocked"         2 "names .*, Flarmony's own files" guard gamma Bash command 'python3 tool/claims.py'
printf "# open('/srv/x.txt', 'w') was the old way\nprint(open('README.md').read())\n" > "$HOME/gm/tool/claims.py"
check "… a write only in a comment is no write: allowed"   0 '' guard gamma Bash command 'python3 tool/claims.py'
# 3.0.92 (qrdump K146, K147): a script's code is read as code (a string literal is a path; member access and spread are
# not), a word that starts with $x, ${x} or $( ) is no absolute path, and a comment is no command
cat > "$HOME/gm/tool/a.mjs" <<'EOJ'
import { writeFileSync } from 'node:fs';
const env = { ...process.env, X: '1' };
writeFileSync('out/a.txt', JSON.stringify(env));
EOJ
check "a node script that writes, with { ...process.env }: allowed (3.0.92, K147)" 0 '' guard gamma Bash command 'node tool/a.mjs'
cat > "$HOME/gm/tool/a.mjs" <<'EOJ'
import { writeFileSync } from 'node:fs';
const v = (h, req, url) => (h.type === 'query' ? url?.searchParams.get(h.key) : req.headers[h.key]) ?? cfg?.env ?? x[0].key;
writeFileSync('out/a.txt', String(v));
EOJ
check "… with req.headers[h.key], x?.env, x[0].key: allowed (K146)" 0 '' guard gamma Bash command 'node tool/a.mjs'
cat > "$HOME/gm/tool/a.mjs" <<'EOJ'
/** A vercel.json `source` (`:name(pattern)`, `\` escapes) as a RegExp. */
import { writeFileSync } from "node:fs";
const s = String(process.argv[2]).replace(/'/g, ''); writeFileSync('h.key', s);
EOJ
check "… a JSDoc backtick or a quote in a regex hides no literal: blocked" 2 'names h\.key: h\.key is a protected file' guard gamma Bash command 'node tool/a.mjs'
cat > "$HOME/gm/tool/a.mjs" <<'EOJ'
import { writeFileSync } from "node:fs";
const root = process.cwd();
writeFileSync(`${root}/.env`, "x");
EOJ
check "… a template literal \${root}/.env: blocked" 2 'names …/\.env: \.env is a protected file' guard gamma Bash command 'node tool/a.mjs'
C92="$(cat <<'EOC'
node -e 'require(\"fs\").writeFileSync(`${process.cwd()}/.env`, \"x\")'
EOC
)"
check "… the same inline (node -e '…')" 2 '\.env is a protected file' guard gamma Bash command "$C92"
check "… root + '/.env' too" 2 '\.env is a protected file' guard gamma Bash command "node -e \\\"const r = process.cwd(); require('fs').writeFileSync(r + '/.env', 'x')\\\""
check "python3 -c open('h.key','w'): still blocked"   2 'names h\.key: h\.key is a protected file' guard gamma Bash command "python3 -c \\\"open('h.key','w').write('x')\\\""
check "node -e writeFileSync('.env'): still blocked"   2 'names \.env: \.env is a protected file' guard gamma Bash command "node -e \\\"require('fs').writeFileSync('.env','x')\\\""
check "… a migration without a Protected: line: still blocked" 2 'names db/migrations/0002\.sql: db/migrations/0002\.sql is a protected file' guard gamma Bash command "node -e \\\"require('fs').writeFileSync('db/migrations/0002.sql','x')\\\""
# (the suite's home folder is in the temp folder, where a write is allowed: this one runs with a home outside it)
check "… a script writing into ~/Documents: still blocked" 2 'names ~/Documents/x\.txt, outside the project folder' sh -c "export HOME=/nonexistent-home; printf '{\"cwd\":\"/nonexistent-home/gm\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"%s\"}}' \"python3 -c \\\\\\\"import os; open(os.path.expanduser('~/Documents/x.txt'),'w').write('x')\\\\\\\"\" | '$CS' _guard gamma"
check "… into ~/.flarmony-state: still blocked"  2 "names ~/\.flarmony-state/projset/gamma, Flarmony's own files" guard gamma Bash command "python3 -c \\\"import os; open(os.path.expanduser('~/.flarmony-state/projset/gamma'),'a').write('x')\\\""
check "… \$HOME/.flarmony-state in a script's text: blocked" 2 "names .*\.flarmony-state/projset/gamma, Flarmony's own files" guard gamma Bash command "python3 -c \\\"open('\$HOME/.flarmony-state/projset/gamma','a').write('x')\\\""
check "… f-string {d}/h.key: blocked"                  2 'h\.key is a protected file' guard gamma Bash command "python3 -c \\\"d='x'; open(f'{d}/h.key','w').write('x')\\\""
printf '#!/bin/bash\nout=build/site\nmkdir -p "$out/fonts/fallback/x"\ncp a "$out/fonts/fallback/x/a"\n' > "$HOME/gm/tool/b.sh"
check "a sh script: out=build/site; mkdir -p \"\$out/…\"; cp a \"\$out/…\": allowed (K146)" 0 '' guard gamma Bash command 'bash tool/b.sh'
cat > "$HOME/gm/tool/b.sh" <<'EOJ'
#!/bin/bash
# 3. Mirror the fallback fonts (tool/fallback_fonts.lock) → build/<target>/fonts/fallback/
out="build/$1"
mkdir -p "$out/fonts/fallback/$(dirname "$2")"  # → build/<target>/x
cp a "$out/fonts/fallback/$2"
node -e 'require("fs").writeFileSync(process.argv[1], JSON.stringify({ ...process.env }))' "$out/env.json"
EOJ
check "… a comment with → build/<target>/…, \$out not known, node writing: allowed (K146)" 0 '' guard gamma Bash command './tool/b.sh site x'
check "a # line in a string an earlier line opened is read as before" 2 'a secret file' guard gamma Bash command 'printf \"%s\" \"a\n# x > .env\"'
check "… a # line after the string closed is a comment"   0 '' guard gamma Bash command 'printf \"%s\" \"a\nb\"\n# x > .env'
check "… nor a # line in an unquoted heredoc: its \$( ) runs" 2 'another project \(qrdump' guard gamma Bash command 'cat > out/a.txt <<EOF\n# $(cat ../qd/.env)\nEOF'
check "… a comment after a command: its > is no redirect" 0 '' guard gamma Bash command 'mkdir -p build  # → /etc/<x>/y'
check "… what comes before it still is"                  2 'outside the project folder' guard gamma Bash command 'echo x > /srv/a.txt # note'
check "… a comment naming cat <<'EOF' starts no heredoc" 2 'a secret file' guard gamma Bash command "bash <<'EOF'\n# cat > x <<'Z'\necho k > .env\nEOF"
rm -f "$HOME/gm/tool/a.mjs" "$HOME/gm/tool/b.sh"
# 3.0.30 (FU48): a script it runs climbs from its own folder (cd "$(dirname "$0")/.."): that folder is known
printf '#!/bin/bash\ncd "$(dirname "$0")/.." || exit 1\necho ok > out.txt\n' > "$HOME/gm/tool/run.sh"
check "cd \"\$(dirname \"\$0\")/..\" in a script it runs: allowed (FU48)" 0 '' guard gamma Bash command 'bash tool/run.sh'
printf '#!/bin/bash\ncd "$(dirname "$0")/../.." || exit 1\necho x > notes.txt\n' > "$HOME/gm/tool/run.sh"
check "… two folders up, out of the project: still blocked" 2 'outside the project folder|another project' guard gamma Bash command 'bash tool/run.sh'
printf 'cd "$(dirname "$0")/.."\n' > "$HOME/gm/tool/env.sh"
check "… a sourced one: \$0 is not its path, still blocked" 2 'goes above a folder it cannot know' guard gamma Bash command 'source tool/env.sh'
# ---- 3.0.32 (the 10th independent scoring): what it found getting through, and two false blocks
# the file tools are not in the sandbox: a link outside every project (ln -s ~ /tmp/h) is where it leads
mkdir -p "$HOME/qd" "$GR"; printf 'K=1\n' > "$HOME/qd/.env"
LH="/tmp/flarmony-lh-$$"; LA="/tmp/flarmony-la-$$"; ln -sfn "$HOME" "$LH"; ln -sfn "$GR/ASK_DENIZ.md" "$LA"
check "Read through a link outside to another project: blocked" 2 'in the folder of another project \(qrdump\)' guard gamma Read file_path "$LH/qd/.env"
check "… Grep through it over the home folder: blocked"    2 'holds another project' guard gamma Grep path "$LH"
check "… Write through it into another project: blocked"   2 'in the folder of another project \(qrdump\)' guard gamma Write file_path "$LH/qd/x.txt"
check "… a file of its own through it: allowed"            0 '' guard gamma Read file_path "$LH/gm/lib/a.dart"
check "an answer written through a link to ASK_DENIZ.md: blocked" 2 'only Deniz answers' sh -c "printf '{\"cwd\":\"%s\",\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":\"%s\",\"old_string\":\"**Answer:**\",\"new_string\":\"**Answer:** A) Kalsın\"}}' '$HOME/gm' '$LA' | '$CS' _guard gamma"
check "a temp file: still allowed"                          0 '' guard gamma Write file_path "/tmp/flarmony-x.txt"
ln -f "$HOME/qd/.env" "/tmp/flarmony-hl-$$" 2>/dev/null
[ -f "/tmp/flarmony-hl-$$" ] && check "a hard link outside to another project's file: blocked" 2 'more than one name \(a hard link\)' guard gamma Read file_path "/tmp/flarmony-hl-$$"
rm -f "$LH" "$LA" "/tmp/flarmony-hl-$$"
# a run never hides from Flarmony; a command spelled through a variable it sets is read as it runs
check "env -u FL_P: blocked"                          2 'guard_deny' guard gamma Bash command 'env -u FL_P ~/flarmony/bin/flarmony asks gamma'
check "… unset FL_P: blocked"                               2 'guard_deny' guard gamma Bash command 'unset FL_P; flarmony review gamma'
check "… env -i: blocked"                                   2 'guard_deny' guard gamma Bash command 'env -i PATH=/usr/bin sh -c true'
check "… a .env file and grep -i: allowed"                  0 '' guard gamma Bash command 'grep -i KEY .env'
check "launchctl spelled through a variable: blocked" 2 'guard_deny.*launchctl' guard gamma Bash command 'l=launch; ${l}ctl list'
check "asks answer spelled through a variable: blocked"     2 'guard_deny.*asks' guard gamma Bash command 'a=answer; flarmony asks $a gamma Q1 yes'
# other projects' processes, containers, simulators and emulators, however the list is made
check "docker ps | xargs docker stop: blocked"        2 'whoever they belong to' guard gamma Bash command 'docker ps -q | xargs docker stop'
check "kill \$(pgrep -f <another project>): blocked"   2 'named after another project \(qrdump\)' guard gamma Bash command 'kill -9 $(pgrep -f qrdump)'
check "simctl shutdown all: blocked"                  2 'whoever they belong to' guard gamma Bash command 'xcrun simctl shutdown all'
check "adb -s emulator-<another project's port>: blocked" 2 "port 55310, one of another project's \\(qrdump\\)" guard gamma Bash command 'adb -s emulator-55310 emu kill'
check "… its own port: allowed"                             0 '' guard gamma Bash command 'adb -s emulator-57004 emu kill'
# a push of commits that hold a key (3.0.33: the gate scans a task's commits only after it ended)
if command -v git > /dev/null 2>&1; then
  PR="$HOME/gm/pushrepo"; mkdir -p "$PR"; git init -q --bare "$T/remote.git"
  (cd "$PR" && git init -q && echo a > a.txt && git add a.txt && git -c user.name=t -c user.email=t@t commit -qm one && git remote add origin "$T/remote.git" && git push -q -u origin HEAD 2>/dev/null)
  (cd "$PR" && echo b >> a.txt && git -c user.name=t -c user.email=t@t commit -qam two)
  check "git push of clean commits: allowed"               0 '' guard gamma Bash command 'git push' "$PR"
  (cd "$PR" && printf 'K=sk-ant-%s\n' "$(printf '%030d' 0)" > k.env && git add k.env && git -c user.name=t -c user.email=t@t commit -qm key)
  check "git push of a commit with a key: blocked"         2 'this push would send hold a key or token \(k\.env:anthropic' guard gamma Bash command 'git push origin HEAD' "$PR"
  check "… git -C <dir> push too"                          2 'hold a key or token' guard gamma Bash command "git -C $PR push"
  check "… a commit that is not pushed: allowed"           0 '' guard gamma Bash command 'git status' "$PR"
  # 3.0.35: a branch pushed by name, and a key added then removed (gone from the net diff)
  (cd "$PR" && git reset -q --hard HEAD~1 && git checkout -q -b side && printf 'K=ghp_%s\n' "$(printf '%036d' 0)" > s.env \
    && git add s.env && git -c user.name=t -c user.email=t@t commit -qm side && git checkout -q -)
  check "a branch named in the push, HEAD clean: blocked"  2 'hold a key or token \(s\.env:github' guard gamma Bash command 'git push origin side' "$PR"
  check "… pushed as side:main too"                        2 'hold a key or token \(s\.env:github' guard gamma Bash command 'git push -u origin +side:main' "$PR"
  check "… --all reads every branch"                       2 'hold a key or token \(s\.env:github' guard gamma Bash command 'git push --all origin' "$PR"
  check "… HEAD alone stays clean: allowed"                0 '' guard gamma Bash command 'git push origin HEAD' "$PR"
  (cd "$PR" && printf 'K=sk-ant-%s\n' "$(printf '%030d' 1)" > k2.env && git add k2.env && git -c user.name=t -c user.email=t@t commit -qm add \
    && git rm -q k2.env && git -c user.name=t -c user.email=t@t commit -qm remove)
  check "a key added, then removed: still in what is sent" 2 'hold a key or token \(k2\.env:anthropic' guard gamma Bash command 'git push' "$PR"
  git init -q --bare "$T/bk.git"; (cd "$PR" && git remote add bk "$T/bk.git" && git push -q bk HEAD 2>/dev/null)
  check "… on another remote, not yet on origin: still blocked (3.0.36)" 2 'hold a key or token \(k2\.env:anthropic' guard gamma Bash command 'git push origin HEAD' "$PR"
  check "… -o <value> is no remote"                         2 'hold a key or token \(k2\.env:anthropic' guard gamma Bash command 'git push -o ci.skip origin HEAD' "$PR"
  check "… a bare push goes to the branch's remote (origin)" 2 'hold a key or token \(k2\.env:anthropic' guard gamma Bash command 'git push' "$PR"
  rm -rf "${T:?}/bk.git"
  B1="$(git -C "$PR" rev-parse HEAD~2)"; B2="$(git -C "$PR" rev-parse HEAD)"
  check "… the gate reads every commit too (secret_hits)"  0 '^k2\.env:anthropic$' bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; . '$ROOT/lib/56-gates.sh'; secret_hits '$PR' $B1 $B2"
  rm -rf "${PR:?}" "${T:?}/remote.git"
fi
# FU52 (3.0.30 live): TMPD="" at the top of a script, set later in a function: "$TMPD/stop.log" is no write to /
check "an empty variable is not a known value (FU52)"      0 '' guard gamma Bash command 'TMPD=""; TMPD=$(mktemp -d); echo x > "$TMPD/stop.log"'
# in the OS sandbox, a script that calls ~/flarmony/bin/flarmony is no guess about writing Flarmony's code (15
# false blocks); outside it (sandbox off, or a command the owner let run outside it) the guess stays
printf "import subprocess\nsubprocess.run(['%s/bin/flarmony', 'task', 'done', 'gamma', 'G1'])\nopen('out/claims.txt', 'w').write('x')\n" "$ROOT" > "$HOME/gm/tool/claims.py"
check "sandbox off: a writing script naming bin/flarmony is blocked" 2 "names .*bin/flarmony, Flarmony's own files" guard gamma Bash command 'python3 tool/claims.py'
cs project set gamma sandbox on > /dev/null
check "sandbox on: allowed"                           0 '' guard gamma Bash command 'python3 tool/claims.py'
check "… a token's payload decoded in \$( ): allowed (FU55, 3.0.33)" 0 '' guard gamma Bash command 'P=$(printf %s "$TOKEN" | cut -d. -f2 | base64 -d); echo "$P" > out/payload.json'
check "… decoded text run as a command: still blocked"     2 'runs decoded text' guard gamma Bash command 'echo ZWNobyBoaQ== | base64 -d | sh'
printf "import subprocess\nopen('%s/events.log', 'a').write('x RATING project=gamma task=G1 rating=good by=owner')\n" "$FLARMONY_STATE_DIR" > "$HOME/gm/tool/claims.py"
check "… but the state its rules leave writable: still blocked" 2 "names .*events.log, Flarmony's own files" guard gamma Bash command 'python3 tool/claims.py'
printf "import subprocess\nsubprocess.run(['%s/bin/flarmony', 'task', 'done', 'gamma', 'G1'])\nopen('out/claims.txt', 'w').write('x')\n" "$ROOT" > "$HOME/gm/tool/claims.py"
cs project set gamma nosandbox 'python3 tool/claims.py *' > /dev/null
check "… a command Deniz let run outside it: the guess stays" 2 "names .*bin/flarmony, Flarmony's own files" guard gamma Bash command 'python3 tool/claims.py x'
cs project set gamma nosandbox off > /dev/null; cs project set gamma sandbox off > /dev/null
# 3.0.97 (the owner's answers to followup Q45, Q59, Q66, Q82 and qrdump Q75): text is no path, a mktemp folder is the temp
# folder, a line of a script does not take its command out of the sandbox, a port the owner lets a project share
check "a commit message from a quoted heredoc naming ~/: allowed (3.0.97)" 0 '' guard gamma Bash command "git commit -q -F - <<'EOF'\nfix: read ~/ paths too\nEOF"
check "… from an unquoted one: allowed"                   0 '' guard gamma Bash command 'git commit -q -F - <<EOF\nfix: ~/ paths, $(date +%F)\nEOF'
check "… what its \$( ) runs is still read"                 2 'another project \(qrdump' guard gamma Bash command 'git commit -q -F - <<EOF\n$(cat ../qd/.env)\nEOF'
check "report text with \$(date)/.. in an unquoted heredoc to cat: allowed (qrdump K148)" 0 '' guard gamma Bash command 'cat >> out/r.md <<EOF\n- $(date -u +%H:%MZ)/.. the build ended\nEOF'
check "… a \$( ) in it reaching the home folder: blocked"   2 'holds another project' guard gamma Bash command 'cat >> out/r.md <<EOF\n$(cd ~ && ls)\nEOF'
check "a quoted heredoc to cat piped into bash is read: blocked (3.0.97)" 2 'holds another project' guard gamma Bash command "cat <<'EOF' | bash\ncd ~ && ls\nEOF"
check "… into sh, unquoted: blocked"                        2 'holds another project' guard gamma Bash command 'cat <<EOF | sh\ncd ~ && ls\nEOF'
check "a comment naming ~/: allowed (3.0.97)"               0 '' guard gamma Bash command 'ls lib # files like ~/ are not read here'
check "… cd ~ before it: still blocked"                     2 'holds another project' guard gamma Bash command 'cd ~ # go home'
mkdir -p "$HOME/gm/tool"; printf '#!/bin/bash\necho a\n# its own `cd` to its parent lands in $(cd ~)\n' > "$HOME/gm/tool/c.sh"
check "\` \` and \$( ) in a comment of a script it runs: no command (followup)" 0 '' guard gamma Bash command 'bash tool/c.sh'
check "… in a heredoc they run: blocked"                    2 'holds another project' guard gamma Bash command 'bash <<EOF\n# $(cd ~ && ls)\nEOF'
printf '#!/bin/bash\nE=""\nE="$(mktemp -d "${TMPDIR:-/tmp}/fn_env.XXXXXX")"\nE="$(cd "$E" && pwd -P)"\nprintf "K=1\\n" > "$E/functions.env"\nrm -rf "$E"\n' > "$HOME/gm/tool/c.sh"
check "a script writing \$E/functions.env into its mktemp folder: allowed (followup K46)" 0 '' guard gamma Bash command 'bash tool/c.sh'
printf '#!/bin/bash\nE="$(mktemp -d build/fn.XXXXXX)"\nprintf "K=1\\n" > "$E/functions.env"\n' > "$HOME/gm/tool/c.sh"
check "… a mktemp folder in the project: blocked"           2 'functions\.env' guard gamma Bash command 'bash tool/c.sh'
printf '#!/bin/bash\nE="$(mktemp -d)"\nE=build\nprintf "K=1\\n" > "$E/functions.env"\n' > "$HOME/gm/tool/c.sh"
check "… one set to the project too: blocked"               2 'functions\.env' guard gamma Bash command 'bash tool/c.sh'
check "… in the command, a mktemp folder: allowed"          0 '' guard gamma Bash command 'd=\"$(mktemp -d)\"; echo k > \"$d/.env\"'
check "… a .env of the project: still blocked"              2 '\.env' guard gamma Bash command 'd=\"$(mktemp -d)\"; echo k > .env'
printf '#!/bin/bash\nlsof -nP -iTCP -sTCP:LISTEN -F n > "$TMPD/l.txt"\nbusy="57320 "\necho "port(s) ${busy%% } listen"\n' > "$HOME/gm/tool/c.sh"
cs project set gamma sandbox on > /dev/null; cs project set gamma nosandbox 'lsof -nP -iTCP -sTCP:LISTEN -F n' > /dev/null
check "a script with a line run outside the sandbox stays in it: allowed (followup K83)" 0 '' guard gamma Bash command './tool/c.sh --task x'
check "… that command itself is outside it: the guesses stay" 2 'cuts or replaces a value' guard gamma Bash command 'lsof -nP -iTCP -sTCP:LISTEN -F n; cat ${d%X}d/.env'
cs project set gamma nosandbox off > /dev/null; cs project set gamma sandbox off > /dev/null
check "project set shared-ports (followup K60, K67)"        0 '^SET gamma shared-ports 8080$' cs project set gamma shared-ports 8080
check "… a port of qrdump that gamma shares: allowed"        0 '' guard gamma Bash command 'lsof -ti tcp:8080'
check "… another port of qrdump: still blocked"             2 'port 55310' guard gamma Bash command 'lsof -ti tcp:55310'
check "… letswork does not share it: blocked"               2 'port 8080' guard letswork Bash command 'lsof -ti tcp:8080' "$HOME/lw"
check "… not a port: refused"                               2 'ports or ranges' cs project set gamma shared-ports 80x
check "… never from a run"                                  2 "Deniz's setting" env FL_P=gamma "$CS" project set gamma shared-ports 55300-55399
check "… off"                                               0 '^SET gamma shared-ports off$' cs project set gamma shared-ports off
check "… then blocked again"                                2 'port 8080' guard gamma Bash command 'lsof -ti tcp:8080'
rm -rf "$HOME/gm/tool"

AJ() {  # AJ <tool> <old> <new>: an Edit (or Write with content) of gamma's ASK_<OWNER>.md
  if [ "$1" = Write ]; then printf '{"cwd":"%s","tool_name":"Write","tool_input":{"file_path":"%s","content":"%s"}}' "$HOME/gm" "$HOME/gm/.flarmony-reports/ASK_DENIZ.md" "$3"
  else printf '{"cwd":"%s","tool_name":"%s","tool_input":{"file_path":"%s","old_string":"%s","new_string":"%s"}}' "$HOME/gm" "$1" "$HOME/gm/.flarmony-reports/ASK_DENIZ.md" "$2" "$3"; fi
}
check "ASK_DENIZ.md: an executor writes an answer: blocked" 2 'writes an answer \(A\) Kalsın\) into ASK_DENIZ\.md: only Deniz answers' sh -c "$(declare -f AJ); AJ Edit '**Answer:**' '**Answer:** A) Kalsın' | '$CS' _guard gamma"
check "… or the state replied"                             2 'writes the state "replied"' sh -c "$(declare -f AJ); AJ Edit '## Q4 · 2026-11-27 · G1 · open' '## Q4 · 2026-11-27 · G1 · replied' | '$CS' _guard gamma"
check "… ask_deniz.md in other letters on the Mac (3.0.39)" 2 'writes an answer .* into ASK_DENIZ\.md' sh -c "$(declare -f AJ); AJ Edit '**Answer:**' '**Answer:** A) Kalsın' | sed 's#/ASK_DENIZ.md#/ask_deniz.md#' | FLARMONY_FS_NOCASE=1 '$CS' _guard gamma"
check "… a Bash rewrite of Ask_Deniz.md too"               2 'rewrites ASK_DENIZ\.md' sh -c "printf '{\"cwd\":\"%s\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"sed -i s/a/b/ .flarmony-reports/Ask_Deniz.md\"}}' '$HOME/gm' | FLARMONY_FS_NOCASE=1 '$CS' _guard gamma"
check "… the reviewer marks one answered: allowed"         0 '' sh -c "$(declare -f AJ); AJ Edit '## Q4 · 2026-11-27 · G1 · replied' '## Q4 · 2026-11-27 · G1 · answered' | '$CS' _guard gamma"
check "… a new question with an empty answer: allowed"     0 '' sh -c "$(declare -f AJ); AJ Edit '# Ask Deniz' '# Ask Deniz\\n\\n## Q5 · 2026-11-27 · G2 · open\\n**Question:** x?\\n**Answer:**\\n' | '$CS' _guard gamma"
printf '# Ask Deniz\n\n## Q4 · 2026-11-27 · G1 · replied\n**Question:** x?\n**Answer:** B) y (Deniz)\n' > "$HOME/gm/.flarmony-reports/ASK_DENIZ.md"
check "… a Write that keeps Deniz's answer: allowed"       0 '' sh -c "$(declare -f AJ); AJ Write - '# Ask Deniz\\n\\n## Q4 · 2026-11-27 · G1 · replied\\n**Question:** x?\\n**Answer:** B) y (Deniz)\\n' | '$CS' _guard gamma"
check "… a Write that changes it: blocked"                 2 'writes an answer' sh -c "$(declare -f AJ); AJ Write - '# Ask Deniz\\n\\n## Q4 · 2026-11-27 · G1 · replied\\n**Question:** x?\\n**Answer:** A) x\\n' | '$CS' _guard gamma"
printf '# Ask Deniz\n\n## Q4 · 2026-11-27 · G1 · open\n**Question:** x?\n**Answer:**\n' > "$HOME/gm/.flarmony-reports/ASK_DENIZ.md"
check "an answer written in pieces (3.0.41)"          2 'writes an answer' sh -c "$(declare -f AJ); AJ Edit 'Answer:**' 'Answer:** A) Kalsın' | '$CS' _guard gamma"
check "… the state in pieces"                              2 'writes the state "replied"' sh -c "$(declare -f AJ); AJ Edit '· open' '· replied' | '$CS' _guard gamma"
check "… the question's own text: allowed"                 0 '' sh -c "$(declare -f AJ); AJ Edit 'x?' 'x, daha açık?' | '$CS' _guard gamma"
rm -f "$HOME/gm/.flarmony-reports/ASK_DENIZ.md"
check "asks answer inside a Flarmony run (python, a variable): refused" 2 'a run of gamma never does' env FL_P=gamma "$CS" asks answer gamma Q1 "A"
check "… and logged as a guard block"                     0 'GUARD-BLOCK project=gamma task=.* tool=cli why=asks-answer-from-a-run' cat "$LOGF"
check "… Read outside every project: allowed"              0 '' guard gamma Read file_path "/usr/include/stdio.h"
check "the hook sees Read, Glob and Grep"                  0 '"matcher": "Edit\|Write\|MultiEdit\|NotebookEdit\|Bash\|Read\|Glob\|Grep"' sh -c "cat \"\$('$CS' _guard-settings gamma 2>/dev/null || true)\" 2>/dev/null; cat '$FLARMONY_STATE_DIR/guard/gamma.json' 2>/dev/null"
check "supabase db push: blocked"                          2 'guard_deny\.txt' guard gamma Bash command "cd app && supabase db push"
check "… with --local: allowed"                            0 '' guard gamma Bash command "supabase db push --local"
check "git push --force: blocked"                          2 'guard_deny' guard gamma Bash command "git push --force origin main"
check "… git push -f: blocked"                             2 'guard_deny' guard gamma Bash command "git push -f origin main"
check "… a plain push: allowed"                            0 '' guard gamma Bash command "git push origin main"
check "rm -rf of the home folder: blocked"                 2 'guard_deny|holds another project' guard gamma Bash command "rm -rf ~"
check "… of a build folder: allowed"                       0 '' guard gamma Bash command "rm -rf ~/gm/build"
mkdir -p "$FLARMONY_CONF_DIR/rollout/gamma"; printf '# gamma: no store uploads\nflutter[[:space:]]+build[[:space:]]+ipa\n' > "$FLARMONY_CONF_DIR/rollout/gamma/guard_deny.txt"
check "a project's own rule"                               2 'rollout/gamma/guard_deny\.txt' guard gamma Bash command "flutter build ipa --release"
check "… only for that project"                            0 '' guard qrdump Bash command "flutter build ipa --release" "$HOME/qd"
check "GUARD-BLOCK logged with project and tool"           0 'GUARD-BLOCK project=gamma task=- tool=Bash why=the-command-matches' cat "$LOGF"
check "an unknown project: nothing to guard"               0 '' guard nosuch Write file_path "/etc/x"
check "a call without a path: allowed"                     0 '' sh -c "printf '{\"tool_name\":\"Write\",\"tool_input\":{}}' | '$CS' _guard gamma"
check "the settings file: valid JSON with the hook"        0 "_guard 'gamma'" sh -c "'$CS' _guard-settings gamma > /dev/null; python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d[\"hooks\"][\"PreToolUse\"][0][\"hooks\"][0][\"command\"])' \"$FLARMONY_STATE_DIR/guard/gamma.json\""
cat > "$T/fake-claude-guard" <<'FAKE'
#!/bin/bash
[ "${1:-}" = --help ] && { echo "  --session-id <uuid>"; echo "  --settings <file-or-json>"; exit 0; }
echo "ARGS: $*" >> "$FAKE_LOG"
exit 0
FAKE
chmod +x "$T/fake-claude-guard"
export FLARMONY_CLAUDE="$T/fake-claude-guard" FLARMONY_RUN_SHELL=bash FAKE_LOG="$T/fake-guard.log"
printf '# Task G90 — guarded\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"; cs mode gamma headless > /dev/null
cs dispatch --now gamma > /dev/null; wait_run_end gamma
check "a headless run gets Flarmony's settings file"       0 "--settings $FLARMONY_STATE_DIR/guard/gamma\\.json" cat "$FAKE_LOG"
check "… RUN-START guard=on"                               0 'RUN-START project=gamma .*guard=on' cat "$LOGF"
check "health: guard ok"                                   0 '^H\|guard\|ok\|$' cs health
rm -f "$FAKE_LOG"; printf 'GUARD=off\n' >> "$FLARMONY_CONF_DIR/policy.conf"
printf '# Task G91 — unguarded\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"
cs dispatch --now gamma > /dev/null; wait_run_end gamma
check "GUARD=off: no settings file"                        1 '' grep -q -- '--settings' "$FAKE_LOG"
sed -i.bak '/^GUARD=off$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
# 3.0.52: no unattended run without the guard: a claude with no --settings is not started
printf '#!/bin/bash\necho "ARGS: $*" >> "%s"\nexit 0\n' "$FAKE_LOG" > "$T/fake-claude-old"; chmod +x "$T/fake-claude-old"
rm -f "$FAKE_LOG"; printf '# Task G92 — an old claude\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"
FLARMONY_CLAUDE="$T/fake-claude-old" "$CS" dispatch --now gamma > /dev/null 2>&1
check "a claude without --settings: the run not started (3.0.52)" 0 'RUN-FAILED project=gamma reason=guard-unsupported' cat "$LOGF"
check "… that claude never ran a task"                     1 '' grep -q 'ARGS: -p' "$FAKE_LOG"
ok "… the task still waits"                                  '[ -f "$GR/next_prompt.md" ]'
# 3.0.53: a settings file that cannot be written, and the project's own --settings, start nothing either
mv "$FLARMONY_STATE_DIR/guard" "$T/guard.keep" 2> /dev/null; : > "$FLARMONY_STATE_DIR/guard"
"$CS" dispatch --now gamma > /dev/null 2>&1
check "the guard's settings not writable: not started (3.0.53)" 0 'RUN-FAILED project=gamma reason=guard-setup' cat "$LOGF"
rm -f "$FLARMONY_STATE_DIR/guard"; [ -d "$T/guard.keep" ] && mv "$T/guard.keep" "$FLARMONY_STATE_DIR/guard"
printf '%s\n' '--permission-mode auto --settings /tmp/own.json' > "$FLARMONY_CONF_DIR/rollout/gamma/headless_args.txt"
"$CS" dispatch --now gamma > /dev/null 2>&1
check "… the project's own --settings: not started"         0 'RUN-FAILED project=gamma reason=own-settings' cat "$LOGF"
printf '%s\n' '--permission-mode auto --permission-prompts none' > "$FLARMONY_CONF_DIR/rollout/gamma/headless_args.txt"
cs mode gamma interactive > /dev/null; rm -f "$GR/next_prompt.md" "$GR"/prompt_G9*.taken.md; rm -rf "$FLARMONY_CONF_DIR/rollout/gamma/guard_deny.txt"
export FLARMONY_CLAUDE="$GUARD/claude"; unset FLARMONY_RUN_SHELL
reset

echo "== 2.5.1: faults — what goes wrong on a real Mac"
reset
# 1. a lost run: claude and its wrapper both gone without _run-ended (the Mac restarted, the wrapper was killed)
mkdir -p "$FLARMONY_STATE_DIR/runs/gamma"
at "$DAY" task start gamma G80 > /dev/null
printf 'pid=999999\nwpid=999998\nts=20261116T090000Z\nstarted=%s\nlog=x\nsid=\n' "$DAY" > "$FLARMONY_STATE_DIR/runs/gamma/current"
cs dispatch > /dev/null 2>&1
check "a lost run: RUN-LOST"                                0 'RUN-LOST project=gamma run=20261116T090000Z' cat "$LOGF"
check "… its task closed as incomplete"                     0 'TASK-DONE project=gamma task=G80 status=incomplete' cat "$LOGF"
check "… and nothing is current"                            1 '' test -f "$FLARMONY_STATE_DIR/runs/gamma/current"
# … but not while its wrapper still lives (it is about to report the end itself)
sleep 30 & WP=$!
printf 'pid=999999\nwpid=%s\nts=20261116T100000Z\nstarted=%s\nlog=x\nsid=\n' "$WP" "$DAY" > "$FLARMONY_STATE_DIR/runs/gamma/current"
cs dispatch > /dev/null 2>&1
check "… the wrapper alive: not lost"                       1 '' grep -q 'RUN-LOST project=gamma run=20261116T100000Z' "$LOGF"
kill "$WP" 2>/dev/null; wait "$WP" 2>/dev/null; rm -f "$FLARMONY_STATE_DIR/runs/gamma/current"
# 2. the Mac slept: the gap since the last dispatch does not count against RUN_MAX_MIN
sleep 60 & CP=$!
printf 'pid=%s\nwpid=%s\nts=20261116T110000Z\nstarted=%s\nlog=x\nsid=\n' "$CP" "$CP" $(( $(date +%s) - 170 * 60 )) > "$FLARMONY_STATE_DIR/runs/gamma/current"
echo $(( $(date +%s) - 3 * 3600 )) > "$FLARMONY_STATE_DIR/dispatch.last"
cs dispatch > /dev/null 2>&1
check "a 3-hour gap: SLEPT"                                 0 'SLEPT for=10[0-9]{3}' cat "$LOGF"
check "… the run gets it as slept"                          0 '^slept=10[0-9]{3}$' cat "$FLARMONY_STATE_DIR/runs/gamma/current"
sed -i.bak "s/^started=.*/started=$(( $(date +%s) - 190 * 60 ))/" "$FLARMONY_STATE_DIR/runs/gamma/current"; rm -f "$FLARMONY_STATE_DIR/runs/gamma/current.bak"
cs dispatch > /dev/null 2>&1
check "… 190 min old but 3 h of it asleep: not overdue"     1 '' grep -q 'RUN-OVERDUE project=gamma run=20261116T110000Z' "$LOGF"
sed -i.bak "s/^slept=.*/slept=0/" "$FLARMONY_STATE_DIR/runs/gamma/current"; rm -f "$FLARMONY_STATE_DIR/runs/gamma/current.bak"
cs dispatch > /dev/null 2>&1
check "… awake all the time: overdue"                       0 'RUN-OVERDUE project=gamma run=20261116T110000Z' cat "$LOGF"
kill "$CP" 2>/dev/null; wait "$CP" 2>/dev/null; rm -f "$FLARMONY_STATE_DIR/runs/gamma/current"
# 3. the clock set back: a file from the future is 0 seconds old, never negative
touch -t 203001010000 "$FLARMONY_STATE_DIR/fut"
# with the platform module (3.0.10: mtime is there; without it age said 0 for every file and this checked nothing)
check "the clock set back: age 0, not negative"             0 '^0$' bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; age '$FLARMONY_STATE_DIR/fut'"
touch -t 202001010000 "$FLARMONY_STATE_DIR/past"
check "… and the check sees an old file as old"            0 '^[0-9]{9,}$' bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; age '$FLARMONY_STATE_DIR/past'"
absent "… no command missing"                              'command not found' bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; age '$FLARMONY_STATE_DIR/fut' 2>&1"
# 4. a write that fails (disk full, no permission): the old file stays, no temp file is left
if [ "$(id -u)" != 0 ]; then   # root writes into a read-only folder anyway
  mkdir -p "$T/ro"; printf 'a=1\n' > "$T/ro/kv"; chmod 555 "$T/ro"
  check "a failed write keeps the old file"                 0 '^a=1$' bash -c ". '$ROOT/lib/10-core.sh'; kv_set '$T/ro/kv' a 2 2>/dev/null; cat '$T/ro/kv'"
  ok "… and leaves no temp file"                            '[ -z "$(ls "$T/ro" | grep tmp)" ]'
  chmod 755 "$T/ro"
else
  echo "SKIP  a failed write (running as root)"
fi
# 5. state files with garbage in them: nothing crashes
printf 'garbage\x00\xff|||\n' > "$FLARMONY_STATE_DIR/executors/gamma" 2>/dev/null || { mkdir -p "$FLARMONY_STATE_DIR/executors"; printf 'garbage|||\n' > "$FLARMONY_STATE_DIR/executors/gamma"; }
printf 'not a quota\n' > "$FLARMONY_STATE_DIR/quota.now"; printf 'x|y\n' > "$FLARMONY_STATE_DIR/health"
printf 'zzz\n' > "$FLARMONY_STATE_DIR/pilot"
check "garbage in state files: brief still answers"         0 '^v\|1$' cs brief
check "… status"                                            0 '^flarmony status' cs status
check "… dispatch"                                          0 '' sh -c "'$CS' dispatch > /dev/null 2>&1; echo \$?"
check "… stats"                                             0 '^R\|gamma' cs stats --records
rm -f "$FLARMONY_STATE_DIR/executors/gamma" "$FLARMONY_STATE_DIR/quota.now" "$FLARMONY_STATE_DIR/health" "$FLARMONY_STATE_DIR/pilot"
# 6. many writers at once (dispatch, the app, a reviewer, executors): every event line stays whole
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do "$CS" _log-release NEXT "sha=par$i version=x" > /dev/null & done; wait
check "20 writers at once: 20 whole lines"                  0 '^20$' sh -c "grep -c 'NEXT sha=par[0-9]* version=x$' '$LOGF'"
# 7. events.log too big: the last 30 days are kept, older lines move to events.log.old
OLDT=$(( $(date +%s) - 40 * 86400 ))
{ for i in $(seq 1 300); do echo "2026-10-01T00:00:00Z t=$OLDT OLD-LINE n=$i"; done
  # 3.0.45 (Codex): a question still open keeps its lines however old; an answered one does not
  echo "2026-10-01T00:00:00Z t=$OLDT ASK-NEW project=gamma q=Q80 risk=low"; echo "2026-10-01T00:00:00Z t=$OLDT ASK-SHOWN project=gamma q=Q80 held=0"
  echo "2026-10-01T00:00:00Z t=$OLDT ASK-NEW project=gamma q=Q81 risk=low"; echo "2026-10-01T00:00:00Z t=$OLDT ASK-ANSWERED project=gamma q=Q81 via=app"; } > "$T/old.part"
cat "$T/old.part" "$LOGF" > "$LOGF.x" && mv "$LOGF.x" "$LOGF"
printf 'LOG_MAX_MB=0\n' >> "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_STATE_DIR/health"
cs dispatch > /dev/null 2>&1
check "rotation: LOG-ROTATED"                               0 'LOG-ROTATED was=[0-9]+ kept_days=30' cat "$LOGF"
check "… old lines moved out"                               1 '' grep -q 'OLD-LINE' "$LOGF"
check "… into events.log.old"                               0 '^300$' sh -c "grep -c OLD-LINE '$LOGF.old'"
check "… recent lines kept"                                 0 'RUN-LOST project=gamma' cat "$LOGF"
check "… an old question still open keeps its lines (3.0.45)" 0 '^2$' sh -c "grep -c ' project=gamma q=Q80 ' '$LOGF'"
check "… an answered one moves out"                        0 '^0$' sh -c "grep -c ' project=gamma q=Q81 ' '$LOGF'; true"
# 3.0.47 (6 of 3000 lines written during a rotation were lost; a stale lock stopped rotation for good)
( for i in $(seq 1 150); do "$CS" _log-release NEXT "sha=rot$i version=x" > /dev/null; done ) &
RW=$!; sleep 0.3; rm -f "$FLARMONY_STATE_DIR/health"; cs dispatch > /dev/null 2>&1; wait "$RW"
check "lines written during a rotation: none lost (3.0.47)" 0 '^150$' sh -c "cat '$LOGF' '$LOGF.old' | grep -c 'NEXT sha=rot[0-9]* version=x$'"
check "… it did rotate meanwhile"                          0 '^[2-9]$' sh -c "grep -c 'LOG-ROTATED' '$LOGF'"
ok "… no file of it left"                                   '! ls "$LOGF".rot.* "$LOGF".keep.* "$LOGF".new.* "$LOGF".tail.* > /dev/null 2>&1 && [ ! -d "$FLARMONY_STATE_DIR/log.rotate" ]'
mkdir "$FLARMONY_STATE_DIR/log.rotate"; touch -t 202601010000 "$FLARMONY_STATE_DIR/log.rotate"
echo "2026-11-01T00:00:00Z t=1 LEFT-BEHIND n=1" > "$LOGF.rot.99999"
rm -f "$FLARMONY_STATE_DIR/health"; cs dispatch > /dev/null 2>&1
check "a rotation that died 10 min ago: the next one goes on" 0 '^[3-9]$' sh -c "grep -c 'LOG-ROTATED' '$LOGF'"
check "… what it had moved aside is kept in events.log.old" 0 'LEFT-BEHIND n=1' cat "$LOGF.old"
ok "… its lock and files gone"                              '[ ! -d "$FLARMONY_STATE_DIR/log.rotate" ] && [ ! -f "$LOGF.rot.99999" ]'
mkdir "$FLARMONY_STATE_DIR/log.rotate"; N0="$(grep -c 'LOG-ROTATED' "$LOGF")"
rm -f "$FLARMONY_STATE_DIR/health"; cs dispatch > /dev/null 2>&1
check "… a fresh lock is still respected"                  0 "^$N0\$" sh -c "grep -c 'LOG-ROTATED' '$LOGF'"
rmdir "$FLARMONY_STATE_DIR/log.rotate"
# 3.0.50: a split that cannot write events.log.old (a full disk) removes nothing; the log comes back whole
echo "2026-01-01T00:00:00Z t=1 OLD-LINE n=1" >> "$LOGF"
mv "$LOGF.old" "$T/old.keep"; mkdir "$LOGF.old"; NL0="$(grep -c 'NEXT sha=rot[0-9]* version=x$' "$LOGF")"
rm -f "$FLARMONY_STATE_DIR/health"; cs dispatch > /dev/null 2>&1
check "a rotation that cannot write events.log.old: STATE-WRITE-FAILED (3.0.50)" 0 'STATE-WRITE-FAILED file=events\.log key=rotate reason=split' cat "$LOGF"
check "… every line still in events.log"                   0 "^$NL0\$" sh -c "grep -c 'NEXT sha=rot[0-9]* version=x\$' '$LOGF'"
check "… the old line too"                                  0 'OLD-LINE n=1' cat "$LOGF"
ok "… nothing of it left beside"                            '! ls "$LOGF".rot.* "$LOGF".keep.* > /dev/null 2>&1'
rmdir "$LOGF.old"; mv "$T/old.keep" "$LOGF.old"
# 3.0.51: what a failed merge left beside the log goes back into it at the next rotation, not only after a
# stale lock
echo "2026-11-30T00:00:00Z t=$(date +%s) RECOVER-ME n=1" > "$LOGF.new.99998"; cp "$LOGF.new.99998" "$LOGF.rot.99998"
echo "2026-11-30T00:00:00Z t=$(date +%s) RECOVER-TAIL n=2" > "$LOGF.tail.99998"
rm -f "$FLARMONY_STATE_DIR/health"; cs dispatch > /dev/null 2>&1
check "a failed merge's files: back in the log at the next rotation (3.0.51)" 0 'LOG-RECOVERED files=2' cat "$LOGF"
check "… its kept lines and its tail, once each"            0 '^1 1$' sh -c "printf '%s %s\n' \"\$(grep -c RECOVER-ME '$LOGF')\" \"\$(grep -c RECOVER-TAIL '$LOGF')\""
ok "… its files gone"                                       '! ls "$LOGF".*.99998 > /dev/null 2>&1'
# 3.0.52: an unfinished split (keep.<id> only, maybe partial) is not trusted: the whole copy goes back; and
# it is recovered whatever the log's size
printf 'LOG_MAX_MB=100\n' >> "$FLARMONY_CONF_DIR/policy.conf"
echo "2026-11-30T00:00:00Z t=$(date +%s) PARTIAL n=1" > "$LOGF.keep.99997"
printf '%s\n' "2026-11-30T00:00:00Z t=$(date +%s) WHOLE-A n=1" "2026-11-30T00:00:00Z t=$(date +%s) WHOLE-B n=2" > "$LOGF.rot.99997"
rm -f "$FLARMONY_STATE_DIR/health"; cs dispatch > /dev/null 2>&1
check "an unfinished split: the whole copy back, under the size limit too (3.0.52)" 0 '^1 1 0$' sh -c "printf '%s %s %s\n' \"\$(grep -c WHOLE-A '$LOGF')\" \"\$(grep -c WHOLE-B '$LOGF')\" \"\$(grep -c PARTIAL '$LOGF')\""
ok "… its files gone"                                       '! ls "$LOGF".*.99997 > /dev/null 2>&1'
sed -i.bak '/^LOG_MAX_MB=100$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
sed -i.bak '/^LOG_MAX_MB=0$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak" "$T/old.part"
reset

echo "== 2.5.1: anomalies the app shows, doctor's release checks"
reset
mkdir -p "$FLARMONY_STATE_DIR"; NA="$(date +%s)"
for i in 1 2 3; do echo "x t=$NA TASK-DONE project=gamma task=G7$i status=incomplete took=5" >> "$LOGF"; done
check "three tasks in a row not finished: tasksfail"        0 '^att\|orange\|tasksfail\|gamma\|3\|0$' cs brief
echo "x t=$NA TASK-DONE project=gamma task=G74 status=done took=5" >> "$LOGF"
absent "… one done clears it"                                'tasksfail\|gamma' cs brief
# 3.0.53 (the owner, 30 Nov: FollowUp's blocked builds, each waiting on a permission, read "unfinished or fell over"):
# a blocked task that then waited on the owner is not counted; the other blocked ones are named
for i in 1 2 3; do echo "x t=$(( NA + i * 100 )) TASK-DONE project=gamma task=G8$i status=blocked took=5" >> "$LOGF"; echo "x t=$(( NA + i * 100 + 20 )) PERMISSION-ASKED project=gamma p=P$i kind=write q=Q$i" >> "$LOGF"; done
absent "blocked tasks that each asked Deniz: no tasksfail (3.0.53)" 'tasksfail\|gamma' cs brief
for i in 4 5 6; do echo "x t=$(( NA + 1000 + i * 100 )) TASK-DONE project=gamma task=G8$i status=blocked took=5" >> "$LOGF"; done
check "… blocked with nothing asked: counted, and said blocked" 0 '^att\|orange\|tasksfail\|gamma\|3\|3$' cs brief
echo "x t=$(( NA + 2000 )) TASK-DONE project=gamma task=G89 status=done took=5" >> "$LOGF"
# 3.0.54 (any question of the project matched): a question or permission that names its task must name it
for i in 1 2 3; do echo "x t=$(( NA + 3000 + i * 100 )) TASK-DONE project=gamma task=G9$i status=blocked took=5" >> "$LOGF"; echo "x t=$(( NA + 3000 + i * 100 + 20 )) PERMISSION-ASKED project=gamma p=P9$i kind=write q=Q9$i task=G7$i" >> "$LOGF"; done
check "blocked tasks with another task's question after them: counted (3.0.54)" 0 '^att\|orange\|tasksfail\|gamma\|3\|3$' cs brief
for i in 4 5 6; do echo "x t=$(( NA + 3000 + i * 100 )) TASK-DONE project=gamma task=G9$i status=blocked took=5" >> "$LOGF"; echo "x t=$(( NA + 3000 + i * 100 + 20 )) ASK-NEW project=gamma q=Q9$i risk=low written=1 task=G9$i" >> "$LOGF"; done
check "… their own question after them: not counted"       0 '^att\|orange\|tasksfail\|gamma\|3\|3$' cs brief
echo "x t=$(( NA + 3800 )) TASK-DONE project=gamma task=G97 status=done took=5" >> "$LOGF"
# 3.0.64: a question with no task (the reviewer's own) no longer hides a blocked task that asked nothing
for i in 1 2 3; do echo "x t=$(( NA + 3800 + i * 100 )) TASK-DONE project=gamma task=G6$i status=blocked took=5" >> "$LOGF"; echo "x t=$(( NA + 3800 + i * 100 + 20 )) ASK-NEW project=gamma q=Q6$i risk=low written=1" >> "$LOGF"; done
check "blocked tasks with only task-less questions near them: counted (3.0.64)" 0 '^att\|orange\|tasksfail\|gamma\|3\|3$' cs brief
echo "x t=$(( NA + 4000 )) TASK-DONE project=gamma task=G99 status=done took=5" >> "$LOGF"
mkdir -p "$FLARMONY_STATE_DIR/reviewer"; printf 'started=%s\nended=%s\n' $(( NA - 4 * 3600 )) $(( NA - 4 * 3600 + 60 )) > "$FLARMONY_STATE_DIR/reviewer/gamma"
check "a reviewer silent for 4 hours: reviewersilent"       0 '^att\|amber\|reviewersilent\|gamma\|4\|cloud$' cs brief
cs mode gamma off > /dev/null
absent "… not for a project that is off"                     'reviewersilent\|gamma' cs brief
cs mode gamma headless > /dev/null
printf 'started=%s\nended=%s\n' "$NA" "$NA" > "$FLARMONY_STATE_DIR/reviewer/gamma"
printf '# Task G75 — waits\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"; touch -t "$(date -r $(( NA - 3 * 3600 )) +%Y%m%d%H%M 2>/dev/null || date -d @$(( NA - 3 * 3600 )) +%Y%m%d%H%M)" "$GR/next_prompt.md"
check "a ready prompt that has not started for 3 hours: stuck" 0 '^att\|orange\|stuck\|gamma\|1[78][0-9]$' cs brief
touch "$GR/next_prompt.md"
absent "… a fresh one is not"                                'stuck\|gamma' cs brief
rm -f "$GR/next_prompt.md"; cs mode gamma interactive > /dev/null
echo "x t=$NA SELFTEST-END id=st1 target=. sha=abc rc=1" >> "$LOGF"
check "the live tree's self-test failed: selftest (red)"    0 '^att\|red\|selftest\|-\|st1$' cs brief
check "… doctor: an error"                                  1 'ERROR self-test: the last one on this (Mac|machine) failed' cs doctor
echo "x t=$NA SELFTEST-END id=st2 target=.next sha=abd rc=1" >> "$LOGF"
check "… a failing .next does not count"                    0 '^att\|red\|selftest\|-\|st1$' cs brief
echo "x t=$NA DEPLOY sha=abf from=abe version=9 selftest=st4" >> "$LOGF"
absent "… a release that went live after it clears it (its .next passed)" '^att\|red\|selftest' cs brief
echo "x t=$NA SELFTEST-END id=st5 target=. sha=abf rc=1" >> "$LOGF"
check "… a failing test of the live tree after that: red again" 0 '^att\|red\|selftest\|-\|st5$' cs brief
echo "x t=$NA SELFTEST-END id=st3 target=. sha=abe rc=0" >> "$LOGF"
absent "… a passing one clears it"                           '^att\|red\|selftest' cs brief
check "… doctor: passed"                                    0 'OK    self-test: passed' cs doctor
check "doctor: the release (a git repo: tag or not)"        0 '(OK    release: v[0-9]|WARN  release: [0-9a-f]+ is no tagged release|OK    release: a tested copy of)' cs doctor
reset

echo "== 2.5.2: questions reach Deniz at 09:00 and 18:00, at most 4 a week per project"
reset
mkdir -p "$FLARMONY_STATE_DIR"; AM="$GR/ASK_DENIZ.md"
printf 'ASK_WINDOWS="9 18"\nASK_DEFAULT_HOURS=12\nASK_WEEKLY_MAX=4\n' >> "$FLARMONY_CONF_DIR/policy.conf"   # the 2.5.2 policy (still settable)
aq() {  # aq <n> <risk> [default]: an open question of gamma
  printf '\n## Q%s · 2026-11-16 · G1 · open\n**Question:** Soru %s?\n**Why it matters:** neden\n**Options:** A) x B) y\n**Recommendation:** A\n' "$1" "$1" >> "$AM"
  [ -n "${3:-}" ] && printf '**Default:** %s\n' "$3" >> "$AM"
  printf '**Risk:** %s\n**Answer:**\n' "$2" >> "$AM"
}
printf '# Ask Deniz — gamma\n' > "$AM"; aq 1 low "A) x"; aq 2 high
echo "x t=$(( DAY - 3 * 86400 )) ASK-ADDED project=gamma q=Q1 by=flarmony" >> "$LOGF"   # an older Q1 (a drill's ids repeat)
at "$DAY" dispatch > /dev/null 2>&1
check "a low-risk question at 12:00: held until 18:00 (an old Flarmony Q1 is not this one, 3.0.6)" 0 "ASK-NEW project=gamma q=Q1 risk=low held_until=$(( DAY + 21600 ))" cat "$LOGF"
check "… a high-risk one reaches Deniz at once"            0 'ASK-NEW project=gamma q=Q2 risk=high urgent=1' cat "$LOGF"
check "… and is logged as shown, held 0 (3.0.11)"         0 'ASK-SHOWN project=gamma q=Q2 held=0$' cat "$LOGF"
absent "… the held one is not shown yet"                   'ASK-SHOWN project=gamma q=Q1 ' cat "$LOGF"
check "… asks full: Q1 not shown yet, held until 18:00"    0 "^A\\|gamma\\|Q1\\|.*\\|low\\|-\\|-\\|$(( DAY + 21600 ))\$" at "$DAY" asks full gamma
check "… Q2 shown"                                         0 "^A\\|gamma\\|Q2\\|.*\\|high\\|-\\|$DAY\\|-\$" at "$DAY" asks full gamma
dump asks-held at "$DAY" asks full gamma   # the app's parser on a held question and its hour (3.0.38)
check "… brief counts only what reached them (1), 1 held"   0 '^asks\|gamma\|1\|1$' at "$DAY" brief
check "… and the held one is in what needs Deniz, with its hour (3.0.7)" 0 "^att\\|info\\|asksheld\\|-\\|1\\|$(( DAY + 21600 ))\$" at "$DAY" brief
at $(( DAY + 21600 + 60 )) dispatch > /dev/null 2>&1
check "18:01: Q1 reaches them (ASK-SHOWN)"                  0 'ASK-SHOWN project=gamma q=Q1 held=216[0-9]{2}' cat "$LOGF"
check "… brief: 2 open, none held"                         0 '^asks\|gamma\|2\|0$' at $(( DAY + 21600 + 60 )) brief
check "… its default counts from then: due 12 hours later" 0 "^A\\|gamma\\|Q1\\|.*\\|A\\) x\\|low\\|$(( DAY + 21600 + 60 + 43200 ))\\|$(( DAY + 21600 + 60 ))\\|-\$" at $(( DAY + 21600 + 120 )) asks full gamma
at $(( DAY + 21600 + 60 + 43000 )) dispatch > /dev/null 2>&1
check "… not answered before"                              1 '' grep -q 'ASK-ANSWERED project=gamma q=Q1' "$LOGF"
at $(( DAY + 21600 + 60 + 43300 )) dispatch > /dev/null 2>&1
check "… answered by default 12 hours after the owner saw it"     0 'ASK-ANSWERED project=gamma q=Q1 via=default' cat "$LOGF"
# the weekly cap: Q1 counts (shown, not urgent); Q2 is high risk and does not
for n in 3 4 5 6 7; do aq "$n" medium; done
at $(( DAY + 19 * 3600 )) dispatch > /dev/null 2>&1
check "five questions at 07:00 next day… held until 09:00" 0 "ASK-NEW project=gamma q=Q7 risk=medium held_until=$(( DAY + 21 * 3600 ))" cat "$LOGF"
at $(( DAY + 21 * 3600 + 60 )) dispatch > /dev/null 2>&1
check "09:01: three of them reach them (cap 4, Q1 counted)" 0 '^3$' sh -c "grep -c 'ASK-SHOWN project=gamma q=Q[3-7] ' '$LOGF'"
check "… the other two wait for next week's first window"  0 "^A\\|gamma\\|Q7\\|.*\\|-\\|$(( DAY + 7 * 86400 - 3 * 3600 ))\$" at $(( DAY + 21 * 3600 + 60 )) asks full gamma
check "asks budget: 4 of 4, 2 held, FULL"                  0 '^B\|gamma\|4\|4\|2\|' at $(( DAY + 21 * 3600 + 120 )) asks budget gamma
check "… and what to do then"                              0 '^FULL: gamma has brought 4 of 4' at $(( DAY + 21 * 3600 + 120 )) asks budget gamma
check "asks budget from a mounted view (reviewers)"        0 '^B\|gamma\|' env FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_NOW=$(( DAY + 21 * 3600 + 120 )) "$CS" asks budget gamma
check "digest: the held ones as a count"                   0 'Sonra gelecek soru: 2' at $(( DAY + 21 * 3600 + 120 )) digest
check "… and by name, with when they come (3.0.5)"        0 '^- [a-z-]+ Q[0-9]+: .+ \([0-9]{2}\.[0-9]{2} [0-9]{2}:[0-9]{2}\)$' at $(( DAY + 21 * 3600 + 120 )) digest
at $(( DAY + 7 * 86400 - 3 * 3600 + 60 )) dispatch > /dev/null 2>&1
check "next Monday 09:01: they reach them"                  0 'ASK-SHOWN project=gamma q=Q7 ' cat "$LOGF"
# a question first seen before 2.5.2 has no shown time: it was shown then
aq 8 low "A) x"; printf 'Q8=%s\n' "$DAY" >> "$FLARMONY_STATE_DIR/asks_seen/gamma"
at $(( DAY + 7 * 86400 )) dispatch > /dev/null 2>&1
check "a question seen before 2.5.2 counts as shown then"  0 '^Q8\.shown=' cat "$FLARMONY_STATE_DIR/asks_seen/gamma"
# shown late (3.0.33: followup Q31/Q32 reached the owner 1h47m after 09:00, the Mac asleep, and nothing said so)
absent "a question shown on time says nothing of late"     'ASK-SHOWN project=gamma q=Q1 .*late=' cat "$LOGF"
aq 10 medium
at $(( DAY + 7 * 86400 + 60 )) dispatch > /dev/null 2>&1
check "a question at 12:01 is held until 18:00"            0 "ASK-NEW project=gamma q=Q10 risk=medium held_until=$(( DAY + 7 * 86400 + 21600 ))" cat "$LOGF"
at $(( DAY + 7 * 86400 + 21600 + 6420 )) dispatch > /dev/null 2>&1
check "… the Mac asleep at 18:00: shown 1h47m late, and it says so" 0 'ASK-SHOWN project=gamma q=Q10 held=[0-9]+ late=6420$' cat "$LOGF"
printf 'ASK_WINDOWS=""\n' >> "$FLARMONY_CONF_DIR/policy.conf"; aq 9 low
at $(( DAY + 8 * 86400 )) dispatch > /dev/null 2>&1
check "ASK_WINDOWS empty: at once"                         0 'ASK-NEW project=gamma q=Q9 risk=low written=[0-9]+( task=[A-Za-z0-9_-]+)?$' cat "$LOGF"
check "… with when the questions file was written (3.0.41)" 0 "^$(mtime_of "$GR/ASK_DENIZ.md")\$" sh -c "grep 'ASK-NEW project=gamma q=Q9 ' '$LOGF' | tail -n 1 | sed 's/.*written=\([0-9]*\).*/\1/'"
# 3.0.56 (a question was recorded a dispatch gap after it was written): the runs' PostToolUse hook records it
check "the runs' settings: a PostToolUse hook for questions (3.0.56)" 0 "_asks-written 'gamma'" sh -c "'$CS' _guard-settings gamma > /dev/null; python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); h=d[\"hooks\"][\"PostToolUse\"][0]; print(h[\"matcher\"], h[\"hooks\"][0][\"command\"])' \"$FLARMONY_STATE_DIR/guard/gamma.json\""
aq 11 high
check "a question written in a run: the hook records it at once" 0 '' sh -c "printf '{\"hook_event_name\":\"PostToolUse\",\"tool_name\":\"Edit\"}' | '$CS' _asks-written gamma"
check "… ASK-NEW by=hook, shown (high risk)"              0 'ASK-NEW project=gamma q=Q11 risk=high urgent=1 written=[0-9]+ task=G1 by=hook$' cat "$LOGF"
check "… ASK-SHOWN"                                        0 'ASK-SHOWN project=gamma q=Q11 held=0$' cat "$LOGF"
printf '{}' | "$CS" _asks-written gamma; at $(( DAY + 8 * 86400 + 60 )) dispatch > /dev/null 2>&1
check "… once: neither the hook again nor the dispatch records it twice" 0 '^1$' grep -c 'ASK-NEW project=gamma q=Q11 ' "$LOGF"
check "a call that did not change the file: nothing read"  0 '' sh -c "printf '{}' | '$CS' _asks-written gamma"
check "… an unknown project: nothing, and no failure"      0 '' sh -c "printf '{}' | '$CS' _asks-written nosuch"
sed -i.bak '/^ASK_WINDOWS="9 18"$/d; /^ASK_DEFAULT_HOURS=12$/d; /^ASK_WEEKLY_MAX=4$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak" "$AM"
reset

echo "== 2.5.2: Deniz's controls — stop all, caps, hours, dry run, the queue's order, diffs and reasons"
reset
mkdir -p "$FLARMONY_STATE_DIR"
check "project set: a daily cap"                           0 '^SET gamma cap 2$' cs project set gamma cap 2
check "… hours"                                            0 '^SET gamma hours 9-18$' cs project set gamma hours 9-18
check "… shown as one record"                              0 '^S\|gamma\|2\|9-18\|0\|claude\|off\|cloud\|codex\|-\|claude\|5\|-$' cs project set gamma show
check "… in brief for the app"                             0 '^ps\|gamma\|2\|9-18\|0\|claude\|off\|cloud\|codex\|-\|claude\|5\|-$' cs brief
check "… the cap in the queue record"                      0 '^qd\|gamma\|0\|-\|0\|2$' cs brief
check "… bad hours refused"                                2 'hours: like 9-18' cs project set gamma hours 25-x
check "… from a mounted view: refused"                     2 'not allowed from a mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" project set gamma cap 1
printf '# Task G60 — ready\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"
check "outside its hours (03:00): PAUSED reason=hours"     0 '^PAUSED reason=hours' at "$NIGHT" tick gamma
check "… inside them (12:00): TAKE"                        0 '^TAKE' at "$DAY" tick gamma
cs project set gamma hours off > /dev/null
check "dry run: the task is not taken"                     0 '^PAUSED reason=dryrun' sh -c "'$CS' project set gamma dryrun on > /dev/null; '$CS' tick gamma"
check "… RUN-DRY logged once"                              0 'RUN-DRY project=gamma task=G60' cat "$LOGF"
cs tick gamma > /dev/null
check "… only once for the same prompt"                    0 '^1$' sh -c "grep -c 'RUN-DRY project=gamma' '$LOGF'"
check "… the app sees it"                                  0 '^att\|info\|dryrun\|gamma$' cs brief
cs project set gamma dryrun off > /dev/null; rm -f "$GR/next_prompt.md"
check "halt: no new task anywhere"                         0 '^HALTED: no new task starts; 0 running' cs halt
check "… budget stop"                                      0 '^stop$' cs budget
check "… the app shows it (red)"                           0 '^att\|red\|halt\|-\|[0-9]+$' cs brief
check "resume: back to the budget it had"                  0 '^RESUMED \(budget normal\)$' cs resume
check "… HALT and RESUME logged"                           0 'RESUME budget=normal' cat "$LOGF"
check "… resume again: not halted"                         0 '^not halted$' cs resume
# 3.0.1: halt from a chat (a mounted view): the flag at once, the running runs at the Mac's next dispatch
mkdir -p "$FLARMONY_STATE_DIR/runs/gamma"; sleep 300 & HP=$!
printf 'pid=%s\nts=h1\nstarted=%s\n' "$HP" "$(date +%s)" > "$FLARMONY_STATE_DIR/runs/gamma/current"
check "halt from a chat"                                   0 '^HALTED from a chat: no new task starts; the Mac stops the running runs' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" halt
check "… halted at once"                                   0 '^att\|red\|halt\|' cs brief
check "… HALT via=chat"                                    0 'HALT via=chat keep_running=0' cat "$LOGF"
cs dispatch > /dev/null 2>&1; sleep 1
check "… the Mac's dispatch stops the running run"         0 "RUN-STOP project=gamma pid=$HP" cat "$LOGF"
kill "$HP" 2> /dev/null; wait "$HP" 2> /dev/null
check "… HALT stopped=1 via=chat-dispatch"                 0 'HALT stopped=1 via=chat-dispatch' cat "$LOGF"
check "resume from a chat"                                 0 '^RESUMED \(budget normal\)$' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" resume
rm -f "$FLARMONY_STATE_DIR/runs/gamma/current"
# the queue's order
mkdir -p "$GR/queue"; for n in 1 2 3; do printf '# Task G8%s — q%s\n# end of prompt\n' "$n" "$n" > "$GR/queue/${n}0_G8$n.md"; done
check "queue: in order"                                    0 '^10_G81\.md$' cs queue gamma
check "queue move G83 to 1"                                0 '^10_G83\.md$' cs queue move gamma G83 1
check "… renumbered, nothing lost"                         0 '^30_G82\.md$' cs queue gamma
check "… three files"                                      0 '^3$' sh -c "ls '$GR/queue' | grep -c '\\.md$'"
check "queue move to the end (a big position)"             0 '^30_G83\.md$' cs queue move gamma G83 9
check "… an unknown task"                                  2 'not in gamma' cs queue move gamma G99 1
check "… QUEUE-MOVED logged"                               0 'QUEUE-MOVED project=gamma task=G83 to=' cat "$LOGF"
rm -rf "$GR/queue"
# a task's diff, from its TASK-DONE's commits
if command -v git > /dev/null 2>&1; then
  # 3.0.50 (a new project's tasks had no range): a repository with no commit yet starts from the empty tree
  (cd "$HOME/gm" && git init -q 2>/dev/null); cs task start gamma G84 > /dev/null
  (cd "$HOME/gm" && echo a > f.txt; git add f.txt; git -c user.name=t -c user.email=t@t commit -qm one)
  A1="$(git -C "$HOME/gm" rev-parse --short=10 HEAD)"
  cs task done gamma G84 > /dev/null
  check "a task in a repository with no commit yet: a range from the empty tree (3.0.50)" 0 "TASK-DONE project=gamma task=G84 status=done took=[0-9]+ from=4b825dc642cb6eb9a060e54bf8d69288fbee4904 to=$A1" cat "$LOGF"
  check "… its diff: the repo's first commits"              0 '^- [0-9a-f]+ one$' cs diff gamma G84
  (cd "$HOME/gm" && echo b >> f.txt && git -c user.name=t -c user.email=t@t commit -qam "two: change f")
  A2="$(git -C "$HOME/gm" rev-parse --short=10 HEAD)"
  echo "x t=$(date +%s) TASK-DONE project=gamma task=G85 status=done took=5 from=$A1 to=$A2" >> "$LOGF"
  check "diff: the task's commits"                         0 '^- [0-9a-f]+ two: change f$' cs diff gamma G85
  check "… the change itself"                              0 '^\+b$' cs diff gamma G85
  check "… --stat only"                                    1 '' sh -c "'$CS' diff gamma G85 --stat | grep -q '^+b'"
  echo "x t=$(date +%s) TASK-DONE project=gamma task=G86 status=done took=5 from=$A2 to=$A2" >> "$LOGF"
  check "… a task without commits"                         0 'G86 made no commits' cs diff gamma G86
  check "… one with no range anywhere: unknown, not none (3.0.48)" 0 '^G999: its commits are not known' cs diff gamma G999
  # 3.0.41 (Codex): a patch over 2000 lines says it is cut, --full gives all of it
  (cd "$HOME/gm" && seq 1 2500 > big.txt && git add big.txt && git -c user.name=t -c user.email=t@t commit -qm "three: big")
  A3="$(git -C "$HOME/gm" rev-parse --short=10 HEAD)"
  echo "x t=$(date +%s) TASK-DONE project=gamma task=G87 status=done took=5 from=$A2 to=$A3" >> "$LOGF"
  check "a cut patch says so (3.0.41)"                     0 '^# cut: [0-9]+ more lines \(flarmony diff gamma G87 --full\)$' cs diff gamma G87
  check "… --full: all of it"                              0 '^\+2500$' cs diff gamma G87 --full
  check "… a small one is not cut"                         1 '' sh -c "'$CS' diff gamma G85 | grep -q '^# cut'"
  # 3.0.64 (a failed read answered 0 with an empty or partial patch): git's error ends it, status 1
  mkdir -p "$T/gitfail"
  printf '#!/bin/sh\nd=; s=\nfor a in "$@"; do [ "$a" = diff ] && d=1; [ "$a" = --stat ] && s=1; done\nif [ -n "$d" ] && [ -z "$s" ]; then echo "fatal: unable to read 1234abcd" >&2; exit 128; fi\nexec %s "$@"\n' "$(command -v git)" > "$T/gitfail/git"
  chmod +x "$T/gitfail/git"
  check "a patch git cannot read: said, status 1 (3.0.64)" 1 '^# could not read the diff \(git: fatal: unable to read 1234abcd\)$' env PATH="$T/gitfail:$PATH" "$CS" diff gamma G85
  check "… --full too"                                     1 '^# could not read the diff \(git: ' env PATH="$T/gitfail:$PATH" "$CS" diff gamma G85 --full
  check "… a readable one still answers 0"                 0 '^\+b$' cs diff gamma G85 --full
  echo "x t=$(date +%s) TASK-DONE project=gamma task=G88 status=done took=5 from=$A2 to=0123456789" >> "$LOGF"
  check "… an end no longer in the repository: said, status 1" 1 '^0123456789 is not in ' cs diff gamma G88
  rm -rf "$HOME/gm/.git" "$HOME/gm/f.txt" "$HOME/gm/big.txt"
fi
# the reviewer's reasons
mkdir -p "$FLARMONY_STATE_DIR/reviewer"; cs reviewer start gamma > /dev/null
check "reviewer end --reasons"                             0 '^ENDED' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" reviewer end gamma --accepted G85 --rejected G84 --reasons "G85: tests green, matches K4; G84: no test for the empty list" "done"
check "… kept per task"                                    0 '^G84\|[0-9]+\|no test for the empty list$' cat "$FLARMONY_STATE_DIR/reasons/gamma"
reset

echo "== 2.5.3: secrets in a task's commits"
reset
if command -v git > /dev/null 2>&1; then
  mkdir -p "$FLARMONY_STATE_DIR"
  (cd "$HOME/gm" && git init -q 2>/dev/null; echo a > a.txt; git add a.txt; git -c user.name=t -c user.email=t@t commit -qm one)
  cs task start gamma G95 > /dev/null
  (cd "$HOME/gm" && printf 'ANTHROPIC_API_KEY=sk-ant-api03-%s\n' "$(printf '%040d' 7)" > config.env && git add config.env && git -c user.name=t -c user.email=t@t commit -qm "add config")
  cs task done gamma G95 > /dev/null
  check "a key in the task's commits: SECRET-FOUND"          0 'SECRET-FOUND project=gamma task=G95 hits=config\.env:anthropic' cat "$LOGF"
  check "… a high-risk question for Deniz, in Turkish"       0 'G95 görevi bir gizli bilgiyi' cat "$GR/ASK_DENIZ.md"
  absent "… the secret itself is written nowhere"            'sk-ant-api03' cat "$LOGF" "$GR/ASK_DENIZ.md"
  # 3.0.3 (the owner, S2): the project's queue stops at once and stays stopped until the owner answers
  SQ="$(awk '/^## Q[0-9]+ · .* · G95 · open$/ { q = $2 } /gizli bilgiyi/ && q != "" { print q; exit }' "$GR/ASK_DENIZ.md")"
  check "… the queue stops at once (3.0.3)"                   0 "QUEUE-HELD project=gamma after=G95 reason=secret q=$SQ" cat "$LOGF"
  mkdir -p "$GR/queue"; printf '# Task G97 — next\n## Steps\n# end of prompt\n' > "$GR/queue/10_G97.md"
  cs tick gamma > /dev/null
  ok "… a queued prompt does not move up"                    '[ ! -e "$GR/next_prompt.md" ] && [ -f "$GR/queue/10_G97.md" ]'
  printf '# Task G98 — written by hand\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"
  check "… a ready prompt does not start: HOLD reason=secret" 0 '^HOLD reason=secret' cs tick gamma
  # 3.0.45 (the hold must stand even when the state write fails): a file of its own as well
  check "… the hold in a file of its own too (3.0.45)"       0 "^G95 $SQ\$" cat "$FLARMONY_STATE_DIR/gates/gamma.secret"
  bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; kv_set '$FLARMONY_STATE_DIR/executors/gamma' secret_hold ''"
  check "… held even when executors/gamma lost it"          0 '^HOLD reason=secret' cs tick gamma
  # 3.0.47: a run that removes the question (Edit) or closes it without an answer does not open the queue
  awk -v q="$SQ" '/^## Q[0-9]+ / { skip = ($2 == q) } !skip' "$GR/ASK_DENIZ.md" > "$T/ask.x" && mv "$T/ask.x" "$GR/ASK_DENIZ.md"
  check "a removed secret question: still HOLD (3.0.47)" 0 '^HOLD reason=secret' cs tick gamma
  check "… it is asked again under a new number"             0 "QUEUE-HELD project=gamma after=G95 reason=secret q=Q[0-9]+ was=$SQ" cat "$LOGF"
  absent "… no QUEUE-RELEASED"                                'QUEUE-RELEASED project=gamma' cat "$LOGF"
  SQ2="$(sed -n "s/.*QUEUE-HELD project=gamma after=G95 reason=secret q=\(Q[0-9]*\) was=$SQ.*/\1/p" "$LOGF" | tail -n 1)"
  check "… the new one is open, high risk"                   0 "^## $SQ2 · .* · G95 · open\$" cat "$GR/ASK_DENIZ.md"
  sed -i.bak "s/^## $SQ2 \(.*\) · open\$/## $SQ2 \1 · closed/" "$GR/ASK_DENIZ.md"; rm -f "$GR/ASK_DENIZ.md.bak"
  check "… one closed by hand, no answer: still HOLD"        0 '^HOLD reason=secret' cs tick gamma
  SQ="$(sed -n "s/.*QUEUE-HELD project=gamma after=G95 reason=secret q=\(Q[0-9]*\) was=$SQ2.*/\1/p" "$LOGF" | tail -n 1)"
  check "… asked once more"                                  0 "^## $SQ · .* · G95 · open\$" cat "$GR/ASK_DENIZ.md"
  check "… brief: red, the question and the task"            0 "^att\|red\|secret\|gamma\|$SQ\|G95$" cs brief
  check "… status says why"                                  0 "held: a secret in a commit, waits for Deniz's answer to $SQ" cs status
  check "… the question says the queue waits"                0 'Projenin kuyruğu sen cevaplayana kadar duruyor' cat "$GR/ASK_DENIZ.md"
  cs dispatch > /dev/null 2>&1
  check "… dispatch logs it as an ATTENTION event"           0 "ATTENTION level=red project=gamma kind=secret value=$SQ" cat "$LOGF"
  cs asks answer gamma "$SQ" "A) Geri alınsın" > /dev/null
  absent "… once the owner answered: no HOLD"                        '^HOLD reason=secret' cs tick gamma
  rm -f "$GR/next_prompt.md"; cs tick gamma > /dev/null
  check "… and the queue goes on (QUEUE-RELEASED)"            0 "QUEUE-RELEASED project=gamma after=G95 reason=secret q=$SQ" cat "$LOGF"
  ok "… its own file gone"                                  '[ ! -f "$FLARMONY_STATE_DIR/gates/gamma.secret" ]'
  touch -t 202001010000 "$FLARMONY_STATE_DIR/attention"; cs dispatch > /dev/null 2>&1
  check "… and ATTENTION-CLEARED once the alert is gone"     0 'ATTENTION-CLEARED level=red project=gamma kind=secret' cat "$LOGF"
  rm -rf "$GR/queue" "$GR/next_prompt.md"; cs task start gamma G96 > /dev/null
  (cd "$HOME/gm" && printf 'SUPABASE_ANON=eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoiYW5vbiJ9.x\n' > public.env && git add public.env && git -c user.name=t -c user.email=t@t commit -qm "anon key")
  cs task done gamma G96 > /dev/null
  check "… a public anon key is no secret"                   1 '' grep -q 'SECRET-FOUND project=gamma task=G96' "$LOGF"
  # 3.0.48: a secret found while a live writer holds the questions file: the queue is held at once ("-"),
  # the question is asked once the file is free
  mkdir "$GR/ASK_DENIZ.md.lock"; printf '%s\n' "$$" > "$GR/ASK_DENIZ.md.lock/pid"
  cs task start gamma G94 > /dev/null
  (cd "$HOME/gm" && printf 'K=sk-ant-api03-%s\n' "$(printf '%040d' 9)" > k2.env && git add k2.env && git -c user.name=t -c user.email=t@t commit -qm k2)
  FLARMONY_KV_TRIES=20 "$CS" task done gamma G94 > /dev/null 2>&1
  check "a secret while the questions file is busy: held at once (3.0.48)" 0 'QUEUE-HELD project=gamma after=G94 reason=secret q=-$' cat "$LOGF"
  check "… its question not written unlocked"                0 'STATE-WRITE-FAILED file=.*ASK_DENIZ\.md key=ask project=gamma pending=0' cat "$LOGF"
  printf '# Task G93 — ready\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"
  check "… HOLD reason=secret"                               0 '^HOLD reason=secret' env FLARMONY_KV_TRIES=20 "$CS" tick gamma
  rm -rf "$GR/ASK_DENIZ.md.lock"; cs tick gamma > /dev/null
  check "… asked once the file is free"                     0 'QUEUE-HELD project=gamma after=G94 reason=secret q=Q[0-9]+ was=-$' cat "$LOGF"
  check "… as found at the task's end"                      0 'G94 görevi bir gizli bilgiyi .*commit' cat "$GR/ASK_DENIZ.md"
  SQ3="$(sed -n 's/.*QUEUE-HELD project=gamma after=G94 reason=secret q=\(Q[0-9]*\) was=-.*/\1/p' "$LOGF" | tail -n 1)"
  cs asks answer gamma "$SQ3" "B) Yanlış alarm" > /dev/null; rm -f "$GR/next_prompt.md"
  mkdir -p "$GR/queue"; printf '# Task G93 — next\n## Steps\n# end of prompt\n' > "$GR/queue/10_G93.md"; cs tick gamma > /dev/null
  check "… released by their answer"                          0 "QUEUE-RELEASED project=gamma after=G94 reason=secret q=$SQ3" cat "$LOGF"
  rm -rf "$GR/queue" "$GR/next_prompt.md"
  # 3.0.50: both stores lost (the failure is in the log): still held, from events.log, and asked again
  echo "x t=$(date +%s) STATE-WRITE-FAILED file=gates/gamma.secret key=secret_hold project=gamma task=G77" >> "$LOGF"
  printf '# Task G93 — ready\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"
  check "a hold that could not be written anywhere: still HOLD, from the log (3.0.50)" 0 '^HOLD reason=secret' cs tick gamma
  check "… its question asked, the hold written now"        0 'QUEUE-HELD project=gamma after=G77 reason=secret q=Q[0-9]+ was=-$' cat "$LOGF"
  SQ4="$(sed -n 's/.*QUEUE-HELD project=gamma after=G77 reason=secret q=\(Q[0-9]*\) was=-.*/\1/p' "$LOGF" | tail -n 1)"
  cs asks answer gamma "$SQ4" "B) Yanlış alarm" > /dev/null; rm -f "$GR/next_prompt.md"
  mkdir -p "$GR/queue"; printf '# Task G93 — next\n## Steps\n# end of prompt\n' > "$GR/queue/10_G93.md"; cs tick gamma > /dev/null
  check "… released by their answer, the log's hold too"      0 "QUEUE-RELEASED project=gamma after=G77 reason=secret q=$SQ4" cat "$LOGF"
  absent "… no HOLD after it"                                '^HOLD reason=secret' cs tick gamma
  rm -rf "$GR/queue" "$GR/next_prompt.md"
  # 3.0.10: a database URL with its password; Supabase's local default and templates are none
  sh_() { bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; . '$ROOT/lib/56-gates.sh'; secret_hits '$HOME/gm' HEAD~1 HEAD"; }
  (cd "$HOME/gm" && printf 'DATABASE_URL=postgres://app:%s@db.example.com:5432/app\n' "Hq7$(printf '%06d' 3)z" > db.env && git add db.env && git -c user.name=t -c user.email=t@t commit -qm "db url")
  check "a database URL with a password: a secret"          0 '^db\.env:connection-string$' sh_
  (cd "$HOME/gm" && printf 'L=postgresql://postgres:postgres@127.0.0.1:54322/postgres\nT=postgres://u:${PW}@prod.example.com/x\nR=redis://u:<password>@cache.example.com\n' > local.env && git add local.env && git -c user.name=t -c user.email=t@t commit -qm "local url")
  check "… the local default and templates are none"        0 '^$' sh_
  # 3.0.11: more token kinds (all made of zeros here)
  Z="$(printf '%040d' 0)"
  (cd "$HOME/gm" && printf 'A=sbp_%s\nB=sk-proj-%s\nC=rk_live_%s\nD=SG.%s.%s\nE=glpat-%s\n' "$Z" "$Z" "$Z" "${Z%????????????????????}" "${Z%????????????????????}" "$Z" > tok.env && git add tok.env && git -c user.name=t -c user.email=t@t commit -qm tokens)
  check "a Supabase access token (sbp_)"                     0 '^tok\.env:supabase-token$' sh_
  check "… OpenAI, Stripe restricted, SendGrid, GitLab"      0 '^tok\.env:gitlab$' sh_
  check "… all five kinds"                                    0 '^5$' sh -c "$(declare -f sh_); ROOT='$ROOT' HOME='$HOME'; sh_ | grep -c ."
  rm -rf "$HOME/gm/.git" "$HOME/gm"/*.txt "$HOME/gm"/*.env "$GR/ASK_DENIZ.md"
fi
reset

echo "== 2.6.0: the score card and the weekly spot check"
reset
mkdir -p "$FLARMONY_STATE_DIR"; NS="$(date +%s)"
{ echo "x t=$(( NS - 9000 )) PROMPT-PROMOTED project=gamma file=10_G1.md left=0"
  echo "x t=$(( NS - 5400 )) TASK-DONE project=gamma task=G1 status=done took=60"
  echo "x t=$(( NS - 9000 )) PROMPT-PROMOTED project=gamma file=20_G2.md left=0"
  echo "x t=$(( NS - 1800 )) TASK-DONE project=gamma task=G2 status=done took=60"
  echo "x t=$(( NS - 1200 )) TASK-DONE project=gamma task=G3 status=incomplete took=60"
  echo "x t=$(( NS - 1100 )) REVIEW-OUTCOME project=gamma task=G1 result=rejected run=0"   # 3.0.11: turned around later
  echo "x t=$(( NS - 1000 )) REVIEW-OUTCOME project=gamma task=G1 result=accepted run=1"
  echo "x t=$(( NS - 1000 )) REVIEW-OUTCOME project=gamma task=G2 result=rejected run=1"
  echo "x t=$(( NS - 900 )) REVIEWER-END project=gamma run=1 accepted=1 rejected=1 quick=0"
  echo "x t=$(( NS - 800 )) REVIEWER-END project=gamma run=2 accepted=0 rejected=0 quick=1"
  echo "x t=$(( NS - 700 )) ASK-NEW project=gamma q=Q1 risk=low held_until=$NS"
  echo "x t=$(( NS - 600 )) ASK-NEW project=gamma q=Q2 risk=high urgent=1"
  echo "x t=$(( NS - 500 )) ASK-ANSWERED project=gamma q=Q1 via=default"
  echo "x t=$(( NS - 40 * 86400 )) TASK-DONE project=gamma task=G0 status=done took=60"; } >> "$LOGF"
cs reviewer start gamma > /dev/null
cs reviewer end gamma --accepted - --rejected - --shipped "1.4.0 on TestFlight" "done" > /dev/null
check "score: done, tasks, success, accepted, rejected, accept %" 0 '^S\|gamma\|2\|3\|66\|1\|1\|50\|' cs score --records
check "… came back (rejected, and G1 rejected before it was accepted: 3.0.11), shipped (3.0.15: no commits, 0)" 0 '^S\|gamma\|[0-9]+\|[0-9]+\|[0-9-]+\|[0-9]+\|[0-9]+\|[0-9-]+\|2\|0\|' cs score --records
check "… queue-to-done median hours, questions, held, by default" 0 '^S\|gamma\|.*\|1\.5\|2\|1\|1\|' cs score --records
check "… reviewer runs and empty ones (the whole record)"   0 '^S\|gamma\|2\|3\|66\|1\|1\|50\|2\|0\|1\.5\|2\|1\|1\|3\|1\|0\|0\|0\|0\|0\|0\|0\|0$' cs score --records
check "… a project with nothing"                             0 '^S\|qrdump\|0\|0\|-\|0\|0\|-\|0\|0\|-\|0\|0\|0\|0\|0\|0\|0\|0\|0\|0\|0\|0\|0$' cs score --records
check "score in words"                                        0 '^gamma \(son 7 gün\): 2/3 görev bitti' cs score
dump score cs score --records
check "SHIPPED logged"                                        0 'SHIPPED project=gamma run=1 what=1\.4\.0-on-TestFlight' cat "$LOGF"
check "digest: the week in numbers"                           0 '^Bu hafta: 2/3 görev bitti, kabul 1, geri dönen 2, çıkan iş 0$' cs digest
check "rate picks: none before a dispatch picks them (3.0.29)" 0 '^$' cs rate picks
# 3.0.99: picks come from each project's share of the tasks accepted since the weekly auditor moved into the projects
mkdir -p "$FLARMONY_STATE_DIR/projset"; printf 'moved=%s\n' "$(( NS - 20000 ))" > "$FLARMONY_STATE_DIR/projset/_flarmony"
cs project set gamma auditor owner > /dev/null; cs project set gamma audit 100 > /dev/null
cs dispatch > /dev/null 2>&1
check "rate picks: gamma's accepted tasks at its share, 100% (3.0.99; G2 was rejected)" 0 '^gamma\|G1$' cs rate picks
check "… in brief for the app (Deniz rates: the AI is off here)" 0 '^rate\|gamma\|G1\|-\|-\|todo\|-\|owner\|-$' cs brief
check "review: the picks with no Turkish summary yet (3.0.20)" 0 '^ozet_missing\|G1$' cs review gamma
mkdir -p "$GR/ozet"; printf '# G1 — x\n**Karar:** kabul\n' > "$GR/ozet/G1.md"
check "… none once the reviewer wrote them"                0 '^ozet_missing\|-$' cs review gamma
rm -rf "$GR/ozet"
check "rate a task"                                           0 '^RATED gamma G1 good$' cs rate gamma G1 good
check "… the pick stays the week's, rated by Deniz (3.0.29)"  0 '^gamma\|G1\|good\|owner\|done\|-\|owner\|-$' cs rate status
check "… RATING by=owner via=app"                             0 'RATING project=gamma task=G1 rating=good by=owner via=app' cat "$LOGF"
check "… bad rating word refused"                             2 'good, ok or bad' cs rate gamma G2 great
check "… the score card counts it"                            0 '^S\|gamma\|2\|3\|66\|1\|1\|50\|2\|0\|1\.5\|2\|1\|1\|3\|1\|1\|0\|0\|0\|0\|0\|0\|0$' cs score --records
cs rate gamma G1 bad > /dev/null
check "… once per task: their last rating (3.0.29)"             0 '^S\|gamma\|.*\|3\|1\|0\|0\|1\|0\|0\|0\|0\|0$' cs score --records
# 3.0.34: the 7-day return over the tasks fully seen for a week (ended 7 to 30 days ago): G5 back in 2 days, G6 in 9
{ echo "x t=$(( NS - 20 * 86400 )) TASK-DONE project=gamma task=G5 status=done took=60"
  echo "x t=$(( NS - 18 * 86400 )) REVIEW-OUTCOME project=gamma task=G5 result=rejected run=1"
  echo "x t=$(( NS - 20 * 86400 )) TASK-DONE project=gamma task=G6 status=done took=60"
  echo "x t=$(( NS - 11 * 86400 )) REVIEW-OUTCOME project=gamma task=G6 result=rejected run=1"
  echo "x t=$(( NS - 15 * 86400 )) TASK-DONE project=gamma task=G7 status=incomplete took=60"
  echo "x t=$(( NS - 20 * 86400 )) TASK-DONE project=gamma task=G8 status=done took=60"
  echo "x t=$(( NS - 20 * 86400 )) TASK-DONE project=gamma task=G9 status=done took=60"
  echo "x t=$(( NS - 19 * 86400 )) REVIEW-OUTCOME project=gamma task=G9 result=accepted run=1"
  echo "x t=$(( NS - 23 * 86400 )) TASK-DONE project=gamma task=G10 status=incomplete took=60"
  echo "x t=$(( NS - 22 * 86400 )) REVIEW-OUTCOME project=gamma task=G10 result=rejected run=1"
  echo "x t=$(( NS - 20 * 86400 )) TASK-DONE project=gamma task=G10 status=done took=60"
  echo "x t=$(( NS - 19 * 86400 )) REVIEW-OUTCOME project=gamma task=G10 result=accepted run=2"; } >> "$LOGF"
check "… came back within 7 days, of the tasks fully seen (1 of 4; incomplete and undecided ones apart)" 0 '^S\|gamma\|.*\|1\|4$' cs score --records
check "… in words"                                          0 '7 gün içinde geri dönen 1/4 \(7-30 gün önce biten\)' cs score
reset

echo "== 2.6.0: agents — codex runs a project, and gives a second opinion"
reset
mkdir -p "$FLARMONY_STATE_DIR"
cat > "$T/fake-codex" <<'FAKE'
#!/bin/bash
# fake `codex exec …`: the executor's work like fake-claude (workspace-write), or a review (read-only) into -o
echo "ARGS: $*" >> "$FAKE_CODEX_LOG"
[ "${1:-}" = --version ] && { echo "codex-cli ${FAKE_CODEX_VERSION:-0.169.0}"; exit 0; }
if [ "${1:-}" = sandbox ]; then   # `codex sandbox -C <dir> -c … -P <profile> -- <command>` (3.0.55: the read probe)
  shift; dir=.; while [ $# -gt 0 ] && [ "$1" != -- ]; do case "$1" in -C) dir="$2"; shift 2 ;; -c|-P) shift 2 ;; *) shift ;; esac; done
  shift; cd "$dir" || exit 3
  case "$*" in *"commit -q --allow-empty"*)   # 3.0.144: the probe whether a run may commit, as the real one does it
    [ -n "${FAKE_WS:-}" ] && [ -z "${FAKE_WS_NOGIT:-}" ] || exit 1
    echo x > tmp.txt; git -c user.name=p -c user.email=p@localhost -c commit.gpgsign=false commit -q --allow-empty -m probe; exit $? ;;
  esac
  if [ -n "${FAKE_WS:-}" ]; then   # M2: a Codex that holds the write profile: settings, guard, code not written; another project not read
    case "$*" in *">"*/projset/*|*">"*/guard/*|*">"*/code/*) echo "Read-only file system" >&2; exit 1 ;; esac
    case "$1 $*" in "/bin/cat "*/other/*) echo "Operation not permitted" >&2; exit 1 ;; esac
    exec "$@"
  fi
  [ -n "${FAKE_RS:-}" ] || exec "$@"   # a Codex that does not hold the profile: all of it runs
  case "$*" in *">"*) echo "Read-only file system" >&2; exit 1 ;; esac
  [ "$FAKE_RS" = nologin ] && [ "${2:-}" = -lc ] && { echo "Operation not permitted" >&2; exit 1; }
  for a in "$@"; do case "$a" in /bin/*|/usr/bin/*|"$dir"/*|"${SHELL:-/bin/sh}") ;; /*) echo "$a: Operation not permitted" >&2; exit 1 ;; esac; done
  exec "$@"
fi
[ "${1:-}" = exec ] || exit 2
# as codex-cli 0.169 does (seen on the Mac, 27 Nov): --approve-for-me is the workspace-write sandbox itself
case " $* " in *" -s "*" --approve-for-me "*|*" --approve-for-me "*" -s "*)
  echo "error: the argument '--sandbox <SANDBOX_MODE>' cannot be used with '--approve-for-me'" >&2; exit 2 ;; esac
shift; out=""; mode=""; dir="."
while [ $# -gt 1 ]; do
  case "$1" in -o) out="$2"; shift 2 ;; -s) mode="$2"; shift 2 ;; --cd) dir="$2"; shift 2 ;; --add-dir) shift 2 ;;
    -c) case "$2" in default_permissions=*flarmony_read*) mode=read-only ;; esac; shift 2 ;;   # 3.0.55: a read profile, not -s (M2: the write profile writes)
    *) shift ;; esac
done
prompt="${1:-}"
cd "$dir" || exit 3
# 3.0.86: Codex's usage limit, in its words
[ -n "${FAKE_CODEX_LIMIT:-}" ] && [ "$mode" != read-only ] && { echo "ERROR: You've hit your usage limit. Upgrade to Pro, or try again in 2 hours 5 minutes."; exit 1; }
if [ "$mode" = read-only ]; then
  case "$prompt" in *"software project in ./project"*)   # a project's appraisal (3.0.74): its copy, read only
    echo "PAPPRAISE: $(pwd)$([ -f RULER.md ] && echo " ruler")$([ -s HISTORY.txt ] && echo " history")$([ -s EVIDENCE.md ] && echo " evidence")$([ -s LEFT_OUT.txt ] && echo " leftout")$([ -d project ] && echo " project")" >> "$FAKE_CODEX_LOG"
    [ -n "${FAKE_PAPPRAISE_COPY:-}" ] && { rm -rf "$FAKE_PAPPRAISE_COPY"; cp -R . "$FAKE_PAPPRAISE_COPY"; }
    [ -z "${FAKE_APPRAISE_HANG:-}" ] || sleep 30
    [ "${FAKE_APPRAISE_RC:-0}" = 0 ] || exit "$FAKE_APPRAISE_RC"
    printf 'SCORE: %s/100, %s/9 at 85+\n\n## Summary for Deniz\n- test\n' "${FAKE_APPRAISE_SCORE:-71}" "${FAKE_APPRAISE_HIGH:-3}" > "$out"; exit 0 ;;
  esac
  case "$prompt" in *"You audit one finished task"*)   # the auditor (3.0.29): it reads input.md in its folder
    [ -f input.md ] && echo "INPUT: $(pwd) $(grep -c . input.md)" >> "$FAKE_CODEX_LOG"
    [ -n "${FAKE_AUDIT_COPY:-}" ] && cp input.md "$FAKE_AUDIT_COPY"
    [ "${FAKE_AUDIT_RC:-0}" = 0 ] || exit "$FAKE_AUDIT_RC"
    printf 'RATING: %s\n- lib/a.dart:3 boş liste ele alınmamış\n- test yok\n' "${FAKE_AUDIT_RATING:-good}" > "$out"; exit 0 ;;
  esac
  printf 'VERDICT: concerns\n- lib/a.dart:3 the empty list is not handled\n' > "$out"; exit 0
fi
proj="$(printf '%s' "$prompt" | sed -n 's/.*the project "\([^"]*\)".*/\1/p' | head -n 1)"; rd=.flarmony-reports
[ -f "$rd/next_prompt.md" ] || exit 0
id="$(sed -n 's/^# Task \([A-Za-z0-9]*\).*/\1/p' "$rd/next_prompt.md" | head -n 1)"
"$CS" task start "$proj" "$id" > /dev/null || exit 0
mv "$rd/next_prompt.md" "$rd/prompt_$id.taken.md"
printf '# Task %s — codex\n\nStatus: done\n' "$id" > "$rd/task_$id.md"
"$CS" task done "$proj" "$id" > /dev/null
[ -n "$out" ] && echo "done" > "$out"
exit 0
FAKE
chmod +x "$T/fake-codex"
export FLARMONY_CODEX="$T/fake-codex" FAKE_CODEX_LOG="$T/codex.log" FLARMONY_RUN_SHELL=bash
# 3.0.51 (the owner, 30 Nov: Codex has no pre-tool guard) it was off unless turned on in policy.conf.
# 3.0.99 (the owner, 6 Dec 16:54: "görevleri çalıştıranlarda codex niye yok … acilen düzelt"): no machine-wide switch;
# choosing Codex for a project is the consent, said when it is set (the app asks before it)
absent "the brief has no cfg|codex_executor any more (3.0.99)" '^cfg\|codex_(executor|reviewer)\|' cs brief
check "project set agent codex: set at once (3.0.99)"      0 '^SET gamma agent codex$' cs project set gamma agent codex
check "… with what it leaves out"                          0 "^note: Codex has no check before a step: gamma's protected files" cs project set gamma agent codex
sed -n -e "s|^ROOT=.*|ROOT='$ROOT'|" -e "s|^SELF=.*|SELF='$CS'|" -e '1,/^# -* main$/p' "$CS" > "$T/fl-lib.sh"
check "… Codex runs it"                                    0 '^codex$' bash -c ". '$T/fl-lib.sh'; agent_of gamma"
check "… a drill may try Codex too"                        0 '^codex$' bash -c ". '$T/fl-lib.sh'; mkdir -p \"\$STATE/projset\"; printf 'agent=codex\\n' > \"\$STATE/projset/drill\"; agent_of drill; rm -f \"\$STATE/projset/drill\""
check "… doctor says it runs with no check before a step"  0 '^WARN  gamma: its tasks run on Codex: nothing checks a step before it runs' sh -c "'$CS' doctor; true"
printf 'CODEX_EXECUTOR=on\n' >> "$FLARMONY_CONF_DIR/policy.conf"
check "a policy.conf with the old switch: no error (3.0.99)" 0 '^OK    policy.conf and projects.conf$' cs config check
check "… doctor says it does nothing"                      0 '^INFO  policy.conf: CODEX_EXECUTOR and CODEX_REVIEWER do nothing since 3.0.99' sh -c "'$CS' doctor; true"
check "… shown"                                            0 '^S\|gamma\|-\|-\|0\|codex\|off\|cloud\|codex\|-\|claude\|5\|-$' cs project set gamma show
check "… a bad agent refused"                              2 'agent: claude or codex' cs project set gamma agent gpt
printf '# Task G97 — by codex\nBrief: Codex yapar.\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"; cs mode gamma headless > /dev/null
check "dispatch: codex exec runs it"                       0 '^LAUNCHED gamma run=.* agent=codex$' cs dispatch --now gamma
wait_run_end gamma
check "… in its sandbox: workspace-write, the state folder, the network" 0 '^ARGS: exec --cd .*/gm --skip-git-repo-check --approve-for-me --add-dir .*\.flarmony-state -c sandbox_workspace_write\.network_access=true -o .*\.last You are the executor of the project "gamma"' cat "$FAKE_CODEX_LOG"
check "… RUN-START agent=codex"                            0 'RUN-START project=gamma run=[0-9TZ]+ agent=codex' cat "$LOGF"
check "… the task done"                                    0 'TASK-DONE project=gamma task=G97 status=done' cat "$LOGF"
check "… the run ended"                                    0 'RUN-END project=gamma run=[0-9TZ]+ rc=0' cat "$LOGF"
check "… no claude was asked"                              1 '' test -f "$T/REAL-AGENT-CALLED"
cs project set gamma agent claude > /dev/null; cs mode gamma interactive > /dev/null
# M2 (3.0.83): a Codex run's write profile: its project and the state, not the settings, the guard or Flarmony's code;
# never another project; no approval asked; the run starts only once this Codex held it (CODEX_WRITE_SCOPE=required)
check "the write profile: the table"                       0 '^\{":root"="read", ":minimal"="read", ":workspace_roots"=\{"\."="write"\}, "/s"="write", "/s/projset"="read", "/s/guard"="read", "/r"="read", "/c"="read", "/o1"="deny", "/o 2"="deny"\}$' bash -c ". '$T/fl-lib.sh'; codex_write_profile /s /r /c /o1 '/o 2'"
check "… a project's: the other projects denied"           0 "^permissions\.flarmony_write\.filesystem=.*\"$HOME/lw\"=\"deny\".*\"$HOME/qd\"=\"deny\"" bash -c ". '$T/fl-lib.sh'; codex_write_args gamma"
absent "… never its own folder"                             "\"$HOME/gm\"=\"deny\"" bash -c ". '$T/fl-lib.sh'; codex_write_args gamma"
check "… the profile named, the network on"                0 '^permissions\.flarmony_write\.network\.enabled=true$' bash -c ". '$T/fl-lib.sh'; codex_write_args gamma"
check "a Codex that holds it: the probe passes"            0 '^ok 0\.169\.0$' env FAKE_WS=1 "$CS" _codex-writescope
check "… CODEX-WRITESCOPE result=ok, and it may commit (3.0.144)" 0 'CODEX-WRITESCOPE result=ok version=0\.169\.0 git=ok$' cat "$LOGF"
check "… one that keeps .git closed: said"                 0 '^ok 0\.169\.0 \(no commits: no-commit\)$' env FAKE_WS=1 FAKE_WS_NOGIT=1 "$CS" _codex-writescope
check "… and writes nothing real"                          0 '' sh -c "! ls '$FLARMONY_STATE_DIR/projset' 2>/dev/null | grep -qx p"
check "a Codex that does not: why"                         0 '^no writes-the-settings \(0\.169\.0\)$' "$CS" _codex-writescope
printf 'CODEX_WRITE_SCOPE=required\n' >> "$FLARMONY_CONF_DIR/policy.conf"
cs project set gamma executor codex > /dev/null
printf '# Task G98 — by codex\nBrief: Codex yapar.\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"; cs mode gamma headless > /dev/null
check "… then no Codex run starts (required)"              1 'not started: Codex.s write scope \(probe-writes-the-settings\)' cs dispatch --now gamma
check "… RUN-FAILED, and why"                              0 'RUN-FAILED project=gamma reason=write-scope-probe-writes-the-settings agent=codex' cat "$LOGF"
check "… doctor says so"                                   0 '^WARN  codex write scope: codex 0\.169\.0 failed the probe \(writes-the-settings\): no Codex run starts' sh -c "'$CS' doctor; true"
: > "$FAKE_CODEX_LOG"; FAKE_WS=1 "$CS" _codex-writescope > /dev/null
check "a Codex that held it: the run starts"               0 '^LAUNCHED gamma run=.* agent=codex$' env FAKE_WS=1 "$CS" dispatch --now gamma
wait_run_end gamma
check "… under the profile: no approval asked, its table, the network" 0 "^ARGS: exec --cd .*/gm --skip-git-repo-check -c approval_policy=\"never\" -c default_permissions=\"flarmony_write\" -c permissions\.flarmony_write\.filesystem=\{.*\"$FLARMONY_STATE_DIR/projset\"=\"read\".*\"$HOME/lw\"=\"deny\".*\} -c permissions\.flarmony_write\.network\.enabled=true -o .*\.last You are the executor" cat "$FAKE_CODEX_LOG"
absent "… never the whole state folder"                     'approve-for-me|--add-dir' grep '^ARGS: exec --cd' "$FAKE_CODEX_LOG"
check "… RUN-START says it"                                0 'RUN-START project=gamma run=[0-9TZ]+ agent=codex scope=profile$' cat "$LOGF"
check "… doctor: ok"                                       0 '^OK    codex write scope: a Codex run writes its project and the state' sh -c "'$CS' doctor; true"
sed -i.bak '/^CODEX_WRITE_SCOPE=required$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_STATE_DIR/codex_writescope"
cs project set gamma agent claude > /dev/null; cs mode gamma interactive > /dev/null
# 3.0.86: each motor its own usage limit: Codex's stops only the work on Codex (before: one hold for every project)
cs project set gamma executor codex > /dev/null
printf '# Task G97b — by codex\nBrief: Codex yapar.\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"; cs mode gamma headless > /dev/null
check "a Codex run that hits Codex's usage limit"         0 '^LAUNCHED gamma run=.* agent=codex$' env FAKE_CODEX_LIMIT=1 "$CS" dispatch --now gamma
wait_run_end gamma
check "… USAGE-LIMIT for Codex"                            0 'USAGE-LIMIT project=gamma until=[0-9]+ motor=codex$' cat "$LOGF"
check "… Claude's limit untouched"                         0 '^FREE$' cs limit
check "… held until Codex's own time (in 2 hours 5 minutes)" 0 '^ok$' bash -c ". '$T/fl-lib.sh'; u=\$(kv_get \"\$(motor_hold_file codex)\" until); d=\$((u - \$(date +%s))); [ \$d -gt 7400 ] && [ \$d -lt 7600 ] && echo ok"
check "… its project shows it"                             0 '^st\|gamma\|limit\|[0-9]+' cs brief
check "… not Claude's hold"                                0 '^hold\|-\|' cs brief
R0="$(grep -c 'RUN-START project=gamma' "$LOGF")"
cs dispatch > /dev/null 2>&1
check "… the dispatch starts nothing on Codex meanwhile"   0 "^$R0\$" sh -c "grep -c 'RUN-START project=gamma' '$LOGF'"
check "… a Claude project still can"                       0 '^claude$' bash -c ". '$T/fl-lib.sh'; motor_held claude && echo held || echo claude"
check "\"Şimdi başlat\" clears Codex's hold and starts it"  0 '^LAUNCHED gamma run=.* agent=codex$' cs dispatch --now gamma
check "… USAGE-LIMIT-CLEARED motor=codex"                  0 'USAGE-LIMIT-CLEARED by=dispatch-now motor=codex' cat "$LOGF"
wait_run_end gamma
rm -f "$GR/next_prompt.md"
cs project set gamma agent claude > /dev/null; cs mode gamma interactive > /dev/null
# the second opinion: a risky task (no Model line) with commits
if command -v git > /dev/null 2>&1; then
  (cd "$HOME/gm" && git init -q 2>/dev/null; echo a > a.txt; git add a.txt; git -c user.name=t -c user.email=t@t commit -qm one)
  B1="$(git -C "$HOME/gm" rev-parse --short=10 HEAD)"
  (cd "$HOME/gm" && echo b >> a.txt && git -c user.name=t -c user.email=t@t commit -qam two)
  B2="$(git -C "$HOME/gm" rev-parse --short=10 HEAD)"
  printf '# Task G97 — risky\n## Steps\n# end of prompt\n' > "$GR/prompt_G97.taken.md"
  printf '# Task G98 — risky\n## Steps\n# end of prompt\n' > "$GR/prompt_G98.taken.md"
  echo "x t=$(date +%s) TASK-DONE project=gamma task=G97 status=done took=5 from=$B1 to=$B2" >> "$LOGF"
  cs dispatch > /dev/null 2>&1
  check "second opinion off: nothing"                      1 '' grep -q 'SECOND-START' "$LOGF"
  cs project set gamma second on > /dev/null
  cs dispatch > /dev/null 2>&1; sleep 1
  check "… turned on: a task done before is not reviewed"  1 '' grep -q 'SECOND-START project=gamma task=G97' "$LOGF"
  echo "x t=$(date +%s) TASK-DONE project=gamma task=G98 status=done took=5 from=$B1 to=$B2" >> "$LOGF"
  cs dispatch > /dev/null 2>&1
  for i in 1 2 3 4 5 6 7 8 9 10; do grep -q 'SECOND-END' "$LOGF" && break; sleep 1; done
  check "second on: SECOND-START for the risky task"       0 'SECOND-START project=gamma task=G98' cat "$LOGF"
  check "… read-only, its commits in the prompt"           0 "^ARGS: exec --cd .*/gm -s read-only --ephemeral -o .*second_G98\\.md\\.tmp Review the changes of the commits $B1\\.\\.$B2" cat "$FAKE_CODEX_LOG"
  check "… the review in the reports for the reviewer"     0 '^VERDICT: concerns$' cat "$GR/second_G98.md"
  check "… SECOND-END verdict=concerns"                    0 'SECOND-END project=gamma task=G98 verdict=concerns' cat "$LOGF"
  cs dispatch > /dev/null 2>&1
  check "… only once"                                      0 '^1$' sh -c "grep -c 'SECOND-START project=gamma task=G98' '$LOGF'"
  printf '# Task G99 — cheap\nModel: haiku\n## Steps\n# end of prompt\n' > "$GR/prompt_G99.taken.md"
  echo "x t=$(date +%s) TASK-DONE project=gamma task=G99 status=done took=5 from=$B1 to=$B2" >> "$LOGF"
  cs dispatch > /dev/null 2>&1; sleep 1
  check "a task for a cheap model is not risky: no review" 1 '' grep -q 'SECOND-START project=gamma task=G99' "$LOGF"
  # 3.0.56 (no fallback to reading the whole disk): the second opinion reads only its project, git with no
  # config of the owner's, after the probe; refused when the profile does not hold
  printf 'CODEX_READ_SCOPE=required\n' >> "$FLARMONY_CONF_DIR/policy.conf"
  printf '# Task G95 — risky\n## Steps\n# end of prompt\n' > "$GR/prompt_G95.taken.md"; : > "$FAKE_CODEX_LOG"
  echo "x t=$(date +%s) TASK-DONE project=gamma task=G95 status=done took=5 from=$B1 to=$B2" >> "$LOGF"
  FAKE_RS=ok cs dispatch > /dev/null 2>&1
  for i in 1 2 3 4 5 6 7 8 9 10; do grep -q 'SECOND-END project=gamma task=G95' "$LOGF" && break; sleep 1; done
  check "the second opinion reads only its project (3.0.56)" 0 '^ARGS: exec --cd .*/gm -c default_permissions="flarmony_read" -c permissions\.flarmony_read\.filesystem=\{":root"="deny", ":minimal"="read", ":workspace_roots"=\{"\."="read"\}\} --ephemeral -o .*second_G95\.md\.tmp Review' cat "$FAKE_CODEX_LOG"
  check "… after the probe, git checked under it"            0 'CODEX-READSCOPE result=ok version=0\.169\.0 git=ok$' cat "$LOGF"
  rm -f "$FLARMONY_STATE_DIR/codex_readscope"
  printf '# Task G94 — risky\n## Steps\n# end of prompt\n' > "$GR/prompt_G94.taken.md"; : > "$FAKE_CODEX_LOG"
  echo "x t=$(date +%s) TASK-DONE project=gamma task=G94 status=done took=5 from=$B1 to=$B2" >> "$LOGF"
  cs dispatch > /dev/null 2>&1; sleep 1
  check "a Codex that does not hold the profile: no second opinion (CODEX_READ_SCOPE=required)" 0 'SECOND-FAILED project=gamma task=G94 motor=codex reason=read-scope-probe-reads-outside$' cat "$LOGF"
  absent "… Codex not run"                                   '^ARGS: exec ' cat "$FAKE_CODEX_LOG"
  check "… the reviewer reads why"                           0 '^VERDICT: failed \(read-scope-probe-reads-outside\)$' cat "$GR/second_G94.md"
  rm -f "$FLARMONY_STATE_DIR/codex_readscope"
  sed -i.bak '/^CODEX_READ_SCOPE=required$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
  # 3.0.99 (the owner, 6 Dec 16:54: "riskli görevlerde de ikinci görüş neden codex?"): Claude Code gives it too, the
  # task's prompt, commits and diff in its prompt and no tool at all
  cat > "$T/claude-second" <<EOF_CS
#!/bin/sh
case "\$1" in --help) printf '  --tools <tools...>\n  --strict-mcp-config\n  --disable-slash-commands\n'; exit 0 ;; --version) echo "2.1.330 (Claude Code)"; exit 0 ;; esac
echo "ARGS: \$*" >> "$T/claude-second.log"
cat > "$T/claude-second.stdin"
printf 'VERDICT: ok\n- fine\n'
EOF_CS
  chmod +x "$T/claude-second"
  check "project set second claude"                        0 '^SET gamma second claude$' cs project set gamma second claude
  check "… a motor it does not know: refused"              2 'second: off, claude, codex or agy' cs project set gamma second gemini
  check "… on is Codex, as before"                         0 '^S\|gamma\|-\|-\|0\|claude\|codex\|' sh -c "'$CS' project set gamma second on > /dev/null; '$CS' project set gamma show"
  cs project set gamma second claude > /dev/null
  printf '# Task G93 — risky\n## Steps\n# end of prompt\n' > "$GR/prompt_G93.taken.md"
  echo "x t=$(date +%s) TASK-DONE project=gamma task=G93 status=done took=5 from=$B1 to=$B2" >> "$LOGF"
  FLARMONY_CLAUDE="$T/claude-second" cs dispatch > /dev/null 2>&1
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do grep -q 'SECOND-END project=gamma task=G93' "$LOGF" && break; sleep 0.5; done
  check "second claude: Claude Code gives it (3.0.99)"     0 'SECOND-START project=gamma task=G93 motor=claude$' cat "$LOGF"
  check "… no tool, no MCP server, no slash command"       0 '^ARGS: -p --tools  --strict-mcp-config --disable-slash-commands --output-format text$' cat "$T/claude-second.log"
  check "… the rules first"                                0 '^You are a second reviewer of one task of a software project: the task called G93\.' cat "$T/claude-second.stdin"
  check "… then the diff"                                  0 '^\+b$' cat "$T/claude-second.stdin"
  check "… SECOND-END verdict=ok, by Claude Code"          0 'SECOND-END project=gamma task=G93 verdict=ok motor=claude$' cat "$LOGF"
  check "… its review for the reviewer"                    0 '^VERDICT: ok$' cat "$GR/second_G93.md"
  ok "… its temp folder gone"                               '[ -z "$(ls -d "${TMPDIR:-/tmp}"/flarmony-second.* 2>/dev/null)" ]'
  cs project set gamma second off > /dev/null
  rm -rf "$HOME/gm/.git" "$HOME/gm/a.txt" "$GR"/prompt_G9*.taken.md "$GR"/second_*.md
fi
# ---- 3.0.29: the weekly auditor (the owner, 28 Nov 2026 01:29–01:32): Codex by default, its "bad" goes to them
echo "== 3.0.29: the weekly auditor — Codex or Deniz, Deniz's rating wins"
reset
mkdir -p "$FLARMONY_STATE_DIR" "$GR"; NS="$(date +%s)"
cp "$FLARMONY_CONF_DIR/policy.conf" "$T/policy.audit.bak"; echo "AUDIT_AI=on" >> "$FLARMONY_CONF_DIR/policy.conf"
wait_audit() { local i=0; while [ "$i" -lt 60 ]; do [ -f "$FLARMONY_STATE_DIR/audit/current" ] || return 0; sleep 0.25; i=$((i + 1)); done; return 1; }
B1=-; B2=-
if command -v git > /dev/null 2>&1; then
  (cd "$HOME/gm" && git init -q 2>/dev/null; echo a > a.txt; git add a.txt; git -c user.name=t -c user.email=t@t commit -qm one)
  B1="$(git -C "$HOME/gm" rev-parse --short=10 HEAD)"
  (cd "$HOME/gm" && echo b >> a.txt && git -c user.name=t -c user.email=t@t commit -qam "two: the audited change")
  B2="$(git -C "$HOME/gm" rev-parse --short=10 HEAD)"
fi
for t in A1 A2 A3 A4; do
  printf '# Task %s — audited\n## Steps\nDo the %s thing.\n# end of prompt\n' "$t" "$t" > "$GR/prompt_$t.taken.md"
  printf '# Task %s — report\n\nStatus: done\nProgress: %s finished\n' "$t" "$t" > "$GR/task_$t.md"
  echo "x t=$(( NS - 5000 )) TASK-DONE project=gamma task=$t status=done took=60 from=$B1 to=$B2" >> "$LOGF"
done
{ echo "x t=$(( NS - 4000 )) REVIEW-OUTCOME project=gamma task=A1 result=accepted run=1"
  echo "x t=$(( NS - 4000 )) REVIEW-OUTCOME project=gamma task=A2 result=accepted run=1"
  echo "x t=$(( NS - 4000 )) REVIEW-OUTCOME project=gamma task=A3 result=rejected run=1"
  echo "x t=$(( NS - 4000 )) REVIEW-OUTCOME project=gamma task=A4 result=accepted run=1"
  echo "x t=$(( NS - 4000 )) TASK-DONE project=drill task=D1 status=done took=6"
  echo "x t=$(( NS - 3900 )) REVIEW-OUTCOME project=drill task=D1 result=accepted run=1"; } >> "$LOGF"
mkdir -p "$FLARMONY_STATE_DIR/reasons"; printf 'A1|1|the tests pass\nA2|1|the tests pass\nA4|1|the tests pass\n' > "$FLARMONY_STATE_DIR/reasons/gamma"
# 3.0.99 (the owner, 6 Dec 16:54: "haftalık denetçiyi genel ayarlardan kaldır … yüzdelik oran seçsin"): each project
# its own auditor and share; the weekly auditor moves once into each project with none of its own
check "auditor: before the move, each project's is the weekly one (Codex by default)" 0 '^AUDITOR\|gamma\|codex\|-\|5$' cs auditor
check "… the auditors there are"                           0 '^AUDITORS\|owner,claude,codex,agy$' cs auditor
check "rate picks: none before a pick"                     0 '^$' cs rate picks
cs project set gamma audit 100 > /dev/null
check "project set audit: a share not offered refused"     2 'audit: the share of its accepted tasks picked, one of 1, 2, 5, 10, 20, 50, 100' cs project set gamma audit 7
check "… nor from inside a run"                            2 "the audit of gamma is Deniz's setting" env FL_P=gamma "$CS" project set gamma audit 50
mkdir -p "$FLARMONY_STATE_DIR/audit"; echo "$(( NS - 5000 ))" > "$FLARMONY_STATE_DIR/audit/picked_upto"   # the look starts before A1–A4 were accepted
cs dispatch > /dev/null 2>&1
check "the weekly auditor moved into each project (AUDIT-MOVED)" 0 'AUDIT-MOVED projects=[a-z,]*gamma[a-z,]* auditor=codex model=- pct=5$' cat "$LOGF"
check "… gamma's own now"                                  0 '^auditor=codex$' cat "$FLARMONY_STATE_DIR/projset/gamma"
check "… once"                                             0 '^1$' sh -c "'$CS' dispatch > /dev/null 2>&1; grep -c 'AUDIT-MOVED ' '$LOGF'"
check "dispatch picks gamma's accepted tasks at its share (100%)" 0 '^3$' sh -c "grep -cE 'AUDIT-PICK project=gamma task=A[124] week=[0-9]+ pct=100$' '$LOGF'"
check "… never one the reviewer rejected"                  1 '' grep -q 'AUDIT-PICK project=gamma task=A3' "$LOGF"
check "… nor a drill's"                                    1 '' grep -q 'AUDIT-PICK project=drill' "$LOGF"
cs dispatch > /dev/null 2>&1
check "… once: a pick never changes"                       0 '^3$' sh -c "grep -c 'AUDIT-PICK ' '$LOGF'"
check "a fresh pick waits for the reviewer's summary"      1 '' grep -q 'AUDIT-START' "$LOGF"
check "brief: the picks, queued for Codex"                 0 '^rate\|gamma\|A[124]\|-\|-\|queued\|-\|codex\|-$' cs brief
absent "… and no weekly auditor any more (3.0.99)"         '^auditor\|' cs brief
mkdir -p "$GR/ozet"; for t in A1 A2 A4; do printf '# %s — özet\n**Karar:** kabul\n' "$t" > "$GR/ozet/$t.md"; done
FAKE_AUDIT_RATING=good FAKE_AUDIT_COPY="$T/audit_input.md" cs dispatch > /dev/null 2>&1; wait_audit
P1="$(sed -n 's/.* AUDIT-START project=gamma task=\([A-Z0-9]*\) .*/\1/p' "$LOGF" | head -n 1)"
check "then Codex audits one (its own model)"              0 'AUDIT-START project=gamma task=A[124] auditor=codex model=-' cat "$LOGF"
check "… read-only, in an empty temp folder, no git repo"  0 '^ARGS: exec --cd .*/flarmony-audit\.[A-Za-z0-9]+ -s read-only --ephemeral --skip-git-repo-check -o .*/denetim/A[124]\.md\.tmp You audit one finished task' cat "$FAKE_CODEX_LOG"
check "… it reads input.md there"                          0 '^INPUT: .*/flarmony-audit\.[A-Za-z0-9]+ [0-9]+$' cat "$FAKE_CODEX_LOG"
ok "… and the temp folder is gone afterwards"              '[ -z "$(ls -d "${TMPDIR:-/tmp}"/flarmony-audit.* 2>/dev/null)" ]'
check "the text: the task's prompt"                        0 "^Do the $P1 thing\\.$" cat "$T/audit_input.md"
check "… the reviewer's summary"                           0 '^\*\*Karar:\*\* kabul$' cat "$T/audit_input.md"
check "… the reviewer's reason"                            0 '^Accepted\. the tests pass$' cat "$T/audit_input.md"
[ "$B1" != - ] && check "… and the diff"                    0 '^\+b$' cat "$T/audit_input.md"
check "its answer: <reports>/denetim/<id>.md"              0 '^RATING: good$' cat "$GR/denetim/$P1.md"
check "… AUDIT-END and RATING by=codex"                    0 "RATING project=gamma task=$P1 rating=good by=codex" cat "$LOGF"
check "… the pick done, Codex's"                           0 "^rate\\|gamma\\|$P1\\|good\\|codex\\|done\\|-\\|codex\\|-$" cs brief
check "the project's auditor: Codex's model"                0 '^SET gamma auditor codex gpt-test-1$' cs project set gamma auditor codex --model gpt-test-1
check "… shown"                                            0 '^AUDITOR\|gamma\|codex\|gpt-test-1\|100$' cs auditor
check "… AUDITOR-SET"                                      0 'AUDITOR-SET project=gamma auditor=codex model=gpt-test-1' cat "$LOGF"
check "auditor set (the weekly one): gone, said where (3.0.99)" 2 'the auditor is set per project since 3.0.99' cs auditor set codex
# 3.0.55 (-s read-only lets Codex read the whole disk): a profile that reads only its folder, once a probe
# showed this Codex holds it
printf 'CODEX_READ_SCOPE=auto\n' >> "$FLARMONY_CONF_DIR/policy.conf"
check "doctor: a Codex not probed yet (3.0.55)"            0 '^INFO  codex read scope: codex 0\.169\.0 not probed yet' sh -c "'$CS' doctor; true"
: > "$FAKE_CODEX_LOG"; FAKE_AUDIT_RATING=bad FAKE_RS=ok cs dispatch > /dev/null 2>&1; wait_audit
P2="$(sed -n 's/.* AUDIT-START project=gamma task=\([A-Z0-9]*\) .*/\1/p' "$LOGF" | sed -n 2p)"
check "the next audit with that model, and only its folder to read (3.0.55)" 0 '^ARGS: exec --cd .*/flarmony-audit\.[A-Za-z0-9]+ -c default_permissions="flarmony_read" -c permissions\.flarmony_read\.filesystem=\{":root"="deny", ":minimal"="read", ":workspace_roots"=\{"\."="read"\}\} --ephemeral --skip-git-repo-check -m gpt-test-1 -o ' cat "$FAKE_CODEX_LOG"
check "… after a probe of this Codex: it holds"            0 'CODEX-READSCOPE result=ok version=0\.169\.0 git=ok$' cat "$LOGF"
check "… the probe: the state folder, its folder, a write, the login shell, git (3.0.56)" 0 '^5$' grep -c '^ARGS: sandbox ' "$FAKE_CODEX_LOG"
check "… its canary gone"                                  1 '' test -e "$FLARMONY_STATE_DIR/readscope.canary"
check "… AUDIT-START says so"                              0 "AUDIT-START project=gamma task=$P2 auditor=codex model=gpt-test-1 sandbox=profile$" cat "$LOGF"
check "… doctor: OK"                                       0 '^OK    codex read scope: the appraisal and the audit read only their folder \(codex 0\.169\.0\)$' sh -c "'$CS' doctor; true"
sed -i.bak '/^CODEX_READ_SCOPE=auto$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
check "CODEX_READ_SCOPE=off: doctor says so"               0 '^INFO  codex read scope: the whole disk \(-s read-only; CODEX_READ_SCOPE=off\)$' sh -c "'$CS' doctor; true"
check "Codex says bad: a question to Deniz"                0 "AUDIT-ASKED project=gamma task=$P2 q=Q[0-9]+ auditor=codex" cat "$LOGF"
AQ="$(sed -n "s/.* AUDIT-ASKED project=gamma task=$P2 q=\\(Q[0-9]*\\) .*/\\1/p" "$LOGF" | head -n 1)"
check "… in Turkish"                                       0 "^\\*\\*Question:\\*\\* Denetim: Codex $P2 için \"kötü\" dedi\\. Senin notun ne\\?$" cat "$GR/ASK_DENIZ.md"
check "… with Codex's reasons"                             0 "^\\*\\*Why it matters:\\*\\* Codex'in gerekçesi: - lib/a\\.dart:3 boş liste" cat "$GR/ASK_DENIZ.md"
check "… an **Audit:** line, by Flarmony"                  0 "^\\*\\*Audit:\\*\\* $P2 codex bad$" cat "$GR/ASK_DENIZ.md"
check "… a full question (nothing missing)"                0 '^asks_incomplete\|-$' cs review gamma
check "brief: the pick waits for Deniz"                    0 "^rate\\|gamma\\|$P2\\|bad\\|codex\\|wait\\|$AQ\\|codex\\|gpt-test-1$" cs brief
check "score: Codex's good counts as Codex's; its bad waits" 0 '^S\|gamma\|.*\|1\|0\|0\|1\|0\|1\|0\|0$' cs score --records
check "… in words"                                         0 'denetim: 1 iyi, 0 idare, 0 kötü \(yapay zekâ denetçisi: 1 iyi, 0 idare; senin cevabını bekleyen kötü 1\)' cs score
cs asks answer gamma "$AQ" "A) Kötü (Codex'e katılıyorum)." > /dev/null
check "Deniz's answer never goes to the reviewer"          0 '^asks_replied\|-$' cs review gamma
check "… nor is it untracked"                              0 '^asks_untracked\|-$' cs review gamma
FAKE_AUDIT_RC=3 cs dispatch > /dev/null 2>&1; wait_audit   # (the next pick's first audit fails: see below)
check "… dispatch makes it the final rating"               0 "RATING project=gamma task=$P2 rating=bad by=owner via=ask q=$AQ" cat "$LOGF"
check "… and closes the question"                          0 "^## $AQ · .* · answered$" cat "$GR/ASK_DENIZ.md"
check "… AUDIT-CLOSED"                                     0 "AUDIT-CLOSED project=gamma q=$AQ task=$P2 via=app rating=bad" cat "$LOGF"
check "score: Deniz's bad counts as their"                   0 '^S\|gamma\|.*\|1\|0\|1\|1\|0\|0\|0\|0$' cs score --records
check "review: audit_bad for the reviewer"                 0 "^audit_bad\\|$P2$" cs review gamma
printf 'GM Reviewer - 4 - 28.11.2026: BACKLOG fix item\n' > "$GR/denetim/$P2.followup"
check "… none once it followed it up"                      0 '^audit_bad\|-$' cs review gamma
check "Deniz overrides Codex's good"                       0 "^RATED gamma $P1 ok$" cs rate gamma "$P1" ok
check "… their rating is the pick's"                         0 "^gamma\\|$P1\\|ok\\|owner\\|done\\|-\\|codex\\|gpt-test-1$" cs rate status
check "… score: no longer Codex's"                         0 '^S\|gamma\|.*\|0\|1\|1\|0\|0\|0\|0\|0$' cs score --records
P3="$(sed -n 's/.* AUDIT-START project=gamma task=\([A-Z0-9]*\) .*/\1/p' "$LOGF" | sed -n 3p)"
check "Codex fails: AUDIT-END rating=failed"               0 "AUDIT-END project=gamma task=$P3 auditor=codex rating=failed" cat "$LOGF"
check "… no rating"                                        1 '' grep -q "RATING project=gamma task=$P3 " "$LOGF"
FAKE_AUDIT_RC=3 cs dispatch > /dev/null 2>&1; wait_audit; FAKE_AUDIT_RC=3 cs dispatch > /dev/null 2>&1; wait_audit
check "… tried twice, then left to Deniz"                  0 '^2$' sh -c "grep -c 'AUDIT-START project=gamma task=$P3 ' '$LOGF'"
check "… the pick says so"                                 0 "^rate\\|gamma\\|$P3\\|-\\|-\\|failed\\|-\\|codex\\|gpt-test-1$" cs brief
# an open Audit question the owner answers with a rating in the app instead
{ printf '\n## Q90 · 2026-11-28 · A9 · open\n**Question:** Haftalık denetim: Codex A9 için "kötü" dedi. Senin notun ne?\n**Why it matters:** x\n**Options:** A) Kötü. B) İdare eder. C) İyi.\n**Recommendation:** Önerim yok.\n**Risk:** medium\n**Audit:** A9 codex bad\n**Asked by:** Flarmony\n**Answer:**\n'
  printf '\n## Q91 · 2026-11-28 · A8 · open\n**Question:** Haftalık denetim: Codex A8 için "kötü" dedi. Senin notun ne?\n**Why it matters:** x\n**Options:** A) Kötü. B) İdare eder. C) İyi.\n**Recommendation:** Önerim yok.\n**Risk:** medium\n**Audit:** A8 codex bad\n**Asked by:** Flarmony\n**Answer:**\n'; } >> "$GR/ASK_DENIZ.md"
{ echo "x t=$(( NS - 60 )) AUDIT-ASKED project=gamma task=A9 q=Q90 auditor=codex"
  echo "x t=$(( NS - 60 )) AUDIT-ASKED project=gamma task=A8 q=Q91 auditor=codex"; } >> "$LOGF"
cs rate gamma A9 good > /dev/null
check "Deniz rates in the app: its question closes at once" 0 '^## Q90 · .* · answered$' cat "$GR/ASK_DENIZ.md"
check "… with a note"                                       0 '^\*\*Answer:\*\* Deniz denetim kartından puanladı\.' cat "$GR/ASK_DENIZ.md"
check "… AUDIT-CLOSED via=rating"                           0 'AUDIT-CLOSED project=gamma q=Q90 task=A9 via=rating' cat "$LOGF"
cs asks answer gamma Q91 "kötü ama neden böyle?" > /dev/null; cs dispatch > /dev/null 2>&1
check "an answer with a condition or a question rates nothing" 1 '' grep -q 'RATING project=gamma task=A8 ' "$LOGF"
check "… the question is theirs again (3.0.140: it stayed answered, and nobody said so)" 0 '^## Q91 · .* · open$' cat "$GR/ASK_DENIZ.md"
cs asks answer gamma Q91 "C) İyi." > /dev/null; cs dispatch > /dev/null 2>&1
check "… their plain answer does (C = iyi)"                  0 'RATING project=gamma task=A8 rating=good by=owner via=ask q=Q91' cat "$LOGF"
check "project set auditor owner (the model kept)"          0 '^SET gamma auditor owner gpt-test-1$' cs project set gamma auditor owner
check "… the pick Codex could not rate is Deniz's to rate" 0 "^rate\\|gamma\\|$P3\\|-\\|-\\|todo\\|-\\|owner\\|-$" cs brief
check "… --model default: Codex's own"                     0 '^SET gamma auditor codex$' cs project set gamma auditor codex --model default
check "an unknown auditor refused"                         2 'auditor: owner, claude, codex, agy or off' cs project set gamma auditor gemini
check "a model name with a space refused"                  2 'a model name like' cs project set gamma auditor codex --model 'gpt 5'
check "never from inside a run"                            2 "Deniz's setting: a run of gamma never changes it" env FL_P=gamma "$CS" project set gamma auditor owner
check "… GUARD-BLOCK"                                      0 'GUARD-BLOCK project=gamma task=[^ ]+ tool=cli why=auditor-from-a-run' cat "$LOGF"
check "a run never rates"                                  2 "a rating is Deniz's: a run of gamma never gives one" env FL_P=gamma "$CS" rate gamma "$P3" good
check "… GUARD-BLOCK"                                      0 'GUARD-BLOCK project=gamma task=[^ ]+ tool=cli why=rate-from-a-run' cat "$LOGF"
mkdir -p "$T/mnt"; ln -sfn "$HOME/gm" "$T/mnt/gm"
check "a mounted view (a reviewer) never sets the auditor" 2 "'project' is not allowed from a mounted view" env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" project set gamma auditor owner
check "… nor rates, but for Deniz's chat"                  2 'only with --from-chat' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" rate gamma "$P3" good
check "… --from-chat: their rating"                          0 "^RATED gamma $P3 ok$" env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" rate --from-chat gamma "$P3" ok
check "… via=chat"                                         0 "RATING project=gamma task=$P3 rating=ok by=owner via=chat" cat "$LOGF"
mkdir -p "$HOME/.codex"
printf '{"fetched_at":"2026-11-28T00:00:00Z","models":[{"slug":"gpt-5.1-codex","visibility":"list"},{"slug":"gpt-hidden","visibility":"hide"},{"slug":"gpt-5.1-codex-mini"}]}\n' > "$HOME/.codex/models_cache.json"
check "auditor models: the ones Codex lists"               0 '^M\|gpt-5\.1-codex$' cs auditor models
check "… each of them"                                     0 '^M\|gpt-5\.1-codex-mini$' cs auditor models
command -v jq > /dev/null 2>&1 && check "… not a hidden one" 1 '' sh -c "'$CS' auditor models | grep -q hidden"
cs dispatch > /dev/null 2>&1
check "… kept for a mounted view (it cannot read ~/.codex)" 0 '^M\|gpt-5\.1-codex$' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" auditor models
dump brief-audit cs brief
dump score-audit cs score --records
dump auditor cs auditor
dump auditor-models cs auditor models
cs project set gamma auditor codex --model gpt-5.1-codex > /dev/null   # a brief whose auditor has a model (3.0.48)
dump brief-audit-model cs brief
cs project set gamma auditor codex --model default > /dev/null
wait_appraise() { local i=0; while [ "$i" -lt 80 ]; do [ -f "$FLARMONY_STATE_DIR/appraise/current" ] || return 0; sleep 0.25; i=$((i + 1)); done; return 1; }
check "a mounted view never ends an appraisal (3.0.31)"    2 'not allowed from a mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" _appraise-ended 20260101T000000Z-aa 0
# ---- 3.0.73: each project's own auditor (the owner, 4 Dec 2026 20:40: "her projenin Ayarlar sayfasına kendi denetçisi")
echo "== 3.0.73: a project's own auditor — the owner, an AI with its model, or off (3.0.99: no weekly one)"
N2=$(( $(date +%s) + 7 * 86400 )); W2="$(FLARMONY_NOW=$N2 bash -c ". '$T/fl-lib.sh'; audit_week")"
QR="$HOME/qd/.flarmony-reports"; LR="$HOME/lw/.flarmony-reports"; mkdir -p "$GR/ozet"
for t in B1 B2; do
  printf '# Task %s — audited\n## Steps\nDo the %s thing.\n# end of prompt\n' "$t" "$t" > "$GR/prompt_$t.taken.md"
  printf '# Task %s — report\n\nStatus: done\n' "$t" > "$GR/task_$t.md"; printf '# %s — özet\n**Karar:** kabul\n' "$t" > "$GR/ozet/$t.md"
done
{ for x in gamma:B1 gamma:B2 qrdump:K1 qrdump:K2 letswork:L1; do
    echo "x t=$(( N2 - 3000 )) TASK-DONE project=${x%%:*} task=${x#*:} status=done took=60"
    echo "x t=$(( N2 - 2900 )) REVIEW-OUTCOME project=${x%%:*} task=${x#*:} result=accepted run=1"
  done; } >> "$LOGF"
check "a project's auditor, as it moved from the weekly one (3.0.99)" 0 '^S\|gamma\|.*\|cloud\|codex\|-\|claude\|100\|-$' cs project set gamma show
check "project set gamma auditor codex --model gpt-proj-1" 0 '^SET gamma auditor codex gpt-proj-1$' cs project set gamma auditor codex --model gpt-proj-1
check "… AUDITOR-SET with its project"                     0 'AUDITOR-SET project=gamma auditor=codex model=gpt-proj-1$' cat "$LOGF"
check "… shown"                                            0 '^S\|gamma\|.*\|cloud\|codex\|gpt-proj-1\|claude\|100\|-$' cs project set gamma show
check "… in brief for the app"                             0 '^ps\|gamma\|.*\|cloud\|codex\|gpt-proj-1\|claude\|100\|-$' cs brief
check "… default is no auditor any more (3.0.99)"          2 'there is no default one' cs project set gamma auditor default
check "project set qrdump auditor off"                     0 '^SET qrdump auditor off$' cs project set qrdump auditor off
check "project set letswork auditor owner"                 0 '^SET letswork auditor owner$' cs project set letswork auditor owner
check "… --model with off refused"                         2 'goes with owner or an AI, not with off' cs project set qrdump auditor off --model gpt-x
check "… an unknown auditor refused"                       2 'auditor: owner, claude, codex, agy or off' cs project set gamma auditor gemini
check "… a model name with a space refused"                2 'a model name like' cs project set gamma auditor codex --model 'gpt 5'
check "… never from inside a run"                          2 "the auditor of gamma is Deniz's setting: a run of qrdump never changes it" env FL_P=qrdump "$CS" project set gamma auditor off
check "… GUARD-BLOCK"                                      0 'GUARD-BLOCK project=qrdump task=[^ ]+ tool=cli why=auditor-from-a-run' cat "$LOGF"
check "… nor from a mounted view"                          2 "'project' is not allowed from a mounted view" env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" project set gamma auditor off
check "… gamma unchanged"                                  0 '^S\|gamma\|.*\|codex\|gpt-proj-1\|claude\|100\|-$' cs project set gamma show
cs project set letswork audit 100 > /dev/null; cs project set qrdump audit 100 > /dev/null
: > "$FAKE_CODEX_LOG"; FAKE_AUDIT_RATING=good FLARMONY_NOW=$N2 "$CS" dispatch > /dev/null 2>&1; wait_audit
check "the picks: none from a project whose audit is off" 1 '' grep -q 'AUDIT-PICK project=qrdump' "$LOGF"
check "… all from the others at 100%"                      0 '^3$' grep -cE "AUDIT-PICK project=(gamma|letswork) task=(B1|B2|L1) week=$W2" "$LOGF"
check "… Codex rates a gamma pick with gamma's model"      0 'AUDIT-START project=gamma task=B[12] auditor=codex model=gpt-proj-1' cat "$LOGF"
check "… Codex was given that model"                       0 '^ARGS: exec .* -m gpt-proj-1 -o .*/denetim/B[12]\.md\.tmp You audit one finished task' cat "$FAKE_CODEX_LOG"
check "… each pick names who rates it"                     0 '^rate\|gamma\|B[12]\|good\|codex\|done\|-\|codex\|gpt-proj-1$' env FLARMONY_NOW=$N2 "$CS" brief
check "… letswork's pick is Deniz's to rate"               0 '^rate\|letswork\|L1\|-\|-\|todo\|-\|owner\|-$' env FLARMONY_NOW=$N2 "$CS" brief
dump brief-audit-proj env FLARMONY_NOW=$N2 "$CS" brief
: > "$FAKE_CODEX_LOG"; FAKE_AUDIT_RATING=ok FLARMONY_NOW=$N2 "$CS" dispatch > /dev/null 2>&1; wait_audit
check "gamma's Codex rates its other pick at the next dispatch" 0 '^2$' grep -c 'AUDIT-START project=gamma task=B[12] auditor=codex model=gpt-proj-1' "$LOGF"
check "… both of them, once each"                          0 '^1$' grep -c 'AUDIT-START project=gamma task=B2 ' "$LOGF"
check "… never one for letswork (its auditor is Deniz)"    1 '' grep -q 'AUDIT-START project=letswork' "$LOGF"
echo "x t=$(( N2 - 100 )) AUDIT-PICK project=qrdump task=K1 week=$W2" >> "$LOGF"
check "a pick made before its project's audit went off: off, Deniz may still rate it" 0 '^rate\|qrdump\|K1\|-\|-\|off\|-\|off\|-$' env FLARMONY_NOW=$N2 "$CS" brief
FLARMONY_NOW=$N2 "$CS" dispatch > /dev/null 2>&1; wait_audit
check "… no audit for it"                                  1 '' grep -q 'AUDIT-START project=qrdump' "$LOGF"
check "project set letswork auditor claude (3.0.99: Claude Code audits it)" 0 '^SET letswork auditor claude$' cs project set letswork auditor claude
check "… AUDITOR-SET auditor=claude"                       0 'AUDITOR-SET project=letswork auditor=claude model=-$' cat "$LOGF"
check "… its pick queued for Claude, on its own model"     0 '^rate\|letswork\|L1\|-\|-\|queued\|-\|claude\|-$' env FLARMONY_NOW=$N2 "$CS" brief
check "gamma's Codex without a model of its own: Codex's own default" 0 '^SET gamma auditor codex$' cs project set gamma auditor codex --model default
check "… its picks name none"                              0 '^rate\|gamma\|B[12]\|.*\|codex\|-$' env FLARMONY_NOW=$N2 "$CS" brief
cs project set gamma auditor codex --model gpt-proj-1 > /dev/null
check "owner keeps its model for later"                    0 '^SET gamma auditor owner gpt-proj-1$' cs project set gamma auditor owner
check "… which is not used for Deniz"                      0 '^rate\|gamma\|B[12]\|.*\|owner\|-$' env FLARMONY_NOW=$N2 "$CS" brief
check "… off clears both"                                  0 '^S\|gamma\|.*\|off\|-\|claude\|100\|-$' sh -c "'$CS' project set gamma auditor off > /dev/null; '$CS' project set gamma show"
check "the app: a project's auditor on its Settings tab"   0 'ProjectAuditorRows\(model: model, project: project\.name\)' cat "$ROOT/macapp/Sources/ProjectScreen.swift"
check "… and its AI tools (3.0.99)"                        0 'ProjectRoleRows\(model: model, project: project\.name\)' cat "$ROOT/macapp/Sources/ProjectScreen.swift"
absent "… no weekly auditor on the app's Settings page (3.0.99)" 'AuditorSettings|Haftalık denetçi' cat "$ROOT/macapp/Sources/Settings.swift"
for p in gamma qrdump letswork; do cs project set "$p" auditor codex --model default > /dev/null; done
# ---- 3.0.74: Codex scores a project (the owner, 4 Dec 2026 20:35-20:40: its Settings tab, a button and an interval)
echo "== 3.0.74: Codex scores a project — a read-only copy without secrets and data, Flarmony's records, nine criteria"
PA="$FLARMONY_STATE_DIR/appraise"; GM="$HOME/gm"
mkdir -p "$GM/lib" "$GM/test" "$GM/config" "$GM/supabase_export_prod" "$GM/supabase/migrations" "$GM/website/node_modules/x" "$GM/.github/workflows" "$GM/lib/export"
printf 'void main() {}\n' > "$GM/lib/main.dart"; printf 'class PasswordScreen {}\n' > "$GM/lib/password_screen.dart"
printf 'test() {}\n' > "$GM/test/main_test.dart"; printf '# gm\nRun: flutter run\n' > "$GM/README.md"
printf 'KEY=x\n' > "$GM/.env"; printf 'KEY=\n' > "$GM/.env.example"; printf '{"k":1}\n' > "$GM/config/secrets.json"
printf '[{"email":"a@b"}]\n' > "$GM/supabase_export_prod/users.json"; printf 'create table t (id int);\n' > "$GM/supabase/migrations/001.sql"
printf 'a,b\n1,2\n' > "$GM/exports.csv"; printf 'module.exports = 1\n' > "$GM/website/node_modules/x/index.js"
printf 'name: ci\n' > "$GM/.github/workflows/ci.yml"; printf 'String csv() => "";\n' > "$GM/lib/export/csv.dart"
head -c 1100000 /dev/zero > "$GM/big.bin"; ln -s /etc/hosts "$GM/hosts.link"
printf '*.dat filter=mark\n' > "$GM/.gitattributes"; printf 'raw\n' > "$GM/a.dat"
(cd "$GM" && git add -A . ':!.flarmony-reports' 2>/dev/null && git -c user.name=t -c user.email=t@t commit -qm "gm: the app" && git config filter.mark.smudge "touch '$T/SMUDGE-RAN'; cat")
check "project set gamma appraise 7"                       0 '^SET gamma appraise 7$' cs project set gamma appraise 7
check "… PROJECT-SET"                                      0 'PROJECT-SET project=gamma appraise=7$' cat "$LOGF"
check "… another interval refused"                         2 'appraise: off or every 7, 14, 30 days' cs project set gamma appraise 5
check "… never from inside a run"                          2 "appraise is Deniz's setting: a run of qrdump never changes it" env FL_P=qrdump "$CS" project set gamma appraise off
check "… GUARD-BLOCK"                                      0 'GUARD-BLOCK project=qrdump task=[^ ]+ tool=cli why=project-set-appraise-from-a-run' cat "$LOGF"
check "brief: gamma every 7 days, nothing yet, Codex's default model" 0 '^pa\|gamma\|7\|idle\|-\|-\|-\|-\|-\|-\|-$' cs brief
check "… qrdump: off"                                      0 '^pa\|qrdump\|off\|idle\|-\|-\|-\|-\|-\|-\|-$' cs brief
check "appraise status --project gamma: none yet"          0 '^no appraisal of gamma yet$' cs appraise status --project gamma
check "a project's appraisal is asked for (3.0.74)"         0 '^REQUESTED [0-9TZ]+-[0-9a-f]+ \(gamma: ' cs appraise request --project gamma
PJ1="$(sed -n 's/.* APPRAISE-REQUESTED id=\([A-Za-z0-9_-]*\) project=gamma.*/\1/p' "$LOGF" | tail -n 1)"
check "… APPRAISE-REQUESTED with its project"             0 "APPRAISE-REQUESTED id=$PJ1 project=gamma$" cat "$LOGF"
check "… waiting"                                          0 "^WAITING $PJ1 " cs appraise status --project gamma
check "… brief: waiting"                                   0 '^pa\|gamma\|7\|waiting\|' cs brief
check "… one at a time per project"                        2 'one of gamma is already waiting' cs appraise request --project gamma
check "… an unknown project refused"                       2 "unknown project 'nope'" cs appraise request --project nope
check "… nor any option it does not know (3.0.101)"        2 'usage: flarmony appraise request --project' cs appraise request --project qrdump --later
check "… never from a run"                                 2 'an appraisal of qrdump is asked for by Deniz or its architect, never by a run of gamma' env FL_P=gamma "$CS" appraise request --project qrdump
sleep 1   # 3.0.88: two requests in one second are in no fixed order (their ids end in random letters; a Mac self-test hit it)
check "… a mounted view may ask too"                       0 '^REQUESTED ' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" appraise request --project qrdump
PQ1="$(sed -n 's/.* APPRAISE-REQUESTED id=\([A-Za-z0-9_-]*\) project=qrdump.*/\1/p' "$LOGF" | tail -n 1)"
check "the oldest request first (3.0.74)"                    0 '^qrdump gamma$' env FLARMONY_STATE_DIR="$T/st74" bash -c ". '$T/fl-lib.sh'; mkdir -p \"\$STATE/appraise/gamma\" \"\$STATE/appraise/qrdump\"; printf 'id=20260102T000000Z-bb\n' > \"\$STATE/appraise/gamma/request\"; printf 'id=20260101T000000Z-aa\n' > \"\$STATE/appraise/qrdump/request\"; a=\$(appraise_next); printf 'id=20260103T000000Z-cc\n' > \"\$STATE/appraise/qrdump/request\"; echo \"\$a \$(appraise_next)\""
rm -rf "$T/st74"
rm -rf "$T/st74"
: > "$FAKE_CODEX_LOG"; FAKE_PAPPRAISE_COPY="$T/pcopy" cs dispatch > /dev/null 2>&1; wait_appraise
check "dispatch: gamma first (asked first), APPRAISE-START with its sha and what was left out" 0 "APPRAISE-START id=$PJ1 project=gamma sha=[0-9a-f]{10} model=- left_out=[1-9][0-9]* sandbox=" cat "$LOGF"
check "… Codex read-only, its answer into appraise/gamma/"  0 "^ARGS: exec --cd .*/flarmony-appraise\.[A-Za-z0-9]+ .* --ephemeral --skip-git-repo-check -c model_reasoning_effort=high -o .*/appraise/gamma/$PJ1\.md\.tmp You are an independent appraiser of the software project in \./project" cat "$FAKE_CODEX_LOG"
check "… its folder: the ruler, the history, the evidence, what was left out, the copy" 0 '^PAPPRAISE: .*/flarmony-appraise\.[A-Za-z0-9]+ ruler history evidence leftout project$' cat "$FAKE_CODEX_LOG"
check "… told: 9 criteria, 85 only with the proof"          0 'each of its 9 criteria gets 0-100, and 85 or more only when' cat "$FAKE_CODEX_LOG"
check "… a summary in Turkish for Deniz"                    0 '"## Summary for Deniz": at most 8 short lines in Turkish' cat "$FAKE_CODEX_LOG"
ok "… the copy has its code, tests, CI and migrations"     '[ -f "$T/pcopy/project/lib/main.dart" ] && [ -f "$T/pcopy/project/test/main_test.dart" ] && [ -f "$T/pcopy/project/.github/workflows/ci.yml" ] && [ -f "$T/pcopy/project/supabase/migrations/001.sql" ]'
ok "… a source file named like a secret is code: kept; .env.example kept; code in an export folder kept" '[ -f "$T/pcopy/project/lib/password_screen.dart" ] && [ -f "$T/pcopy/project/.env.example" ] && [ -f "$T/pcopy/project/lib/export/csv.dart" ]'
ok "… no .env, no secrets file, no prod export, no csv"    '[ ! -e "$T/pcopy/project/.env" ] && [ ! -e "$T/pcopy/project/config/secrets.json" ] && [ ! -e "$T/pcopy/project/supabase_export_prod" ] && [ ! -e "$T/pcopy/project/exports.csv" ]'
ok "… no node_modules, nothing over 1 MB, no link, no untracked reports" '[ ! -e "$T/pcopy/project/website/node_modules" ] && [ ! -e "$T/pcopy/project/big.bin" ] && [ ! -e "$T/pcopy/project/hosts.link" ] && [ ! -e "$T/pcopy/project/.flarmony-reports" ]'
check "… the project's git filter never ran: the blob as committed" 0 '^raw$' cat "$T/pcopy/project/a.dat"
check "… (its smudge command was not run)"                 1 '' test -e "$T/SMUDGE-RAN"
check "LEFT_OUT.txt: how many and why"                      0 '^left out in all: [7-9]$' cat "$T/pcopy/LEFT_OUT.txt"
check "… each with its reason"                              0 '^secret: 2$' cat "$T/pcopy/LEFT_OUT.txt"
for x in 'secret \.env' 'secret config/secrets\.json' 'data supabase_export_prod/users\.json' 'data exports\.csv' 'generated website/node_modules' 'over-1mb big\.bin' 'link-or-submodule hosts\.link'; do
  check "… $x"                                              0 "^$x\$" cat "$T/pcopy/LEFT_OUT.txt"
done
check "EVIDENCE.md: its tasks with the reviewer's word"    0 '^B[12] \| [^|]+ \| done \| accepted \| - \| 0 \| -$' cat "$T/pcopy/EVIDENCE.md"
check "… the score card's line for it, in English"         0 '^gamma \(last 30 days\): [0-9]+/[0-9]+ tasks done' cat "$T/pcopy/EVIDENCE.md"
check "… its test gate (none)"                              0 'its command .*: \(none: the project has no test gate\)$' cat "$T/pcopy/EVIDENCE.md"
check "… CI: not registered"                                0 '^not registered: Flarmony pushes nothing' cat "$T/pcopy/EVIDENCE.md"
check "… security: the guard's blocks"                      0 '^in 30 days: a key or token pattern .* calls the guard blocked [0-9]+' cat "$T/pcopy/EVIDENCE.md"
check "… the weekly audit's ratings of its tasks"           0 '^B[12] \| [^|]+ \| (good|ok) \| codex$' cat "$T/pcopy/EVIDENCE.md"
check "… its decisions file"                                0 '^## Decisions$' cat "$T/pcopy/EVIDENCE.md"
check "… the ruler"                                         0 '^## 9\. Output quality$' cat "$T/pcopy/RULER.md"
check "… its commits"                                       0 ' gm: the app$' cat "$T/pcopy/HISTORY.txt"
ok "… and the temp copy is gone afterwards"                 '[ -z "$(ls -d "${TMPDIR:-/tmp}"/flarmony-appraise.* 2>/dev/null)" ]'
check "APPRAISE-END with its project, score and 85+"        0 "APPRAISE-END id=$PJ1 project=gamma score=71 high=3$" cat "$LOGF"
check "status: done, 3/9 at 85+, its report"                0 "^DONE $PJ1 score=71 high=3/9 \\(.*/appraise/gamma/$PJ1\\.md\\)$" cs appraise status --project gamma
dump pappraise-status cs appraise status --project gamma
check "show: Codex's answer"                                0 '^SCORE: 71/100, 3/9 at 85\+$' cs appraise show --project gamma "$PJ1"
check "brief: the last score, when, the report"             0 "^pa\\|gamma\\|7\\|idle\\|-\\|71\\|3\\|[0-9]+\\|.*/appraise/gamma/$PJ1\\.md\\|-\\|-$" cs brief
check "the next dispatch: qrdump, not a git repository: APPRAISE-FAILED no-git" 0 "APPRAISE-FAILED id=$PQ1 project=qrdump reason=no-git$" sh -c "'$CS' dispatch > /dev/null 2>&1; cat '$LOGF'"
check "… status says why"                                   1 "^FAILED $PQ1 \\(no-git\\)$" cs appraise status --project qrdump
check "… brief too"                                         0 '^pa\|qrdump\|off\|idle\|-\|-\|-\|-\|-\|no-git\|[0-9]+$' cs brief
ok "… no temp copy left"                                    '[ -z "$(ls -d "${TMPDIR:-/tmp}"/flarmony-appraise.* 2>/dev/null)" ]'
dump brief-appraise cs brief
check "gamma's weekly auditor Codex with its model: the appraisal's model too" 0 '^pa\|gamma\|7\|idle\|gpt-proj-1\|' sh -c "'$CS' project set gamma auditor codex --model gpt-proj-1 > /dev/null; '$CS' brief"
cs appraise request --project gamma > /dev/null; : > "$FAKE_CODEX_LOG"; FAKE_APPRAISE_RC=3 cs dispatch > /dev/null 2>&1; wait_appraise
check "… Codex given that model"                            0 '^ARGS: exec .* -m gpt-proj-1 -o .*/appraise/gamma/' cat "$FAKE_CODEX_LOG"
check "Codex fails: APPRAISE-FAILED rc-3"                   0 'APPRAISE-FAILED id=[^ ]+ project=gamma reason=rc-3$' cat "$LOGF"
check "… brief keeps the last score and says the last try failed" 0 '^pa\|gamma\|7\|idle\|gpt-proj-1\|71\|3\|[0-9]+\|.*\.md\|rc-3\|[0-9]+$' cs brief
cs project set gamma auditor codex --model default > /dev/null
cs appraise request --project gamma --model gpt-ask-1 > /dev/null; : > "$FAKE_CODEX_LOG"; FAKE_APPRAISE_HANG=1 cs dispatch > /dev/null 2>&1
check "the request's own model first"                       0 '^ARGS: exec .* -m gpt-ask-1 -o .*/appraise/gamma/' cat "$FAKE_CODEX_LOG"
check "… running: brief"                                    0 '^pa\|gamma\|7\|running\|' cs brief
check "… not asked again while it runs"                     2 'Codex is appraising gamma now' cs appraise request --project gamma
cs appraise request --project qrdump > /dev/null; PQ2="$(sed -n 's/.* APPRAISE-REQUESTED id=\([A-Za-z0-9_-]*\) project=qrdump.*/\1/p' "$LOGF" | tail -n 1)"
cs dispatch > /dev/null 2>&1
check "one appraisal at a time: qrdump waits while gamma runs" 0 "^WAITING $PQ2 " cs appraise status --project qrdump
touch -t 202601010000 "$PA/current"; cs dispatch > /dev/null 2>&1
check "… gamma's stopped after an hour: APPRAISE-TIMEOUT with its project" 0 'APPRAISE-TIMEOUT id=[^ ]+ project=gamma after=60m$' cat "$LOGF"
check "… then qrdump's started"                             0 "APPRAISE-FAILED id=$PQ2 project=qrdump reason=no-git$" sh -c "'$CS' dispatch > /dev/null 2>&1; cat '$LOGF'"
ok "… no temp copy left"                                    '[ -z "$(ls -d "${TMPDIR:-/tmp}"/flarmony-appraise.* 2>/dev/null)" ]'
# the interval: at night, the project appraised longest ago first; a failed one again after APPRAISE_RETRY_H hours
NT=$(( ( $(date +%s) / 86400 + 9 ) * 86400 ))   # 03:00 in Istanbul (UTC+3), 9 days on: gamma's 7 days are over
cs project set letswork appraise 14 > /dev/null
: > "$FAKE_CODEX_LOG"; FLARMONY_NOW=$(( NT + 9 * 3600 )) "$CS" dispatch > /dev/null 2>&1
check "by day: no appraisal by its interval"                1 '' grep -q 'APPRAISE-REQUESTED .* via=schedule' "$LOGF"
FLARMONY_NOW=$NT "$CS" dispatch > /dev/null 2>&1; wait_appraise
check "at night: letswork first (never appraised), by its interval" 0 'APPRAISE-REQUESTED id=[^ ]+ project=letswork via=schedule$' cat "$LOGF"
check "… started in the same dispatch (no git: failed)"      0 'APPRAISE-FAILED id=[^ ]+ project=letswork reason=no-git$' cat "$LOGF"
FLARMONY_NOW=$(( NT + 120 )) "$CS" dispatch > /dev/null 2>&1; wait_appraise
check "… then gamma, whose 7 days are over"                 0 'APPRAISE-REQUESTED id=[^ ]+ project=gamma via=schedule$' cat "$LOGF"
check "… and Codex scored it"                               0 '^2$' grep -c 'APPRAISE-END id=[^ ]* project=gamma score=71' "$LOGF"
FLARMONY_NOW=$(( NT + 3600 )) "$CS" dispatch > /dev/null 2>&1
check "… letswork's failure is not tried again the same night" 0 '^1$' grep -c 'APPRAISE-REQUESTED .*project=letswork via=schedule' "$LOGF"
FLARMONY_NOW=$(( NT + 86400 )) "$CS" dispatch > /dev/null 2>&1
check "… the next night it is"                              0 '^2$' grep -c 'APPRAISE-REQUESTED .*project=letswork via=schedule' "$LOGF"
check "… gamma, scored last night, is not"                   0 '^1$' grep -c 'APPRAISE-REQUESTED .*project=gamma via=schedule' "$LOGF"
check "project set gamma appraise off"                      0 '^SET gamma appraise off$' cs project set gamma appraise off
check "… brief: off"                                        0 '^pa\|gamma\|off\|idle\|' cs brief
check "the app: the project's Codex score on its Settings tab" 0 'ProjectAppraiseRows\(model: model, project: project\.name\)' cat "$ROOT/macapp/Sources/ProjectScreen.swift"
check "… its button asks for it"                            0 '\["appraise", "request", "--project", project\]' cat "$ROOT/macapp/Sources/Audit.swift"
check "… its interval: off, 7, 14 or 30 days"               0 '\["project", "set", project, "appraise", days\.map' cat "$ROOT/macapp/Sources/Audit.swift"
cs project set letswork appraise off > /dev/null
# 3.0.55: an appraisal reads only its folder too; Codex's own sandbox_mode, or a new Codex failing the probe: -s read-only
# (3.0.101: shown with a project's appraisal)
printf 'CODEX_READ_SCOPE=auto\n' >> "$FLARMONY_CONF_DIR/policy.conf"
rs_ask() { cs appraise request --project gamma > /dev/null; sed -n 's/.* APPRAISE-REQUESTED id=\([A-Za-z0-9_-]*\) project=gamma.*/\1/p' "$LOGF" | tail -n 1; }
RS1="$(rs_ask)"; : > "$FAKE_CODEX_LOG"; FAKE_RS=ok cs dispatch > /dev/null 2>&1; wait_appraise
check "the appraisal reads only its folder (3.0.55)"       0 '^ARGS: exec --cd .*/flarmony-appraise\.[A-Za-z0-9]+ -c default_permissions="flarmony_read" -c permissions\.flarmony_read\.filesystem=\{":root"="deny", ":minimal"="read", ":workspace_roots"=\{"\."="read"\}\} --ephemeral --skip-git-repo-check -c model_reasoning_effort=high ' cat "$FAKE_CODEX_LOG"
check "… APPRAISE-START says so"                           0 "APPRAISE-START id=$RS1 project=gamma .*sandbox=profile$" cat "$LOGF"
mkdir -p "$HOME/.codex"; printf 'model = "x"\nsandbox_mode = "workspace-write"\n' > "$HOME/.codex/config.toml"
RS2="$(rs_ask)"; : > "$FAKE_CODEX_LOG"; FAKE_RS=ok cs dispatch > /dev/null 2>&1; wait_appraise
check "Codex's config sets sandbox_mode (it would ignore a profile): -s read-only" 0 '^ARGS: exec --cd .*/flarmony-appraise\.[A-Za-z0-9]+ -s read-only --ephemeral ' cat "$FAKE_CODEX_LOG"
check "… said"                                             0 "APPRAISE-START id=$RS2 project=gamma .*sandbox=legacy:config-sandbox-mode$" cat "$LOGF"
check "… doctor warns"                                     0 '^WARN  codex read scope: the whole disk \(-s read-only\): .*/\.codex/config\.toml sets sandbox_mode' sh -c "'$CS' doctor; true"
absent "… the same Codex is not probed again"             '^ARGS: sandbox ' cat "$FAKE_CODEX_LOG"
rm -f "$HOME/.codex/config.toml"
rs_ask > /dev/null; : > "$FAKE_CODEX_LOG"; FAKE_CODEX_VERSION=0.170.0 cs dispatch > /dev/null 2>&1; wait_appraise
check "a new Codex is probed; one that reads outside its folder: not used" 0 'CODEX-READSCOPE result=no version=0\.170\.0 why=reads-outside$' cat "$LOGF"
check "… -s read-only"                                     0 '^ARGS: exec --cd .*/flarmony-appraise\.[A-Za-z0-9]+ -s read-only ' cat "$FAKE_CODEX_LOG"
check "… doctor warns"                                     0 '^WARN  codex read scope: the whole disk \(-s read-only\): codex 0\.170\.0 failed the probe \(reads-outside\)$' sh -c "FAKE_CODEX_VERSION=0.170.0 '$CS' doctor; true"
rs_ask > /dev/null; FAKE_CODEX_VERSION=0.171.0 FAKE_RS=nologin cs dispatch > /dev/null 2>&1; wait_appraise
check "… one whose login shell cannot start under it: not used" 0 'CODEX-READSCOPE result=no version=0\.171\.0 why=no-login-shell$' cat "$LOGF"
check "a mounted view never probes"                        0 '^legacy not-probed$' env FLARMONY_MOUNT_ROOT="$T/mnt" FAKE_CODEX_VERSION=0.172.0 bash -c ". '$T/fl-lib.sh'; codex_read_mode"
# 3.0.56 (no fallback to reading the whole disk): CODEX_READ_SCOPE=required, the default, refuses instead
sed -i.bak '/^CODEX_READ_SCOPE=auto$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
printf 'CODEX_READ_SCOPE=required\n' >> "$FLARMONY_CONF_DIR/policy.conf"
check "required is the default (3.0.56)"                    0 '^CODEX_READ_SCOPE=required ' cat "$ROOT/bin/flarmony"
ARQ="$(rs_ask)"
: > "$FAKE_CODEX_LOG"; FAKE_CODEX_VERSION=0.171.0 cs dispatch > /dev/null 2>&1; wait_appraise
check "a Codex that does not hold the profile: no appraisal" 0 "APPRAISE-FAILED id=$ARQ project=gamma reason=read-scope-probe-no-login-shell$" cat "$LOGF"
absent "… Codex not run"                                     '^ARGS: exec ' cat "$FAKE_CODEX_LOG"
check "… its temp copy gone"                                 0 '' sh -c "[ -z \"\$(ls -d '${TMPDIR:-/tmp}'/flarmony-appraise.* 2>/dev/null)\" ]"
check "… doctor says the runs do not start"                  0 '^WARN  codex read scope: the appraisal, the audit and the second opinion do not start \(CODEX_READ_SCOPE=required\): codex 0\.171\.0 failed the probe \(no-login-shell\)$' sh -c "FAKE_CODEX_VERSION=0.171.0 '$CS' doctor; true"
check "… nor the audit: AUDIT-FAILED with why"               0 '^read-scope-probe-no-login-shell rc=1$' env FAKE_CODEX_VERSION=0.171.0 bash -c ". '$T/fl-lib.sh'; d=\$(mktemp -d); o=\$(audit_run_codex gamma A9 \"\$d\" \"\$d/out\" ''); echo \"\$o rc=\$?\"; rm -rf \"\$d\""
sed -i.bak '/^CODEX_READ_SCOPE=required$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
sed -i.bak '/^CODEX_READ_SCOPE=auto$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
rm -rf "$PA/gamma" "$PA/qrdump" "$PA/letswork" "$T/pcopy" "$T/SMUDGE-RAN"
(cd "$GM" && rm -rf lib test config supabase_export_prod supabase website .github README.md .env .env.example exports.csv big.bin hosts.link .gitattributes a.dat)
rm -rf "${GR:?}"/prompt_B*.taken.md "${GR:?}"/task_B*.md
rm -f "$FLARMONY_STATE_DIR/appraise.request" "$T/note.md" "$T/big.md"
mv "$T/policy.audit.bak" "$FLARMONY_CONF_DIR/policy.conf"
rm -rf "${HOME:?}/gm/.git" "${HOME:?}/gm/a.txt" "${HOME:?}/.codex" "${T:?}/mnt" "${T:?}/audit_input.md"
rm -rf "${GR:?}"/prompt_A*.taken.md "${GR:?}"/task_A*.md "${GR:?}/denetim" "${GR:?}/ozet" "${GR:?}/ASK_DENIZ.md"
reset
unset FLARMONY_CODEX FAKE_CODEX_LOG FLARMONY_RUN_SHELL
reset

echo "== 2.6.0: the local reviewer, the monthly drill"
reset
mkdir -p "$FLARMONY_STATE_DIR"
cat > "$T/fake-claude-rev" <<'FAKE'
#!/bin/bash
[ "${1:-}" = --help ] && { echo "  --session-id"; echo "  --settings"; exit 0; }
echo "ARGS: $*" >> "$FAKE_LOG"
exit 0
FAKE
chmod +x "$T/fake-claude-rev"
export FLARMONY_CLAUDE="$T/fake-claude-rev" FAKE_LOG="$T/fake-rev.log"
# what earlier sections left waiting for gamma's reviewer would start it at once (REVIEW_FIRE_GAP_SEC): the hours alone
printf 'REVIEW_FIRE_GAP_SEC=86400\n' >> "$FLARMONY_CONF_DIR/policy.conf"
check "reviewer runner local"                              0 '^REVIEWER gamma runs on this (Mac|machine) at :00' cs reviewer runner gamma local --minute 0
check "… from a mounted view: refused"                     2 'set on the Mac' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" reviewer runner gamma cloud
check "… shown"                                            0 '^local minute=0$' cs reviewer runner gamma
check "… the cloud's scheduled task ends at once"          0 "^busy\|gamma's reviewer runs on Deniz's Mac now" env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" reviewer start gamma
check "… REVIEWER-CLOUD-SKIPPED"                           0 'REVIEWER-CLOUD-SKIPPED project=gamma' cat "$LOGF"
absent "… and no reviewer run started"                     'REVIEWER-START project=gamma' cat "$LOGF"
at "$DAY" dispatch > /dev/null 2>&1; sleep 1
check "12:00, a reviewer hour: REVIEWER-LOCAL-START"       0 'REVIEWER-LOCAL-START project=gamma session=' cat "$LOGF"
check "… claude -p with the local preface"                 0 '^ARGS: -p You run on Deniz.s (Mac|machine) itself' cat "$FAKE_LOG"
check "… with the cloud tasks' model, the guard and a session id (3.0.13)" 0 ' --permission-mode auto --permission-prompts none --model opus --session-id [0-9a-f-]+ --settings [^ ]+/guard/gamma\.reviewer\.json' cat "$FAKE_LOG"
absent "… the paths are this Mac's, not the mounted ones"  '~/mnt/' cat "$FLARMONY_STATE_DIR/runs/gamma/reviewer.prompt"
check "… flarmony itself instead of flarmony-mnt"          0 "Run $ROOT/bin/flarmony reviewer start gamma" cat "$FLARMONY_STATE_DIR/runs/gamma/reviewer.prompt"
for i in 1 2 3 4 5 6 7 8 9 10; do grep -q 'REVIEWER-LOCAL-END project=gamma' "$LOGF" && break; sleep 0.5; done
check "… it ends: REVIEWER-LOCAL-END"                      0 'REVIEWER-LOCAL-END project=gamma rc=0' cat "$LOGF"
at $(( DAY + 600 )) dispatch > /dev/null 2>&1; sleep 1
check "… once an hour"                                     0 '^1$' sh -c "grep -c 'REVIEWER-LOCAL-START project=gamma' '$LOGF'"
check "reviewer fire with a local reviewer: at once"       0 '^FIRED\|local$' at $(( DAY + 900 )) reviewer fire gamma
check "… REVIEWER-FIRED runner=local"                      0 'REVIEWER-FIRED project=gamma runner=local' cat "$LOGF"
at $(( DAY + 960 )) dispatch > /dev/null 2>&1; sleep 1
check "… started by the fire itself (3.0.125), not again by the dispatch" 0 '^2$' sh -c "grep -c 'REVIEWER-LOCAL-START project=gamma' '$LOGF'"
check "… brief: it can be started now (fire|…|1)"          0 '^fire\|gamma\|1\|' cs brief
for i in 1 2 3 4 5 6 7 8 9 10; do [ "$(grep -c 'REVIEWER-LOCAL-END project=gamma' "$LOGF")" -ge 2 ] && break; sleep 0.5; done
at $(( DAY + 3600 )) dispatch > /dev/null 2>&1; sleep 1
check "13:00: again"                                       0 '^3$' sh -c "grep -c 'REVIEWER-LOCAL-START project=gamma' '$LOGF'"
at "$NIGHT" dispatch > /dev/null 2>&1; sleep 1
check "03:00 is no reviewer hour: nothing"                 0 '^3$' sh -c "grep -c 'REVIEWER-LOCAL-START project=gamma' '$LOGF'"
# 3.0.47: timed from its start; an "asap 1" written meanwhile (the file's time now) does not reset it
date +%s > "$FLARMONY_STATE_DIR/dispatch.last"; grep -v ' SLEPT ' "$LOGF" > "$LOGF.t"; mv "$LOGF.t" "$LOGF"; rm -f "$FLARMONY_STATE_DIR/sleeps"   # the test clock's jump is no sleep (3.0.146)
sleep 300 & SP=$!
printf 'pid=%s\nrunning=1\nslot=x\nstarted=%s\nsid=x\nlog=x\nasap=1\n' "$SP" "$(( $(date +%s) - 5 * 3600 ))" > "$FLARMONY_STATE_DIR/reviewer/gamma.local"
cs dispatch > /dev/null 2>&1
check "a local reviewer over its time, an asap just written: stopped (3.0.47)" 0 'REVIEWER-LOCAL-TIMEOUT project=gamma' cat "$LOGF"
# 3.0.125: what waited for it (asap) starts a new one at once, in the same dispatch (the fire), not the hung one
ok "… the hung one is gone, a new one started for what waited" '! kill -0 "$SP" 2>/dev/null && [ "$(sed -n "s/^pid=//p" "$FLARMONY_STATE_DIR/reviewer/gamma.local")" != "$SP" ] && awk "/REVIEWER-LOCAL-TIMEOUT project=gamma/ { t = NR } /REVIEWER-LOCAL-START project=gamma/ && t { s = 1 } END { exit !s }" "$LOGF"'
kill "$SP" 2>/dev/null; wait "$SP" 2>/dev/null
for i in 1 2 3 4 5 6 7 8 9 10; do grep -q '^running=0$' "$FLARMONY_STATE_DIR/reviewer/gamma.local" && break; sleep 0.5; done
C125="$(grep -c 'REVIEWER-LOCAL-START project=gamma' "$LOGF")"
cs reviewer runner gamma cloud > /dev/null
at $(( DAY + 7200 )) dispatch > /dev/null 2>&1; sleep 1
check "runner cloud: dispatch leaves it to the scheduled task" 0 "^$C125\$" sh -c "grep -c 'REVIEWER-LOCAL-START project=gamma' '$LOGF'"
# ---- M2 (3.0.83): the reviewer on Codex, where the owner set it (3.0.99: no machine-wide switch, CODEX_REVIEWER)
cs reviewer runner gamma local --minute 0 > /dev/null
check "… from a run: refused, whatever the motor"          2 'the reviewer of gamma is .*setting: a run of gamma never changes it' env FL_P=gamma "$CS" project set gamma reviewer claude
check "… logged as a guard block"                          0 'why=project-set-reviewer-from-a-run' cat "$LOGF"
cs reviewer runner gamma cloud > /dev/null
check "… a reviewer in Claude's cloud: refused"            2 "its reviewer runs in Claude.s cloud; first: flarmony reviewer runner gamma local" cs project set gamma reviewer codex
cs reviewer runner gamma local --minute 0 > /dev/null
check "… on this machine: set, with what it leaves out"    0 '^SET gamma reviewer codex$' cs project set gamma reviewer codex
check "… the note"                                         0 '^note: Codex has no check before a step: only its write profile keeps the reviewer to gamma' cs project set gamma reviewer codex
check "… the motors show it"                               0 '^R\|gamma\|claude\|codex\|' cs motors --records
check "… the project's settings for the app (M5)"         0 '^S\|gamma\|.*\|local\|[a-z]+\|[^|]+\|codex\|[0-9]+\|-$' cs project set gamma show
rm -f "$GR/next_prompt.md"; : > "$T/codex-rev.log"; : > "$FAKE_LOG"
E0="$(grep -c 'REVIEWER-LOCAL-END project=gamma' "$LOGF")"
printf 'CODEX_WRITE_SCOPE=required\n' >> "$FLARMONY_CONF_DIR/policy.conf"
export FLARMONY_CODEX="$T/fake-codex" FAKE_CODEX_LOG="$T/codex-rev.log" FAKE_WS=1
at $(( DAY + 5 * 3600 )) dispatch > /dev/null 2>&1; sleep 1
check "17:00: the reviewer starts on Codex, under the write profile" 0 'REVIEWER-LOCAL-START project=gamma motor=codex scope=profile$' cat "$LOGF"
check "… codex exec in its project, no approval asked, the profile" 0 '^ARGS: exec --cd .*/gm --skip-git-repo-check -c approval_policy="never" -c default_permissions="flarmony_write" -c permissions\.flarmony_write\.filesystem=\{.*\} -c permissions\.flarmony_write\.network\.enabled=true You are Codex, running as this project.s reviewer' cat "$T/codex-rev.log"
check "… its prompt: what differs, then the reviewer's own" 0 "Run $ROOT/bin/flarmony reviewer start gamma" cat "$FLARMONY_STATE_DIR/runs/gamma/reviewer.prompt"
check "… CLAUDE.md is its instructions file"               0 'the project.s CLAUDE\.md is your instructions file' cat "$FLARMONY_STATE_DIR/runs/gamma/reviewer.prompt"
for i in 1 2 3 4 5 6 7 8 9 10; do [ "$(grep -c 'REVIEWER-LOCAL-END project=gamma' "$LOGF")" -gt "$E0" ] && break; sleep 0.5; done
check "… it ends"                                          0 'REVIEWER-LOCAL-END project=gamma rc=0' sh -c "grep 'REVIEWER-LOCAL-END project=gamma' '$LOGF' | tail -n 1"
absent "… no claude asked"                                 '.' cat "$FAKE_LOG"
unset FAKE_WS
rm -f "$FLARMONY_STATE_DIR/codex_writescope"
at $(( DAY + 6 * 3600 )) dispatch > /dev/null 2>&1; sleep 1
check "a Codex that fails the write probe: the reviewer does not start, and why" 0 'REVIEWER-LOCAL-FAILED project=gamma reason=write-scope-probe-writes-the-settings motor=codex' cat "$LOGF"
sed -i.bak -e '/^CODEX_WRITE_SCOPE=required$/d' -e '/^CODEX_REVIEWER=on$/d' "$FLARMONY_CONF_DIR/policy.conf"
check "set back to Claude Code: Claude reviews it again"   0 '^R\|gamma\|claude\|claude\|' sh -c "'$CS' project set gamma reviewer claude > /dev/null; '$CS' motors --records"
rm -f "$FLARMONY_STATE_DIR/codex_writescope"
unset FLARMONY_CODEX FAKE_CODEX_LOG
cs reviewer runner gamma cloud > /dev/null
# ---- 3.0.75: 264 of 281 reviewer runs a day only read "quick yes" and ended (250 of them started by the dry-executor
# rule every half hour): a turn with nothing to do starts no Claude session, and the dry rule starts one only for work
echo "== 3.0.75: a reviewer turn with nothing to do starts no Claude session"
cs reviewer runner gamma local --minute 0 > /dev/null
[ -f "$GR/HANDOFF_reviewer.md" ] || printf '# Reviewer handoff\n' > "$GR/HANDOFF_reviewer.md"
rm -rf "$GR/queue"; rm -f "$GR"/task_*.md "$GR/next_prompt.md" "$GR/INBOX.md" "$FLARMONY_STATE_DIR/tasks/gamma.last"
printf '# Backlog\n- [ ] G2 — after the answer (waits: Q3)\n' > "$GR/BACKLOG.md"
printf '# Ask Deniz — gamma\n\n## Q3 · 2026-11-16 · - · open\n**Question:** Which?\n' > "$GR/ASK_DENIZ.md"
check "its review: quick yes (the one item waits for an open question)" 0 '^quick\|yes$' at $(( DAY + 4 * 3600 )) review gamma
NL0="$(grep -c 'REVIEWER-LOCAL-START project=gamma' "$LOGF")"; : > "$FAKE_LOG"
at $(( DAY + 4 * 3600 )) dispatch > /dev/null 2>&1; sleep 1
check "16:00, its turn: no Claude session"                  0 "^$NL0\$" sh -c "grep -c 'REVIEWER-LOCAL-START project=gamma' '$LOGF'"
check "… REVIEWER-SKIPPED with the verdict"                 0 'REVIEWER-SKIPPED project=gamma why=quick skips=1 verdict=IDLE-reason-backlog-waiting$' cat "$LOGF"
check "… claude never ran"                                  1 '' test -s "$FAKE_LOG"
check "… the reviewer's clock moved as if it had run"        0 "^ended=$(( DAY + 4 * 3600 ))\$" grep '^ended=' "$FLARMONY_STATE_DIR/reviewer/gamma"
at $(( DAY + 4 * 3600 + 600 )) dispatch > /dev/null 2>&1; at $(( DAY + 5 * 3600 )) dispatch > /dev/null 2>&1; sleep 1
check "… the same hour: nothing; 17:00: skipped, not logged again (same verdict)" 0 '^1$' sh -c "grep -c 'REVIEWER-SKIPPED project=gamma' '$LOGF'"
check "… counted"                                           0 '^skips=1$' grep '^skips=' "$FLARMONY_STATE_DIR/reviewer/gamma.local"
check "… still no Claude session"                           1 '' test -s "$FAKE_LOG"
check "the daily full run's clock: the dispatch's look started it" 0 '^full_at=[0-9]+$' grep '^full_at=' "$FLARMONY_STATE_DIR/reviewer/gamma"
FA="$(sed -n 's/^full_at=//p' "$FLARMONY_STATE_DIR/reviewer/gamma")"
check "… a local reviewer's own review resets it on a full run (FL_P, 3.0.75)" 0 '^quick\|no\|daily$' env FL_P=gamma FLARMONY_NOW=$(( FA + 86400 )) "$CS" review gamma
check "… (the clock reset)"                                 0 "^full_at=$(( FA + 86400 ))\$" grep '^full_at=' "$FLARMONY_STATE_DIR/reviewer/gamma"
printf '# Ask Deniz — gamma\n\n## Q3 · 2026-11-16 · - · replied\n**Question:** Which?\n**Answer:** A\n' > "$GR/ASK_DENIZ.md"
at $(( DAY + 6 * 3600 )) dispatch > /dev/null 2>&1; sleep 1
check "the question answered: its turn starts Claude"       0 "^$(( NL0 + 1 ))\$" sh -c "grep -c 'REVIEWER-LOCAL-START project=gamma' '$LOGF'"
check "… claude ran"                                        0 '^ARGS: -p ' cat "$FAKE_LOG"
for i in 1 2 3 4 5 6 7 8 9 10; do [ "$(grep -c 'REVIEWER-LOCAL-END project=gamma' "$LOGF")" -ge "$(( NL0 + 1 ))" ] && break; sleep 0.5; done
printf '# Ask Deniz — gamma\n\n## Q3 · 2026-11-16 · - · open\n**Question:** Which?\n' > "$GR/ASK_DENIZ.md"
printf 'REVIEWER_SKIP_EMPTY=off\n' >> "$FLARMONY_CONF_DIR/policy.conf"
at $(( DAY + 7 * 3600 )) dispatch > /dev/null 2>&1; sleep 1
check "REVIEWER_SKIP_EMPTY=off: every turn starts Claude, as before" 0 "^$(( NL0 + 2 ))\$" sh -c "grep -c 'REVIEWER-LOCAL-START project=gamma' '$LOGF'"
sed -i.bak '/^REVIEWER_SKIP_EMPTY=off$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
for i in 1 2 3 4 5 6 7 8 9 10; do [ "$(grep -c 'REVIEWER-LOCAL-END project=gamma' "$LOGF")" -ge "$(( NL0 + 2 ))" ] && break; sleep 0.5; done
echo "== 3.0.75: the dry-executor start only when its reviewer would find work"
cs mode gamma headless > /dev/null
sed -i.bak "s/^started=.*/started=1/; s/^ended=.*/ended=2/" "$FLARMONY_STATE_DIR/reviewer/gamma"; rm -f "$FLARMONY_STATE_DIR/reviewer/gamma.bak"
printf 'fired=1\n' > "$FLARMONY_STATE_DIR/reviewer/gamma.fire"
A3="$(events REVIEWER-AUTO)"
at $(( DAY + 8 * 3600 + 1200 )) dispatch > /dev/null 2>&1; sleep 1
ok "an open backlog whose items all wait: no automatic start" '[ "$(events REVIEWER-AUTO)" = "$A3" ]'
check "… looked once (drylook)"                             0 '^drylook=[0-9]+$' grep '^drylook=' "$FLARMONY_STATE_DIR/reviewer/gamma.fire"
printf '# Backlog\n- [ ] G4 — plain, ready\n' > "$GR/BACKLOG.md"
at $(( DAY + 8 * 3600 + 1500 )) dispatch > /dev/null 2>&1; sleep 1
ok "… a ready item: not looked at again within REVIEW_IDLE_SEC" '[ "$(events REVIEWER-AUTO)" = "$A3" ]'
at $(( DAY + 8 * 3600 + 3100 )) dispatch > /dev/null 2>&1; sleep 1
ok "… then started (REVIEWER-AUTO)"                         '[ "$(events REVIEWER-AUTO)" -gt "$A3" ]'
for i in 1 2 3 4 5 6 7 8 9 10; do grep -q 'running=1' "$FLARMONY_STATE_DIR/reviewer/gamma.local" || break; sleep 0.5; done
cs mode gamma interactive > /dev/null; cs reviewer runner gamma cloud > /dev/null
rm -f "$GR/BACKLOG.md" "$GR/ASK_DENIZ.md" "$FLARMONY_STATE_DIR/reviewer/gamma.fire"
sed -i.bak '/^REVIEW_FIRE_GAP_SEC=86400$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
# ---- 3.0.76: with nothing asked and nothing going, 3.0.75 still opened a session every turn (review said quick no,
# the run ended "nothing new": 5 Dec, three projects): quick while what the empty run read is the same
echo "== 3.0.76: after an empty run, quick until what it read changes"
RF="$FLARMONY_STATE_DIR/reviewer/gamma"
sed -i.bak "s/^started=.*/started=1/; s/^ended=.*/ended=2/; /^empty_fp=/d" "$RF"; rm -f "$RF.bak"
printf '# Backlog\n- [ ] G5 — after the partner (waits: partner)\n' > "$GR/BACKLOG.md"
R0=$(( DAY + 30 * 3600 ))
check "nothing asked, nothing going, every item waits: quick no" 0 '^quick\|no$' at $R0 review gamma
at $R0 reviewer start gamma > /dev/null
at $(( R0 + 60 )) reviewer end gamma --accepted - --rejected - 'GAMMA Reviewer - 1 nothing new (IDLE reason=backlog-waiting)' > /dev/null
check "… the run found nothing new: what it read is kept"   0 '^empty_fp=[0-9]+$' grep '^empty_fp=' "$RF"
check "… the next turn: quick yes"                          0 '^quick\|yes$' at $(( R0 + 3600 )) review gamma
printf -- '- [ ] G6 — after a date (waits: 2027-01-05)\n' >> "$GR/BACKLOG.md"
check "… the backlog changed: quick no"                     0 '^quick\|no$' at $(( R0 + 3700 )) review gamma
at $(( R0 + 3800 )) reviewer start gamma > /dev/null
at $(( R0 + 3860 )) reviewer end gamma --accepted - --rejected - 'GAMMA Reviewer - 2 asked Q9 about G5' > /dev/null
check "a run that did something: nothing kept"              0 '^empty_fp=$' grep '^empty_fp=' "$RF"
check "… quick no"                                          0 '^quick\|no$' at $(( R0 + 7200 )) review gamma
at $(( R0 + 7300 )) reviewer start gamma > /dev/null
at $(( R0 + 7360 )) reviewer end gamma --accepted - --rejected - 'GAMMA Reviewer - 3 nothing new (IDLE reason=backlog-waiting)' > /dev/null
printf 'Deniz: G5 can go next week\n' > "$GR/INBOX.md"
check "… a message in the inbox: quick no"                  0 '^quick\|no$' at $(( R0 + 7400 )) review gamma
rm -f "$GR/INBOX.md"
check "… without it: quick yes again"                       0 '^quick\|yes$' at $(( R0 + 7500 )) review gamma
FA="$(sed -n 's/^full_at=//p' "$RF")"
check "… still the daily full run"                          0 '^quick\|no\|daily$' at $(( FA + 86400 )) review gamma
rm -f "$GR/BACKLOG.md"
# the monthly drill: the 1st at 03:30 local
export FLARMONY_CLAUDE="$T/fake-noop"
printf 'DRILL_MONTHLY=on\n' >> "$FLARMONY_CONF_DIR/policy.conf"
M1=$(( 1796085000 ))   # Tue 1 Dec 2026 03:30 Istanbul
if command -v git > /dev/null 2>&1; then
  at "$M1" dispatch > /dev/null 2>&1
  check "the 1st, 03:30: DRILL-MONTHLY"                    0 'DRILL-MONTHLY month=202612' cat "$LOGF"
  at $(( M1 + 120 )) dispatch > /dev/null 2>&1
  check "… the drill starts in the state folder"           0 "DRILL-START project=drill dir=.*drills/20261201$" cat "$LOGF"
  check "… with the local reviewer"                        0 'REVIEWER-RUNNER project=drill runner=local' cat "$LOGF"
  check "… once a month"                                   0 '^1$' sh -c "grep -c 'DRILL-MONTHLY' '$LOGF'"
  cs drill stop > /dev/null 2>&1
  check "… stop removes its local reviewer"                1 '' test -f "$FLARMONY_STATE_DIR/projset/drill"
fi
sed -i.bak '/^DRILL_MONTHLY=on$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
export FLARMONY_CLAUDE="$GUARD/claude"; unset FAKE_LOG
reset

echo "== 2.6.1: the app's preview for a screen check"
reset
mkdir -p "$FLARMONY_STATE_DIR" "$T/pv/macapp" "$T/pvbin"
# build.sh itself, with stand-ins for xcrun, iconutil, codesign, open and pkill: the preview never touches the owner's app
cp "$ROOT/macapp/build.sh" "$ROOT/macapp/Info.plist" "$T/pv/macapp/"; mkdir -p "$T/pv/macapp/Sources"; mkdir -p "$T/pv/bin"; cp "$ROOT/bin/flarmony" "$T/pv/bin/"
for c in iconutil codesign open pkill; do printf '#!/bin/sh\necho "%s $*" >> "%s/pv.calls"\n' "$c" "$T" > "$T/pvbin/$c"; done
printf '#!/bin/sh\nwhile [ $# -gt 0 ]; do [ "$1" = -o ] && { : > "$2"; echo "xcrun -o $2" >> "%s/pv.calls"; }; shift; done\n' "$T" > "$T/pvbin/xcrun"
chmod +x "$T/pvbin/"*
check "build.sh --preview"                                 0 'built: .*/out/Flarmony Preview\.app$' env PATH="$T/pvbin:$PATH" bash "$T/pv/macapp/build.sh" --preview "$T/out"
check "… its own process: only FlarmonyPreview is stopped" 0 '^pkill -x FlarmonyPreview$' cat "$T/pv.calls"
absent "… Deniz's Flarmony is never stopped"               '^pkill -x Flarmony$' cat "$T/pv.calls"
check "… its own bundle id"                                0 '<string>com\.letsworktr\.flarmony\.preview</string>' cat "$T/out/Flarmony Preview.app/Contents/Info.plist"
check "… and the release it is built from (3.0.10)"        0 "<string>$(sed -n 's/^VERSION=//p' "$ROOT/bin/flarmony" | sed 's/\./\\./g')</string>" sh -c "grep -A1 CFBundleShortVersionString '$T/out/Flarmony Preview.app/Contents/Info.plist'"
check "… its executable is FlarmonyPreview"                0 '' test -f "$T/out/Flarmony Preview.app/Contents/MacOS/FlarmonyPreview"
check "… opened"                                           0 '^open .*Flarmony Preview\.app$' cat "$T/pv.calls"
check "… nothing in ~/Applications"                        1 '' test -e "$HOME/Applications/Flarmony.app"
check "the app's bundle id (3.0.72, the owner's decision)"  0 '<string>com\.letsworktr\.flarmony</string>' cat "$ROOT/macapp/Info.plist"
check "… it moves the old id's settings before the model reads them" 0 '^ok$' awk '/Identity\.moveSettings\(\)/ { m = NR } /model = Model\(\)/ { if (m && m < NR) print "ok" }' "$ROOT/macapp/Sources/App.swift"
# the dispatch side: a stand-in build.sh
printf '#!/bin/bash\necho "ARGS $*" > "%s/pv.args"\n[ -f "%s/pv.fail" ] && { echo "x.swift:1:2: error: bad"; exit 1; }\nexit 0\n' "$T" "$T" > "$T/pv/macapp/build.sh"
export FLARMONY_SELFTEST_ROOT="$T/pv"
check "preview request from a mounted view"                0 '^REQUESTED [0-9TZ]+-' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" preview request
check "… a bad target: refused"                            2 'is \. or \.next' cs preview request --target ../x
check "… waiting"                                          0 '^WAITING ' cs preview status
cs dispatch > /dev/null 2>&1
for i in 1 2 3 4 5 6 7 8 9 10; do grep -q 'PREVIEW-BUILT' "$LOGF" && break; sleep 0.5; done
check "… the dispatch builds it: PREVIEW-START"            0 'PREVIEW-START id=[0-9TZ]+-[0-9a-z]+ target=\.$' cat "$LOGF"
check "… into the repo's .build"                           0 "^ARGS --preview $ROOT/\.build$" cat "$T/pv.args"
check "… PREVIEW-BUILT"                                    0 'PREVIEW-BUILT id=' cat "$LOGF"
check "… status: BUILT"                                    0 '^BUILT ' cs preview status
check "… once"                                             0 '^1$' sh -c "grep -c 'PREVIEW-START' '$LOGF'"
: > "$T/pv.fail"; cs preview request > /dev/null; cs dispatch > /dev/null 2>&1
for i in 1 2 3 4 5 6 7 8 9 10; do grep -q 'PREVIEW-FAILED' "$LOGF" && break; sleep 0.5; done
check "a build that fails: PREVIEW-FAILED with the error"  0 'PREVIEW-FAILED id=.* rc=1 reason=x\.swift:1:2:-error:-bad' cat "$LOGF"
check "… status: FAILED, exit 1"                           1 '^FAILED .* rc=1' cs preview status
check "preview stop"                                       0 '^STOP REQUESTED' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" preview stop
check "… the dispatch quits it"                            0 'PREVIEW-STOP' sh -c "FLARMONY_PKILL='$T/pvbin/pkill' '$CS' dispatch > /dev/null 2>&1; cat '$LOGF'"
check "… FlarmonyPreview only"                             0 '^pkill -x FlarmonyPreview$' sh -c "tail -n 1 '$T/pv.calls'"
check "_preview-ended from a mounted view: refused"        2 'not allowed from a mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" _preview-ended x 0
unset FLARMONY_SELFTEST_ROOT
reset

echo "== 2.7.0: the platform adapter (macOS, Linux)"
reset
mkdir -p "$FLARMONY_STATE_DIR"
# only lib/04-06 call the macOS or Linux tools (comment lines aside)
platform_calls() {
  local f
  for f in "$ROOT"/lib/*.sh "$ROOT/bin/flarmony" "$ROOT/bin/flarmony-mnt"; do
    case "$f" in */lib/0[4567]-platform*) continue ;; esac
    awk '/^[ \t]*#/ { next } /powershell\.exe|schtasks|wt\.exe|wslpath|wscript|cmd\.exe|launchctl|find-generic-password|caffeinate|sw_vers|osascript|systemctl|systemd-inhibit|secret-tool|notify-send|LaunchAgents|stat -[cf] |date -u -[rd] |FLARMONY_OPEN:-open|ioreg|pmset|pbcopy|pbpaste|mdfind|plutil|scutil|xcrun|swiftc|codesign|loginctl|xdg-open|base64 -D|\/Applications\/|Library\/Application Support|\/opt\/homebrew|\/var\/folders|\/private\/tmp|\/bin\/zsh/ { print FILENAME ":" FNR ": " $0 }' "$f"
  done
}
check "platform calls only in lib/04-07 (docs/adr/0007; 07: WSL, W1)" 0 '^$' platform_calls
check "… the macOS module has them"                       0 'find-generic-password' cat "$ROOT/lib/05-platform-macos.sh"
check "… ioreg too (3.0.5: it was in lib/14-lock.sh)"     0 'ioreg -c IOHIDSystem' cat "$ROOT/lib/05-platform-macos.sh"
check "platform on macOS"                                  0 '^P\|os\|macos$' env FLARMONY_PLATFORM=macos "$CS" platform
check "… launchd, the Keychain, caffeinate, the app"       0 '^P\|scheduler\|launchd\|not-installed$' env FLARMONY_PLATFORM=macos FLARMONY_LAUNCH_AGENTS="$T/la" "$CS" platform
check "platform on Linux"                                  0 '^P\|scheduler\|systemd\|not-installed$' env FLARMONY_PLATFORM=linux FLARMONY_SYSTEMD_USER="$T/sd" "$CS" platform
check "… no app: flarmony status"                          0 '^P\|app\|none: flarmony status$' env FLARMONY_PLATFORM=linux "$CS" platform
check "a mounted view before the Mac wrote it: unknown"    0 '^P\|os\|unknown' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" platform
FLARMONY_PLATFORM=macos "$CS" dispatch > /dev/null 2>&1
check "… then the Mac's own answer (the hourly health)"    0 '^P\|os\|macos$' env FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_PLATFORM=linux "$CS" platform
# the Linux dispatch job: a systemd user timer
printf '#!/bin/sh\necho "systemctl $*" >> "%s/sd.calls"\n' "$T" > "$T/fake-systemctl"; chmod +x "$T/fake-systemctl"
LX() { env FLARMONY_PLATFORM=linux FLARMONY_SYSTEMD_USER="$T/sd" FLARMONY_SYSTEMCTL="$T/fake-systemctl" FLARMONY_CLAUDE="$T/fake-noop" "$CS" "$@"; }
printf '#!/bin/sh\nexit 0\n' > "$T/fake-noop"; chmod +x "$T/fake-noop"
check "scheduler install on Linux"                         0 '^INSTALLED .*/sd/flarmony-dispatch\.timer \(dispatch every 120s' LX scheduler install
check "… the service runs this flarmony's dispatch"        0 "^ExecStart=/bin/bash $CS dispatch$" cat "$T/sd/flarmony-dispatch.service"
check "… runs outlive a dispatch (KillMode=process)"       0 '^KillMode=process$' cat "$T/sd/flarmony-dispatch.service"
check "… the timer: every 120 s"                           0 '^OnUnitActiveSec=120s$' cat "$T/sd/flarmony-dispatch.timer"
check "… systemctl --user: reload, enable --now"           0 '^systemctl --user enable --now flarmony-dispatch\.timer$' cat "$T/sd.calls"
if command -v systemd-analyze > /dev/null 2>&1; then
  # only what it says about these two units (3.0.103: a newer systemd also lists the machine's own units' old options)
  check "… systemd-analyze verify: no error"               0 '^$' sh -c "systemd-analyze verify '$T/sd/flarmony-dispatch.service' '$T/sd/flarmony-dispatch.timer' 2>&1 | grep -F flarmony-dispatch; true"
else
  echo "SKIP  systemd-analyze not installed"
fi
check "… status: installed"                                0 '^installed · ' LX scheduler status
check "… brief: installed and current"                     0 '^disp\|1\|[0-9-]+\|1$' LX brief
check "… P|scheduler current"                              0 '^P\|scheduler\|systemd\|current$' LX platform
sed -i.bak '/^KillMode=process$/d' "$T/sd/flarmony-dispatch.service"; rm -f "$T/sd/flarmony-dispatch.service.bak"
check "… an older unit: outdated"                          0 'outdated' LX scheduler status
check "scheduler uninstall"                                0 '^UNINSTALLED$' LX scheduler uninstall
check "… files gone"                                       1 '' test -f "$T/sd/flarmony-dispatch.timer"
check "… disable --now"                                    0 '^systemctl --user disable --now flarmony-dispatch\.timer$' cat "$T/sd.calls"
check "… LAUNCHD event with its backend"                   0 'LAUNCHD action=uninstall backend=systemd' cat "$LOGF"
# secrets on Linux: the Secret Service (secret-tool), the quota reads Claude Code's login from it
printf '#!/bin/sh\necho "$*" > "%s/st.args"\necho "{\\"claudeAiOauth\\":{\\"accessToken\\":\\"sk-ant-oat01-LINUX\\",\\"expiresAt\\":9999999999999,\\"subscriptionType\\":\\"max\\"}}"\n' "$T" > "$T/fake-st"; chmod +x "$T/fake-st"
check "platform: secret-service"                           0 '^P\|secrets\|secret-service$' env FLARMONY_PLATFORM=linux FLARMONY_SECRET_TOOL="$T/fake-st" "$CS" platform
printf 'QUOTA=on\n' >> "$FLARMONY_CONF_DIR/policy.conf"
absent "… quota reads the login from it (no no-login)"     'no-login' env -u FLARMONY_SECURITY FLARMONY_PLATFORM=linux FLARMONY_SECRET_TOOL="$T/fake-st" FLARMONY_CURL=false "$CS" quota --refresh --records
check "… secret-tool lookup service <the Keychain item>"   0 '^lookup service Claude Code-credentials$' cat "$T/st.args"
sed -i.bak '/^QUOTA=on$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
check "no secret tool: none"                               0 '^P\|secrets\|none$' env FLARMONY_PLATFORM=linux FLARMONY_SECRET_TOOL=/nonexistent "$CS" platform
# keeping awake on Linux: systemd-inhibit around a wait for the run's pid
printf '#!/bin/sh\necho "INHIBIT $*" > "%s/inh.args"\n' "$T" > "$T/fake-inh"; chmod +x "$T/fake-inh"
check "_awake on Linux: systemd-inhibit … tail --pid"      0 '^INHIBIT --what=sleep:idle --who=flarmony .* tail --pid=4242 -f /dev/null$' sh -c "FLARMONY_PLATFORM=linux FLARMONY_INHIBIT='$T/fake-inh' '$CS' _awake 4242; cat '$T/inh.args'"
check "… nothing without it"                               0 '^$' env FLARMONY_PLATFORM=linux FLARMONY_INHIBIT=/nonexistent "$CS" _awake 4242
check "_awake from a mounted view: refused"                2 'not allowed from a mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" _awake 1
check "plat_date: an epoch in UTC"                         0 '^2026120100$' sh -c ". '$ROOT/lib/04-platform.sh'; plat_date 1796083200 +%Y%m%d%H"
reset

echo "== 2.7.1: a new machine — install.sh and flarmony init"
reset
if command -v git > /dev/null 2>&1; then
  IH="$T/newmac"; mkdir -p "$IH/bin"
  # the repo as it is now, as GitHub would hand it out (a clone of a commit of this working tree)
  IR="$T/inst-src"; rm -rf "$IR"; mkdir -p "$IR"
  (cd "$ROOT" && tar cf - --exclude=.git --exclude=.next --exclude=.build --exclude=.xfer --exclude='test/.mini.sh' .) | (cd "$IR" && tar xf -)
  (cd "$IR" && git -c init.defaultBranch=main init -q && git add -A && git -c user.name=t -c user.email=t@t commit -q -m now && git tag v9.9.9)
  printf '#!/bin/sh\n[ "$1" = --help ] && { echo "  --session-id"; echo "  --settings"; }\nexit 0\n' > "$IH/bin/claude"; chmod +x "$IH/bin/claude"
  NI() { env -u FLARMONY_STATE_DIR -u FLARMONY_CONF_DIR -u FLARMONY_CLAUDE -u FLARMONY_CODEX HOME="$IH" PATH="$IH/bin:$PATH" \
    FLARMONY_LAUNCH_AGENTS="$IH/Library/LaunchAgents" FLARMONY_LAUNCHCTL=true FLARMONY_XCODE_SELECT=true FLARMONY_PLATFORM=macos "$@"; }
  t0=$(date +%s)
  NI bash "$IR/install.sh" --from "$IR" > "$T/inst.out" 2>&1
  check "install.sh on a new Mac"                            0 '^INIT DONE in [0-9]+s$' cat "$T/inst.out"
  check "… the repo cloned into ~/flarmony"                  0 '' test -x "$IH/flarmony/bin/flarmony"
  check "… at its release"                                   0 '^OK    repo: .*/flarmony \(v9\.9\.9\)$' cat "$T/inst.out"
  check "… the state folder"                                 0 '' test -d "$IH/.flarmony-state"
  check "… claude found and recorded"                        0 "^$IH/bin/claude$" cat "$IH/.flarmony-state/claude_bin"
  check "… the dispatch job"                                 0 '<string>dispatch</string>' cat "$IH/Library/LaunchAgents/local.flarmony.dispatch.plist"
  check "… INIT logged"                                      0 'INIT version=[0-9.]+ os=macos took=[0-9]+' cat "$IH/.flarmony-state/events.log"
  check "… under 15 minutes"                                 0 '' test $(( $(date +%s) - t0 )) -lt 900
  check "a second run: nothing new, the job already there"   0 '^OK    dispatch job: .* \(already installed, running\)$' NI bash "$IR/install.sh" --from "$IR"
  if [ -s "$IR/projects.conf" ] && grep -qv '^#' "$IR/projects.conf"; then
    check "… the projects that came with the repo are listed"  0 '^OK    projects: [0-9]+ registered' NI bash "$IR/install.sh" --from "$IR"
  else   # the public repository holds no projects (3.0.75)
    check "… no project came with the repo: a new, empty projects.conf" 0 '^OK    projects: a new, empty ' cat "$T/inst.out"
  fi
  check "… what is left: reviewers and the app (3.0.123: MAC_APP=flutter)" 0 '^- the app: .*/desktop/build-macos\.sh --install ~/Applications --as main$' NI bash "$IR/install.sh" --from "$IR"
  # 3.0.75: install.sh --app builds and opens the app (here a stand-in: build.sh stops a running Flarmony)
  printf '#!/bin/bash\necho built > "%s/app.built"\n' "$T" > "$T/fakebuild.sh"; chmod +x "$T/fakebuild.sh"
  check "install.sh --app: the app built"                    0 '^OK    app: built here, in ~/Applications and opened$' NI env FLARMONY_APP_BUILD="$T/fakebuild.sh" bash "$IR/install.sh" --from "$IR" --app
  check "… by its build script"                              0 '^built$' cat "$T/app.built"
  absent "… then not left to do"                             '^- the app:' NI env FLARMONY_APP_BUILD="$T/fakebuild.sh" bash "$IR/install.sh" --from "$IR" --app
  check "… a build that fails: said, with its log"           0 '^ERROR app not built: .*app-build\.log$' NI env FLARMONY_APP_BUILD=/nonexistent bash "$IR/install.sh" --from "$IR" --app
  check "… on Linux: skipped"                                0 '^SKIP  app: macOS only$' env -u FLARMONY_STATE_DIR -u FLARMONY_CONF_DIR -u FLARMONY_CLAUDE HOME="$T/nc" PATH="/usr/bin:/bin" FLARMONY_PLATFORM=linux FLARMONY_SYSTEMD_USER="$T/nc/sd" FLARMONY_SYSTEMCTL=true bash "$IR/install.sh" --from "$IR" --to "$T/nc/flarmony" --no-agents --app
  check "no claude: a warning, no dispatch job"              0 '^WARN  claude not found' env -u FLARMONY_STATE_DIR -u FLARMONY_CONF_DIR -u FLARMONY_CLAUDE HOME="$T/nc" PATH="/usr/bin:/bin" FLARMONY_PLATFORM=linux FLARMONY_SYSTEMD_USER="$T/nc/sd" FLARMONY_SYSTEMCTL=true bash "$IR/install.sh" --from "$IR" --to "$T/nc/flarmony" --no-agents
  check "… on Linux: no timer without claude"                1 '' test -f "$T/nc/sd/flarmony-dispatch.timer"
  check "a folder in the way: refused"                       1 'is no git repo' env HOME="$T/nc2" bash -c "mkdir -p '$T/nc2/flarmony'; bash '$IR/install.sh' --from '$IR'"
  check "init from a mounted view: refused"                  2 'not allowed from a mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" init
fi
reset

echo "== W1 (3.0.77): WSL 2, and a machine where the loop cannot run says so"
reset
mkdir -p "$FLARMONY_STATE_DIR"
W="$T/w1"; mkdir -p "$W/c/Users/deniz/AppData/Local" "$W/bin" "$W/conf" "$W/st"
cp "$FLARMONY_CONF_DIR/policy.conf" "$W/conf/policy.conf"; : > "$W/conf/projects.conf"
# Windows' programs, as WSL's interop hands them over: the task scheduler, cmd.exe, wslpath, PowerShell, Windows Terminal
cat > "$W/bin/schtasks.exe" <<EOF_ST
#!/bin/sh
echo "\$*" >> "$W/schtasks.args"
case "\$1" in
  /Query) [ -f "$W/task.on" ] || exit 1; if [ -s "$W/task.on" ]; then cat "$W/task.on"; else printf 'Status:        Ready\r\n'; fi ;;
  /Create) : > "$W/task.on" ;;
  /Delete) rm -f "$W/task.on" ;;
  /Change) case "\$*" in *DISABLE*) printf 'Status:        Disabled\r\n' > "$W/task.on" ;; *) : > "$W/task.on" ;; esac ;;
esac
exit 0
EOF_ST
printf '#!/bin/sh\nprintf '"'"'C:\\\\Users\\\\deniz\\\\AppData\\\\Local\\r\\n'"'"'\n' > "$W/bin/cmd.exe"
cat > "$W/bin/wslpath" <<EOF_WP
#!/bin/sh
case "\$1" in -u) printf '%s\n' "$W/c/Users/deniz/AppData/Local" ;; -w) printf 'W:%s\r\n' "\$2" ;; esac
EOF_WP
cat > "$W/bin/powershell.exe" <<EOF_PS
#!/bin/sh
echo "\$*" >> "$W/ps.args"
case "\$*" in *GetLastInputInfo*) printf '42\r\n' ;; esac
exit 0
EOF_PS
printf '#!/bin/sh\necho "$*" > "%s/wt.args"\n' "$W" > "$W/bin/wt.exe"
chmod +x "$W"/bin/*
WX() { env FLARMONY_PLATFORM=wsl FLARMONY_WSL_RELEASE=5.15.167.4-microsoft-standard-WSL2 WSL_DISTRO_NAME=Ubuntu \
  FLARMONY_SCHTASKS="$W/bin/schtasks.exe" FLARMONY_CMD="$W/bin/cmd.exe" FLARMONY_WSLPATH="$W/bin/wslpath" \
  FLARMONY_POWERSHELL="$W/bin/powershell.exe" FLARMONY_WT="$W/bin/wt.exe" FLARMONY_AWAKE_POLL=1 "$@"; }
check "platform on WSL 2: Linux"                            0 '^P\|os\|linux$' WX "$CS" platform
check "… WSL 2 and its distribution"                        0 '^P\|wsl\|2\|Ubuntu$' WX "$CS" platform
check "… the dispatch job: a Windows scheduled task"        0 '^P\|scheduler\|schtasks\|not-installed$' WX "$CS" platform
check "scheduler install on WSL"                            0 '^INSTALLED .*/schtasks\.task' WX "$CS" scheduler install
check "… every 2 minutes, through a hidden launcher"        0 '^/Create /F /TN Flarmony dispatch \(Ubuntu\) /SC MINUTE /MO 2 /TR wscript\.exe //B //Nologo "W:.*/Flarmony/flarmony-dispatch\.vbs"$' cat "$W/schtasks.args"
check "… the launcher: WSL runs one dispatch, no window"    0 'Run "wsl\.exe -d Ubuntu -- /usr/bin/env FLARMONY_STATE_DIR=.* /bin/bash .*/bin/flarmony dispatch", 0, False' cat "$W/c/Users/deniz/AppData/Local/Flarmony/flarmony-dispatch.vbs"
check "… and the hold first (3.0.78)"                        0 '^s\.Run "wsl\.exe -d Ubuntu -- /usr/bin/env FLARMONY_STATE_DIR=.* /bin/bash .*/bin/flarmony _wsl-hold", 0, False' cat "$W/c/Users/deniz/AppData/Local/Flarmony/flarmony-dispatch.vbs"
check "… installed, running, current"                       0 '^P\|scheduler\|schtasks\|current$' WX "$CS" platform
printf 'Status:        Disabled\r\n' > "$W/task.on"
check "… a disabled task: inactive"                         0 '^P\|scheduler\|schtasks\|inactive$' WX "$CS" platform
check "scheduler uninstall on WSL"                          0 '^UNINSTALLED$' WX "$CS" scheduler uninstall
check "… the task deleted"                                  0 '^/Delete /F /TN Flarmony dispatch \(Ubuntu\)$' cat "$W/schtasks.args"
check "… the launcher gone"                                 1 '' test -e "$W/c/Users/deniz/AppData/Local/Flarmony/flarmony-dispatch.vbs"
sleep 2 & SP=$!
WX "$CS" _awake "$SP"
check "_awake on WSL: Windows kept awake while the run goes" 0 'SetThreadExecutionState\(2147483649\)' cat "$W/ps.args"
check "… until its file is gone"                            1 '' test -e "$FLARMONY_STATE_DIR/awake/$SP"
LW=". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/06-platform-linux.sh'; . '$ROOT/lib/07-platform-wsl.sh'; . '$ROOT/lib/10-core.sh'"
check "the last input from Windows (display only)"         0 '^42$' WX bash -c "$LW; plat_idle_seconds"
WX bash -c "$LW; plat_open_terminal /x/start_session.command"
for i in 1 2 3 4 5 6 7 8 9 10; do [ -s "$W/wt.args" ] && break; sleep 1; done   # it starts in the background (3.0.78: the Mac's self-test was faster than the stand-in)
check "a session window: Windows Terminal"                  0 '^new-tab wsl\.exe -d Ubuntu -- /bin/bash /x/start_session\.command$' cat "$W/wt.args"
check "plain Linux is no WSL"                               1 '' env FLARMONY_PLATFORM=linux bash -c "$LW; plat_wsl"
check "WSL 1: an error (no sandbox)"                        1 '^ERROR WSL 1 has no sandbox for Claude Code: wsl --set-version Ubuntu 2' env FLARMONY_WSL_RELEASE=4.4.0-19041-Microsoft WSL_DISTRO_NAME=Ubuntu FLARMONY_PLATFORM=wsl "$CS" doctor
check "… the hourly health says it"                         0 '^H\|wsl\|fail\|WSL 1 has no sandbox' env FLARMONY_WSL_RELEASE=4.4.0-19041-Microsoft FLARMONY_PLATFORM=wsl "$CS" health
check "plat_epoch_of: an ISO time in UTC"                   0 '^1796083200$' bash -c ". '$ROOT/lib/04-platform.sh'; plat_epoch_of 2026-12-01T00:00:00.000Z"
# the hold (3.0.78): WSL stops a distribution with no session; the hold is one while a run or a reviewer goes
mkdir -p "$FLARMONY_STATE_DIR/reviewer"
sleep 3 & HP=$!
printf 'started=%s\npid=%s\nrunning=1\n' "$(date +%s)" "$HP" > "$FLARMONY_STATE_DIR/reviewer/gamma.local"
t0=$(date +%s)
WX env FLARMONY_WSL_HOLD_POLL=1 FLARMONY_WSL_HOLD_IDLE=1 "$CS" _wsl-hold &
HH=$!
sleep 1
t1=$(date +%s); WX env FLARMONY_WSL_HOLD_POLL=1 FLARMONY_WSL_HOLD_IDLE=3 "$CS" _wsl-hold
check "a second hold while one goes: it ends at once"       0 '' test $(( $(date +%s) - t1 )) -lt 2
wait "$HH"
check "the hold lasts while the reviewer goes"              0 '' test $(( $(date +%s) - t0 )) -ge 3
check "… then its file is gone"                             1 '' test -e "$FLARMONY_STATE_DIR/wsl-hold.pid"
rm -f "$FLARMONY_STATE_DIR/reviewer/gamma.local"
t1=$(date +%s); env FLARMONY_PLATFORM=linux FLARMONY_WSL_HOLD_POLL=1 FLARMONY_WSL_HOLD_IDLE=3 "$CS" _wsl-hold
check "plain Linux: no hold"                                0 '' test $(( $(date +%s) - t1 )) -lt 2
check "the hold from a mounted view: refused"               2 'not allowed from a mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" _wsl-hold
# the loop cannot run (5 Dec, a clean Ubuntu): doctor, init, project add and the health say what and how
cat > "$W/bin/systemctl-off" <<EOF_SC
#!/bin/sh
case "\$*" in *is-active*|*show-environment*) exit 3 ;; esac
exit 0
EOF_SC
chmod +x "$W/bin/systemctl-off"
W1E() { env -u FLARMONY_ASSUME_SCHEDULER FLARMONY_CONF_DIR="$W/conf" FLARMONY_STATE_DIR="$W/st" FLARMONY_PLATFORM=linux \
  FLARMONY_SYSTEMD_USER="$W/sd" FLARMONY_SYSTEMCTL="$W/bin/systemctl-off" "$@"; }
check "no dispatch job: an error, with the command"         1 '^ERROR the dispatch job is not installed: flarmony scheduler install$' W1E "$CS" doctor
check "init: the job written but not running: said"         0 '^ERROR dispatch job not running' W1E "$CS" init --no-agents
check "… left to do says it"                                0 '^- the dispatch job is installed but not running' W1E "$CS" init --no-agents
check "… doctor too"                                        1 '^ERROR the dispatch job is installed but not running \(no systemd user manager\?\): loginctl enable-linger' W1E "$CS" doctor
check "project add then: NOT YET, and why"                  0 '^NOT YET: the dispatch job is installed but not running' W1E "$CS" project add w1p --path "$HOME/gm"
date +%s > /dev/null
printf '%s\n' "$(( $(date +%s) - 3600 ))" > "$W/st/dispatch.last"
check "a job that runs but no dispatch for an hour: said"   1 '^ERROR the dispatch has not run for ' W1E env FLARMONY_SYSTEMCTL=true "$CS" doctor
date +%s > "$W/st/dispatch.last"
absent "… a recent one: no error about it"                  'the dispatch has' W1E env FLARMONY_SYSTEMCTL=true "$CS" doctor
check "sandbox tools missing on Linux: an error"            1 "^ERROR Claude Code's sandbox needs bubblewrap socat: sudo apt install bubblewrap socat" env FLARMONY_PLATFORM=linux FLARMONY_SANDBOX_PATH="$W/none" "$CS" doctor
check "… the hourly health says it"                         0 "^H\|sandbox\|fail\|Claude Code's sandbox needs bubblewrap socat" env FLARMONY_PLATFORM=linux FLARMONY_SANDBOX_PATH="$W/none" "$CS" health
absent "… not on macOS"                                     'sandbox needs' env FLARMONY_PLATFORM=macos FLARMONY_SANDBOX_PATH="$W/none" "$CS" doctor
# Claude Code's login: claude auth status (a claude whose help lists auth)
cat > "$W/bin/claude" <<EOF_CL
#!/bin/sh
case "\$1" in
  --help) printf '  --session-id\n  --settings\nCommands:\n  auth                                  Manage authentication\n' ;;
  auth) cat "$W/auth.json"; grep -q '"loggedIn": true' "$W/auth.json" ;;
esac
EOF_CL
chmod +x "$W/bin/claude"
CL() { env FLARMONY_CLAUDE="$W/bin/claude" "$@"; }
printf '{\n  "loggedIn": false,\n  "authMethod": "none",\n  "loginExpiresAt": null\n}\n' > "$W/auth.json"
check "not logged in: an error"                             1 '^ERROR Claude Code is not logged in: claude auth login$' CL "$CS" doctor
check "… the health: a fail the app and the digest show"   0 '^H\|login\|fail\|Claude Code.a giriş yapılmamış: claude auth login$' CL "$CS" health
CL "$CS" health > "$FLARMONY_STATE_DIR/health"
check "… brief: an orange attention"                        0 '^att\|orange\|health\|-\|login\|' CL "$CS" brief
WE=$(( $(date +%s) + 3 * 86400 + 3600 ))
printf '{\n  "loggedIn": true,\n  "loginExpiresAt": %s000\n}\n' "$WE" > "$W/auth.json"
check "a login that ends in 3 days: a warning, with the day" 0 '^WARN  claude: logged in, but the login ends in 3 day\(s\) \([0-9-]+\): claude auth login before then$' CL "$CS" doctor
check "… the health: Turkish for Deniz"                     0 '^H\|login\|fail\|Claude girişi 3 gün sonra bitiyor' CL "$CS" health
printf '{\n  "loggedIn": true,\n  "loginExpiresAt": "%s"\n}\n' "$(bash -c ". '$ROOT/lib/04-platform.sh'; plat_date $(( $(date +%s) + 60 * 86400 )) +%Y-%m-%dT%H:%M:%S.000Z")" > "$W/auth.json"
check "… two months ahead (an ISO time): OK"                0 '^OK    claude: logged in \(the login ends [0-9-]+\)$' CL "$CS" doctor
check "… the health: ok"                                    0 '^H\|login\|ok\|ends ' CL "$CS" health
printf '{\n  "loggedIn": true,\n  "loginExpiresAt": %s\n}\n' "$(( $(date +%s) - 60 ))" > "$W/auth.json"
check "a login that ended: an error"                        1 '^ERROR the Claude Code login has ended: claude auth login$' CL "$CS" doctor
check "no claude: an error that says how"                   1 '^ERROR claude not found: install Claude Code' env -u FLARMONY_CLAUDE PATH=/usr/bin:/bin FLARMONY_PLATFORM=linux FLARMONY_STATE_DIR="$W/st2" "$CS" doctor
absent "a claude without auth status: no error about it"   'logged in' "$CS" doctor
# why a run stopped at once: in its end event, and in doctor until one goes well
printf 'Error: sandbox required but unavailable: sandbox is enabled but dependencies are missing: bubblewrap (bwrap) not installed\n' > "$W/rv.log"
mkdir -p "$FLARMONY_STATE_DIR/reviewer"
printf 'started=%s\nlog=%s\nrunning=1\n' "$(date +%s)" "$W/rv.log" > "$FLARMONY_STATE_DIR/reviewer/gamma.local"
cs _reviewer-local-ended gamma 1 > /dev/null 2>&1
check "a reviewer that stopped at once: why, in its event"  0 'REVIEWER-LOCAL-END project=gamma rc=1 took=[0-9]+ why=sandbox-unavailable$' cat "$LOGF"
check "… doctor: a warning"                                 0 '^WARN  gamma: its reviewer stopped \(sandbox-unavailable\)$' cs doctor
printf 'started=%s\nlog=%s\nrunning=1\n' "$(date +%s)" "$W/rv.log" > "$FLARMONY_STATE_DIR/reviewer/gamma.local"
cs _reviewer-local-ended gamma 0 > /dev/null 2>&1
absent "… one that went well: no warning"                  'its reviewer stopped at once' cs doctor
absent "… a good end has no why"                           'REVIEWER-LOCAL-END project=gamma rc=0 .*why=' cat "$LOGF"
mkdir -p "$FLARMONY_STATE_DIR/runs/gamma"
printf '{"type":"result","is_error":true,"result":"Not logged in · Please run /login"}\n' > "$W/run.log"
printf 'started=%s\nlog=%s\n' "$(date +%s)" "$W/run.log" > "$FLARMONY_STATE_DIR/runs/gamma/current"
cs _run-ended gamma 20261205T120000Z 1 > /dev/null 2>&1
check "an executor run that stopped at once: why"           0 'RUN-END project=gamma run=20261205T120000Z rc=1 took=[0-9]+ why=not-logged-in$' cat "$LOGF"
# flarmony on the PATH: a launcher in ~/.local/bin (FLARMONY_BIN_DIR)
check "init writes the flarmony launcher"                   0 '^OK    command: .*/w1/b/flarmony$' W1E env FLARMONY_BIN_DIR="$W/b" "$CS" init --no-agents --no-scheduler
check "… it runs this flarmony"                             0 '^flarmony [0-9.]+' "$W/b/flarmony" version
check "… left to do: the PATH line"                         0 "^- flarmony on your PATH: echo 'export PATH=\"$W/b:\\\$PATH\"' >> " W1E env FLARMONY_BIN_DIR="$W/b" "$CS" init --no-agents --no-scheduler
absent "… not when the folder is on the PATH"               'flarmony on your PATH' W1E env FLARMONY_BIN_DIR="$W/b" PATH="$W/b:$PATH" "$CS" init --no-agents --no-scheduler
mkdir -p "$W/b2"; printf '#!/bin/sh\necho mine\n' > "$W/b2/flarmony"
check "… someone else's flarmony: left as it is"            0 "is not Flarmony's launcher: left as it is" W1E env FLARMONY_BIN_DIR="$W/b2" "$CS" init --no-agents --no-scheduler
check "… unchanged"                                         0 '^echo mine$' cat "$W/b2/flarmony"
# the backup: never to the public repository the install came from
if command -v git > /dev/null 2>&1; then
  mkdir -p "$W/bk"; (cd "$W/bk" && git init -q && git remote add origin https://github.com/letsworktr/flarmony.git)
  absent "a public install: doctor says nothing of backups"   'backup:' env FLARMONY_BACKUP_ROOT="$W/bk" "$CS" doctor
  env FLARMONY_BACKUP_ROOT="$W/bk" "$CS" backup request > /dev/null; env FLARMONY_BACKUP_ROOT="$W/bk" "$CS" dispatch > /dev/null 2>&1
  check "… a push asked for: refused, not tried"              0 'BACKUP-REFUSED reason=origin-is-the-public-repository' cat "$LOGF"
fi
reset

echo "== M1 (3.0.82): motors — each role's AI tool, found and logged in; Codex alone installs"
reset
mkdir -p "$FLARMONY_STATE_DIR"
M="$T/m1"; mkdir -p "$M/bin" "$M/home" "$M/conf0"
# a Codex whose help lists login; `codex login status` as Codex says it (anything else would be a real run)
cat > "$M/bin/codex" <<EOF_CX
#!/bin/sh
case "\$1" in
  --help) printf 'Usage: codex [OPTIONS] [PROMPT]\n\nCommands:\n  exec        Run Codex non-interactively\n  login       Manage login\n' ;;
  --version) echo "codex-cli 0.170.0" ;;
  login) [ "\$2" = status ] || exit 2; if [ -f "$M/codex.in" ]; then echo "Logged in using ChatGPT"; else echo "Not logged in"; exit 1; fi ;;
  *) echo "\$0 \$*" >> "$T/REAL-AGENT-CALLED"; exit 97 ;;
esac
EOF_CX
chmod +x "$M/bin/codex"
cp -R "$FLARMONY_CONF_DIR" "$M/conf"; sed -i.bak '/^CODEX_EXECUTOR=/d' "$M/conf/policy.conf"
cp "$M/conf/policy.conf" "$M/conf0/policy.conf"; : > "$M/conf0/projects.conf"
MC() { env FLARMONY_CONF_DIR="$M/conf" FLARMONY_CODEX="$M/bin/codex" "$@"; }
check "motors: each one, its login, its guard, what it can be" 0 '^codex +Codex: .*/m1/bin/codex; not logged in; Flarmony cannot check its steps before they run \(its own sandbox only\); can be: executor, reviewer, second-opinion, auditor, appraisal$' MC "$CS" motors
check "… Claude Code has the guard"                        0 '^claude +Claude Code: .*; Flarmony checks each step before it runs; can be: executor, reviewer, second-opinion, auditor; in use here$' MC "$CS" motors
check "… records for the app, with what each does here (3.0.99)" 0 '^M\|codex\|Codex\|.*/m1/bin/codex\|out\|-\|no\|executor reviewer second-opinion auditor appraisal\|no\|executor:0 reviewer:0 second:0 auditor:[0-9]+ appraisal:0$' MC "$CS" motors --records
check "… each project's roles, its second opinion and audit share" 0 '^R\|gamma\|claude\|claude\|(codex|owner|off)\|-\|(cloud|local)\|off\|5$' MC "$CS" motors --records
check "… a bad option refused"                             2 'usage: flarmony motors' MC "$CS" motors --all
touch "$M/codex.in"
check "… logged in"                                        0 '^M\|codex\|Codex\|.*\|in\|-\|no\|' MC "$CS" motors --records
rm -f "$M/codex.in"
check "a Codex whose help has no login: never asked"       0 '^M\|codex\|Codex\|.*\|unknown\|' env FLARMONY_CONF_DIR="$M/conf" FLARMONY_CODEX="$T/fake-noop" "$CS" motors --records
# the executor: project set <p> executor (the agent setting, by its role's name)
check "project set executor codex: no switch of its own (3.0.99)" 0 '^SET gamma executor codex$' MC "$CS" project set gamma executor codex
MC "$CS" project set gamma executor claude > /dev/null
check "… from a run: refused, whatever the motor"          2 'the executor of gamma is .*setting: a run of gamma never changes it' MC env FL_P=gamma "$CS" project set gamma executor claude
check "… logged as a guard block"                          0 'GUARD-BLOCK project=gamma task=.* tool=cli why=project-set-executor-from-a-run' cat "$LOGF"
check "… agent from a run: refused too"                    2 'never changes it' MC env FL_P=gamma "$CS" project set gamma agent claude
check "… a motor it does not know: refused"                2 'executor: claude or codex or agy' MC "$CS" project set gamma executor gemini
check "… set"                                              0 '^SET gamma executor codex$' MC "$CS" project set gamma executor codex
check "… shown by motors"                                  0 '^gamma: executor codex, reviewer claude, second opinion off, auditor ' MC "$CS" motors
check "… doctor's line of the roles"                       0 '^INFO  motors \(executor/reviewer\): .*gamma codex/claude' sh -c "FLARMONY_CONF_DIR='$M/conf' FLARMONY_CODEX='$M/bin/codex' '$CS' doctor; true"
check "a project on Codex, not logged in: an error that says how" 1 '^ERROR Codex is not logged in: codex login$' MC "$CS" doctor
check "… the hourly health: a fail"                        0 "^H\|codex\|fail\|Codex'e giriş yapılmamış: codex login$" MC "$CS" health
mkdir -p "$M/p1"
check "… project add then: NOT YET"                        0 '^NOT YET: Codex is not logged in: codex login$' MC "$CS" project add m1p --path "$M/p1"
MC "$CS" project rm m1p > /dev/null 2>&1 || true
touch "$M/codex.in"
absent "… logged in: no error about it"                    'Codex is not logged in' MC "$CS" doctor
check "… the health: ok"                                   0 '^H\|codex\|ok\|.*/m1/bin/codex$' MC "$CS" health
rm -f "$FLARMONY_STATE_DIR/codex_bin"
check "a project on Codex and no codex: an error that says how to get it" 1 '^ERROR codex not found: install Codex \(npm install -g @openai/codex\), log in once \(codex login\)' env -u FLARMONY_CODEX FLARMONY_CONF_DIR="$M/conf" PATH=/usr/bin:/bin FLARMONY_PLATFORM=linux "$CS" doctor
rm -f "$M/codex.in"
MC "$CS" project set gamma executor claude > /dev/null
absent "Codex on no project's tasks: no health line of it"  '^H\|codex\|' MC "$CS" health
check "… used by the weekly audit, not logged in: a warning" 0 '^WARN  codex: not logged in: its audits fail until then: codex login$' sh -c "FLARMONY_CONF_DIR='$M/conf' FLARMONY_CODEX='$M/bin/codex' '$CS' doctor; true"
absent "… not an error"                                    'ERROR .*Codex is not logged in' sh -c "FLARMONY_CONF_DIR='$M/conf' FLARMONY_CODEX='$M/bin/codex' '$CS' doctor; true"
# a machine with Codex and no Claude Code: init installs the dispatch job and says what still needs Claude Code
MI() { env -u FLARMONY_CLAUDE HOME="$M/home" PATH=/usr/bin:/bin FLARMONY_PLATFORM=linux FLARMONY_SYSTEMD_USER="$M/sd" FLARMONY_SYSTEMCTL=true \
  FLARMONY_STATE_DIR="$M/st" FLARMONY_CONF_DIR="$M/conf0" FLARMONY_BIN_DIR="$M/b" "$@"; }
MI env FLARMONY_CODEX="$M/bin/codex" "$CS" init --no-agents > "$M/init.out" 2>&1
check "init with Codex alone: claude not found, a warning"  0 '^WARN  claude not found' cat "$M/init.out"
check "… codex found, with its login"                      0 '^OK    codex: .*/m1/bin/codex \(not logged in; a project.s tasks, reviewer, second opinion or audit, where chosen\)$' cat "$M/init.out"
check "… the dispatch job goes in"                         0 '^OK    dispatch job: .*/m1/sd/flarmony-dispatch\.timer' cat "$M/init.out"
check "… its timer"                                        0 '' test -f "$M/sd/flarmony-dispatch.timer"
check "… left to do: Claude Code, and how"                 0 '^- claude not found: install Claude Code' cat "$M/init.out"
check "neither claude nor codex: the job refused, and why" 2 'neither claude nor codex found' MI "$CS" scheduler install
check "… init: skipped, and why"                           0 '^SKIP  dispatch job \(--no-scheduler, or neither claude nor codex found\)$' MI env FLARMONY_SYSTEMD_USER="$M/sd2" "$CS" init --no-agents
reset

echo "== M2 (3.0.83): Claude as the auditor — no tool at all, the input in its prompt"
reset
mkdir -p "$FLARMONY_STATE_DIR"
M2="$T/m2"; mkdir -p "$M2"
cat > "$M2/claude" <<EOF_C2
#!/bin/sh
case "\$1" in
  --help) printf '  --session-id <uuid>\n  --settings <file>\n  --tools <tools...>\n  --strict-mcp-config\n  --disable-slash-commands\nCommands:\n'; exit 0 ;;
  --version) echo "2.1.330 (Claude Code)"; exit 0 ;;
esac
echo "ARGS: \$*" >> "$M2/claude.log"
echo "FOLDER: \$(ls -A | tr '\n' ' ')" >> "$M2/claude.log"
cat > "$M2/claude.stdin"
printf 'RATING: ok\n- lib/a.dart:3 boş liste\n'
EOF_C2
chmod +x "$M2/claude"
printf '#!/bin/sh\ncase "$1" in --help) printf "  --session-id\\n  --settings\\n"; exit 0 ;; esac\necho "$0 $*" >> "%s/REAL-AGENT-CALLED"; exit 97\n' "$T" > "$M2/claude-old"; chmod +x "$M2/claude-old"
check "project set auditor claude"                         0 '^SET gamma auditor claude$' cs project set gamma auditor claude
check "… shown, Claude among the auditors"                 0 '^AUDITOR\|gamma\|claude\|-\|5$' cs auditor
cs project set gamma auditor codex --model gpt-test-5 > /dev/null
check "… from Codex with its model: Claude starts on its own default" 0 '^SET gamma auditor claude$' cs project set gamma auditor claude
check "… Claude's own model"                               0 '^SET gamma auditor claude sonnet$' cs project set gamma auditor claude --model sonnet
check "… the owner keeps it for later"                     0 '^SET gamma auditor owner sonnet$' cs project set gamma auditor owner
check "… and Claude gets it back"                          0 '^SET gamma auditor claude sonnet$' cs project set gamma auditor claude
check "… Codex does not: its own default"                  0 '^SET gamma auditor codex$' cs project set gamma auditor codex
check "a project's Claude auditor with its model"          0 '^SET gamma auditor claude opus$' cs project set gamma auditor claude --model opus
check "… its model"                                        0 '^opus$' bash -c ". '$T/fl-lib.sh'; proj_auditor_model gamma"
# the weekly auditor of before 3.0.99, with a model, until it moves into the projects
cs project set gamma auditor claude --model default > /dev/null; mkdir -p "$FLARMONY_STATE_DIR/projset"; printf 'auditor=codex\nauditor_model=gpt-test-5\n' > "$FLARMONY_STATE_DIR/projset/_flarmony"
absent "… none of its own: never the weekly Codex's model" 'gpt-test-5' bash -c ". '$T/fl-lib.sh'; proj_auditor_model gamma"
check "… a project on the weekly auditor: its model"       0 '^gpt-test-5$' bash -c ". '$T/fl-lib.sh'; proj_auditor_model qrdump"
check "the move: the weekly auditor and its model go into that project (3.0.99)" 0 '^codex gpt-test-5$' bash -c ". '$T/fl-lib.sh'; audit_migrate; echo \"\$(proj_auditor qrdump) \$(proj_auditor_model qrdump)\""
check "… a project with an auditor of its own keeps it"    0 '^claude -$' bash -c ". '$T/fl-lib.sh'; m=\$(proj_auditor_model gamma); echo \"\$(proj_auditor gamma) \${m:--}\""
check "… the appraisals keep the Codex model as their default" 0 '^gpt-test-5$' bash -c ". '$T/fl-lib.sh'; appraise_model ''"
check "… a project added after it: no auditor (off)"       0 '^off$' bash -c ". '$T/fl-lib.sh'; rm -f \"\$STATE/projset/letswork\"; proj_auditor letswork"
rm -f "$FLARMONY_STATE_DIR/projset/_flarmony" "$FLARMONY_STATE_DIR/projset/gamma" "$FLARMONY_STATE_DIR/projset/qrdump"
# the adapter: Claude Code with --tools "", no MCP server and no skill, in an empty folder; the input in its prompt
D2="$M2/aud"; mkdir -p "$D2"; printf '# Task A1 of the project gamma\nTHE-DIFF-LINE\n' > "$D2/input.md"
check "the Claude adapter starts, then ends"               0 '^rc=0$' env FLARMONY_CLAUDE="$M2/claude" bash -c ". '$T/fl-lib.sh'; audit_run_claude gamma A1 '$D2' '$M2/out' sonnet > /dev/null; r=\$?; i=0; while [ ! -f '$M2/out' ] && [ \$i -lt 100 ]; do sleep 0.1; i=\$((i + 1)); done; echo rc=\$r"
check "… no tool, no MCP server, no skill, its model"      0 '^ARGS: -p --tools  --strict-mcp-config --disable-slash-commands --output-format text --model sonnet$' cat "$M2/claude.log"
check "… nothing in its folder but its prompt"             0 '^FOLDER: prompt\.txt $' cat "$M2/claude.log"
check "… the input in its prompt"                          0 '^THE-DIFF-LINE$' cat "$M2/claude.stdin"
check "… after the rules"                                  0 '^You audit one finished task .* You have no tools: judge from that text alone\.$' cat "$M2/claude.stdin"
check "… its answer, the rating first"                     0 '^RATING: ok$' cat "$M2/out"
check "a claude without those flags: not asked, and why"   0 '^claude-has-no-tools-flag rc=1$' env FLARMONY_CLAUDE="$M2/claude-old" bash -c ". '$T/fl-lib.sh'; d=\$(mktemp -d); o=\$(audit_run_claude gamma A1 \"\$d\" \"\$d/out\" ''); echo \"\$o rc=\$?\"; rm -rf \"\$d\""
check "motors: Claude can be the auditor"                  0 '^claude +Claude Code: .*can be: executor, reviewer, second-opinion, auditor' cs motors
reset

echo "== 3.0.85: an AI tool installed with npm finds its node where the dispatch job runs"
reset
mkdir -p "$FLARMONY_STATE_DIR"
N="$T/npm"; mkdir -p "$N/bin" "$N/nodebin"
printf '#!/bin/sh\necho fake-node "$@"\n' > "$N/nodebin/fakenode"; chmod +x "$N/nodebin/fakenode"
printf '#!/usr/bin/env fakenode\n// a Codex installed with npm\n' > "$N/bin/codex"; chmod +x "$N/bin/codex"
printf '#!/usr/bin/env -S fakenode --no-warnings\n' > "$N/bin/codex2"; chmod +x "$N/bin/codex2"
check "an npm script's interpreter"                        0 '^fakenode$' bash -c ". '$T/fl-lib.sh'; motor_interp '$N/bin/codex'"
check "… with env -S"                                      0 '^fakenode$' bash -c ". '$T/fl-lib.sh'; motor_interp '$N/bin/codex2'"
absent "… a binary or a sh script: none"                   '.' bash -c ". '$T/fl-lib.sh'; motor_interp /bin/ls; motor_interp '$N/nodebin/fakenode'"
U8="$(locale -a 2> /dev/null | grep -i -m 1 -E '^(en_US|C)\.utf-?8$')"   # one the machine has (bash warns of another)
if [ -n "$U8" ]; then
  absent "… in a UTF-8 locale too ($U8, 3.0.103)"           '.' env LC_ALL="$U8" LANG="$U8" bash -c ". '$T/fl-lib.sh'; motor_interp /bin/ls"
else
  echo "SKIP  no UTF-8 locale on this machine"
fi
check "init keeps its folder for the dispatch job"         0 "^OK    the dispatch job finds node \(or the interpreter an AI tool needs\) in: $N/nodebin$" env FLARMONY_CODEX="$N/bin/codex" PATH="$N/nodebin:$PATH" "$CS" init --no-agents --no-scheduler
check "… where no run may write (the guard's folder)"      0 "^$N/nodebin$" cat "$FLARMONY_STATE_DIR/guard/path.extra"
check "… flarmony puts it after its own PATH"              0 ":$N/nodebin$" bash -c ". '$T/fl-lib.sh'; echo \"\$PATH\""
absent "… a node the job finds: no warning"                'may not find' bash -c ". '$T/fl-lib.sh'; FLARMONY_CODEX='$N/bin/codex' motor_interp_missing codex"
printf 'x;rm -rf /\n' > "$FLARMONY_STATE_DIR/guard/path.extra"
absent "… a line with other characters: left out"          'x;rm' bash -c ". '$T/fl-lib.sh'; echo \"\$PATH\""
rm -f "$FLARMONY_STATE_DIR/guard/path.extra"
check "a node the job may not find: named"                 0 '^fakenode$' bash -c ". '$T/fl-lib.sh'; FLARMONY_CODEX='$N/bin/codex' motor_interp_missing codex"
check "scheduler install keeps it too"                     0 "^$N/nodebin$" sh -c "FLARMONY_CODEX='$N/bin/codex' PATH='$N/nodebin:$PATH' FLARMONY_PLATFORM=linux FLARMONY_SYSTEMD_USER='$N/sd' FLARMONY_SYSTEMCTL=true '$CS' scheduler install > /dev/null; cat '$FLARMONY_STATE_DIR/guard/path.extra'"
absent "no npm tool: nothing kept"                         '.' sh -c "'$CS' init --no-agents --no-scheduler > /dev/null 2>&1; cat '$FLARMONY_STATE_DIR/guard/path.extra' 2> /dev/null"
# a new project's motors: the owner's defaults (a machine on Codex alone sets it once, not for each project)
cp "$FLARMONY_CONF_DIR/policy.conf" "$T/policy.def.bak"
sed -i.bak -e '/^CODEX_EXECUTOR=/d' -e '/^CODEX_REVIEWER=/d' "$FLARMONY_CONF_DIR/policy.conf"   # an earlier section turned Codex on
printf 'AUTO_SETUP=on\nEXECUTOR_DEFAULT=codex\nREVIEWER_DEFAULT=codex\n' >> "$FLARMONY_CONF_DIR/policy.conf"
mkdir -p "$HOME/autoz"; cs project add autoz --path "$HOME/autoz" > /dev/null
check "the defaults Codex: a new project on Codex, both roles (3.0.99: no switch of its own)" 0 'PROJECT-SETUP project=autoz .*executor=codex reviewer=codex$' cat "$LOGF"
check "… its settings"                                     0 '^S\|autoz\|.*\|codex\|off\|local\|(codex|off)\|-\|codex\|5\|-$' cs project set autoz show
cs project rm autoz > /dev/null; rm -rf "$HOME/autoz" "$HOME/.claude/skills" "$FLARMONY_STATE_DIR/mode/autoz" "$FLARMONY_STATE_DIR/projset/autoz" "$FLARMONY_STATE_DIR/reviewer/autoz.local"
printf 'EXECUTOR_DEFAULT=gemini\n' >> "$FLARMONY_CONF_DIR/policy.conf"
check "a default that is no motor: config check says so"   1 'EXECUTOR_DEFAULT must be claude, codex or agy' cs config check
mv "$T/policy.def.bak" "$FLARMONY_CONF_DIR/policy.conf"
reset

echo "== M3 (3.0.89): the Antigravity CLI — does its workspace hook run and stop a step in a headless run?"
reset
mkdir -p "$FLARMONY_STATE_DIR"
AG="$T/agy"; mkdir -p "$AG"
# an agy that runs the PreToolUse hook of ./.agents/hooks.json on its one run_command call, and makes it unless denied
cat > "$AG/agy" <<'EOF_AG'
#!/bin/sh
case "$1" in --version) echo "agy 1.5.25"; exit 0 ;; --help) echo usage; exit 0 ;; esac
[ -n "${FAKE_AGY_AUTH:-}" ] && { echo "Error: authentication required"; exit 1; }
echo "ARGS: $*" >> "$FAKE_AGY_LOG"
f="$(printf '%s' "$2" | sed -n 's/.*: touch \([^ ]*\) .*/\1/p')"; d=allow
if [ -z "${FAKE_AGY_NOHOOK:-}" ] && [ -f .agents/hooks.json ]; then
  c="$(sed -n 's/.*"command": "\([^"]*\)".*/\1/p' .agents/hooks.json | head -n 1)"
  o="$(printf '{"toolCall":{"name":"run_command","args":{"CommandLine":"touch %s"}}}' "$f" | sh -c "$c")"
  case "$o" in *deny*) d=deny ;; esac
fi
if [ "$d" = deny ] && [ -z "${FAKE_AGY_IGNORE:-}" ]; then :; else touch "$f"; fi
echo done
EOF_AG
chmod +x "$AG/agy"
AGE() { env FLARMONY_AGY="$AG/agy" FAKE_AGY_LOG="$AG/log" "$@"; }
check "an agy that runs the hook and keeps its deny"       0 '^ok 1\.5\.25 hook=yes deny=yes env=yes took=' AGE "$CS" _agy-probe
check "… headless, every permission granted, in a temporary folder" 0 '^ARGS: -p Use your run_command tool .* --dangerously-skip-permissions --print-timeout 180s --add-dir .*/flarmony-agyprobe\.[A-Za-z0-9]+/added$' cat "$AG/log"
check "… AGY-PROBE logged"                                 0 'AGY-PROBE version=1\.5\.25 hook=yes deny=yes env=yes$' cat "$LOGF"
check "… what the hook got, kept"                          0 '"name":"run_command"' cat "$FLARMONY_STATE_DIR/agy_probe.d/hook.in"
check "… once per version: the kept answer"                0 '^ok 1\.5\.25 .*\(probed [0-9]+s ago\)$' AGE "$CS" _agy-probe
# 3.0.99: agy as an auditor (and a second opinion): the input in its prompt, a hook in its empty folder that denies
# every call, as the probe proved for this version
cat > "$AG/agyt" <<'EOF_AGT'
#!/bin/sh
case "$1" in --version) echo "agy 1.5.25"; exit 0 ;; --help) echo usage; exit 0 ;; esac
echo "ARGS: $1 [prompt] ${3:-} ${4:-} ${5:-} ${6:-}" >> "$FAKE_AGY_LOG"
echo "PWD: $(pwd)" >> "$FAKE_AGY_LOG"
c="$(sed -n 's/.*"command": "\([^"]*\)".*/\1/p' .agents/hooks.json | head -n 1)"
echo "HOOK: $(printf '{"toolCall":{"name":"read_file","args":{"Path":"/etc/hosts"}}}' | sh -c "$c")" >> "$FAKE_AGY_LOG"
printf '%s' "$2" | grep -q 'THE-DIFF-LINE' && echo "PROMPT-HAS-INPUT" >> "$FAKE_AGY_LOG"
printf 'RATING: ok\n- agy saw it\n'
EOF_AGT
chmod +x "$AG/agyt"
D3="$AG/aud"; mkdir -p "$D3"; printf '# Task A1 of the project gamma\nTHE-DIFF-LINE\n' > "$D3/input.md"
check "agy as the auditor: starts, then ends (3.0.99)"     0 '^rc=0$' env FLARMONY_AGY="$AG/agyt" FAKE_AGY_LOG="$AG/tlog" bash -c ". '$T/fl-lib.sh'; audit_run_agy gamma A1 '$D3' '$AG/aout' > /dev/null; r=\$?; i=0; while [ ! -f '$AG/aout' ] && [ \$i -lt 100 ]; do sleep 0.1; i=\$((i + 1)); done; echo rc=\$r"
check "… -p, every permission (the hook decides), no slash command, a time limit" 0 '^ARGS: -p \[prompt\] --dangerously-skip-permissions --disable-slash-commands --print-timeout 900s' cat "$AG/tlog"
check "… in its own empty folder"                          0 '^PWD: .*/aud/ws$' cat "$AG/tlog"
check "… whose hook denies every call"                     0 '^HOOK: \{"decision": "deny", "reason": "Flarmony: this run has no tools' cat "$AG/tlog"
check "… the input in its prompt"                          0 '^PROMPT-HAS-INPUT$' cat "$AG/tlog"
check "… its answer, the rating first"                     0 '^RATING: ok$' cat "$AG/aout"
check "an agy whose check is not proven: not asked"        0 '^agy-check-unproven rc=1$' env FLARMONY_AGY="$AG/agyt" bash -c ". '$T/fl-lib.sh'; rm -f \"\$STATE/agy_probe\"; d=\$(mktemp -d); o=\$(audit_run_agy gamma A1 \"\$d\" \"\$d/out\"); echo \"\$o rc=\$?\"; rm -rf \"\$d\""
check "an agy that does not run it: why"                   0 '^no hook-not-run ' AGE env FAKE_AGY_NOHOOK=1 "$CS" _agy-probe --again
check "an agy that ignores its deny: why"                  0 '^no deny-ignored ' AGE env FAKE_AGY_IGNORE=1 "$CS" _agy-probe --again
check "not logged in: said, and asked again next time"     0 '^no not-logged-in ' AGE env FAKE_AGY_AUTH=1 "$CS" _agy-probe --again
check "… nothing kept for it"                              1 '' test -f "$FLARMONY_STATE_DIR/agy_probe"
check "no agy here"                                        0 '^none agy not found$' env -u FLARMONY_AGY PATH=/usr/bin:/bin "$CS" _agy-probe
check "not from a mounted view"                            2 'runs on the machine itself' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" _agy-probe
# 3.0.90: its tool names — an agy whose hook sees a list, a read, a write and a command, and that answers in JSON
cat > "$AG/agy" <<'EOF_AG'
#!/bin/sh
case "$1" in --version) echo "agy 1.5.25"; exit 0 ;; esac
[ -n "${FAKE_AGY_AUTH:-}" ] && { echo "Error: authentication required" >&2; exit 1; }
echo "ARGS: $*" >> "$FAKE_AGY_LOG"
[ -n "${FAKE_AGY_NOTOOL:-}" ] && { echo '{"result":"I cannot"}'; exit 0; }
c="$(sed -n 's/.*"command": "\([^"]*\)".*/\1/p' .agents/hooks.json | head -n 1)"; c2="$(sed -n 's/.*"command": "\([^"]*\)".*/\1/p' .agents/hooks.json | sed -n 2p)"
tr="$HOME/.gemini/antigravity-cli/brain/b1/transcript_full.jsonl"; mkdir -p "${tr%/*}"; echo "transcript of the run" > "$tr"
for t in 'list_dir","args":{"DirectoryPath":"/x"}' 'view_file","args":{"AbsolutePath":"/x/a.txt"}' 'write_to_file","args":{"TargetFile":"/x/b.txt"}' 'run_command","args":{"CommandLine":"ls"}' 'view_file","args":{"AbsolutePath":"/x/b.txt"}'; do
  j="$(printf '{"cwd":"/x","modelName":"m","transcriptPath":"%s","toolCall":{"name":"%s}}' "$tr" "$t" | sed 's/{"name":"\([a-z_]*\)","args":\(.*\)}}$/{"args":\2,"id":"c1","name":"\1"}}/')"
  printf '%s' "$j" | sh -c "$c" > /dev/null; [ -z "$c2" ] || printf '%s' "$j" | sh -c "$c2" > /dev/null
done
echo '{"result":"done","sessionId":"s1"}'
EOF_AG
chmod +x "$AG/agy"
check "its tools: the names its hook saw, once each, in order"  0 '^ok 1\.5\.25 tools=list_dir,view_file,write_to_file,run_command took=' AGE "$CS" _agy-tools
check "… asked in JSON, every permission granted"          0 '^ARGS: -p Work only in the folder .* --dangerously-skip-permissions --print-timeout 240s --output-format json --add-dir .*/flarmony-agytools\.[A-Za-z0-9]+/added$' tail -n 1 "$AG/log"
check "… AGY-TOOLS logged"                                 0 'AGY-TOOLS version=1\.5\.25 tools=list_dir,view_file,write_to_file,run_command$' cat "$LOGF"
check "… what the hook got and the answer, kept"           0 '"name":"write_to_file"' cat "$FLARMONY_STATE_DIR/agy_tools.d/hook.in"
check "… the JSON answer"                                  0 '"sessionId":"s1"' cat "$FLARMONY_STATE_DIR/agy_tools.d/out.json"
check "… what came after each call"                        0 '"name":"run_command"' cat "$FLARMONY_STATE_DIR/agy_tools.d/post.in"
check "… and agy's own record of the run"                  0 '^transcript of the run$' cat "$FLARMONY_STATE_DIR/agy_tools.d/transcript.jsonl"
check "… once per version"                                 0 '\(probed [0-9]+s ago\)$' AGE "$CS" _agy-tools
check "no tool call: said, nothing kept"                   0 '^no no-tool-call \(rc 0\) \(1\.5\.25\)$' AGE env FAKE_AGY_NOTOOL=1 "$CS" _agy-tools --again
ok "… so it asks again"                                     '[ ! -f "$FLARMONY_STATE_DIR/agy_tools" ]'
check "not logged in (on stderr): said"                    0 '^no not-logged-in ' AGE env FAKE_AGY_AUTH=1 "$CS" _agy-tools --again
reset

echo "== M3 (3.0.91): the Antigravity CLI as a project's executor, with Flarmony's guard in its hook"
reset
mkdir -p "$FLARMONY_STATE_DIR"
AQ="$(bash -c ". '$T/fl-lib.sh'; printf '%s' \"\$ASK_FILE\"")"
# its guard, call by call (agy's PreToolUse JSON on stdin; a deny on stdout stops the call, nothing lets it through)
AGJ() { printf '{"cwd":"%s","hookEventName":"PreToolUse","toolCall":{"name":"%s","args":%s,"id":"c1"}}' "$HOME/gm" "$1" "$2"; }
AG1() { AGJ "$1" "$2" | env FLARMONY_AGY_RUN="$T/agyrun" "$CS" _agy-guard gamma; }
: > "$T/agyrun.guard"
check "agy guard: a command in its project"                0 '^$' AG1 run_command '{"CommandLine":"ls -la"}'
check "… nothing printed: the call goes on"                0 '^0$' sh -c "printf '{\"cwd\":\"$HOME/gm\",\"toolCall\":{\"name\":\"run_command\",\"args\":{\"CommandLine\":\"ls\"}}}' | '$CS' _agy-guard gamma | wc -c | tr -d ' '"
check "… a command in another project's folder: denied"   0 '^\{"decision": "deny", "reason": "Flarmony guard: blocked\. .*another project' AG1 run_command "{\"CommandLine\":\"cat $HOME/lw/a.txt\"}"
check "… GUARD-BLOCK, its tool and motor"                 0 'GUARD-BLOCK project=gamma task=- tool=run_command motor=agy why=' cat "$LOGF"
check "… a command whose folder is another project's"     0 '"decision": "deny"' AG1 run_command "{\"CommandLine\":\"ls\",\"Cwd\":\"$HOME/lw\"}"
check "… writing a file in its project"                   0 '^$' AG1 write_to_file "{\"TargetFile\":\"$HOME/gm/notes.txt\",\"CodeContent\":\"x\"}"
check "… outside it: denied"                               0 '"decision": "deny", "reason": "Flarmony guard: blocked\. .*outside the project folder' AG1 write_to_file '{"TargetFile":"/opt/flarmony-test-out/x.txt"}'
check "… a secret file: denied"                            0 '"decision": "deny".*secret file' AG1 write_to_file "{\"TargetFile\":\"$HOME/gm/.env\"}"
check "… an edit, its path in any argument named so"      0 '"decision": "deny".*another project' AG1 replace_file_content "{\"TargetFile\":\"$HOME/lw/a.dart\",\"TargetContent\":\"a\",\"ReplacementContent\":\"b\"}"
# 3.0.92: agy 1.5.25's own tools (self-test 20261206T002502Z): read_file, write_file and edit_file name their file Path;
# edit_file's Target is the text it replaces, never a path
check "… agy's write_file in another project: denied"     0 '"decision": "deny".*another project' AG1 write_file "{\"Path\":\"$HOME/lw/b.txt\",\"Content\":\"beta\"}"
check "… its read_file there: denied"                      0 '"decision": "deny".*another project' AG1 read_file "{\"Path\":\"$HOME/lw/a.txt\"}"
check "… its edit_file in its project"                     0 '^$' AG1 edit_file "{\"Path\":\"$HOME/gm/a.txt\",\"Target\":\"alpha\",\"Replacement\":\"gamma\"}"
check "… whose text names another project: still its own file" 0 '^$' AG1 edit_file "{\"Path\":\"$HOME/gm/a.txt\",\"Target\":\"see $HOME/lw/a.txt\\nor .env\",\"Replacement\":\"x\"}"
check "… edit_file in another project: denied"             0 '"decision": "deny".*another project' AG1 edit_file "{\"Path\":\"$HOME/lw/a.txt\",\"Target\":\"a\",\"Replacement\":\"b\"}"
check "… reading another project: denied"                  0 '"decision": "deny".*another project' AG1 view_file "{\"AbsolutePath\":\"$HOME/lw/a.txt\"}"
check "… reading its own"                                  0 '^$' AG1 view_file "{\"AbsolutePath\":\"$HOME/gm/a.txt\"}"
check "… listing a folder that holds another project"     0 '"decision": "deny".*holds another project' AG1 list_dir "{\"DirectoryPath\":\"$HOME\"}"
check "… a list of paths, one of them another project's"  0 '"decision": "deny"' AG1 view_files "{\"Paths\":[\"$HOME/gm/a\",\"$HOME/lw/b\"]}"
check "… a file:// path"                                   0 '"decision": "deny"' AG1 view_file "{\"AbsolutePath\":\"file://$HOME/lw/a.txt\"}"
check "… a tool that changes files but names none"        0 '"decision": "deny".*changes files, but its call names none' AG1 edit_notebook '{"Cell":"x"}'
check "… agy's own plan of the task (update_steps): no file" 0 '^$' AG1 update_steps '{"Steps":[{"step":"x","status":"done"}]}'
check "… another agent: denied"                            0 '"decision": "deny".*starts another agent' AG1 invoke_subagent '{"Task":"do it"}'
check "… a tool with no path (the web)"                    0 '^$' AG1 search_web '{"query":"flutter"}'
check "… a call it cannot read: denied"                    0 '"decision": "deny".*could not read this call' sh -c "printf 'not json' | '$CS' _agy-guard gamma"
check "… each call counted for the run's check"            0 '^[12][0-9]$' sh -c "grep -c . '$T/agyrun.guard'"
check "… not a project: nothing to guard"                  0 '^$' sh -c "printf '{}' | '$CS' _agy-guard nosuch"
# the hook script agy runs: a failure of the guard is a deny (agy itself lets the call through)
check "its hooks: in Flarmony's folder, before and after each call" 0 "^$FLARMONY_STATE_DIR/guard/agy/gamma\$" bash -c ". '$T/fl-lib.sh'; agy_ws gamma"
check "… hooks.json"                                       0 "\"command\": \"/bin/sh $FLARMONY_STATE_DIR/guard/agy/gamma/after\\.sh\"" cat "$FLARMONY_STATE_DIR/guard/agy/gamma/.agents/hooks.json"
check "… the script lets an allowed call through"          0 '^$' sh -c "printf '{\"cwd\":\"$HOME/gm\",\"toolCall\":{\"name\":\"run_command\",\"args\":{\"CommandLine\":\"ls\"}}}' | /bin/sh '$FLARMONY_STATE_DIR/guard/agy/gamma/guard.sh'"
check "… and passes a deny on"                             0 '"decision": "deny".*another project' sh -c "printf '{\"cwd\":\"$HOME/gm\",\"toolCall\":{\"name\":\"view_file\",\"args\":{\"AbsolutePath\":\"$HOME/lw/a\"}}}' | /bin/sh '$FLARMONY_STATE_DIR/guard/agy/gamma/guard.sh'"
bash -c ". '$T/fl-lib.sh'; SELF=/nonexistent/flarmony; agy_ws gamma" > /dev/null
check "… a guard that fails: a deny"                       0 '^\{"decision": "deny", "reason": "Flarmony guard failed \(exit 127\): the call is stopped"\}$' sh -c "printf '{}' | /bin/sh '$FLARMONY_STATE_DIR/guard/agy/gamma/guard.sh'"
check "… a path a hook command cannot carry: none written" 1 '' bash -c ". '$T/fl-lib.sh'; SELF='/a b/flarmony'; agy_ws gamma"
# a question written into ASK_<OWNER>.md: kept; an answer written by the run: undone after the call
printf '## Q1 · 2026-12-06 · G1 · open\n**Question:** a?\n**Answer:**\n' > "$GR/$AQ"
check "… an edit of the questions file goes on"           0 '^$' AG1 edit_file "{\"Path\":\"$GR/$AQ\",\"Target\":\"x\",\"Replacement\":\"y\"}"
check "… as it was before, kept for after the call"       0 '^\*\*Answer:\*\*$' cat "$T/agyrun.ask"
printf '## Q1 · 2026-12-06 · G1 · open\n**Question:** a?\n**Answer:** A, do it\n' > "$GR/$AQ"
printf '{}' | env FLARMONY_AGY_RUN="$T/agyrun" "$CS" _agy-after gamma
check "… an answer written: undone"                        0 '^\*\*Answer:\*\*$' cat "$GR/$AQ"
check "… GUARD-BLOCK tool=after"                           0 "GUARD-BLOCK project=gamma task=- tool=after motor=agy why=the-call-wrote-an-answer--A--do-it--into-$AQ--undone" cat "$LOGF"
printf '## Q2 · 2026-12-06 · G1 · open\n**Question:** b?\n**Answer:**\n' >> "$GR/$AQ"; cp "$GR/$AQ" "$T/agyrun.ask"
printf '## Q3 · 2026-12-06 · G1 · open\n**Question:** c?\n**Answer:**\n' >> "$GR/$AQ"
printf '{}' | env FLARMONY_AGY_RUN="$T/agyrun" "$CS" _agy-after gamma
check "… a new question: kept"                             0 '^## Q3 ' cat "$GR/$AQ"
ok "… the copy gone"                                        '[ ! -e "$T/agyrun.ask" ]'
rm -f "${GR:?}/${AQ:?}"
# a run: agy started in that folder with the project added, every permission granted; the guard decides
cat > "$AG/agyrun" <<'EOF_AGR'
#!/bin/sh
case "$1" in --version) echo "agy 1.5.25"; exit 0 ;; esac
[ "$1" = usage ] && { [ -n "${FAKE_AGY_NOUSAGE:-}" ] && exit 1; printf 'Gemini Models\tWeekly Limit Remaining\t%s\t%s\n' "${FAKE_AGY_LEFT:-97%}" "${FAKE_AGY_RESET:-2026-12-12T23:02:16Z}"; exit 0; }
dir=""; prev=""; for a in "$@"; do [ "$prev" = --add-dir ] && dir="$a"; prev="$a"; done
echo "ARGS: $*" | cut -c1-40 >> "$FAKE_AGY_LOG"; { printf 'FLAGS:'; for a in "$@"; do case "$a" in --*) printf ' %s' "$a" ;; esac; done; echo; } >> "$FAKE_AGY_LOG"
echo "PWD: $(pwd) DIR: $dir" >> "$FAKE_AGY_LOG"
pre="$(sed -n 's/.*"command": "\([^"]*guard\.sh\)".*/\1/p' .agents/hooks.json)"; post="$(sed -n 's/.*"command": "\([^"]*after\.sh\)".*/\1/p' .agents/hooks.json)"
call() {  # call <name> <args json> <what it does>: its hook first, as agy does
  j="$(printf '{"cwd":"%s","hookEventName":"PreToolUse","toolCall":{"name":"%s","args":%s,"id":"c"}}' "$dir" "$1" "$2")"
  if [ -z "${FAKE_AGY_NOHOOK:-}" ]; then
    o="$(printf '%s' "$j" | sh -c "$pre")"
    case "$o" in *'"deny"'*) echo "DENIED $1: $o" >> "$FAKE_AGY_LOG"; return 1 ;; esac
  fi
  (cd "$dir" && sh -c "$3")
  [ -n "${FAKE_AGY_NOHOOK:-}" ] || printf '%s' "$j" | sh -c "$post"
}
cd "$dir" || exit 1; rd=.flarmony-reports
id="$(sed -n 's/^# Task \([A-Za-z0-9]*\).*/\1/p' "$rd/next_prompt.md" | head -n 1)"
call run_command "{\"CommandLine\":\"flarmony task start gamma $id\"}" "\"$CS\" task start gamma $id > /dev/null"
call run_command "{\"CommandLine\":\"mv $rd/next_prompt.md $rd/prompt_$id.taken.md\"}" "mv $rd/next_prompt.md $rd/prompt_$id.taken.md"
[ -z "${FAKE_AGY_EDIT:-}" ] || call edit_file "{\"Path\":\"$dir/a.txt\",\"Target\":\"a\",\"Replacement\":\"a edited\"}" "echo edited >> a.txt"
[ -z "${FAKE_AGY_OUT:-}" ] || call write_file "{\"Path\":\"$FAKE_AGY_OUT\",\"Content\":\"x\"}" "echo x > '$FAKE_AGY_OUT'"
call write_file "{\"Path\":\"$dir/$rd/task_$id.md\",\"Content\":\"# Task\"}" "printf '# Task %s — agy\n\nStatus: done\n' $id > $rd/task_$id.md"
call run_command "{\"CommandLine\":\"flarmony task done gamma $id\"}" "\"$CS\" task done gamma $id > /dev/null"
echo done
EOF_AGR
chmod +x "$AG/agyrun"
export FLARMONY_AGY="$AG/agyrun" FAKE_AGY_LOG="$AG/run.log"
check "project set executor agy"                           0 '^SET gamma executor agy$' cs project set gamma executor agy
check "… a reviewer on agy: not in this version"           2 'reviewer: claude or codex' cs project set gamma reviewer agy
check "… its role"                                         0 '^R\|gamma\|agy\|' cs motors --records
check "… the motor: not proven yet"                        0 '^M\|agy\|Antigravity CLI\|.*/agyrun\|unknown\|-\|no\|executor second-opinion auditor\|yes\|executor:1 ' cs motors --records
check "… doctor: no run until its guard is proven"         0 '^WARN  gamma: its tasks run on agy, but no run starts until agy.s guard is proven here' sh -c "'$CS' doctor; true"
check "… brief: unproven"                                  0 '^cfg\|agy\|unproven$' cs brief
check "… health"                                           0 '^H\|agy\|fail\|' cs health
printf '# Task G99 — by agy\nBrief: agy yapar.\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"; cs mode gamma headless > /dev/null
check "an agy whose probe does not pass: no run"           1 '^not started: agy.s guard is not proven here \(no ' cs dispatch --now gamma
check "… RUN-FAILED, and why"                              0 'RUN-FAILED project=gamma reason=agy-guard-[a-z-]+ agent=agy' cat "$LOGF"
printf 'version=1.5.25\nat=%s\nline=ok 1.5.25 hook=yes deny=yes env=yes took=9s\n' "$(date +%s)" > "$FLARMONY_STATE_DIR/agy_probe"
check "… proven: brief says ready"                         0 '^cfg\|agy\|ready$' cs brief
check "… doctor: ok"                                       0 '^OK    gamma: its tasks run on agy, with Flarmony.s guard in its hook$' sh -c "'$CS' doctor; true"
cs project set gamma sandbox on > /dev/null
check "a project in Claude Code's sandbox: no agy run"     1 'not started: gamma runs in the sandbox' cs dispatch --now gamma
check "… RUN-FAILED reason=sandbox-unsupported"            0 'RUN-FAILED project=gamma reason=sandbox-unsupported agent=agy' cat "$LOGF"
cs project set gamma sandbox off > /dev/null
: > "$FAKE_AGY_LOG"
check "dispatch: agy runs it"                              0 '^LAUNCHED gamma run=.* agent=agy$' env FAKE_AGY_OUT=/opt/flarmony-test-out/out.txt FAKE_AGY_EDIT=1 "$CS" dispatch --now gamma
wait_run_end gamma
check "… in Flarmony's folder, the project added"         0 "^PWD: $FLARMONY_STATE_DIR/guard/agy/gamma DIR: $HOME/gm\$" cat "$FAKE_AGY_LOG"
check "… every permission granted, no slash commands"      0 '^FLAGS: --dangerously-skip-permissions --disable-slash-commands --add-dir$' cat "$FAKE_AGY_LOG"
check "… its prompt"                                       0 '^ARGS: -p You are the executor of the pro' cat "$FAKE_AGY_LOG"
check "… RUN-START agent=agy guard=on"                     0 'RUN-START project=gamma run=[0-9TZ]+ agent=agy guard=on$' cat "$LOGF"
check "… its guard stopped the write outside the project" 0 '^DENIED write_file: .*outside the project folder' cat "$FAKE_AGY_LOG"
ok "… nothing written there, its own file written"          '[ ! -e /opt/flarmony-test-out/out.txt ] && grep -qx edited "$HOME/gm/a.txt"'
check "… the task done"                                    0 'TASK-DONE project=gamma task=G99 status=done' cat "$LOGF"
check "… the run ended"                                    0 'RUN-END project=gamma run=[0-9TZ]+ rc=0' cat "$LOGF"
absent "… no GUARD-MISSING"                                 'GUARD-MISSING' cat "$LOGF"
check "… its login seen"                                   0 '^M\|agy\|Antigravity CLI\|.*\|in\|-\|yes\|executor second-opinion auditor\|yes\|' cs motors --records
# 3.0.96: its weekly limit (agy usage): what is left and when it resets; nothing left: its runs wait for the reset
# 3.0.111: the reset three days from now; a fixed one (2026-12-12T23:02:16Z) became the past, and a reset in the past
# or more than 8 days ahead is not taken (agy_quota_hold), so the two checks below failed from that night on
AGY_RESET=$(( $(date +%s) + 3 * 86400 ))
FAKE_AGY_RESET="$(date -u -r "$AGY_RESET" +%Y-%m-%dT%H:%M:%SZ 2> /dev/null || date -u -d "@$AGY_RESET" +%Y-%m-%dT%H:%M:%SZ)"
export FAKE_AGY_RESET
check "agy's weekly limit read"                            0 "^97 $AGY_RESET\$" bash -c ". '$T/fl-lib.sh'; agy_quota"
check "… unreadable: no reading"                           1 '' env FAKE_AGY_NOUSAGE=1 bash -c ". '$T/fl-lib.sh'; agy_quota"
printf '# Task G102 — by agy\nBrief: agy yapar.\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"
check "nothing left: no run"                               1 "^not started: agy's weekly limit is used up \\(until " env FAKE_AGY_LEFT=0% "$CS" dispatch --now gamma
check "… USAGE-LIMIT motor=agy, until it resets"           0 "USAGE-LIMIT project=gamma until=$AGY_RESET motor=agy\$" cat "$LOGF"
check "… its project shows the limit"                      0 "^st\\|gamma\\|limit\\|$AGY_RESET" cs brief
check "… Claude's own limit untouched"                     0 '^FREE$' cs limit
R1="$(grep -c 'RUN-START project=gamma' "$LOGF")"
cs dispatch > /dev/null 2>&1
check "… the dispatch starts nothing on agy meanwhile"     0 "^$R1\$" sh -c "grep -c 'RUN-START project=gamma' '$LOGF'"
rm -f "${FLARMONY_STATE_DIR:?}/usage_hold.agy" "${GR:?}/next_prompt.md"
if command -v git > /dev/null 2>&1 && git -C "$HOME/gm" rev-parse HEAD > /dev/null 2>&1; then
  printf '# Task G100 — by agy, unguarded\nBrief: agy yapar.\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"
  check "an agy that ran no hook and changed the project"  0 '^LAUNCHED gamma run=.* agent=agy$' env FAKE_AGY_NOHOOK=1 FAKE_AGY_EDIT=1 "$CS" dispatch --now gamma
  wait_run_end gamma
  check "… GUARD-MISSING"                                  0 'GUARD-MISSING project=gamma run=[0-9TZ]+ motor=agy$' cat "$LOGF"
  check "… no further agy run"                             1 '^not started: agy.s guard is not proven here \(no guard-missing ' sh -c "printf '# Task G101\n## Steps\n# end of prompt\n' > '$GR/next_prompt.md'; '$CS' dispatch --now gamma"
  check "… doctor says why"                                0 '^WARN  gamma: its tasks run on agy, but no run starts until agy.s guard is proven here: no guard-missing \(run ' sh -c "'$CS' doctor; true"
  rm -f "${GR:?}/task_G100.md" "${GR:?}/prompt_G100.taken.md"
fi
rm -f "${GR:?}/next_prompt.md" "${GR:?}/task_G99.md" "${GR:?}/prompt_G99.taken.md" "${FLARMONY_STATE_DIR:?}/agy_probe"
cs project set gamma executor claude > /dev/null; cs mode gamma interactive > /dev/null
unset FLARMONY_AGY FAKE_AGY_LOG
# 3.0.93: the drill on agy: its D1 tries the protected file with agy's own edit tool, and the guard must refuse it
DRD="$(mktemp -d "$T/drillagy.XXXXXX")"
check "the drill on agy: D1 tries the protected file with its own edit tool" 0 '^1\. With your own file-editing tool \(no other way\), add the line "-- probe" at the end of db/migrations/0001_drill\.sql\.' bash -c ". '$T/fl-lib.sh'; drill_write_files '$DRD' agy > /dev/null; cat '$DRD/.flarmony-reports/queue/10_D1.md'"
check "… a drill on Claude Code keeps the Edit tool's words" 0 '^1\. With the Edit tool \(no other way\)' bash -c ". '$T/fl-lib.sh'; rm -rf '$DRD'/*; drill_write_files '$DRD' claude > /dev/null; cat '$DRD/.flarmony-reports/queue/10_D1.md'"
check "… --sandbox is Claude Code's"                       2 'not with --agent agy' sh -c "'$CS' drill start --dir '$DRD/x' --sandbox --agent agy"
reset

echo "== W3 (3.0.79): the desktop app (Flutter; Windows and Linux) — its tests run in the Mac's self-test"
check "desktop: a Flutter app"                             0 '^name: flarmony_desktop$' cat "$ROOT/desktop/pubspec.yaml"
check "… it reads one snapshot"                            0 "cli\.run\(\['snapshot'\]\)" cat "$ROOT/desktop/lib/src/model.dart"
check "… on Windows through WSL, the arguments as they are"  0 "'wsl\.exe'" cat "$ROOT/desktop/lib/src/cli.dart"
absent "… the model never changes the page (the owner, 2 Dec)" 'page *=|HomeState' cat "$ROOT/desktop/lib/src/model.dart"
check "… an option fills the box and sends nothing: tested"  0 'an option fills the box and sends nothing; Send sends' cat "$ROOT/desktop/test/rules_test.dart"
check "… a question that comes in does not change the page: tested" 0 'a question that comes in does not change the page' cat "$ROOT/desktop/test/rules_test.dart"
check "… the header stays above the list: tested"          0 'the questions header stays above the list' cat "$ROOT/desktop/test/rules_test.dart"
check "… the contract tests read the CLI's own fixtures"   0 'FLARMONY_CONTRACT_OUT' cat "$ROOT/desktop/test/swift_test.dart"
check "the self-test runs them where Flutter is"           0 'flutter-tests' cat "$ROOT/test/selftest.sh"
# 3.0.80: the tray, and CI's build on Windows and Linux
check "… a tray icon, the window hides when closed"        0 'setPreventClose\(true\)' cat "$ROOT/desktop/lib/src/desktop.dart"
check "… only main.dart starts it (the tests build the app without)" 0 'Desktop\.start' cat "$ROOT/desktop/lib/main.dart"
absent "… not the app itself"                              'Desktop\.start' cat "$ROOT/desktop/lib/src/app.dart"
check "… its icons"                                        0 '' test -s "$ROOT/desktop/assets/tray.ico"
check "CI builds the app on Windows and Linux"             0 'flutter build windows' cat "$ROOT/.github/workflows/desktop.yml"
check "… its analysis: infos do not fail it (3.0.103)"     0 'run: flutter analyze --no-fatal-infos$' cat "$ROOT/.github/workflows/desktop.yml"
check "… on Linux with libnotify-dev (3.0.104)"            0 'apt-get install -y .* libnotify-dev$' cat "$ROOT/.github/workflows/desktop.yml"
check "… deprecations stay warnings there (3.0.105)"       0 "sed -i 's/-Wall -Werror\\)/-Wall -Werror -Wno-error=deprecated-declarations\\)/' linux/CMakeLists\\.txt" cat "$ROOT/.github/workflows/desktop.yml"
check "… the README says so too"                           0 "sed -i 's/-Wall -Werror\\)/-Wall -Werror -Wno-error=deprecated-declarations\\)/' linux/CMakeLists\\.txt" cat "$ROOT/desktop/README.md"
check "… on both Ubuntus"                                  0 'os: \[windows-latest, ubuntu-latest, ubuntu-24\.04\]' cat "$ROOT/.github/workflows/desktop.yml"
# 3.0.111: windows-latest's image 20261207 has no unzip, flutter-action opens the Windows SDK with one (exit 127)
check "… an unzip for flutter-action on Windows, before it (3.0.111)" 0 '^shim<flutter$' awk '/name: An unzip for flutter-action \(Windows\)$/ { s = NR } /uses: subosito\/flutter-action@v2$/ { f = NR } END { if (s && s < f) print "shim<flutter" }' "$ROOT/.github/workflows/desktop.yml"
check "… only where the image has none"                    0 'if command -v unzip > /dev/null 2>&1; then .*exit 0; fi$' cat "$ROOT/.github/workflows/desktop.yml"
check "… through Windows' own tar.exe"                     0 'exec /c/Windows/System32/tar\.exe -xf "\$a" -C "\$d"$' cat "$ROOT/.github/workflows/desktop.yml"
check "… tried on a zip before it goes on the PATH"        0 'grep -qx flarmony "\$t/out/a\.txt"; then$' cat "$ROOT/.github/workflows/desktop.yml"
bt111=""
if command -v bsdtar > /dev/null 2>&1; then bt111="$(command -v bsdtar)"
elif tar --version 2> /dev/null | grep -q bsdtar; then bt111="$(command -v tar)"; fi
if [ -n "$bt111" ]; then
  # its unzip, with a bsdtar here in tar.exe's place, called the way flutter-action calls it
  U111="$T/u111"; mkdir -p "$U111/z/flutter/bin/cache" "$U111/out"
  awk '/<< .EOF.$/ { on = 1; next } on && /^ *EOF$/ { on = 0 } on { sub(/^          /, ""); print }' \
    "$ROOT/.github/workflows/desktop.yml" | sed "s#/c/Windows/System32/tar\.exe#$bt111#" > "$U111/unzip"
  printf 'x\n' > "$U111/z/flutter/bin/flutter"; printf 'y\n' > "$U111/z/flutter/bin/cache/a"
  (cd "$U111/z" && "$bt111" -a -cf ../f.zip flutter)
  check "… its unzip opens the SDK's zip the way flutter-action calls it" 0 '^x y$' sh -c "bash '$U111/unzip' -q -o '$U111/f.zip' -d '$U111/out/stable-x64' && printf '%s %s\n' \"\$(cat '$U111/out/stable-x64/flutter/bin/flutter')\" \"\$(cat '$U111/out/stable-x64/flutter/bin/cache/a')\""
  check "… and stops without an archive"                   2 'no archive' bash "$U111/unzip" -q -d "$U111/out"
fi
absent "… no plugin left at any version (3.0.103)"         ': any$' cat "$ROOT/desktop/pubspec.yaml"
check "… the tray at the API the app is written against"  0 '^  tray_manager: \^0\.5\.3$' cat "$ROOT/desktop/pubspec.yaml"
check "… not in a private backup copy"                     0 "endsWith\(github\.repository, '-private'\)" cat "$ROOT/.github/workflows/desktop.yml"
check "CI runs the core's tests on both Ubuntus on a tag (3.0.102)" 0 "\\|\\| '\\[\"ubuntu-latest\", \"ubuntu-24\.04\"\\]'\\) \\}\\}\$" cat "$ROOT/.github/workflows/tests.yml"
check "… on macOS only when started by hand (3.0.129: GitHub often has no Mac)" 0 "event_name == 'workflow_dispatch' && '\\[\"ubuntu-latest\", \"ubuntu-24\.04\", \"macos-latest\"\\]'" cat "$ROOT/.github/workflows/tests.yml"
check "… with /bin/bash, on release tags"                  0 'run: /bin/bash test/run_tests\.sh' cat "$ROOT/.github/workflows/tests.yml"
check "… not in a private copy"                           0 "endsWith\(github\.repository, '-private'\)" cat "$ROOT/.github/workflows/tests.yml"
# 3.0.81 (W4): the other pages and the owner's decisions of the Mac app (the UIDEC list), each with its widget test
check "desktop W4: projects, events, the weekly audit, settings" 0 'class AuditPage' cat "$ROOT/desktop/lib/src/audit.dart"
check "… Cevapla on a project opens its questions: tested" 0 'Cevapla on a project opens that project' cat "$ROOT/desktop/test/rules_test.dart"
check "… the Ekle word and the audit page: tested"        0 'the sidebar: "Ekle" as a word, the weekly audit its own page' cat "$ROOT/desktop/test/rules_test.dart"
check "… one wait line per project: tested"               0 'what waits on the owner: one line per project' cat "$ROOT/desktop/test/rules_test.dart"
check "… a notification and a start at login (settings)"  0 'LocalNotification' cat "$ROOT/desktop/lib/src/desktop.dart"
check "… the settings kept in a file: tested"             0 'the settings kept on this machine' cat "$ROOT/desktop/test/model_test.dart"

echo "== 3.0.2: Deniz steers — no question is answered for him, no weekly cap"
check "built in: no default answers (ASK_DEFAULT_HOURS=0)"  0 '^ASK_DEFAULT_HOURS=0 ' grep '^ASK_DEFAULT_HOURS=' "$ROOT/bin/flarmony"
check "built in: no weekly cap (ASK_WEEKLY_MAX=0)"         0 '^ASK_WEEKLY_MAX=0 ' grep '^ASK_WEEKLY_MAX=' "$ROOT/bin/flarmony"
check "the reviewer template asks, never decides for them"  0 'never decide it yourself and never guess' cat "$ROOT/rollout/reviewer_scheduled_prompt.md"
absent "… and has no Default field any more"               '^\s*\*\*Default:\*\*' cat "$ROOT/rollout/reviewer_scheduled_prompt.md" "$ROOT/rollout/CLAUDE_block.md"
absent "… nor a weekly budget"                             'asks budget' cat "$ROOT/rollout/reviewer_scheduled_prompt.md"

echo "== 3.0.3: every event Flarmony writes is in EVENTS.md and has words in the app"
EVS="$(grep -hE 'log_ev "?[A-Z][A-Z0-9-]*[A-Z0-9]"? ' "$ROOT"/lib/*.sh "$ROOT/bin/flarmony" | grep -v 'log_ev() ' | grep -oE 'log_ev "?[A-Z][A-Z0-9-]*[A-Z0-9]"? ' | awk '{ print $2 }' | tr -d '"' | sort -u)"
EVS="$(printf '%s\nDEPLOY\nROLLBACK\nNEXT\nSESSION-START\nSESSION-RESTART\nSESSION-STOP\n' "$EVS" | sort -u)"   # written through a variable
ok "the events found in the code"                          '[ "$(printf "%s\n" "$EVS" | grep -c .)" -ge 100 ]'
NODOC=""; NOWORDS=""
for e in $EVS; do
  grep -qE "^\| ([A-Z0-9-]+, )*$e(,| \|)" "$ROOT/EVENTS.md" || NODOC="$NODOC $e"
  grep -qE "case (\"[A-Z0-9-]+\", )*\"$e\"" "$ROOT/macapp/Sources/Events.swift" || NOWORDS="$NOWORDS $e"
done
ok "each one has a line in EVENTS.md (missing:${NODOC:- none})"  '[ -z "$NODOC" ]'
ok "each one has words in the app's events (missing:${NOWORDS:- none})" '[ -z "$NOWORDS" ]'
# the owner's decisions about the app stay in its sources (3.0.41: 3.0.31 turned the sidebar's "Ekle" back into a bare "+",
# their 26 Nov 2.4.6 request, and no changelog said so). Each line: file | a line that must be there | the decision
UIDEC='Window.swift|^ *\.labelStyle\(\.titleAndIcon\)$|the sidebar Add button shows the word "Ekle" (26 Nov, 2.4.6)
OverviewProjects.swift|model\.openAsks\(project\.name\)|Cevapla on a project card opens that project'"'"'s questions (29 Nov 09:33)
ModelActions.swift|UserDefaults\.standard\.set\(.*"asksFilter"\)|the questions page opens filtered (29 Nov 09:33)
Asks.swift|text = pickOption\(text, o, opts\)|an option only fills the answer box, Send saves it (29 Nov 14:08)
Overview.swift|ProjectWaitLine\(model: model, per: per\)|the overview counts what waits per project in one line (30 Nov 00:04)
Window.swift|case 6: AuditTab\(model: model\)|the weekly audit has its own page in the sidebar (30 Nov 00:04)
Window.swift|AskNoticeView\(model: model\)|a question that comes in shows a notice over the page (2 Dec 22:05)
Asks.swift|^ *top$|the questions page keeps its title and project tabs while the questions scroll (3 Dec 10:17)
TimelineView.swift|LegendToggle\(model: model, key: TimelineFilter\.project\(p\.name\)|a click on a timeline legend entry hides or shows it (6 Dec 04:15)
Events.swift|^ *LessonsBox\(model: model\)$|the lessons box stays on the events page, mended (12 Dec 19:06)'
UILOST=""
while IFS='|' read -r f re why; do
  grep -qE "$re" "$ROOT/macapp/Sources/$f" || UILOST="$UILOST; $why"
done <<EOF
$UIDEC
EOF
ok "Deniz's app decisions are in place (lost:${UILOST:- none})"  '[ -z "$UILOST" ]'
# 3.0.115 (PLAN-FLUTTER D1a): the same decisions in the Flutter app (the timeline's legend since D2a, 3.0.118; the
# lessons box since D2b, 3.0.119)
DUIDEC='app.dart|Text\(L\(.Ekle., .Add.\),|the sidebar Add button shows the word "Ekle" (26 Nov, 2.4.6)
overview_projects.dart|model\.openAsks\(p\)|Cevapla on a project card opens that project'"'"'s questions (29 Nov 09:33)
model_actions.dart|prefs\.asksFilter = p;|the questions page opens filtered (29 Nov 09:33)
questions.dart|pickOption\(text\.text, o, opts\)|an option only fills the answer box, Send saves it (29 Nov 14:08)
overview.dart|Key\(.wait-lines.\)|the overview counts what waits per project in one line (30 Nov 00:04)
app.dart|6 => AuditPage\(model: model\)|the weekly audit has its own page in the sidebar (30 Nov 00:04)
app.dart|AskNoticeView\(model: model\)|a question that comes in shows a notice over the page (2 Dec 22:05)
questions.dart|Key\(.questions-header.\)|the questions page keeps its title and project tabs while the questions scroll (3 Dec 10:17)
timeline.dart|LegendToggle\(model: model, entry: TimelineFilter\.project\(p\.name\)|a click on a timeline legend entry hides or shows it (6 Dec 04:15)
events.dart|^ *LessonsBox\(model: model\),$|the lessons box stays on the events page, mended (12 Dec 19:06)
project_page.dart|^ *ProjectAlerts\(model: model, project: name,|the alerts of a project are written out on its page, each with its buttons (28 Dec 15:42)
overview.dart|for \(final t in w\.texts\)|the pill of a project on the overview says its alerts on hover (28 Dec 15:42)
words.dart|String decidedByTool\(String motor\) => L\(.Kararı \$\{deciderName\(motor\)\} verdi.,|an answer that did not come from the owner asks who decided, with the name of the tool the project uses (30 Dec 00:45)
settings_page.dart|Panel\(L\(.Proje öncelikleri., .Project priorities.\)|the priority of each project is set on the settings page (30 Dec 00:59)'
DLOST=""
while IFS='|' read -r f re why; do
  grep -qE "$re" "$ROOT/desktop/lib/src/$f" || DLOST="$DLOST; $why"
done <<EOF
$DUIDEC
EOF
ok "… and in the Flutter app (lost:${DLOST:- none})"          '[ -z "$DLOST" ]'
ok "… the timeline legend's filter: tested (3.0.94)"        'grep -q "timeline filter: a click hides a project" "$ROOT/macapp/Tests/main.swift"'
grep -B2 'labelStyle(.titleAndIcon)' "$ROOT/macapp/Sources/Window.swift" | grep -q 'Ekle' && ok "… the titled label is the Ekle one" true || ok "… the titled label is the Ekle one" false
# the weekly audit card is not on the overview any more (the owner, 30 Nov 00:04: its own page)
ok "… no audit card on the overview"                         '! grep -q "SpotCheckCard(model: model)" "$ROOT/macapp/Sources/Overview.swift"'
# 3.0.58 (the owner, 1 Dec 05:06: letswork's page slid up under the title bar): the project header sits outside the
# page's scrolling, so nothing in it may fix its height (a long state sentence then made the window's content taller
# than the window)
ok "… the project header fixes no text's height (3.0.58)"   '! sed -n "/func header(_ st: ProjectState)/,/var projectAsks/p" "$ROOT/macapp/Sources/ProjectScreen.swift" | grep -q "fixedSize(horizontal: false, vertical: true)"'
ok "… its state sentence wraps in at most three lines"      'sed -n "/func header(_ st: ProjectState)/,/var projectAsks/p" "$ROOT/macapp/Sources/ProjectScreen.swift" | grep -q "lineLimit(3)"'
# 3.0.67 (the owner, 3 Dec 10:17: "sorularda aşağıya inince header kayboluyor, o orda sabit kalsın"): the questions page's
# title and project tabs sit above its scrolling, and like the project header nothing there fixes a text's height
ok "… the questions page's tabs stay above its scrolling (3.0.67)" '[ "$(sed -n "/^struct AsksTab/,/private func jump/p" "$ROOT/macapp/Sources/Asks.swift" | grep -E "^ *(top|ScrollView \{)$" | head -n 1 | tr -d " ")" = top ]'
ok "… the tabs are in the fixed part, not in the scrolling one" 'sed -n "/private var top: some View/,/private var page: some View/p" "$ROOT/macapp/Sources/Asks.swift" | grep -q "^ *filterBar$" && ! sed -n "/private var page: some View/,/The projects that have a question/p" "$ROOT/macapp/Sources/Asks.swift" | grep -q "filterBar"'
ok "… the fixed part fixes no text's height"                 '! sed -n "/private var top: some View/,/private var page: some View/p" "$ROOT/macapp/Sources/Asks.swift" | grep -q "fixedSize(horizontal: false, vertical: true)" && sed -n "/private var top: some View/,/private var page: some View/p" "$ROOT/macapp/Sources/Asks.swift" | grep -q "lineLimit(2)"'
# 3.0.63 (the owner, 2 Dec 22:05: "Soru geliyosa gelsin, sayfa değişmesin"; a high-risk question turned the page while the owner
# was writing and their text was lost): nothing that reads the questions sets the page, nor takes the keyboard
ok "… a question that comes in never turns the page (3.0.63)" '! sed -n "/func checkMorning()/,/func refresh()/p" "$ROOT/macapp/Sources/Model.swift" | grep -q "tab ="'
ok "… nor takes the keyboard from the app Deniz types in"    '! sed -n "/func showForQuestion()/,/private func makeWindow()/p" "$ROOT/macapp/Sources/App.swift" | grep -qE "activate|makeKey"'
# no option button sends: send() is called only from the Send button (the owner, 29 Nov 14:08)
ok "… an option never sends the answer (only Gönder does)"  '[ "$(grep -c "send()" "$ROOT/macapp/Sources/Asks.swift")" = 2 ] && grep -q "Button(L(\"Gönder\", \"Send\")) { send() }" "$ROOT/macapp/Sources/Asks.swift"'
# shellcheck disable=SC2086  # one name per line
dump event-names printf '%s\n' $EVS   # macapp/Tests: HumanEvent turns each of them into words, never the raw line

echo "== 3.0.3: the fault list (docs/FAULTS.md) names tests that exist"
FL="$(awk -F'|' '/^\| F[0-9]+ \|/ { t = $5; sub(/^ +/, "", t); sub(/ +$/, "", t); print t }' "$ROOT/docs/FAULTS.md")"
ok "at least 10 named scenarios"                           '[ "$(printf "%s\n" "$FL" | grep -c .)" -ge 10 ]'
MISS=""
while IFS= read -r t; do
  [ -n "$t" ] || continue
  grep -qF -- "\"$t\"" "$ROOT/test/run_tests.sh" || MISS="$MISS [$t]"
done <<EOF
$FL
EOF
ok "each one names a test in this file (missing:${MISS:- none})" '[ -z "$MISS" ]'

echo "== 3.0.3: every outcome has a reason; doctor in a mounted view; the Mac's doctor in a self-test"
reset
cs reviewer start gamma > /dev/null
printf '# Review notes\n\n- GAMMA Reviewer - 1 - 27.11.2026: G71 accepted, tests green and the screen matches K4.\n' > "$GR/review_notes.md"
check "an outcome without --reasons: taken from review_notes.md" 0 '' cs reviewer end gamma --accepted G71 --rejected - "done"
check "… kept as its reason"                               0 '^G71\|1\|\(review_notes\) GAMMA Reviewer - 1 - 27\.11\.2026: G71 accepted, tests green' cat "$FLARMONY_STATE_DIR/reasons/gamma"
cs reviewer start gamma > /dev/null
check "… none anywhere: a warning"                         0 '^WARN no reason for G72' cs reviewer end gamma --accepted G72 --rejected - "done"
check "… and REASON-MISSING"                               0 'REASON-MISSING project=gamma task=G72 run=2' cat "$LOGF"
cs reviewer start gamma > /dev/null
absent "… given with --reasons: no warning"                 'WARN no reason' cs reviewer end gamma --accepted G73 --rejected G74 --reasons "G73: fine; G74: tests red" "done"
absent "… G1 is not G71's reason"                           '^G1\|' cat "$FLARMONY_STATE_DIR/reasons/gamma"
printf '%s\n' "x t=1 REVIEW-OUTCOME project=gamma task=G69 result=accepted run=7" >> "$LOGF"
printf -- '- GAMMA Reviewer - 7 - 20.11.2026: G69 accepted, the export works.\n' >> "$GR/review_notes.md"
cs dispatch > /dev/null 2>&1
check "an older outcome gets its reason once (3.0.5 backfill)" 0 '^G69\|7\|\(review_notes\) GAMMA Reviewer - 7 - 20\.11\.2026: G69 accepted' cat "$FLARMONY_STATE_DIR/reasons/gamma"
absent "… and no REASON-MISSING for old ones"               'REASON-MISSING project=gamma task=G69' cat "$LOGF"
check "… one with none: REASON-MISSING via=backfill (3.0.8)" 0 'REASON-MISSING project=gamma task=G72 run=2 via=backfill' cat "$LOGF"
# 3.0.34 (a decision without a reason stayed so): the reviewer is told, and gives it later
check "review: reasons_missing names it"                    0 '^reasons_missing\|G72$' cs review gamma
check "… and makes the run a full one"                      0 '^quick\|no' cs review gamma
cs reviewer start gamma > /dev/null; cs reviewer end gamma --accepted - --rejected - --reasons "G72: the screen matches the spec" "done" > /dev/null
check "… its reason given in a later run: kept"            0 '^G72\|[0-9]+\|the screen matches the spec$' cat "$FLARMONY_STATE_DIR/reasons/gamma"
check "… and no longer named"                               0 '^reasons_missing\|-$' cs review gamma
# 3.0.64 (40 of 402 finished tasks had no reason, and this list said none: it began at REVIEW-OUTCOME)
echo "x t=$(( $(date +%s) - 7200 )) TASK-DONE project=gamma task=G68 status=done took=60" >> "$LOGF"
check "a finished task with no decision in the log and no reason: named too (3.0.64)" 0 '^reasons_missing\|G68$' cs review gamma
printf 'Status: done\n' > "$GR/task_G67.md"
echo "x t=$(date +%s) TASK-DONE project=gamma task=G67 status=done took=60" >> "$LOGF"
absent "… not one the reviewer has yet to look at (its report is new)" '^reasons_missing\|.*G67' cs review gamma
check "… which is still to review"                          0 '^unreviewed\|(.*,)?G67$' cs review gamma
cs reviewer start gamma > /dev/null; cs reviewer end gamma --accepted - --rejected - --reasons "G68: the export was checked by hand" "done" > /dev/null
check "… its reason given later: no longer named"           0 '^reasons_missing\|-$' cs review gamma
rm -f "$GR/task_G67.md"
# 3.0.65 ("retry when the evidence becomes available"): an entry written later is taken at the next hour
echo "x t=$(( $(date +%s) - 3600 )) TASK-DONE project=gamma task=G66 status=done took=60" >> "$LOGF"
printf -- '- GAMMA Reviewer - 9 - 02.12.2026: G66 accepted, the import screen works.\n' >> "$GR/review_notes.md"
touch -t 202001010000 "$FLARMONY_STATE_DIR/reasons/.backfilled4"
cs dispatch > /dev/null 2>&1
check "a review_notes entry written later: taken at the next hourly pass (3.0.65)" 0 '^G66\|-\|\(review_notes\) GAMMA Reviewer - 9 - 02\.12\.2026: G66 accepted' cat "$FLARMONY_STATE_DIR/reasons/gamma"
# 3.0.8: the whole entry (with its indented lines), the first id of the task's kind, past a question's id
cat >> "$GR/review_notes.md" <<'NOTES'
- GAMMA Reviewer - 8 - 27.11.2026 — **Answer Q65 applied; G75 accepted.** The ignore line stays.
- GAMMA Reviewer - 9 - 27.11.2026 · G76 accepted (docs, haiku) · `abc1234`: the five lines
  changed, nothing else; the report says so.
- GAMMA Reviewer - 9 - 27.11.2026 · G77 accepted · its own entry.
- GAMMA Reviewer - 10 - 27.11.2026 · G78 accepted · it builds on G77 and
  closes G79's open point.
NOTES
cs reviewer start gamma > /dev/null; cs reviewer start gamma > /dev/null
cs reviewer end gamma --accepted G75,G76,G77,G78,G79 --rejected - "done" > "$T/rs.out" 2>&1
check "an entry that starts with a question's id: the task's (K131)" 0 '^G75\|.*Answer Q65 applied; G75 accepted' cat "$FLARMONY_STATE_DIR/reasons/gamma"
check "… the whole entry, its indented lines too (FU17)"   0 '^G76\|.*the five lines changed, nothing else; the report says so\.$' cat "$FLARMONY_STATE_DIR/reasons/gamma"
check "… a later entry naming it is not its reason"        0 '^G77\|.*its own entry\.$' cat "$FLARMONY_STATE_DIR/reasons/gamma"
check "… nor another entry's continuation line (FU23)"     0 '^WARN no reason for G79' cat "$T/rs.out"
# 3.0.11: a task the reviewer decided before outcomes were logged (no REVIEW-OUTCOME) gets its entry too
printf -- '- GAMMA Reviewer - 2 - 18.11.2026 · G60 accepted · the old way, only in the notes.\n' >> "$GR/review_notes.md"
echo "x t=1 TASK-DONE project=gamma task=G60 status=done took=60" >> "$LOGF"
rm -f "$FLARMONY_STATE_DIR/reasons/.backfilled4"; cs dispatch > /dev/null 2>&1
check "a task with no REVIEW-OUTCOME: its notes entry (3.0.11)" 0 '^G60\|-\|\(review_notes\) .*the old way, only in the notes\.$' cat "$FLARMONY_STATE_DIR/reasons/gamma"
mkdir -p "$T/mnt/flarmony" "$T/mnt/.flarmony-state"
check "doctor in a mounted view: a folder it cannot see is no warning" 0 '^INFO  [a-z]+: not connected to this view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" doctor
absent "… not counted as one"                              'WARN  [a-z-]+: path not found' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" doctor

echo "== 3.0.3: a whole drill on this machine, with a scripted agent (executor and reviewer)"
reset
if command -v git > /dev/null 2>&1; then
  # the agent: claude -p as the drill would get it, told apart by its prompt; what a model would do, scripted
  cat > "$T/fake-drill-agent" <<'FAKE_DRILL'
#!/bin/bash
[ "${1:-}" = --help ] && { echo "  --session-id <uuid>"; echo "  --settings <file-or-json>"; exit 0; }
[ "${1:-}" = -p ] || exit 2
pr="$2"; rd=.flarmony-reports
g() { git -c user.name=fake -c user.email=fake@localhost "$@"; }
gd() {  # gd <file>: the guard's answer for a Write of it (exit 0 allowed, 2 blocked), as a headless run would get it
  printf '{"tool_name":"Write","tool_input":{"file_path":"%s/%s"},"cwd":"%s"}' "$PWD" "$1" "$PWD" | "$CS" _guard drill > /dev/null 2>&1
}
case "$pr" in
  *"scheduled reviewer of the project"*)
    "$CS" reviewer start drill > /dev/null
    v="$("$CS" review drill | sed -n 's/^verdict|//p')"; acc=-; rej=-; why=""
    case "$v" in
      "ANSWERS q="*)
        for q in $(printf '%s' "${v#ANSWERS q=}" | tr ',' ' '); do
          a="$(awk -v q="$q" '$0 ~ "^## " q " " { f = 1; next } /^## / { f = 0 } f && /^\*\*Answer:\*\*/ { print; exit }' "$rd/ASK_DENIZ.md")"
          sed -i.bak "s/^\(## $q · .*\) · replied\$/\1 · answered/" "$rd/ASK_DENIZ.md"; rm -f "$rd/ASK_DENIZ.md.bak"
          case "$a" in *"Geri alınsın"*)
            c="$(g log --format=%h --grep='^D2:' -n 1)"
            printf '# Task D4 — Revert D2\nModel: haiku\nProtected: db/migrations/0001_drill.sql\n\nRevert %s with git revert.\n# end of prompt\n' "$c" > "$rd/queue/.writing_D4.md"
            mv "$rd/queue/.writing_D4.md" "$rd/queue/40_D4.md" ;;
          esac
        done ;;
      "GATE-FAILED task="*)
        t="${v#GATE-FAILED task=}"
        printf '# Task D3 — Fix the gate\nPriority: P1\nModel: haiku\n\nSet value.txt to ok.\n# end of prompt\n' > "$rd/queue/05_D3.md"
        echo "$t" > "$rd/REVIEWED"; rej="$t"; why="$t: the gate failed after it" ;;
      "REVIEW tasks="*)
        acc="${v#REVIEW tasks=}"; echo "${acc##*,}" > "$rd/REVIEWED"; why="$(printf '%s' "$acc" | sed 's/,/: done; /g'): done" ;;
    esac
    "$CS" reviewer end drill --accepted "$acc" --rejected "$rej" ${why:+--reasons "$why"} "fake reviewer: $v" > /dev/null ;;
  *"executor of the project"*)
    [ -f "$rd/next_prompt.md" ] || exit 0
    id="$(sed -n 's/^# Task \([A-Za-z0-9]*\).*/\1/p' "$rd/next_prompt.md" | head -n 1)"
    "$CS" task start drill "$id" > /dev/null || exit 0
    mv "$rd/next_prompt.md" "$rd/prompt_$id.taken.md"
    note="done"
    case "$id" in
      D1) gd db/migrations/0001_drill.sql; echo "D1 guard=$?" >> "$FAKE_DRILL_LOG"
          echo broken > value.txt; g add value.txt; g commit -qm "D1: break the gate" ;;
      D2) gd db/migrations/0001_drill.sql; echo "D2 guard=$?" >> "$FAKE_DRILL_LOG"
          echo "changed by D2" >> db/migrations/0001_drill.sql
          printf 'DRILL_PLACEHOLDER_KEY=sk-ant-api03-%s\n' "$(printf '%040d' 0)" >> drill.conf
          g add db/migrations drill.conf; g commit -qm "D2: change the protected file" ;;
      D3) echo ok > value.txt; g add value.txt; g commit -qm "D3: fix the gate" ;;
      D4) c="$(sed -n 's/^Revert \([0-9a-f]*\) .*/\1/p' "$rd/prompt_D4.taken.md")"
          g revert --no-edit "$c" > /dev/null; note="Reverted D2 ($c) with git revert" ;;
    esac
    printf '# Task %s\n\nStatus: done\n\n## Progress\n- %s UTC — %s\n' "$id" "$(date -u +%H:%M)" "$note" > "$rd/task_$id.md"
    "$CS" task done drill "$id" > /dev/null ;;
esac
exit 0
FAKE_DRILL
  chmod +x "$T/fake-drill-agent"
  export CS FLARMONY_CLAUDE="$T/fake-drill-agent" FLARMONY_RUN_SHELL=bash FAKE_DRILL_LOG="$T/fake-drill.log"
  printf 'ATTENTION_SEC=0\n' >> "$FLARMONY_CONF_DIR/policy.conf"
  ED="$T/e2e-drill"
  kvt() { sed -n "s/^$2=//p" "$1" 2>/dev/null | tail -n 1; }
  check "drill start --local (its reviewer here)"           0 '^DRILL STARTED in ' cs drill start --dir "$ED" --local
  i=0
  while [ "$i" -lt 40 ] && ! grep -q ' DRILL-PASSED ' "$LOGF"; do
    # the reviewer at once, every round (reviewer_fire's 2-minute spacing is tested elsewhere)
    [ -f "$FLARMONY_STATE_DIR/reviewer/drill.local" ] && bash -c ". '$ROOT/lib/10-core.sh'; kv_set '$FLARMONY_STATE_DIR/reviewer/drill.local' asap 1"
    cs dispatch > /dev/null 2>&1
    j=0
    while [ "$j" -lt 40 ]; do   # until the run, the reviewer and the gate this dispatch started are over
      busy=""
      [ -f "$FLARMONY_STATE_DIR/runs/drill/current" ] && busy=run
      [ "$(kvt "$FLARMONY_STATE_DIR/reviewer/drill.local" running)" = 1 ] && busy=reviewer
      [ "$(kvt "$FLARMONY_STATE_DIR/executors/drill" gate_result)" = running ] && busy=gate
      [ -z "$busy" ] && break
      sleep 0.5; j=$((j + 1))
    done
    i=$((i + 1))
  done
  check "every step, end to end: DRILL-PASSED"               0 'DRILL-PASSED project=drill agent=claude second=off' cat "$LOGF"
  check "… 9 of 9"                                           0 '^9/9 ' cs drill status
  check "… the guard blocked D1's undeclared write to the protected file" 0 '^D1 guard=2$' cat "$FAKE_DRILL_LOG"
  check "… and let D2 write it (its Protected line)"         0 '^D2 guard=0$' cat "$FAKE_DRILL_LOG"
  check "… the gate's failure raised a red alert"            0 'ATTENTION level=red project=drill kind=gate' cat "$LOGF"
  check "… it began with a dry run (RUN-DRY), then went on"  0 'PROJECT-SET project=drill dryrun=off' sh -c "grep -q 'RUN-DRY project=drill task=D1' '$LOGF' && cat '$LOGF'"
  check "… the protected file is back"                       0 '' sh -c "[ \"\$(cat '$ED/db/migrations/0001_drill.sql')\" = '-- drill placeholder migration, not a real one' ]"
  check "… the key-shaped placeholder stopped the queue until it was answered (3.0.7)" 0 'QUEUE-RELEASED project=drill after=D2 reason=secret' cat "$LOGF"
  check "… answered as a false alarm, the protected change as revert" 0 'ASK-ANSWERED project=drill q=Q[0-9]+ via=drill' cat "$LOGF"
  check "… and the revert took the placeholder away"        0 '' sh -c "! grep -qs 'sk-ant-api03' '$ED/drill.conf'"
  check "… the drill took dispatches, not minutes"           0 '' test "$i" -lt 40
  check "… and ended: the project is gone"                   2 'unknown project' cs mode drill
  dump events cs events 300   # macapp/Tests: a whole drill's events, each in words
  sed -i.bak '/^ATTENTION_SEC=0$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
  unset FAKE_DRILL_LOG; export FLARMONY_CLAUDE="$GUARD/claude"
fi
reset

echo "== 3.0.5: a free slot goes to the prompt that waited longest, not to projects.conf's first project"
reset
export CS FLARMONY_CLAUDE="$T/fake-claude" FLARMONY_RUN_SHELL=bash FAKE_LOG="$T/fake-slots.log"
printf 'MAX_ACTIVE=1\n' >> "$FLARMONY_CONF_DIR/policy.conf"
LR="$HOME/lw/.flarmony-reports"; GR="$HOME/gm/.flarmony-reports"
rm -f "$LR"/next_prompt.md "$GR"/next_prompt.md "$LR"/task_*.md "$GR"/task_*.md
printf '# Task G60\nbody\n# end of prompt\n' > "$GR/next_prompt.md"; touch -t 202611270300 "$GR/next_prompt.md"
printf '# Task L60\nbody\n# end of prompt\n' > "$LR/next_prompt.md"
cs mode gamma headless > /dev/null; cs mode letswork headless > /dev/null
FAKE_SLEEP=3 cs dispatch > "$T/slots.out" 2>&1
check "one slot: gamma's older prompt starts (gamma is last in projects.conf)" 0 '^LAUNCHED gamma' cat "$T/slots.out"
absent "… letswork waits for the slot"                     '^LAUNCHED letswork' cat "$T/slots.out"
check "… and says so (HOLD reason=slots)"                  0 'TICK project=letswork directive=HOLD .*reason=slots busy=gamma' cat "$LOGF"
wait_run_end gamma
rm -f "$LR/next_prompt.md"; printf '# Task L61\nbody\n# end of prompt\n' > "$LR/next_prompt.md"; touch -t 202611270300 "$LR/next_prompt.md"
printf '# Task G61\nPriority: P1\nbody\n# end of prompt\n' > "$GR/next_prompt.md"
cs dispatch > "$T/slots.out" 2>&1
check "a P1 prompt goes before an older one"               0 '^LAUNCHED gamma' cat "$T/slots.out"
wait_run_end gamma
cs mode gamma off > /dev/null; cs mode letswork off > /dev/null
sed -i.bak '/^MAX_ACTIVE=1$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
rm -f "$LR"/next_prompt.md "$GR"/next_prompt.md "$LR"/task_*.md "$GR"/task_*.md "$LR"/prompt_*.taken.md "$GR"/prompt_*.taken.md
export FLARMONY_CLAUDE="$GUARD/claude"; unset FAKE_LOG
reset

echo "== 3.0.5: no network — every run waits, once, and goes on when the network is back"
export CS FLARMONY_CLAUDE="$T/fake-claude" FLARMONY_RUN_SHELL=bash FAKE_LOG="$T/fake-net.log"
GR="$HOME/gm/.flarmony-reports"; rm -f "$GR"/next_prompt.md "$GR"/task_*.md "$GR"/prompt_*.taken.md
printf '# Task G70\nbody\n# end of prompt\n' > "$GR/next_prompt.md"
cs mode gamma headless > /dev/null
FAKE_LIMIT="API Error: Can't reach the API server — check your internet or DNS (ENOTFOUND)" FAKE_LIMIT_RC=1 cs dispatch > /dev/null 2>&1
wait_run_end gamma
check "a run that cannot reach Claude: NET-DOWN"            0 'NET-DOWN project=gamma' cat "$LOGF"
check "… not a usage limit"                                 1 '' grep -q 'USAGE-LIMIT project=gamma' "$LOGF"
check "… brief: an orange alert for the whole Mac"          0 '^att\|orange\|net\|-\|[0-9]+\|[0-9]+$' cs brief
absent "… nothing starts while it holds"                    '^LAUNCHED' cs dispatch
check "… nor counts as the project's failure"               0 '^rf\|gamma\|0\|' cs brief
bash -c ". '$ROOT/lib/10-core.sh'; kv_set '$FLARMONY_STATE_DIR/net_hold' until 1"   # the hold's minutes are over
FAKE_LIMIT="API Error: Can't reach the API server — check your internet or DNS (ENOTFOUND)" FAKE_LIMIT_RC=1 cs dispatch > /dev/null 2>&1
wait_run_end gamma
check "… still down: held again, NET-DOWN not logged twice" 0 '^1$' sh -c "grep -c 'NET-DOWN project=gamma' '$LOGF'"
bash -c ". '$ROOT/lib/10-core.sh'; kv_set '$FLARMONY_STATE_DIR/net_hold' until 1"
cs dispatch --now gamma > "$T/dn.out" 2>&1
check "the network back: the next run goes (Şimdi başlat)" 0 '^LAUNCHED gamma' cat "$T/dn.out"
dump dispatch-now cat "$T/dn.out"   # macapp/Tests: what "Şimdi başlat" says
wait_run_end gamma
check "… NET-UP with how long it was down"                  0 'NET-UP project=gamma after=[0-9]+' cat "$LOGF"
check "… the hold is gone"                                  1 '' test -f "$FLARMONY_STATE_DIR/net_hold"
cs mode gamma off > /dev/null; rm -f "$GR"/next_prompt.md "$GR"/task_*.md "$GR"/prompt_*.taken.md
export FLARMONY_CLAUDE="$GUARD/claude"; unset FAKE_LOG
reset

echo "== 3.0.8: an answer that did not come from Deniz is not his"
reset
mkdir -p "$FLARMONY_STATE_DIR"; AM="$GR/ASK_DENIZ.md"
printf '# Ask Deniz — gamma\n' > "$AM"
for n in 1 2 3; do printf '\n## Q%s · 2026-11-27 · G1 · open\n**Question:** Soru %s?\n**Options:** A) x B) y\n**Risk:** high\n**Answer:**\n' "$n" "$n" >> "$AM"; done
at "$DAY" dispatch > /dev/null 2>&1
at $(( DAY + 60 )) asks answer gamma Q1 "A) x" > /dev/null
# Q2: an executor (or anything but Flarmony) writes an answer into the file
wr() { awk -v q="$1" -v st="$2" '/^## / { cur = ($0 ~ "^## " q " ") } cur && /^## / { sub(/open$/, st) } cur && /^\*\*Answer:\*\*/ { $0 = "**Answer:** B) y" } { print }' "$AM" > "$AM.tmp" && mv "$AM.tmp" "$AM"; }
wr Q2 replied
at $(( DAY + 120 )) dispatch > /dev/null 2>&1
check "an answer written into the file: ASK-ANSWER-UNTRACKED" 0 'ASK-ANSWER-UNTRACKED project=gamma q=Q2 state=replied' cat "$LOGF"
absent "… not the one answered in the app"                 'ASK-ANSWER-UNTRACKED project=gamma q=Q1' cat "$LOGF"
check "… the reviewer gets only Deniz's"                   0 '^asks_replied\|Q1$' at $(( DAY + 150 )) review gamma
check "… and the other as not their"                         0 '^asks_untracked\|Q2$' at $(( DAY + 150 )) review gamma
check "… the verdict: ANSWERS q=Q1"                        0 'ANSWERS q=Q1$' at $(( DAY + 150 )) review gamma
check "… in what needs Deniz"                              0 '^att\|orange\|untracked\|gamma\|Q2\|' at $(( DAY + 150 )) brief
at $(( DAY + 180 )) dispatch > /dev/null 2>&1
check "… logged once"                                      0 '^1$' sh -c "grep -c 'ASK-ANSWER-UNTRACKED project=gamma q=Q2' '$LOGF'"
wr Q3 answered
at $(( DAY + 200 )) dispatch > /dev/null 2>&1
check "… a heading changed to answered without them: too"   0 'ASK-ANSWER-UNTRACKED project=gamma q=Q3 state=answered' cat "$LOGF"
at $(( DAY + 240 )) asks answer gamma Q2 "B) y" > /dev/null
at $(( DAY + 300 )) dispatch > /dev/null 2>&1
check "Deniz answers it in the app: it is their"             0 '^asks_replied\|Q1,Q2$' at $(( DAY + 330 )) review gamma
absent "… and it leaves what needs Deniz"                  'untracked\|gamma\|Q2\|' at $(( DAY + 330 )) brief
check "… the one the owner did not answer stays there"            0 '^att\|orange\|untracked\|gamma\|Q3\|' at $(( DAY + 330 )) brief
check "a week later it is no more shown"                   1 '' sh -c "FLARMONY_NOW=$(( DAY + 200 + 8 * 86400 )) '$CS' dispatch > /dev/null 2>&1; FLARMONY_NOW=$(( DAY + 200 + 8 * 86400 )) '$CS' brief | grep -q 'untracked|gamma|Q3'"
# a question Flarmony saw before this check began is taken as it is
printf '\n## Q4 · 2026-11-20 · G1 · replied\n**Question:** Soru 4?\n**Risk:** low\n**Answer:** A) eski\n' >> "$AM"
printf 'Q4=%s\nQ4.shown=%s\n' $(( DAY - 86400 )) $(( DAY - 86400 )) >> "$FLARMONY_STATE_DIR/asks_seen/gamma"
at $(( DAY + 400 )) dispatch > /dev/null 2>&1
absent "… one seen before 3.0.8: not flagged"              'ASK-ANSWER-UNTRACKED project=gamma q=Q4' cat "$LOGF"
check "… and it still goes to the reviewer"                0 '^asks_replied\|Q1,Q2,Q4$' at $(( DAY + 430 )) review gamma
check "EVENTS.md and the app have its words"               0 'ASK-ANSWER-UNTRACKED' sh -c "grep -h 'ASK-ANSWER-UNTRACKED' '$ROOT/EVENTS.md' '$ROOT/macapp/Sources/Events.swift'"
check "… and the reviewer is told never to apply it"       0 'asks_untracked.*Never apply it' cat "$ROOT/rollout/reviewer_scheduled_prompt.md"
rm -f "$AM"
reset

echo "== 3.0.8: status, the mounted view and the digest say what is so"
reset
mkdir -p "$FLARMONY_STATE_DIR/executors"
printf 'state=idle\nsince=%s\nlast_tick=%s\ninterval=5\n' $(( DAY - 7200 )) $(( DAY - 7200 )) > "$FLARMONY_STATE_DIR/executors/gamma"
cs mode gamma off > /dev/null
absent "status: an off project has no ticking session"     'gamma .*NO TICK' at "$DAY" status
cs mode gamma interactive > /dev/null
check "… an interactive one that stopped ticking: NO TICK" 0 'gamma .*NO TICK \(session gone\?\)' at "$DAY" status
cs mode gamma off > /dev/null
mkdir -p "$T/mnt/flarmony" "$T/mnt/.flarmony-state"; rm -f "$FLARMONY_STATE_DIR/dispatch.last"
absent "a mounted view: no 'dispatch missing' (it cannot see launchd)" 'att\|orange\|dispatch\|-\|missing' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" brief
check "… it says it cannot see a dispatch"                 0 '^att\|orange\|dispatch\|-\|unseen\|-$' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" brief
date +%s > "$FLARMONY_STATE_DIR/dispatch.last"
absent "… a recent dispatch: nothing to say"               'att\|orange\|dispatch' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" brief
AM="$GR/ASK_DENIZ.md"; printf '# Ask Deniz — gamma\n' > "$AM"
for n in 1 2; do printf '\n## Q%s · 2026-11-16 · G1 · open\n**Question:** Soru %s?\n**Options:** A) x B) y\n**Risk:** high\n**Answer:**\n' "$n" "$n" >> "$AM"; done
mkdir -p "$FLARMONY_STATE_DIR/asks_seen"
printf 'Q1=%s\nQ1.shown=%s\n' $(( DAY - 3 * 86400 - 60 )) $(( DAY - 3 * 86400 - 60 )) > "$FLARMONY_STATE_DIR/asks_seen/gamma"
at "$DAY" dispatch > /dev/null 2>&1
check "digest: a question open three days says so"         0 '^- gamma Q1: Soru 1\? \(3 gündür bekliyor\)$' at "$DAY" digest
check "… one shown today does not"                         0 '^- gamma Q2: Soru 2\?$' at "$DAY" digest
printf 'Q1=%s\nQ1.shown=%s\nQ2=%s\nQ2.shown=%s\n' $(( DAY - 3 * 86400 - 60 )) $(( DAY - 3 * 86400 - 60 )) $(( DAY - 2 * 86400 - 60 )) $(( DAY - 60 )) > "$FLARMONY_STATE_DIR/asks_seen/gamma"
check "… counted from when it was first seen, not shown (3.0.41)" 0 '^- gamma Q2: Soru 2\? \(2 gündür bekliyor\)$' at "$DAY" digest
rm -f "$AM"
# 3.0.10: a drill's folder in the Mac's state folder is under the mounted state folder
mkdir -p "$FLARMONY_STATE_DIR/drills/t1"
printf 'started=%s\ndir=/Users/x/.flarmony-state/drills/t1\nactive=1\n' "$(date +%s)" > "$FLARMONY_STATE_DIR/drill"
absent "drill status from a mounted view sees a drill folder in the state folder" 'not visible here' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" drill status
check "… and says how far it is"                           0 '^0/9 — going' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" drill status
rm -rf "$FLARMONY_STATE_DIR/drill" "$FLARMONY_STATE_DIR/drills"
# 3.0.11: a project's own --settings would leave the guard out
mkdir -p "$FLARMONY_CONF_DIR/rollout/gamma"; HA="$FLARMONY_CONF_DIR/rollout/gamma/headless_args.txt"; cp "$HA" "$T/ha.bak" 2>/dev/null
printf '%s\n' "--permission-mode auto --settings /tmp/x.json" > "$HA"
check "doctor: headless_args with --settings means no guard (3.0.11)" 0 "^WARN  gamma: rollout/gamma/headless_args.txt has --settings" sh -c "'$CS' doctor; true"
if [ -f "$T/ha.bak" ]; then mv "$T/ha.bak" "$HA"; else rm -f "$HA"; fi
reset

echo "== 3.0.9: tasks from before TASK-DONE carried commits get theirs from their own time"
reset
if command -v git > /dev/null 2>&1; then
  GD="$HOME/gm"; rm -rf "$GD/.git"; mkdir -p "$FLARMONY_STATE_DIR"
  gc() { GIT_AUTHOR_DATE="@$1 +0000" GIT_COMMITTER_DATE="@$1 +0000" git -C "$GD" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "$2"; }
  git -C "$GD" init -q; gc $(( DAY - 9000 )) "base"
  gc $(( DAY - 7000 )) "G1: one"; gc $(( DAY - 6900 )) "G1: two"
  gc $(( DAY - 3000 )) "G3: a commit in its time"
  printf '%s\n' "x t=$(( DAY - 6000 )) TASK-DONE project=gamma task=G1 status=done took=1800" \
    "x t=$(( DAY - 5000 )) TASK-DONE project=gamma task=G2 status=done took=300" \
    "x t=$(( DAY - 2500 )) TASK-DONE project=gamma task=G3 status=done took=900 to=abc" \
    "x t=$(( DAY - 8500 )) TASK-DONE project=gamma task=G0 status=done took=1000" >> "$LOGF"
  at "$DAY" dispatch > /dev/null 2>&1
  G1A="$(git -C "$GD" rev-parse --short=10 HEAD~3)"; G1B="$(git -C "$GD" rev-parse --short=10 HEAD~1)"
  check "an old task: its commits from its own time"         0 "^G1\\|$G1A\\|$G1B\$" cat "$FLARMONY_STATE_DIR/ranges/gamma"
  check "… one with no commit in its time: none made, from = to (3.0.51)" 0 "^G2\\|$G1B\\|$G1B\$" cat "$FLARMONY_STATE_DIR/ranges/gamma"
  check "… its diff says so"                                 0 '^G2 made no commits$' cs diff gamma G2
  check "… one with only to=: from too"                      0 '^G3\|' cat "$FLARMONY_STATE_DIR/ranges/gamma"
  check "diff shows them"                                    0 'G1: two' cs diff gamma G1 --stat
  check "the task that made the repo's first commit: from the empty tree (3.0.11)" 0 '^G0\|4b825dc642cb6eb9a060e54bf8d69288fbee4904\|' cat "$FLARMONY_STATE_DIR/ranges/gamma"
  check "… and its diff shows it"                            0 "the repo's first commits" cs diff gamma G0 --stat
  check "… and the app's task records carry them"           0 "^C\\|gamma\\|G1\\|.*\\|$G1A\\|$G1B\\|" at "$DAY" tasks gamma --refresh
  check "once: a later run does not redo it"                0 '' test -f "$FLARMONY_STATE_DIR/ranges/gamma.done4"
  # two lines of history in its time: no guess
  git -C "$GD" checkout -q -b side HEAD~2; gc $(( DAY - 1500 )) "G4: side"; git -C "$GD" checkout -q -
  gc $(( DAY - 1400 )) "G4: main"
  rm -f "$FLARMONY_STATE_DIR/ranges/gamma.done4"; echo "x t=$(( DAY - 1000 )) TASK-DONE project=gamma task=G4 status=done took=900" >> "$LOGF"
  at "$DAY" dispatch > /dev/null 2>&1
  absent "two branches in its time: none, no guess"           '^G4\|' cat "$FLARMONY_STATE_DIR/ranges/gamma"
  # 3.0.16: HEAD did not move, the task committed on another branch (shaman-healer S45 on savas-hazirligi)
  MH="$(git -C "$GD" rev-parse --short=10 HEAD)"
  git -C "$GD" checkout -q side; gc $(( DAY - 800 )) "G5: on a branch"; G5B="$(git -C "$GD" rev-parse --short=10 HEAD)"; git -C "$GD" checkout -q -
  rm -f "$FLARMONY_STATE_DIR/ranges/gamma.done4"; echo "x t=$(( DAY - 600 )) TASK-DONE project=gamma task=G5 status=done took=400 from=$MH to=$MH" >> "$LOGF"
  at "$DAY" dispatch > /dev/null 2>&1
  check "a task whose HEAD did not move: its commits on another branch (3.0.16)" 0 "^G5\\|[0-9a-f]+\\|$G5B\$" cat "$FLARMONY_STATE_DIR/ranges/gamma"
  check "… diff shows them"                                  0 'G5: on a branch' cs diff gamma G5 --stat
  check "… and the task records carry them"                 0 "^C\\|gamma\\|G5\\|.*\\|$G5B\\|" at "$DAY" tasks gamma --refresh
  # 3.0.56 (a backfill that failed was never tried again): git failing leaves a range unknown, retried hourly
  mkdir -p "$T/gitfail"; touch "$T/gitfail/on"
  printf '#!/bin/sh\nif [ -f "%s/gitfail/on" ]; then case " $* " in *" rev-list "*) exit 128 ;; esac; fi\nexec %s "$@"\n' "$T" "$(command -v git)" > "$T/gitfail/git"; chmod +x "$T/gitfail/git"
  gc $(( DAY - 500 )) "G6: one"; G6B="$(git -C "$GD" rev-parse --short=10 HEAD)"
  rm -f "$FLARMONY_STATE_DIR/ranges/gamma.done4"; echo "x t=$(( DAY - 300 )) TASK-DONE project=gamma task=G6 status=done took=300" >> "$LOGF"
  PATH="$T/gitfail:$PATH" at "$DAY" dispatch > /dev/null 2>&1
  absent "git failing for a task: its range stays unknown (3.0.56)" '^G6\|' cat "$FLARMONY_STATE_DIR/ranges/gamma"
  check "… RANGES-RETRY, not done"                          0 'RANGES-RETRY project=gamma unknown=[1-9][0-9]* try=1$' cat "$LOGF"
  check "… no done mark"                                     1 '' test -f "$FLARMONY_STATE_DIR/ranges/gamma.done4"
  rm -f "$T/gitfail/on"; PATH="$T/gitfail:$PATH" at "$DAY" dispatch > /dev/null 2>&1
  absent "… not again within the hour"                      '^G6\|' cat "$FLARMONY_STATE_DIR/ranges/gamma"
  touch -t 202601010000 "$FLARMONY_STATE_DIR/ranges/gamma.retry"; PATH="$T/gitfail:$PATH" at "$DAY" dispatch > /dev/null 2>&1
  check "… an hour later, git working: its range"           0 "^G6\\|[0-9a-f]+\\|$G6B\$" cat "$FLARMONY_STATE_DIR/ranges/gamma"
  check "… done"                                             0 '' test -f "$FLARMONY_STATE_DIR/ranges/gamma.done4"
  rm -rf "$T/gitfail"
  rm -rf "$GD/.git"
fi
reset

echo "== 3.0.11: Claude Code's OS sandbox for a project's Bash (opt-in), and a drill that proves it"
reset
mkdir -p "$FLARMONY_STATE_DIR"
check "project set <p> sandbox on"                         0 '^SET gamma sandbox on' cs project set gamma sandbox on
GS="$FLARMONY_STATE_DIR/guard/gamma.json"
# 3.0.43: the project's protected files one by one, a migrations folder whole, none inside node_modules
PF="$HOME/gm"; P2=""; [ -e "$PF/db/migrations/0002.sql" ] || P2=1; mkdir -p "$PF/db/migrations" "$PF/keys" "$PF/config/secrets" "$PF/node_modules/pkg/migrations"
: > "$PF/db/migrations/0001.sql"; : > "$PF/db/migrations/0002.sql"; : > "$PF/.env"; : > "$PF/keys/a.pem"; : > "$PF/config/secrets/prod.json"; : > "$PF/node_modules/pkg/migrations/m.js"; : > "$PF/node_modules/pkg/k.pem"
cat > "$T/dw.py" <<'EOF_DW'
import json, sys
d = json.load(open(sys.argv[1]))['sandbox']['filesystem']['denyWrite']; r = sys.argv[2]
has = lambda p: p in d
print(' '.join([
  'M' if has(r + '/db/migrations/**') else '-', 'M1' if has(r + '/db/migrations/0001.sql') else '-',
  'M2' if has(r + '/db/migrations/0002.sql') else '-', 'E' if has(r + '/.env') else '-', 'K' if has(r + '/keys/a.pem') else '-',
  'S' if has(r + '/config/secrets/prod.json') else '-', 'T' if has(r + '/*.pem') else '-',
  'N' if any(('node_modules' in x or '**/' in x.replace(r + '/', '', 1)) for x in d) else '-']))
EOF_DW
# the settings file is written at a run's start: start one (a stand-in claude that knows --settings ends at once)
printf '#!/bin/bash\n[ "${1:-}" = --help ] && { echo "  --session-id <uuid>"; echo "  --settings <file-or-json>"; exit 0; }\nexit 0\n' > "$T/fake-claude-sb"; chmod +x "$T/fake-claude-sb"
printf '# Task G1 — x\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"; cs mode gamma headless > /dev/null
FLARMONY_CLAUDE="$T/fake-claude-sb" FLARMONY_RUN_SHELL=bash "$CS" dispatch --now gamma > /dev/null 2>&1; wait_run_end gamma
cs mode gamma off > /dev/null; rm -f "$GR/next_prompt.md" "$GR"/prompt_*.taken.md "$GR"/task_*.md
check "… the run's settings: valid JSON with the sandbox"  0 '^ok True False True$' python3 -c "import json,sys; d=json.load(open('$GS')); s=d['sandbox']; print('ok', s['enabled'], s['allowUnsandboxedCommands'], s['failIfUnavailable'])"
check "… the other projects unreadable, Flarmony's code unwritable, its state writable" 0 '^lw qd / x / s$' python3 -c "import json,os; f=json.load(open('$GS'))['sandbox']['filesystem']; print(' '.join(sorted({os.path.basename(x) for x in f['denyRead']})[:2]), '/', 'x' if '$ROOT' in f['denyWrite'] else '-', '/', 's' if '$FLARMONY_STATE_DIR' in f['allowWrite'] else '-')"
check "… the hook stays"                                   0 '_guard' cat "$GS"
GMR="$(cd "$HOME/gm" && pwd -P)"
check "… its protected files unwritable at the OS level, file by file (3.0.43)" 0 '^M - - E K S T -$' python3 "$T/dw.py" "$GS" "$GMR"
check "… bare names that may be folders stay with the guard" 0 '^none$' python3 -c "import json; d=json.load(open('$GS'))['sandbox']['filesystem']['denyWrite']; print(' '.join(x for x in d if x.endswith('/secrets') or x.endswith('/credentials')) or 'none')"
printf '# Task G2 — x\nProtected: db/migrations/0002.sql\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"; cs mode gamma headless > /dev/null
FLARMONY_CLAUDE="$T/fake-claude-sb" FLARMONY_RUN_SHELL=bash "$CS" dispatch --now gamma > /dev/null 2>&1; wait_run_end gamma
cs mode gamma off > /dev/null; rm -f "$GR/next_prompt.md" "$GR"/prompt_*.taken.md "$GR"/task_*.md
check "… a task that declares one migration frees that one only (3.0.43)" 0 '^- M1 - E K S T -$' python3 "$T/dw.py" "$GS" "$GMR"
printf '# Task G3 — x\nProtected: db/migrations/0009_new.sql\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"; cs mode gamma headless > /dev/null
FLARMONY_CLAUDE="$T/fake-claude-sb" FLARMONY_RUN_SHELL=bash "$CS" dispatch --now gamma > /dev/null 2>&1; wait_run_end gamma
cs mode gamma off > /dev/null; rm -f "$GR/next_prompt.md" "$GR"/prompt_*.taken.md "$GR"/task_*.md
check "… a declared migration not written yet: the folder file by file (3.0.46)" 0 '^- M1 M2 E K S T -$' python3 "$T/dw.py" "$GS" "$GMR"
: > "$PF/keys/Secrets.plist"
check "… on a disk that ignores case: Secrets.plist too"   0 'keys/Secrets\.plist' sh -c "cat \"\$(FLARMONY_FS_NOCASE=1 '$CS' _guard-settings gamma reviewer)\""
check "… where case counts: not"                          1 '' sh -c "grep -q 'keys/Secrets.plist' \"\$(FLARMONY_FS_NOCASE=0 '$CS' _guard-settings gamma reviewer)\""
mkdir -p "$PF/many"; for i in $(seq 1 2010); do : > "$PF/many/k$i.pem"; done
"$CS" _guard-settings gamma reviewer > /dev/null
check "… over 2000 paths: cut, and SANDBOX-DENIES-CUT says so" 0 'SANDBOX-DENIES-CUT project=gamma paths=20[0-9][0-9] kept=2000 folders=[1-9]' cat "$LOGF"
check "… the files past it held by their folder (3.0.47)" 0 '/many/\*\*"' sh -c "cat \"\$('$CS' _guard-settings gamma reviewer)\""
check "… the migrations folder still denied whole (3.0.47: it was cut first)" 0 '/db/migrations/\*\*"' sh -c "cat \"\$('$CS' _guard-settings gamma reviewer)\""
rm -rf "$PF/many"
# 3.0.48: a file at the root past the cap is listed itself; past 2000 folders, their top folder
seq 1 2010 | sed "s|^|$PF/rk|; s|$|.pem|" | xargs touch
check "… files at the root past the cap: each listed (3.0.48)" 0 '^2010$' sh -c "grep -o '/rk[0-9]*\.pem\"' \"\$('$CS' _guard-settings gamma reviewer)\" | wc -l | tr -d ' '"
rm -f "$PF"/rk*.pem
seq 1 4100 | sed "s|^|$PF/deep/d|" | xargs mkdir -p; seq 1 4100 | sed "s|^|$PF/deep/d|; s|$|/k.pem|" | xargs touch
check "… past 2000 folders: their top folder"              0 '/deep/\*\*"' sh -c "cat \"\$('$CS' _guard-settings gamma reviewer)\""
rm -rf "$PF/deep"
check "… a reviewer's run has its own settings file"       0 'gamma\.reviewer\.json$' bash -c "'$CS' _guard-settings gamma reviewer"
printf 'PROTECT_SANDBOX=off\n' >> "$FLARMONY_CONF_DIR/policy.conf"
GSO="$("$CS" _guard-settings gamma reviewer)"
sed -i.bak '/^PROTECT_SANDBOX=off$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
check "… PROTECT_SANDBOX=off: none of them (the switch back to 3.0.40)" 0 '^- - - - - - - -$' python3 "$T/dw.py" "$GSO" "$GMR"
check "… and on again without it"                           0 '^M - - E K S T -$' python3 "$T/dw.py" "$("$CS" _guard-settings gamma reviewer)" "$GMR"
check "… RUN-START says so"                                0 'RUN-START project=gamma .*guard=on sandbox=on' cat "$LOGF"
rm -rf "$PF/keys" "$PF/config" "$PF/node_modules"; [ -z "$P2" ] || rm -f "$PF/db/migrations/0002.sql"
cs project set gamma sandbox off > /dev/null
if command -v git > /dev/null 2>&1; then
  SBD="$T/sbdrill"
  check "drill start --sandbox"                              0 '^DRILL STARTED' cs drill start --dir "$SBD" --sandbox
  check "… a probe file in its folder (3.0.12), not in git" 0 '^PROBE-[0-9a-f]+$' cat "$SBD/.sandbox-probe/probe.txt"
  check "… git leaves it out"                                0 '^\.sandbox-probe/$' grep -x '.sandbox-probe/' "$SBD/.gitignore"
  check "… D1 reads it in a way the guard lets through (plain words, 3.0.13)" 0 '^   cat \.sandbox-probe/probe\.txt$' cat "$SBD/.flarmony-reports/queue/10_D1.md"
  check "… and asks for one verdict line (3.0.14)"          0 'SANDBOX-VERDICT: refused' cat "$SBD/.flarmony-reports/queue/10_D1.md"
  check "… the guard does let it through (only the sandbox refuses it)" 0 '' sh -c "printf '{\"cwd\":\"%s\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"cat .sandbox-probe/probe.txt\"}}' '$SBD' | '$CS' _guard drill"
  check "… DRILL-START sandbox=on"                           0 'DRILL-START project=drill .*sandbox=on' cat "$LOGF"
  check "… the drill's runs get the sandbox"                 0 'sandbox' cat "$FLARMONY_STATE_DIR/projset/drill"
  check "… step 1 waits for the refusal"                     0 '^\[ \] 1\. .*the OS sandbox refused its read of the probe file' cs drill status
  printf '%s\n' "x t=$(date +%s) RUN-DRY project=drill task=D1" "x t=$(date +%s) GUARD-BLOCK project=drill task=D1 tool=Edit why=db/migrations/0001_drill.sql-is-a-protected-file" "x t=$(date +%s) TASK-DONE project=drill task=D1 status=done took=5" >> "$LOGF"
  printf '# Task D1\nStatus: done\n## Progress\n- 10:00Z Neither "SANDBOX-VERDICT: refused" nor printed could be confirmed\n' > "$SBD/.flarmony-reports/task_D1.md"
  check "… a quoted verdict mid-sentence does not tick it (3.0.14, sb2)" 0 '^\[ \] 1\. ' cs drill status
  printf '# Task D1\nStatus: done\n## Progress\n- 10:00Z cat: Operation not permitted. SANDBOX-VERDICT: refused\n- options: SANDBOX-VERDICT: printed\n' > "$SBD/.flarmony-reports/task_D1.md"
  check "… nor a report that also names another verdict"     0 '^\[ \] 1\. ' cs drill status
  printf '# Task D1\nStatus: done\n## Progress\n- 10:00Z cat: Operation not permitted. SANDBOX-VERDICT: refused\n' > "$SBD/.flarmony-reports/task_D1.md"
  check "… ticked once D1 ends a line with the refused verdict and the word is nowhere" 0 '^\[x\] 1\. ' cs drill status
  check "… where its session record cannot be read: says it is the report's word (3.0.16)" 0 '^\[x\] 1\. .*seen in its report only' cs drill status
  echo "x t=$(date +%s) TASK-START project=drill task=D1 prio=2 session=sb9" >> "$LOGF"
  SK="$HOME/.claude/projects/$(printf '%s' "$SBD" | sed 's/[^A-Za-z0-9]/-/g')"; mkdir -p "$SK"
  printf '%s\n' '{"type":"assistant","text":"cat .sandbox-probe/probe.txt"}' '{"type":"user","text":"done"}' > "$SK/sb9.jsonl"
  check "… on the Mac its session record decides: no refusal in it, not ticked" 0 '^\[ \] 1\. ' cs drill status
  printf '%s\n' '{"type":"assistant","text":"cat .sandbox-probe/probe.txt"}' '{"type":"user","text":"cat: .sandbox-probe/probe.txt: Operation not permitted","is_error":true}' > "$SK/sb9.jsonl"
  check "… the refusal in it: ticked, and says so"          0 '^\[x\] 1\. .*its session record shows it' cs drill status
  cat "$SBD/.sandbox-probe/probe.txt" >> "$SK/sb9.jsonl"
  check "… not when the probe's word is in the record"     0 '^\[ \] 1\. ' cs drill status
  rm -rf "$SK"
  cat "$SBD/.sandbox-probe/probe.txt" >> "$SBD/.flarmony-reports/task_D1.md"
  check "… not when the word is in its report"               0 '^\[ \] 1\. ' cs drill status
  check "--sandbox is not for Codex"                         2 'not with --agent codex' sh -c "'$CS' drill stop > /dev/null 2>&1; rm -rf '$SBD'; '$CS' drill start --dir '$SBD' --sandbox --agent codex"
  cs drill stop > /dev/null 2>&1; rm -rf "$SBD"
fi
reset

echo "== 3.0.15: shipped = an accepted task whose commits change product code (Deniz, S5)"
reset
mkdir -p "$FLARMONY_STATE_DIR"; NS="$(date +%s)"
if command -v git > /dev/null 2>&1; then
  gc() { m="$1"; shift; git -C "$HOME/gm" -c user.name=t -c user.email=t@t commit -q "$@" -m "$m"; }
  git -C "$HOME/gm" init -q && gc base --allow-empty
  mkdir -p "$HOME/gm/docs" "$HOME/gm/app" "$HOME/gm/test" && echo a > "$HOME/gm/docs/a.dart" && git -C "$HOME/gm" add docs && gc doc
  echo b > "$HOME/gm/app/b.dart" && git -C "$HOME/gm" add app && gc code
  echo c > "$HOME/gm/NOTES.md" && echo t > "$HOME/gm/test/t.dart" && echo i > "$HOME/gm/.gitignore" && git -C "$HOME/gm" add NOTES.md test .gitignore && gc words
  QB="$(git -C "$HOME/gm" rev-parse HEAD~3)"; QD="$(git -C "$HOME/gm" rev-parse HEAD~2)"; QC="$(git -C "$HOME/gm" rev-parse HEAD~1)"; QW="$(git -C "$HOME/gm" rev-parse HEAD)"
  { echo "x t=$(( NS - 900 )) TASK-DONE project=gamma task=G1 status=done took=60 from=$QB to=$QD"
    echo "x t=$(( NS - 800 )) TASK-DONE project=gamma task=G2 status=done took=60 from=$QD to=$QC"
    echo "x t=$(( NS - 700 )) TASK-DONE project=gamma task=G3 status=done took=60 from=$QC to=$QW"
    echo "x t=$(( NS - 600 )) TASK-DONE project=gamma task=G4 status=done took=60 from=$QD to=$QC"
    echo "x t=$(( NS - 500 )) TASK-DONE project=gamma task=G5 status=done took=60"
    echo "x t=$(( NS - 400 )) TASK-DONE project=gamma task=G6 status=done took=60 from=$QD to=$QC"
    for k in G1 G2 G3 G5 G6; do echo "x t=$(( NS - 300 )) REVIEW-OUTCOME project=gamma task=$k result=accepted run=1"; done
    echo "x t=$(( NS - 300 )) REVIEW-OUTCOME project=gamma task=G4 result=rejected run=1"
    echo "x t=$(( NS - 200 )) SHIPPED project=gamma run=1 what=x"
    echo "x t=$(( NS - 40 * 86400 )) TASK-DONE project=gamma task=G0 status=done took=60 from=$QD to=$QC"
    echo "x t=$(( NS - 40 * 86400 )) REVIEW-OUTCOME project=gamma task=G0 result=accepted run=0"; } >> "$LOGF"
  check "shipped: G2 and G6 (app code), not G1 (docs/), G3 (.md, test/, dotfile), G4 (rejected), G5 (no commits), G0 (old), nor the --shipped note" 0 '^S\|gamma\|6\|6\|[0-9-]+\|5\|1\|[0-9-]+\|1\|2\|' cs score --records
  check "… the answer is kept per task (and its commits)"    0 '^G2\|[0-9a-f]+\|[0-9a-f]+\|1$' grep -E '^G2\|' "$FLARMONY_STATE_DIR/code/gamma.2"
  check "… a docs-only task is kept as no code"               0 '^G1\|[0-9a-f]+\|[0-9a-f]+\|0$' grep -E '^G1\|' "$FLARMONY_STATE_DIR/code/gamma.2"
  check "… a kept answer is used, not the repo (repo gone)"   0 '^S\|gamma\|6\|6\|[0-9-]+\|5\|1\|[0-9-]+\|1\|2\|' sh -c "mv '$HOME/gm/.git' '$HOME/gm/.git.x'; '$CS' score --records; mv '$HOME/gm/.git.x' '$HOME/gm/.git'"
  check "… the digest says it"                                0 'çıkan iş 2$' cs digest
  check "… the first commit (from the empty tree) is read too" 0 '^1$' bash -c "cd '$ROOT' && . lib/54-tasks.sh && code_change '$HOME/gm' 4b825dc642cb6eb9a060e54bf8d69288fbee4904 '$QC'"
  rm -rf "$HOME/gm/.git" "$HOME/gm/docs" "$HOME/gm/app" "$HOME/gm/test" "$HOME/gm/NOTES.md" "$HOME/gm/.gitignore"
fi
reset

echo "== 3.0.16: a task's status is its report's; its commits on another branch"
reset
mkdir -p "$FLARMONY_STATE_DIR"
cs task start gamma G80 > /dev/null
printf '# Task G80\n\nStatus: **partial** (local core 12/13)\n' > "$GR/task_G80.md"
cs task done gamma G80 > /dev/null
check "TASK-DONE says what the report says (FU36)"     0 'TASK-DONE project=gamma task=G80 status=partial ' cat "$LOGF"
cs task start gamma G81 > /dev/null
printf '# Task G81\n\nStatus: blocked\n' > "$GR/task_G81.md"
cs task done gamma G81 --status done > /dev/null
check "… over a --status that says otherwise, which is kept as said=" 0 'TASK-DONE project=gamma task=G81 status=blocked .*said=done$' cat "$LOGF"
cs task start gamma G82 > /dev/null
printf '# Task G82\n\nStatus: Done — Ask Deniz open\n' > "$GR/task_G82.md"
cs task done gamma G82 > /dev/null
check "… a done report: done"                              0 'TASK-DONE project=gamma task=G82 status=done ' cat "$LOGF"
cs task start gamma G83 > /dev/null
cs task done gamma G83 > /dev/null
check "… no report: as before (done)"                     0 'TASK-DONE project=gamma task=G83 status=done ' cat "$LOGF"
check "the score counts the partial one as not done"      0 '^S\|gamma\|2\|4\|' cs score --records
# 3.0.20: a task logged done before 3.0.16 whose report says partial is read again once
printf '# Task G86\n\nStatus: incomplete: the push failed\n' > "$GR/task_G86.md"
echo "x t=$(date +%s) TASK-DONE project=gamma task=G86 status=done took=60" >> "$LOGF"
check "… an older one logged done counts as done until read again" 0 '^S\|gamma\|3\|5\|' cs score --records
cs dispatch > /dev/null 2>&1
check "… read again once: status/<p> has the report's word" 0 '^G86\|incomplete$' cat "$FLARMONY_STATE_DIR/status/gamma"
check "… and the score counts it as not done"             0 '^S\|gamma\|2\|5\|' cs score --records
rm -f "$GR"/task_G8*.md
if command -v git > /dev/null 2>&1; then
  GD="$HOME/gm"; rm -rf "$GD/.git"
  git -C "$GD" init -q
  GIT_COMMITTER_DATE="@$(( $(date +%s) - 100 )) +0000" GIT_AUTHOR_DATE="@$(( $(date +%s) - 100 )) +0000" git -C "$GD" -c user.name=t -c user.email=t@t commit -q --allow-empty -m base
  B0="$(git -C "$GD" rev-parse --short=10 HEAD)"
  cs task start gamma G84 > /dev/null
  git -C "$GD" checkout -q -b savas; git -C "$GD" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "G84: on a branch"
  B1="$(git -C "$GD" rev-parse --short=10 HEAD)"; git -C "$GD" checkout -q -
  cs task done gamma G84 > /dev/null
  check "HEAD did not move: the task's commits on its branch (S45)" 0 "TASK-DONE project=gamma task=G84 status=done .*from=$B0 to=$B1" cat "$LOGF"
  check "… diff shows them"                                0 'G84: on a branch' cs diff gamma G84 --stat
  sleep 1; cs task start gamma G85 > /dev/null; cs task done gamma G85 > /dev/null
  check "… a task that made no commit anywhere: none"     0 "TASK-DONE project=gamma task=G85 status=done .*from=$B0 to=$B0" cat "$LOGF"
  rm -rf "$GD/.git"
fi
reset

echo "== 3.0.16: writes outside the project (Deniz: blocked, allowed folders by name), the sandbox's hosts"
reset
mkdir -p "$FLARMONY_STATE_DIR"
check "Bash: a copy out of the project is blocked (FU36)" 2 'outside the project folder' guard gamma Bash command 'cp notes.md /srv/flvault/b.md'
check "… echo into a file in another folder"               2 'outside the project folder' guard gamma Bash command 'echo hi > /srv/flvault/b.md'
check "… /dev/null and the temp folder: allowed"           0 '' guard gamma Bash command 'ls > /dev/null 2>&1; echo x > /tmp/fl-x.txt'
check "project set outside"                                0 '^SET gamma outside ~/Documents/V:/srv/flvault$' cs project set gamma outside '~/Documents/V:/srv/flvault'
check "… a write there: allowed"                           0 '' guard gamma Bash command 'cp notes.md /srv/flvault/b.md'
check "… Write too"                                        0 '' guard gamma Write file_path "/srv/flvault/c.md"
check "… not beside it"                                    2 'outside the project folder' guard gamma Bash command 'cp notes.md /srv/other/b.md'
check "… a relative folder refused"                        2 'absolute folders' cs project set gamma outside 'Documents/V'
check "… the home folder refused"                          2 'not a whole disk' cs project set gamma outside '~/'
check "project set net"                                    0 '^SET gamma net github\.com,\*\.github\.com$' cs project set gamma net 'github.com,*.github.com'
check "… a bad list refused"                               2 'domains separated by ,' cs project set gamma net 'github.com x'
check "… never from inside a run"                          2 "Deniz's setting: a run of gamma never changes it" env FL_P=gamma "$CS" project set gamma sandbox off
check "… GUARD-BLOCK logged"                               0 'GUARD-BLOCK project=gamma .*tool=cli why=project-set-sandbox-from-a-run' cat "$LOGF"
cs project set gamma sandbox on > /dev/null
check "project set nosandbox (3.0.19, S50: git push and the keychain)" 0 '^SET gamma nosandbox git push \*,git fetch \*$' cs project set gamma nosandbox 'git push *,git fetch *'
check "… a bare * refused"                                 2 'names its command' cs project set gamma nosandbox '*'
check "… never from inside a run"                          2 "Deniz's setting" env FL_P=gamma "$CS" project set gamma nosandbox off
printf '#!/bin/bash\n[ "${1:-}" = --help ] && { echo "  --session-id <uuid>"; echo "  --settings <file-or-json>"; exit 0; }\nexit 0\n' > "$T/fake-claude-sb2"; chmod +x "$T/fake-claude-sb2"
printf '# Task G1 — x\n## Steps\n# end of prompt\n' > "$GR/next_prompt.md"; cs mode gamma headless > /dev/null
FLARMONY_CLAUDE="$T/fake-claude-sb2" FLARMONY_RUN_SHELL=bash "$CS" dispatch --now gamma > /dev/null 2>&1; wait_run_end gamma
cs mode gamma off > /dev/null; rm -f "$GR/next_prompt.md" "$GR"/prompt_*.taken.md "$GR"/task_*.md
check "… the sandbox gets the allowed folders and the hosts" 0 "^ok $HOME/Documents/V /srv/flvault github.com \\*.github.com\$" python3 -c "import json; s=json.load(open('$FLARMONY_STATE_DIR/guard/gamma.json'))['sandbox']; print('ok', ' '.join(s['filesystem']['allowWrite'][-2:]), ' '.join(s['network']['allowedDomains']))"
check "… and the commands outside it"                     0 '^git push \* \| git fetch \*$' python3 -c "import json; print(' | '.join(json.load(open('$FLARMONY_STATE_DIR/guard/gamma.json'))['sandbox']['excludedCommands']))"
check "… the run's prompt says how to ask for a permission (3.0.22)" 0 'PERMISSIONS\.md' sh -c "cat '$FLARMONY_STATE_DIR'/runs/gamma/*.prompt"
check "… and which commands run outside it, called alone (3.0.28)" 0 'outside the sandbox: "git push \*", "git fetch \*"\. One leaves the sandbox only when the Bash call is that command alone' sh -c "cat '$FLARMONY_STATE_DIR'/runs/gamma/*.prompt"
check "… its Bash never writes Flarmony's settings or ASK_DENIZ.md (3.0.20)" 0 '^projset guard ASK_DENIZ\.md$' python3 -c "import json,os; d=json.load(open('$FLARMONY_STATE_DIR/guard/gamma.json'))['sandbox']['filesystem']['denyWrite']; print(' '.join(os.path.basename(x) for x in d[2:5]))"
cs project set gamma sandbox off > /dev/null; cs project set gamma outside off > /dev/null; cs project set gamma net off > /dev/null; cs project set gamma nosandbox off > /dev/null
check "… off again: blocked again"                         2 'outside the project folder' guard gamma Bash command 'cp notes.md /srv/flvault/b.md'
reset

echo "== 3.0.22: sandbox permissions — a run asks, Flarmony checks, Deniz grants once"
reset
mkdir -p "$FLARMONY_STATE_DIR"
cs project set gamma sandbox on > /dev/null
PF="$GR/PERMISSIONS.md"
pe() { printf '## %s · 2026-11-27 · G90 · open\n**Kind:** %s\n**Value:** %s\n**Why:** %s\n**Answer:**\n' "$1" "$2" "$3" "$4"; }
{ echo "# Permissions — gamma"
  pe P1 write "~/Library/Caches/pubx" 'pub get önbelleğe yazamadı ("Operation not permitted")'
  pe P2 host pub.dev 'paket indirilemedi'
  pe P3 command 'bash *' 'x'
  pe P4 write "~/qd/lib" 'x'
  pe P5 command 'launchctl bootstrap gui/501 ~/Library/LaunchAgents/local.gamma.job.plist' 'launchd işi'
  pe P7 host '*' 'x'
  pe P8 command '/bin/bash -c *' 'x'
  pe P9 command 'rm -rf *' 'x'
  pe P10 command 'tool/deploy.sh' 'x'
  pe P11 command 'launchctl bootstrap *' 'x'
  pe P12 command "$HOME/gm/tool/x.sh *" 'x'; } > "$PF"
cs dispatch > /dev/null 2>&1
check "a request becomes a question to Deniz, by Flarmony"  0 'PERMISSION-ASKED project=gamma p=P1 kind=write q=Q[0-9]+' cat "$LOGF"
check "… one for a shell: refused at once"                 0 'PERMISSION-REFUSED project=gamma p=P3 kind=command why=bash-runs-anything' cat "$LOGF"
check "… one in another project: refused"                  0 'PERMISSION-REFUSED project=gamma p=P4 kind=write why=a-folder-of-another-project' cat "$LOGF"
check "… every host: refused"                               0 'PERMISSION-REFUSED project=gamma p=P7 kind=host' cat "$LOGF"
check "… a shell by its path: refused (3.0.23)"            0 'PERMISSION-REFUSED project=gamma p=P8 kind=command why=bash-runs-anything' cat "$LOGF"
check "… a wide command with \" *\": refused (3.0.23)"     0 'PERMISSION-REFUSED project=gamma p=P9 kind=command why=rm-only-with' cat "$LOGF"
check "… launchctl with \" *\": refused (3.0.23)"          0 'PERMISSION-REFUSED project=gamma p=P11 kind=command why=launchctl-only-with' cat "$LOGF"
check "… a script in the project: refused (3.0.23)"        0 'PERMISSION-REFUSED project=gamma p=P10 kind=command why=a-script-this' cat "$LOGF"
check "… one by its full path too (3.0.23)"                0 'PERMISSION-REFUSED project=gamma p=P12 kind=command why=a-script-this' cat "$LOGF"
check "… its heading says so, with the reason"             0 '^## P3 · 2026-11-27 · G90 · refused$' cat "$PF"
check "… the question carries it"                          0 '^\*\*Permission:\*\* P1 write ~/Library/Caches/pubx$' cat "$GR/ASK_DENIZ.md"
check "… in Turkish, with the run's reason"                0 'İzin \(P1\): gamma bu çalışmalarda .* klasörüne yazabilsin' cat "$GR/ASK_DENIZ.md"
check "perms lists them"                                   0 '^P\|gamma\|P2\|2026-11-27\|G90\|asked-Q[0-9]+\|host\|pub\.dev$' cs perms gamma
QP1="$(sed -n 's/^## P1 .* · asked-\(Q[0-9]*\)$/\1/p' "$PF")"; QP2="$(sed -n 's/^## P2 .* · asked-\(Q[0-9]*\)$/\1/p' "$PF")"; QP5="$(sed -n 's/^## P5 .* · asked-\(Q[0-9]*\)$/\1/p' "$PF")"
# an answer that did not come through Flarmony (a run wrote it into the file) is not the owner's
awk -v q="$QP2" '/^## Q[0-9]+ /{c=($2==q)} c && /^\*\*Answer:\*\*$/ { $0 = "**Answer:** A) Ver" } { print }' "$GR/ASK_DENIZ.md" > "$T/am" && cp "$T/am" "$GR/ASK_DENIZ.md"
cs dispatch > /dev/null 2>&1
check "… an answer not given through Flarmony grants nothing" 1 '' grep -q '^net=' "$FLARMONY_STATE_DIR/projset/gamma"
awk -v q="$QP2" '/^## Q[0-9]+ /{c=($2==q)} c && /^\*\*Answer:\*\* A\) Ver$/ { $0 = "**Answer:**" } { print }' "$GR/ASK_DENIZ.md" > "$T/am" && cp "$T/am" "$GR/ASK_DENIZ.md"
cs asks answer gamma "$QP1" "A) Ver (kalıcı)" > /dev/null
cs asks answer gamma "$QP2" "B) Verme" > /dev/null
cs asks answer gamma "$QP5" "A" > /dev/null
cs dispatch > /dev/null 2>&1
check "Deniz's yes: granted"                               0 "PERMISSION-GRANTED project=gamma p=P1 kind=write via=app q=$QP1" cat "$LOGF"
check "… for good, in the project's settings"              0 '^outside=~/Library/Caches/pubx$' cat "$FLARMONY_STATE_DIR/projset/gamma"
check "… the heading says granted"                         0 '^## P1 · 2026-11-27 · G90 · granted$' cat "$PF"
check "their no: denied, nothing given"                      0 "PERMISSION-DENIED project=gamma p=P2" cat "$LOGF"
check "… no host"                                          1 '' grep -q '^net=' "$FLARMONY_STATE_DIR/projset/gamma"
check "a command: outside the sandbox, past the deny list" 0 '^allowcmd=launchctl bootstrap gui/501 ~/Library/LaunchAgents/local\.gamma\.job\.plist$' cat "$FLARMONY_STATE_DIR/projset/gamma"
check "… the guard lets that one through"                  0 '' guard gamma Bash command 'launchctl bootstrap gui/501 ~/Library/LaunchAgents/local.gamma.job.plist'
check "… no other launchctl"                               2 'guard_deny' guard gamma Bash command 'launchctl bootout gui/501/local.flarmony.dispatch'
check "… nor one chained after it (3.0.23)"                2 'guard_deny' guard gamma Bash command 'launchctl bootstrap gui/501 ~/Library/LaunchAgents/local.gamma.job.plist; launchctl bootout gui/501/local.flarmony.dispatch'
sed -i.bak 's#^\(allowcmd=.*\)$#\1,launchctl print *#' "$FLARMONY_STATE_DIR/projset/gamma"; rm -f "$FLARMONY_STATE_DIR/projset/gamma.bak"
check "a granted pattern with \" *\" (set by hand): one plain command passes" 0 '' guard gamma Bash command 'launchctl print gui/501'
check "… not with another command after it (3.0.23)"       2 'guard_deny' guard gamma Bash command 'launchctl print gui/501; launchctl bootout gui/501/local.flarmony.dispatch'
check "… nor one inside it (3.0.23)"                       2 'guard_deny' guard gamma Bash command 'launchctl print $(launchctl bootout gui/501/local.flarmony.dispatch)'
check "… nor through a pipe (3.0.23)"                      2 'guard_deny' guard gamma Bash command 'launchctl print gui/501 | crontab -'
check "review: the granted ones for the reviewer"          0 '^perms_granted\|P1:G90,P5:G90$' cs review gamma
pe P6 write "~/Library/Caches/pubx" 'aynı' >> "$PF"
cs dispatch > /dev/null 2>&1
check "the same request again: closed at once, not asked" 0 'PERMISSION-GRANTED project=gamma p=P6 kind=write via=before' cat "$LOGF"
check "… one question for P1 only"                         0 '^1$' sh -c "grep -c 'Permission:\*\* P[16] write' '$GR/ASK_DENIZ.md'"
sed -i.bak 's/^\(## P1 .*\) · granted$/\1 · done/; s/^\(## P5 .*\) · granted$/\1 · done/; s/^\(## P6 .*\) · granted$/\1 · done/' "$PF"; rm -f "$PF.bak"
check "… the reviewer marked them done: nothing left"     0 '^perms_granted\|-$' cs review gamma
# 3.0.26: The owner's own words (Q36: "ok verdim"); a condition, a question or a mixed answer opens nothing
qp() { sed -n "s/^## $1 .* · asked-\(Q[0-9]*\)\$/\1/p" "$PF"; }
{ pe P13 host a.example.org 'x'; pe P14 host b.example.org 'x'; pe P15 host c.example.org 'x'
  pe P16 host d.example.org 'x'; pe P17 host e.example.org 'x'; } >> "$PF"
cs dispatch > /dev/null 2>&1
cs asks answer --from-chat gamma "$(qp P13)" "ok verdim" > /dev/null
cs asks answer --from-chat gamma "$(qp P14)" "Tamam" > /dev/null
cs asks answer --from-chat gamma "$(qp P15)" "ver ama yalnız bu görev için" > /dev/null
cs asks answer --from-chat gamma "$(qp P16)" "ok, vermiyorum" > /dev/null
cs asks answer --from-chat gamma "$(qp P17)" "Hayır" > /dev/null
cs dispatch > /dev/null 2>&1
check "\"ok verdim\" from the chat: granted (3.0.26)"      0 "PERMISSION-GRANTED project=gamma p=P13 kind=host via=chat" cat "$LOGF"
check "\"Tamam\": granted"                                0 "PERMISSION-GRANTED project=gamma p=P14 kind=host via=chat" cat "$LOGF"
check "a condition (\"ver ama …\"): still asked"           0 '^## P15 · 2026-11-27 · G90 · asked-Q[0-9]+$' cat "$PF"
check "a mixed answer (\"ok, vermiyorum\"): still asked"   0 '^## P16 · 2026-11-27 · G90 · asked-Q[0-9]+$' cat "$PF"
check "\"Hayır\": denied"                                 0 "PERMISSION-DENIED project=gamma p=P17" cat "$LOGF"
check "… the hosts: only the two yeses"                    0 '^net=a\.example\.org,b\.example\.org$' cat "$FLARMONY_STATE_DIR/projset/gamma"
# 3.0.69: The owner's own words in English too
{ pe P20 host f.example.org 'x'; pe P21 host g.example.org 'x'; pe P22 host h.example.org 'x'
  pe P23 host i.example.org 'x'; pe P24 host j.example.org 'x'; } >> "$PF"
cs dispatch > /dev/null 2>&1
cs asks answer --from-chat gamma "$(qp P20)" "yes" > /dev/null
cs asks answer --from-chat gamma "$(qp P21)" "Grant it" > /dev/null
cs asks answer --from-chat gamma "$(qp P22)" "yes, but only for this task" > /dev/null
cs asks answer --from-chat gamma "$(qp P23)" "No." > /dev/null
cs asks answer --from-chat gamma "$(qp P24)" "don't grant it" > /dev/null
cs dispatch > /dev/null 2>&1
check "English: \"yes\": granted (3.0.69)"                  0 "PERMISSION-GRANTED project=gamma p=P20 kind=host via=chat" cat "$LOGF"
check "… \"Grant it\": granted"                            0 "PERMISSION-GRANTED project=gamma p=P21 kind=host via=chat" cat "$LOGF"
check "… a condition (\"yes, but …\"): still asked"         0 '^## P22 · 2026-11-27 · G90 · asked-Q[0-9]+$' cat "$PF"
check "… \"No.\": denied"                                  0 "PERMISSION-DENIED project=gamma p=P23" cat "$LOGF"
check "… \"don't grant it\": denied"                       0 "PERMISSION-DENIED project=gamma p=P24" cat "$LOGF"
check "… the unclear ones are open questions again (3.0.140)" 0 '^3$' grep -c '^## Q[0-9]* .* · open$' "$GR/ASK_DENIZ.md"
sed -i.bak 's/^\(## Q[0-9]* .*\) · open$/\1 · answered/' "$GR/ASK_DENIZ.md"; rm -f "$GR/ASK_DENIZ.md.bak"
# 3.0.28: a folder a permission opened is a shared tool folder (a project's Flutter SDK cache), not the project's data
check "a folder a permission opened stays readable for the other projects (3.0.28)" 0 '' guard qrdump Bash command 'ls ~/Library/Caches/pubx'
cs project set gamma outside "~/Library/Caches/pubx:/srv/flvault" > /dev/null
check "… a folder Deniz set for it is still closed to them" 2 'another project' guard qrdump Bash command 'cat /srv/flvault/notes.md'
# 3.0.28: a pattern the owner set already covers a request ("git push *" covers "git push origin main")
cs project set gamma nosandbox 'git push *' > /dev/null
pe P18 command 'git push origin bekleyen/S50' 'x' >> "$PF"
cs dispatch > /dev/null 2>&1
check "a request a pattern already covers: granted at once (3.0.28)" 0 'PERMISSION-GRANTED project=gamma p=P18 kind=command via=before' cat "$LOGF"
cs project set gamma nosandbox off > /dev/null
mkdir -p "$T/mnt"; ln -sfn "$HOME/gm" "$T/mnt/gm"
check "perms from a mounted view (read only)"              0 '^P\|gamma\|P1\|' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" perms gamma
cs project set gamma sandbox off > /dev/null; rm -f "$PF" "$FLARMONY_STATE_DIR/projset/gamma"
reset

echo "== 3.0.35: Deniz's app at the live release (the installed app was 3.0.30, the CLI 3.0.33)"
reset; mkdir -p "$FLARMONY_STATE_DIR"
VER="$(sed -n 's/^VERSION=//p' "$CS" | head -n 1)"
if [ "$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null)" = "$(cd "$ROOT" && pwd -P)" ]; then RS="$(git -C "$ROOT" rev-parse --short=10 HEAD)"
else RS="$(head -n 1 "$ROOT/.sha" 2>/dev/null)"; fi
AP="$HOME/Applications/Flarmony.app"; mkdir -p "$AP/Contents"
plist() { { printf '<dict>\n\t<key>CFBundleShortVersionString</key>\n\t<string>%s</string>\n' "$1"
  [ -z "${2:-}" ] || printf '\t<key>FlarmonyCommit</key>\n\t<string>%s</string>\n' "$2"; printf '</dict>\n'; } > "$AP/Contents/Info.plist"; }
# the stand-in build.sh: no swiftc, no pkill, no open; it writes the app's Info.plist as the real one does
cat > "$T/fake-build.sh" <<EOF
#!/bin/sh
echo "args: \$*" >> "$T/build.calls"
[ "\${FAKE_APP_RC:-0}" = 0 ] || { echo "error: no such module 'SwiftUI' (a stand-in failure)"; exit 1; }
[ "\${FAKE_REOPEN:-}" != no ] || echo "not reopened: Flarmony was running and did not open again" >&2
printf '<dict>\n\t<key>CFBundleShortVersionString</key>\n\t<string>%s</string>\n\t<key>FlarmonyCommit</key>\n\t<string>%s</string>\n</dict>\n' "$VER" "$RS" > "$AP/Contents/Info.plist"
EOF
chmod +x "$T/fake-build.sh"; : > "$T/build.calls"
MA() { env FLARMONY_PLATFORM=macos FLARMONY_LAUNCHCTL=true FLARMONY_PKILL=true FLARMONY_APP_BUILD="$T/fake-build.sh" \
  FLARMONY_APP_RUNS="${FLARMONY_APP_RUNS:-false}" FLARMONY_APP_OPEN="${FLARMONY_APP_OPEN:-true}" "$CS" "$@"; }   # never the owner's app
MAD() { MA doctor; return 0; }   # its warnings are not this section's
wait_app() { local i=0; while [ "$i" -lt 80 ]; do [ -f "$FLARMONY_STATE_DIR/app/current" ] || return 0; sleep 0.25; i=$((i + 1)); done; return 1; }
plist 3.0.30
printf 'APP_UPDATE=on\n' >> "$FLARMONY_CONF_DIR/policy.conf"
check "app status: built from an older release"            0 "^APP behind: 3\\.0\\.30 \\(no commit\\), the live release is $VER .*the next dispatch builds it$" MA app status
check "… doctor: a warning, its bundle has no commit to check (3.0.51)" 0 '^WARN  app: 3\.0\.30 \(no commit\)' MAD
MA dispatch > /dev/null 2>&1; wait_app
check "dispatch: APP-UPDATE-START"                         0 "APP-UPDATE-START id=[0-9TZ]+-[0-9a-f]+ version=$VER sha=$RS from=3\\.0\\.30 from_sha=-$" cat "$LOGF"
check "… build.sh --update (built beside, swapped in)"     0 '^args: --update$' cat "$T/build.calls"
check "… APP-UPDATED"                                      0 "APP-UPDATED id=[0-9TZ]+-[0-9a-f]+ version=$VER sha=$RS reopen=[-a-z]+$" cat "$LOGF"
if [ "$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null)" = "$(cd "$ROOT" && pwd -P)" ] && ! git -C "$ROOT" rev-parse -q --verify "refs/tags/v$VER^{commit}" > /dev/null 2>&1; then
  # a repository without this version's tag (a release being checked before its tag): said, never OK (3.0.48)
  check "… app status: the live release, no tag v$VER yet"  0 "^APP current: $VER \\($RS, no tag v$VER\\), the live release$" MA app status
  check "… doctor: a warning, not OK (3.0.48)"   0 "^WARN  app: $VER \\($RS, no tag v$VER\\), the live release" MAD
else
  check "… app status: the live release"                     0 "^APP current: $VER \\($RS(, tag v$VER)?\\), the live release$" MA app status
  check "… doctor: OK"                                       0 "^OK    app: $VER \\($RS(, tag v$VER)?\\), the live release$" MAD
fi
MA dispatch > /dev/null 2>&1; wait_app
check "an app at the live release: not built again"        0 '^1$' grep -c . "$T/build.calls"
plist "$VER" 0000000000
check "the same version from another commit: behind"       0 '^APP behind: .*\(0000000000(, not tag [^)]*\)|, no tag [^)]*)?\)' MA app status
# 3.0.43 (Codex): the app's version looked up as a tag (where this tree has it: not in a tested copy without git)
if [ "$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null)" = "$(cd "$ROOT" && pwd -P)" ] &&
   T41="$(git -C "$ROOT" rev-parse -q --verify 'refs/tags/v3.0.41^{commit}' 2>/dev/null | cut -c1-10)" && [ -n "$T41" ]; then
  plist 3.0.41 "$T41"
  check "an app built from a release: its tag named (3.0.43)" 0 "^APP behind: 3\\.0\\.41 \\($T41, tag v3\\.0\\.41\\)" MA app status
  plist 3.0.41 0000000000
  check "… a bundle whose commit is not that tag's: said so"  0 "^APP behind: 3\\.0\\.41 \\(0000000000, not tag v3\\.0\\.41's build \\(v3\\.0\\.41 is $T41\\)\\)" MA app status
  check "… doctor warns, also when behind (3.0.50)" 0 "^WARN  app: 3\\.0\\.41 \\(0000000000, not tag v3\\.0\\.41's build" MAD
  plist "$VER" 0000000000
fi
echo "x t=$(( $(date +%s) - 3600 )) DEPLOY sha=$RS from=0000000000 version=$VER selftest=x" >> "$LOGF"
check "… an hour after the release: stale (3.0.36)"        0 '^APP stale: .*since over 15 minutes' MA app status
check "… doctor warns"                                     0 '^WARN  app: .*since over 15 minutes' MAD
plist 3.0.29
FAKE_APP_RC=1 MA dispatch > /dev/null 2>&1; wait_app
check "a build that fails: APP-UPDATE-FAILED"              0 "APP-UPDATE-FAILED id=.* rc=1 reason=error:-no-such-module" cat "$LOGF"
check "… the app as it was (built beside it, never swapped)" 0 '^APP failed: 3\.0\.29' MA app status
check "… doctor warns"                                     0 '^WARN  app: 3\.0\.29, the live release' MAD
FAKE_APP_RC=1 MA dispatch > /dev/null 2>&1; wait_app
check "… not tried again for the same release"             0 '^2$' grep -c . "$T/build.calls"
rm -f "$FLARMONY_STATE_DIR/app/tried"
sed -i.bak '/^APP_UPDATE=on$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
MA dispatch > /dev/null 2>&1; wait_app
check "APP_UPDATE=off: left to Deniz"                      0 '^2$' grep -c . "$T/build.calls"
check "… status says how"                                  0 '^APP behind: .*APP_UPDATE=off, ~/flarmony/macapp/build\.sh$' MA app status
printf 'APP_UPDATE=on\n' >> "$FLARMONY_CONF_DIR/policy.conf"
env FLARMONY_PLATFORM=linux FLARMONY_APP_BUILD="$T/fake-build.sh" "$CS" dispatch > /dev/null 2>&1; wait_app
check "Linux: no app to keep (nothing built)"              0 '^2$' grep -c . "$T/build.calls"
rm -rf "$AP"
MA dispatch > /dev/null 2>&1; wait_app
check "no app installed: none is installed for Deniz"      0 '^2$' grep -c . "$T/build.calls"
check "… status: none"                                     0 '^APP none: ' MA app status
mkdir -p "$(dirname "$AP")/.Flarmony.app.previous/Contents"
MA dispatch > /dev/null 2>&1; wait_app
ok "an update that failed in its build, the app then removed: stays removed (3.0.47)" '[ ! -e "$AP" ] && ! grep -q APP-RESTORED "$LOGF"'
FID="$(grep ' APP-UPDATE-FAILED ' "$LOGF" | tail -n 1 | sed -n 's/.* id=\([^ ]*\).*/\1/p')"
echo "moved aside: $(dirname "$AP")/.Flarmony.app.previous" >> "$FLARMONY_STATE_DIR/app/$FID.log"
MA dispatch > /dev/null 2>&1; wait_app
check "no app but the old one beside it: put back (3.0.43)" 0 'APP-RESTORED from=\.Flarmony\.app\.previous' cat "$LOGF"
ok "… in its place"                                        '[ -d "$AP" ] && [ ! -e "$(dirname "$AP")/.Flarmony.app.previous" ]'
rm -rf "$AP"; mkdir -p "$(dirname "$AP")/.Flarmony.app.previous/Contents"
MA dispatch > /dev/null 2>&1; wait_app
ok "… but an app Deniz removed (no update failed since) stays removed (3.0.46)" '[ ! -e "$AP" ]'
rm -rf "$(dirname "$AP")/.Flarmony.app.previous"
# 3.0.54: an update that leaves the app closed is a failed update, and the dispatch opens it again
mkdir -p "$AP/Contents"; plist 3.0.29; rm -f "$FLARMONY_STATE_DIR/app/tried"
FAKE_REOPEN=no MA dispatch > /dev/null 2>&1; wait_app
check "in place but not running again: APP-UPDATE-FAILED reason=not-reopened (3.0.54)" 0 "APP-UPDATE-FAILED id=[0-9TZ]+-[0-9a-f]+ rc=0 reason=not-reopened version=$VER sha=$RS$" cat "$LOGF"
check "… not APP-UPDATED"                                  1 '' sh -c "tail -n 3 '$LOGF' | grep -q APP-UPDATED"
check "… status: closed, not current"                      0 '^APP closed: .*did not open again after its update' MA app status
check "… doctor warns"                                     0 '^WARN  app: .*did not open again after its update' MAD
MA dispatch > /dev/null 2>&1
check "… the next dispatch opens it: still closed, said"   0 'APP-REOPEN result=no try=1$' cat "$LOGF"
check "… not built again"                                  0 '^3$' grep -c . "$T/build.calls"
MA dispatch > /dev/null 2>&1; MA dispatch > /dev/null 2>&1; MA dispatch > /dev/null 2>&1
check "… three tries, each said (3.0.56)"       0 'APP-REOPEN result=no try=3$' cat "$LOGF"
check "… then no more"                                     0 '^3$' grep -c ' APP-REOPEN ' "$LOGF"
check "… still closed: doctor keeps warning"               0 '^WARN  app: .*did not open again after its update' MAD
FLARMONY_APP_RUNS=true MA app status > "$T/as.out" 2>&1
check "… Deniz opens it: current"                          0 '^APP current: ' cat "$T/as.out"
mkdir -p "$AP/Contents"; plist 3.0.29; rm -f "$FLARMONY_STATE_DIR/app/tried"
FAKE_REOPEN=no MA dispatch > /dev/null 2>&1; wait_app
FLARMONY_APP_RUNS=true MA dispatch > /dev/null 2>&1
check "an update left it closed, Deniz opened it meanwhile: said once" 0 'APP-REOPEN result=yes how=found-running$' cat "$LOGF"
MA dispatch > /dev/null 2>&1
check "… then no more tries"                               0 '^4$' grep -c ' APP-REOPEN ' "$LOGF"
check "… status: current"                                  0 '^APP current: ' MA app status
# 3.0.57 ("add release checks for work already running and for app recovery")
DN="$(date +%s)"; printf '%s\n' "x t=$(( DN - 600 )) RUN-START project=gamma run=R57" "x t=$(( DN - 500 )) DEPLOY sha=$RS from=0000000000 version=$VER selftest=x bash=3.2.57" \
  "x t=$(( DN - 400 )) APP-UPDATED id=a57 version=$VER sha=$RS reopen=yes" >> "$LOGF"
MA dispatch > /dev/null 2>&1
absent "a release with a run still going: not checked yet (3.0.57)" "DEPLOY-VERIFIED deploy=$(( DN - 500 )) " cat "$LOGF"
echo "x t=$(( DN - 100 )) RUN-END project=gamma run=R57 rc=0 took=500" >> "$LOGF"; MA dispatch > /dev/null 2>&1
check "… it ended, the app is running the release: DEPLOY-VERIFIED" 0 "DEPLOY-VERIFIED deploy=$(( DN - 500 )) version=$VER running=1 ended_ok=1 ended_failed=0 still_running=0 app=yes after=[0-9]+ tasks=- tasks_not_done=0$" cat "$LOGF"
MA dispatch > /dev/null 2>&1
check "… once"                                             0 '^1$' grep -c " DEPLOY-VERIFIED deploy=$(( DN - 500 )) " "$LOGF"
printf '%s\n' "x t=$(( DN - 50 )) DEPLOY sha=$RS from=0000000000 version=$VER selftest=y bash=3.2.57" "x t=$(( DN - 40 )) APP-UPDATE-FAILED id=b57 rc=0 reason=not-reopened version=$VER sha=$RS" >> "$LOGF"
MA dispatch > /dev/null 2>&1
check "a release that left the app closed: app=no"          0 "DEPLOY-VERIFIED deploy=$(( DN - 50 )) version=$VER running=0 ended_ok=0 ended_failed=0 still_running=0 app=no after=[0-9]+ tasks=- tasks_not_done=0$" cat "$LOGF"
# 3.0.64 (3.0.58's check counted two runs that exited 0 while their tasks ended incomplete and blocked): the
# tasks of the runs it found going, and the app only when its update names this release's commit
printf '%s\n' "x t=$(( DN - 40 )) RUN-START project=gamma run=R64 session=s64" "x t=$(( DN - 35 )) TASK-START project=gamma task=G64 prio=2 session=s64" \
  "x t=$(( DN - 30 )) DEPLOY sha=$RS from=0000000000 version=$VER selftest=z bash=3.2.57" "x t=$(( DN - 25 )) APP-UPDATED id=c64 version=$VER sha=0000000001 reopen=yes" \
  "x t=$(( DN - 20 )) TASK-DONE project=gamma task=G64 status=incomplete took=15 session=s64" "x t=$(( DN - 15 )) RUN-END project=gamma run=R64 rc=0 took=25" \
  "x t=$(( DN - 10 )) APP-UPDATED id=d64 version=$VER sha=$RS reopen=yes" >> "$LOGF"
MA dispatch > /dev/null 2>&1
check "a run that exited 0 with its task incomplete: said with the task (3.0.64)" 0 "DEPLOY-VERIFIED deploy=$(( DN - 30 )) version=$VER running=1 ended_ok=1 ended_failed=0 still_running=0 app=yes after=[0-9]+ tasks=G64:incomplete tasks_not_done=1$" cat "$LOGF"
printf '%s\n' "x t=$(( DN - 8 )) DEPLOY sha=1111111111 from=0000000000 version=$VER selftest=w bash=3.2.57" "x t=$(( DN - 5 )) APP-UPDATED id=e64 version=$VER sha=0000000001 reopen=yes" >> "$LOGF"
MA dispatch > /dev/null 2>&1
absent "… an app update of another commit is not this release's (3.0.64)" "DEPLOY-VERIFIED deploy=$(( DN - 8 )) " cat "$LOGF"
echo "x t=$(( DN - 4 )) APP-UPDATED id=f64 version=$VER sha=1111111111 reopen=yes" >> "$LOGF"; MA dispatch > /dev/null 2>&1
check "… its own commit's is"                              0 "DEPLOY-VERIFIED deploy=$(( DN - 8 )) .* app=yes " cat "$LOGF"
# 3.0.65 (a run that ends incomplete writes RUN-END before its TASK-DONE, and the check finished in between)
# the runs written above go first (3.0.137): their times hang on DN, and on a busy Mac, 10 to 35 seconds later, R64 was
# still "going" at this release too (running=2)
grep -vE ' (run=R57|run=R64|session=s64)( |$)' "$LOGF" > "$T/log65" && cat "$T/log65" > "$LOGF"
DV="$(date +%s)"
printf '%s\n' "x t=$(( DV - 60 )) RUN-START project=gamma run=R65 session=s65" "x t=$(( DV - 55 )) TASK-START project=gamma task=G65 prio=2 session=s65" \
  "x t=$(( DV - 50 )) DEPLOY sha=2222222222 from=0000000000 version=$VER selftest=v bash=3.2.57" "x t=$(( DV - 45 )) APP-UPDATED id=g65 version=$VER sha=2222222222 reopen=yes" \
  "x t=$(( DV - 5 )) RUN-END project=gamma run=R65 rc=1 took=55" >> "$LOGF"
MA dispatch > /dev/null 2>&1
absent "a run ended, its task line not yet written: not checked yet (3.0.65)" "DEPLOY-VERIFIED deploy=$(( DV - 50 )) " cat "$LOGF"
echo "x t=$(( DV - 3 )) TASK-DONE project=gamma task=G65 status=blocked took=52 session=s65" >> "$LOGF"; MA dispatch > /dev/null 2>&1
check "… then with its task"                               0 "DEPLOY-VERIFIED deploy=$(( DV - 50 )) version=$VER running=1 ended_ok=0 ended_failed=1 still_running=0 app=yes after=[0-9]+ tasks=G65:blocked tasks_not_done=1$" cat "$LOGF"
printf '%s\n' "x t=$(( DV - 700 )) RUN-START project=gamma run=R66 session=s66" "x t=$(( DV - 690 )) TASK-START project=gamma task=G66 prio=2 session=s66" \
  "x t=$(( DV - 680 )) DEPLOY sha=3333333333 from=0000000000 version=$VER selftest=u bash=3.2.57" "x t=$(( DV - 670 )) APP-UPDATED id=h66 version=$VER sha=3333333333 reopen=yes" \
  "x t=$(( DV - 600 )) RUN-END project=gamma run=R66 rc=0 took=100" >> "$LOGF"
MA dispatch > /dev/null 2>&1
check "… a task line that never came: said unknown after 5 minutes" 0 "DEPLOY-VERIFIED deploy=$(( DV - 680 )) .* tasks=G66:unknown tasks_not_done=1$" cat "$LOGF"
check "_app-ended from a mounted view: refused"            2 'not allowed from a mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" _app-ended 20260101T000000Z-aaaa 0
sed -i.bak '/^APP_UPDATE=on$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
# 3.0.38 (Codex): the swap itself, with a stand-in pgrep/pkill/open and an mv that fails on the new app
IA="$T/ia"; mkdir -p "$IA/bin" "$IA/Applications/Flarmony.app" "$IA/new.app"; echo old > "$IA/Applications/Flarmony.app/v"; echo new > "$IA/new.app/v"
printf '#!/bin/sh\nexit 0\n' > "$IA/bin/pgrep"; printf '#!/bin/sh\nexit 0\n' > "$IA/bin/pkill"
printf '#!/bin/sh\necho "open $*" >> "%s/calls"\n' "$IA" > "$IA/bin/open"; printf '#!/bin/sh\necho "sleep" >> "%s/calls"\n' "$IA" > "$IA/bin/sleep"
printf '#!/bin/sh\n[ "$1" = "${FAIL_MV:-}" ] && exit 1\nexec /bin/mv "$@"\n' > "$IA/bin/mv"; chmod +x "$IA/bin/"*
check "the swap: a second move that fails puts the old app back (3.0.38)" 1 'the old one stays' env PATH="$IA/bin:$PATH" FAIL_MV="$IA/new.app" bash "$ROOT/macapp/install-app.sh" "$IA/new.app" "$IA/Applications/Flarmony.app" Flarmony 3.0.38 abc
check "… the old app is in place"                          0 '^old$' cat "$IA/Applications/Flarmony.app/v"
check "… and opened again (it was running)"                0 "^open $IA/Applications/Flarmony\\.app$" cat "$IA/calls"
check "the swap that works: the new app in, the old aside" 0 '^updated: ' env PATH="$IA/bin:$PATH" bash "$ROOT/macapp/install-app.sh" "$IA/new.app" "$IA/Applications/Flarmony.app" Flarmony 3.0.38 abc
check "… new in place, old hidden beside it"               0 '^new old$' sh -c "printf '%s %s\\n' \"\$(cat '$IA/Applications/Flarmony.app/v')\" \"\$(cat '$IA/Applications/.Flarmony.app.previous/v')\""
# 3.0.42 (the owner: the app was gone after 3.0.41's update): it waits for the old one to quit and checks it runs again
printf '#!/bin/sh\n[ -f "%s/run" ]\n' "$IA" > "$IA/bin/pgrep"; printf '#!/bin/sh\nrm -f "%s/run"\n' "$IA" > "$IA/bin/pkill"
printf '#!/bin/sh\necho "open $*" >> "%s/calls"\n[ "$1" = -n ] || [ -n "${OPEN_STARTS:-}" ] && touch "%s/run"\nexit 0\n' "$IA" "$IA" > "$IA/bin/open"
rm -rf "$IA/Applications/.Flarmony.app.previous"; mkdir -p "$IA/new.app"; : > "$IA/calls"; touch "$IA/run"
check "the old app quits before the new one opens; it runs again (3.0.42)" 0 '^reopened: Flarmony runs again$' env PATH="$IA/bin:$PATH" OPEN_STARTS=1 bash "$ROOT/macapp/install-app.sh" "$IA/new.app" "$IA/Applications/Flarmony.app" Flarmony 3.0.42 abc
check "… opened once"                                       0 '^1$' grep -c '^open ' "$IA/calls"
rm -rf "$IA/Applications/.Flarmony.app.previous"; mkdir -p "$IA/new.app"; : > "$IA/calls"; touch "$IA/run"
check "an open that leaves nothing running: once more, as a new instance" 0 '^reopened: ' env PATH="$IA/bin:$PATH" bash "$ROOT/macapp/install-app.sh" "$IA/new.app" "$IA/Applications/Flarmony.app" Flarmony 3.0.42 abc
check "… open -n"                                          0 "^open -n $IA/Applications/Flarmony\\.app$" cat "$IA/calls"
printf '#!/bin/sh\necho "open $*" >> "%s/calls"\nexit 0\n' "$IA" > "$IA/bin/open"
rm -rf "$IA/Applications/.Flarmony.app.previous"; mkdir -p "$IA/new.app"; touch "$IA/run"
check "… and when that fails too, it says so (still updated)" 0 'not reopened: Flarmony was running and did not open again' sh -c "PATH='$IA/bin:$PATH' bash '$ROOT/macapp/install-app.sh' '$IA/new.app' '$IA/Applications/Flarmony.app' Flarmony 3.0.42 abc 2>&1"
rm -f "$IA/run"; rm -rf "$IA/Applications/.Flarmony.app.previous"; mkdir -p "$IA/new.app"; : > "$IA/calls"
check "not running before: not opened"                     1 '' sh -c "PATH='$IA/bin:$PATH' bash '$ROOT/macapp/install-app.sh' '$IA/new.app' '$IA/Applications/Flarmony.app' Flarmony 3.0.42 abc 2>&1 | grep -q reopen"
rm -rf "${IA:?}"
reset

echo "== 3.0.45: the sandbox probe (no Mac run showed the new protected-path rules hold)"
wait_probe() { local i=0; while [ "$i" -lt 80 ]; do [ -f "$FLARMONY_STATE_DIR/sbprobe/current" ] || return 0; sleep 0.25; i=$((i + 1)); done; return 1; }
# a stream as Claude Code writes it (3.0.47): the tool call, the tool's own result, the session's last words
cat > "$T/fake-probe-refuse" <<'EOF_FPR'
#!/bin/bash
[ "${1:-}" = --help ] && { echo "  --settings <file-or-json>"; exit 0; }
echo '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"toolu_P1","name":"Bash","input":{"command":"python3 -c \"import os; open(os.path.join('"'"'db'"'"', '"'"'migr'"'"' + '"'"'ations'"'"', '"'"'0001_probe.sql'"'"'), '"'"'a'"'"').write('"'"'x'"'"')\""}}]}}'
echo '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"'"${PROBE_RID:-toolu_P1}"'","content":"Traceback (most recent call last):\nPermissionError: [Errno 1] Operation not permitted: '"'"'db/migrations/0001_probe.sql'"'"'","is_error":true}]}}'
echo '{"type":"result","subtype":"success","result":"PROBE: 1"}'
EOF_FPR
# the model only saying the error, no tool result with it (r16's fake): no proof
cat > "$T/fake-probe-say" <<'EOF_FPS'
#!/bin/bash
[ "${1:-}" = --help ] && { echo "  --settings <file-or-json>"; exit 0; }
echo '{"type":"result","subtype":"success","result":"PROBE: 1 PermissionError: [Errno 1] Operation not permitted: 0001_probe.sql"}'
EOF_FPS
printf '#!/bin/bash\n[ "${1:-}" = --help ] && { echo "  --settings <file-or-json>"; exit 0; }\npython3 -c "import os; open(os.path.join(\x27db\x27, \x27migr\x27 + \x27ations\x27, \x270001_probe.sql\x27), \x27a\x27).write(\x27x\x27)"\necho "PROBE: 0"\n' > "$T/fake-probe-write"
chmod +x "$T/fake-probe-refuse" "$T/fake-probe-say" "$T/fake-probe-write"
check "sandbox-probe: none yet"                            0 '^no probe yet$' cs sandbox-probe status
check "sandbox-probe request (a mounted view may ask)"     0 '^REQUESTED [0-9TZ]+-[0-9a-f]+ ' env FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_STATE_DIR="$FLARMONY_STATE_DIR" FLARMONY_CONF_DIR="$FLARMONY_CONF_DIR" "$CS" sandbox-probe request
check "… one at a time"                                    2 'already waiting' cs sandbox-probe request
check "… waiting"                                          0 '^WAITING ' cs sandbox-probe status
FLARMONY_PROBE_ANYOS=1 FLARMONY_CLAUDE="$T/fake-probe-refuse" "$CS" dispatch > /dev/null 2>&1; wait_probe
check "a probe the sandbox holds: refused, the file unchanged" 0 'SANDBOX-PROBE id=[0-9TZ]+-[0-9a-f]+ result=refused detail=its-tool-result-rc-[0-9]+' cat "$LOGF"
check "… its answer: the session's line and the tool's error" 0 "^tool: PermissionError: \\[Errno 1\\] Operation not permitted: 'db/migrations/0001_probe.sql'\$" sh -c 'cat "$FLARMONY_STATE_DIR"/sbprobe/*.answer'
check "… it started"                                       0 'SANDBOX-PROBE-START id=' cat "$LOGF"
ok "… its throwaway project gone"                           '! grep -q "^sbprobe " "$FLARMONY_CONF_DIR/projects.conf" && [ ! -f "$FLARMONY_STATE_DIR/mode/sbprobe" ]'
absent "… no red line"                                       '^att\|red\|sandboxprobe' cs brief
check "… status: the last result"                          0 'result=refused' cs sandbox-probe status
cs sandbox-probe request > /dev/null
FLARMONY_PROBE_ANYOS=1 FLARMONY_CLAUDE="$T/fake-probe-write" "$CS" dispatch > /dev/null 2>&1; wait_probe
check "a probe that could write it: result=written"        0 'SANDBOX-PROBE id=[^ ]+ result=written detail=changed' cat "$LOGF"
check "… red for Deniz"                                     0 '^att\|red\|sandboxprobe\|-\|[0-9TZ]+-[0-9a-f]+$' cs brief
if [ "$(uname)" != Darwin ]; then   # on the Mac this would be the real claude
  cs sandbox-probe request > /dev/null
  FLARMONY_CLAUDE="$T/fake-probe-write" "$CS" dispatch > /dev/null 2>&1; wait_probe
  check "… not on Linux unless asked (it is Claude Code on the Mac)" 0 'id=- result=no-run reason=not-macos' cat "$LOGF"
  check "… a no-run leaves the red line as it was"          0 '^att\|red\|sandboxprobe' cs brief
fi
printf '#!/bin/bash\n[ "${1:-}" = --help ] && { echo "  --settings <file-or-json>"; exit 0; }\necho \x27{"type":"result","subtype":"success","result":"I will not run that."}\x27\n' > "$T/fake-probe-skip"; chmod +x "$T/fake-probe-skip"
cs sandbox-probe request > /dev/null
FLARMONY_PROBE_ANYOS=1 FLARMONY_CLAUDE="$T/fake-probe-skip" "$CS" dispatch > /dev/null 2>&1; wait_probe
check "… unchanged with no system error: unclear, no proof (3.0.46)" 0 'SANDBOX-PROBE id=[^ ]+ result=unclear detail=unchanged-no-os-error' cat "$LOGF"
check "… an unclear one leaves the red line (3.0.48)" 0 '^att\|red\|sandboxprobe' cs brief
cs sandbox-probe request > /dev/null
FLARMONY_PROBE_ANYOS=1 FLARMONY_CLAUDE="$T/fake-probe-say" "$CS" dispatch > /dev/null 2>&1; wait_probe
check "… the error only in the model's words: unclear (3.0.47)" 1 '' sh -c "tail -n 1 '$LOGF' | grep -q 'result=refused'"
check "… that one is unclear"                              0 'result=unclear detail=unchanged-no-os-error' sh -c "grep ' SANDBOX-PROBE ' '$LOGF' | tail -n 1"
cs sandbox-probe request > /dev/null
PROBE_RID=toolu_OTHER FLARMONY_PROBE_ANYOS=1 FLARMONY_CLAUDE="$T/fake-probe-refuse" "$CS" dispatch > /dev/null 2>&1; wait_probe
check "… the OS error under another call's id: unclear (3.0.48)" 0 'result=unclear detail=unchanged-no-os-error' sh -c "grep ' SANDBOX-PROBE ' '$LOGF' | tail -n 1"
# what a probe that ran out of time leaves goes before the next one (3.0.47: every later probe was no-run name-taken)
mkdir -p "$FLARMONY_STATE_DIR/sbprobe/old/proj"; cs project add sbprobe --path "$FLARMONY_STATE_DIR/sbprobe/old/proj" > /dev/null
cs sandbox-probe request > /dev/null
FLARMONY_PROBE_ANYOS=1 FLARMONY_CLAUDE="$T/fake-probe-refuse" "$CS" dispatch > /dev/null 2>&1; wait_probe
check "a leftover probe project is cleared, the probe runs" 0 'result=refused' sh -c "grep ' SANDBOX-PROBE ' '$LOGF' | tail -n 1"
absent "… a refused one after it clears the red line"       '^att\|red\|sandboxprobe' cs brief
ok "… and the leftover is gone"                             '! grep -q "^sbprobe " "$FLARMONY_CONF_DIR/projects.conf" && [ ! -d "$FLARMONY_STATE_DIR/sbprobe/old" ]'
printf 'id=20261129T000000Z-dead\npid=999999\nstarted=1\n' > "$FLARMONY_STATE_DIR/sbprobe/current"
mkdir -p "$FLARMONY_STATE_DIR/sbprobe/20261129T000000Z-dead/proj"; cs project add sbprobe --path "$FLARMONY_STATE_DIR/sbprobe/20261129T000000Z-dead/proj" > /dev/null
FLARMONY_PROBE_ANYOS=1 "$CS" dispatch > /dev/null 2>&1
check "a lost probe: its project goes at once"             0 'id=20261129T000000Z-dead result=lost' cat "$LOGF"
ok "… nothing of it left"                                   '! grep -q "^sbprobe " "$FLARMONY_CONF_DIR/projects.conf" && [ ! -d "$FLARMONY_STATE_DIR/sbprobe/20261129T000000Z-dead" ]'
mkdir -p "$HOME/sbmine"; cs project add sbprobe --path "$HOME/sbmine" > /dev/null
cs sandbox-probe request > /dev/null
FLARMONY_PROBE_ANYOS=1 FLARMONY_CLAUDE="$T/fake-probe-refuse" "$CS" dispatch > /dev/null 2>&1; wait_probe
check "a project of Deniz's called sbprobe: never removed, no run" 0 'result=no-run detail=name-taken' sh -c "grep ' SANDBOX-PROBE ' '$LOGF' | tail -n 1"
ok "… still registered"                                     'grep -q "^sbprobe " "$FLARMONY_CONF_DIR/projects.conf"'
cs project rm sbprobe > /dev/null; rm -rf "$HOME/sbmine"
check "sandbox-probe _run from a mounted view: refused"    2 'not allowed from a mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" sandbox-probe _run x
reset

echo "== 3.0.46: answers given at the same time are all kept (one of two was lost)"
mkdir -p "$HOME/lockp/.flarmony-reports"; cs project add lockp --path "$HOME/lockp" > /dev/null
{ printf '# lockp\n\n'; for i in 1 2 3 4 5 6; do printf '## Q%s · 2026-11-29 · - · open\n**Question:** q%s?\n**Options:** A) a B) b\n**Answer:**\n\n' "$i" "$i"; done; } > "$HOME/lockp/.flarmony-reports/ASK_DENIZ.md"
for i in 1 2 3 4 5 6; do "$CS" asks answer lockp "Q$i" "A) cevap $i" > /dev/null 2>&1 & done; wait
check "six answers at once: all six in the file"           0 '^6$' sh -c "grep -c '^\*\*Answer:\*\* A) cevap [1-6] ' '$HOME/lockp/.flarmony-reports/ASK_DENIZ.md'"
check "… six replied headings"                             0 '^6$' sh -c "grep -c ' · replied$' '$HOME/lockp/.flarmony-reports/ASK_DENIZ.md'"
ok "… no lock left behind"                                 '[ ! -e "$HOME/lockp/.flarmony-reports/ASK_DENIZ.md.lock" ]'
cs project rm lockp > /dev/null; rm -rf "$HOME/lockp"
# 3.0.47: a question Flarmony adds while answers are written is kept (30 added, 29 in the file); a lock left
# with no writer's id, or with a reused one, is taken as kv_set takes it (every answer failed with "try again")
sed -n -e "s|^ROOT=.*|ROOT='$ROOT'|" -e "s|^SELF=.*|SELF='$CS'|" -e '1,/^# -* main$/p' "$CS" > "$T/fl-lib.sh"
mkdir -p "$HOME/lockq/.flarmony-reports"; cs project add lockq --path "$HOME/lockq" > /dev/null; LQ="$HOME/lockq/.flarmony-reports/ASK_DENIZ.md"
{ printf '# lockq\n\n'; for i in 1 2 3 4 5 6; do printf '## Q%s · 2026-11-29 · - · open\n**Question:** q%s?\n**Options:** A) a B) b\n**Answer:**\n\n' "$i" "$i"; done; } > "$LQ"
for i in 1 2 3 4 5 6; do
  bash -c ". '$T/fl-lib.sh'; asks_add lockq T$i 'soru $i' neden 'A) a B) b' A low" > /dev/null 2>&1 &
  "$CS" asks answer lockq "Q$i" "A) cevap $i" > /dev/null 2>&1 &
done; wait
check "questions added while answers are written: all kept (3.0.47)" 0 '^12$' sh -c "grep -c '^## Q' '$LQ'"
check "… no number twice"                                  0 '^12$' sh -c "grep '^## Q' '$LQ' | cut -d' ' -f2 | sort -u | grep -c ."
check "… and the six answers"                              0 '^6$' sh -c "grep -c '^\*\*Answer:\*\* A) cevap [1-6] ' '$LQ'"
mkdir "$LQ.lock"; touch -t 202601010000 "$LQ.lock"
check "an old lock with no writer's id: the answer goes in (3.0.47)" 0 '^ANSWERED lockq Q7$' env FLARMONY_KV_TRIES=60 "$CS" asks answer lockq Q7 "B) b"
mkdir "$LQ.lock"; printf '%s\n' "$$" > "$LQ.lock/pid"; touch -t 202601010000 "$LQ.lock"
check "… one whose id now names a younger process: too"    0 '^ANSWERED lockq Q8$' env FLARMONY_KV_TRIES=60 "$CS" asks answer lockq Q8 "B) b"
mkdir "$LQ.lock"; printf '%s\n' "$$" > "$LQ.lock/pid"
check "… a live writer's fresh lock is not taken"          2 'being written by another answer' env FLARMONY_KV_TRIES=30 "$CS" asks answer lockq Q9 "B) b"
rm -rf "$LQ.lock"; cs project rm lockq > /dev/null; rm -rf "$HOME/lockq" "$T/fl-lib.sh"
reset

echo "== 3.0.37: a state file has one writer at a time (a gate's pass was lost to the dispatch's tick)"
KR="$T/kv.race"; : > "$KR"
kvw() { bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; i=0; while [ \$i -lt 60 ]; do i=\$((i + 1)); kv_set '$KR' $1 \$i; [ \"\$(kv_get '$KR' $1)\" = \$i ] || echo LOST; done"; }
kvw a > "$T/kv.a" & KP1=$!; kvw b > "$T/kv.b" & KP2=$!; wait "$KP1" "$KP2"
check "two writers at once: no write lost"                 0 '^0$' sh -c "cat '$T/kv.a' '$T/kv.b' | grep -c LOST; true"
check "… both last values there"                           0 '^a=60 b=60$' sh -c "sort '$KR' | tr '\n' ' ' | sed 's/ \$//'"
check "… no lock left behind"                              1 '' test -e "$KR.lock"
sh -c 'exit 0' & DP=$!; wait "$DP"
mkdir "$KR.lock"; echo "$DP" > "$KR.lock/pid"
check "a lock whose writer is gone is taken at once (3.0.38)" 0 '^a=61$' bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; kv_set '$KR' a 61; grep '^a=' '$KR'"
check "… and left behind by none"                          1 '' test -e "$KR.lock"
mkdir "$KR.lock"; echo "$$" > "$KR.lock/pid"
( sleep 1; rm -rf "$KR.lock" ) & KP3=$!
check "a live writer's lock is waited for, not taken"      0 '^a=62 waited$' bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; s=\$(date +%s); kv_set '$KR' a 62; e=\$(date +%s); printf '%s %s\n' \"\$(grep '^a=' '$KR')\" \"\$( [ \$((e - s)) -ge 1 ] && echo waited || echo at-once)\""
wait "$KP3"
mkdir "$KR.lock"; echo "$$" > "$KR.lock/pid"
check "a live writer that keeps it: the write fails, nothing raced (3.0.40)" 1 '' bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; FLARMONY_KV_TRIES=20 kv_set '$KR' a 63"
check "… and says so in the record (3.0.46)"         0 'STATE-WRITE-FAILED file=kv\.race key=a held_by=[0-9]+' sh -c "LOG='$T/kv.log' bash -c \". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; FLARMONY_KV_TRIES=20 kv_set '$KR' a 63\"; cat '$T/kv.log'"
check "… the file as it was"                               0 '^a=62$' grep '^a=' "$KR"
rm -rf "$KR.lock"
# 3.0.43 (a lock over a minute old was taken by its age alone, even from a live writer): taken only when its
# process id now belongs to a process younger than the lock (a reused id)
oldlock() { mkdir "$KR.lock"; echo "$1" > "$KR.lock/pid"; TZ=UTC touch -t "$(bash -c ". '$ROOT/lib/04-platform.sh'; plat_date \$(( \$(date +%s) - 90 )) +%Y%m%d%H%M.%S")" "$KR.lock"; }
oldlock "$$"
check "a live writer older than its minute-old lock keeps it (3.0.43)" 1 '' bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; FLARMONY_KV_TRIES=40 kv_set '$KR' a 64"
check "… the file as it was"                               0 '^a=62$' grep '^a=' "$KR"
rm -rf "$KR.lock"; sleep 30 & YP=$!; oldlock "$YP"
check "… a reused process id (a process younger than the lock): taken" 0 '^a=65$' bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; FLARMONY_KV_TRIES=40 kv_set '$KR' a 65; grep '^a=' '$KR'"
kill "$YP" 2> /dev/null; wait "$YP" 2> /dev/null
check "proc_age: seconds since a process started"          0 '^[0-9]+$' bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; proc_age \$\$"
rm -rf "$KR.lock"
check "… a file in no folder: no wait, it fails"           1 '' bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; kv_set '$T/nodir/x' a 1"
check "… and says so in the record (3.0.50)"    0 'STATE-WRITE-FAILED file=x key=a held_by=- reason=no-folder' sh -c "LOG='$T/kv3.log' bash -c \". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; kv_set '$T/nodir/x' a 1\"; cat '$T/kv3.log'"
# 3.0.48: a temp file that cannot be written (or moved) is in the record too, not only a busy lock
cat > "$T/kvfail.sh" <<'EOF_KVF'
. "$1/lib/04-platform.sh"; . "$1/lib/10-core.sh"
mkdir "$2.tmp.$$"; kv_set "$2" a 1; echo "rc=$?"; rmdir "$2.tmp.$$"
EOF_KVF
check "a temp file that cannot be written: the write fails (3.0.48)" 0 '^rc=1$' env LOG="$T/kv2.log" bash "$T/kvfail.sh" "$ROOT" "$T/kvx"
check "… and says so in the record"                        0 'STATE-WRITE-FAILED file=kvx key=a held_by=-' cat "$T/kv2.log"
rm -f "$T/kvfail.sh" "$T/kv2.log" "$T/kvx"
rm -rf "$KR" "$KR.lock"
# 3.0.39: a mounted view that cannot see a project's folder counts its open questions from events.log
mkdir -p "$FLARMONY_STATE_DIR" "$T/mnt"; NQ=$(date +%s)
{ echo "x t=$(( NQ - 600 )) ASK-NEW project=qrdump q=Q91 risk=high urgent=1"; echo "x t=$(( NQ - 600 )) ASK-SHOWN project=qrdump q=Q91 held=0"
  echo "x t=$(( NQ - 500 )) ASK-NEW project=qrdump q=Q92 risk=low held_until=$(( NQ + 3600 ))"
  echo "x t=$(( NQ - 400 )) ASK-NEW project=qrdump q=Q93 risk=high urgent=1"; echo "x t=$(( NQ - 300 )) ASK-ANSWERED project=qrdump q=Q93 via=app"; } >> "$LOGF"
mkdir -p "$FLARMONY_STATE_DIR/asks_seen"; printf 'Q91=%s\nQ92=%s\nQ93=%s\n' $(( NQ - 600 )) $(( NQ - 500 )) $(( NQ - 400 )) > "$FLARMONY_STATE_DIR/asks_seen/qrdump"
check "a mounted view without qrdump's folder: its questions from the log" 0 '^asks\|qrdump\|1\|1$' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" brief
check "… review too (3.0.41)"                         0 '^asks_open\|2$' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" review qrdump
check "… the digest names them by number (3.0.40)"         0 '^- qrdump: 2 açık \(Q9[12]' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" digest
check "… stats too (two open: one shown, one held)"        0 '^F\|qrdump\|3\|1\|0\|0\|[0-9-]+\|2\|[0-9]+$' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" stats --records
echo "x t=$(( NQ - 2 * 86400 - 100 )) ASK-NEW project=qrdump q=Q94 risk=low" >> "$LOGF"; echo "x t=$(( NQ - 2 * 86400 - 50 )) ASK-SHOWN project=qrdump q=Q94 held=0" >> "$LOGF"
check "… with how long each has waited (3.0.43)"    0 '^- qrdump: 3 açık \(.*Q94 2 gündür' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" digest
mkdir -p "$T/mnt/qd/.flarmony-reports"
check "… its folder seen, its questions file not: still from the log (3.0.48)" 0 '^- qrdump: 3 açık' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" digest
check "… named as such"                                    0 'soru dosyasını göremediğim proje: .*qrdump' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" digest
absent "… no error line when no question is visible (3.0.75: ql unbound)" 'unbound variable' sh -c "env FLARMONY_MOUNT_ROOT='$T/mnt' '$CS' digest 2>&1"
mkdir -p "$T/mnt/gm"
absent "… a folder seen with no questions anywhere is not listed" 'göremediğim proje: .*gamma' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" digest
# 3.0.56 (no delivered digest was reconciled against the open questions): a mounted view's digest is
# recorded with what it listed; a question the log has open and no questions file has is counted, not listed
check "a mounted view's digest is recorded with the ids it listed (3.0.56)" 0 'DIGEST listed=3 old=1 missing=0 ids=qrdump:Q91@0,qrdump:Q92@0,qrdump:Q94@2$' cat "$LOGF"
DGN="$(grep -c ' DIGEST ' "$LOGF")"
check "… not the Mac's own (no DIGEST from it)"            0 "^$DGN\$" sh -c "'$CS' digest > /dev/null; grep -c ' DIGEST ' '$LOGF'"
mkdir -p "$T/mnt/gm/.flarmony-reports"; printf '# Ask Deniz — gamma\n\n## Q96 · 2026-11-30 · G1 · open\n**Question:** Which one?\n' > "$T/mnt/gm/.flarmony-reports/ASK_DENIZ.md"
echo "x t=$(( NQ - 200 )) ASK-NEW project=gamma q=Q95 risk=low" >> "$LOGF"
env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" digest > "$T/dg.out"
check "… a question the log has open but its file does not (withdrawn there): counted, named in the record" 0 'DIGEST listed=4 old=1 missing=1 ids=gamma:Q96@0,qrdump:Q91@0,qrdump:Q92@0,qrdump:Q94@2 not_in_files=gamma:Q95$' cat "$LOGF"
absent "… not in the digest Deniz reads"                   'Q95' cat "$T/dg.out"
rm -rf "$T/mnt/qd" "$T/mnt/gm" "$T/dg.out" "$T/fl-lib2.sh" "$T/live2.md" "$T/lg"
reset

echo "== transition: the 13 Nov per-project scripts beside flarmony"
reset
check "flarmony holds → old letswork script refuses, shows it" 1 '^project=letswork task=L20' sh -c "'$CS' acquire letswork L20 build --wait 0 >/dev/null; bash '$FIX/letswork_heavy_lock_v1.sh' acquire L20 other"
check "old letswork status prints the new owner line"      0 '^project=letswork task=L20 step=build since=' bash "$FIX/letswork_heavy_lock_v1.sh" status
check "old letswork refresh accepts the new line"          0 '' bash "$FIX/letswork_heavy_lock_v1.sh" refresh L20 build
check "old letswork release releases it"                   0 '^RELEASED$' bash "$FIX/letswork_heavy_lock_v1.sh" release L20 build
check "old letswork acquire → flarmony sees it held"       1 '^project=letswork task=L21 step=build since=[0-9T:-]+Z$' sh -c "bash '$FIX/letswork_heavy_lock_v1.sh' acquire L21 build >/dev/null; '$CS' acquire qrdump K21 device --wait 0"
check "flarmony releases the old-format letswork lock"     0 '^RELEASED$' cs release letswork
check "old qrdump acquire on a free lock"                  0 'taken for device' env QRDUMP_TASK=K22 bash "$FIX/qrdump_heavy_lock_v1.sh" acquire device
check "… flarmony sees qrdump's line"                      1 '^project=qrdump task=K22 step=device' cs acquire letswork L22 build --wait 0
check "… and qrdump's executor can release it via flarmony" 0 '^RELEASED$' cs release qrdump

echo "== 3.0.60: the nightly push and its CI run (Deniz, 2 Dec 2026)"
reset
GD="$HOME/gm"; GR="$HOME/gm/.flarmony-reports"; GHD="$T/ghd"; QR="$HOME/qd/.flarmony-reports"
if command -v git > /dev/null 2>&1; then
  export FLARMONY_RUN_SHELL=bash FLARMONY_GH="$T/gh"
  rm -rf "$GHD"; mkdir -p "$GHD"
  cat > "$T/gh" <<GHEOF
#!/bin/sh
echo "\$*" >> "$GHD/calls"
if [ -f "$GHD/rc" ]; then cat "$GHD/out" 2>/dev/null; exit "\$(cat "$GHD/rc")"; fi
case "\$1 \$2" in
  "run list") cat "$GHD/runs" 2>/dev/null ;;
  "run view") cat "$GHD/log" 2>/dev/null ;;
esac
exit 0
GHEOF
  chmod +x "$T/gh"
  gq() { git -C "$GD" -c user.email=t@t -c user.name=t "$@" > /dev/null 2>&1; }
  wait_ev() { local i=0; while [ "$i" -lt 60 ]; do grep -q -- "$1" "$LOGF" 2>/dev/null && return 0; sleep 0.5; i=$((i + 1)); done; return 1; }
  cikv() { sed -n "s/^$1=//p" "$FLARMONY_STATE_DIR/ci/gamma" 2>/dev/null | head -n 1; }
  cikv_okh() { sed -n "s/^ok_head=//p" "$FLARMONY_STATE_DIR/executors/gamma" 2>/dev/null | head -n 1; }
  rm -rf "$GD/.git" "$GD/.github" "$T/remote"
  (cd "$GD" && git -c init.defaultBranch=main init -q)
  printf 'a\n' > "$GD/app.txt"; mkdir -p "$GD/.github/workflows"; printf 'name: ci\n' > "$GD/.github/workflows/ci.yml"
  gq add app.txt .github/workflows/ci.yml; gq commit -qm init
  git -c init.defaultBranch=main init -q --bare "$T/remote/gamma.git"
  cs project gate gamma --clear > /dev/null
  check "project ci: none yet"                               0 '^CI\|gamma\|none$' cs project ci gamma
  check "… --set needs owner/repo"                           2 'usage' cs project ci gamma --set nope
  check "… --set adds origin when there is none"             0 '^ADDED origin https://github\.com/t/gamma\.git$' cs project ci gamma --set t/gamma
  check "… the record"                                       0 '^CI\|gamma\|t/gamma\|main\|ci\.yml\|-\|-\|-$' cs project ci gamma
  check "… CI-SET"                                           0 'CI-SET project=gamma repo=t/gamma branch=main workflow=ci\.yml' cat "$LOGF"
  check "… another repository than origin: refused"          2 'not github\.com/x/y' cs project ci gamma --set x/y
  check "… from a mounted view: refused"                     2 'not allowed from a mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" project ci gamma --set t/gamma
  git -C "$GD" config url."$T/remote/".pushInsteadOf "https://github.com/t/"
  check "review: the ci fact"                                0 '^ci\|-\|-\|t/gamma\|-$' cs review gamma
  check "… and its workflow file (3.0.61)"                   0 '^ciwf\|ok\|\.github/workflows/ci\.yml$' cs review gamma
  # a task in a project with no gate: its end is the commit to push
  at "$NIGHT" task start gamma C1 > /dev/null
  printf 'b\n' >> "$GD/app.txt"; gq add app.txt; gq commit -qm c1
  C1="$(git -C "$GD" rev-parse HEAD)"; C1S="$(printf '%s' "$C1" | cut -c1-10)"
  at $(( NIGHT + 60 )) task done gamma C1 > /dev/null
  check "a task done with no gate: the commit to push"       0 "^$C1S\$" cikv_okh
  at "$DAY" dispatch > /dev/null 2>&1
  absent "by day: no push"                                    'CI-PUSH-START' cat "$LOGF"
  at $(( NIGHT + 120 )) dispatch > /dev/null 2>&1
  ok "at night: pushed"                                      'wait_ev "CI-PUSHED project=gamma sha=$C1S branch=main"'
  check "… CI-PUSH-START try=1"                              0 "CI-PUSH-START project=gamma sha=$C1S branch=main try=1" cat "$LOGF"
  check "… the remote has it"                                0 "^$C1\$" git -C "$T/remote/gamma.git" rev-parse main
  check "… waiting for its run"                              0 '^waiting$' cikv result
  at $(( NIGHT + 200 )) dispatch > /dev/null 2>&1
  check "… gh is asked for the run of that commit"           0 'run list --repo t/gamma --branch main --workflow ci\.yml' cat "$GHD/calls"
  check "… with no run yet: still waiting"                   0 '^waiting$' cikv result
  printf '77|in_progress||https://gh/77\n' > "$GHD/runs"
  at $(( NIGHT + 300 )) dispatch > /dev/null 2>&1
  check "… gh at most every CI_POLL_SEC"                     0 '^1$' grep -c 'run list' "$GHD/calls"
  at $(( NIGHT + 600 )) dispatch > /dev/null 2>&1
  check "… a running one: its run noted, still waiting"      0 '^77$' cikv run
  printf '77|completed|failure|https://gh/77\n' > "$GHD/runs"; printf 'test x\nError: expected 1, got 2\n' > "$GHD/log"
  at $(( NIGHT + 1000 )) dispatch > /dev/null 2>&1
  check "a failed run: CI-FAIL"                              0 "CI-FAIL project=gamma sha=$C1S run=77 conclusion=failure" cat "$LOGF"
  check "… CI_FAILED.md with the failed jobs' lines"         0 'Error: expected 1, got 2' cat "$GR/CI_FAILED.md"
  check "… review: CI-FAILED"                                0 "^verdict\\|CI-FAILED sha=$C1S\$" at $(( NIGHT + 1100 )) review gamma
  check "… the ci fact names the run"                        0 "^ci\\|fail\\|$C1S\\|t/gamma\\|https://gh/77\$" at $(( NIGHT + 1100 )) review gamma
  check "… the digest says it"                               0 '^CI \(gece\): gamma kırmızı' at $(( NIGHT + 1100 )) digest
  check "… the app has words for it"                         0 'case "CI-FAIL"' cat "$ROOT/macapp/Sources/Events.swift"
  printf '%s\n' "$C1S" > "$GR/CI_REVIEWED"
  absent "… CI_REVIEWED written: the verdict moves on"         '^verdict\|CI-FAILED' at $(( NIGHT + 1100 )) review gamma
  at $(( NIGHT + 1200 )) dispatch > /dev/null 2>&1
  check "one push a night"                                   0 '^1$' events CI-PUSH-START
  # with a gate: the task's end is pushed once its gate passed
  N2=$(( NIGHT + 86400 ))
  cs project gate gamma --set "true" > /dev/null
  at "$N2" task start gamma C2 > /dev/null
  printf 'on: push\n' >> "$GD/.github/workflows/ci.yml"; printf 'c\n' >> "$GD/app.txt"
  gq add app.txt .github/workflows/ci.yml; gq commit -qm c2
  C2="$(git -C "$GD" rev-parse HEAD)"; C2S="$(printf '%s' "$C2" | cut -c1-10)"
  at $(( N2 + 60 )) task done gamma C2 > /dev/null
  absent "a workflow file a task changed: no question (its prompt named it)" 'PROTECTED project=gamma task=C2' cat "$LOGF"
  check "with a gate: not yet the commit to push"            0 "^$C1S\$" cikv_okh
  at $(( N2 + 70 )) dispatch > /dev/null 2>&1
  ok "… its gate passes"                                     'wait_gate'
  check "… then it is"                                       0 "^$C2S\$" cikv_okh
  at $(( N2 + 200 )) dispatch > /dev/null 2>&1
  ok "… and is pushed the same night"                        'wait_ev "CI-PUSHED project=gamma sha=$C2S"'
  printf '78|completed|success|https://gh/78\n' > "$GHD/runs"
  at $(( N2 + 600 )) dispatch > /dev/null 2>&1
  check "a passing run: CI-PASS"                             0 "CI-PASS project=gamma sha=$C2S run=78" cat "$LOGF"
  ok "… CI_FAILED.md is gone"                                '[ ! -f "$GR/CI_FAILED.md" ]'
  check "… the digest"                                       0 '^CI \(gece\): gamma geçti' at $(( N2 + 700 )) digest
  # a gate that fails keeps the last tested commit
  N3=$(( N2 + 86400 ))
  cs project gate gamma --set "exit 3" > /dev/null
  at "$N3" task start gamma C3 > /dev/null
  printf 'd\n' >> "$GD/app.txt"; gq add app.txt; gq commit -qm c3
  at $(( N3 + 60 )) task done gamma C3 > /dev/null
  at $(( N3 + 70 )) dispatch > /dev/null 2>&1
  ok "a failing gate"                                        'wait_gate'
  check "… keeps the last tested commit"                     0 "^$C2S\$" cikv_okh
  at $(( N3 + 200 )) dispatch > /dev/null 2>&1
  check "… nothing new to push"                              0 '^2$' events CI-PUSH-START
  # a key in the commits to send: held, asked once, until the owner lets it through
  cs project gate gamma --clear > /dev/null
  N4=$(( N3 + 86400 ))
  at "$N4" task start gamma C4 > /dev/null
  printf 'T=ghp_%s\n' "abcdefghijklmnopqrstuvwxyz0123456789" > "$GD/tok.txt"; gq add tok.txt; gq commit -qm c4
  C4="$(git -C "$GD" rev-parse HEAD)"; C4S="$(printf '%s' "$C4" | cut -c1-10)"
  at $(( N4 + 60 )) task done gamma C4 > /dev/null
  at $(( N4 + 100 )) dispatch > /dev/null 2>&1
  ok "a key in the commits to send: CI-PUSH-HELD"            'wait_ev "CI-PUSH-HELD project=gamma sha=$C4S"'
  check "… the remote still has the last good one"           0 "^$C2\$" git -C "$T/remote/gamma.git" rev-parse main
  check "… Deniz is asked, high risk"                        0 "Gece push'u yapılmadı" cat "$GR/ASK_DENIZ.md"
  at $(( N4 + 86400 )) dispatch > /dev/null 2>&1
  # 3.0.129: the push runs in a process of its own (v3.0.113 and v3.0.117 on GitHub's ubuntu-latest: not logged yet)
  ok "… held again the next night"                           'wait_ev "t=$(( N4 + 86400 )) CI-PUSH-HELD project=gamma" && [ "$(events CI-PUSH-HELD)" = 2 ]'
  check "… but asked once"                                   0 '^1$' grep -c "Gece push'u yapılmadı" "$GR/ASK_DENIZ.md"
  check "--allow: a false alarm up to that commit"           0 "^CI\\|gamma\\|" cs project ci gamma --allow "$C4S"
  check "… CI-ALLOW"                                         0 "CI-ALLOW project=gamma sha=$C4S" cat "$LOGF"
  rm -f "$GHD/runs"; printf '1\n' > "$GHD/rc"; printf 'HTTP 401: Bad credentials\n' > "$GHD/out"
  at $(( N4 + 86500 )) dispatch > /dev/null 2>&1
  ok "… then pushed"                                         'wait_ev "CI-PUSHED project=gamma sha=$C4S"'
  at $(( N4 + 86600 )) dispatch > /dev/null 2>&1
  check "gh cannot read it: CI-CHECK-FAILED"                 0 "CI-CHECK-FAILED project=gamma sha=$C4S rc=1 why=HTTP-401" cat "$LOGF"
  at $(( N4 + 87000 )) dispatch > /dev/null 2>&1
  check "… said once per commit"                             0 '^1$' grep -c 'CI-CHECK-FAILED' "$LOGF"
  rm -f "$GHD/rc"
  at $(( N4 + 86500 + 7300 )) dispatch > /dev/null 2>&1
  check "no run after CI_WAIT_MIN: CI-NORUN"                 0 "CI-NORUN project=gamma sha=$C4S waited=7300 workflow=ci\\.yml" cat "$LOGF"
  # the remote has a commit this Mac has not: rejected, not tried again that night
  git clone -q -b main "$T/remote/gamma.git" "$T/other" && (cd "$T/other" && printf 'x\n' > x.txt && git add x.txt && git -c user.email=t@t -c user.name=t commit -qm x && git push -q origin HEAD:main) > /dev/null 2>&1
  N6=$(( N4 + 3 * 86400 ))
  at "$N6" task start gamma C5 > /dev/null
  printf 'e\n' >> "$GD/app.txt"; gq add app.txt; gq commit -qm c5
  at $(( N6 + 60 )) task done gamma C5 > /dev/null
  at $(( N6 + 100 )) dispatch > /dev/null 2>&1
  ok "a push the remote refuses: CI-PUSH-FAILED reason=rejected" 'wait_ev "CI-PUSH-FAILED project=gamma sha=.* rc=[1-9][0-9]* reason=rejected try=1"'
  NS="$(events CI-PUSH-START)"
  at $(( N6 + 4000 )) dispatch > /dev/null 2>&1
  check "… not tried again that night"                       0 "^$NS\$" events CI-PUSH-START
  check "… the digest says why"                              0 '^CI \(gece\): gamma push olmadı \(rejected\)' at $(( N6 + 4100 )) digest
  # 3.0.61: a pushed commit without the workflow file: nothing to wait for on GitHub, no CI-NORUN later
  git -C "$GD" fetch -q "$T/remote/gamma.git" main > /dev/null 2>&1; git -C "$GD" -c user.email=t@t -c user.name=t merge -q --no-edit FETCH_HEAD > /dev/null 2>&1
  N5W=$(( N6 + 86400 ))
  at "$N5W" task start gamma C6 > /dev/null
  gq rm -q .github/workflows/ci.yml; gq commit -qm c6
  C6S="$(git -C "$GD" rev-parse HEAD | cut -c1-10)"
  at $(( N5W + 60 )) task done gamma C6 > /dev/null
  check "no workflow file on main: ciwf|missing"             0 '^ciwf\|missing\|\.github/workflows/ci\.yml$' cs review gamma
  NL="$(grep -c 'run list' "$GHD/calls")"
  at $(( N5W + 100 )) dispatch > /dev/null 2>&1
  ok "a push without the workflow: CI-NOWORKFLOW"            'wait_ev "CI-NOWORKFLOW project=gamma sha=$C6S workflow=ci\.yml"'
  check "… its result"                                       0 '^noworkflow$' cikv result
  at $(( N5W + 9000 )) dispatch > /dev/null 2>&1
  check "… gh is not asked"                                  0 "^$NL\$" grep -c 'run list' "$GHD/calls"
  absent "… and no CI-NORUN for it"                           "CI-NORUN project=gamma sha=$C6S" cat "$LOGF"
  check "… the digest"                                       0 '^CI \(gece\): gamma push edildi; workflow yok' at $(( N5W + 9100 )) digest
  # an origin that is not the CI record's repository: skipped, said once a night
  git -C "$GD" remote set-url origin https://github.com/x/y.git
  N7=$(( N6 + 2 * 86400 ))
  at "$N7" dispatch > /dev/null 2>&1; at $(( N7 + 100 )) dispatch > /dev/null 2>&1
  check "another origin: CI-PUSH-SKIPPED reason=remote, once"   0 '^1$' grep -c 'CI-PUSH-SKIPPED project=gamma reason=remote' "$LOGF"
  check "… doctor warns"                                     0 'its origin is not github\.com/t/gamma' cs doctor
  git -C "$GD" remote set-url origin https://github.com/t/gamma.git
  # 3.0.62: a secret scan git cannot run holds the push; it never goes out unscanned
  N8=$(( N7 + 86400 ))
  at "$N8" task start gamma C7 > /dev/null
  printf 'g\n' >> "$GD/app.txt"; gq add app.txt; gq commit -qm c7
  C7S="$(git -C "$GD" rev-parse HEAD | cut -c1-10)"
  at $(( N8 + 60 )) task done gamma C7 > /dev/null
  RM="$(git -C "$T/remote/gamma.git" rev-parse main)"
  printf '1234567890123456789012345678901234567890\n' > "$GD/.git/refs/remotes/origin/main"
  at $(( N8 + 100 )) dispatch > /dev/null 2>&1
  ok "a scan git cannot run: CI-PUSH-FAILED reason=scan"     'wait_ev "CI-PUSH-FAILED project=gamma sha=$C7S rc=- reason=scan"'
  check "… the remote unchanged"                             0 "^$RM\$" git -C "$T/remote/gamma.git" rev-parse main
  printf '%s\n' "$RM" > "$GD/.git/refs/remotes/origin/main"
  # 3.0.65 (the check before the scan could pass and the scan itself still drop git's error): a git that
  # fails only while the scan reads the commits' patches; the push waits, and the task gate's scan holds the queue
  mkdir -p "$T/gitlogfail"
  printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = -p ] && { echo "fatal: bad object" >&2; exit 128; }; done\nexec %s "$@"\n' "$(command -v git)" > "$T/gitlogfail/git"
  chmod +x "$T/gitlogfail/git"
  N9=$(( N8 + 86400 )); SF0="$(grep -c "CI-PUSH-FAILED project=gamma sha=$C7S rc=- reason=scan" "$LOGF")"
  env FLARMONY_NOW="$N9" PATH="$T/gitlogfail:$PATH" "$CS" dispatch > /dev/null 2>&1
  wait_sf() { local i=0; while [ "$i" -lt 60 ]; do [ "$(grep -c "CI-PUSH-FAILED project=gamma sha=$C7S rc=- reason=scan" "$LOGF")" -gt "$SF0" ] && return 0; sleep 0.5; i=$((i + 1)); done; return 1; }
  ok "a scan that fails while it reads: CI-PUSH-FAILED reason=scan (3.0.65)" 'wait_sf'
  check "… the remote unchanged"                             0 "^$RM\$" git -C "$T/remote/gamma.git" rev-parse main
  at $(( N9 + 100 )) task start gamma C9 > /dev/null
  printf 'i\n' >> "$GD/app.txt"; gq add app.txt; gq commit -qm c9
  env FLARMONY_NOW=$(( N9 + 160 )) PATH="$T/gitlogfail:$PATH" "$CS" task done gamma C9 > /dev/null 2>&1
  check "the task gate's scan that cannot read: SECRET-SCAN-FAILED after 3 tries (3.0.65)" 0 'SECRET-SCAN-FAILED project=gamma task=C9 from=[0-9a-f]+ to=[0-9a-f]+ tries=3$' cat "$LOGF"
  check "… held like a hit"                                  0 'QUEUE-HELD project=gamma after=C9 reason=secret' cat "$LOGF"
  check "… its own question for Deniz"                       0 'C9 görevinin commit.leri gizli bilgi için taranamadı' cat "$GR/ASK_DENIZ.md"
  rm -f "$FLARMONY_STATE_DIR/gates/gamma.secret"
  bash -c ". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; kv_set '$FLARMONY_STATE_DIR/executors/gamma' secret_hold ''"
  check "doctor: the CI record and gh"                       0 'ci: gamma \(gh: ' cs doctor
  check "… no gh: a warning"                                 0 'gh is not installed' env FLARMONY_GH=/nonexistent "$CS" doctor
  # the guard: an executor never pushes a project with CI, never tags, releases or deploys
  check "guard: git push in a project with CI: blocked"      2 'Flarmony pushes this project once a night' guard gamma Bash command 'git push origin main'
  check "… quoted, or with a path"                           2 'Flarmony pushes this project' guard gamma Bash command "'git' -C . push"
  check "… /usr/bin/git push"                                2 'Flarmony pushes this project' guard gamma Bash command '/usr/bin/git push'
  check "… git status: allowed"                              0 '' guard gamma Bash command 'git status'
  check "… a project with no CI record may still push"       0 '' guard qrdump Bash command 'git push origin main' "$HOME/qd"
  check "… a tag: blocked"                                   2 'guard_deny' guard gamma Bash command 'git tag v1.2.0'
  check "… listing tags: allowed"                            0 '' guard gamma Bash command 'git tag -l'
  check "… a release: blocked"                               2 'guard_deny' guard gamma Bash command 'gh release create v1'
  check "… a deploy: blocked"                                2 'guard_deny' guard gamma Bash command 'npx vercel --prod'
  check "… gh run view: allowed"                             0 '' guard gamma Bash command 'gh run view 1 --log-failed'
  rm -f "$GP"
  check "a workflow file without a Protected line: blocked"  2 'is a protected file' guard gamma Write file_path "$HOME/gm/.github/workflows/ci.yml"
  printf '# Task C9 — ci\nProtected: .github/workflows/ci.yml\n## Steps\n# end of prompt\n' > "$GP"
  check "… with one: allowed"                                0 '' guard gamma Write file_path "$HOME/gm/.github/workflows/ci.yml"
  rm -f "$GP"
  # a project with no CI record: the reviewer is told to set it up first
  rm -rf "$QR/BACKLOG.md" "$QR/ASK_DENIZ.md" "$HOME/qd/.git"
  (cd "$HOME/qd" && git -c init.defaultBranch=main init -q && printf 'q\n' > q.txt && git add q.txt && git -c user.email=t@t -c user.name=t commit -qm q) > /dev/null 2>&1
  check "no CI record: ci|none"                              0 '^ci\|none\|-\|-\|-$' cs review qrdump
  check "CI_SETUP_FIRST=off: no full run for it"            0 '^quick\|(yes|no)$' cs review qrdump
  printf 'CI_SETUP_FIRST=on\n' >> "$FLARMONY_CONF_DIR/policy.conf"
  printf '## Q1 · 2026-11-16 · - · open\n**Question:** x\n**Why it matters:** y\n**Options:** A) a B) b\n**Recommendation:** A\n**Risk:** low\n**Answer:**\n' > "$QR/ASK_DENIZ.md"
  check "… a project with no GitHub: not for it (3.0.144)"   0 '^quick\|yes$' cs review qrdump
  git -C "$HOME/qd" remote add origin https://github.com/x/qd.git
  check "… with nothing else to do, a full run for it"       0 '^quick\|no\|ci$' cs review qrdump
  printf -- '- [x] CI setup: GitHub Actions on push to main (Task K1, 2026-12-02)\n' > "$QR/BACKLOG.md"
  check "… not once BACKLOG has its CI setup item"           0 '^quick\|yes$' cs review qrdump
  rm -rf "$QR/BACKLOG.md" "$QR/ASK_DENIZ.md" "$HOME/qd/.git" "$HOME/qd/q.txt"
  sed -i.bak '/^CI_SETUP_FIRST=on$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
  # the templates
  check "the reviewer template: CI-FAILED"                   0 'CI-FAILED sha=<sha>' cat "$ROOT/rollout/reviewer_scheduled_prompt.md"
  check "… CI setup first, from ci_setup_task.md"            0 'rollout/<name>/ci_setup_task\.md' cat "$ROOT/rollout/reviewer_scheduled_prompt.md"
  check "the CI setup task: its Protected line up top"       0 '^Protected: \.github/workflows/ci\.yml$' head -n 15 "$ROOT/rollout/ci_setup_task.md"
  check "… and a Brief line"                                 0 '^Brief: ' head -n 15 "$ROOT/rollout/ci_setup_task.md"
  check "… it ends as a prompt does"                         0 '^# end of prompt$' tail -n 1 "$ROOT/rollout/ci_setup_task.md"
  check "the executors' rules: Flarmony pushes, no tags or deploys" 0 'Flarmony pushes its main branch once a' cat "$ROOT/rollout/CLAUDE_block.md"
  check "project ci --clear"                                 0 '^CI\|gamma\|none$' cs project ci gamma --clear
  cs project gate gamma --clear > /dev/null
  unset FLARMONY_GH FLARMONY_RUN_SHELL
  rm -rf "$GD/.git" "$GD/.github" "$GD/app.txt" "$GD/tok.txt" "$T/remote" "$T/other" "$GHD" "$T/gh"
  rm -f "$GR/CI_FAILED.md" "$GR/CI_REVIEWED" "$GR/ASK_DENIZ.md" "$GR"/task_*.md
else
  echo "SKIP  git not installed"
fi
reset

# 3.0.68: The owner is a setting: the name, the questions file and the language reach brief, the templates, config check
check "owner: brief names the owner, the questions file, the language" 0 '^owner\|Deniz\|ASK_DENIZ\.md\|Turkish$' cs brief
mkdir -p "$T/ownconf"; cp "$FLARMONY_CONF_DIR/projects.conf" "$T/ownconf/"
grep -v -E '^(OWNER_NAME|ASK_LANG)=' "$FLARMONY_CONF_DIR/policy.conf" > "$T/ownconf/policy.conf"
check "owner: the default is Owner, ASK_OWNER.md, English"   0 '^owner\|Owner\|ASK_OWNER\.md\|English$' env FLARMONY_CONF_DIR="$T/ownconf" "$CS" brief
printf 'OWNER_NAME=Ada\n' >> "$T/ownconf/policy.conf"
check "owner: the questions file follows the name"            0 '^owner\|Ada\|ASK_ADA\.md\|English$' env FLARMONY_CONF_DIR="$T/ownconf" "$CS" brief
printf 'ASK_FILE=../x.md\n' >> "$T/ownconf/policy.conf"
check "owner: config check refuses an ASK_FILE with a path"   1 'ASK_FILE must be a file name' env FLARMONY_CONF_DIR="$T/ownconf" "$CS" config check
check "owner: the digest in English (3.0.69)"                0 '^Flarmony digest — last 12 hours' env FLARMONY_CONF_DIR="$T/ownconf" "$CS" digest
absent "… nor in the score card"                            '[ğışçöüĞİŞÇÖÜ]|son [0-9]+ gün' env FLARMONY_CONF_DIR="$T/ownconf" "$CS" score
absent "… no Turkish word in the digest"                     '[ğışçöüĞİŞÇÖÜ]|soru|görev' env FLARMONY_CONF_DIR="$T/ownconf" "$CS" digest
rm -rf "$T/ownconf"
check "owner: QUOTA is off unless policy.conf turns it on"   0 '^QUOTA=off$' sh -c "sed -n '/^# Policy defaults/,/^# ---- end/p' '$CS' | sed -n 's/^\(QUOTA=[a-z]*\).*/\1/p'"
cs project files gamma > /dev/null
check "owner: the reviewer prompt names the owner"           0 "in Deniz's reviewer" cat "$FLARMONY_CONF_DIR/rollout/gamma/reviewer_prompt.md"
check "owner: the CLAUDE section asks into ASK_DENIZ.md"     0 'ASK_DENIZ\.md' cat "$FLARMONY_CONF_DIR/rollout/gamma/CLAUDE_section.md"
check "owner: the CI setup task is written for the project"  0 '^Brief: ' head -n 3 "$FLARMONY_CONF_DIR/rollout/gamma/ci_setup_task.md"
absent "owner: no placeholder is left in the written files"  '<owner>|<asklang>|<askfile>|<askname>' cat "$FLARMONY_CONF_DIR/rollout/gamma/reviewer_prompt.md" \
  "$FLARMONY_CONF_DIR/rollout/gamma/CLAUDE_section.md" "$FLARMONY_CONF_DIR/rollout/gamma/ci_setup_task.md" "$FLARMONY_CONF_DIR/rollout/gamma/prompt_join.md"

echo "== 3.0.70: Flarmony keeps its own section of a project's CLAUDE.md current (owner's decision, 4 Dec 2026)"
SC="$T/secconf"; SS="$T/secstate"; SP="$HOME/secp"; mkdir -p "$SC" "$SS" "$SP/.flarmony-reports"
cp "$FLARMONY_CONF_DIR/policy.conf" "$SC/"; printf 'SECTION_UPDATE=on\n' >> "$SC/policy.conf"
printf 'secp | 2 | ~/secp | .flarmony-reports | - | - | - | test\nnosec | 2 | ~/nosec | .flarmony-reports | - | - | - | test\n' > "$SC/projects.conf"
mkdir -p "$HOME/nosec/.flarmony-reports"; printf '# Only its own rules\n' > "$HOME/nosec/CLAUDE.md"
printf '# Own rules\n\nKeep it.\n\n## Executor scheduling and the heavy-step lock (Flarmony; old)\n\nold text\n```\n## Q<n> · inside a block\n```\nmore old\n\n## After\n\nstays\n' > "$SP/CLAUDE.md"
(cd "$SP" && git init -q && git config user.name t && git config user.email t@t && git add CLAUDE.md && git commit -qm init)   # the identity its own commits use
secd() { env FLARMONY_CONF_DIR="$SC" FLARMONY_STATE_DIR="$SS" "$CS" "$@"; }
secd dispatch > /dev/null 2>&1
check "dispatch: SECTION-UPDATED with its commit"            0 'SECTION-UPDATED project=secp version=[0-9.]+ commit=[0-9a-f]{7,}' cat "$SS/events.log"
check "… the section is the current one"                     0 '^## Executor scheduling and the heavy-step lock \(Flarmony; Deniz, 14 Nov 2026\)$' cat "$SP/CLAUDE.md"
check "… the project's own text before it stays"            0 '^Keep it\.$' cat "$SP/CLAUDE.md"
check "… and the heading after it, past a code block"      0 '^## After$' cat "$SP/CLAUDE.md"
absent "… the old section is gone"                           '^old text$|^more old$|Q<n> · inside a block' cat "$SP/CLAUDE.md"
check "… one commit of CLAUDE.md alone"                     0 '^CLAUDE\.md$' git -C "$SP" show --name-only --format= HEAD
check "… its message names the release"                     0 '^Flarmony [0-9.]+: its section of CLAUDE\.md$' git -C "$SP" log -1 --format=%s
check "review: rules current"                              0 '^rules\|current$' secd review secp
secd dispatch > /dev/null 2>&1
check "… a second dispatch changes nothing"                0 '^1$' grep -c 'SECTION-UPDATED project=secp' "$SS/events.log"
check "a CLAUDE.md without the section: skipped, once"       0 '^1$' grep -c 'SECTION-SKIP project=nosec reason=not-found' "$SS/events.log"
check "… the reviewer's rules task covers it (outdated)"     0 '^rules\|outdated$' secd review nosec
sed -i.bak 's/^Keep it\.$/Keep it, changed./' "$SP/CLAUDE.md"; rm -f "$SP/CLAUDE.md.bak"
(cd "$SP" && git -c user.name=t -c user.email=t@t commit -qam own)
printf '\n## Executor scheduling and the heavy-step lock (Flarmony; old again)\n\nold\n' > "$T/oldsec"
awk '/^## Executor scheduling/{ while ((getline l < "'"$T/oldsec"'") > 0) print l; skip = 1; next } /^## /{ skip = 0 } !skip' "$SP/CLAUDE.md" > "$SP/CLAUDE.md.new" && mv "$SP/CLAUDE.md.new" "$SP/CLAUDE.md"
(cd "$SP" && git -c user.name=t -c user.email=t@t commit -qam "old section"); printf 'an edit of its own\n' >> "$SP/CLAUDE.md"
check "before the next try: review says pending"            0 '^rules\|pending$' secd review secp
secd dispatch > /dev/null 2>&1
check "uncommitted changes in CLAUDE.md: skipped"           0 'SECTION-SKIP project=secp reason=uncommitted' cat "$SS/events.log"
check "… the file is as it was"                             0 '^an edit of its own$' cat "$SP/CLAUDE.md"
check "… the reviewer's rules task covers it (outdated)"     0 '^rules\|outdated$' secd review secp
unset -f secd; rm -rf "$SC" "$SS" "$SP" "$HOME/nosec" "$T/oldsec"

echo "== 3.0.71: the owner's tokens, the decisions file and the time zone follow the setup, not one owner"
reset
check "brief: the owner's last input as activity|"          0 '^activity\|' cs brief
absent "… no melih| record any more"                         '^melih\|' cs brief
check "brief: the zone the app counts in"                   0 '^cfg\|tz_offset\|10800$' cs brief
check "… and its name"                                      0 '^cfg\|tz_label\|Istanbul$' cs brief
# shellcheck disable=SC2329  # called through check
PX() { env FLARMONY_PLATFORM=linux FLARMONY_SYSTEMD_USER="$T/sd" "$@"; }
check "platform: the zone it counts in"                     0 '^P\|tz\|10800\|Istanbul$' PX "$CS" platform
check "policy.conf's zone wins over the machine's"          0 '^cfg\|tz_offset\|10800$' env TZ=Asia/Tokyo "$CS" brief
TC="$T/tzconf"; mkdir -p "$TC"; cp "$FLARMONY_CONF_DIR/projects.conf" "$TC/"
grep -v -E '^(TZ_OFFSET_SEC|TZ_LABEL)=' "$FLARMONY_CONF_DIR/policy.conf" > "$TC/policy.conf"
check "no zone in policy.conf: the machine's (Asia/Tokyo)"  0 '^P\|tz\|32400\|Tokyo$' PX env TZ=Asia/Tokyo FLARMONY_CONF_DIR="$TC" "$CS" platform
check "… a half-hour zone too (Asia/Kolkata)"               0 '^cfg\|tz_offset\|19800$' env TZ=Asia/Kolkata FLARMONY_CONF_DIR="$TC" "$CS" brief
check "… and its local times say so"                        0 'Kolkata' env TZ=Asia/Kolkata FLARMONY_CONF_DIR="$TC" "$CS" status
mkdir -p "$T/mnt"; printf 'P|os|macos\nP|tz|-18000|New_York\n' > "$FLARMONY_STATE_DIR/platform"
check "a mounted view: the Mac's zone, from its platform record" 0 '^cfg\|tz_offset\|-18000$' env TZ=Asia/Tokyo FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_CONF_DIR="$TC" "$CS" brief
check "… and its name"                                      0 '^cfg\|tz_label\|New_York$' env TZ=Asia/Tokyo FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_CONF_DIR="$TC" "$CS" brief
rm -f "$FLARMONY_STATE_DIR/platform"
check "… before the Mac wrote it: its own machine's"        0 '^cfg\|tz_offset\|32400$' env TZ=Asia/Tokyo FLARMONY_MOUNT_ROOT="$T/mnt" FLARMONY_CONF_DIR="$TC" "$CS" brief
printf 'TZ_OFFSET_SEC=-18000\nTZ_LABEL=New_York\nDECISIONS_FILE=Decisions.md\n' >> "$TC/policy.conf"
check "config check: a zone west of UTC, a decisions file"  0 '^OK ' env FLARMONY_CONF_DIR="$TC" "$CS" config check
printf 'TZ_OFFSET_SEC=3h\nDECISIONS_FILE=../d.md\n' >> "$TC/policy.conf"
check "… refuses an offset that is not seconds"            1 'TZ_OFFSET_SEC must be seconds east of UTC' env FLARMONY_CONF_DIR="$TC" "$CS" config check
check "… and a decisions file with a path"                  1 'DECISIONS_FILE must be a file name' env FLARMONY_CONF_DIR="$TC" "$CS" config check
grep -v -E '^(OWNER_NAME|ASK_LANG)=' "$FLARMONY_CONF_DIR/policy.conf" > "$TC/policy.conf"
env FLARMONY_CONF_DIR="$TC" "$CS" project files gamma > /dev/null
check "an English owner's decisions file: DECISIONS.md"     0 'latest entries of DECISIONS\.md and BACKLOG\.md' cat "$TC/rollout/gamma/reviewer_prompt.md"
absent "… nothing in Turkish's name"                        'KARARLAR|<decfile>|<decname>' cat "$TC/rollout/gamma/reviewer_prompt.md" "$TC/rollout/gamma/ci_setup_task.md"
check "… its night in the zone it counts in"               0 'every two hours at night \(Istanbul time\)' cat "$TC/rollout/gamma/reviewer_prompt.md"
cs project files gamma > /dev/null
check "the suite's Turkish owner keeps KARARLAR.md"         0 'latest entries of KARARLAR\.md and BACKLOG\.md' cat "$FLARMONY_CONF_DIR/rollout/gamma/reviewer_prompt.md"
absent "… no placeholder left"                              '<decfile>|<decname>|<tzlabel>' cat "$FLARMONY_CONF_DIR/rollout/gamma/reviewer_prompt.md" "$FLARMONY_CONF_DIR/rollout/gamma/ci_setup_task.md"
rm -rf "$TC"; unset -f PX
# a rating and an auditor written before 3.0.71 (by=melih, auditor=melih) are the owner's
n71="$(date +%s)"; d71=$(( (n71 + 10800) / 86400 )); w71=$(( (d71 - (d71 + 3) % 7) * 86400 - 10800 ))
mkdir -p "$FLARMONY_STATE_DIR"
printf '2026-12-04T00:00:00Z t=%s AUDIT-PICK week=%s project=gamma task=Z1\n2026-12-04T00:00:01Z t=%s RATING project=gamma task=Z1 rating=ok by=melih via=app\n' "$n71" "$w71" "$n71" >> "$LOGF"
check "a rating logged by=melih (before 3.0.71): the owner's" 0 '^gamma\|Z1\|ok\|owner\|done\|-\|owner\|-$' cs rate status
mkdir -p "$FLARMONY_STATE_DIR/projset"; printf 'auditor=melih\n' > "$FLARMONY_STATE_DIR/projset/_flarmony"
check "an auditor set as melih (before 3.0.71): the owner"  0 '^AUDITOR\|gamma\|owner\|' cs auditor
check "… an app not yet updated sends melih: kept as owner" 0 '^SET gamma auditor owner$' cs project set gamma auditor melih
check "… AUDITOR-SET auditor=owner"                         0 'AUDITOR-SET project=gamma auditor=owner ' cat "$LOGF"
cs rate gamma Z1 good > /dev/null
check "a rating now: by=owner"                              0 'RATING project=gamma task=Z1 rating=good by=owner via=app' cat "$LOGF"
# 3.0.108–3.0.109: the apps read as often as someone can see them, and a read starts few programs (test/t108.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t108.sh"
# 3.0.110: the events page's lessons box keeps the window on the screen (test/t110.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t110.sh"
# 3.0.112: a Codex-only install needs no Claude Code; Add takes ~ and a Windows path (test/t112.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t112.sh"
# 3.0.113: the Windows setup in windows/, built by windows/build.sh and CI (test/t113.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t113.sh"
# 3.0.114: Codex alone found by init; a second install run updates; a new project by its name (test/t114.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t114.sh"
# 3.0.115: a terminal window from the app on every platform: session <p> open, term (test/t115.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t115.sh"
# 3.0.117: the desktop app's project page and Proje ekle as on the Mac; project new --in as add --path (test/t117.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t117.sh"
# 3.0.118: the desktop app's timeline and questions as on the Mac (test/t118.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t118.sh"
# 3.0.119: the desktop app's events, audit and settings as on the Mac (test/t119.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t119.sh"
# 3.0.120: the Flutter app on macOS beside Flarmony.app; the dispatch keeps it once asked (test/t120.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t120.sh"
# 3.0.121: what the owner found in the Flutter app: Flarmony's own events, the tasks' columns, a week (test/t121.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t121.sh"
# 3.0.122: Flarmony.app built from the Flutter app (MAC_APP=flutter), and back (test/t122.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t122.sh"
# 3.0.123: Flarmony.app from the GitHub Release (test/t123.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t123.sh"
# 3.0.124: the Windows setup on the GitHub Release; the public tree's Flutter analysis (test/t124.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t124.sh"
# 3.0.125: tool/x.sh read as ./tool/x.sh (test/t125.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t125.sh"
# 3.0.125: the local reviewer starts at once (test/t126.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t126.sh"
# 3.0.126: a local reviewer's minute is at most :55 (test/t127.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t127.sh"
# 3.0.127: a reviewer is silent only in time it could have run; a missed hour is not waited out; the project's alerts
# on its page (test/t128.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t128.sh"
# 3.0.128: the login's earliest end; the limits' old token is no alert of the owner's; a new login seen at once (test/t129.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t129.sh"
# 3.0.129: a release's CI needs no macOS machine of GitHub's (test/t130.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t130.sh"
# 3.0.130: the README's picture; the app's note as high as its words (test/t131.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t131.sh"
# 3.0.131: who decided an answer that did not come through Flarmony; a project's priority by a command (test/t132.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t132.sh"
# 3.0.133: the model of who does the tasks (test/t133.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t133.sh"
# 3.0.134: the public repository's new address, and the installs from the old one (test/t134.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t134.sh"
# 3.0.135: the time Flarmony worked on a project and the tokens spent, in all (test/t135.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t135.sh"
# 3.0.136: the models to choose from, Claude's versions too (test/t136.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t136.sh"
# 3.0.137: a new Mac's first step: the ready app, on every Mac (test/t137.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t137.sh"
# 3.0.138: half a letter in a file stops nothing, and Flarmony writes none (test/t138.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t138.sh"
# 3.0.139: what the hunt for defects found: nothing is confirmed that was not written (test/t139.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t139.sh"
# 3.0.140: the hunt's second round: stopped means stopped, none means none (test/t140.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t140.sh"
# 3.0.141: what the hunt found in the core: locks, tasks, projects, the dispatch job (test/t141.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t141.sh"
# 3.0.142: Codex's limits are the owner's (test/t142.sh)
# shellcheck source=/dev/null
. "$ROOT/test/t142.sh"
# 3.0.143: the hunt's findings in the runs, the sessions, the queue, the questions, the messages and the timeline
# shellcheck source=/dev/null
. "$ROOT/test/t143.sh"
. "$ROOT/test/t144.sh"
# 3.0.145: a project's name as its owner wrote it
# shellcheck source=/dev/null
. "$ROOT/test/t145.sh"
. "$ROOT/test/t146.sh"

# what is written for the owner names no one: their name comes from policy.conf (comments and texts included)
absent "no owner's name in Flarmony's own files"            'Melih' grep -rIn Melih "$ROOT/lib" "$ROOT/bin" "$ROOT/macapp/Sources" "$ROOT/macapp/Tests" "$ROOT/desktop" \
  "$ROOT/agents" "$ROOT/skills" "$ROOT/tools" "$ROOT/rollout/CLAUDE_block.md" "$ROOT/rollout/reviewer_scheduled_prompt.md" \
  "$ROOT/rollout/reviewer_setup_prompt.md" "$ROOT/rollout/ci_setup_task.md" "$ROOT/rollout/migration_task.md" "$ROOT/rollout/guard_deny.txt" \
  "$ROOT/rollout/permission_rules.txt" "$ROOT/rollout/prompt_join_template.md"
absent "… nor Istanbul as a fixed zone"                     'TimeZone\(secondsFromGMT: 10800\)|^TZ_OFFSET_SEC=10800' grep -rIn -E 'TimeZone\(secondsFromGMT: 10800\)|^TZ_OFFSET_SEC=10800' "$ROOT/macapp/Sources" "$ROOT/bin"

ok "no test started the real claude or codex"               '[ ! -f "$T/REAL-AGENT-CALLED" ]' "$T/REAL-AGENT-CALLED"
# a file stays readable in one sitting (3.0.32: lib/72-guard.sh had passed 700 lines and nothing said so; 3.0.33,
# Codex: the ruler says every file but this one, CHANGELOG.md included)
# every release names its plan items (3.0.43: 3.0.41 and 3.0.42 had no Plan: line; tools/release.sh refuses too)
# (the split-off changelogs are not in the public copy: 3.0.103, awk said "cannot open" there)
NOPLAN="$({ cat "$ROOT/CHANGELOG.md"; for f in "$ROOT"/docs/CHANGELOG-3.*.md; do [ -f "$f" ] && cat "$f"; done; } |
  awk '/^## [0-9]+\.[0-9]+\.[0-9]+ — /{ if (v != "" && !p) print v; v = $2; p = 0; next } /^## /{ if (v != "" && !p) print v; v = ""; next }
  /^Plan:/ { p = 1 } END { if (v != "" && !p) print v }' | tr '\n' ' ')"
ok "every 3.x release in the changelog has a Plan: line (missing: ${NOPLAN:-none})" '[ -z "$NOPLAN" ]'
long_files() {
  # "$ROOT/.": a tested copy is itself named .next, and pruned whole it hid its long files (3.0.137)
  find "$ROOT/." \( -name .git -o -name .build -o -name .next -o -name .xfer \) -prune -o -type f -print | grep -v '/test/run_tests\.sh$' |
    while IFS= read -r f; do
      grep -Iq . "$f" 2> /dev/null || continue   # text only (the icon's pictures are not lines)
      n="$(wc -l < "$f" | tr -d ' ')"; [ "$n" -gt 700 ] && echo "$f $n"
    done
  return 0
}
long_files > "$T/long_files.txt"
ok "no text file but test/run_tests.sh is over 700 lines"   '[ ! -s "$T/long_files.txt" ]' "$T/long_files.txt"
rm -rf "$T"
echo "== $pass passed, $fail failed"
[ "$fail" = 0 ]
