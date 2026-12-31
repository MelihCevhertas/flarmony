# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # ok() evals single-quoted conditions (as in run_tests.sh): the names they read look unused
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, cs, at, guard, $DAY, $T, $CS, $ROOT, $LOGF): 3.0.140,
# the second round of the hunt for defects (30-31 Dec 2026) and what the night's records showed beside it.
echo "== 3.0.140: stopped means stopped, none means none"
reset; mkdir -p "$FLARMONY_STATE_DIR"; G140="$HOME/gm/.flarmony-reports"; mkdir -p "$G140/queue"; rm -f "$G140/next_prompt.md" "$G140"/task_*.md
sed -n -e "s|^ROOT=.*|ROOT='$ROOT'|" -e "s|^SELF=.*|SELF='$CS'|" -e '1,/^# -* main$/p' "$CS" > "$T/fl-lib140.sh"
L140() { bash -c ". '$T/fl-lib140.sh'; $1" _ "${2:-}" "${3:-}"; }

# "# depends: none" (a reviewer's words, twice on the owner's machine)
i=0; for d in none None yok - 'n/a' '(nothing before it)' ''; do
  i=$((i + 1)); printf '# Task N%s — t\n# depends: %s\n\nx\n# end of prompt\n' "$i" "$d" > "$T/dep140.$i"
