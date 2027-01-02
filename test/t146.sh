# shellcheck shell=bash
# 3.0.146: what the bug hunt of 1 January 2027 found in the engine (parts 04, 05, 06, 08).
# Sourced by test/run_tests.sh.
# shellcheck disable=SC2016,SC2034,SC2154
echo "== 3.0.146: stop everything, go on"
reset; mkdir -p "$FLARMONY_STATE_DIR"; S146="$FLARMONY_STATE_DIR"; G146="$HOME/gm/.flarmony-reports"; mkdir -p "$G146"
sed -n -e "s|^ROOT=.*|ROOT='$ROOT'|" -e "s|^SELF=.*|SELF='$CS'|" -e '1,/^# -* main$/p' "$CS" > "$T/fl-lib146.sh"
L146() { bash -c ". '$T/fl-lib146.sh'; $1" _ "${2:-}" "${3:-}" "${4:-}"; }
rev146() { mkdir -p "$S146/reviewer"; sleep 300 & R146=$!; printf 'pid=%s\nrunning=1\nslot=1\nstarted=%s\nsid=\nlog=/dev/null\nasap=\npst=%s\n' "$R146" "$(date +%s)" "$(L146 'pid_started "$1"' "$R146")" > "$S146/reviewer/gamma.local"; }
rev146
check "halt: a reviewer's turn on this machine is stopped too"  0 '^HALTED: no new task starts; 1 running run\(s\) stopped ' cs halt
ok "… its process is gone"                                      '! kill -0 "$R146" 2> /dev/null'
check "… it is not running any more, and goes on later"         0 '^running=0$' cat "$S146/reviewer/gamma.local"
check "… as soon as it may"                                     0 '^asap=1$' cat "$S146/reviewer/gamma.local"
check "… logged"                                                0 "RUN-STOP project=gamma pid=$R146 what=reviewer" cat "$LOGF"
wait "$R146" 2> /dev/null; cs resume > /dev/null
rev146; cs halt --keep-running > /dev/null
ok "… not with --keep-running"                                  'kill -0 "$R146" 2> /dev/null && [ ! -e "$S146/halt.stop-runs" ]'
FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" halt > /dev/null
ok "… from a chat: asked"                                       '[ -e "$S146/halt.stop-runs" ]'
L146 halt_tend; sleep 0.3
ok "… the next dispatch stops it"                               '! kill -0 "$R146" 2> /dev/null && [ ! -e "$S146/halt.stop-runs" ]'
wait "$R146" 2> /dev/null; cs resume > /dev/null
printf 'pid=%s\nrunning=1\nstarted=%s\npst=Mon Jan  1 00:00:00 2001\n' "$$" "$(date +%s)" > "$S146/reviewer/gamma.local"
check "another program that got its number is no reviewer"      0 '^HALTED: no new task starts; 0 running' cs halt
rm -f "$S146/reviewer/gamma.local"; cs resume > /dev/null
cs budget stop > /dev/null; cs halt > /dev/null
check "a stop set before the halt stays after it"               0 '^RESUMED \(budget stop: new tasks wait, as before the halt\)$' cs resume
check "… really"                                                0 '^stop$' cs budget
cs budget normal > /dev/null
check "a run never halts"                                       2 'a run of gamma never does' env FL_P=gamma "$CS" halt
check "… nor resumes"                                           2 'a run of gamma never does' env FL_P=gamma "$CS" resume
check "… nor changes the budget"                                2 'a run of gamma never does' env FL_P=gamma "$CS" budget normal
echo "== 3.0.146: a project's settings"
P146="$S146/projset/gamma"; mkdir -p "$S146/projset"; rm -f "$P146"
printf 'dryrun=1\r\n' > "$P146"
check "a trial mode with a Windows line end: no task starts"    0 '^PAUSED reason=settings' sh -c "printf '# Task G61 — x\n# end of prompt\n' > '$G146/next_prompt.md'; '$CS' tick gamma"
printf 'hours=9-\n' > "$P146"
check "… hours cut in the middle: the same"                     0 '^PAUSED reason=settings' cs tick gamma
rm -f "$P146" "$G146/next_prompt.md"
sed -i.bak '/^DAILY_TASK_CAP=/d' "$FLARMONY_CONF_DIR/policy.conf" 2> /dev/null; cp "$FLARMONY_CONF_DIR/policy.conf" "$T/pol146" 2> /dev/null; echo 'DAILY_TASK_CAP=3' >> "$FLARMONY_CONF_DIR/policy.conf"
cs project set gamma cap off > /dev/null
check "no limit, where every project has one: no limit"         0 '^0$' L146 'proj_cap gamma'
cp "$T/pol146" "$FLARMONY_CONF_DIR/policy.conf"; cs project set gamma cap off > /dev/null
check "… where none has: nothing is kept"                       0 '^cap=$' cat "$P146"
printf 'agent=claude\nexecutor_model=opus\nexecutor_model_for=claude\n' > "$P146"
FLARMONY_CODEX="$T/nocodex" cs project set gamma executor codex > /dev/null 2>&1
printf 'agent=codex\nexecutor_model=gpt-6.2-sol\nexecutor_model_for=codex\nexecutor_model_claude=opus\n' > "$P146"
cs project set gamma executor claude > /dev/null
check "the executor changed back: its own model again"          0 '^executor_model=opus$' cat "$P146"
check "… the other tool's is kept"                              0 '^executor_model_codex=gpt-6\.2-sol$' cat "$P146"
rm -f "$P146"
echo "== 3.0.146: reasons, the score"
check "a reason for an id with a hyphen is kept"                0 '^MY-APP12\|' sh -c "'$CS' reviewer start gamma > /dev/null; '$CS' reviewer end gamma --accepted MY-APP12 --rejected - --reasons 'MY-APP12: it does what was asked' ok > /dev/null; cat '$S146/reasons/gamma'"
check "… said once, not from the notes too"                     0 '^1$' sh -c "grep -c '^MY-APP12|' '$S146/reasons/gamma'"
check "score --days without a number: said, not for ever"       2 'score: --days' cs score --days
check "… a leading zero is a number"                            0 '' cs score --days 08
echo "== 3.0.146: a file whose name is not ASCII"
R146g="$T/r146"; mkdir -p "$R146g"; git -C "$R146g" init -q; git -C "$R146g" -c user.name=t -c user.email=t@example.org commit -q --allow-empty -m a
printf 'x\n' > "$R146g/açıklama.md"; git -C "$R146g" add -A; git -C "$R146g" -c user.name=t -c user.email=t@example.org commit -q -m b
check "açıklama.md is no product code"                          0 '^0$' L146 'code_change "$1" HEAD~1 HEAD' "$R146g"
printf 'x\n' > "$R146g/çizim.dart"; git -C "$R146g" add -A; git -C "$R146g" -c user.name=t -c user.email=t@example.org commit -q -m c
check "… çizim.dart is"                                         0 '^1$' L146 'code_change "$1" HEAD~1 HEAD' "$R146g"
ok "… commits git does not know: no answer"                     '! L146 "code_change \"\$1\" 1234567 HEAD" "$R146g"'
rm -rf "${R146g:?}"
echo "== 3.0.146: permissions"
YN146() { L146 'perm_yes_no "$1"' "$1"; }
check "\"Onaylamıyorum\" is a no"                               0 '^no$' YN146 "Onaylamıyorum"
check "… \"Onaylıyorum\" a yes"                                 0 '^yes$' YN146 "Onaylıyorum"
check "… \"A) Ver (kalıcı).\""                                  0 '^yes$' YN146 "A) Ver (kalıcı)."
check "… \"B) Verme.\""                                         0 '^no$' YN146 "B) Verme."
check "… \"tamam değil\" is neither"                            0 '^$' YN146 "tamam değil"
check "… \"vereceğim\" neither"                                 0 '^$' YN146 "vereceğim"
check "… \"onaydan önce bakalım\" neither"                      0 '^$' YN146 "onaydan önce bakalım"
PF146="$G146/PERMISSIONS.md"; A146="$G146/ASK_DENIZ.md"; rm -f "$PF146" "$A146"
pe146() { printf '## %s · 2027-01-02 · G90 · open\n**Kind:** %s\n**Value:** %s\n**Why:** x\n**Answer:**\n' "$1" "$2" "$3"; }
q146() { sed -n "s/^## $1 .* · asked-\(Q[0-9]*\)\$/\1/p" "$PF146"; }
cs project set gamma sandbox on > /dev/null
# shellcheck disable=SC2088  # a literal ~, as a request writes it
{ echo "# Permissions"; pe146 P1 host a.example.org; pe146 P2 write '~/Build:Cache'; pe146 P1 host b.example.org; } > "$PF146"
L146 perms_tend
check "two requests with one number: the second gets its own"   0 '^## P3 · 2027-01-02 · G90 · asked-Q[0-9]+$' cat "$PF146"
check "a folder with a colon in its name: refused"              0 'PERMISSION-REFUSED project=gamma p=P2 kind=write why=a-folder-whose-name' cat "$LOGF"
QA146="$(q146 P1)"; QB146="$(q146 P3)"
sed -i.bak "s/b\.example\.org/evil.example.net/" "$PF146"; rm -f "$PF146.bak"
cs asks answer gamma "$QA146" "A) Ver (kalıcı)." > /dev/null; cs asks answer gamma "$QB146" "A) Ver (kalıcı)." > /dev/null
L146 perms_tend
check "a yes gives the one that was asked"                      0 '^net=a\.example\.org$' cat "$P146"
check "… a request changed after it: open again"                0 '^## P3 · 2027-01-02 · G90 · open$' cat "$PF146"
L146 perms_tend
check "… and asked anew, with what it says now"                 0 "^\*\*Permission:\*\* P3 host evil\.example\.net\$" cat "$A146"
QC146="$(q146 P3)"; printf 't=%s\n' x > /dev/null
printf '%s t=%s ASK-ANSWERED project=gamma q=%s via=app\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$(date +%s)" "$QC146" >> "$LOGF"
awk -v q="$QC146" '/^## Q[0-9]+ /{c=($2==q)} c && /^\*\*Answer:\*\*$/ { $0 = "**Answer:** A) Ver" } { print }' "$A146" > "$T/a146" && cp "$T/a146" "$A146"
L146 perms_tend
absent "an answer and a log line a run wrote give nothing"      'evil' cat "$P146"
ok "… nor does the folder it may write hold the answer"         'grep -q "^$QC146.ask=P3|host|evil.example.net$" "$S146/guard/perms/gamma"'
cs asks answer gamma "$QC146" "Onaylamıyorum" > /dev/null; L146 perms_tend
check "a no in those words: denied"                             0 "PERMISSION-DENIED project=gamma p=P3 kind=host q=$QC146" cat "$LOGF"
pe146 P4 host c.example.org >> "$PF146"; L146 perms_tend; QD146="$(q146 P4)"
sed -i.bak 's/^\(## P4 .*\) · asked-Q[0-9]*$/\1 · open/' "$PF146"; rm -f "$PF146.bak"; L146 perms_tend
check "a question whose number was not noted is not asked twice" 0 "^## P4 · 2027-01-02 · G90 · asked-$QD146\$" cat "$PF146"
printf '## P5 · 2027-01-02 · G90 · open\r\n**Kind:** command\r\n**Value:** launchctl print gui/501\r\n**Why:** x\r\n**Answer:**\r\n' >> "$PF146"; L146 perms_tend
check "a file with Windows line ends is read"                   0 '^## P5 · 2027-01-02 · G90 · asked-Q[0-9]+$' cat "$PF146"
cs asks answer gamma "$(q146 P5)" "evet" > /dev/null; L146 perms_tend
check "a command: both of its settings"                         0 '^nosandbox=launchctl print gui/501$' cat "$P146"
check "… the guard's too"                                       0 '^allowcmd=launchctl print gui/501$' cat "$P146"
cs project set gamma sandbox off > /dev/null; rm -f "$P146" "$PF146" "$A146" "$S146/guard/perms/gamma"
echo "== 3.0.146: records of a background process, options, init"
L146 'mkdir -p "$STATE/app"; printf "pid=%s\nid=x1\npst=Mon Jan  1 00:00:00 2001\n" "$$" > "$STATE/app/current"; run_is_own "$STATE/app/current"' > /dev/null 2>&1
check "a number given again is not that process"                1 '' L146 'run_is_own "$STATE/app/current"'
rm -f "$S146/app/current"
printf 'x\n' > "$T/rec146"; touch -t "$(date -d '-3 hours' +%Y%m%d%H%M 2> /dev/null || date -v-3H +%Y%m%d%H%M)" "$T/rec146"; rm -f "$S146/sleeps"
check "over its time by the clock"                              0 '' L146 'date +%s > "$STATE/dispatch.last"; awake_over "$1" 15' "$T/rec146"
check "… not when the machine slept through it"                 1 '' L146 'printf "%s %s\n" "$(( $(now) - 60 ))" 10500 > "$STATE/sleeps"; awake_over "$1" 15' "$T/rec146"
rm -f "$S146/sleeps" "$S146/dispatch.last" "$T/rec146"
check "preview request --target without a value: said"          2 '\-\-target' cs preview request --target
check "task done --note without a value: said"                  2 'needs a value|usage' cs task "done" gamma G1 --note
rm -f "$S146/preview.request"
I146="$(cs preview request | sed -n 's/^REQUESTED \([^ ]*\) .*/\1/p')"
check "a second preview request: told of the first"             2 "$I146 waits" cs preview request
mkdir -p "$S146/preview"; printf 'id=%s\ntarget=elsewhere\n' "$I146" > "$S146/preview.request"; L146 preview_tend
check "… a refused one has an answer"                           1 "^REFUSED $I146 \(bad-target\)" cs preview status "$I146"
check "app flutter where the dispatch builds none: said"        2 'the dispatch does not build it' env FLARMONY_PLATFORM=Linux MAC_APP=swift bash -c 'cd /; . "$1"; MAC_APP=swift; cmd_app flutter' _ "$T/fl-lib146.sh"
printf 'FLARMONY_STATE_DIR\n%s\n' "$S146" > "$T/job146"; printf 'FLARMONY_CONF_DIR\n%s\n' "$FLARMONY_CONF_DIR" >> "$T/job146"
S146e() { L146 'plain() { printf "%s" "$1"; }; sched_env_in "$1" plain' "$1"; }
check "the dispatch job has the folders asked for"              0 '' S146e "$T/job146"
sed "s|^$S146\$|/elsewhere|" "$T/job146" > "$T/job146b"
check "… one on another state folder is not the current one"    1 '' S146e "$T/job146b"
check "… nor one with a folder nobody asked for"                1 '' env -u FLARMONY_CONF_DIR bash -c 'plain() { printf "%s" "$1"; }; . "$1"; sched_env_in "$2" plain' _ "$T/fl-lib146.sh" "$T/job146"
dv146() { : > "$LOGF"; d146="$(( $(date +%s) - 100 ))"; printf '%s\n' "$1" | while IFS= read -r l146; do [ -n "$l146" ] && printf 'x t=%s %s\n' "$(( d146 + ${l146%% *} ))" "${l146#* }"; done >> "$LOGF"; L146 deploy_verify_tend; }
dv146 "-50 RUN-START project=gamma run=r1 session=
-40 TASK-START project=gamma task=G7 session=
0 DEPLOY version=9.9.9 sha=abc
20 RUN-END project=gamma run=r1 rc=0
25 TASK-DONE project=gamma task=G7 status=blocked session="
check "a release's check: a task on Codex is looked at too"     0 'DEPLOY-VERIFIED .*running=1 ended_ok=1 .*tasks=G7:blocked tasks_not_done=1$' cat "$LOGF"
dv146 "-50 RUN-START project=gamma run=r1 session=s1
-40 TASK-START project=gamma task=G8 session=s1
-5 TASK-DONE project=gamma task=G8 status=done session=s1
0 DEPLOY version=9.9.9 sha=abc
20 RUN-END project=gamma run=r1 rc=0"
check "… one done just before the release is done"              0 'DEPLOY-VERIFIED .*tasks=G8:done tasks_not_done=0$' cat "$LOGF"
: > "$LOGF"
echo "== 3.0.146: the test gate"
reset; mkdir -p "$FLARMONY_STATE_DIR"; R146="$HOME/gm"; E146="$S146/executors/gamma"; mkdir -p "$S146/executors"
[ ! -d "$R146/.git" ] || mv "$R146/.git" "$T/gm146.git"   # its own history for these tests; the old one comes back after them
git -C "$R146" init -q; gc146() { git -C "$R146" -c user.name=t -c user.email=t@example.org commit -q --allow-empty -m "$1"; }
gc146 a; gc146 b
cs project gate gamma --set true > /dev/null
check "a test command of two lines: refused, said how"          2 'tek satır|one line' cs project gate gamma --set $'cd x\nmake test'
check "… an empty one"                                          2 'usage' cs project gate gamma --set '  '
h146() { git -C "$R146" rev-parse --short=10 HEAD; }
end146() { printf 'state=idle\nlast_task=%s\nlast_status=done\nlast_done_at=%s\nlast_head=%s\n' "$1" "$2" "$(h146)" > "$E146"; }
gate146() { L146 'gate_tend gamma'; for _ in 1 2 3 4 5 6 7 8 9 10; do [ "$(sed -n 's/^gate_result=//p' "$E146")" = running ] || break; sleep 0.3; done; }
N146="$(date +%s)"; end146 G1 "$N146"; gate146
check "the gate passed: the commit it tested may go out"        0 "^ok_head=$(h146)\$" cat "$E146"
sed -i.bak "s/^last_done_at=.*/last_done_at=$(( N146 + 5 ))/" "$E146"; rm -f "$E146.bak"
check "a second end of the same task: its tests are due again"  0 '' L146 'gate_pending gamma'
end146 G2 "$N146"; git -C "$R146" checkout -q --detach HEAD~1 2> /dev/null; gate146
ok "another commit was there when it ran: nothing is let out"   'grep -q "^gate_result=pass" "$E146" && ! grep -q "^ok_head=" "$E146"'
git -C "$R146" checkout -q - 2> /dev/null
cs project gate gamma --set false > /dev/null; end146 G3 "$(( N146 - 60 ))"; echo G3 > "$G146/REVIEWED"
touch -t "$(date -d '-30 seconds' +%Y%m%d%H%M.%S 2> /dev/null || date -v-30S +%Y%m%d%H%M.%S)" "$G146/REVIEWED"
printf '# Task G3 — x\n\nStatus: done\n' > "$G146/task_G3.md"; gate146
check "tests that failed after the review hold the queue"       0 '^G3\|gate-failed\|' L146 'held_after gamma'
check "… the reviewer is told"                                  0 '^verdict\|GATE-FAILED task=G3' cs review gamma
sleep 1; echo G3 > "$G146/REVIEWED"
check "… looked at since: it goes on"                           0 '^$' L146 'held_after gamma'
printf '%s t=%s TASK-DONE project=gamma task=G3 status=done took=60\n%s t=%s GATE-FAIL project=gamma task=G3 rc=1\n' x "$N146" x "$(( N146 + 1 ))" > "$LOGF"
check "the task is not a done one in the list"                  0 '^K\|gamma\|G3\|[0-9]+\|[0-9]+\|gate-failed\|' L146 'task_records 1'
check "… nor in the count"                                      0 '^O\|gamma\|0\|0\|0$' cs stats --records
end146 G4 "$N146"; cs halt > /dev/null; L146 'gate_tend gamma'
ok "after \"stop everything\" no gate starts"                   '! grep -q "^gate_result=" "$E146"'
cs resume > /dev/null; C146g="$FLARMONY_CONF_DIR/rollout/gamma/gate.txt"; chmod 000 "$C146g"
if [ ! -r "$C146g" ]; then check "a gate that cannot be read is not \"no gate\"" 0 '^exit 127$' L146 'gate_cmd gamma'; fi
chmod 644 "$C146g"; cs project gate gamma --clear > /dev/null
printf 'state=idle\nlast_task=G5\nlast_status=done\nlast_done_at=%s\ncheck_due=G5 %s %s %s\n' "$N146" "$(git -C "$R146" rev-parse --short=10 HEAD~1)" "$(h146)" "$(( N146 - 700 ))" > "$E146"
L146 'checks_tend gamma'
check "an end cut off before its commits were looked through: done now" 0 '^check_due=$' cat "$E146"
rm -f "$E146" "$G146/REVIEWED" "$G146/task_G3.md" "$G146/GATE_FAILED.md"
echo "== 3.0.146: protected files and secrets in commits"
P146f="$FLARMONY_CONF_DIR/rollout/gamma/protected.txt"; mkdir -p "${P146f%/*}"; printf 'config/*.json\r\n' > "$P146f"
mkdir -p "$R146/config"; echo 1 > "$R146/config/Üretim Ayarları.json"; git -C "$R146" add -f config; gc146 c; B146="$(h146)"
git -C "$R146" mv "config/Üretim Ayarları.json" taşındı.txt; gc146 d; : > "$LOGF"
L146 'protected_check gamma G6 "$1" HEAD' "$B146"
check "a protected file moved away, a space and Turkish letters in its name" 0 'PROTECTED project=gamma task=G6 files=config/' cat "$LOGF"
rm -f "$P146f" "$G146/ASK_DENIZ.md"
sh146() { L146 'secret_hits "$1" "$2" HEAD' "$R146" "$1"; }
ga146() { git -C "$R146" add -f "$@"; }
B146="$(h146)"; printf 'url: "postgres%s://app:p%%40ssw0rdx@db.example.com/app"\n' ql > "$R146/a146.yaml"; ga146 a146.yaml; gc146 e
check "a database password with a %40 in it is a password"      0 '^a146\.yaml:connection-string$' sh146 "$B146"
B146="$(h146)"; printf 'url: "postgres%s://app:%%PASSWORD%%@db.example.com/app"\nu2: "mysql://a:%%s@db.example.com/x"\n' ql > "$R146/b146.yaml"; ga146 b146.yaml; gc146 f
check "… a template is none"                                    0 '^$' sh146 "$B146"
B146="$(h146)"; printf '*.cfg binary\n' > "$R146/.gitattributes"; printf 'key=%s%s\n' sk_live_ 0123456789abcdefABCD > "$R146/x146.cfg"; ga146 .gitattributes x146.cfg; gc146 g
check "a key in a file git calls binary"                        0 '^x146\.cfg:stripe$' sh146 "$B146"
B146="$(h146)"; git -C "$R146" checkout -q -b side; echo s > "$R146/s146.txt"; ga146 s146.txt; gc146 s; git -C "$R146" checkout -q -; echo m > "$R146/m146.txt"; ga146 m146.txt; gc146 m
git -C "$R146" -c user.name=t -c user.email=t@example.org merge -q --no-ff --no-commit side > /dev/null 2>&1; printf '%s%s\n' sk_live_ 0123456789abcdefABCD >> "$R146/m146.txt"; ga146 m146.txt; gc146 merged
echo m > "$R146/m146.txt"; ga146 m146.txt; gc146 gone
check "… one a merge added and a later commit took out"         0 '^m146\.txt:stripe$' sh146 "$B146"
echo "== 3.0.146: the nightly push, questions, leftovers"
git -C "$R146" remote add origin https://github.com/deniz/gamma.git
check "origin where the record says"                            0 '' L146 'ci_remote_ok "$1" deniz/gamma' "$R146"
git -C "$R146" remote set-url --push origin https://github.com/else/gamma.git
check "… another address to push to: refused"                   1 '' L146 'ci_remote_ok "$1" deniz/gamma' "$R146"
git -C "$R146" remote remove origin
check "question hours written 08 18"                            0 '^(8|18)$' L146 'ASK_WINDOWS="08 18"; t="$(ask_next_window "$(now)")"; echo $(( (t + TZ_OFFSET_SEC) % 86400 / 3600 ))'
printf '# Ask Deniz\n\n## Q1 · 2027-01-01 · G1 · open\n**Question:** x?\n**Options:** A) a B) b\n**Default:** A\n**Risk:** low\n**Answer:** B, bunu istiyorum\n' > "$G146/ASK_DENIZ.md"
check "a default never goes over an answer that stands there"   2 'Q1' L146 'asks_answer gamma Q1 A "" default'
check "… which is still there"                                  0 '^\*\*Answer:\*\* B, bunu istiyorum$' cat "$G146/ASK_DENIZ.md"
rm -f "$G146/ASK_DENIZ.md"
touch "$G146/notes.gone.20261231.md" "$G146/x.gone.123.456"; rm -f "$S146/gone.last"; L146 gone_tend
ok "a file of the project with such a name stays"               '[ -e "$G146/notes.gone.20261231.md" ] && [ ! -e "$G146/x.gone.123.456" ]'
rm -f "$G146/notes.gone.20261231.md"
RD146="$(L146 'echo "$RESID"')"
res146() { mkdir -p "$RD146"; printf 'project=gamma\nwhat=web\nuntil=%s\nstop=%s\n' "$(( $(date +%s) - 1200 ))" "$1" > "$RD146/gamma__web"; : > "$LOGF"; L146 resident_tend; for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do grep -q "RESIDENT-STOP" "$LOGF" && break; sleep 0.5; done; }
res146 'exit 3'
check "something left running whose stop fails: said"           0 'RESIDENT-STOP project=gamma what=web rc=3$' cat "$LOGF"
ok "… its record stays"                                         '[ -f "$RD146/gamma__web" ]'
res146 true
check "… one that stopped"                                      0 'RESIDENT-STOP project=gamma what=web$' cat "$LOGF"
ok "… its record goes"                                          '[ ! -f "$RD146/gamma__web" ]'
echo "== 3.0.146: CLAUDE.md around Flarmony's section"
printf '# Ours\n\n## Executor scheduling and the heavy-step lock\nold\n~~~\n## in a block\n~~~\n\n  ## Our own rules\nkeep me\n' > "$T/cm146"; printf '## Executor scheduling and the heavy-step lock\nnew\n\n' > "$T/sec146"
check "a heading two spaces in ends it: the project's part stays" 0 '^keep me$' L146 'section_replace "$1" "$2"' "$T/cm146" "$T/sec146"
check "… the old section is gone"                               0 '^0$' L146 'section_replace "$1" "$2" | grep -c "^old\|in a block" || true' "$T/cm146" "$T/sec146"
mv "$R146/.git" "$T/r146.git"; [ ! -d "$T/gm146.git" ] || mv "$T/gm146.git" "$R146/.git"
rm -f "$R146/a146.yaml" "$R146/b146.yaml" "$R146/x146.cfg" "$R146/s146.txt" "$R146/m146.txt" "$R146/.gitattributes" "$R146/taşındı.txt"; : > "$LOGF"
echo "== 3.0.146: settings, usage, limits"
check "GUARD=on\" is on; only off turns it off"                 0 '^on$' sh -c "printf 'GUARD=on\"\n' > '$T/pc146'; cp '$FLARMONY_CONF_DIR/policy.conf' '$T/pol146' 2> /dev/null; cp '$T/pc146' '$FLARMONY_CONF_DIR/policy.conf'; bash -c \". '$T/fl-lib146.sh'; echo \\\$GUARD\""
printf 'TICK_DAY_MIN=08\nGUARD=onn\n' > "$FLARMONY_CONF_DIR/policy.conf"
check "08 is eight, a mistyped guard is on"                     0 '^8 on$' L146 'echo "$TICK_DAY_MIN $GUARD"'
rm -f "$FLARMONY_CONF_DIR/policy.conf"; mkdir "$FLARMONY_CONF_DIR/policy.conf"
check "a settings file that is no file: config check says it"   1 'policy\.conf is there but cannot be read' cs config check
rmdir "$FLARMONY_CONF_DIR/policy.conf"; cp "$T/pol146" "$FLARMONY_CONF_DIR/policy.conf"
check "--hours 08"                                              0 '^tl\|' cs timeline --hours 08
U146="$T/u146.jsonl"; C146u="$T/u146.cache"; rm -f "$C146u"
ul146() { printf '{"type":"assistant","message":{"id":"msg_%s","role":"assistant","model":"claude-opus-5","usage":{"input_tokens":%s,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,"output_tokens":%s}},"timestamp":"2027-01-02T08:00:00.000Z"}\n' "$1" "$2" "$3" >> "$U146"; }
: > "$U146"; ul146 A 10 5; ul146 B 20 1; L146 'usage_scan "$1" "$2"' "$U146" "$C146u"
ul146 B 20 9; ul146 C 1 1; L146 'usage_scan "$1" "$2"' "$U146" "$C146u"
check "an answer whose lines came in two reads counts once"     0 '^D 2027-01-02 31 0 0 15 3$' cat "$C146u"
mkdir -p "$C146u.lk"; echo "$$" > "$C146u.lk/pid"; ul146 D 100 1; L146 'usage_scan "$1" "$2"' "$U146" "$C146u"
check "… while another reads it: left to that one"              0 '^D 2027-01-02 31 0 0 15 3$' cat "$C146u"
rm -rf "$C146u.lk" "$C146u" "$U146"
printf '#!/bin/sh\nsleep 30\n' > "$T/sec146.sh"; chmod +x "$T/sec146.sh"
check "the Keychain's question, unanswered, ends"               4 '^$' env FLARMONY_SECURITY="$T/sec146.sh" FLARMONY_SECRET_WAIT=1 bash -c '. "$1"; plat_secret_timed x' _ "$T/fl-lib146.sh"
printf '#!/bin/sh\necho s3cret\n' > "$T/sec146.sh"
check "… an answered one"                                       0 '^s3cret$' env FLARMONY_SECURITY="$T/sec146.sh" bash -c '. "$1"; plat_secret_timed x' _ "$T/fl-lib146.sh"
cs mode gamma headless > /dev/null; printf '# Task G9 — x\nPriority: P1\n' > "$G146/next_prompt.md"
check "a prompt still being written does not \"start in minutes\"" 0 '^st\|gamma\|queued\|1\|writing$' cs brief
rm -f "$G146/next_prompt.md"
echo "== 3.0.146: audits"
R146a() { L146 'audit_answer_rating "$1"' "$1"; }
check "\"good if the tests pass\" rates nothing"                0 '^$' R146a "Good if the tests pass"
check "… \"good\" does"                                         0 '^good$' R146a "good"
check "rate without more: the lists"                            0 '' cs rate picks
check "… a project of that name is a project"                   2 "picks" cs rate picks G1 good
echo "== 3.0.146: reverts, digests, the drill, appraisals"
DR146="$(date +%s)"; printf 'x t=%s TASK-DONE project=gamma task=G7 status=done took=60 from=aaa1111111 to=bbb2222222\nx t=%s TASK-DONE project=gamma task=G7 status=done took=60 from=ccc3333333 to=ddd4444444\n' "$(( DR146 - 500 ))" "$(( DR146 - 100 ))" > "$LOGF"
check "a revert takes the commits the owner saw"                0 '' cs revert gamma G7 aaa1111111..bbb2222222
check "… those are in the message"                              0 'aaa1111111\.\.bbb2222222' cat "$G146/INBOX.md"
check "… others are refused"                                    2 'with the commits' cs revert gamma G7 eee..fff
rm -f "$G146/INBOX.md"; printf 'x t=%s CI-PASS project=gamma sha=a\nx t=%s CI-PUSHED project=gamma sha=b\n' "$(( DR146 - 50 ))" "$(( DR146 - 40 ))" > "$LOGF"
check "a digest after a new push: CI is running, not passed"    0 'CI çalışıyor|CI is running' cs digest --hours 08
I146s="$(cs selftest request --target . | sed -n 's/^REQUESTED \([^ ]*\) .*/\1/p')"
check "a second self-test request: told of the first"           2 "$I146s waits" cs selftest request --target .
rm -f "$S146/selftest.request"
check "\"7 14\" is no interval"                                 0 '^$' L146 'mkdir -p "$STATE/projset"; echo "appraise=7 14" > "$STATE/projset/gamma"; proj_appraise_every gamma'
rm -f "$P146"
check "a file named for a token is left out of the copy"        0 '^secret' L146 'printf "100644 blob aaaa 120\tconfig/token.json\n" | pappraise_sort'
check "… a source file is not"                                  0 '^K' L146 'printf "100644 blob aaaa 120\tlib/token.dart\n" | pappraise_sort'
mkdir -p "$S146/runs/gamma"; printf 'pid=1\nstarted=%s\nts=x\n' "$(( DR146 - 60 ))" > "$S146/runs/gamma/current"
check "a run a minute old does not get a night of sleep"        0 '^slept=[56][0-9]$' sh -c "bash -c \". '$T/fl-lib146.sh'; sleep_tend $(( DR146 - 30000 ))\"; cat '$S146/runs/gamma/current'"
rm -f "$S146/runs/gamma/current" "$S146/sleeps"; : > "$LOGF"
echo "== 3.0.146: the guard"
reset; mkdir -p "$FLARMONY_STATE_DIR" "$FLARMONY_CONF_DIR/rollout/gamma"; cs project set gamma sandbox off > /dev/null 2>&1; : > "$LOGF"
gj146() { printf '{"session_id":"s1","hook_event_name":"PreToolUse","cwd":"%s","tool_name":"%s","tool_input":{"%s":"%s"}}' "$HOME/gm" "$1" "$2" "$(printf '%s' "$3" | sed 's/\\/\\\\/g; s/"/\\"/g' | awk 'NR > 1 { printf "\\n" } { printf "%s", $0 }')" | "$CS" _guard gamma; }
gb146() { gj146 Bash command "$1"; }
mkdir -p "$HOME/gm/db/migrations" "$HOME/gm/build"; echo x > "$HOME/gm/db/migrations/0001.sql"
check "ls 2>&1 in another folder writes nothing"                0 '^$' gb146 'cd /usr && ls 2>&1'
check "a subshell's cd ends with it"                            0 '^$' gb146 '(cd /usr && ls); touch scratch.txt'
check "… but a write in it is there"                            2 'outside' gb146 '(cd /usr && touch x146)'
check "cp -t build: the migration is read"                      0 '^$' gb146 'cp -t build db/migrations/0001.sql'
check "… cp into the migrations is not"                         2 'protected' gb146 'cp -t db/migrations build/x.sql'
check "looking killall up"                                      0 '^$' gb146 'command -v killall'
check "… running it"                                            2 'whoever they belong to' gb146 'killall node'
check "docker ps -q | xargs -I {} docker stop {}"               2 'whoever they belong to' gb146 'docker ps -q | xargs -I {} docker stop {}'
printf 'Copy the example first:\n\n    cp .env.example .env\n' > "$HOME/gm/README.md"
check "cat ./README.md is no run of it"                         0 '^$' gb146 'cat ./README.md'
printf 'cp .env.example .env\n' > "$HOME/gm/setup146.sh"
check "… ./setup.sh is"                                         2 'secret|\.env' gb146 './setup146.sh'
check "… after timeout too"                                     2 'secret|\.env' gb146 'timeout 30 ./setup146.sh'
rm -f "$HOME/gm/README.md" "$HOME/gm/setup146.sh"
printf 'deploy.*prod ## unless --dry-run\n' > "$FLARMONY_CONF_DIR/rollout/gamma/guard_deny.txt"
check "an exception holds for its own part"                     2 'guard_deny' gb146 'deploy prod --dry-run; deploy prod'
check "… alone it goes"                                         0 '^$' gb146 'deploy prod --dry-run'
printf 'deploy[prod\n' > "$FLARMONY_CONF_DIR/rollout/gamma/guard_deny.txt"
check "a broken rule is said, not left out"                     2 'no regular expression' gb146 'ls'
rm -f "$FLARMONY_CONF_DIR/rollout/gamma/guard_deny.txt"
ln -sf "$HOME/gm/db/migrations/0001.sql" "$HOME/gm/plain.sql"
check "an edit through a link to a protected file"              2 'protected' gj146 Edit file_path "$HOME/gm/plain.sql"
rm -f "$HOME/gm/plain.sql"
check "a folder whose name starts like another project's"       0 '^$' gb146 "ls $HOME/qd-tools146"
check "… the project's own is"                                  2 'another project' gb146 "ls $HOME/qd"
SP146='g t'; rm -rf "${T:?}/$SP146"; git init -q "$T/$SP146"; git -C "$T/$SP146" -c user.name=t -c user.email=t@example.org commit -q --allow-empty -m a
printf 'k=%s%s\n' sk_live_ 0123456789abcdefABCD > "$T/$SP146/k.txt"; git -C "$T/$SP146" add -A; git -C "$T/$SP146" -c user.name=t -c user.email=t@example.org commit -qm b
PSH146() { L146 'push_secrets "$1" "$2"' "$1" "$HOME/gm"; }
check "a push from a folder with a space in its name"           0 'hold a key' PSH146 "git -C \"$T/$SP146\" push origin HEAD"
check "… the first of two pushes"                               0 'hold a key' PSH146 "cd '$T/$SP146' && git push origin HEAD; cd / && git push"
check "… --repo"                                                0 'hold a key' PSH146 "cd '$T/$SP146' && git push --repo https://example.org/b.git"
check "… one that only deletes a branch"                        0 '^$' PSH146 "cd '$T/$SP146' && git push origin :old"
rm -rf "${T:?}/$SP146"
A146g="$T/a1.md"; B146g="$T/a2.md"; printf '# Ask\n\n## Q1 · 2027-01-01 · G1 · replied\n**Question:** x\n**Answer:** A, yap (Deniz)\n\n## Q2 · 2027-01-01 · G1 · answered\n**Answer:** B\n' > "$A146g"
E146g() { L146 'ask_erased "$1" "$2"' "$A146g" "$B146g"; }
sed 's/^\*\*Answer:\*\* A, yap.*/**Answer:**/' "$A146g" > "$B146g"
check "an older copy written over the owner's answer"           0 '^the answer of Q1$' E146g
sed 's/· replied$/· answered/; /^## Q2/,$d' "$A146g" > "$B146g"
check "… one worked through, and an old one put away"           0 '^$' E146g
rm -f "$A146g" "$B146g"
echo "== 3.0.146: what the app asks for"
reset; mkdir -p "$FLARMONY_STATE_DIR"; printf '# Ask\n\n## Q1 · 2027-01-01 · G1 · replied\n**Question:** x\n**Risk:** YÜKSEK\n**Answer:** A, yap (Deniz)\n  ve sonra bak\n' > "$A146"
check "an answer changed in a chat meanwhile is not replaced"   2 'Q1' cs asks answer --was replied --over "A, yap" gamma Q1 "B"
check "… over the one the card shows it is"                     0 '^ANSWERED gamma Q1$' cs asks answer --was replied --over "A, yap (Deniz) ve sonra bak" gamma Q1 "B"
check "… all of it"                                             0 '^0$' sh -c "grep -c 'sonra bak' '$A146' || true"
check "YÜKSEK is high"                                          0 '^A\|gamma\|Q1\|.*\|high\|' cs asks full gamma
rm -f "$A146"; check "hours 9-9 hold no hour: refused"           2 '9-9' cs project set gamma hours 9-9
for p146 in letswork qrdump gamma; do printf 'agent=codex\nreviewer=codex\nrunner=local\n' > "$S146/projset/$p146"; done; rm -f "$S146/projset/gamma"; mkdir -p "$S146/mode"; echo off > "$S146/mode/gamma"
check "a project that is off names no tool to watch"            0 '^codex$' L146 pilot_tool
rm -f "$S146/projset/letswork" "$S146/projset/qrdump" "$S146/mode/gamma"
echo "== 3.0.146: the guard reads on after a string of several lines"
check "echo over two lines into .env: blocked"                  2 'a secret file' gb146 "$(printf 'echo "A=1\nB=2" > .env')"
check "… into another project"                                  2 'another project' gb146 "$(printf "printf '%%s' 'a\nb' > ../qd/x")"
check "sed -i with a program of several lines: its file"        2 'protected' gb146 "$(printf "sed -i '\ns/a/b/\n' db/migrations/0001.sql")"
check "a commit message from a heredoc, then a write outside"   2 'outside the project' gb146 "$(printf "git commit -m \"\$(cat <<'EOF'\nIt's a\nEOF\n)\" && touch /etc/x146")"
check "… then git status: allowed"                              0 '^$' gb146 "$(printf "git commit -m \"\$(cat <<'EOF'\nIt's a\nEOF\n)\" && git status")"
check "… a program of several lines into the build folder"      0 '^$' gb146 "$(printf "awk '{\n print }' a.txt > build/b.txt")"
