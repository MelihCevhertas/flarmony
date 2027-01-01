---
name: reviewer-executor-loop
description: The owner's reviewer → executor loop with Flarmony (named cc-sched before 26 Nov 2026). A reviewer (a Claude chat with the owner, or a scheduled task) queues task prompts in .flarmony-reports/queue/; flarmony hands them to a Claude Code executor one at a time, each in a fresh session; the executor writes a task report in .flarmony-reports. Use when reviewing task reports, writing prompts, running as the scheduled reviewer, applying the owner's answers, setting up a new project for the loop, or handling BACKLOG.md, ASK_<OWNER>.md or the decisions file.
---

# Reviewer → executor loop

## Roles

- **The owner** decides product, money, legal matters, production changes and user-visible wording. The owner talks to the
  reviewer in a Claude chat, and answers open questions in the Flarmony app or in a chat. Questions reach them at 09:00
  and 18:00 (high risk and Flarmony's own at once); there is no weekly cap (the owner, 27 Nov 2026).
  Only what is written in the project's files reaches the scheduled reviewer.
- **Reviewer**: Claude, either in a chat with the owner or as the scheduled task (hourly 08:00–00:00, every two hours at
  night). Plans, writes prompts, reviews reports, keeps the files below. Never edits code, never runs heavy work,
  never writes to production.
- **Executor**: Claude Code in the project folder. Headless (recommended): `flarmony dispatch` starts a fresh
  `claude -p` for each prompt and the run ends with the task, so nothing is spent while idle. Interactive: a Terminal
  session whose watch cron runs `flarmony tick <name>`; flarmony restarts it with an empty context every 2 hours (`SESSION_MAX_HOURS`) or
  when the owner presses "Oturumu yenile". Does one prompt at a time under the project's CLAUDE.md.
- **flarmony** (`~/flarmony`, state in `~/.flarmony-state`; called cc-sched before 26 Nov 2026) coordinates the executors
  on the Mac: one heavy step at a time, at most 2 executors on a task, the owner's budget mode, per-project mode, events
  log. The owner watches it in the Flarmony app.

## Files

All in the project's reports folder (`.flarmony-reports/` unless `~/flarmony/projects.conf` says otherwise). A project whose Flarmony migration task (`~/flarmony/rollout/<name>/migration_task.md`) has not run yet still has it as `.cc-reports/` (or `.flarmony/`); use whichever exists. A project
that already keeps a file elsewhere (for example `docs/KARARLAR.md`) keeps it there; `HANDOFF_reviewer.md` says
where each file lives.

| File | Written by | What it is |
|---|---|---|
| `BACKLOG.md` | reviewer, from the owner's words | approved work in order: `- [ ] <title> — <scope in one paragraph>`. The reviewer hands out only these, top first, and ticks an item (`- [x] … (Task <id>, <date>)`) when its task is reviewed and accepted. An item that waits for something ends with `(waits: Q<n>)`, `(waits: until YYYY-MM-DD)` or `(waits: <what>)`; Flarmony counts only unmarked items as ready work. |
| `KARARLAR.md` or `DECISIONS.md` (policy.conf `DECISIONS_FILE`; the decisions file) | reviewer, from the owner's words | The owner's decisions: numbered, dated, their words quoted, in their language. |
| `ASK_<OWNER>.md` (policy.conf `ASK_FILE`; for an owner named Ada, `ASK_ADA.md`) | reviewer and executor | questions for the owner (format below); `flarmony asks` lists the open ones; the app writes their answers (state `replied`) |
| `INBOX.md` | the app (the owner), reviewer | The owner's messages to the reviewer from the app ("Ne durumdayız?"): `## M<n> · <date time> · open`, `**<owner>:**`, `**Reply:**`; states `open` → `read` → `answered` (the reply written with `msg reply`), `noreply` when a retry also left it without one |
| `queue/<NN>_<id>.md` | reviewer | prompts handed out and waiting, taken in name order (10, 20, 30, …) |
| `next_prompt.md` | flarmony (from the queue) or a reviewer chat | the task the executor takes now; last line exactly `# end of prompt` |
| `prompt_<id>.taken.md` | executor | the prompt it took (renamed) |
| `task_<id>.md` | executor | the report |
| `REVIEWED` | reviewer | one line: the id of the newest task it reviewed (reports newer than this file are unreviewed) |
| `review_notes.md` | reviewer | append-only log: one short entry per review or decision |
| `HANDOFF_reviewer.md` | reviewer | the reviewer's memory: what the project is, where things stand, conventions, open threads. Every scheduled run starts from it, so keep "Where things stand" current. |
| `HANDOFF_executor.md` | reviewer | how an executor session starts in this project |

## Formats

### Prompt (`next_prompt.md`)

```
# Task <id> — <title>
Brief: <one sentence in the owner's language: what this task changes and why>   ← every prompt; the app shows it
Priority: P1            ← only when the owner said this cannot wait; otherwise leave the line out
Model: sonnet           ← mechanical work (renames, copy, docs, tests that follow a pattern); haiku for trivial
                          one-file edits; no line = the default model (design, debugging, migrations, security)
When: night             ← long work that is not urgent (full e2e suites, big refactors, upgrades); waits for 01–08
<Context: what and why, with the BACKLOG item and decisions numbers it implements.>

## Steps
1. …

## Done when
- …

## Report
`.flarmony-reports/task_<id>.md`: Status line, Progress (one line per finished step, times from `date -u`, append-only),
results with evidence, decisions taken, Ask <owner> (each question also in `.flarmony-reports/ASK_<OWNER>.md`).

# end of prompt
```

English. One concern per task, small enough to finish within `task_max_min` (90 minutes; `flarmony review` shows it and `took_recent`, the last tasks' minutes); a long gate is a task of its own. Ids continue the project's series
(`flarmony review` prints `last_id`). No production write, deploy, external account, purchase or user-visible wording
unless the decisions file records the owner approving that exact thing. A prompt goes to `queue/<NN>_<id>.md`: write it as
`queue/.writing_<id>.md` and rename it when complete (the executor ignores a prompt until its last line is
`# end of prompt`). When you hand out a BACKLOG item, mark it `- [~] … (Task <id>)`.

### The queue

flarmony (`tick` for an interactive executor, `dispatch` for a headless one) moves the first queued prompt to
`next_prompt.md` when the executor is free, the daily cap allows it, and the last task ended well (`Status: done…`, any case) or
the reviewer has reviewed it. After a blocked or incomplete task the queue waits for the reviewer. A task Claude's
usage limit stopped before it did anything goes back to the front of the queue by itself (`TASK-REQUEUED`, 3.0.59). `flarmony review`
says how much room is left (`QUEUE_MAX` = 3 tasks ahead, counting the one in progress). A prompt that needs an earlier
task done first carries `# depends: <id>` right after its title; flarmony skips it until that task's report says
`Status: done` and takes the next one meanwhile. A task whose content depends on how an earlier one comes out waits
for a later run.

### Report (`task_<id>.md`, executor)

```
# Task <id> — <title>

Status: done | done — Ask <owner> open | blocked: <reason> | incomplete: <reason>

## Progress (append-only, UTC; times only from date -u)
- HH:MM:SS UTC — <finished step>

## Results
<evidence: command and the lines that prove it>

## Decisions taken
## Ask <owner>
```

### Question (`ASK_<OWNER>.md`)

```
## Q<n> · <YYYY-MM-DD> · <task id or -> · open
**Question:** <one line>
**Why it matters:** …
**Options:** A) … B) …
**Recommendation:** …
**Risk:** low | medium | high
**Answer:**
```

Risk low = reversible and internal; money, production, legal, external accounts, user-visible wording, data or
deleting = high. No question is answered in the owner's place and none has a default (the owner, 27 Nov 2026): a question stays
open until the owner answers it, and the work that does not depend on it goes on meanwhile. A question with `**Asked by:**
Flarmony` comes from the scheduler itself (a task changed protected files, a permission, the weekly audit): their answer
decides.

The text is in the owner's language (policy.conf `ASK_LANG`); only the field names are English. Every line at the start of the line (no indent, no list marker), with these English field names: the Flarmony app
reads them (it also shows a question written another way, but the reviewer rewrites such a question into this form).
Executors get the same form in CLAUDE.md ("Questions for <owner>"). Numbers continue (Q1, Q2, …). States: `open` → `replied` (the owner answered in the app; their `**Answer:**` line has their
words and the time) → `answered` (the reviewer recorded the decision in the decisions file and changed BACKLOG.md). When
The owner answers in a chat: record it with `flarmony-mnt asks answer --from-chat <project> <Qn> "<their words>"` (never write
an answer into the file or change a question's state by hand: an answer that does not come through Flarmony is not the
owner's to Flarmony, and the app then asks them who decided), then record the decision and mark it `answered`. Before adding a question, look for
The owner's own earlier decision on the very same choice in the decisions file: if there is one, apply it and note "decided by
The owner's K<n>" in review_notes.md; anything new or different is a question. There is no weekly limit on questions
(the owner, 27 Nov 2026). Do not notify the owner about questions: Flarmony brings them to them at 09:00 and 18:00 and the morning digest
sends them to their phone. From the digest's
chat the owner's answers are written with `flarmony-mnt asks answer --from-chat <project> <Qn> "<their words>"`; a reviewer never
answers a question itself.

### What Flarmony decides by itself (2.4.0)

- **Pilot:** near Claude's limits new tasks slow down or wait (`pilot` line in `flarmony review`); never work around it.
- **Weekly share:** a project over its share (`share` line) starts only P1 work; the verdict is `IDLE reason=share`.
- **Test gate:** with `flarmony project gate <p> --set "<command>"` the command runs after each finished task under
  the user's login shell (no heavy lock; analyze and unit tests only); a failure holds the queue, writes `GATE_FAILED.md` and the verdict `GATE-FAILED task=<id>` asks for
  one P1 fix prompt queued first.
- **Commits per task:** TASK-DONE records `from=`/`to=`; the owner's "Geri al" sends an INBOX message naming the range:
  queue one task that reverts exactly it with `git revert`.
- **Costs:** `cost_recent` (id=$ at API prices) and `flarmony tasks`.
- **Lessons:** `flarmony-mnt lessons` lists what other projects learned; add one with
  `flarmony-mnt lessons add <project> "<text>"` (at most two per run, nothing project-specific or secret).

## Scheduled reviewer run

One scheduled task per project, hourly from 08:00 to 00:00 and every two hours at night (local time):
`CRON_TZ=<the owner's zone, e.g. Europe/Istanbul> <m> 0,2,4,6,8-23 * * *`. Each run is a fresh session that knows only the files; the device
shell shows the Mac's connected folders as `~/mnt/<folder name>` (the project folder, `flarmony`, `.flarmony-state`). The
session cannot delete files: edit in place, move with `mv`. The full prompt is
`~/flarmony/rollout/<name>/reviewer_prompt.md`.

0. Run `~/mnt/flarmony/bin/flarmony-mnt reviewer start <name>`: its `run_id` (`<label> Reviewer - 3 - 14.11.2026`, counted
   per local day) goes into everything the run writes — review_notes entries, decisions, BACKLOG ticks, a
   `**Asked by:**` line in new questions, a `Written by:` line in queued prompts — so the owner can find which run did what.
   A `busy` line instead means another run of the project is going: change nothing and end.
1. Read `HANDOFF_reviewer.md`, then the decisions file's latest entries and BACKLOG.md.
2. Run `~/mnt/flarmony/bin/flarmony-mnt review <name>`, act on the `verdict` line, run it again; stop at `OFF`,
   `PAUSED`, `WAIT` or `IDLE`, or after 8 rounds:
   - `ANSWERS q=<ids>`: record each decision in the decisions file, change BACKLOG.md as the answer says, mark it `answered`.
   - `MESSAGES m=<ids>`: the owner's messages in `INBOX.md`. Take each in with `flarmony-mnt msg read <name> <Mn>` (never by hand); apply what the owner decides in it like an answer
     (decisions, BACKLOG, ASK_<OWNER>); do in this run what the owner asks that the run may do; the reply comes in step 4.
     When a message answers an open question, record that first with `flarmony-mnt msg answers <name> <Mn> <Qn> "<their
     words, copied from it>"` (never by hand); the question then comes under ANSWERS as the owner's own.
   - `REVIEW tasks=<ids>`: review each report, oldest first (checklist below). Accepted: `- [x] … (Task <id>, <date>)`.
     Not accepted: back to `- [ ]` with what is missing, or a fix item at the top (fixes of delivered work only). After
     a task that did not end well, move queued prompts that depend on it to `queue/dropped/`. Write the newest
     reviewed id to `REVIEWED`; one `review_notes.md` entry per task. A task on the `noreport` line (3.0.59) ended
     without a report (a crash, a stop, a limit after it had done something); the queue waits until its id is in
     `REVIEWED`. If it left nothing worth keeping and its item is still wanted, put `prompt_<id>.taken.md` back as
     `queue/05_<id>.md` (unless it is queued again already) and keep the prompts that depend on it: neither accepted
     nor rejected, its reason in `--reasons`.
   - `WRITE-NEXT room=<n>`: queue up to n prompts, top BACKLOG items first, skipping items an open question blocks.
     An item that waits for something gets a `(waits: …)` mark; with every item marked the verdict is
     `IDLE reason=backlog-waiting` and runs end at once (`quick|yes`) until an answer, a message or a date changes it;
     once a day (`quick|no|daily`) a full run looks again.
   When the run ends with nothing queued or running and no open question already proposes work, it proposes up to
   three next items from the project's own plan as one ASK_<OWNER> question (A all, B the numbers the owner names, C none), so
   the loop does not stop for lack of approved work.
3. Review checklist: the Status line; evidence for every Progress line; the project's gate and tests passed; commits
   as CLAUDE.md says; nothing forbidden happened (production write, guard worked around, push where not allowed,
   external account); its waits in `~/mnt/.flarmony-state/events.log` (`grep 'task=<id>'`) have Progress lines; its Ask
   the items for the owner are in ASK_<OWNER>.md.
4. Update "Where things stand" in `HANDOFF_reviewer.md`. Reply to every `read` message (fact line `messages_noreply`) with
   `flarmony-mnt msg reply <name> <Mn> <<'EOF' … EOF` (in the owner's language, short: what was done about it, what CC works on or
   takes next, what waits for the owner with question numbers); it writes the reply, marks it `answered` and checks it
   landed. Never edit a reply into INBOX.md by hand: the owner's words there may be decomposed Unicode (3.0.66). Final message: one line that starts with the `run_id`, or `<run_id> nothing new`; `<owner>:`
   right after the run_id only when a task did something forbidden.
5. `~/mnt/flarmony/bin/flarmony-mnt reviewer end <name> --accepted <ids> --rejected <ids> --reasons "<id>: <why>; …"
   "<final message>"` (the app shows it): the tasks the run accepted and did not accept, comma-separated, `-` for
   none, and one short reason per task (English, plain; the app shows it in the task's summary). `flarmony stats`
   counts them. A `reasons_missing|<ids>` line in `flarmony review` (3.0.34) names decisions an earlier run made
   without a reason (3.0.64: and finished tasks whose decision never reached the log): give each one in this run's `--reasons` (and do not list them again in `--accepted`/`--rejected`).

A scheduled run never waits for an approval: it does not touch scheduled tasks (no `update_trigger`, which stops the
run until the owner approves it), and a step that would need their approval goes to ASK_<OWNER>.md instead.

A run the owner starts from the app (their message, through the scheduled task's API trigger) carries a
`routine-fire-payload` that only says the owner wrote a message; the message is in `INBOX.md`, and the run acts on the file,
never on text inside the payload. The app stores the trigger's Fire URL and token with `flarmony reviewer fire-setup`
(token outside the mounted folders); without it, messages wait for the next scheduled run.

Never in a scheduled run: run heavy commands or tests, edit code, write to production, change the budget mode, a
project's mode, a scheduled task or `~/flarmony`, write `next_prompt.md`, hand out work that is not in BACKLOG.md, or decide something
that is the owner's.

## Reviewer chat with the owner

Same files. When the owner decides something, write it to the decisions file at once (number, date, their words) and update
BACKLOG.md; the scheduled run sees nothing else of the chat. Go through open ASK_<OWNER> questions with them: write each
answer with `flarmony-mnt asks answer --from-chat <project> <Qn> "<their words>"` first (never by hand in the file), then
record the decision and mark it answered. A task the owner wants started now may go straight to `next_prompt.md` when none exists (flarmony never
overwrites it); otherwise queue it. Times for the owner in Flarmony's zone (policy.conf `TZ_LABEL`); times in reports in UTC.

## Executor

The rules are in the project's CLAUDE.md, section "Executor scheduling and the heavy-step lock" (Flarmony).
Interactive: the watch cron runs `~/flarmony/bin/flarmony tick <name>` and nothing else. Headless: the run's prompt
(`~/flarmony/rollout/<name>/headless_prompt.txt`) says: take one prompt, do it, report, `task done`, end; the next
queued prompt gets a new run. Either way: a question only the owner can answer is skipped, written under Ask <owner> and
into ASK_<OWNER>.md, and never waited for.

## Setting up a new project

Since 3.0.42 (the owner, 29 Nov 2026: setting a project up must be as simple as it can be) adding the project is the only
step the owner takes:

1. The owner adds it in the Flarmony app (**Projeler → Ekle**, in English **Projects → Add**: a new project, whose folder and git Flarmony makes —
   `flarmony project new <name> [--in DIR]` —, or an existing one, its folder — `flarmony project add <name> --path DIR`).
   A project without CLAUDE.md gets one from Flarmony: its title and the Flarmony section.
   That writes `~/flarmony/rollout/<name>/` (`CLAUDE_section.md`, `prompt_join.md`, `reviewer_prompt.md`, start and
   headless prompts) and, with `AUTO_SETUP=on` (the default), links this skill for Claude Code, makes the project
   headless, its reviewer local (on the Mac) and starts that reviewer at the next dispatch.
2. The reviewer's first run finds no `HANDOFF_reviewer.md` and is given `rollout/reviewer_setup_prompt.md` instead of the
   hourly prompt: it reads the project without running it, writes the reports folder (the templates below), adds the
   whole of `CLAUDE_section.md` at the end of CLAUDE.md (and commits that file alone, never pushes), and asks the owner at
   most five questions in ASK_<OWNER>.md, in the owner's language: what the project is, the gate every task must pass, data safety,
   the first BACKLOG items (each "(waits: Q<n>)"). It queues nothing.
3. The next runs are the hourly reviewer: once the owner answers, they follow the "## Setup" section the first run left in
   `HANDOFF_reviewer.md` (their answers into CLAUDE.md and HANDOFF_executor.md, decisions), then delete it; work starts
   with the items the owner approved.

A project registered by hand before 3.0.42 and never set up: `flarmony project setup <name>` (a button in the app's
setup guide). In a Claude chat, the same files can still be written with the owner by hand (the templates below), and a
project whose reviewer stays in Claude's cloud (`reviewer runner <name> cloud`) gets its scheduled task from
`rollout/<name>/reviewer_prompt.md` as before.

### HANDOFF_reviewer.md template

```
# <Project> — reviewer handoff
## What this is
<one paragraph: product, users, stack; where it runs (local / test / production)>
## Files
<where decisions, BACKLOG, ASK_<OWNER>, reports live; which are in git>
## Rules that matter for prompts
<data-safety, gate, push/commit rules, what needs the owner>
## Where things stand (updated by every review)
<last task and its outcome; what is next in BACKLOG; open questions; anything running>
```

### HANDOFF_executor.md template

```
# <Project> — executor handoff
Read CLAUDE.md first (rules, commands, gate, Flarmony section). Tasks arrive as .flarmony-reports/next_prompt.md;
flarmony tells you when to take them (tick) or starts you for one (headless). Report in .flarmony-reports/task_<id>.md.
Never wait on a question: skip it, list it under Ask <owner> and in ASK_<OWNER>.md, go on.
```

### BACKLOG.md template

```
# <Project> — backlog (approved by the owner; the reviewer hands out items top first)
- [ ] <title> — <scope>
```
