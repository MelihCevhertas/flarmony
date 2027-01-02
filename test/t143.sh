# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # ok() evals single-quoted conditions (as in run_tests.sh): the names they read look unused
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, cs, at, $DAY, $T, $CS, $ROOT, $LOGF): 3.0.143, the
# hunt's findings in the headless runs, the sessions, the queue, the questions and messages, and the timeline.
echo "== 3.0.143: runs: what is told is done, what is not known is not done"
reset; mkdir -p "$FLARMONY_STATE_DIR"; G143="$HOME/gm/.flarmony-reports"; S143="$FLARMONY_STATE_DIR"; R143="$S143/runs/gamma"
clean143() {  # the project's reports, queue and inbox empty again
  rm -f "${G143:?}/next_prompt.md" "${G143:?}/REVIEWED" "${G143:?}/BACKLOG.md" "${G143:?}/INBOX.md" "${S143:?}/executors/gamma" "${S143:?}/tasks/gamma.last"
  rm -f "${G143:?}"/task_*.md "${G143:?}"/prompt_*.taken.md "${G143:?}"/queue/*.md
}
mkdir -p "$G143/queue" "$R143"; clean143
sed -n -e "s|^ROOT=.*|ROOT='$ROOT'|" -e "s|^SELF=.*|SELF='$CS'|" -e '1,/^# -* main$/p' "$CS" > "$T/fl-lib143.sh"
L143() { bash -c ". '$T/fl-lib143.sh'; $1" _ "${2:-}" "${3:-}"; }
says143() {  # says143 <name> <the whole output wanted> <code>: what the library's functions print
  local g; g="$(L143 "$3" 2> /dev/null)"
  if [ "$g" = "$2" ]; then pass=$((pass + 1)); printf 'PASS  %s\n' "$1"
  else fail=$((fail + 1)); printf 'FAIL  %s\n      want| %s\n      got | %s\n' "$1" "$2" "$g"; fi
}
q143() {  # q143 <file> <id> [<header line>]: a prompt
  { printf '# Task %s — t\n' "$2"; [ -z "${3:-}" ] || printf '%s\n' "$3"; printf '\nx\n# end of prompt\n'; } > "$1"
}

check "how a project runs is not a run's to change"           2 "is Deniz's setting: a run of gamma never" env FL_P=gamma "$CS" mode gamma off
check "dispatch with a word it does not know does nothing"    2 'usage: flarmony dispatch' cs dispatch --no gamma
rm -f "${S143:?}/dispatch.last"; cs dispatch --now gamma > /dev/null 2>&1
ok "dispatch --now is not the job's own dispatch"             '[ ! -e "$S143/dispatch.last" ]'
sleep 60 & P143=$!
mkdir -p "$R143"; printf 'pid=%s\nts=x\nstarted=%s\npst=Mon Jan 1 00:00:00 2001\n' "$P143" "$(date +%s)" > "$R143/current"
check "a number that is another process now is not the run"   1 'no run going for gamma' cs stop gamma
ok "… and it is left alone"                                   'kill -0 "$P143"'
kill "$P143"; wait "$P143" 2> /dev/null
deaf143() {  # a run that does not listen to TERM
  bash -c 'trap "" TERM; while :; do sleep 0.2; done' & P143=$!
  printf 'pid=%s\nts=x\nstarted=%s\n%s' "$P143" "$(date +%s)" "${1:-}" > "$R143/current"; sleep 0.3
}
deaf143
check "stop: a run is told first"                             0 '^STOPPING gamma' cs stop gamma
ok "… it does not listen; when it was told is written down"   'kill -0 "$P143" && grep -q "^term=[0-9]" "$R143/current"'
printf 'pid=%s\nts=x\nstarted=%s\nterm=%s\n' "$P143" "$(date +%s)" "$(( $(date +%s) - 61 ))" > "$R143/current"
check "… a minute later it is killed"                         0 '^KILLED gamma' cs stop gamma
ok "… and gone"                                               'sleep 0.3; ! kill -0 "$P143" 2> /dev/null'
kill -9 "$P143" 2> /dev/null; wait "$P143" 2> /dev/null
deaf143
check "halt: a run that was told and still goes is not \"stopped\"" 0 '0 running run\(s\) stopped; not stopped yet, .*: gamma ' env FLARMONY_HALT_TRIES=2 "$CS" halt
ok "… the next dispatch goes on with it"                      '[ -e "$S143/halt.stop-runs" ]'
ok "stopped or offline: no second opinion, no audit, no whole reading starts" 'grep -q "^  halted && return 0; net_held && return 0" "$ROOT/lib/78-agents.sh" && grep -q "^  halted && return 0; net_held && return 0" "$ROOT/lib/88-audit.sh" && grep -q "! halted && ! net_held" "$ROOT/lib/89-appraise.sh"'
kill -9 "$P143"; wait "$P143" 2> /dev/null; rm -f "${R143:?}/current" "${S143:?}/halt.stop-runs"; cs resume > /dev/null

for m143 in usage_hold usage_hold.codex usage_hold.agy; do printf 'until=9999999999\nsince=1\n' > "$S143/$m143"; done
cs limit clear > /dev/null
ok "limit clear: every tool's hold"                           '! ls "$S143"/usage_hold* > /dev/null 2>&1'
printf "You've hit your limit · resets 3pm\nI wrote about it\nmore\nmore\nall done\n" > "$T/log143"
ok "a run that ended well and wrote of a limit met none"      '[ -n "$(L143 "limit_line \"$T/log143\"")" ] && [ -z "$(L143 "LIMIT_TAIL=2; limit_line \"$T/log143\"")" ] && grep -q "|| lt=2$" "$ROOT/lib/30-headless.sh"'
printf 'curl: (7) Failed to connect: ECONNREFUSED 127.0.0.1:3000\nUnable to connect to API (ECONNREFUSED)\n' > "$T/log143"
ok "no network is seen as before"                             '[ -n "$(L143 "net_line \"$T/log143\"")" ]'
printf 'API Error: Unable to connect to API (ECONNREFUSED 127.0.0.1:3000)\n' > "$T/log143"
ok "a test server that is down is not the network"            '[ -z "$(L143 "net_line \"$T/log143\"")" ]'
Q143="$HOME/qd/.flarmony-reports"; mkdir -p "$Q143/queue"; rm -f "${Q143:?}/next_prompt.md"
q143 "$Q143/queue/10_U1.md" U1 "Priority: P1"; q143 "$G143/next_prompt.md" U2
for p in gamma qrdump; do cs mode "$p" headless > /dev/null; done
ok "whose turn it is: a P1 that waits in the queue counts"    '[ "$(L143 dispatch_order | head -n 1)" = qrdump ]'
for p in gamma qrdump; do cs mode "$p" interactive > /dev/null; done
rm -f "${Q143:?}/queue/10_U1.md" "${G143:?}/next_prompt.md"
( : ) & D143=$!; wait "$D143"
cs task start gamma V1 > /dev/null
printf 'pid=1\nts=t1\nstarted=1\n' > "$R143/last.tmp.$D143"; touch -t 200001010000 "$R143/last.tmp.$D143"
L143 'kv_set "$EXECS/gamma" since 946500000'   # begun while that run went
L143 'lost_tend gamma'
check "a run whose end was cut off is ended"                  0 ' TASK-DONE project=gamma task=V1 status=incomplete' cat "$LOGF"
ok "… its record is the last run's"                           '[ -f "$R143/last" ] && [ ! -e "$R143/last.tmp.$D143" ]'
rm -f "${R143:?}/last"
says143 "an empty prompt starts no run"                       "not started" "render_prompt() { :; }; run_prompt gamma '$T/p143' | cut -c1-11"
check "… said why"                                            0 ' RUN-FAILED project=gamma reason=prompt-not-rendered$' cat "$LOGF"
says143 "a lock taken right after another one was given back is left alone" yes "rm() { command rm \"\$@\"; mkdir '$T/lk143'; echo 1 > '$T/lk143/pid'; return 0; }; mkdir '$T/lk143'; lock_rm '$T/lk143'; [ -f '$T/lk143/pid' ] && echo yes"
says143 "a reviewer that cannot start now is not \"started\""   next "reviewer_busy() { return 1; }; can_fire() { return 0; }; reviewer_fire() { echo 'FIRED|local-next'; }; held_fire gamma"
clean143

echo "== 3.0.143: the queue"
q143 "$T/dq143" X9 '# depends: `L104`, **L105**, [L106]'
says143 "ids in Markdown are ids"                             "L104 L105 L106 " "deps_of '$T/dq143' | tr '\n' ' '"
printf '# Task X9 — t\r\n# depends: A1\r\n\r\n# end of prompt\r\n' > "$T/dq143"
says143 "… with a Windows line end too"                       "A1 " "deps_of '$T/dq143' | tr '\n' ' '"
printf '# Task X9 — t\r\n# depends: none\r\n\r\n# end of prompt\r\n' > "$T/dq143"
says143 "… and none is none"                                  "" "deps_of '$T/dq143'"
touch "$G143/task_MY-APP7.md" "$G143/prompt_MY-APP12.taken.md"
says143 "a label with a hyphen has a last id"                 MY-APP12 'last_id_of gamma'
clean143; touch "$G143/task_K95.md" "$G143/prompt_K96.taken.md" "$G143/task_notes.md"
says143 "… a plain one as before"                             K96 'last_id_of gamma'
clean143
q143 "$G143/queue/10_C1.md" C1 "# depends: C2"; q143 "$G143/queue/20_C2.md" C2 "# depends: C1"; q143 "$G143/queue/30_C3.md" C3 "# depends: C4"; q143 "$G143/queue/40_C4.md" C4
says143 "two prompts that wait for each other: said"          "10_C1.md:C2 20_C2.md:C1 " "deps_stuck gamma | tr '\n' ' '"
clean143
printf 'x t=%s TASK-START project=gamma task=M1\nx t=%s TASK-REQUEUED project=gamma task=M1\nx t=%s TASK-START project=gamma task=M2\n' "$(( DAY - 86400 ))" "$(( DAY + 10 ))" "$(( DAY + 20 ))" > "$LOGF"
says143 "a task of yesterday that went back today gives nothing back today" 1 "FLARMONY_NOW=$(( DAY + 30 )); export FLARMONY_NOW; tasks_today gamma"
mkdir -p "$T/dir143"
says143 "a log that cannot be read is not \"no task today\""     unknown "LOG='$T/dir143'; tasks_today gamma || echo unknown"
# two tasks ended before the first look; a second try under the id that was looked at; a crash with an older report
N143="$(date +%s)"; : > "$LOGF"
stamp143() { touch -t "$(date -r "$2" +%Y%m%d%H%M.%S 2> /dev/null || date -d "@$2" +%Y%m%d%H%M.%S)" "$1"; }
for i in 1 2; do printf '# Task F%s\n\nStatus: done\n' "$i" > "$G143/task_F$i.md"; stamp143 "$G143/task_F$i.md" $(( N143 - 9000 + i * 60 ))
  printf 'x t=%s TASK-DONE project=gamma task=F%s status=done\n' "$(( N143 - 9000 + i * 60 ))" "$i" >> "$LOGF"; done
says143 "the first look gets every task that ended"           "F1 F2 " "unreviewed_reports gamma | tr '\n' ' '"
echo F2 > "$G143/REVIEWED"; stamp143 "$G143/REVIEWED" $(( N143 - 8000 ))
says143 "… after it none is left"                             "" "unreviewed_reports gamma"
at $(( N143 - 7000 )) task start gamma F2 > /dev/null; printf '# Task F2\n\nStatus: incomplete\n' > "$G143/task_F2.md"; stamp143 "$G143/task_F2.md" $(( N143 - 6100 ))
at $(( N143 - 6000 )) task "done" gamma F2 --status incomplete > /dev/null
says143 "a second try under the same id waits for its own look" F2 "unreviewed_reports gamma"
ok "… and holds the queue"                                    'L143 "held_after gamma" | grep -q "^F2|incomplete|"'
echo F1 > "$G143/REVIEWED"; stamp143 "$G143/REVIEWED" $(( N143 - 6050 ))
says143 "one that crashed after its report's last line is named" F2 "noreport_of gamma"
clean143

# a move cut off half way; a disk without hard links; settings that cannot be read
q143 "$G143/queue/10_J1.md" J1; ln "$G143/queue/10_J1.md" "$G143/next_prompt.md"; L143 'promote_next gamma'
ok "one prompt under two names is one"                        '[ ! -e "$G143/queue/10_J1.md" ] && [ -f "$G143/next_prompt.md" ]'
clean143; q143 "$G143/queue/10_J2.md" J2; L143 'ln() { return 1; }; promote_next gamma'
ok "a disk without hard links: the prompt moves all the same" '[ ! -e "$G143/queue/10_J2.md" ] && grep -q "^# Task J2" "$G143/next_prompt.md"'
clean143; q143 "$G143/queue/10_J3.md" J3; rm -f "${S143:?}/projset/gamma"; mkdir -p "$S143/projset/gamma"; L143 'promote_next gamma'
ok "settings that cannot be read: nothing moves up"           '[ -e "$G143/queue/10_J3.md" ] && [ ! -e "$G143/next_prompt.md" ]'
rmdir "$S143/projset/gamma"; clean143

echo "== 3.0.143: the owner's words"
A143="$G143/ASK_DENIZ.md"; mkdir -p "$S143/asks_seen"
cat > "$A143" <<'ASK'
# Ask Deniz

## Q1 · 2026-11-16 · G1 · open
**Question:** Which one?
**Options:**
- A) read|write

- B) read
**Risk:** **High**
**Answer:** B) read
but only on Mondays

## Q2 · 2026-11-16
**Question:** Short heading?
**Risk:** yüksek
**Answer:**

## Q3 · 2026-11-16 · API | UI · open
**Question:** A task with a pipe?
**Answer:**

## Q4 · 2026-11-16 · G1 · answered
**Question:** The old four?
**Answer:** A

## Q4 · 2026-11-16 · G2 · open
**Question:** The new four?
**Answer:**

## Q5 · 2026-11-16 · G1 · open
**Question:** One of two?
**Answer:**

## Q5 · 2026-11-16 · G2 · open
**Question:** The other?
**Answer:**

## Q6 · 2026-11-16 · G1 · open
**Question:** Written by a run?
**Answer:** A) yes
ASK
rec143() { at "$DAY" asks full gamma | awk -F'|' -v q="$1" -v n="$2" '$3 == q { print $n; exit }'; }
ok "options with an empty line between them: both"            '[ "$(rec143 Q1 9)" = "A) read¦write B) read" ]'
ok "a risk in bold; a risk in Turkish"                        '[ "$(rec143 Q1 13),$(rec143 Q2 13)" = high,high ]'
ok "a pipe in the task's name moves no field"                 '[ "$(rec143 Q3 5),$(rec143 Q3 6)" = "API / UI,open" ]'
check "an answer over one with a second line"                 0 '^ANSWERED gamma Q1$' at "$DAY" asks answer gamma Q1 "A) read"
ok "… is the whole answer"                                    'case "$(rec143 Q1 11)" in "A) read (Deniz"*) ! grep -q Mondays "$A143" ;; *) false ;; esac'
check "a heading without its task"                            0 '^ANSWERED gamma Q2$' at "$DAY" asks answer gamma Q2 yes
ok "… is replied"                                             'grep -q "^## Q2 · 2026-11-16 · - · replied$" "$A143" && [ "$(rec143 Q2 6)" = replied ]'
check "two questions with one number: the one that waits"     0 '^ANSWERED gamma Q4$' at "$DAY" asks answer gamma Q4 B
ok "… the older one is as it was"                             'grep -q "^## Q4 · 2026-11-16 · G1 · answered$" "$A143" && grep -q "^## Q4 · 2026-11-16 · G2 · replied$" "$A143" && [ "$(grep -c "^\*\*Answer:\*\* A$" "$A143")" = 1 ]'
check "… both wait: neither is guessed"                       2 'Q5 (is the number of more than one question|numarası gamma projesinde birden çok)' at "$DAY" asks answer gamma Q5 B
check "answered elsewhere meanwhile: not written over"        2 'Q1 (changed meanwhile|bu arada değişti)' at "$DAY" asks answer --was open gamma Q1 "B) read"
check "… as the app saw it: changed"                          0 '^ANSWERED gamma Q1$' at "$DAY" asks answer --was replied gamma Q1 "B) read"
printf 'Q6=%s\nQ6.shown=%s\nQ6.tracked=untracked:%s\n' "$DAY" "$DAY" "$DAY" > "$S143/asks_seen/gamma"; printf 'since=%s\n' "$((DAY - 9))" > "$S143/asks_seen/.untracked"
check "\"my decision\" on an answer under an open heading"      0 '^CONFIRMED gamma Q6$' at "$DAY" asks confirm gamma Q6
ok "… reaches the reviewer"                                   '[ "$(rec143 Q6 6)" = replied ]'
printf 'eg\314\206er olursa' > "$T/nfd143"
says143 "an answer in decomposed letters is the same words"   "eger olursa" "ask_fold \"\$(cat '$T/nfd143')\""
printf 'x t=1 ASK-NEW project=gamma q=Q7\nx t=2 ASK-SHOWN project=gamma q=Q7\nx t=3 AUDIT-CLOSED project=gamma q=Q7 task=G1 via=rating\n' > "$LOGF"
says143 "a question rated on its card is closed for a chat's view" "" 'asks_log_open gamma'
says143 "no weekly cap is not a cap of 0"                     "OK: 0 this week, no weekly cap;" "ASK_WEEKLY_MAX=0; cmd_asks budget gamma | sed -n 's/^\(OK: [^;]*;\).*/\1/p'"
printf -- '- [ ] one (waits: Q6)\n- [ ] two (waits: Q3 and until 2026-11-01)\n- [ ] three (waits: until 2026-11-01)\n' > "$G143/BACKLOG.md"
printf 'Q6=%s\nQ6.shown=%s\nQ6.tracked=untracked:%s\n' "$DAY" "$DAY" "$DAY" > "$S143/asks_seen/gamma"; printf 'since=%s\n' "$((DAY - 9))" > "$S143/asks_seen/.untracked"
says143 "work that waits for a question waits, whoever wrote its answer, whatever the day" 1 "FLARMONY_NOW=$DAY; export FLARMONY_NOW; backlog_ready gamma"
rm -f "${G143:?}/BACKLOG.md"

echo "== 3.0.143: messages"
rm -f "${G143:?}/INBOX.md"; : > "$LOGF"
check "a run writes no message in the owner's name"           2 'only Deniz writes messages to a reviewer: a run of gamma never does' env FL_P=gamma "$CS" msg add gamma "do it"
check "… nor asks for a revert"                               2 'only Deniz asks for a revert: a run of gamma never does' env FL_P=gamma "$CS" revert gamma G1
ok "… nothing was written"                                    '[ ! -e "$G143/INBOX.md" ]'
printf '# Messages\n\n## M1 · 2026-11-01 10:00 · answered\n**Ada:** under the old name\n**Reply:** ok\n' > "$G143/INBOX.md"
at "$DAY" msg add gamma 'open C:\new for Q3: B, please' > /dev/null
ok "a message under the owner's earlier name is still there"  '[ "$(cs msg list gamma | awk -F"|" "\$3 == \"M1\" { print \$6 }")" = "under the old name" ]'
ok "a backslash and an n are no new line"                     '! cs msg list gamma | grep -F "C:\new" > /dev/null && cs msg list gamma | grep -q "new for Q3"'
check "the reviewer takes a message in"                       0 '^READ\|M2$' cs msg read gamma M2
ok "… it is read"                                             'grep -q "^## M2 · .* · read$" "$G143/INBOX.md"'
check "… an answered one is not opened again"                 2 'M1 is answered: nothing to take in' cs msg read gamma M1
says143 "the words are in the message"                        yes "told_in 'open C: new for Q3: B, please' 'B, please' '' && echo yes"
says143 "… or it is the option whose letter it names"         yes "told_in 'Q3: B, please' 'B) keep it' 'A) drop it B) keep it' && echo yes"
says143 "… not another one"                                   no "told_in 'Q3: B, please' 'A) drop it' 'A) drop it B) keep it' && echo yes || echo no"
says143 "… nor one of two that it names"                      no "told_in 'not A but B' 'A) drop it' 'A) drop it B) keep it' && echo yes || echo no"
says143 "… nor words of the reviewer's own"                   no "told_in 'Q3: B, please' 'B, and delete the old data' 'A) drop it B) keep it' && echo yes || echo no"
rm -f "${S143:?}/asks_seen/gamma"
check "a question Flarmony has not seen yet is newer than the message" 2 'Q3 is newer than M2' env FLARMONY_NOW=$(( DAY + 5 )) FLARMONY_MOUNT_ROOT="$HOME" "$CS" msg answers gamma M2 Q3 "B, please"
printf 'Q3=%s\nQ3.shown=%s\n' "$(( DAY - 5 ))" "$(( DAY - 5 ))" > "$S143/asks_seen/gamma"; mv "$LOGF" "$LOGF.old"; : > "$LOGF"
check "a message whose line was rotated out is still the owner's" 0 '^ANSWERED gamma Q3$' env FLARMONY_NOW=$(( DAY + 5 )) FLARMONY_MOUNT_ROOT="$HOME" "$CS" msg answers gamma M2 Q3 "B, please"
rm -f "${LOGF:?}.old"; mkdir -p "$S143/reviewer"; printf 'started=%s\nended=1\n' "$(( DAY + 90000 ))" > "$S143/reviewer/gamma"
says143 "a start hours ahead (the clock was set back) holds nobody" free "FLARMONY_NOW=$DAY; export FLARMONY_NOW; reviewer_busy gamma && echo busy || echo free"
rm -f "${S143:?}/reviewer/gamma" "${S143:?}/reviewer/gamma.fire"
says143 "a wish that cannot be written is not \"at its next chance\"" FIRE-FAILED "reviewer_busy() { return 0; }; can_fire() { return 0; }; kv_set() { return 1; }; reviewer_fire gamma | cut -d'|' -f1"
rm -f "${A143:?}" "${G143:?}/INBOX.md" "${S143:?}/asks_seen/gamma"

echo "== 3.0.143: sessions and the timeline"
pend143() { L143 'kv_get "$(sess_file gamma)" pending'; }
rm -f "${HOME:?}/gm/.claude/scheduled_tasks.lock"
check "nothing runs: no restart is written down for later"    2 '(gamma has no session running|gamma projesinin açık bir oturumu yok)' cs session gamma restart
ok "… nothing waits"                                          '[ -z "$(pend143 2> /dev/null)" ]'
mkdir -p "$HOME/gm/.claude" "$T/other143"
sess143() {  # a "claude" that works in <folder>, named by gamma's lock
  ( cd "$1" && exec bash -c 'while :; do sleep 0.2; done; : claude' ) & P143=$!
  printf '{"pid":%s}\n' "$P143" > "$HOME/gm/.claude/scheduled_tasks.lock"; sleep 0.3
}
sess143 "$T/other143"
check "a Claude of another folder is not this project's session" 0 '^none' cs session gamma status
kill "$P143"; wait "$P143" 2> /dev/null
sess143 "$HOME/gm"
check "… one in its folder is"                                0 "^running pid=$P143 " cs session gamma status
check "… a chat's view says it cannot know"                   0 '^unknown' env FLARMONY_MOUNT_ROOT="$HOME" "$CS" session gamma status
kill "$P143"; wait "$P143" 2> /dev/null; rm -f "${HOME:?}/gm/.claude/scheduled_tasks.lock"
mkdir -p "$S143/sessions"; printf 'wrapper=22\npending=restart\npending_since=1\n' > "$S143/sessions/gamma"
L143 'cmd_session_ended gamma 11 0' > /dev/null
ok "an older window's end takes no restart away"              '[ "$(pend143)" = restart ]'
cs _session-start gamma 33 > /dev/null
ok "a session starts without an older one's wish"             '[ -z "$(pend143)" ]'
cs project files gamma > /dev/null; C143="$FLARMONY_CONF_DIR/rollout/gamma/start_session.command"
ok "a session's window knows this install's folders"          'grep -qF "export FLARMONY_STATE_DIR='\''$S143'\''; " "$C143" && bash -n "$C143"'
ok "… and a shell that is there"                              '[ -x "$(sed -n "1s/^#!//p" "$C143")" ]'
printf '#!/bin/sh\nfor a in "$@"; do [ -f "$a" ] && cp "$a" "%s/term143"; done\n' "$T" > "$T/open143"; chmod +x "$T/open143"
( cd "$T" && echo x > rel143.log && FLARMONY_OPEN="$T/open143" "$CS" term log rel143.log > /dev/null )
ok "a log named from here is opened from anywhere"            'grep -qF "tail -n 60 -f '\''$T/rel143.log'\''" "$T/term143"'
FLARMONY_OPEN="$T/open143" cs term events > /dev/null
ok "the events window goes on after a rotation"               'grep -q "tail -n 40 -F " "$T/term143"'
{ echo "x t=$DAY ACQUIRED project=gamma task=A1 step=build prio=2 waited=0"
  echo "x t=$(( DAY + 100 )) STALE-TAKEN project=qrdump task=B1 step=e2e prio=2 waited=30 from=[project=gamma task=A1 step=build since=1]"
  echo "x t=$(( DAY + 160 )) RELEASED project=qrdump task=B1 step=e2e held=60"
  echo "x t=$(( DAY + 900 )) WAIT-ABANDONED project=letswork task=C1 step=build waited=50 until=$(( DAY + 300 ))"; } > "$LOGF"
at $(( DAY + 1000 )) timeline --hours 2 > "$T/tl143"
ok "the timeline: a lock that was taken over was held until then" 'grep -q "^L|gamma|A1|build|$DAY|$(( DAY + 100 ))$" "$T/tl143"'
ok "… the new holder has its own task's name"                 'grep -q "^W|qrdump|B1|e2e|$(( DAY + 70 ))|$(( DAY + 100 ))$" "$T/tl143" && grep -q "^L|qrdump|B1|e2e|$(( DAY + 100 ))|$(( DAY + 160 ))$" "$T/tl143"'
ok "… a wait that was given up is there"                      'grep -q "^W|letswork|C1|build|$(( DAY + 250 ))|$(( DAY + 300 ))$" "$T/tl143"'
echo "x t=$DAY REVIEWER-START project=gamma run=1" > "$LOGF"
says143 "… a reviewer runs as long as Flarmony lets it"       "V|gamma|$DAY|-" "REVIEWER_BUSY_SEC=5400; FLARMONY_NOW=$(( DAY + 3000 )); export FLARMONY_NOW; cmd_timeline | grep '^V'"
rm -f "${LOGF:?}"; mkdir -p "$LOGF"
check "… a log that cannot be read is an error, not an empty day" 2 'cannot read ' cs timeline
rmdir "$LOGF"; reset; mkdir -p "$S143"
