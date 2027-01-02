# events.log — the event schema (version 1)

`~/.flarmony-state/events.log`: one event per line.

```
<UTC ISO time> t=<epoch> <EVENT> key=value key=value …
```

- Values hold no spaces (`clean()` turns them into `-`); `|` becomes `/`.
- Lines are only ever appended (one `printf >>`; small writes are not split). The file is rotated: when `events.log`
  passes `LOG_MAX_MB`, lines older than `LOG_KEEP_DAYS` move to `events.log.old` (LOG-ROTATED); statistics read both.
- Adding a key is compatible; renaming a key or changing its meaning raises the schema version and is written here.
  The app (`HumanEvent`) shows an event it does not know as its raw line.
- `the owner` below is the person Flarmony works for (`OWNER_NAME` in policy.conf).

## The heavy-step lock and the queue
| Event | Keys | Meaning |
|---|---|---|
| ACQUIRED | project task step prio waited | the lock was taken (`waited` seconds) |
| RELEASED | project task step | the lock was released |
| WAIT-START, WAITING, WAIT-PARKED, WAIT-ABANDONED, WAIT-SLOT | project task step … holder until | a wait started, goes on, was parked, was given up (`until`: the last moment it waited), waits for a slot (every wait is recorded) |
| STALE-TAKEN, TAKEOVER-ABORT | project task … from | a stale lock was taken over / a takeover was given up |
| OVERDUE | project task | the lock passed its `--max` |
| RESIDENT-ADD, RESIDENT-EXTEND, RESIDENT-RM, RESIDENT-OVERDUE, RESIDENT-STOP | project what until rc | something left running in the background (an emulator…); `RESIDENT-STOP rc=N`: its stop command failed, its record stays and it is tried again every 10 minutes (3.0.146) |

