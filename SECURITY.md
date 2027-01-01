# Security: threat model and known limits

Flarmony runs unattended AI coding agents (Claude Code, optionally Codex) on one person's machine, with that person's
own accounts. This document says what it protects, how, and where it does not. If you find a hole, open an issue
without the details and ask for a private channel.

## What is protected

1. **Production data** (databases, deployed apps): executors never touch it.
2. **The projects' separation**: an executor never touches another project's folder, container, emulator or process.
3. **Secrets** (the Claude login, trigger tokens, `.env` files, keys): never on a command line or in a mounted folder.
4. **The owner's AI usage limits and attention.**
5. **Flarmony itself** (its code, settings and state).

## Threats and what stops them

| Threat | What stops it | Where |
|---|---|---|
| An executor writes to production (`supabase db push`, a deploy) | The guard hook blocks the command before it runs; the rules are `rollout/guard_deny.txt` and a project's own `rollout/<p>/guard_deny.txt` | `lib/72-guard.sh` |
| An executor reads or changes another project's files | The guard blocks another project's paths in Read, Grep, Glob, Edit, Write and Bash; heavy steps go through one lock | guard, `lib/14-lock.sh` |
| An executor writes a secret file (`.env`, `*.key`…) | The guard blocks it by name: key and certificate extensions, the `.env` family, data files named secret/credential (source files with such names are code) | guard |
| An executor writes the owner's Claude settings or another project's memory | Under `~/.claude` only its own project's memory is writable | guard |
| An executor or a reviewer answers for the owner, rates, stops or reconfigures Flarmony | `asks answer`, `rate`, `halt`, `mode`, `pilot`, `project set`, `auditor set`, `appraise request` are refused from inside a run (`FL_P` is in every run's environment); an answer written into the questions file by other means is `ASK-ANSWER-UNTRACKED` and never reaches the reviewer | guard, the CLI |
| A key or token gets into a commit | Every task's commits are scanned with built-in patterns when it ends: a high-risk question at once and the project's queue stops until the owner answers; every `git push` is scanned before it runs; the night push scans what it would push | `lib/56-gates.sh`, guard, `lib/57-ci.sh` |
| An executor changes a protected file (a migration) | Before: the guard blocks the write unless the task's prompt names the file in its `Protected:` line (certain for Edit/Write, heuristic for Bash). After: every protected file changed in a commit is a high-risk question, never answered for the owner | guard, `protected_check` |
| An executor pushes, tags or deploys | With a CI record, `git push` is blocked; Flarmony pushes once a night (the last commit that passed the test gate, fast-forward only, scanned first). Tags, releases, workflow runs and deploy commands are blocked in every project | guard, `lib/57-ci.sh` |
| An executor turns CI off | `.github/workflows/*` is a protected file | guard, sandbox |
| A token leaks | Tokens live in the Keychain or in `0600` files and are given on stdin; tests check that no token is on a command line | `lib/42-quota.sh`, `lib/34-reviewer.sh` |
| A command is put into `policy.conf` | The file is read as data, never run; only known settings; `config check` shows errors | `bin/flarmony`, `lib/48-config.sh` |
| A mounted view (a cloud reviewer, a chat) starts something | A mounted view only reads and writes request files; start, lock and mode commands are refused | `bin/flarmony-mnt` |
| Untested code goes live | A release goes to `.next`, the self-test runs on the machine, and only a pass is fast-forwarded; every release is a tag, one command rolls back | `tools/` |
| The tests run the real agents (spending limits) | Recording stand-ins on PATH; a check that no real agent was called | `test/run_tests.sh` |
| The usage limit runs out | The pilot slows new work near the 5-hour and weekly windows; per-project shares | `lib/52-pilot.sh` |

## Known limits (honestly)

- **Write detection in Bash is heuristic.** The guard reads the command line: redirections, `tee`, `sed -i`, `cp`/`mv`
  targets, `dd of=`, `rm`, `git rm/mv/apply`, `patch`, another project's folder however it is written (`../beta`,
  `~/beta`, `$HOME/beta`, `cd ../beta && …`, `git -C ../beta`), searches over a folder holding another project, paths
  built from variables or from command output, `sh -c` / `bash -c` / `eval` bodies. A write from inside a script, or
  to a file name held in a variable, can still pass: the certain answer is the OS sandbox.
- **The OS sandbox is per project** (`flarmony project set <p> sandbox on`): Claude Code's own sandbox (Seatbelt on
  macOS) for that project's headless runs. Bash may write only the project folder, the temp folder and Flarmony's state
  folder, cannot read other projects, cannot write Flarmony's code or settings. No unsandboxed fallback
  (`allowUnsandboxedCommands: false`, `failIfUnavailable: true`). Network: localhost and the domains given with
  `project set <p> net`. Protected files of a sandboxed project are in its `denyWrite` too. The drill tests this live.
- **Commands outside the sandbox** (`project set <p> nosandbox "git push *"`) run with full access; the guard still
  reads them. Keep such patterns narrow. Since 3.0.97 the guard decides this by the command itself, as Claude Code does:
  a line of a script it runs does not take the script out of the sandbox.
