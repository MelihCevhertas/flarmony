# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # ok() evals single-quoted conditions (as in run_tests.sh): the names they read look unused
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, cs, at, $DAY, $T, $CS, $ROOT, $LOGF): 3.0.131 (the
# owner, 30 Dec 2026: "there is nothing for me to do, so why is there an alert; 'the answer is mine' says nothing; the
# button is who decided, with the name of the AI the user uses"; and each project's priority set from the settings
# page). An answer that reached the questions file by the owner's own ways is theirs and raises no alert; one that did
# not asks who decided, and either answer has a command behind it.
echo "== 3.0.131: who decided an answer; a project's priority"
reset; mkdir -p "$FLARMONY_STATE_DIR"; G132="$HOME/gm/.flarmony-reports"; A132="$G132/ASK_DENIZ.md"; S132="$FLARMONY_STATE_DIR/asks_seen/gamma"
rm -f "$G132/INBOX.md" "$G132"/next_prompt.md "$G132"/task_*.md
printf '# Ask Deniz — gamma\n' > "$A132"
for n in 1 2 3 4 5 6; do printf '\n## Q%s · 2026-11-27 · G1 · open\n**Question:** Soru %s?\n**Options:** A) x B) y\n**Risk:** high\n**Answer:**\n' "$n" "$n" >> "$A132"; done
printf '\n## Q7 · 2026-11-27 · G1 · open\n**Question:** Denetim: G1 nasil?\n**Asked by:** Flarmony\n**Audit:** G1\n**Risk:** high\n**Answer:**\n' >> "$A132"
at "$DAY" dispatch > /dev/null 2>&1
# what a run does: an answer, or only a new state, written into the file. The answer goes through the environment: it
# may have two lines, and macOS's awk takes no line end in a -v value (3.0.131's own test fell over on it there)
wr132() { W132_A="$3" awk -v q="$1" -v st="$2" 'BEGIN { a = ENVIRON["W132_A"] } /^## / { cur = ($0 ~ "^## " q " ") } cur && /^## / { sub(/open$/, st) } cur && /^\*\*Answer:\*\*/ && a != "" { $0 = "**Answer:** " a } { print }' "$A132" > "$A132.tmp" && mv "$A132.tmp" "$A132"; }
wr132 Q1 replied "B) y | z"; wr132 Q2 answered ""; wr132 Q7 answered "B) idare eder"
at $(( DAY + 120 )) dispatch > /dev/null 2>&1
check "an answer nobody gave through Flarmony: with the tool both roles use" 0 'ASK-ANSWER-UNTRACKED project=gamma q=Q1 state=replied by=claude$' cat "$LOGF"
check "… the alert: the tool, the question, the answer as written" 0 '^att\|orange\|untracked\|gamma\|Q1\|claude\|Soru 1\?\|B\) y / z$' at $(( DAY + 150 )) brief
check "… a question only closed: its answer is empty"         0 '^att\|orange\|untracked\|gamma\|Q2\|claude\|Soru 2\?\|$' at $(( DAY + 150 )) brief
# the owner rated the task on the audit card: that is their answer to the audit's question
printf 'x t=%s AUDIT-CLOSED project=gamma q=Q7 task=G1 via=rating\n' $(( DAY + 160 )) >> "$LOGF"
at $(( DAY + 180 )) dispatch > /dev/null 2>&1
absent "the owner's rating on the audit card is their answer: no alert" 'untracked\|gamma\|Q7' at $(( DAY + 190 )) brief
check "… the others stay"                                      0 'untracked\|gamma\|Q1\|' at $(( DAY + 190 )) brief
# a mark from before 3.0.131 has no tool: the one both roles use; none when two do
grep -v '^Q1\.by=' "$S132" > "$S132.t" && mv "$S132.t" "$S132"
check "a mark without a tool: the project's one tool"          0 'untracked\|gamma\|Q1\|claude\|' at $(( DAY + 195 )) brief
at $(( DAY + 196 )) project set gamma executor codex > /dev/null 2>&1
check "… two tools and nothing known: none named"              0 'untracked\|gamma\|Q1\|-\|' at $(( DAY + 197 )) brief
# a reviewer run is going when the answer is found: its tool
mkdir -p "$FLARMONY_STATE_DIR/reviewer"; printf 'started=%s\nid=x\n' $(( DAY + 200 )) > "$FLARMONY_STATE_DIR/reviewer/gamma"
wr132 Q3 answered ""
at $(( DAY + 240 )) dispatch > /dev/null 2>&1
check "found while the reviewer runs: the reviewer's tool"     0 'ASK-ANSWER-UNTRACKED project=gamma q=Q3 state=answered by=claude$' cat "$LOGF"
rm -f "$FLARMONY_STATE_DIR/reviewer/gamma"; mkdir -p "$FLARMONY_STATE_DIR/executors"; printf 'state=working\ntask=G9\n' >> "$FLARMONY_STATE_DIR/executors/gamma"
wr132 Q4 replied "A) x"
at $(( DAY + 300 )) dispatch > /dev/null 2>&1
check "found while a task runs: the executor's tool"           0 'ASK-ANSWER-UNTRACKED project=gamma q=Q4 state=replied by=codex$' cat "$LOGF"
at $(( DAY + 301 )) project set gamma executor claude > /dev/null 2>&1
grep -v -e '^state=working$' -e '^task=G9$' "$FLARMONY_STATE_DIR/executors/gamma" > "$T/e132"; cp "$T/e132" "$FLARMONY_STATE_DIR/executors/gamma"

# "I decided": the answer is the owner's, the reviewer gets it
check "asks confirm: from a run never"                         2 'only Deniz says whose decision it was' env FL_P=gamma FLARMONY_NOW=$(( DAY + 310 )) "$CS" asks confirm gamma Q1
check "… said (GUARD-BLOCK)"                                   0 'GUARD-BLOCK project=gamma .*why=asks-confirm-from-a-run' cat "$LOGF"
check "… from a mounted view only with --from-chat"            2 'only with --from-chat' env FLARMONY_MOUNT_ROOT="$HOME" FLARMONY_NOW=$(( DAY + 311 )) "$CS" asks confirm gamma Q1
check "… a question whose answer is not in doubt: refused"     2 'no answer whose owner is in doubt' at $(( DAY + 312 )) asks confirm gamma Q5
check "asks confirm: the answer is theirs"                     0 '^CONFIRMED gamma Q1$' at $(( DAY + 320 )) asks confirm gamma q1
check "… said"                                                 0 'ASK-ANSWER-CONFIRMED project=gamma q=Q1 via=app$' cat "$LOGF"
absent "… its alert is gone"                                   'untracked\|gamma\|Q1\|' at $(( DAY + 330 )) brief
check "… the reviewer gets it as the owner's"                  0 '^asks_replied\|Q1$' at $(( DAY + 330 )) review gamma
check "… from a chat"                                          0 '^CONFIRMED gamma Q4$' env FLARMONY_MOUNT_ROOT="$HOME" FLARMONY_NOW=$(( DAY + 331 )) "$CS" asks confirm --from-chat gamma Q4
check "… said with its way"                                    0 'ASK-ANSWER-CONFIRMED project=gamma q=Q4 via=chat$' cat "$LOGF"

# "the tool decided": the question is open again
wr132 Q5 answered "B) y
devam satiri"
at $(( DAY + 360 )) dispatch > /dev/null 2>&1
check "asks reopen: from a run never"                          2 'only Deniz says whose decision it was' env FL_P=gamma FLARMONY_NOW=$(( DAY + 370 )) "$CS" asks reopen gamma Q5
check "asks reopen: open again"                                0 '^REOPENED gamma Q5$' at $(( DAY + 380 )) asks reopen gamma Q5
check "… its heading says open"                                0 '^## Q5 · 2026-11-27 · G1 · open$' cat "$A132"
ok "… its answer is empty, what the run wrote is kept apart, with its second line" 'sed -n "/^## Q5 /,/^## Q6 /p" "$A132" | grep -qx "\*\*Answer:\*\*" && sed -n "/^## Q5 /,/^## Q6 /p" "$A132" | grep -qE "^\*\*Earlier answer:\*\* B\) y devam satiri \(bunu bir çalışma yazdı, Deniz değil; soru yeniden açıldı, .* Istanbul\)$"' "$A132"
check "… said, with the tool"                                  0 'ASK-REOPENED project=gamma q=Q5 via=app by=claude$' cat "$LOGF"
check "… the app lists it open, with no answer"                0 '^A\|gamma\|Q5\|2026-11-27\|G1\|open\|Soru 5\?\|\|A\) x B\) y\|\|\|\|high\|' at $(( DAY + 390 )) asks full gamma
at $(( DAY + 420 )) dispatch > /dev/null 2>&1
check "… not found again as an answer of a run's: once only"                                            0 '^1$' sh -c "grep -c 'ASK-ANSWER-UNTRACKED project=gamma q=Q5' '$LOGF'"
absent "… no alert"                                            'untracked\|gamma\|Q5\|' at $(( DAY + 430 )) brief
check "… the reviewer is told it was opened again"             0 '^asks_reopened\|Q5$' at $(( DAY + 430 )) review gamma
at $(( DAY + 440 )) asks answer gamma Q5 "A) x" > /dev/null
at $(( DAY + 480 )) dispatch > /dev/null 2>&1
check "the owner's own answer: theirs, to the reviewer"        0 '^asks_replied\|Q1,Q4,Q5$' at $(( DAY + 490 )) review gamma
absent "… and no alert"                                        'untracked\|gamma\|Q5\|' at $(( DAY + 490 )) brief
check "a week later it is no more among the reopened"          0 '^asks_reopened\|-$' at $(( DAY + 380 + 8 * 86400 )) review gamma

# what the owner decided in a message to the reviewer: the reviewer records it
R132() { env FL_P=gamma FL_PR="$HOME/gm/.flarmony-runs/reviewer.prompt" "$@"; }
at $(( DAY + 500 )) msg add gamma "Q6 icin A olsun" > /dev/null 2>&1
printf '\n## M9 · 2026-11-16 12:00 · open\n**Deniz:** elle yazildi\n**Reply:**\n' >> "$G132/INBOX.md"
check "msg answers: a task's run never"                        2 'only the reviewer of gamma records' env FL_P=gamma FL_PROMPT_FILE=x FLARMONY_NOW=$(( DAY + 510 )) "$CS" msg answers gamma M1 Q6 "A) x"
check "… nor a second opinion's"                               2 'only the reviewer of gamma records' env FL_P=gamma FL_PR="$T/second.prompt" FL_OUT=x FLARMONY_NOW=$(( DAY + 511 )) "$CS" msg answers gamma M1 Q6 "A) x"
check "… nor another project's reviewer"                       2 'only the reviewer of gamma records' env FL_P=qrdump FL_PR="$T/reviewer.prompt" FLARMONY_NOW=$(( DAY + 512 )) "$CS" msg answers gamma M1 Q6 "A) x"
check "… said (GUARD-BLOCK)"                                   0 'GUARD-BLOCK project=gamma .*why=msg-answers-from-a-run' cat "$LOGF"
check "… a message written by hand is not the owner's word"    2 'M9 was not written through Flarmony' R132 env FLARMONY_NOW=$(( DAY + 513 )) "$CS" msg answers gamma M9 Q6 "A) x"
check "… no such message"                                      2 'no message M4 in ' R132 env FLARMONY_NOW=$(( DAY + 514 )) "$CS" msg answers gamma M4 Q6 "A) x"
check "… a question of Flarmony's own: never"                  2 "Q7 is Flarmony's own question" R132 env FLARMONY_NOW=$(( DAY + 515 )) "$CS" msg answers gamma M1 Q7 "B) idare eder"
check "… a question that is not open"                          2 'Q2 is not open \(answered\)' R132 env FLARMONY_NOW=$(( DAY + 516 )) "$CS" msg answers gamma M1 Q2 "A) x"
check "… no such question"                                     2 'no question Q99 in ' R132 env FLARMONY_NOW=$(( DAY + 517 )) "$CS" msg answers gamma M1 Q99 "A) x"
check "… its words are needed"                                 2 'usage: flarmony msg answers' R132 env FLARMONY_NOW=$(( DAY + 518 )) "$CS" msg answers gamma M1 Q6
absent "… nothing was written by any of these"                 'ASK-ANSWERED project=gamma q=Q(6|7|2) ' cat "$LOGF"
check "msg answers: the reviewer records it"                   0 '^ANSWERED gamma Q6$' R132 env FLARMONY_NOW=$(( DAY + 520 )) "$CS" msg answers gamma m1 q6 "A) x"
check "… the answer, with where it came from"                  0 '^\*\*Answer:\*\* A\) x \(Deniz, M1 mesajından, .* Istanbul\)$' cat "$A132"
check "… said, with the message"                               0 'ASK-ANSWERED project=gamma q=Q6 via=message m=M1$' cat "$LOGF"
at $(( DAY + 540 )) dispatch > /dev/null 2>&1
check "… it is the owner's: to the reviewer, no alert"         0 '^asks_replied\|Q1,Q4,Q5,Q6$' at $(( DAY + 550 )) review gamma
absent "… no alert"                                            'untracked\|gamma\|Q6\|' at $(( DAY + 550 )) brief
wr132 Q6 answered ""   # the reviewer applies it and closes the question, as for any answer
at $(( DAY + 560 )) dispatch > /dev/null 2>&1
absent "… closed by the reviewer after that: still no alert"   'ASK-ANSWER-UNTRACKED project=gamma q=Q6' cat "$LOGF"
# a message older than the question cannot answer it
printf '\n## Q8 · 2026-11-27 · G1 · open\n**Question:** Soru 8?\n**Options:** A) x B) y\n**Risk:** high\n**Answer:**\n' >> "$A132"
at $(( DAY + 600 )) dispatch > /dev/null 2>&1
check "a message older than the question: refused"             2 'M1 is older than Q8' R132 env FLARMONY_NOW=$(( DAY + 610 )) "$CS" msg answers gamma M1 Q8 "A) x"
check "from a mounted view (a reviewer in the cloud): recorded" 0 '^ANSWERED gamma Q8$' sh -c "FLARMONY_NOW=$(( DAY + 620 )) '$CS' msg add gamma 'Q8: B' > /dev/null 2>&1; FLARMONY_MOUNT_ROOT='$HOME' FLARMONY_NOW=$(( DAY + 630 )) '$CS' msg answers gamma M10 Q8 'B) y'"

# the guard, the reviewer's prompt, the skill, the events
check "the guard keeps every run from saying whose decision it was" 0 'asks\[\[:space:\]\]\+\(answer\|confirm\|reopen\)' cat "$ROOT/rollout/guard_deny.txt"
check "the reviewer prompt: a message's answer through msg answers" 0 'flarmony-mnt msg answers <name> <Mn> <Qn>' cat "$ROOT/rollout/reviewer_scheduled_prompt.md"
check "… never by hand"                                        0 'Never write an answer into <askfile> or change a question.s heading for it by hand' cat "$ROOT/rollout/reviewer_scheduled_prompt.md"
check "… and what a reopened question means"                   0 'asks_reopened.*replaces whatever was decided from the earlier one' cat "$ROOT/rollout/reviewer_scheduled_prompt.md"
check "the skill: a chat's answer through asks answer --from-chat, never by hand" 0 'never write$' sh -c "grep -A1 'answers in a chat: record it with .flarmony-mnt asks answer --from-chat' '$ROOT/skills/reviewer-executor-loop/SKILL.md' | head -n 1"
absent "… the line that had a chat write the answer is gone"   'answers in a chat: write the answer' cat "$ROOT/skills/reviewer-executor-loop/SKILL.md"
for e in ASK-ANSWER-CONFIRMED ASK-REOPENED; do
  check "$e: in EVENTS.md"                                      0 "^\\| $e \\|" cat "$ROOT/EVENTS.md"
  check "… words in both apps"                                 0 '^2$' sh -c "cat '$ROOT/macapp/Sources/Events.swift' '$ROOT/desktop/lib/src/event_words.dart' | grep -c -E \"case ['\\\"]${e}['\\\"]\""
done
check "the message's way is in EVENTS.md"                      0 'via=message m=M<n>' cat "$ROOT/EVENTS.md"

# the app: who decided, with the tool's name; no way to a question that is not open
P132="$ROOT/desktop/lib/src"
ok "app: the alert asks who decided"                           'grep -q "cevaplanmış ama cevap senden gelmedi. Kararı kim verdi?" "$P132/words.dart"'
ok "… the two answers: the owner, or the tool by its name"     'grep -q "String decidedByMe() => L(.Kararı ben verdim., " "$P132/words.dart" && grep -q "L(.Kararı \${deciderName(motor)} verdi., " "$P132/words.dart"'
ok "… each a command"                                          'grep -q "\[.asks., .confirm., project, qid\]" "$P132/model_actions.dart" && grep -q "\[.asks., .reopen., project, qid\]" "$P132/model_actions.dart"'
ok "… no \"Soruya git\" on it: the question is not open"       '! sed -n "/case .untracked.:/,/case .idle.:/p" "$P132/project_alerts.dart" | grep -q "openAsks"'
ok "… the question and the answer as written, one row each"    'grep -q "alert-detail-\$id" "$P132/project_alerts.dart" && sed -n "/Widget _detail/,/);/p" "$P132/project_alerts.dart" | grep -q "maxLines: 1"'
ok "… two of them on a page have keys of their own"            'grep -q "shown.where((o) => o.code == item.code).length > 1 ? .\${item.code}-\${item.a}. : item.code" "$P132/project_alerts.dart"'
ok "… the brief's two more fields are read"                    'grep -q "c: at(f, 6), d: at(f, 7)" "$P132/records.dart"'
ok "the Swift app's words say the same"                        'grep -q "cevaplanmış ama cevap senden gelmedi. Kararı kim verdi?" "$ROOT/macapp/Sources/Words.swift"'

# a project's priority, set by a command (the settings page calls it)
C132="$FLARMONY_CONF_DIR/projects.conf"; cp "$C132" "$T/c132.before"
check "project set prio: 1, 2 or 3"                            2 'prio: 1 \(first\), 2 \(normal\) or 3 \(last\)' at $(( DAY + 700 )) project set gamma prio 4
check "… from a run never"                                     2 "the priority of gamma is Deniz's setting" env FL_P=gamma FLARMONY_NOW=$(( DAY + 701 )) "$CS" project set gamma prio 1
check "… said (GUARD-BLOCK)"                                   0 'GUARD-BLOCK project=gamma .*why=project-set-prio-from-a-run' cat "$LOGF"
ok "… the file is as it was"                                   'cmp -s "$C132" "$T/c132.before"'
check "project set prio: set"                                  0 '^SET gamma prio 1$' at $(( DAY + 710 )) project set gamma prio 1
check "… the project's line, its other columns as they were"   0 '^gamma    \| 1 \| ~/gm \| \.flarmony-reports \| -           \| -           \| 57000-57010 \| test$' cat "$C132"
ok "… the other lines untouched"                               '[ "$(grep -v "^gamma " "$C132")" = "$(grep -v "^gamma " "$T/c132.before")" ]'
check "… flarmony reads it"                                    0 '^P\|gamma\|1\|' at $(( DAY + 711 )) project list
check "… said"                                                 0 'PROJECT-SET project=gamma prio=1$' cat "$LOGF"
check "… doctor has nothing against the file"                  1 '' sh -c "FLARMONY_NOW=$(( DAY + 712 )) '$CS' doctor 2>&1 | grep -E 'projects\\.conf.*(ERROR|bad)'"
at $(( DAY + 720 )) project set gamma prio 2 > /dev/null
ok "… back to 2: the file is as it was"                        'cmp -s "$C132" "$T/c132.before"'
check "the help names it"                                      0 'project set <p> prio 1\|2\|3' cs help
ok "app: the settings page has each project's priority"        'grep -q "Proje öncelikleri" "$P132/settings_page.dart" && grep -q "keyPrefix: .prio-\${p.name}." "$P132/settings_page.dart" && grep -q "\[.project., .set., project, .prio., prio\]" "$P132/model_actions.dart"'
rm -f "$A132" "$G132/INBOX.md"
reset
