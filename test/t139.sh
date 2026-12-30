# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # ok() evals single-quoted conditions (as in run_tests.sh): the names they read look unused
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, cs, at, $DAY, $T, $CS, $ROOT, $LOGF): 3.0.139, what
# the hunt for defects found (the owner, 30 Dec 2026: "start an audit at once, let it read all the code, so that no such
# silly error happens again"). Most of it is one thing: "saved", "moved", "closed" said although the file was not written.
echo "== 3.0.139: nothing is confirmed that was not written"
reset; mkdir -p "$FLARMONY_STATE_DIR/projset" "$FLARMONY_STATE_DIR/audit"; G139="$HOME/gm/.flarmony-reports"; A139="$G139/ASK_DENIZ.md"; S139="$FLARMONY_STATE_DIR/projset/gamma"
mkdir -p "$G139/queue"; rm -f "$A139" "$G139/INBOX.md" "$G139/PERMISSIONS.md" "$G139"/next_prompt.md; PJ139="$FLARMONY_CONF_DIR/projects.conf"; cp "$PJ139" "$T/pj139"
hold139() { mkdir "$1.lock" && echo $$ > "$1.lock/pid"; }   # another process (this one, alive) is writing the file
try139() { env FLARMONY_KV_TRIES=2 "$CS" "$@"; }
sed -n -e "s|^ROOT=.*|ROOT='$ROOT'|" -e "s|^SELF=.*|SELF='$CS'|" -e '1,/^# -* main$/p' "$CS" > "$T/fl-lib139.sh"
L139() { bash -c ". '$T/fl-lib139.sh'; $1" _ "${2:-}"; }

# settings
cs project set gamma cap 3 > /dev/null; hold139 "$S139"
check "a setting that could not be written: said, not \"SET\""   2 'kaydedilemedi: .*Eski ayar duruyor.*\(gamma, cap\)' try139 project set gamma cap 9
check "… trial mode too"                                       2 'kaydedilemedi: ' try139 project set gamma dryrun on
check "… the auditor too"                                      2 'kaydedilemedi: ' try139 project set gamma auditor codex
absent "… nothing in the log says it was set"                  'PROJECT-SET project=gamma (cap=9|dryrun)|AUDITOR-SET' cat "$LOGF"
rm -rf "$S139.lock"
check "… the old value stands"                                 0 '^S\|gamma\|3\|' cs project set gamma show
check "… and it is set once the file is free"                  0 '^SET gamma cap 9$' cs project set gamma cap 9
mkdir "$FLARMONY_STATE_DIR/halt"
check "a halt that could not be written: said, not \"HALTED\""   2 'DURDURULAMADI' cs halt
absent "… nor logged"                                          ' HALT ' cat "$LOGF"
rmdir "$FLARMONY_STATE_DIR/halt"
printf 'a=1\nb=2\n' > "$T/kv139"; mkdir -p "$T/b139"; printf '#!/bin/sh\necho "grep: cannot read" >&2\nexit 2\n' > "$T/b139/grep"; chmod +x "$T/b139/grep"
PATH="$T/b139:$PATH" L139 'kv_set "$1" c 3' "$T/kv139" > /dev/null 2>&1
check "a state file that could not be read is not rewritten with one key" 0 '^a=1 b=2 $' sh -c "tr '\n' ' ' < '$T/kv139'"
L139 'kv_set "$1" a 5' "$T/kv139"; L139 'kv_set "$1" only 1' "$T/kv139b"; L139 'kv_set "$1" only 2' "$T/kv139b"
check "… readable: one key changed, the others kept"            0 '^b=2 a=5 only=2 $' sh -c "cat '$T/kv139' '$T/kv139b' | tr '\n' ' '"