- **Shared ports** (`project set <p> shared-ports 4444`, 3.0.97): a port another project lists that this project's own
  tools use too (chromedriver's default 4444): the guard lets this project name it, so that port no longer keeps the
  two projects apart. The owner's setting; a run cannot change it.
- **Sandbox permissions.** A run may ask for one (`PERMISSIONS.md`); Flarmony refuses those never to be granted and
  asks the owner about the rest; only the owner's answer from the app or a chat grants it, and a grant lasts. A wrong
  "yes" leaves a folder, address or command open for that project.
- **File tools are not sandboxed.** Read, Grep, Glob, Edit and Write are checked by the guard alone; symbolic links are
  followed to where they point; hard links are not told apart.
- **Another project's processes.** The guard blocks another project's container and device names, its port range,
  docker/compose commands naming it, `pkill`/`pgrep` with its name, and commands that stop everyone's (`docker stop
  $(docker ps -q)`, `prune`, `killall`, `kill -1`). A generic `pkill -f flutter` may still reach another project's
  process; the sandbox does not separate processes.
- **Secret scanning uses built-in patterns** (keys, tokens, service-role JWTs, URLs with passwords). A secret that fits
  no pattern (a plain password line) passes; the after-commit checks stay a second line.
- **The guard covers only the headless Claude Code runs Flarmony starts.** Your own sessions are not guarded. Codex as
  an executor or a reviewer has no guard: it is never chosen for a project by default, the app asks before it is, and
  doctor says so for each project on it.
- **The Antigravity CLI (agy) as an executor carries the guard in its own hook.** Its run starts in a folder of
  Flarmony's (`$STATE/guard/agy/<project>/.agents/hooks.json`) with the project added (`--add-dir`). agy lets a call
  through when its hook fails or times out; the hook script turns every failure of the guard into a deny, but a timeout
  (60 s) still lets the call through. A tool that changes files without a path the guard can read, and a tool that
  starts another agent, are denied. agy's edits cannot be read ahead, so an answer written into `ASK_<OWNER>.md` is
  undone right after the call (a moment's window). A new agy version is probed before its first run; a run that changed
  the project while the guard saw no call stops further agy runs (`GUARD-MISSING`). agy has no counterpart of Claude
  Code's OS sandbox: a project with `sandbox on` does not run on agy.
- **No run starts without the guard** (`GUARD=on`): when claude takes no `--settings` or the guard's settings cannot be
  written, the run is not started.
- **`--permission-mode auto`.** Executors do not wait for approvals; Claude Code's own classifier and the guard bound
  them. Neither is perfect.
- **The limit reading uses an undocumented endpoint** (`QUOTA=on`, off by default) with Claude Code's own login. If it
  fails, the pilot falls back to a local estimate and nothing stops.
- **The same tool may do and grade the work.** Each project chooses its auditor and second opinion; choosing another
  tool than the one that does the tasks gives an outside look (the app warns when they are the same). Objective gates
  (tests) stay; the owner's rating always wins.
- **The Mac app comes as a binary from the GitHub Release** (`install.sh --app`, and the
  dispatch's update): built on the maintainer's Mac from the tag's commit, checked against the SHA-256 beside it and against the
  release and commit it must carry. Both files come from the same Release, so the check guards against a broken
  download, not against someone who can change the Release. It is signed ad hoc, not with an Apple developer ID, and
  not notarized; fetched with curl it carries no quarantine mark, so Gatekeeper does not look at it. Build it yourself
  with `desktop/build-macos.sh --install ~/Applications --as main --build` (Flutter, Xcode, CocoaPods) if you would
  rather, with `APP_UPDATE=off` so that the next update does not put the Release's in its place.

## What Codex reads

- **The audit** and **second opinions** (where the project chose Codex): Codex reads only a temporary folder (the task's prompt, report and
  diff; for a second opinion its project), with its permission profile that forbids reading from the root
  (`CODEX_READ_SCOPE=required`, the default: when this Codex version does not hold the profile, they do not start).
- **A project's tasks**, when you let Codex run them (`project set <p> executor codex`): Codex
  has no guard before a step, so its permission profile is the limit. It writes its project and Flarmony's state
  folder (and the temp folders), but not the project settings or the guard's files in it, nor Flarmony's code; in the
  project's `.git` it may commit, but not change git's config or hooks; it cannot read the other projects; no approval is asked for anything outside the profile. `CODEX_WRITE_SCOPE=required` (the default): when
  this Codex version does not hold the profile (`CODEX-WRITESCOPE`), no Codex run starts.
- **A project's appraisal** (`appraise request --project <p>`, the app's "Appraise" button, or an interval at night):
  **the project's code goes to Codex (OpenAI)**. Left out of the copy: files whose names say they may hold secrets
  (`.env*` but not `.env.example`, key and certificate files, `google-services.json`, `key.properties`, non-code files
  named secret/credential/password), data (csv, db, sqlite, xlsx, `.sql` over 256 KB, anything not code under dump,
  backup, export or prod folders), generated folders, files over 1 MB, links and submodules. This is a rule on names:
  a source file holding a secret under an ordinary name goes along. The copy is made with `git archive`; the project's
  git filters (git-lfs and the like) are switched off, nothing is fetched or run, no link stays. The project's files
  and git index are not changed. The evidence file holds counts, task ids, event names and the last 60 lines of the
  project's decisions file.

## If you find something

`flarmony doctor` and `flarmony health` show the state; look for `GUARD-BLOCK`, `PROTECTED`, `SECRET-FOUND`,
`QUEUE-HELD reason=secret`, `ATTENTION` and `SELFTEST-*` in `events.log`. A fix always comes as a new release
(`.next` → self-test → promote).
