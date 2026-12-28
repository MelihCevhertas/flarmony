# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, cs, at, $DAY, $NIGHT, $T, $CS, $LOGF):
# 3.0.127 (the owner, 28 Dec: "I never see the things it calls alerts"; three of the six things waiting on him were
# "reviewer silent", raised 61 times in a week in which the machine slept 18-24 hours a day). A reviewer is silent
# only in time it could have run, and one that missed its last hour does not wait for its minute.
echo "== 3.0.127: a reviewer is silent only in time it could have run"
reset; mkdir -p "$FLARMONY_STATE_DIR/reviewer" "$FLARMONY_STATE_DIR/projset"
S128="$FLARMONY_STATE_DIR"
cs mode gamma headless > /dev/null
rv128() { printf 'started=%s\nended=%s\n' "$1" "$(( $1 + 60 ))" > "$S128/reviewer/gamma"; }
rv128 $(( DAY - 5 * 3600 ))
check "5 hours, nothing known of a sleep: silent, and where it runs" 0 '^att\|amber\|reviewersilent\|gamma\|5\|cloud$' at "$DAY" brief
printf '%s 10800\n' $(( DAY - 3600 )) > "$S128/sleeps"
absent "… 3 of them asleep: 2 hours awake are no silence"   'reviewersilent' at "$DAY" brief
rv128 $(( DAY - 4 * 3600 ))
printf 'junk\n%s 7200\n\n' $(( DAY - 3 * 3600 )) > "$S128/sleeps"
check "a sleep that began before its last run: only the part after it" 0 '^att\|amber\|reviewersilent\|gamma\|3\|cloud$' at "$DAY" brief
rm -f "$S128/sleeps"; rv128 $(( DAY - 5 * 3600 ))
printf '%s\n' $(( DAY - 3 * 3600 )) > "$S128/dispatch.last"
absent "the dispatch has not looked for 3 hours (asleep, or just woken): not counted" 'reviewersilent' at "$DAY" brief
printf '%s\n' $(( DAY - 300 )) > "$S128/dispatch.last"
check "… it looked 5 minutes ago: counted"                  0 '^att\|amber\|reviewersilent\|gamma\|5\|cloud$' at "$DAY" brief
# a reviewer on this machine is Flarmony's own to start: what holds it is no silence
printf 'runner=local\n' > "$S128/projset/gamma"
check "on this machine: said so"                            0 '^att\|amber\|reviewersilent\|gamma\|5\|local$' at "$DAY" brief
printf 'until=%s\n' $(( DAY + 600 )) > "$S128/usage_hold"
absent "… Claude's limit holds it: no silence"              'reviewersilent' at "$DAY" brief
printf 'until=%s\n' $(( DAY - 3600 )) > "$S128/usage_hold"
absent "… the limit opened an hour ago: counted from then"  'reviewersilent' at "$DAY" brief
printf 'until=%s\n' $(( DAY - 4 * 3600 )) > "$S128/usage_hold"
check "… 4 hours ago: silent for 4"                         0 '^att\|amber\|reviewersilent\|gamma\|4\|local$' at "$DAY" brief
rm -f "$S128/usage_hold"; printf 'until=%s\nsince=%s\n' $(( DAY + 600 )) $(( DAY - 7200 )) > "$S128/net_hold"
absent "… no network: no silence"                           'reviewersilent' at "$DAY" brief
rm -f "$S128/net_hold"; printf 'since=%s\nbudget=normal\n' "$DAY" > "$S128/halt"
absent "… everything stopped: no silence"                   'reviewersilent' at "$DAY" brief
rm -f "$S128/halt"
printf 'runner=cloud\n' > "$S128/projset/gamma"; printf 'until=%s\n' $(( DAY + 600 )) > "$S128/usage_hold"
check "one in Claude's cloud runs by Claude's schedule: a hold here does not excuse it" 0 '^att\|amber\|reviewersilent\|gamma\|5\|cloud$' at "$DAY" brief
rm -f "$S128/usage_hold" "$S128/dispatch.last"
# the dispatch keeps the list: a gap over 10 minutes is a sleep
{ echo "x t=$(( DAY - 9000 )) SLEPT for=1200"; echo "x t=$(( DAY - 5000 )) TASK-DONE project=gamma task=G1 status=done took=5"
  echo "x t=$(( DAY - 4000 )) SLEPT for=900"; } > "$LOGF"