# the queue
for n in 1 2 3; do printf '# Task Z%s — t\n\nx\n# end of prompt\n' "$n" > "$G139/queue/${n}0_Z$n.md"; done
check "queue move: the new order"                              0 '^10_Z3\.md 20_Z1\.md 30_Z2\.md $' sh -c "'$CS' queue move gamma Z3 1 | tr '\n' ' '"
printf '#!/bin/sh\necho x >> "%s/mvs"\n[ "$(wc -l < "%s/mvs")" -lt 2 ] || exit 1\nexec %s "$@"\n' "$T" "$T" "$(command -v mv)" > "$T/b139/mv"; chmod +x "$T/b139/mv"; rm -f "$T/b139/grep"
check "… a rename fails half way: said"                        2 'hiçbir görev kaybolmadı' env PATH="$T/b139:$PATH" "$CS" queue move gamma Z2 1
check "… every prompt is still in the queue"                   0 '^3$' sh -c "'$CS' queue gamma | grep -c Z"
ok "… none under another name"                                 '[ "$(ls "$G139/queue" | grep -cv "\.md$")" = 0 ]'
check "… and it is not logged as moved"                        0 '^1$' grep -c 'QUEUE-MOVED' "$LOGF"
rm -f "$T/b139/mv"; hold139 "$G139/queue/.order"
check "… while the queue is being changed: said"               2 'sıra şu an değişiyor' try139 queue move gamma Z2 1
FLARMONY_KV_TRIES=2 L139 'promote_next gamma'
ok "… and no prompt is taken from it meanwhile"                '[ ! -e "$G139/next_prompt.md" ]'
rm -rf "$G139/queue/.order.lock"; L139 'promote_next gamma'
ok "… after it the first one is"                               '[ -e "$G139/next_prompt.md" ] && [ "$(ls "$G139/queue" | grep -c .)" = 2 ]'
ok "… and the lock is given back"                              '[ ! -e "$G139/queue/.order.lock" ]'
rm -f "$G139/next_prompt.md" "$G139/queue"/*.md
for n in 1 2 3 4 5 6 7 8 9; do printf '# Task Y%s — t\n\nx\n# end of prompt\n' "$n" > "$G139/queue/${n}0_Y$n.md"; done
printf '# Task Y10 — t\n\nx\n# end of prompt\n' > "$G139/queue/95_Y10.md"
check "ten prompts: still in order (100 does not sort before 20)" 0 '^Y1 Y2 Y3 Y4 Y5 Y6 Y7 Y8 Y10 Y9 $' sh -c "'$CS' queue move gamma Y10 9 | sed 's/^[0-9]*_//; s/\.md\$//' | tr '\n' ' '"
rm -f "$G139/queue"/*.md

# messages
hold139 "$G139/INBOX.md"
check "a message while the inbox is being written: said"       2 'mesaj yazılamadı' try139 msg add gamma "Merhaba"
ok "… not half there"                                          '! grep -q Merhaba "$G139/INBOX.md" 2> /dev/null'
rm -rf "$G139/INBOX.md.lock"
for n in 1 2 3 4 5; do cs msg add gamma "mesaj $n" > /dev/null 2>&1 & done; wait
check "five messages at once: five numbers"                    0 '^M1 M2 M3 M4 M5 $' sh -c "sed -n 's/^## \(M[0-9]*\) .*/\1/p' '$G139/INBOX.md' | sort | tr '\n' ' '"
check "… every one is there"                                   0 '^5$' grep -c '^\*\*Deniz:\*\* mesaj [1-5]$' "$G139/INBOX.md"

# the project list
hold139 "$PJ139"; mkdir -p "$HOME/new139"
check "the project list is being written: a new project says so" 2 'proje listesini şu an başka bir işlem yazıyor' try139 project add new139 --path "$HOME/new139"
check "… a priority too"                                       2 'proje listesini şu an' try139 project set gamma prio 1
check "… a removal too, and nothing is said to be removed"     2 'proje listesini şu an' try139 project rm gamma
absent "… none is in the log"                                  'PROJECT-(ADD|RM)' cat "$LOGF"
ok "… the list is as it was"                                   'cmp -s "$PJ139" "$T/pj139"'
rm -rf "$PJ139.lock"
printf '%s' "$(cat "$PJ139")" > "$PJ139"   # an editor left the last line without its end
cs project add new139 --path "$HOME/new139" > "$T/add139" 2>&1 & cs project set gamma prio 1 > /dev/null 2>&1 & wait
check "a new project and a priority at once: both are kept"    0 '^2$' grep -cE '^new139 \| 2 |^gamma +\| 1 \|' "$PJ139"
check "… the line before it is still a line of its own"        0 '^gamma .*test$' cat "$PJ139"
check "… removed again"                                        0 '^REMOVED new139 ' cs project rm new139
ok "… nothing is left beside the list"                         '[ "$(ls "$FLARMONY_CONF_DIR" | grep -cE "projects\.conf\.")" = 0 ]'
cp "$T/pj139" "$PJ139"; rm -rf "$HOME/new139"

