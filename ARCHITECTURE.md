# Architecture

Flarmony is a scheduler for unattended AI coding agents on one machine: per project, an AI **reviewer** writes task
prompts and accepts or turns back finished tasks; an **executor** (headless Claude Code) runs one task at a time;
Flarmony starts them, holds what must wait, checks the work, and brings every decision that is the owner's to the
owner as a question. A SwiftUI menu-bar app shows it all. These are the decisions it rests on.

## 1. State in plain files
Everything is read by different readers: bash on the machine, the app, reviewers in a mounted view, the owner. So the
state is plain text under `~/.flarmony-state`: `key=value` files, `|`-separated records and one append-only
`events.log` (`<iso> t=<epoch> EVENT key=value…`, see EVENTS.md). Writes go through a temporary file and `mv`; locks
are `mkdir` folders. Everything can be read with `cat`, `grep` and `awk`. Rejected: SQLite (locking from a mounted
view, an extra dependency for the app), JSON (no reliable parsing in bash 3.2 without jq).

## 2. No daemon
A launchd job (a systemd user timer on Linux; in WSL 2 a Windows scheduled task, since WSL stops a distribution with no session) runs `flarmony dispatch` every `DISPATCH_SEC` (120 s) and exits. Long
work (headless runs, test gates, self-tests, Codex jobs) starts in the background with `nohup` and writes its state to
files; the next dispatch reads them. Nothing lives in memory: a crashed dispatch is rebuilt from the files. The worst
reaction time is two minutes; nothing runs while the machine sleeps, and the first dispatch after waking catches up.

## 3. macOS bash 3.2 and BSD tools
The code runs on `/bin/bash` 3.2.57 without Homebrew: no associative arrays, no `mapfile`, no `${x,,}`; GNU and BSD
forms of `date` and `stat` side by side. Every release's tests run on the machine's own `/bin/bash` before it goes
live; on Linux, bash 5 and shellcheck check it too.

## 4. Modules
`bin/flarmony` holds the header, version, paths, default settings, the `policy.conf` reader, the loader and the command
dispatch. The functions are in `lib/NN-name.sh`, loaded in name order (a later function of the same name replaces an
earlier one). No file passes 700 lines; modules only define functions.

## 5. The guard: protected files before, commits after
Headless runs start with `claude --settings <Flarmony's own settings file>`, whose PreToolUse hook (`lib/72-guard.sh`)
blocks before they run: writes to protected files not named in the task's prompt, another project's paths, production
and deploy commands, secret files, Flarmony's own controls. Every block is a `GUARD-BLOCK` event. After the task, its
commits are checked again (protected files, secrets) as a second line. The projects' own `.claude/settings.json` and
the owner's `~/.claude` are not touched. With the OS sandbox on for a project, its Bash commands are confined by the
operating system as well (SECURITY.md).

## 6. Motors (agent adapters)
A motor is the AI command-line tool that does one role of a project's work: its executor, its reviewer, its auditor.
`lib/77-motors.sh` holds each motor's adapter:
- its command;
- its login (`claude auth status`, `codex login status`);
- whether a guard stops a step before it runs;
- the roles it can take.

`flarmony motors` shows them all, with what each does now. Each project chooses the motor of each role: its executor
(`claude`, the default, `codex` or `agy`; `project set <p> executor`), its reviewer when it runs on the machine
(`claude` or `codex`), its second opinion (`off`, `claude`, `codex` or `agy`) and its auditor (the owner, `claude`,
`codex`, `agy` or `off`). There is no machine-wide switch: choosing Codex, which has no guard, for a project's tasks or
reviewer is the owner's consent for that project, and the app asks before it sets it. Codex runs only under its write
profile: its project and the state folder are writable; the project settings, the guard's files and Flarmony's code
are read-only; the other projects are unreadable. A Codex version is probed once before its first run. Claude Code and
agy as an auditor or a second opinion get their input in the prompt and have no tool at all.
Every motor a role needs on the machine must be found and logged in; doctor, health and `init` say which one is not.

Codex also does read-only jobs: second opinions on risky tasks, the audit, and a project's appraisal on request. Each runs through an adapter in the background, read-only, in a temporary folder.

The Antigravity CLI (`agy`, `lib/79-agy.sh`) can be a project's executor (`project set <p> executor agy`). It carries
Flarmony's guard in its own `PreToolUse` hook: the run starts in a folder of Flarmony's whose `.agents/hooks.json`
calls the same guard decision Claude Code's runs use, and the project is added with `--add-dir`. A probe
(`_agy-probe`) checks once per agy version that such a hook runs in a headless run and that its deny holds; no run
starts before it passes. After a run, a project that changed while the guard saw no call stops further agy runs.

## 7. Platform adapter
Every platform-specific call is in four files: `lib/04-platform.sh` picks, `lib/05-platform-macos.sh` (launchd,
Keychain, `caffeinate`, `open`), `lib/06-platform-linux.sh` (systemd, `secret-tool`, `systemd-inhibit`) and
`lib/07-platform-wsl.sh` (WSL 2: the Windows task scheduler, PowerShell keeping Windows awake, Windows Terminal) run. A
test checks no such command appears elsewhere. The core and its tests run on Linux; the app is macOS only for now. An app
reads everything it shows with one call, `flarmony snapshot` (sections opened by `@@<name>` lines, closed by `@@end`).
The Windows and Linux app (`desktop/`, Flutter) does the same, through `wsl.exe` on Windows.