at "$DAY" dispatch > /dev/null 2>&1
check "a release from before kept no list: its first lines from the events log" 0 "^$(( DAY - 9000 )) 1200 $(( DAY - 4000 )) 900\$" sh -c "tr '\n' ' ' < '$S128/sleeps' | sed 's/ \$//'"
at $(( DAY + 100 )) dispatch > /dev/null 2>&1
check "two minutes later: no sleep"                         0 '^2$' sh -c "grep -c . '$S128/sleeps'"
at $(( DAY + 100 + 3700 )) dispatch > /dev/null 2>&1
check "an hour later: SLEPT, and on the list (when it woke, how long)" 0 "^$(( DAY + 3800 )) 3700\$" tail -n 1 "$S128/sleeps"
check "… the event as before"                               0 ' SLEPT for=3700$' tail -n 40 "$LOGF"
i=0; : > "$S128/sleeps"; while [ "$i" -lt 400 ]; do echo "$(( DAY - 900000 + i * 1000 )) 700" >> "$S128/sleeps"; i=$(( i + 1 )); done
at $(( DAY + 20000 )) dispatch > /dev/null 2>&1
check "the list is kept short: 401 lines become the last 200" 0 '^200$' sh -c "grep -c . '$S128/sleeps'"
check "… the newest among them"                             0 "^$(( DAY + 20000 )) 16200\$" tail -n 1 "$S128/sleeps"

echo "== 3.0.127: the alerts of a project are written out on its page"
D128="$ROOT/desktop/lib/src"
check "the project's page draws them under its header"      0 '^ *ProjectAlerts\(model: model, project: name,' cat "$D128/project_page.dart"
check "… at most three of them (above the tabs, outside what scrolls: 3.0.110)" 0 '^  static const maxRows = 3;$' cat "$D128/project_alerts.dart"
check "… each at most two lines, the whole on hover"        0 'Text\(item\.text, maxLines: 2, overflow: TextOverflow\.ellipsis' cat "$D128/project_alerts.dart"
absent "… no fixed height there"                            'fixedSize|SizedBox\(height: [0-9]{3}' cat "$D128/project_alerts.dart"
check "… not what the header's state already says"          0 "const \{'failing', 'nosession', 'notick'\}\.contains\(i\.code\) && i\.code == state" cat "$D128/project_alerts.dart"
check "the overview's pill says them on hover"              0 'for \(final t in w\.texts\)' cat "$D128/overview.dart"
check "a silent reviewer on this machine: Flarmony starts it (reviewer fire), not the Claude app" 0 "\['reviewer', 'fire', project\]" cat "$D128/model_actions.dart"
check "… its words by where it runs"                        0 "return b == 'local'" cat "$D128/words.dart"
absent "… nothing says a sleeping Mac is why any more"      'Mac uyuduysa|if the Mac slept' cat "$D128/words.dart"
check "a late turn has its words in the events"             0 "v\('late'\) == '1'" cat "$D128/event_words.dart"

