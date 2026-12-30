# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, cs, at, wait_run_end, $DAY, $T, $CS, $ROOT, $LOGF):
# 3.0.135 (the owner, 30 Dec: "how much time was spent on the projects in all … the time Flarmony worked on this project,
# and the tokens spent for it in all"; "nothing worked out backwards, from now on is enough").
echo "== 3.0.135: a project's time and tokens in all"
reset; S135="$FLARMONY_STATE_DIR"; G135="$HOME/gm/.flarmony-reports"; N135="$G135/next_prompt.md"
rm -f "$N135" "$G135"/task_*.md "$G135"/prompt_*.taken.md
export FLARMONY_CLAUDE_DIR="$T/claude135" CODEX_HOME="$T/codex135"
rm -rf "$FLARMONY_CLAUDE_DIR" "$CODEX_HOME"
P135="$FLARMONY_CLAUDE_DIR/projects/$(printf '%s' "$HOME/gm" | sed 's/[^A-Za-z0-9]/-/g')"; mkdir -p "$P135"
iso135() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%S 2> /dev/null || date -u -r "$1" +%Y-%m-%dT%H:%M:%S; }
ans135() {  # ans135 <id> <epoch> <in> <cache write> <cache read> <out>: one answer, as Claude Code keeps it
  printf '{"isSidechain":false,"type":"assistant","message":{"id":"msg_%s","role":"assistant","model":"m","content":[],"usage":{"input_tokens":%s,"cache_creation_input_tokens":%s,"cache_read_input_tokens":%s,"output_tokens":%s}},"timestamp":"%s.000Z"}\n' "$1" "$3" "$4" "$5" "$6" "$(iso135 "$2")"
}
tot135() { cs totals "${1:-gamma}" --records; }
mkdir -p "$S135" "$T/agents135"; : > "$T/agents135/local.flarmony.dispatch.plist"
as135() { local t="$1"; shift; env FLARMONY_LAUNCH_AGENTS="$T/agents135" FLARMONY_NOW="$t" "$CS" "$@"; }   # at, with the scheduler installed
# the count begins with the first dispatch, and nothing before it is in it
echo "x t=$(( DAY - 9000 )) RUN-END project=gamma run=x rc=0 took=5000" >> "$LOGF"
check "no dispatch yet: its count has not begun"            0 'gamma: its count begins with the next dispatch' cs totals gamma
at "$DAY" dispatch > /dev/null 2>&1
check "the first dispatch: it begins, at zero (nothing from before)" 0 "^total\|gamma\|$DAY\|0\|0\|0\|0\|0\|0\|0\|0\$" tot135
check "… the brief says it, for the app"                    0 "^total\|gamma\|$DAY\|0\|0\|0\|0\|0\|0\|0\|0\$" at "$DAY" brief
at $(( DAY + 120 )) dispatch > /dev/null 2>&1
check "… the next one begins nothing anew"                  0 "^total\|gamma\|$DAY\|" tot135
# a reviewer in Claude's cloud: its time; its tokens are not on this machine
at $(( DAY + 200 )) reviewer start gamma > /dev/null; at $(( DAY + 500 )) reviewer end gamma "nothing new" > /dev/null
check "a cloud reviewer's run: 5 minutes, its tokens unread" 0 "^total\|gamma\|$DAY\|0\|300\|0\|0\|0\|0\|0\|1\$" tot135
at $(( DAY + 900 )) reviewer end gamma "again" > /dev/null
check "… ended twice: counted once"                         0 '^total\|gamma\|[0-9]+\|0\|300\|0\|' tot135
# a task of a Terminal session (no session id): the folder's answers between its start and end, not the reviewer's own
A135=aaaaaaaa-1111-4111-8111-111111111111; R135=bbbbbbbb-2222-4222-8222-222222222222
{ ans135 T0 $(( DAY + 500 )) 9 9 9 9; ans135 T1 $(( DAY + 1100 )) 10 200 3000 40; ans135 T1 $(( DAY + 1101 )) 10 200 3000 44; } > "$P135/$A135.jsonl"
mkdir -p "$P135/$A135/subagents"; ans135 T2 $(( DAY + 1200 )) 1 2 3 4 > "$P135/$A135/subagents/agent-1.jsonl"
ans135 T3 $(( DAY + 1200 )) 5000 5000 5000 5000 > "$P135/$R135.jsonl"
echo "x t=$(( DAY + 1150 )) REVIEWER-LOCAL-START project=gamma session=$R135" >> "$LOGF"
at $(( DAY + 1000 )) task start gamma I1 > /dev/null; at $(( DAY + 1600 )) task "done" gamma I1 > /dev/null
check "a Terminal session's task: its 10 minutes and the answers in them (one counted once, its subagent's too)" 0 "^total\|gamma\|$DAY\|600\|300\|0\|11\|202\|3003\|48\|1\$" tot135
# the time this machine slept is not work
printf '%s 1800\n' $(( DAY + 5000 )) > "$S135/sleeps"
echo $(( DAY + 5400 )) > "$S135/dispatch.last"
at $(( DAY + 3000 )) task start gamma I2 > /dev/null; as135 $(( DAY + 5400 )) task "done" gamma I2 > /dev/null
check "40 minutes of which it slept 30: 10 more"            0 '^total\|gamma\|[0-9]+\|1200\|300\|0\|11\|202\|3003\|48\|2$' tot135
echo $(( DAY + 6000 )) > "$S135/dispatch.last"
at $(( DAY + 6000 )) task start gamma I3 > /dev/null; as135 $(( DAY + 7800 )) task "done" gamma I3 > /dev/null
check "30 minutes in which the dispatch never looked: asleep, no dispatch has said so yet" 0 '^total\|gamma\|[0-9]+\|1200\|300\|0\|11\|202\|3003\|48\|3$' tot135
at $(( DAY + 7800 )) task start gamma I4 > /dev/null; at $(( DAY + 8100 )) task "done" gamma I4 > /dev/null
check "… with no scheduler installed that says nothing: 5 minutes more" 0 '^total\|gamma\|[0-9]+\|1500\|300\|0\|11\|202\|3003\|48\|4$' tot135
rm -f "$S135/sleeps" "$S135/dispatch.last"
check "in words"                                            0 '^  gamma +30m \(tasks 25m · reviewer 5m · tests 0s\) · 3\.3k tokens \(new input 213 · cache read 3\.0k · output 48\) since 2026-11-16 · 4 without token numbers$' cs totals gamma
check "… every project when none is named"                  0 '^  qrdump +0s ' cs totals
check "… a project that is none: refused"                   2 'nosuch' cs totals nosuch

