<!--
Template for every project's CLAUDE.md. Replace <name>, <emulator>, <simulator>, <ports> with the project's line in
~/flarmony/projects.conf. The text between the two rules below goes into CLAUDE.md as one section.
-->

---

## Executor scheduling and the heavy-step lock (Flarmony; <owner>, 14 Nov 2026)

Every Claude Code executor on this Mac follows one scheduler, `~/flarmony/bin/flarmony` (code and policy in
`~/flarmony`, state in `~/.flarmony-state`, design in `~/flarmony/<designdoc>`). This project is registered as **`<name>`**.
Run each flarmony command as its own tool call, never chained with `&&` or inside `$(…)`. Never edit files under
`~/.flarmony-state` by hand.

**Watch cron.** The cron that watches `<reports>/next_prompt.md` runs one command per tick:
`~/flarmony/bin/flarmony tick <name>`. Act on the first word of its one-line answer and do nothing else on that tick:
- `IDLE`: no complete prompt. End the turn.
- `TAKE prio=<n>`: run `~/flarmony/bin/flarmony task start <name> <task id>` (the id from the prompt's title). On
  `STARTED`, take the prompt as usual (rename it to `prompt_<id>.taken.md`) and work. On `HOLD`, leave it and end
  the turn.
- `HOLD reason=slots`: the task slots are taken (two by default; near Claude's limits Flarmony's pilot allows fewer).
  Leave the prompt, end the turn.
- `HOLD reason=gate`: the last task's test gate runs first (Flarmony runs it). Leave the prompt, end the turn.
- `PAUSED reason=budget-…`, `reason=share` or `reason=night`: <owner>'s budget mode, the pilot, the project's weekly
  share of Claude's limit or a `When: night` header holds this prompt. Leave it, end the turn.
- `CONTINUE task=<id>`: you are mid-task. Check your background runs and carry on.

Every answer ends with `interval=<minutes>` (15 by day, 30 from 01:00 to 08:00 <tzlabel>, 60 after 3 hours without a
task or while paused). If it differs from your cron's interval, replace the cron with one at that interval in the same
turn; the cron's prompt stays "Run ~/flarmony/bin/flarmony tick <name> and follow CLAUDE.md 'Executor scheduling and the
heavy-step lock'." The cron lives only in this session and Claude Code removes it after 7 days: create it when a session
starts, and again when 7 days have passed. flarmony restarts an interactive session every 2 hours (a fresh session sets
up its cron), and the Flarmony app warns when an executor's ticks stop.
`note=resident-overdue:<what>`: something you left running is past its time; stop it or extend it (below).
`note=heavy-lock-held`: you hold the heavy lock while not on a task; release it.
After the report: `~/flarmony/bin/flarmony task done <name> <task id>`, and act on any `WARN` line it prints.

**Heavy steps.** Heavy = booting or using an emulator or simulator; Docker-heavy work (local Supabase start or db
reset, restoring a backup, pgTAP runs, rehearsals); `flutter build` (web, apk, ipa); e2e runs. Everything else
(editing, unit tests, analyze, git, reports) needs no lock. One heavy step runs at a time on this Mac, across all
projects, in queue order: priority first (a task whose prompt says `Priority: P1` before P2), then arrival; a request
that has waited 60 minutes goes first. Hold the lock around each heavy step, never around a whole chain.
- Default: `~/flarmony/bin/flarmony run <name> <task id> <step> [--wait 20] [--max 90] -- <command…>`. It queues,
  waits inside the shell (no model turns), holds the lock, refreshes it every 5 minutes, releases it when the command
  ends (also on failure or TERM) and exits with the command's status. Exit 75 = not acquired within `--wait`: the
  command did not run and the place in the queue is kept for 60 minutes. Start it in the background under the usual
  watchdog; an unattended chain passes `--wait 180`.
- By hand, only for a step that cannot be wrapped: `~/flarmony/bin/flarmony acquire <name> <task id> <step> --wait 9`
  in a foreground call with a 10-minute timeout. `ACQUIRED` or `STALE-TAKEN …` → go; then
  `~/flarmony/bin/flarmony refresh <name>` at least every 10 minutes and `~/flarmony/bin/flarmony release <name>`
  right after the step.
- Not acquired: write a Progress line "waiting for heavy lock held by <owner line>, queue position <n>", do non-heavy
  work and ask again at the next step. flarmony logs every wait in `~/.flarmony-state/events.log`; the Progress line is
  still yours.
- A hold longer than `--max` (default 90 minutes) is no longer refreshed: OVERDUE is logged and the next in line takes
  the lock 20 minutes later. Give a single step that may run longer an explicit `--max` and say why in Progress.
- A lock not refreshed for 20 minutes is stale; `run` and `acquire` take it over and print the old owner line (copy
  it into the report). Never remove, refresh or release another project's lock or queue entry.

**Things left running.** Shut an emulator or simulator down as soon as the steps that need it are done, unless the
next step of the same task needs it within 10 minutes. Anything heavy that stays up after its step (an emulator, a
local stack, a demo with previews) is registered:
`~/flarmony/bin/flarmony resident add <name> <what> --until <minutes> --note "<why>" --stop "<command that stops it>"`,
and removed when you stop it: `~/flarmony/bin/flarmony resident rm <name> <what>`. With `--stop`, Flarmony runs that
command in the project folder when the thing is still up 10 minutes after its time (e.g.
`--stop "adb -s emulator-5554 emu kill"`, `--stop "supabase stop"`). Never stop another project's containers,
emulator or processes; an overdue one without `--stop` is <owner>'s call.

**Limits Flarmony keeps.** A headless run older than 3 hours is stopped and its task closed as incomplete: keep tasks
small enough for one run. Flarmony notes the commit when a task starts and ends; a task that changes protected files
(migrations, `.env`, keys, secrets) becomes a question for <owner>, and its commits can be reverted as one range. A
protected file can be written only when the task's prompt names it on a `Protected:` line (secret files never); the
guard blocks it otherwise: leave that part undone and put it under "Ask <owner>". A commit that holds what looks like a
key or token stops the project's queue until <owner> answers.
When the project has a test gate, Flarmony runs it after each finished task before the next one starts.

**Push, tags, deploys** (<owner>, 2 Dec 2026). When this project has a CI record, Flarmony pushes its main branch once a
night: the last commit that passed the test gate; never push it yourself, commit and leave it. Never make, delete or
push a tag, start a workflow, make a release or deploy: deploys run only from <owner>'s own `v*` tags. A file under
`.github/workflows/` is written only in a task whose prompt names it on a `Protected:` line.

**Budget.** <owner> sets the budget mode (`normal`, `tight`, `stop`). You see it only through `tick`; never change it.

**Own devices and ports.** Emulator `<emulator>`, simulator `<simulator>`, ports `<ports>` (as in
`~/flarmony/projects.conf`). A new port or device goes under Ask <owner> before use.

**Questions for <owner>.** A question only <owner> can answer: skip that part, never wait for an answer. List it under
"Ask <owner>" in the report and add it to `<reports>/<askfile>` in exactly this form, each line at the start of the
line (no indent, no list marker), English field names, the next free number. Write everything <owner> reads (question,
why, options, recommendation) in <asklang>, <owner>'s own language; code, file names and commands stay as they are. Never
decide yourself what is <owner>'s to decide: ask (<owner>, 27 Nov 2026: <owner> steers):
```
## Q<n> · <YYYY-MM-DD> · <task id> · open
**Question:** <one line>
**Why it matters:** <one or two sentences>
**Options:** A) … B) …
**Recommendation:** <letter and why, one sentence>
**Risk:** <low | medium | high>
**Answer:**
```
The Flarmony app shows these fields to <owner> and writes the answer after `**Answer:**`. Risk low = reversible and
internal; money, production, legal, external accounts, user-visible wording, data or deleting = high. No question is
answered for <owner>: it stays open until <owner> answers.

`~/flarmony/bin/flarmony status` shows the lock, the queue, every executor and what is left running.

---
