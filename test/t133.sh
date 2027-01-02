# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # ok() evals single-quoted conditions (as in run_tests.sh): the names they read look unused
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, cs, $T, $CS, $ROOT, $LOGF): 3.0.133 (the owner,
# 30 Dec 2026: "we choose a model for the auditor, why do we not choose one for who does the task"): one model for all of a
# project's tasks, on the tool that does them; none: the reviewer's choice per task, else the tool's default, as before.
echo "== 3.0.133: the model of who does the tasks"
reset; G133="$HOME/gm/.flarmony-reports"; N133="$G133/next_prompt.md"; F133="$FLARMONY_CONF_DIR/rollout/gamma/headless_args.txt"
rm -f "$N133" "$G133"/task_*.md "$G133"/prompt_*.taken.md
# the two tools, standing in: each writes down how it was called, takes the prompt and reports it done
cat > "$T/fake133" <<'FAKE'
#!/bin/bash
case "${1:-}" in --help) echo "  --settings <file-or-json>"; exit 0 ;; --version) echo "codex-cli 0.169.0"; exit 0 ;; esac
echo "ARGS: $(printf '%s ' "$@" | tr '\n' ' ')" >> "$FAKE133_LOG"
rd=.flarmony-reports; [ -f "$rd/next_prompt.md" ] || exit 0
id="$(sed -n 's/^# Task \([A-Za-z0-9]*\).*/\1/p' "$rd/next_prompt.md" | head -n 1)"
"$CS" task start gamma "$id" > /dev/null || exit 0
mv "$rd/next_prompt.md" "$rd/prompt_$id.taken.md"
printf '# Task %s — fake run\n\nStatus: done\n\n## Progress\n- 10:00 UTC — did it\n' "$id" > "$rd/task_$id.md"
"$CS" task done gamma "$id" > /dev/null
FAKE
chmod +x "$T/fake133"
C133="${FLARMONY_CLAUDE:-}"; X133="${FLARMONY_CODEX:-}"; H133="${FLARMONY_RUN_SHELL:-}"
export CS FAKE133_LOG="$T/fake133.log" FLARMONY_CLAUDE="$T/fake133" FLARMONY_CODEX="$T/fake133" FLARMONY_RUN_SHELL=bash
run133() {  # run133 <task id> [a line under its title]: one background run of gamma, its call alone in the log
  : > "$FAKE133_LOG"; printf '# Task %s — a task\n%s\nbody\n# end of prompt\n' "$1" "${2:-}" > "$N133"
  cs dispatch --now gamma > "$T/run133.out" 2>&1
  local i=0; while [ "$i" -lt 80 ]; do [ -f "$FLARMONY_STATE_DIR/runs/gamma/current" ] || break; sleep 0.5; i=$((i + 1)); done
  cat "$FAKE133_LOG"
}
cs mode gamma headless > /dev/null
check "no model chosen: the record says none"                  0 '^S\|gamma\|.*\|-$' cs project set gamma show
check "… the reviewer's model for the task, as before"         0 ' --model sonnet( |$)' run133 M1 'Model: sonnet'
absent "… none in the task: the tool's default"                '--model' run133 M2
check "project set model: from a run never"                    2 "the model of gamma's tasks is Deniz's setting" env FL_P=gamma "$CS" project set gamma model opus
check "… said (GUARD-BLOCK)"                                   0 'GUARD-BLOCK project=gamma .*why=project-set-model-from-a-run' cat "$LOGF"
check "… a name that is none: refused"                         2 'model: a model name like opus' cs project set gamma model 'opus; rm -rf x'
check "… no name: refused"                                     2 'model: a model name \(opus' cs project set gamma model
check "project set model: set"                                 0 '^SET gamma model opus$' cs project set gamma model opus
check "… said"                                                 0 'PROJECT-SET project=gamma model=opus$' cat "$LOGF"
check "… the record has it, last"                              0 '^S\|gamma\|.*\|opus$' cs project set gamma show
check "… the task runs on it"                                  0 ' --model opus( |$)' run133 M3
check "… RUN-START says it"                                    0 'RUN-START project=gamma run=[0-9TZ]+ model=opus' cat "$LOGF"
check "… before what the reviewer wrote into the task"         0 ' --model opus( |$)' run133 M4 'Model: haiku'
absent "… which is not passed too"                             'haiku' grep -o -- '--model [a-z]*' "$FAKE133_LOG"
# a model among the project's own flags (Advanced: command options): the chosen one takes its place, once
cp "$F133" "$T/f133.before"; printf '%s --model claude-x-1 --verbose\n' "$(head -n 1 "$T/f133.before")" > "$F133"
check "… before the one in the project's flags, the others kept" 0 ' --verbose --model opus( |$)' run133 M5
ok "… one model only"                                          '[ "$(grep -o -- "--model" "$FAKE133_LOG" | grep -c .)" = 1 ]' "$FAKE133_LOG"
cs project set gamma model default > /dev/null
check "default: the flags' own again"                          0 ' --model claude-x-1 --verbose' run133 M6 'Model: sonnet'
cp "$T/f133.before" "$F133"
check "… and the reviewer's per task"                          0 ' --model haiku( |$)' run133 M7 'Model: haiku'
# a model belongs to the tool it was chosen for
cs project set gamma model opus > /dev/null; cs project set gamma executor codex > /dev/null 2>&1
check "another tool: Claude's model does not go to it"         0 '^S\|gamma\|-\|-\|0\|codex\|.*\|-$' cs project set gamma show
absent "… Codex runs on its own default"                       ' -m ' run133 M8 'Model: sonnet'
check "… (Codex it was)"                                       0 '^ARGS: exec --cd ' cat "$FAKE133_LOG"
check "Codex with a model of its own"                          0 '^SET gamma model gpt-6\.2-astra$' cs project set gamma model gpt-6.2-astra
check "… passed to codex exec"                                 0 '^ARGS: exec --cd .* -m gpt-6\.2-astra -o ' run133 M9
check "… RUN-START says it"                                    0 'RUN-START project=gamma run=[0-9TZ]+ model=gpt-6\.2-astra agent=codex' cat "$LOGF"
cs project set gamma executor claude > /dev/null 2>&1
check "back to Claude Code: its own model, not Codex's (3.0.146)" 0 '^S\|gamma\|.*\|opus$' cs project set gamma show
cs project set gamma executor agy > /dev/null 2>&1
check "the Antigravity CLI: its own default model only"        2 "the Antigravity CLI does gamma's tasks on its own default model" cs project set gamma model gemini-x
check "the help names it"                                      0 'project set <p> model <model>\|default' cs help
D133="$ROOT/desktop/lib/src"
ok "app: who does the tasks has a model box, as the auditor"   '[ "$(grep -c "^ *ModelBox($" "$D133/project_settings.dart")" = 2 ] && grep -q "role: .executor.," "$D133/project_settings.dart" && grep -q "role: .auditor.," "$D133/project_settings.dart"'
ok "… its command"                                             'grep -q "\[.project., .set., project, .model., m.isEmpty ? .default. : m\]" "$D133/model_actions.dart"'
ok "… the default says that the reviewer picks by the job"      'grep -q "Model: varsayılan (reviewer işe göre seçer)" "$D133/project_settings.dart" && grep -q "modeli reviewer işe göre seçer" "$D133/words_more.dart"'
if [ -n "$C133" ]; then export FLARMONY_CLAUDE="$C133"; else unset FLARMONY_CLAUDE; fi
if [ -n "$X133" ]; then export FLARMONY_CODEX="$X133"; else unset FLARMONY_CODEX; fi
if [ -n "$H133" ]; then export FLARMONY_RUN_SHELL="$H133"; else unset FLARMONY_RUN_SHELL; fi
unset FAKE133_LOG; rm -f "$N133" "$G133"/task_M*.md "$G133"/prompt_M*.taken.md
reset