# the real way: a background run and a reviewer's turn on this machine, each with a session of its own
cat > "$T/fake135" <<'FAKE'
#!/bin/bash
[ "${1:-}" = --help ] && { echo "  --session-id"; echo "  --settings"; exit 0; }
sid=""; prev=""; for a in "$@"; do [ "$prev" = --session-id ] && sid="$a"; prev="$a"; done
now="$(date -u +%Y-%m-%dT%H:%M:%S)"
say() { printf '{"isSidechain":false,"type":"assistant","message":{"id":"msg_%s%s","role":"assistant","model":"m","content":[],"usage":{"input_tokens":%s,"cache_creation_input_tokens":%s,"cache_read_input_tokens":%s,"output_tokens":%s}},"timestamp":"%s.000Z"}\n' "${sid%%-*}" "$1" "$2" "$3" "$4" "$5" "$now"; }
say 1 1 20 300 4000 > "$FAKE135_DIR/$sid.jsonl"
rd=.flarmony-reports; [ -f "$rd/next_prompt.md" ] || exit 0
id="$(sed -n 's/^# Task \([A-Za-z0-9]*\).*/\1/p' "$rd/next_prompt.md" | head -n 1)"
"$CS" task start gamma "$id" > /dev/null || exit 0
mv "$rd/next_prompt.md" "$rd/prompt_$id.taken.md"
mkdir -p "$FAKE135_DIR/$sid/subagents"; say 2 1 1 1 1 > "$FAKE135_DIR/$sid/subagents/agent-1.jsonl"
sleep 2
[ -n "${FAKE135_DIES:-}" ] && exit 1
printf '# Task %s — fake run\n\nStatus: done\n\n## Progress\n- 10:00 UTC — did it\n' "$id" > "$rd/task_$id.md"
"$CS" task done gamma "$id" > /dev/null
FAKE
chmod +x "$T/fake135"
C135="${FLARMONY_CLAUDE:-}"; H135="${FLARMONY_RUN_SHELL:-}"
export CS FAKE135_DIR="$P135" FLARMONY_CLAUDE="$T/fake135" FLARMONY_RUN_SHELL=bash
cs mode gamma headless > /dev/null; rm -rf "$S135/totals"; cs dispatch > /dev/null 2>&1
fld135() { tot135 | cut -d'|' -f"$1"; }
run135() {  # run135 <task id>: one background run of gamma, to its end
  printf '# Task %s — a task\nbody\n# end of prompt\n' "$1" > "$N135"
  cs dispatch --now gamma > "$T/run135.out" 2>&1; wait_run_end gamma
}
run135 B1
check "a background run: its session's tokens, the subagent's too, once (the task's own end adds nothing)" 0 '^total\|gamma\|[0-9]+\|[2-9]\|0\|0\|2\|21\|301\|4001\|0$' tot135
check "… one line in its log"                               0 '^2$' sh -c "grep -c . '$S135/totals/gamma.log'"
FAKE135_DIES=1 run135 B2
check "a run that ends before its task: counted, once"      0 '^total\|gamma\|[0-9]+\|[0-9]+\|0\|0\|4\|42\|602\|8002\|0$' tot135
check "… (its task is incomplete)"                          0 'TASK-DONE project=gamma task=B2 status=incomplete' cat "$LOGF"
check "… its log: one line more"                            0 '^3$' sh -c "grep -c . '$S135/totals/gamma.log'"
sed -i.bak "s/^since|.*/since|$(( $(date +%s) - 3600 ))/" "$S135/totals/gamma.log"; rm -f "$S135/totals/gamma.log.bak"   # begun an hour ago
cs reviewer runner gamma local --minute 1 > /dev/null; mkdir -p "$S135/reviewer"
printf 'pid=1\nrunning=1\nstarted=%s\nsid=%s\nlog=/none\n' $(( $(date +%s) - 90 )) "$R135" > "$S135/reviewer/gamma.local"
cs _reviewer-local-ended gamma 0 > /dev/null 2>&1
check "a reviewer's turn on this machine: its time and its session's tokens" 0 '^total\|gamma\|[0-9]+\|[0-9]+\|(8[0-9]|9[0-9])\|0\|5004\|5042\|5602\|13002\|0$' tot135
cs _reviewer-local-ended gamma 0 > /dev/null 2>&1
ok "… its end said twice: once"                             '[ "$(fld135 10)" = 13002 ]'
cs reviewer runner gamma cloud > /dev/null   # no turn of its own from here on
kv135() { grep -c '^[0-9]*|test|[0-9]*|0|0|0|0$' "$S135/totals/gamma.log"; }
printf 'gate_task=B2\ngate_result=running\ngate_since=%s\nstate=idle\n' $(( $(date +%s) - 30 )) > "$S135/executors/gamma"
cs _gate-ended gamma B2 0 > /dev/null 2>&1
check "the test gate: its time, no tokens"                  0 '^1$' kv135
ok "… in the tests' own field"                              '[ "$(fld135 6)" -ge 29 ] && [ "$(fld135 11)" = 0 ]'
# Codex: its own record of the session, whose id its log says; without one the number it prints
mkdir -p "$CODEX_HOME/sessions/2026/11/16"
{ echo '{"type":"event_msg","payload":{"type":"token_count","info":null}}'
  echo '{"type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":900,"cached_input_tokens":100,"output_tokens":9,"reasoning_output_tokens":1,"total_tokens":909}}}}'
  echo '{"type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":5000,"cached_input_tokens":4000,"output_tokens":70,"reasoning_output_tokens":30,"total_tokens":5070},"last_token_usage":{"input_tokens":1,"cached_input_tokens":1,"output_tokens":1}}}}'
} > "$CODEX_HOME/sessions/2026/11/16/rollout-2026-11-16T09-00-00-$A135.jsonl"
printf 'Reading additional input from stdin...\nOpenAI Codex v0.169.0\n--------\nsession id: %s\n--------\nhello\ntokens used\n1.070\n' "$A135" > "$T/cx135.log"
cdx135() { bash -c 'STATE="$1"; HOME="$2"; . "$3/lib/41-totals.sh"; codex_tokens "$4"' _ "$S135" "$T" "$ROOT" "$1"; }
check "Codex: the last count of its session, the cached input apart" 0 '^1000\|0\|4000\|70$' cdx135 "$T/cx135.log"
rm -rf "$CODEX_HOME/sessions"
check "… no session file: what it printed at its end"       0 '^1070\|0\|0\|0$' cdx135 "$T/cx135.log"
printf 'session id: %s\nstopped\n' "$A135" > "$T/cx135.log"
ok "… nothing printed: nothing said"                        '[ -z "$(cdx135 "$T/cx135.log")" ]'
# a line from a mounted view, or one whose sum could not be written: added up at the next dispatch
b135="$(fld135 10)"; touch -t 202001010000 "$S135/totals/gamma"; echo "$(date +%s)|review|60|1|1|1|1000" >> "$S135/totals/gamma.log"
cs dispatch > /dev/null 2>&1
ok "a line its sum has not: added up at the next dispatch"  '[ "$(fld135 10)" = $(( b135 + 1000 )) ]' "$S135/totals/gamma"
printf 'junk\n1|task\n||||||\n' >> "$S135/totals/gamma.log"; touch -t 202001010000 "$S135/totals/gamma"; cs dispatch > /dev/null 2>&1
ok "a broken line: passed over"                             '[ "$(fld135 10)" = $(( b135 + 1000 )) ]' "$S135/totals/gamma"
ok "no lock and no scan left behind"                        '[ -z "$(ls -a "$S135/totals" | grep -E "lock|scan|tmp")" ]'
check "the help names it"                                   0 '^  totals \[project\]' cs help
D135="$ROOT/desktop/lib/src"
ok "app: the project's page and its card show them"         'grep -q "_totalRows(context)" "$D135/project_page.dart" && grep -q "Toplam çalışma süresi" "$D135/project_page.dart" && grep -q "Toplam token" "$D135/project_page.dart" && grep -q "total.seconds > 0" "$D135/overview_projects.dart"'
cs mode gamma interactive > /dev/null
if [ -n "$C135" ]; then export FLARMONY_CLAUDE="$C135"; else unset FLARMONY_CLAUDE; fi
if [ -n "$H135" ]; then export FLARMONY_RUN_SHELL="$H135"; else unset FLARMONY_RUN_SHELL; fi
unset FAKE135_DIR FLARMONY_CLAUDE_DIR CODEX_HOME; rm -f "$N135" "$G135"/task_B*.md "$G135"/prompt_B*.taken.md
rm -rf "$T/claude135" "$T/codex135" "$T/agents135"
reset
