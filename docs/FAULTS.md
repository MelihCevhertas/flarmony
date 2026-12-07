# Fault scenarios

The faults a real machine has had, what Flarmony does in each, and the test that shows it. The "Test" column is the
title of a `check`/`ok` in `test/run_tests.sh`; a part of the tests (`3.0.3: the fault list`) checks that every title
here is still there, so a removed or renamed test turns this list red. No release goes live before these tests pass
on the machine itself (on a Mac, with `/bin/bash` 3.2).

| # | Fault | What Flarmony does | Test |
|---|---|---|---|
| F1 | The machine restarted in the middle of a run (neither claude nor its wrapper is left) | `RUN-LOST`; the task closes as unfinished, the queue waits for the reviewer | a lost run: RUN-LOST |
| F2 | The machine slept | The gap is logged as `SLEPT` and is not counted in the run's time; on waking the run is not over its time | a 3-hour gap: SLEPT |
| F3 | The clock was set back | A file from the future counts as 0 seconds old; nothing gets a negative age | the clock set back: age 0, not negative |
| F4 | A write stopped halfway (disk full, no permission) | The old file stays; no temporary files pile up | a failed write keeps the old file |
| F5 | Garbage in the state files | brief, status, dispatch and stats answer without crashing | garbage in state files: brief still answers |
| F6 | Many writers at once (the dispatch, the app, reviewers, executors) | Every event line stays whole | 20 writers at once: 20 whole lines |
| F7 | events.log grew large | The last 30 days stay, older lines move to events.log.old (`LOG-ROTATED`). Lines written during the rotation are kept; the lock of a dead rotation older than 10 minutes is taken over and its lines stay in events.log.old | rotation: LOG-ROTATED |
| F8 | Two executors tried to take over the same stale lock at once | Only one takes it | never both take the stale lock (both=$both) |
| F9 | Runs fail at once, one after another (login, broken settings) | At the third, `RUN-BACKOFF`; the dispatch stops restarting it and the owner sees a red warning | three runs failing at once → RUN-BACKOFF |
| F10 | Claude's limit was reached | Every headless run waits until the reset (`USAGE-LIMIT`), then goes on by itself | … USAGE-LIMIT logged with the reset |
| F11 | The limit service fails (HTTP 500/429) | The last numbers stay; an estimate from the machine's own sessions (`quota.est`); the pilot does not stop for lack of data | the reading 40 min old: an estimate from this Mac's sessions |
| F12 | The tests failed after a task | `GATE-FAIL`, the queue waits for the reviewer (`QUEUE-HELD`), the fix comes first | … the queue is held for the reviewer |
| F13 | Something like a key or token in a task's commit | `SECRET-FOUND`; the project's queue stops until the owner answers | … the queue stops at once (3.0.3) |
| F14 | A new release failed the tests on the machine | It does not go live (`promote` refuses); the live release runs on unchanged | promote: refused when the self-test failed |
| F15 | A release that went live turned out bad | One command goes back to the previous tag (`ROLLBACK`) | rollback to v1 while the Mac's own files differ (3.0.5) |
| F16 | No internet or DNS (once: one project started 33 runs in 2 hours, each failing after 3 minutes) | The first failing run writes `NET-DOWN`; every headless run and local reviewer waits `NET_HOLD_MIN` (10 min), then one run tries; `NET-UP` when it gets through. Not counted as the project's failure | a run that cannot reach Claude: NET-DOWN |
| F17 | Two processes wrote the same state file in the same second (once: the dispatch's tick and a test gate; the gate's "passed" was lost, a false GATE-TIMEOUT followed) | `kv_set` takes a lock folder beside the file (mkdir): one writer at a time. A dead writer's lock is taken at once; one with no process id after 10 s; one whose id now belongs to another process after 1 min. A live writer's lock is never taken: after 20 s the write is not made, the file stays as it was and `STATE-WRITE-FAILED` is logged. Answers and questions (`file_lock`) use the same rule | two writers at once: no write lost |
| F18 | An app update left the app closed | The update reopens the app that was open and checks it; if it does not open, the update counts as failed (`APP-UPDATE-FAILED reason=not-reopened`, doctor warns) and the dispatch tries to open it at most 3 times, each try logged (`APP-REOPEN`) | in place but not running again: APP-UPDATE-FAILED reason=not-reopened (3.0.54) |

Ten named scenarios and what covers them: sleep and wake F2; disk full F4; claude crashing F1, F9; no network F16;
the limit reached F10; the clock set back F3; a stale lock F8; the dispatch dying mid-write F4 (every state file is
written to a temporary file and moved into place); a broken state file F5; concurrent writes from a mounted view F6;
two writers of one state file F17.