# an audit question whose file is away just now, and one somebody took out of the file
N139=$(( $(date +%s) - 60 )); printf 'x t=%s AUDIT-ASKED project=gamma task=K1 q=Q1 auditor=codex\nx t=%s AUDIT-ASKED project=gamma task=K2 q=Q2 auditor=codex\n' "$N139" "$N139" >> "$LOGF"
cs rate gamma K1 good > /dev/null 2>&1; cs dispatch > /dev/null 2>&1
absent "the questions file is not there: nothing is closed"    'AUDIT-CLOSED project=gamma q=Q1' cat "$LOGF"
check "… said once, not at every dispatch"                     0 '^1$' grep -c 'STATE-WRITE-FAILED .*project=gamma pending=1 reason=no-file q=Q1$' "$LOGF"
printf '# Ask Deniz — gamma\n\n## Q1 · 2026-12-30 · K1 · open\n**Question:** Denetim?\n**Audit:** K1 codex bad\n**Asked by:** Flarmony\n**Answer:**\n' > "$A139"
cs rate gamma K2 ok > /dev/null 2>&1
check "… it is back: closed"                                   0 'AUDIT-CLOSED project=gamma q=Q1 task=K1 via=rating$' cat "$LOGF"
check "… in the file"                                          0 '^## Q1 .* answered$' cat "$A139"
check "a question somebody took out of the file: closed, and said so" 0 'AUDIT-CLOSED project=gamma q=Q2 task=K2 via=rating question=gone$' cat "$LOGF"
echo 100 > "$FLARMONY_STATE_DIR/audit/picked_upto"
L139 'LOG=/nonexistent/events.log; audit_pick_tend' > /dev/null 2>&1
check "the log could not be read: the audit's place in it stays" 0 '^100$' cat "$FLARMONY_STATE_DIR/audit/picked_upto"
L139 'audit_pick_tend'; ok "… read: it moves on"                '[ "$(cat "$FLARMONY_STATE_DIR/audit/picked_upto")" -gt 100 ]'

# a permission is granted only when it is written
printf '# Permissions\n\n## P1 · 2026-12-30 · G1 · asked-Q3\n**Write:** ~/x139\n**Why:** test\n**Answer:**\n' > "$G139/PERMISSIONS.md"
hold139 "$G139/PERMISSIONS.md"
check "a permission's state that could not be written: said"   0 'STATE-WRITE-FAILED .*key=permission project=gamma pending=1 p=P1$' sh -c "FLARMONY_KV_TRIES=2 bash -c \". '$T/fl-lib139.sh'; perm_state gamma P1 granted\"; cat '$LOGF'"
rm -rf "$G139/PERMISSIONS.md.lock"; rm -f "$G139/PERMISSIONS.md"

