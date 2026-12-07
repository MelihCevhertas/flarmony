# For the <name> reviewer — join flarmony

`flarmony project add` (or the Flarmony app) registered this project as `<name>` (folder `<path>`) and wrote this file
from `~/flarmony/rollout/prompt_join_template.md`. Replace `<id>` with your next task id and hand the task below over.

## What you need to know
This Mac runs one scheduler for every Claude Code executor: `~/flarmony` (design in `~/flarmony/<designdoc>`), state in
`~/.flarmony-state`. The executor's watch cron runs only `~/flarmony/bin/flarmony tick <name>`; heavy steps (emulators,
Docker-heavy work, `flutter build`, e2e) go through `flarmony run` and wait in one queue with the other projects; at
most 2 executors work on a task at the same time; <owner> sets the budget mode. A prompt with a line `Priority: P1` among
its first 15 lines goes first. A prompt is taken only when its last line is `# end of prompt`. In your review, read the
task's lines in `~/.flarmony-state/events.log` (`grep 'task=<id>'`). If your session cannot read `~/flarmony` or
`~/.flarmony-state`, ask <owner> to connect them (read only is enough).

## The task (as `next_prompt.md`)

```markdown
# Task <id> — join flarmony

This Mac runs one scheduler for every executor: `~/flarmony` (<owner>'s local repo), state in `~/.flarmony-state`. Read
`~/flarmony/<designdoc>` §1–§5 and `~/flarmony/rollout/<name>/CLAUDE_section.md` first. Do not edit anything under
`~/flarmony` or `~/.flarmony-state`; differences go under Ask <owner> with the change you propose.

## Steps
1. `/bin/bash ~/flarmony/test/run_tests.sh` → last line `== <n> passed, 0 failed` (any FAIL: stop, report it, change
   nothing). `~/flarmony/bin/flarmony doctor` → `0 error(s)`.
2. `~/flarmony/bin/flarmony task start <name> <id>` → `STARTED`.
3. Check the `<name>` line of `~/flarmony/projects.conf` against the repo: every local port this project binds, its
   emulator and simulator names. Table: port → where it is set. Anything missing → Ask <owner>.
4. Add `~/flarmony/rollout/<name>/CLAUDE_section.md` to CLAUDE.md as its own section. If CLAUDE.md has older rules
   about waiting for other projects or about a heavy-step lock, replace them with one line pointing to the new section.
5. Wrap every heavy step this project's scripts run (emulator/simulator, local Supabase start/reset, backups, pgTAP,
   `flutter build`, e2e) in `~/flarmony/bin/flarmony run <name> <id> <step> -- <command…>`, either in the scripts
   or in how CLAUDE.md tells you to call them. List each one in the report.
6. Watch cron: the cron's prompt is "Run ~/flarmony/bin/flarmony tick <name> and follow CLAUDE.md 'Executor scheduling
   and the heavy-step lock'." Run the tick once by hand and create the cron at the interval it prints.
7. Live proof: one real heavy step through `flarmony run`, then `~/flarmony/bin/flarmony lock` → `FREE`.
8. Report section "flarmony": test summary line, doctor output, port table, the heavy steps you wrapped, the first tick
   line, `~/flarmony/bin/flarmony status`, `grep 'task=<id>' ~/.flarmony-state/events.log`. Commit as this project's rules
   say. After the report: `~/flarmony/bin/flarmony task done <name> <id>`.

# end of prompt
```