## 8. Where the reviewer runs
Per project, `reviewer runner local|cloud`: `local` runs the reviewer's prompt on this machine with `claude -p`
(started by the dispatch at its minute of every reviewer hour, or at once when work waits for it, with the guard);
`cloud` leaves it to a scheduled cloud task that reaches the machine through mounted folders. A turn whose `review`
says there is nothing to do starts no session (`REVIEWER_SKIP_EMPTY`).

## 9. Questions
Everything that is the owner's to decide becomes a question in the project's questions file, in the owner's language
(`ASK_LANG`), with options and a recommendation; none is answered for the owner. Questions appear in the app and the
morning digest; low and medium risk ones may wait for the owner's windows (`ASK_WINDOWS`), high-risk ones come at
once. Every wait is logged. Only the owner's answer, through the app or a chat, counts.

## 10. Releases
Every release is a git commit and a `v<version>` tag, never moved. A release is staged into `.next/`
(`tools/next.sh` from a bundle, `tools/update.sh` from the remote), the self-test runs it on the machine
(`flarmony selftest request --target .next`), and `tools/promote.sh <id>` fast-forwards the live tree only when that
sha passed. `tools/rollback.sh <tag>` goes back. The app follows the live release by itself.

## 11. The audit
Each project's accepted tasks are picked at its own share (percent, chosen per project), as they are accepted; a pick
never changes. The project's auditor, the owner or an AI (Claude Code, Codex or agy, its model selectable), rates each
good, ok or bad. The owner's rating always wins; an AI's bad becomes a question. A run or a reviewer can never change
who audits. A project with no auditor has no picks.

## 12. CI: a night push from Flarmony, the run on GitHub Actions
CI lives in each project's own repository. Once a night Flarmony pushes the last commit that passed the project's test
gate (fast-forward only, scanned for secrets first), reads the workflow's run with `gh`, and turns a red run into a fix
task for the reviewer. Executors never push, tag, release or deploy; deploys come only from the owner's own tags.

## 13. The app reads as often as someone can see it
Everything the apps show is printed by bash, so every read starts processes. The Mac app's 15-second look starts none:
it compares the modification time and size of the paths `flarmony watch` names (the snapshot's `@@watch`). It reads the
snapshot when one of them changed, or by the clock: every minute with its window seen (the window's other commands
every five minutes when nothing changed), every five minutes with only the menu bar, never while the screens sleep or are locked (then only a changed questions file is read, so a high-risk
question still comes at once). What comes into view is read at once. The desktop app, which cannot stat WSL's files,
reads every two minutes while it is hidden. Rejected: a resident watcher (no daemon), file-system events on the reports
folders (large and noisy; a missed event needs the clock anyway).

## 14. The Flutter app on macOS
One Flutter app (`desktop/`) for macOS, Windows and Linux. On macOS, `desktop/macos` keeps only the files that are
Flarmony's own: the app delegate (closing the window keeps the app, the Dock icon opens it again), the window and its
`flarmony/mac` channel (who can see the app: screens asleep or locked, another session, the window covered; the Dock
bounce for a question; the beep; the Swift app's settings, taken once), both entitlements files without the App Sandbox
(the app runs `~/flarmony/bin/flarmony` and reads its state folder), its name and bundle id, its icon.
`desktop/build-macos.sh` makes the rest of the project in a copy with `flutter create --platforms=macos`, which writes
only what is missing, so the Xcode project is always the installed Flutter's own template; the build carries its
release in its Info.plist and in the Dart code. Rejected: keeping the whole generated `macos/` folder (its project file
follows the Flutter version), patching a generated one (fragile), a sandbox with exceptions (it cannot read the home
folder Flarmony works in).
`MAC_APP=flutter` in `policy.conf` makes it Flarmony.app itself: `build-macos.sh --as main` gives the copy the Swift
app's name, bundle id and process, marks its Info.plist `FlarmonyUI=flutter` and leaves it XML (the core reads it with
sed). The dispatch's update then rebuilds Flarmony.app from `desktop/`, and an app built from the other one counts as
behind, so the switch and the way back (`MAC_APP=swift`) are the ordinary update, with its swap and its way back.
Since 3.0.123 it is the default, and a Mac need not build it: the maintainer's Mac builds it from the
tag's tree and puts it on the tag's GitHub Release, and `desktop/fetch-macos.sh` takes it from there (curl, the SHA-256,
the release and commit in its Info.plist). Until 3.0.129 the CI's macOS job built it; GitHub often had no macOS machine
for that job, so a release could be left without its Mac app. Since 3.0.137 every Mac takes that ready app first, one
with Flutter too (a Flutter without Xcode or CocoaPods meant a build that failed and no app at all); it is built only
where there is none to be had and all three are there, or with `--build`. One that cannot be had just then (exit 3) is
brought by the dispatch later, and the public repository's main moves to a release only when its app is up. Rejected: an Actions artifact (a download needs a GitHub login), a developer ID
and notarization (paid, and a key to keep), building on every Mac (Xcode is 15 GB).