## Tasks and headless runs
| Event | Keys | Meaning |
|---|---|---|
| TICK | project directive interval reason after on file stuck today cap | the decision given to an executor; `IDLE reason=held after=<task>`: work is queued but the last task has not ended and the reviewer has not looked yet. Every other IDLE with work queued names its reason: `depends on=<tasks> file=<prompt>` (`stuck=1`: nobody will finish that task), `writing file=`, `night`, `gate`, `secret`, `hours`, `cap today= cap=`; a bare IDLE has nothing queued |
| TASK-START, TASK-DONE | project task prio session; status took from to said | a task started / ended, with its commit range from..to; `status` from the report's `Status:` line; `said`: the executor's own `--status` |
| TASK-REQUEUED | project task reason took | a task stopped without doing anything; its prompt went back to the head of the queue; `reason=limit`: Claude's limit stopped it with no report, commit or change. No TASK-DONE; not counted against the daily cap |
| RUN-START | project run model session guard sandbox agent | a headless run started (`model=`: the one the owner chose for the project, else the prompt's `Model:` line; `guard=on`: the guard hook is on; `sandbox=on`: its Bash commands run in Claude Code's OS sandbox; `agent=codex`: Codex ran it; `scope=profile|off`: under Codex's write profile, or the old sandbox with `CODEX_WRITE_SCOPE=off`; `agent=agy guard=on`: the Antigravity CLI ran it, the guard in its hook) |
| RUN-END, RUN-INCOMPLETE, RUN-OVERDUE, RUN-LOST, RUN-STOP, RUN-FAILED, RUN-BACKOFF | project run rc reason why what … | (`RUN-STOP what=reviewer`: "stop everything" ended a reviewer turn on this machine too, 3.0.146) ended (`why`: on a nonzero exit, the reason from its log, such as `sandbox-unavailable` or `not-logged-in`); its task is unfinished; over its time; its process was lost (the machine restarted); stopped; could not start (`reason=guard-unsupported|guard-setup`: no run starts without the guard; `own-settings`: the project's own --settings would leave the guard out; `state-not-written`, `prompt-not-rendered`: the run's record or prompt could not be written). `RUN-STOP how=killed`: told a minute before, it went on; failed several times in a row |
| SLEPT | for | the machine slept between two dispatches (seconds); not counted in the runs' time. Also kept in `<state>/sleeps` (when it woke, how long): the "reviewer silent" alert does not count sleep |
| PROMPT-PROMOTED, QUEUE-HELD, QUEUE-CAP | project file / after status reason q / today cap | a queued prompt moved up / was held / the daily cap; `reason=secret q=Q<n>`: a commit holds something like a key, held until the owner answers (only their answer releases it; a question deleted unanswered is asked again, `was=Q<old>`) |
| QUEUE-WAIT | project file reason on | no prompt can start: the first one waits for the tasks in its `# depends:` line (`on=`) to report done or be accepted by a reviewer |
| QUEUE-RELEASED | project after reason q | a secret hold ended: the owner answered |
| USAGE-LIMIT, USAGE-LIMIT-CLEARED | project until motor by | Claude's limit was reached; nothing on Claude starts. `motor=codex`: Codex's limit was reached; only the work on Codex waits, until the "try again in …" Codex names. `motor=agy`: the Antigravity CLI's weekly limit is used up (`agy usage`); only the work on agy waits, until it resets |
| PILOT, PILOT-SET, BUDGET | mode slots why | the pilot's and the budget's decision |
| RUN-DRY | project task | dry-run mode: this task would have started now |
| HALT, RESUME | stopped keep_running via left budget | stop everything / go on; `via=chat` from a chat; `left`: projects whose run could not be stopped at that moment, the next dispatch stops it |
| QUEUE-MOVED | project task to | a queued task's place changed |

## The test gate, protected files, the guard, CI
| Event | Keys | Meaning |
|---|---|---|
| GATE-SET, GATE-START, GATE-PASS, GATE-FAIL, GATE-TIMEOUT, GATE-BROKEN | project task rc | the project's test gate (`flarmony project gate`), run after every task |
| GATE-RECORD-DELAYED, GATE-RECORDED, GATE-RECORD-LOST | project task result | a gate's result could not be written to the executor's record; it waits in its own file and the next check writes it |
| PROTECTED | project task files | a task changed protected files (migrations and the like): a question for the owner |
| CI-SET, CI-ALLOW | project repo branch workflow cleared; sha | the project's CI record (`flarmony project ci`) was written or cleared; the owner called a secret-scan finding a false alarm up to that commit |
| CI-PUSH-START, CI-PUSHED | project sha branch try took | the night push started / ended: the last commit that passed the gate, fast-forward only |
| CI-PUSH-FAILED, CI-PUSH-TIMEOUT | project sha rc reason try took | the push failed (`reason`: rejected, hook, auth, network, lost, scan, other) or ran over `CI_PUSH_MAX_MIN`; at most 3 tries a night, half an hour apart (none after rejected) |
| CI-PUSH-SKIPPED, CI-PUSH-HELD | project reason sha hits | no push tonight (`reason`: no-tested-commit, no-commit, remote, not-on-branch, tries); something like a key in the commits to push: held, one high-risk question |
| CI-NOWORKFLOW | project sha workflow | the pushed commit has no `.github/workflows/<workflow>`: no run to wait for |
| CI-PASS, CI-FAIL, CI-NORUN, CI-CHECK-FAILED | project sha run conclusion waited rc why | the GitHub Actions run of the pushed commit passed / failed (CI_FAILED.md, a CI-FAILED verdict for the reviewer) / did not come within `CI_WAIT_MIN` / gh could not read it |
| SECRET-SCAN-FAILED | project task from to tries | a task's commits could not be scanned (git failed three times); then SECRET-FOUND `hits=(scan):could-not-read`, the queue holds, a question |
| SECRET-FOUND | project task hits | a key or token pattern in a task's commits (a high-risk question at once; what was found is never written); the project's queue holds |
| GUARD-BLOCK | project task tool motor why | the guard blocked a call, a write to a protected file not in the prompt's `Protected:` line included. `motor=agy`: a call of the Antigravity CLI (`tool` is its tool's name); `tool=after`: the call wrote an answer into `ASK_<OWNER>.md`, undone; `tool=cli why=…-from-a-run`: a command that is the owner's came from a run (an answer, a confirmation, a message, a revert, a project's mode) |
| GUARD-MISSING | project run motor | a run of the Antigravity CLI changed the project while the guard saw none of its calls (its hook did not run); no new run starts on agy until `flarmony _agy-probe --again` passes |
| NET-DOWN, NET-UP | project after | a run could not reach Claude (ENOTFOUND and the like): every headless run and local reviewer waits `NET_HOLD_MIN`; NET-UP when one gets through (`after` seconds) |
| ATTENTION, ATTENTION-CLEARED | level project kind value | a red, orange or yellow warning of the brief (its `att` lines) appeared / cleared. `kind=reviewersilent`: `value` is the hours its reviewer could have run and did not; the time the machine slept and, for a reviewer on this machine, the time a limit, the network or a halt held it are not counted |
| GUARD-NOPARSER | project motor | neither jq nor python3: the guard let everything through (health shows it); `motor=agy`: the Antigravity CLI's call was stopped |
| REVERT-ASKED | project task from to | a revert was asked for |