# the auditor's own usage limit (a field case of the same evening: the hunt used Codex's limit up)
E139=1798661220; X139="$(printf 'ERROR: You\342\200\231ve hit your usage limit. Upgrade to Pro (https://chatgpt.com/explore/pro), visit https://chatgpt.com/settings/usage to purchase more credits or try again at Dec 31st, 2026 3:50 AM.')"
printf 'x\n%s\n' "$X139" > "$T/x139"
check "Codex's limit message (a typographic apostrophe) is seen" 0 "^ERROR: You've hit your usage limit" L139 'limit_line "$1"' "$T/x139"
check "… with the day and the hour it names (+2 min)"          0 '^1798678320$' env FLARMONY_NOW="$E139" bash -c ". '$T/fl-lib139.sh'; codex_reset_epoch \"\$1\"" _ "$X139"
check "… an hour alone: today's, or tomorrow's"                0 '^1798664520 1798662120$' env FLARMONY_NOW="$E139" bash -c ". '$T/fl-lib139.sh'; echo \$(codex_reset_epoch 'or try again at 12:00 AM.') \$(codex_reset_epoch 'try again at 11:20 PM')"
check "… the older words still"                                0 '^1798668720$' env FLARMONY_NOW="$E139" bash -c ". '$T/fl-lib139.sh'; codex_reset_epoch 'or try again in 2 hours 5 minutes.'"
cs project set gamma auditor codex > /dev/null; mkdir -p "$G139/denetim"; : > "$LOGF"
printf 'x t=%s AUDIT-PICK project=gamma task=L1 week=1 pct=100\nx t=%s AUDIT-START project=gamma task=L1 auditor=codex\n' "$(( E139 - 90 ))" "$(( E139 - 60 ))" >> "$LOGF"
printf 'pid=1\nproject=gamma\ntask=L1\nauditor=codex\n' > "$FLARMONY_STATE_DIR/audit/current"
printf 'RATING: failed (codex exit 1)\n%s\n' "$X139" > "$G139/denetim/L1.md"
at "$E139" _audit-ended gamma L1 > /dev/null 2>&1
check "an audit that meets the limit: said, until when"        0 'USAGE-LIMIT project=gamma until=1798678320 motor=codex$' cat "$LOGF"
check "… it is no failed try"                                  0 'AUDIT-END project=gamma task=L1 auditor=codex rating=limit$' cat "$LOGF"
sed -i.bak 's/^AUDIT_AI=off/AUDIT_AI=on/' "$FLARMONY_CONF_DIR/policy.conf"
printf 'x t=%s AUDIT-START project=gamma task=L1 auditor=codex\nx t=%s AUDIT-END project=gamma task=L1 auditor=codex rating=limit\n' "$E139" "$E139" >> "$LOGF"
check "… however often: the pick stays the auditor's, not the owner's" 0 '^gamma\|L1\|-\|-\|queued\|-\|codex\|' at "$E139" rate status
at $(( E139 + 60 )) dispatch > /dev/null 2>&1
check "… and none is started while the limit lasts"            0 '^2$' grep -c 'AUDIT-START project=gamma task=L1' "$LOGF"
mv "$FLARMONY_CONF_DIR/policy.conf.bak" "$FLARMONY_CONF_DIR/policy.conf"
mkdir -p "$FLARMONY_STATE_DIR/appraise/gamma"; rm -f "$FLARMONY_STATE_DIR/usage_hold.codex"
printf 'pid=1\nid=ap1\ndir=\nproject=gamma\nmodel=gpt-x\nvia=schedule\n' > "$FLARMONY_STATE_DIR/appraise/current"; printf 'read a file\n%s\n%s\ntokens used\n148.160\n' "$X139" "$X139" > "$FLARMONY_STATE_DIR/appraise/gamma/ap1.md.log"
at "$E139" _appraise-ended ap1 1 gamma > /dev/null 2>&1
check "an appraisal that meets it: it waits, said"             0 'APPRAISE-WAIT id=ap1 project=gamma reason=limit until=1798678320$' cat "$LOGF"
check "… its request is there again, as it was"                0 '^id=ap1 model=gpt-x after= via=schedule $' sh -c "tr '\n' ' ' < '$FLARMONY_STATE_DIR/appraise/gamma/request'"
at $(( E139 + 120 )) dispatch > /dev/null 2>&1
ok "… not started before the limit opens, nor said twice"      '[ -f "$FLARMONY_STATE_DIR/appraise/gamma/request" ] && [ "$(grep -c "APPRAISE-WAIT" "$LOGF")" = 1 ]'
rm -rf "$FLARMONY_STATE_DIR/appraise" "$FLARMONY_STATE_DIR/usage_hold.codex" "$G139/denetim"

# shortened text keeps every whole letter
check "160 bytes of a text of ş only: 80 letters, not none"    0 '^160$' L139 'i=0; s=; while [ $i -lt 81 ]; do s="${s}ş"; i=$((i+1)); done; printf "%s\n" "$s" | cut_text 160 | tr -d "\n" | wc -c | tr -d " "'
check "… emoji too: the last whole one stays"                  0 '^😀😀$' L139 'printf "😀😀😀\n" | cut_text 11'
check "… a limit between two letters takes none away"          0 '^ığ$' L139 'printf "ığş\n" | cut_text 4'

# an install in another folder
I139="$T/i139"; mkdir -p "$I139"
IN139() { env -u FLARMONY_STATE_DIR -u FLARMONY_CONF_DIR HOME="$I139" "$CS" init --no-scheduler --no-agents; }
check "init in another folder: ~/flarmony leads to it (the app looks there)" 0 "^OK    link: $I139/flarmony -> " IN139
ok "… and it runs from there"                                  '[ "$("$I139/flarmony/bin/flarmony" version 2> /dev/null | cut -d" " -f1)" = flarmony ]'
absent "… a second init says nothing about it"                 'link:|is not this Flarmony' IN139
rm -f "$I139/flarmony"; mkdir "$I139/flarmony"; : > "$I139/flarmony/mine"
check "… another folder of that name: left alone, said"        0 'WARN  .*/flarmony is not this Flarmony' IN139
ok "… untouched"                                               '[ -f "$I139/flarmony/mine" ] && [ ! -L "$I139/flarmony" ]'

# the Windows setup and the app (their own languages: read here, run by desktop/test and on Windows)
ok "Windows setup: \"no problems\" only after doctor's own last line" 'grep -q "doctor: .d+ error" "$ROOT/windows/setup/setup-work.ps1" && grep -q "r.Code -eq 0 -and .errs -eq 0" "$ROOT/windows/setup/setup-work.ps1"'
ok "app: a read that failed keeps the numbers read before"     '[ "$(grep -c "await _readOr" "$ROOT/desktop/lib/src/model.dart")" -ge 8 ]'
rm -rf "$A139" "$G139/INBOX.md" "$I139"