done
check "# depends: none, None, yok, -, n/a, a remark, nothing: no task to wait for" 0 '^$' sh -c "for i in 1 2 3 4 5 6 7; do bash -c \". '$T/fl-lib140.sh'; deps_of '$T/dep140.\$i'\"; done"
printf '# Task N8 — t\n# depends: L104 (its report), L105; L106.\n# depends: S103\n\nx\n# end of prompt\n' > "$T/dep140.8"
check "… ids stay ids: commas, a remark, a full stop, two lines" 0 '^L104 L105 L106 S103 $' sh -c "bash -c \". '$T/fl-lib140.sh'; deps_of '$T/dep140.8'\" | tr '\n' ' '"
cp "$T/dep140.1" "$G140/queue/10_N1.md"
check "the work list: queued, it waits for nothing"            0 '^W\|gamma\|N1\|queued\|' cs work gamma
L140 'promote_next gamma'
ok "… and it is taken"                                         '[ -f "$G140/next_prompt.md" ]'
absent "… never said to wait"                                  'QUEUE-WAIT' cat "$LOGF"
printf '# Task N9 — t\n# depends: Z77\n\nx\n# end of prompt\n' > "$G140/queue/20_N9.md"; rm -f "$G140/next_prompt.md"; L140 'promote_next gamma'
ok "one that waits for a real task still waits"                '[ ! -f "$G140/next_prompt.md" ]'
rm -f "$G140/queue"/*.md

# "stop everything" while a run is just starting
R140="$FLARMONY_STATE_DIR/runs/gamma"; mkdir -p "$R140"
printf 'pid=starting\nts=x\nstarted=%s\n' "$(date +%s)" > "$R140/current"
( sleep 1; sleep 60 & printf 'pid=%s\nts=x\nstarted=%s\n' "$!" "$(date +%s)" > "$R140/current"; echo "$!" > "$T/pid140"; wait ) > /dev/null 2>&1 &
check "halt: a run whose pid is not written yet is waited for and stopped" 0 '^HALTED: no new task starts; 1 running run' cs halt
sleep 0.5; ok "… it is stopped"                                '! kill -0 "$(cat "$T/pid140")" 2> /dev/null'
ok "… nothing is left for the dispatch"                        '[ ! -e "$FLARMONY_STATE_DIR/halt.stop-runs" ]'
cs resume > /dev/null; printf 'pid=starting\nts=x\nstarted=%s\n' "$(date +%s)" > "$R140/current"
check "… one that does not get its pid: said, not \"stopped\""   0 '^HALTED: no new task starts; 0 running run\(s\) stopped; not stopped yet, .*: gamma ' env FLARMONY_START_TRIES=2 "$CS" halt
check "… in the log too"                                       0 ' HALT stopped=0 keep_running=0 left=gamma$' cat "$LOGF"
sleep 60 & P140=$!; printf 'pid=%s\nts=x\nstarted=%s\n' "$P140" "$(date +%s)" > "$R140/current"
L140 halt_tend; sleep 0.5
ok "… and the next dispatch stops it"                          '! kill -0 "$P140" 2> /dev/null && [ ! -e "$FLARMONY_STATE_DIR/halt.stop-runs" ]'
wait "$P140" 2> /dev/null; rm -f "$R140/current"
printf '# Task H1 — t\n\nx\n# end of prompt\n' > "$G140/next_prompt.md"
printf '#!/bin/sh\n[ "$1" = --help ] && { echo "  --settings <file-or-json>"; exit 0; }\necho "$*" >> "%s/started140"\n' "$T" > "$T/claude140"; chmod +x "$T/claude140"
FLARMONY_CLAUDE="$T/claude140" L140 'launch_run gamma' > "$T/launch140" 2>&1; sleep 0.5
check "a run that comes to its start after the halt does not start" 0 'not started: everything is stopped' cat "$T/launch140"
check "… Codex's and agy's runs look the same way"              0 '^3$' sh -c "cat '$ROOT/lib/30-headless.sh' '$ROOT/lib/78-agents.sh' '$ROOT/lib/79-agy.sh' | grep -c '^  if halted; then rm -f \"\$runs/current\"'"
ok "… claude was not called, no \"current\" is left behind"     '[ ! -e "$T/started140" ] && [ ! -e "$R140/current" ]'
cs resume > /dev/null; rm -f "$G140/next_prompt.md"; rm -rf "$R140"

# a project's settings that cannot be read are not "none": its trial mode, hours and cap may be in there
printf '# Task D1 — t\n\nx\n# end of prompt\n' > "$G140/next_prompt.md"
check "a prompt that may start"                                0 '^TAKE ' cs tick gamma
rm -f "$FLARMONY_STATE_DIR/projset/gamma"; mkdir -p "$FLARMONY_STATE_DIR/projset/gamma"   # (a folder: root reads any file)
check "… its settings cannot be read: it does not start"       0 '^PAUSED reason=settings ' cs tick gamma
check "… in the log"                                           0 ' TICK project=gamma directive=PAUSED .*reason=settings$' cat "$LOGF"
check "… doctor says it"                                       0 '^ERROR gamma: its settings cannot be read' sh -c "'$CS' doctor; true"
rmdir "$FLARMONY_STATE_DIR/projset/gamma"; rm -f "$G140/next_prompt.md"
check "… back again: nothing said"                             1 '' sh -c "'$CS' doctor | grep 'its settings cannot be read'"

# the secret scan: every pass, or no clean word
printf 'diff --git a/a b/a\n+++ b/a\n+hello\n' > "$T/p140"
check "a clean patch"                                          0 '^0$' sh -c "bash -c \". '$T/fl-lib140.sh'; secret_scan_file '$T/p140'; echo \\\$?\""
mkdir -p "$T/b140"; printf '#!/bin/sh\necho "sort: no space left" >&2\nexit 2\n' > "$T/b140/sort"; chmod +x "$T/b140/sort"
check "… a pass that failed (sort, a full disk): not clean"     0 '^2$' sh -c "PATH='$T/b140':\"\$PATH\" bash -c \". '$T/fl-lib140.sh'; secret_scan_file '$T/p140' 2> /dev/null; echo \\\$?\""
J140="$(printf '{"alg":"HS256"}' | base64 | tr -d '=\n').$(printf '{"iss":"supabase","role":"service_role"}' | base64 | tr -d '=\n' | tr '/+' '_-').abc_def-123"
printf '+++ b/x.dart\n+const a = "%s", b = "sk_live_%s";\n' "$J140" 0123456789abcdefghij > "$T/p140"
check "a service-role token and a key are both found"          0 '^\(jwt\):service_role x\.dart:stripe $' sh -c "bash -c \". '$T/fl-lib140.sh'; secret_scan_file '$T/p140'\" | sort | tr '\n' ' '"

# done means done
printf 'x t=%s TASK-DONE project=gamma task=A1 status=done\nx t=%s TASK-DONE project=gamma task=A2 status=blocked\nx t=%s TASK-DONE project=gamma task=A3 status=incomplete\n' "$DAY" "$DAY" "$DAY" > "$LOGF"
check "stats: of three tasks that ended, one is done"          0 '^O\|gamma\|1\|' at "$DAY" stats --records

# the guard: a member named key is no key file (180 blocks on the owner's Mac)
git -C "$HOME/gm" init -q 2> /dev/null; mkdir -p "$HOME/gm/tool"
g140() {  # a script the run wrote before, then the call that runs it
  printf '%s\n' "$1" > "$HOME/gm/tool/k.py"
  printf '{"session_id":"s1","hook_event_name":"PreToolUse","cwd":"%s","tool_name":"Bash","tool_input":{"command":"python3 tool/k.py"}}' "$HOME/gm" | "$CS" _guard gamma
}
check "a script that writes Dart with {super.key}: allowed"    0 '' g140 "open('lib/a.dart','w').write('class A { const A({super.key, required this.x}); }')"
check "… e.key, entry.key, ].key: allowed"                     0 '' g140 "open('lib/a.dart','w').write('for (final e in m.entries) print(e.key, entry.key, x[0].key);')"
check "… server.key: still blocked"                            2 'server\.key is a protected file' g140 "open('server.key','w').write('x')"
check "… h.key: still blocked"                                 2 'h\.key is a protected file' g140 "open('h.key','w').write('x')"
: > "$HOME/gm/entry.key"
check "… an entry.key that is there: blocked"                  2 'entry\.key is a protected file' g140 "open('entry.key','w').write('x')"
rm -f "$HOME/gm/entry.key" "$HOME/gm/tool/k.py"

# an appraisal asked for is not lost when the dispatch that takes it dies
A140="$FLARMONY_STATE_DIR/appraise"; mkdir -p "$A140/gamma"; printf 'id=q1\nmodel=\nvia=\n' > "$A140/gamma/request.taken"
L140 appraise_taken_tend
ok "taken by a dispatch that died: asked for again"            '[ "$(sed -n "s/^id=//p" "$A140/gamma/request")" = q1 ] && [ ! -e "$A140/gamma/request.taken" ]'
mv "$A140/gamma/request" "$A140/gamma/request.taken"; L140 appraise_taken_tend
ok "… once: the second time it failed, and that is said"       '[ ! -e "$A140/gamma/request" ] && grep -q "APPRAISE-FAILED id=q1 reason=interrupted$" "$LOGF"'
rm -rf "$A140"
echo "== 3.0.140: the owner's words are compared as words"
reset; mkdir -p "$FLARMONY_STATE_DIR"; G140w="$HOME/gm/.flarmony-reports"; mkdir -p "$G140w"; rm -f "$G140w/PERMISSIONS.md" "$G140w/ASK_DENIZ.md"
sed -n -e "s|^ROOT=.*|ROOT='$ROOT'|" -e "s|^SELF=.*|SELF='$CS'|" -e '1,/^# -* main$/p' "$CS" > "$T/fl-lib140w.sh"
L140w() { bash -c ". '$T/fl-lib140w.sh'; $1" _ "${2:-}" "${3:-}"; }
F140w() { L140w 'ask_fold "$1"' "$1"; }
check "Turkish letters are letters"                            0 '^evet, amac dogru; asama tamam$' F140w "Evet, AMAÇ doğru; aşama tamam"
check "… capitals, dotted and dotless i"                       0 '^hayir iyi$' F140w "HAYIR İYİ"
check "… signs stand between words, any other letter is one"   0 '^ver  ama don t xx$' F140w "ver… ama don’t é"
R140w() { L140w 'audit_answer_rating "$1"' "$1"; }
check "a rating in capitals"                                   0 '^bad$' R140w "KÖTÜ"
check "… İYİ"                                                  0 '^good$' R140w "İYİ"
check "… with a word that only holds \"ama\" (aşama)"          0 '^good$' R140w "iyi, ilk aşama bitmiş"
check "… a condition still rates nothing"                      0 '^$' R140w "iyi ama eksik"
check "… nor does \"iyi değil\""                               0 '^$' R140w "iyi değil"
P140w="$G140w/PERMISSIONS.md"; pe140w() { printf '## %s · 2026-12-31 · G90 · open\n**Kind:** host\n**Value:** %s\n**Why:** x\n**Answer:**\n' "$1" "$2"; }
cs project set gamma sandbox on > /dev/null
{ echo "# Permissions — gamma"; pe140w P1 a.example.org; pe140w P2 b.example.org; pe140w P3 c.example.org; pe140w P4 d.example.org; } > "$P140w"
L140w perms_tend
q140w() { sed -n "s/^## $1 .* · asked-\(Q[0-9]*\)\$/\1/p" "$P140w"; }
Q1="$(q140w P1)"; Q2="$(q140w P2)"; Q3="$(q140w P3)"; Q4="$(q140w P4)"
cs asks answer gamma "$Q1" "Evet, amaç bu" > /dev/null; cs asks answer gamma "$Q2" "TAMAM" > /dev/null
cs asks answer gamma "$Q3" "neden lazım?" > /dev/null; cs asks answer gamma "$Q4" "HAYIR" > /dev/null
L140w perms_tend
check "a yes with \"amaç\" in it: granted"                     0 "PERMISSION-GRANTED project=gamma p=P1 " cat "$LOGF"
check "\"TAMAM\": granted"                                     0 "PERMISSION-GRANTED project=gamma p=P2 " cat "$LOGF"
check "\"HAYIR\": denied"                                      0 "PERMISSION-DENIED project=gamma p=P4 " cat "$LOGF"
check "a question back: the question is open again"            0 "^## $Q3 · .* · open\$" cat "$G140w/ASK_DENIZ.md"
check "… said in the log"                                      0 " ASK-UNCLEAR project=gamma q=$Q3\$" cat "$LOGF"
check "… the answer kept, with the reason"                     0 '^\*\*Earlier answer:\*\* neden lazım\?.* \(Flarmony bu cevaptan seçimini çıkaramadı; .* A / B ile başlasın' cat "$G140w/ASK_DENIZ.md"
L140w perms_tend
check "… once: an open question is left alone"                 0 '^1$' grep -c " ASK-UNCLEAR " "$LOGF"
check "… the log has it open again (a digest without the folder)"  0 "^$Q3\\|-\\|" L140w 'asks_log_open gamma'
awk -v q="$Q3" '/^## Q[0-9]+ /{c=($2==q)} c && /^\*\*Answer:\*\*$/ { $0 = "**Answer:** A) Ver" } { print }' "$G140w/ASK_DENIZ.md" > "$T/a140w" && cp "$T/a140w" "$G140w/ASK_DENIZ.md"
L140w perms_tend
absent "… an answer a run writes into the file now is not theirs"  "PERMISSION-GRANTED project=gamma p=P3 " cat "$LOGF"
awk -v q="$Q3" '/^## Q[0-9]+ /{c=($2==q)} c && /^\*\*Answer:\*\* A\) Ver$/ { $0 = "**Answer:**" } { print }' "$G140w/ASK_DENIZ.md" > "$T/a140w" && cp "$T/a140w" "$G140w/ASK_DENIZ.md"
cs asks answer gamma "$Q3" "A" > /dev/null; L140w perms_tend
check "… their next answer decides"                            0 "PERMISSION-GRANTED project=gamma p=P3 " cat "$LOGF"
# one answered long ago in words that name no choice was settled another way: it does not come back
{ echo "# Permissions — gamma"; pe140w P5 e.example.org; } > "$P140w"; L140w perms_tend; Q5="$(q140w P5)"
cs asks answer gamma "$Q5" "bakarız" > /dev/null
awk -v q="$Q5" '$3 == "ASK-ANSWERED" && index($0, "q=" q " ") { $2 = "t=" substr($2, 3) - 90000 } { print }' "$LOGF" > "$T/l140w" && cp "$T/l140w" "$LOGF"
L140w perms_tend
absent "an old unclear answer does not come back"              "ASK-UNCLEAR project=gamma q=$Q5\$" cat "$LOGF"
cs project set gamma sandbox off > /dev/null; cs project set gamma net off > /dev/null; rm -f "$P140w" "$G140w/ASK_DENIZ.md"