echo "== 3.0.127: a reviewer that missed its last hour does not wait for its minute"
reset; mkdir -p "$FLARMONY_STATE_DIR/reviewer"
cat > "$T/fake-claude-128" <<'FAKE'
#!/bin/bash
[ "${1:-}" = --help ] && { echo "  --session-id"; echo "  --settings"; exit 0; }
exit 0
FAKE
chmod +x "$T/fake-claude-128"
O128="$FLARMONY_CLAUDE"; export FLARMONY_CLAUDE="$T/fake-claude-128"
# the hours alone, not what earlier sections left waiting for a reviewer (REVIEW_FIRE_GAP_SEC, as the 2.6.0 section)
G128=""; grep -q '^REVIEW_FIRE_GAP_SEC=' "$FLARMONY_CONF_DIR/policy.conf" || { printf 'REVIEW_FIRE_GAP_SEC=86400\n' >> "$FLARMONY_CONF_DIR/policy.conf"; G128=1; }
cs mode gamma headless > /dev/null; cs reviewer runner gamma local --minute 50 > /dev/null
st128() { grep -c "REVIEWER-LOCAL-START project=${1:-gamma}" "$LOGF" 2>/dev/null || true; }
sl128() { printf 'slot=%s\nasap=\nrunning=0\n' "$2" > "$S128/reviewer/${1}.local"; }
en128() { local i=0; while [ "$i" -lt 40 ]; do [ "$(grep -c "REVIEWER-LOCAL-END project=${2:-gamma}" "$LOGF" 2>/dev/null)" -ge "$1" ] && return 0; sleep 0.25; i=$((i + 1)); done; return 1; }
# DAY is Mon 16 Nov 2026 12:00 Istanbul: its hour is 2026111612
sl128 gamma 2026111611
at $(( DAY + 300 )) dispatch > /dev/null 2>&1; sleep 1
check "12:05, its last turn at 11: it waits for its minute (:50)" 0 '^0$' st128
sl128 gamma 2026111610
at $(( DAY + 300 )) dispatch > /dev/null 2>&1; en128 1
check "12:05, its last turn at 10 (it missed 11): started now" 0 '^1$' st128
check "… said late in the event"                            0 'REVIEWER-LOCAL-START project=gamma session=[0-9a-f-]+ late=1$' cat "$LOGF"
check "… this hour's turn is taken"                         0 '^slot=2026111612$' grep '^slot=' "$S128/reviewer/gamma.local"
at $(( DAY + 51 * 60 )) dispatch > /dev/null 2>&1; sleep 1
check "12:51, its minute: no second turn this hour"         0 '^1$' st128
at $(( DAY + 3600 + 51 * 60 )) dispatch > /dev/null 2>&1; en128 2
check "13:51: its turn at its minute, as ever, and not late" 0 'REVIEWER-LOCAL-START project=gamma session=[0-9a-f-]+$' sh -c "grep 'REVIEWER-LOCAL-START project=gamma' '$LOGF' | tail -n 1"
rm -f "$S128/reviewer/gamma.local"
at $(( DAY + 2 * 3600 + 300 )) dispatch > /dev/null 2>&1; sleep 1
check "no turn on record (a new project): its minute, not before" 0 '^2$' st128
# at night it runs every second hour: 02 is the hour before 04
sl128 gamma 2026111602
at $(( NIGHT + 3600 + 300 )) dispatch > /dev/null 2>&1; sleep 1
check "04:05, its last turn at 02: nothing missed"          0 '^2$' st128
sl128 gamma 2026111600
at $(( NIGHT + 300 )) dispatch > /dev/null 2>&1; sleep 1
check "03:05 is no reviewer hour: not even a missed one"    0 '^2$' st128
at $(( NIGHT + 3600 + 300 )) dispatch > /dev/null 2>&1; en128 3
check "04:05, its last turn at 00 (it missed 02): started"  0 '^3$' st128
# two that need a session: one a dispatch (their minutes keep them apart, a late turn must not undo that)
cs mode qrdump headless > /dev/null; cs reviewer runner qrdump local --minute 50 > /dev/null
sl128 gamma 2026111610; sl128 qrdump 2026111610
at $(( DAY + 300 )) dispatch > /dev/null 2>&1; en128 1 qrdump
check "two late turns: the first project's starts"          0 '^1 3$' sh -c "echo \$(grep -c 'REVIEWER-LOCAL-START project=qrdump' '$LOGF') \$(grep -c 'REVIEWER-LOCAL-START project=gamma' '$LOGF')"
at $(( DAY + 420 )) dispatch > /dev/null 2>&1; en128 4
check "… the other at the next dispatch"                    0 '^1 4$' sh -c "echo \$(grep -c 'REVIEWER-LOCAL-START project=qrdump' '$LOGF') \$(grep -c 'REVIEWER-LOCAL-START project=gamma' '$LOGF')"
# a late turn with nothing to do starts no session and does not take the dispatch's one late start
QR128="$HOME/qd/.flarmony-reports"; mkdir -p "$QR128"
[ -f "$QR128/HANDOFF_reviewer.md" ] || printf '# Reviewer handoff\n' > "$QR128/HANDOFF_reviewer.md"
rm -rf "$QR128/queue"; rm -f "$QR128"/task_*.md "$QR128/next_prompt.md" "$QR128/INBOX.md" "$S128/tasks/qrdump.last"
printf '# Backlog\n- [ ] K2 — after the answer (waits: Q3)\n' > "$QR128/BACKLOG.md"
printf '# Ask Deniz — qrdump\n\n## Q3 · 2026-11-16 · - · open\n**Question:** Which?\n' > "$QR128/ASK_DENIZ.md"
check "qrdump has nothing to do (quick yes)"                0 '^quick\|yes$' at $(( DAY + 2 * 3600 + 300 )) review qrdump
sl128 gamma 2026111612; sl128 qrdump 2026111612
at $(( DAY + 2 * 3600 + 300 )) dispatch > /dev/null 2>&1; en128 5
check "14:05, both missed 13: qrdump's turn is skipped, gamma's starts in the same dispatch" 0 '^1 5$' sh -c "echo \$(grep -c 'REVIEWER-LOCAL-START project=qrdump' '$LOGF') \$(grep -c 'REVIEWER-LOCAL-START project=gamma' '$LOGF')"
check "… REVIEWER-SKIPPED for qrdump"                       0 'REVIEWER-SKIPPED project=qrdump why=quick' cat "$LOGF"
rm -f "$QR128/HANDOFF_reviewer.md" "$QR128/BACKLOG.md" "$QR128/ASK_DENIZ.md"
cs reviewer runner qrdump cloud > /dev/null; cs reviewer runner gamma cloud > /dev/null
[ -z "$G128" ] || { sed -i.bak '/^REVIEW_FIRE_GAP_SEC=86400$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"; }
export FLARMONY_CLAUDE="$O128"
reset
