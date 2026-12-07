# The project ruler (Flarmony 3.0.74)

Nine criteria, each scored 0-100. The score is their mean, rounded; also count how many are at 85 or more.

Rules:

- No score without evidence and no deduction without evidence. Cite `file:line` in ./project, a section of
  ./EVIDENCE.md or a line of ./HISTORY.txt.
- A criterion gets 85 or more only when its "85+" line is fully met. Most criteria then sit between 60 and 84.
- A criterion whose evidence is in none of what you were given gets at most 60; say what is missing.
- Files listed in ./LEFT_OUT.txt were kept from you on purpose (they may hold secrets or data, or are generated or
  large). Do not deduct for their absence; their names alone may be evidence (a `.env` committed to git).
- Judge the project as it is now (its last commit) and how its work went in the last 30 days, not its plans.

Sources: ./project (the repository at its last commit, read only), ./HISTORY.txt (its last 300 commits),
./EVIDENCE.md (what Flarmony recorded: tasks, the test gate, CI, security findings, the audit, the decisions
file), ./LEFT_OUT.txt.

## 1. Task success

How much of the work its AI executors started ended done and was accepted by its reviewer.
Evidence: EVIDENCE "Tasks" (the score card and each task's status and the reviewer's last word).

- 85+: at least 10 tasks ended in 30 days; 90% or more ended done; 85% or more of the decided ones were accepted.
- 60-84: most tasks end done and are accepted, but under those rates, or fewer than 10 tasks ended.
- Under 60: a third or more of the tasks did not end done, or were turned back.

## 2. Work that came back

Tasks turned back by the reviewer, or reverted at the owner's request, within 7 days of their end.
Evidence: EVIDENCE "Tasks" (returned; "returned within 7 days" of the tasks that ended 7 to 30 days ago; times
turned back; revert asked).

- 85+: at most 10% of the tasks fully seen for 7 days came back, and none was reverted.
- 60-84: up to a quarter came back, or one revert.
- Under 60: more than a quarter came back, or more than one revert.

## 3. Test gate

The command Flarmony runs after every task before the reviewer sees it: whether it exists, how often it passes,
how long it takes. Evidence: EVIDENCE "Test gate"; ./project for what the command runs.

- 85+: a gate command exists and runs the project's tests (not only a build or a format check); 90% or more of its
  runs in 30 days passed; none broke; none timed out; the median run is under 10 minutes.
- 60-84: a gate that runs tests but fails, breaks or times out more often, or runs only part of the tests.
- Under 60: no gate, or a gate that runs no test.

## 4. Test depth

Which parts of the code have tests, against the size and the risk of each part. Evidence: ./project (the test
folders against the source folders: unit, widget or UI, integration, database rules, end-to-end).

- 85+: every part that handles data, money, permissions or users' input has tests that exercise its failure cases,
  not only the happy path; the tests run in the gate or in CI.
- 60-84: the core logic is tested; risky parts or failure cases are partly untested.
- Under 60: few tests, or tests that only check that things build or render.

## 5. CI

A workflow that builds and tests every pushed commit, and how its night runs went. Evidence:
./project/.github/workflows (or the CI files the project uses) and EVIDENCE "CI".

- 85+: the workflow runs the project's tests (not only a build or lint); the night runs of the last 7 days that
  ran were green, or a red one was fixed within a day.
- 60-84: a workflow that builds or lints but tests little, or night runs often red or not running.
- Under 60: no workflow.

## 6. Security

Secrets, access rules and the AI runs' conduct. Evidence: EVIDENCE "Security" (key or token patterns found in a
task's commits, protected files changed, calls the guard blocked, the OS sandbox) and ./project (how keys and
secrets are read, authentication, authorization: row-level security or its equivalent on every table or endpoint
with users' data, input checks). The names in ./LEFT_OUT.txt (a committed `.env` or key file) count.

- 85+: no secret found in 30 days and none in the code (keys come from the environment or a secret store, and the
  files that hold them are ignored by git); every table or endpoint with users' data has an access rule; users'
  input is checked where it reaches data; no guard block shows a run trying to leave its project.
- 60-84: no secret in the code, but access rules or input checks have gaps, or the runs were blocked from leaving
  their project more than rarely.
- Under 60: a secret in the code or found in a task's commits, or users' data with no access rule.

## 7. Code health

Structure, duplication, size of files, lint. Evidence: ./project.

- 85+: a lint configuration with the platform's recommended rules or stricter; no file over 800 lines without a
  reason; no large copy-pasted blocks; a structure (layers, modules) a newcomer can follow; little dead code.
- 60-84: lint present but loose, a few oversized files or duplicated blocks.
- Under 60: no lint, many oversized files, or tangled structure.

## 8. Documents

What a new developer, or the next AI run, reads first. Evidence: ./project (README: what it is, how to run, test
and deploy it; CLAUDE.md's project part: its rules and architecture) and EVIDENCE "Decisions" (the decisions file
the reviewer keeps, with dates).

- 85+: the README lets a new developer run and test the project; CLAUDE.md states the project's rules and its
  architecture; the decisions file has entries from the last 30 days.
- 60-84: two of the three.
- Under 60: one or none.

## 9. Output quality

How the audit rated the project's finished tasks (the owner's rating wins over an AI's). Evidence:
EVIDENCE "Audit" (the last 90 days).

- 85+: at least 3 rated tasks in 90 days; none bad; at least two thirds good.
- 60-84: rated tasks mostly good or ok, at most one bad.
- Under 60: two or more bad.
- Fewer than 3 rated tasks: at most 70, and say so.
