# Flarmony

[![tests](https://github.com/letsworktr/flarmony/actions/workflows/tests.yml/badge.svg)](https://github.com/letsworktr/flarmony/actions/workflows/tests.yml)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**Runs your AI coding agents on all your projects at once. Free and open source.**

![Flarmony in 40 seconds, with sample data: it runs several projects at the same time; plans the work, then does it task by task; tests every task and sends failures back; stops a risky step before it runs; asks you when a decision is needed; shows everything on one screen.](docs/flarmony.webp)

Flarmony runs Claude Code (and, if you choose, Codex or the Antigravity CLI) on all of your projects at once,
unattended, on your own machine. For each project an AI **reviewer** plans the work and writes the task prompts, an
**executor** carries out one task at a time, and Flarmony keeps the loop in check: it runs your tests after every task,
keeps the projects out of each other's way, stops a step that would touch production, your secrets or another project
before it runs, and turns every decision that is yours into a question.

You don't approve tool calls. You answer questions.

### The morning digest (an example)

```
Flarmony digest — last 12 hours (07.12 08:41 Berlin)
Tasks done: 14 (shop-app 6, api 5, game 3)
Left unfinished: 1 (api A212)
CI (night): shop-app passed, api passed
Questions waiting for you: 3
- game Q88: Should the level editor save to JSON files or to the asset database? (2 days waiting)
- api Q209: Drop the v1 endpoints in this release, or keep them one more?
- shop-app Q141: The checkout test needs payment test keys. Add placeholders to .env.example?
```

Answer in the app: choose an option, add a line if you like, press Send. The reviewer picks it up on its next turn.

### What a bare agent doesn't do

- **A guard before every tool call.** A Claude Code hook stops, before they run: writes to protected files such as
  migrations (unless the task names them), another project's folder, production and deploy commands, secret files and
  Flarmony's own controls. An OS sandbox per project if you want one. (Codex has no such hook: it runs inside its own
  sandbox; SECURITY.md says what that means.)
- **Tests decide, not the agent.** Your test gate runs after every task; a task that fails it is not done.
- **Many projects, one machine.** Builds, emulators and test runs of different projects take turns on one lock.
- **Inside your subscription.** Flarmony slows new work as Claude's 5-hour and weekly windows fill up.
- **Nothing ships by itself.** Executors never push, tag or deploy. With CI set up, Flarmony pushes the last tested
  commit once a night and turns a red run into a fix task. Deploys come only from your own tags.
- **No daemon, no database, no server of its own.** bash 3.2 and a timer every two minutes; all state is plain files
  you can read.
- **Your choice of agent, per project and role.** Claude Code, Codex or the Antigravity CLI for the tasks, the
  reviewer, second opinions on risky tasks and the audit, which rates a share of the accepted tasks.
- **Tested.** About 3,000 tests, run in CI on macOS (its own bash 3.2), Ubuntu 24.04 and 26.04; every release runs
  them again on your machine before it goes live.

### Quick start

```sh
curl -fsSL https://raw.githubusercontent.com/letsworktr/flarmony/main/install.sh -o /tmp/flarmony-install.sh && bash /tmp/flarmony-install.sh --app
flarmony project add myapp --path ~/code/myapp
```

The project's reviewer reads the code, writes its backlog and asks you what it needs. If `flarmony` is not found, the
installer's last lines say how to put `~/.local/bin` on your PATH. Details below.

### Where it runs

It was built by one developer for his own projects and runs his work every day. It is published as it is:
opinionated, macOS first, with honest limits (SECURITY.md).

- **macOS 13+**: supported (the core, the app, the installer). The app (`desktop/`, Flutter) is the same on every
  system; on macOS it is Flarmony.app, from the GitHub Release or built on the Mac.
- **Linux**: experimental: the core and its tests run (systemd user timer); the desktop app (`desktop/`, Flutter) has
  not been run on a real Linux desktop yet.
- **Windows**: experimental: the core runs in WSL 2 (a Windows scheduled task starts it). A setup (`windows/`,
  `Flarmony-Setup.exe`) installs WSL 2, Ubuntu, the AI tools, Flarmony and the desktop app (`desktop/`, Flutter); it has
  installed them on Windows 10. The app has had the Mac app's screens since 3.0.119; CI builds them for Windows, and
  they have not been tried on a real Windows yet.

## How it works

```
 you ──answers──▶ questions file ◀──asks── reviewer (AI, hourly or when work waits)
                                             │ writes prompts
                                             ▼
                                   queue/ ──▶ executor (headless Claude Code, one task at a time per project)
                                             │ commits + report
                                             ▼
                   test gate ── guard (before every tool call) ── secret and protected-file checks
                                             │
                                             ▼
                               reviewer accepts or turns back ──▶ next prompt
```

- **No daemon**: launchd runs `flarmony dispatch` every two minutes; all state is plain files in `~/.flarmony-state`
  (ARCHITECTURE.md).
- **The guard**: a Claude Code PreToolUse hook (the same rules in the Antigravity CLI's hook); the OS sandbox is
  `flarmony project set <p> sandbox on`.
- **The app**: what each project is doing, its questions, its tasks with their diffs and reasons, the audit,
  settings. In English or Turkish (`ASK_LANG`).

## Requirements

- macOS 13 or later, `git`, `/bin/bash` (the system's 3.2 is what it is written for)
- [Claude Code](https://docs.claude.com/en/docs/claude-code), logged in once (`claude`): the executor and the
  reviewer, unless you let Codex do either (`flarmony motors` shows which tool does what)
- Apple's Command Line Tools: git comes with them; when they are missing, install.sh opens Apple's window for them, waits
  and goes on. Xcode and Flutter are not needed
- Linux and WSL 2: `git`, `curl`, and for Claude Code's sandbox `bubblewrap` and `socat`
  (`sudo apt install git curl bubblewrap socat`); on Linux a systemd user session (on a server: `loginctl enable-linger`)
- Optional: GitHub CLI `gh` (CI and backups); Codex (the ChatGPT app's `codex`, or the Codex CLI) or the Antigravity
  CLI for any role a project gives it (tasks, reviewer, second opinions, the audit), Codex for project appraisals

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/letsworktr/flarmony/main/install.sh -o /tmp/flarmony-install.sh && bash /tmp/flarmony-install.sh --app
```

or, to read it first:

```sh
git clone https://github.com/letsworktr/flarmony.git ~/flarmony
bash ~/flarmony/install.sh --app
```

`install.sh` clones the repository into `~/flarmony` and runs `flarmony init`: the state folder, the Claude Code check
(installed and logged in), the dispatch job (and that it runs), the `flarmony` command in `~/.local/bin`,
`doctor`, and with `--app` the app (macOS only): `Flarmony-macos.zip` from the release's GitHub Release, built on
the maintainer's Mac from the same commit, checked against its SHA-256, put into `~/Applications` and opened. It is not signed by an
Apple developer ID; downloaded with curl it carries no quarantine mark, so it opens without Gatekeeper's question. It is
the same on every Mac, with Flutter or without; if it cannot be downloaded just then, the dispatch job brings it later
and opens it. To build it yourself: `bash ~/flarmony/desktop/build-macos.sh --install ~/Applications --as main --build`
(Flutter, Xcode, CocoaPods). Running install.sh again
updates Flarmony and changes nothing that is already right. Its last part, "left to do", says what still keeps the loop from running, with
the command for each (for example the line that puts `~/.local/bin` on your PATH). Flarmony installs no Claude Code
subagents or skills of its own into `~/.claude`: your executors use the ones you keep there.

### Windows (WSL 2, experimental)

**The setup:** [`Flarmony-Setup.exe`](https://github.com/letsworktr/flarmony/releases/latest/download/Flarmony-Setup.exe),
built by CI for each release and put on its GitHub Release with its SHA-256 (no GitHub login to download). It is not
signed: SmartScreen may warn ("More info" → "Run anyway"). Running a newer one later updates Flarmony and the app, and
keeps your logins and projects; the app's Settings say when it is older than Flarmony. It asks your
name and Claude Code, Codex or both, then installs WSL 2 (one administrator prompt, and a restart
if Windows asks for one), Ubuntu, the tools and their logins (in its own window), Flarmony and the app. A GitHub login
is optional. When Windows' component store is broken and WSL cannot be turned on, it offers Windows' own in-place
repair. Its log is `%LOCALAPPDATA%\Flarmony\setup-log.txt`. To build it: `bash windows/build.sh --app <the folder of
flutter build windows>` (NSIS's `makensis`).

**By hand:** in PowerShell: `wsl --install` (Ubuntu), restart, open Ubuntu. Then, inside Ubuntu:

```sh
sudo apt update && sudo apt install -y git curl bubblewrap socat
curl -fsSL https://claude.ai/install.sh | bash      # Claude Code, then log in once: claude
curl -fsSL https://raw.githubusercontent.com/letsworktr/flarmony/main/install.sh -o /tmp/flarmony-install.sh && bash /tmp/flarmony-install.sh
```

Keep Flarmony and your projects on WSL's own disk (`~/…`), not under `/mnt/c`. The dispatch job is a Windows scheduled
task ("Flarmony dispatch (Ubuntu)") that starts WSL every two minutes with no window, because WSL stops a distribution
that has no session open even when systemd runs in it; Windows is kept awake while a task runs. WSL 1 has no sandbox for
Claude Code: `wsl --set-version Ubuntu 2`.

## Your first project

```sh
flarmony project add myapp --path ~/code/myapp
```

The project sets itself up: its reviewer starts on this Mac, reads the project, writes its handoff and backlog, and
asks you what it needs in the app. Answer there (choose an option, add to it, press Send). From then on it works on its
own and asks whenever something is yours to decide. `flarmony help` lists the options of `project add` (ports,
emulator, priority).

Rather talk it through? `flarmony project prompt myapp` (or "Copy the text" in the app) prints a prompt for a chat of Claude
Code or Codex on this machine: it goes through the questions with you and records your answers. `flarmony project prompt`
alone starts a new project that way.

Everything is committed on your machine only. Nothing is pushed, and GitHub is not brought up, unless the project has a GitHub
remote or you ask for it.

On a Mac, keep projects out of Documents, Desktop, Downloads and iCloud Drive: macOS keeps background jobs out of those
folders. A project there works while the app is open (the app starts its work) and waits while it is closed.

Useful next steps:

- `flarmony project gate myapp --set "flutter test"`: the test gate run after every task
- `flarmony project set myapp sandbox on`: the OS sandbox for its runs
- `flarmony project ci myapp --set you/myapp`: CI — the night push and reading the GitHub Actions run
- `flarmony doctor`: everything Flarmony depends on, checked

## Settings

Your settings live in `~/flarmony/policy.conf` (not tracked by git; start from `policy.conf.example`). It is read as
data, never run. A few:

| Setting | Default | |
|---|---|---|
| `OWNER_NAME` | `Owner` | who the questions are for; the questions file is `ASK_<NAME>.md` |
| `ASK_LANG` | `English` | the language of the questions, the replies and the digest (`English`, `Turkish`). The language picked in the app sets it too (`flarmony language`), and a new install on a Turkish machine starts in Turkish |
| `TZ_OFFSET_SEC`, `TZ_LABEL` | the machine's | the time zone of the windows and the night |
| `ASK_WINDOWS` | `9 18` | the hours questions reach you (high-risk ones at once) |
| `NIGHT_FROM`, `NIGHT_TO` | `1`, `8` | the night: CI pushes, scheduled appraisals |
| `QUOTA` | `off` | reads Claude's 5-hour and weekly usage from an **undocumented** endpoint with Claude Code's own login; the pilot then follows it. Off: a local estimate. The app's "Show the limits" turns it on (`flarmony quota on`) |
| `REVIEWER_SKIP_EMPTY` | `on` | a reviewer turn with nothing to do starts no Claude session |
| `AUDIT_PCT` | `5` | the share of a project's accepted tasks its auditor rates, unless the project sets its own |
| `CODEX_READ_FREE_5H`, `CODEX_READ_FREE_WEEK` | `70`, `50` | Codex appraises a project only while this much of its 5-hour and weekly limits is free, percent; the rest stays yours |
| `CODEX_AUDIT_FREE` | `20` | Codex rates a task only while this much of both its limits is free |
| `CODEX_LIMIT_SEC` | `900` | how often Codex is asked what is left of its limits (it uses nothing up), for the app's limit card and the pilot, where Codex works here; `0`: never |

`flarmony config check` validates the file. Projects are in `projects.conf` (also untracked), written by
`flarmony project add`; a project's priority (1 first, 2 normal, 3 last) is set on the app's settings page, or with
`flarmony project set <project> prio 2`; the name the app shows for it with
`flarmony project set <project> title "My App"`.

## Which AI tool does what

Each project chooses, on its Settings tab (or with `flarmony project set <p> …`), which AI tool found on the machine
does each of its roles. The Settings page lists the tools found, their logins and what each does now.

| Role | Claude Code | Codex | Antigravity CLI |
|---|---|---|---|
| Tasks (`executor`) | yes, with Flarmony's guard | yes, without it (its sandbox only) | yes, with Flarmony's guard in its hook |
| Reviewer (`reviewer`, on this machine) | yes | yes, without the guard | no |
| Second opinion on risky tasks (`second`) | yes, no tool | yes, read-only | yes, no tool |
| Audit (`auditor`) | yes, no tool | yes, read-only | yes, no tool, its own model |
| A project's appraisal | no | yes | no |

- **The audit**: a share of each project's accepted tasks (`flarmony project set <p> audit 1|2|5|10|20|50|100`,
  percent; `AUDIT_PCT`, 5, by default) is picked as they are accepted and rated good, ok or bad by that project's
  auditor: you, or an AI (`flarmony project set <p> auditor owner|claude|codex|agy|off`). Your rating always wins; an
  AI's bad becomes a question for you. A new project has no auditor until you choose one.
- **Second opinions** on risky tasks (protected files, top priority, no model line): `flarmony project set <p> second
  off|claude|codex|agy`. Codex reads the project read-only; Claude Code and the Antigravity CLI get the task's prompt,
  commits and diff in their prompt and can use no tool.
- **A project's appraisal** (Codex): a score out of 100 on nine criteria (task success, work that came back, test gate,
  test depth, CI, security, code health, documents, output quality; `rollout/project_ruler.md`), from the project's
  Settings tab ("Appraise", or every 7, 14 or 30 days at night). **This sends the project's code to Codex (OpenAI).**
  Files that may hold secrets or data, generated folders and files over 1 MB are left out (SECURITY.md).

Codex has no guard that stops a step before it runs. Choosing it for a project's tasks or reviewer is your consent for
that project: the app asks before it sets it, and doctor says so. Do not choose it where the project's folder holds
production data.

Under its permission profile, a Codex run writes its project and Flarmony's state folder. It only reads the project
settings and Flarmony's code, and it cannot read your other projects. Flarmony checks once that your Codex version
holds the profile; if it does not, no Codex run starts.

## Antigravity CLI (optional)

With the Antigravity CLI (`agy`) installed and signed in, it can run a project's tasks:
`flarmony project set <p> executor agy`. Its runs carry Flarmony's guard in agy's own hook, without touching your
`~/.gemini` settings or the project's `.agents/` folder. Before the first run on a new agy version, Flarmony makes one
short test run to check that the hook runs and stops a call (`flarmony _agy-probe`); until it passes, no task starts on
agy. A project in Claude Code's sandbox (`project set <p> sandbox on`) does not run on agy.

As an auditor or a second opinion, agy runs in an empty temporary folder whose hook denies every call: it gets the
input in its prompt and can use no tool. It runs on its own default model.

### Codex alone

Flarmony installs without Claude Code. With Codex installed and logged in (`codex login`), `flarmony init` sets up
the dispatch job and lists what is left. When it finds Codex and no Claude Code, and there is no `policy.conf` yet, it
writes one with these two lines; elsewhere, to have new projects run on Codex alone, put them in `policy.conf`:

```
EXECUTOR_DEFAULT=codex
REVIEWER_DEFAULT=codex
```

A project you add then sets itself up on Codex, with its reviewer on this machine. For a project you already have:
`flarmony reviewer runner <p> local`, `flarmony project set <p> executor codex`, `flarmony project set <p> reviewer
codex`. Each run is kept to the project by Codex's permission profile, not by a guard before each step: read
SECURITY.md first. If you installed Codex with npm, run `flarmony init` (or `flarmony scheduler install`) from a
terminal where `codex` works, so the dispatch job finds `node`.

## Updating

```sh
~/flarmony/tools/update.sh            # the newest release tag from GitHub, staged in .next and self-tested
~/flarmony/tools/promote.sh <id>      # the id update.sh printed, once its self-test passed: the release goes live
~/flarmony/tools/rollback.sh v<x.y.z> # back to an earlier release
```

A release goes live only after its self-test (the whole test suite, on your machine's own bash) has passed. The app
follows the live release by itself.

The quick way: run the install command again (on Windows, the newest `Flarmony-Setup.exe`). It brings `~/flarmony` to
the newest release as a fast-forward, without the self-test (the release was tested before it was published), and
leaves a tree with changes of its own as it is.

## Everyday commands

| Command | |
|---|---|
| `flarmony status` | every project in one screen |
| `flarmony asks` / `flarmony asks answer <p> <Qn> "<text>"` | open questions / an answer from the terminal |
| `flarmony digest` | the morning digest: plain text, short, for you to send wherever you read it |
| `flarmony score --days 30` | the score card: tasks done, accepted, came back, shipped |
| `flarmony totals` | the time Flarmony has worked on each project in all, and the tokens spent |
| `flarmony halt` / `flarmony resume` | stop everything / go on |
| `flarmony mode <p> headless\|off` | a project's mode |
| `flarmony queue <p>` / `flarmony queue move <p> <task> <pos>` | its queue |
| `flarmony diff <p> <task>` | what a task changed |
| `flarmony doctor`, `flarmony health` | checks |
| `flarmony motors` | the AI tools here (found, logged in, a guard or not) and each project's executor, reviewer, auditor |
| `flarmony help` | everything |

Answering away from the machine: Flarmony has no phone app and sends nothing by itself. The digest is text you can
have sent by your own scheduler; an answer given in a chat that can run commands on this machine is recorded with
`flarmony asks answer --from-chat <project> <Qn> "<text>"` (the app shows it as answered from the chat).

## Files

| | |
|---|---|
| `bin/flarmony`, `lib/` | the scheduler (bash 3.2) |
| `bin/flarmony-mnt` | the same for a mounted view (a cloud reviewer, a chat) |
| `macapp/` | the earlier Mac app (SwiftUI, `macapp/build.sh`; `MAC_APP=swift`), until it is retired |
| `rollout/` | the reviewer's prompts, the guard's rules, the project ruler; `rollout/<project>/` is generated |
| `desktop/` | the app for macOS, Windows and Linux (Flutter; see desktop/README.md) |
| `windows/` | the Windows setup (NSIS, PowerShell and the scripts it runs in WSL; `windows/build.sh`) |
| `skills/` | the reviewer-executor skill (a description of the loop for a reviewer chat) |
| `tools/` | releases: update, next, promote, rollback; the maintainer's lint, checks and coverage |
| `test/` | the test suite (`bash test/run_tests.sh`, about 20 minutes) and the self-test |
| `~/.flarmony-state/` | the state (`events.log`, see EVENTS.md) |
| `<project>/.flarmony-reports/` | per project: reports, backlog, questions, decisions, queue |

## Documents

ARCHITECTURE.md (the decisions it rests on), SECURITY.md (threat model and known limits), EVENTS.md (the event log),
docs/FAULTS.md (fault scenarios and their tests), CHANGELOG.md.

## License

MIT (LICENSE).