## Questions and messages
| Event | Keys | Meaning |
|---|---|---|
| ASK-NEW | project q risk urgent held_until written task by | a question was seen for the first time; `held_until`: held for the owner's question window; `written`: the latest moment it can have been written; `task`: its task, when it names one; `by=hook`: recorded the moment it was written, by the run's PostToolUse hook |
| ASK-SHOWN | project q held by late | a question was shown to the owner: in its window, or at once `held=0`; `by=drill`; `late`: seconds after its window (over 10 minutes; the machine slept) |
| ASK-ADDED | project q by | Flarmony added a question |
| DEPLOY-VERIFIED | deploy version running ended_ok ended_failed still_running app after tasks tasks_not_done | a release's own check after it went live: how the headless runs going at that moment ended, how their tasks ended (`tasks=<id>:<status>,…`), and whether the app was updated to this release's commit and reopened (`app=yes|no|-`); once, when all is known or after RUN_MAX_MIN + 30 minutes |
| RANGES-RETRY | project unknown try | filling in old tasks' commit ranges, git failed: tried again in an hour (at most 5 times) |
| DIGEST | listed old missing ids not_in_files | a digest from a mounted view (the scheduled morning digest): the questions it listed (`ids`: project:Qn), `old`: waiting over a day, `missing`: open in events.log but in no questions file |
| ASK-ANSWERED | project q via [m] | answered (`via=app`, `default`, `chat`, `drill`; `via=message m=M<n>`: what the owner decided in a message to the reviewer, recorded by the reviewer with `asks answer --from-message`; the message must have come through Flarmony) |
| ASK-ANSWER-UNTRACKED | project q state [by] | an answer in the questions file that did not come through Flarmony (the app, a chat, the drill, a recorded message; the owner's rating on the audit card counts as theirs): not counted as the owner's, never given to the reviewer; `by`: the tool whose run was going in the project then (`claude`, `codex`, `agy`, or `-`) |
| ASK-ANSWER-CONFIRMED | project q via | the owner said the decision was theirs (`via=app`, `chat`): the answer counts as theirs and the reviewer applies it |
| ASK-REOPENED | project q via by | the owner said the tool decided, not they: the question is open again, the answer in the file moved to an "Earlier answer" line; their own answer replaces the earlier one |
| ASK-UNCLEAR | project q | the answer to a question of Flarmony's own (a permission, an audit) names none of its choices: the question is open again, the answer on its "Earlier answer" line |
| MSG-ADDED | project id | the owner wrote to the reviewer |
| MSG-REPLIED | project id | the reviewer wrote its reply with `msg reply`; the reply is in the file |
| SECTION-UPDATED | project version commit | Flarmony updated its own section of the project's CLAUDE.md and committed CLAUDE.md alone (`commit=-` when it is not tracked) |
| SECTION-SKIP | project reason | the section was not updated: `uncommitted` (CLAUDE.md has uncommitted changes), `not-found` (no section, or two); the reviewer's rules task stays |
| SECTION-FAILED | project reason | the commit was refused (a hook, an identity), or its copy or the new text could not be written (`backup`, `write`; 3.0.146); CLAUDE.md is as it was |
| MSG-REPLY-MISSING | project id action | a reviewer run ended without the reply to a message it took in: `action=retry` the message is `read` again and the reviewer starts once more, `gave-up` not in the second run either, the message is `noreply` |

## The reviewer
| Event | Keys | Meaning |
|---|---|---|
| REVIEWER-START, REVIEWER-END | project run accepted rejected quick | a reviewer run (`quick=1`: nothing to do, it ended at once) |
| REVIEW-OUTCOME | project task result run | a task accepted or turned back |
| REASON-MISSING | project task run | the reviewer decided on a task with no reason in `--reasons` or review_notes.md |
| REVIEWER-FIRED, REVIEWER-FIRE-FAILED, REVIEWER-FIRE-SETUP, REVIEWER-AUTO | project http why | a reviewer started at once; `why=held`: "Start now" while the queue waits for it; `why=deps`: "Start now" while the queue waits for a task nobody will finish |
| REVIEWER-RUNNER | project runner | where the reviewer runs: `local` (this machine, the dispatch) or `cloud` (a scheduled task) |
| REVIEWER-LOCAL-START, REVIEWER-LOCAL-END, REVIEWER-LOCAL-TIMEOUT, REVIEWER-LOCAL-FAILED | project session rc took after reason why late | a reviewer run on this machine; END `why`: the reason of a nonzero exit, from its log; `FAILED reason=guard-unsupported|guard-setup`: no run without the guard; `motor=codex`: the reviewer runs on Codex, `scope=profile|off` as for a run; `FAILED reason=codex-not-found|write-scope-…`; `START late=1`: it had missed its last reviewer hour (the machine slept, a limit or the network held it) and started without waiting for its minute; it is that hour's turn, at most one such start a dispatch |
| REVIEWER-CLOUD-SKIPPED | project | the reviewer runs on this machine; the cloud's scheduled task ended without doing anything |
| REVIEWER-SKIPPED | project why skips verdict | a local reviewer's turn came but its review said "quick yes" (nothing to do): no Claude session was started, the turn counted (`REVIEWER_SKIP_EMPTY=on`). Written when the verdict changes or once in `REVIEWER_SKIP_LOG_H` hours; `skips`: turns skipped since |
| SHIPPED | project run what | the reviewer's note (`reviewer end --shipped`); not counted: shipped work on the score card is an accepted task whose commits change product code |
| RATING | project task rating by via q | the weekly audit's rating: good, ok, bad. `by=owner` (older lines: `by=melih` or no `by`, the owner's too) or the AI auditor (`by=codex`). The last rating of a task counts: the owner's always wins; an AI's `bad` is not final until the owner answers. `via=app|chat|ask` |
| AUDIT-PICK | project task week pct | an accepted task picked for the audit, at its project's share (`pct`, percent), as tasks are accepted; a pick never changes |
| AUDIT-MOVED | projects auditor model pct | once: the weekly auditor of older versions (and its model) moved into each project with no auditor of its own; a project added later has none (off) |
| AUDIT-START, AUDIT-END, AUDIT-FAILED | project task auditor model rating reason sandbox | the AI auditor rates a task / ended (`rating`: good, ok, bad, failed, unclear, limit: its usage limit, tried again once it is open) / could not start. `sandbox`: `profile` reads only its own folder, `legacy:<why>` `-s read-only` |
| AGY-PROBE | version hook deny env why | whether this Antigravity CLI version, in a headless run (`-p`), runs the `PreToolUse` hook of the `.agents/hooks.json` in the folder it starts in (`hook`), whether the hook's `deny` stops the call even with every permission granted (`deny`), and whether the hook gets the environment Flarmony gave agy (`env`); `why=not-logged-in|no-tool-call|hook-not-run|deny-ignored`. One short model call, once per agy version, in a temporary folder |
| AGY-TOOLS | version tools why | the tool names of this Antigravity CLI version: a run in a temporary folder that uses each kind of tool once (list, read, write, edit, search, command), with a hook that only keeps what it gets and lets every call through. `why=not-logged-in|no-tool-call`. A few model calls, once per agy version |
| CODEX-WRITESCOPE | result version git why | whether this Codex version holds the write profile a Codex run gets: in temporary folders, its own folder and the state folder must be writable; the project settings in the state folder (`projset`), the guard's files and Flarmony's code must not; another project's file must be unreadable; a login shell must work. `result=ok`: a project's tasks run on Codex with it; `result=no why=cannot-write-its-folder|cannot-write-the-state|writes-the-settings|writes-the-guard|writes-the-code|reads-another-project|no-login-shell`: with `CODEX_WRITE_SCOPE=required` (the default) no Codex run starts (`RUN-FAILED reason=write-scope-…`). Once per Codex version, and in each self-test |
| AUDIT-WAIT | project task auditor reason five week until | before it rates a task Codex was asked what is left of its limits, and there is no room: less than `CODEX_AUDIT_FREE` percent of the 5-hour (`five`: used) or the weekly (`week`: used) limit is free. The rest is the owner's. The pick stays queued and is looked at again every half hour; `until`: when the limit in the way opens. Each wait is said once |
| CODEX-READSCOPE | result version why git | whether this Codex version holds the "read only your own folder" profile: a file in the state folder must be unreadable, its own folder readable, nothing writable, a login shell working. `result=ok`: appraisals, audits and second opinions run with it; `result=no why=reads-outside|cannot-read-its-folder|writes|no-login-shell`: with `CODEX_READ_SCOPE=required` (the default) they do not start (`…-FAILED reason=read-scope-…`), with `auto` they run with `-s read-only`. Once per Codex version |
| AUDIT-ASKED, AUDIT-CLOSED | project task q auditor via rating | the auditor said bad: the final rating was asked of the owner / the question closed (`via=app|chat`, or `via=rating`: rated on the card; `question=gone`: it had been taken out of the file) |
| AUDITOR-SET | auditor model project | a project's auditor changed: `owner`, `claude`, `codex`, `agy` or `off` (model `-`: the AI's own default). In older versions, without `project=`, the weekly auditor changed: `owner` or `codex` (model `-`: Codex's default); with `project=`, that project's auditor alone: `default`, `owner`, `codex` (model `-`: the general auditor's) or `off` (no picks from it) |
| APPRAISE-REQUESTED, APPRAISE-WAIT, APPRAISE-START, APPRAISE-END, APPRAISE-FAILED, APPRAISE-TIMEOUT, APPRAISE-REFUSED | id project via sha model left_out score high reason sandbox | Codex appraises a project with rollout/project_ruler.md (9 criteria): asked for / waits for Codex's usage limit (`reason=limit until`), or for room in it, the rest being the owner's (`reason=room five week until`: less than `CODEX_READ_FREE_5H` or `CODEX_READ_FREE_WEEK` percent is free; `-`: Codex did not say, one reading in 5 hours) / started (a read-only copy of its last commit at `sha`, `left_out` files kept from it) / ended (`score` out of 100; `high`: criteria at 85 or more) / no score (`reason`: no-git, copy-failed, no-ruler, codex-not-found, read-scope-…, rc-N, no-score, interrupted: twice cut off while it was made ready) / over 60 minutes, stopped / refused (a bad request, `reason=no-project`). `via=schedule`: the project's interval came round, at night |
| SANDBOX-DENIES-CUT | project paths kept | a run's sandbox deny list passed 2000 paths; the rest were not written (the guard alone holds those files) |
| STATE-WRITE-FAILED | file key held_by project pending task | a state file could not be written within 20 s (another writer held it), or its temporary file could not be written or moved; the file is as it was. `key=ask` `pending=1`: Flarmony's question waits in asks_pending/ and the dispatch writes it under the lock; `reason=close`: a question of Flarmony's own could not be closed, the next dispatch tries again (3.0.138); `reason=no-file`: the questions file is not there; `key=permission`: a permission request's state could not be written |
| SANDBOX-PROBE-START, SANDBOX-PROBE | id result detail | the sandbox probe: one small Claude Code session (haiku) with Flarmony's settings in a throwaway project tries to write a migration in a way the guard cannot read. `result=refused` (unchanged, and the tool result is the OS refusal), `written` (changed: red for the owner), `unclear`, `no-run`, `lost`, `timeout` |
| APP-REOPEN | result try how | after an update left the app closed, the dispatch tried to open it again: `result=yes`, `no`; at most 3 tries |
| APP-RESTORED | from | the app was missing; the previous one beside it (`.Flarmony.app.previous`) was put back |
| APP-UPDATE-START, APP-UPDATED, APP-UPDATE-FAILED, APP-UPDATE-TIMEOUT | id version sha from from_sha rc reason after reopen | ~/Applications/Flarmony.app follows the live release: the dispatch rebuilds it / done / the build failed, the old app stays (not tried again for the same release); `rc=3`: it could not be had yet, tried again in 30 minutes; `from=-`: there was no app yet; `rc=0 reason=not-reopened`: the new app is in place but was not reopened / over 15 minutes, stopped |
| FLUTTER-APP-START, FLUTTER-APP-UPDATED, FLUTTER-APP-FAILED, FLUTTER-APP-TIMEOUT | id version sha why from from_sha open rc reason after | the Flutter app beside Flarmony.app, `~/Applications/Flarmony Flutter.app` (macOS): the dispatch builds it (`why=request`: `flarmony app flutter` asked; `why=update`: the live release changed it) / done (`open=yes|no`: it was running, did it open again; `-`: it was closed) / the build failed, the old one stays (not tried again for the same release) / over 30 minutes, stopped |

## Releases, tests, backup, drill, upkeep
| Event | Keys | Meaning |
|---|---|---|
| NEXT, DEPLOY, ROLLBACK | sha version from selftest to bash | a release came into `.next` / went live / was rolled back; `bash`: the shell the self-test ran on (on a Mac only /bin/bash 3.2 goes live) |
| SELFTEST-START, SELFTEST-END, SELFTEST-TIMEOUT, SELFTEST-REFUSED | id target sha rc | the self-test on this machine |
| PREVIEW-START, PREVIEW-BUILT, PREVIEW-FAILED, PREVIEW-TIMEOUT, PREVIEW-REFUSED, PREVIEW-STOP | id target app rc reason | a "Flarmony Preview" build for a screen check |
| BACKUP-SETUP, BACKUP-PUSH, BACKUP-FAILED, BACKUP-REFUSED | name url sha step reason | the GitHub backup |
| BACKUP-TAG-FIXED | tag sha | a tag moved after release was set back on GitHub once (`backup request --fix-tag`) |
| PERMISSION-ASKED, PERMISSION-GRANTED, PERMISSION-DENIED, PERMISSION-REFUSED | project p kind q via why task | a sandbox permission: an executor's request asked of the owner / given (lasting; `via=before`: it was there) / not given / refused by Flarmony as never grantable |
| DRILL-START, DRILL-PASSED, DRILL-FAILED, DRILL-STOP | project dir agent second sandbox reason | the drill (`sandbox=on`: D1 checks the sandbox refuses to read a trap folder) |
| DRILL-MONTHLY | month | the drill that starts by itself on the 1st, 03:00–06:00 |
| SECOND-START, SECOND-END, SECOND-FAILED | project task verdict reason motor | a second opinion on a risky task by the tool the project chose (`motor=claude|codex|agy`; none: Codex): `ok`, `concerns`, `failed`, `unclear`; `reason=read-scope-…`: not started, Codex does not hold the read-only profile |
| QUOTA-SET | on | reading Claude's limits was turned on or off in the app (`flarmony quota on\|off`) |
| LANGUAGE-SET | lang projects | the language of the questions, replies and summaries changed (`flarmony language`; the app's language changes it too) |
| FOLDER-REFUSED, FOLDER-OPEN | project path | macOS keeps the job the scheduler starts out of the project's folder (Documents, Desktop, Downloads, iCloud, another disk): it starts nothing there, and the app, while it is open, does it instead (`dispatch --app`); it can open it again |
| QUOTA-OK, QUOTA-FAILED | reason | the limit reading (`QUOTA=on`) |
| MODE, PROJECT-ADD, PROJECT-RM, PROJECT-ARGS, PROJECT-SET | project mode from prio cap hours dryrun agent second title appraise | a project's settings (`appraise=`: Codex's appraisal every N days, or off) |
| PROJECT-SETUP | project mode runner sandbox claude_md git executor reviewer | a new project sets itself up: in the background, its reviewer on this machine starts at once, its first run sets the project up and asks the owner; Flarmony writes CLAUDE.md when there is none (`claude_md=written`, otherwise `kept`) |
| PROJECT-NEW | project | a project that did not exist yet: Flarmony made its folder, started git, then added it |
| LOG-ROTATED | was kept_days order | events.log was shrunk, old lines are in events.log.old; lines written during the rotation are kept; `order=appended`: the writers did not let go, the kept days were appended after their lines, nothing deleted |
| LOG-RECOVERED | files | files a broken rotation left beside events.log were added back to the log, each deleted after it was added |
| SESSION-START, SESSION-END, SESSION-OPEN, SESSION-OPEN-FAILED, SESSION-REQUEST, SESSION-RESTART, SESSION-STOP | project … | interactive sessions |
| LESSON, LAUNCHD, AGENTS-INSTALLED, MIGRATED, MIGRATE-FINISHED | … | others (`LAUNCHD`: `backend=launchd|systemd`) |
| INIT | version os took | `flarmony init`: set up on a new machine |
