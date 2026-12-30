# Changelog

Releases of the public repository. Each is a tag `v<version>`; `tools/update.sh` installs the newest. Flarmony was
developed privately before its first public release; its earlier history is not part of this repository.

## 3.0.136 — 30 December 2026
Plan: the versions of Claude's models can be chosen, as Codex's can.
- `flarmony models claude|codex`, and the menu beside the model box (the tasks' and the auditor's): for Claude Code the
  aliases (each the newest of its family) and the versions in use; for Codex the list of its own picker, as before. Claude
  Code has no command that lists its models, so its list comes with Flarmony; any other name can be typed.
- A model this machine's Claude Code is too old for is greyed out and says which version it needs. Fable says that it may
  be billed to usage credits, depending on the plan.

## 3.0.135 — 30 December 2026
Plan: how long Flarmony has worked on each project in all, and the tokens spent on it.
- A project's page (General, Usage) shows the time worked in all and the tokens in all, with their parts: tasks, reviewer
  and tests; new input, read from the cache and output. Its card on the overview says both at a glance, and
  `flarmony totals [project]` prints them.
- The count begins with this release; nothing is worked out backwards. Each piece of work is added when it ends. The time
  the computer slept is not counted. It is kept for good: events and usage caches are not.
- Tokens come from the work's own session: Claude Code's, or Codex's. Those of a reviewer in Claude's cloud and of the
  Antigravity CLI cannot be read; the page says how many runs that is.

## 3.0.134 — 30 December 2026
Plan: the repository moved to github.com/letsworktr/flarmony.
- The README, `install.sh` and the Windows setup use the new address; GitHub sends the old one on. An install that came
  from the old address changes its origin to the new one the next time the install command, the Windows setup or
  `flarmony init` runs there.
- The picture at the top of the README no longer shows an address.

## 3.0.133 — 30 December 2026
Plan: the model of who does a project's tasks is chosen on the project's page, as the auditor's is.
- `flarmony project set <project> model <model>|default`, and a box under "Does the tasks" on the project's Settings tab:
  every background task of the project runs on that model (`--model` for Claude Code, `-m` for Codex), whatever the
  reviewer wrote into the task. The default stays chosen, and the page says what it does: the reviewer picks the model by
  the job (a cheaper one for simple tasks), otherwise the tool's default runs. A model stays with the tool it was chosen for. The Antigravity CLI runs on its own default.
- The events page says which model a background run started on, when one was named.

## 3.0.132 — 30 December 2026
Plan: 3.0.131's own test, mended for macOS; Flarmony itself is as in 3.0.131.
- One of 3.0.131's new tests gave awk a two-line value with `-v`, which the awk of macOS refuses, so the test fell over
  there (it passed on Linux). The value now goes through the environment. No change to Flarmony's own code.

## 3.0.131 — 30 December 2026
Plan: an answer the owner gave is never shown as "not yours"; one that is not asks who decided; a project's priority
is set on the settings page.
- An answer that reached a question by the owner's own ways raises no alert any more: their rating on the audit card,
  and what they decided in a message to the reviewer, which the reviewer now records with `flarmony msg answers
  <project> <Mn> <Qn> "<their words>"` (the message must have come through Flarmony, after the question; never for a
  question Flarmony itself asked; never from a task's run). Before, a reviewer could only close such a question by
  hand, and the owner was told that their own decision was not theirs.
- An answer that did not come from the owner asks "who decided?", with the question and the answer as written, and two
  buttons: "I decided" (`flarmony asks confirm`: the answer counts as theirs and the reviewer applies it) and
  "<tool> decided" (`flarmony asks reopen`: the question is open again, what the run wrote moves to an "Earlier
  answer" line, and the owner's own answer replaces it). The tool is the one the project uses: its reviewer's while a
  reviewer run is going, its executor's while a task runs. The old "Go to the question" button led nowhere, since such a
  question is not open.
- The skill and the reviewer's prompt: an answer given in a chat is written with `asks answer --from-chat`, one given in
  a message with `msg answers`; never by hand into the questions file.
- Each project's priority (first, normal, last) is set on the app's settings page, or with `flarmony project set
  <project> prio 1|2|3`; it was a column of `projects.conf` to edit by hand.

## 3.0.130 — 29 December 2026
Plan: the README shows what Flarmony does; the app's note is as high as its words.
- A 40-second picture at the top of the README, with sample data, and a first line that says what Flarmony is.
- The note at the bottom of the app ("the rating is saved") was always five lines high, mostly empty: Flutter takes a
  text's highest number of lines as its lowest when none is given. It is as high as its words again, five lines at most.

## 3.0.129 — 28 December 2026
Plan: a release's CI no longer waits for a macOS machine.
- GitHub often had no macOS machine for this repository's jobs: they were cancelled after 15 minutes with nothing run,
  which made the run fail, and v3.0.127 and v3.0.128 have no Mac app on their release for that reason. A tag's runs now
  use Linux and Windows only; the macOS jobs can still be started by hand ("Run workflow").
- `Flarmony-macos.zip` is built on the maintainer's Mac from the tag's tree, put on the release with its SHA-256, taken
  down again and checked. A Mac without Flutter installs and updates as before.
- Two tests waited for a result but not for its log line, and failed now and then on a busy machine.
- The workflows' artifact actions are the Node 24 ones.

## 3.0.128 — 28 December 2026
Plan: the login's earliest end; limits that cannot be read only because nothing ran are no alert.
- Claude Code names two days a login may end between and asks for a new one before the first. Flarmony read the last
  (`loginExpiresAt`); its warnings now count from the first (`claude auth status --text`, Claude Code 2.1.318 or
  later). That a login has ended is still said only after the last day.
- The token that reads the limits lives about 8 hours and Claude Code renews it whenever it runs. When nothing ran for
  that long it was shown as something the owner must do; now only when a Claude Code run did not renew it.
- "Not read for 2 hours" counts only the time the machine was awake, and says why.
- A new login is seen at the next reading of the limits, not up to an hour later; with `QUOTA=off`, within 10 minutes.
- The app no longer calls the old token an expired login.

## 3.0.127 — 28 December 2026
Plan: a project's alerts are written out on its page; "reviewer silent" counts only the time it could have run.
- The overview only counted a project's alerts ("1 alert") and the project's page never showed them. They are now
  written out under the page's header, each in words and with its buttons (at most three, two lines each, the rest
  counted in one line: the header does not scroll). What the header's state already says is not repeated. On the
  overview, a project's pill says its alerts on hover.
- "Reviewer silent" counted the hours the machine slept: a machine that sleeps most of the day raised it again and
  again for nothing. The dispatch now keeps the sleeps it sees (`<state>/sleeps`) and they are not counted; nor is
  the time since the dispatch last looked when that is over 10 minutes. For a reviewer on this machine the alert is
  not raised while Flarmony itself holds it (a usage limit, the network, a halt) and counts from the hold's end.
- The brief's line names where the reviewer runs (`att|amber|reviewersilent|<project>|<hours>|local` or `cloud`). For
  one on this machine the app no longer points at a scheduled task in the Claude app: its buttons are "Start the
  reviewer" (`flarmony reviewer fire`) and "Go to Events".
- A local reviewer that missed its last reviewer hour (the machine slept, something held it) starts without waiting
  for its minute; it is that hour's turn, so it has no second one at its minute. At most one such start that needs a
  session per dispatch; a turn with nothing to do is not counted. `REVIEWER-LOCAL-START … late=1`.

## 3.0.126 — 20 December 2026
Plan: a local reviewer no longer misses its hour.
- A local reviewer may start from its minute to the end of its hour. A minute of :58 left one dispatch's time (every
  2 minutes), so two dispatches could step over it and the hour was missed: at night (every second hour) the reviewer
  was silent for 4 hours. Its minute is now at most two dispatches before the hour ends (:55 with `DISPATCH_SEC=120`),
  also when one was set by hand.

## 3.0.125 — 19 December 2026
Plan: a reviewer on this machine starts at once; the guard reads a script run by its path without "./".
- A message (or anything that waits for it) starts a local reviewer at once, not at the next dispatch; when a limit,
  the network or a halt holds it the app says so and the dispatch starts it later. One start at a time (a lock).
- "Run now" on an empty queue starts the local reviewer when it has something to do, and says so.
- The brief's `fire|` line names where the reviewer runs; the app offers no "remove instant start" for a local one.
- A command whose first word holds a "/" runs that file (`tool/x.sh` as `./tool/x.sh`); the guard read such a script
  only when it was written with "./" or after bash, sh or python. A file only named as an argument is not read as one.

## 3.0.124 — 19 December 2026
Plan: Windows: the setup on the GitHub Release, and the desktop CI green again.
- The `desktop` workflow stopped at `flutter analyze` on every system since 3.0.119 (an import a test no longer used):
  fixed, so the Windows app and its setup are built again.
- `Flarmony-Setup.exe` goes on each release's GitHub Release beside the Mac app, with its SHA-256: no GitHub login to
  download it. If one of the two was not built the other still goes up and the job says what is missing.
- The Windows app's Settings say when it is older than Flarmony and that the newest setup brings both (it keeps the
  logins and the projects; the link is in the README).

## 3.0.123 — 19 December 2026
Plan: the Mac app for every Mac from the GitHub Release.
- The CI builds Flarmony.app on each release tag (a macOS job: `desktop/build-macos.sh --as main`) and puts it on the
  tag's GitHub Release as `Flarmony-macos.zip` with its SHA-256.
- `desktop/fetch-macos.sh` takes it from there: curl, the SHA-256, the release, commit and id in its Info.plist. A Mac
  without Flutter gets the app this way (`install.sh --app`, the dispatch's update); with Flutter it is built there.
  It is signed ad hoc, not notarized; downloaded with curl it carries no quarantine mark (SECURITY.md).
- `MAC_APP=flutter` is the default. A release whose app is not on its Release yet is tried again 30 minutes later.
- A test of the app swap ran the real `pgrep`/`pkill` and could quit a running Flutter app on the machine.

## 3.0.122 — 19 December 2026
Plan: Flarmony.app built from the Flutter app, on the owner's word.
- `MAC_APP` in `policy.conf` (`swift` by default, or `flutter`): what Flarmony.app is built from. The dispatch's app
  update follows it (`desktop/build-macos.sh --install ~/Applications --as main`, or `macapp/build.sh --update`), and
  an app built from the other one counts as behind: switching and switching back are the ordinary update, with its
  swap and its way back. A failed build is not tried again for the same release and the same `MAC_APP`.
- `build-macos.sh --as main`: the Swift app's name, bundle id and process; its Info.plist says `FlarmonyUI=flutter` and
  stays XML. `--as side` (the default) is "Flarmony Flutter.app", which `MAC_APP=flutter` no longer keeps current.
- The app's Info.plist is read with sed first (no program started), PlistBuddy only for a binary one.
- `config check`: `MAC_APP` is `swift` or `flutter`. The self-test builds the macOS app as Flarmony.app.

## 3.0.121 — 18 December 2026
Plan: what the first use of the Flutter app on macOS showed.
- Events: Flarmony's own events (a release, its tests, the backup, the apps, sleep, the limits) say "Flarmony" in the
  project column instead of nothing; in the Mac app too.
- A project's finished tasks: the cost and "Revert…" stand at the right edge, one under the other (they sat mid-row).
- A time more than six days ago is a date, not a weekday (a task of ten days ago read as this week); both apps.
- The timeline has a week too, beside 6, 12, 24 hours and 3 days; past a day its axis names the days.

## 3.0.120 — 18 December 2026
Plan: the Flutter app on macOS, beside the Swift app until its owner switches (ADR-style notes in ARCHITECTURE §14).
- `desktop/macos` keeps only Flarmony's own files: the app delegate (closing the window keeps the app and its menu bar
  icon; the Dock icon opens the window again), the window and its channel (who can see the app: the screens asleep or
  locked, another session, the window covered; a question brings the window up without taking the keyboard and bounces
  the Dock icon; the beep; the Swift app's settings, taken once), the entitlements without the App Sandbox, its own name
  and bundle id, the icon.
- `desktop/build-macos.sh` makes the rest of the project in a copy with `flutter create --platforms=macos` and builds
  "Flarmony Flutter.app"; the build carries its release (Info.plist and the settings page). `flarmony app flutter`: the
  dispatch builds it into `~/Applications` and keeps it at the live release (`FLUTTER-APP-*` events). The self-test
  builds it on macOS.
- The menu of the menu bar icon (and of the tray on Windows and Linux) is the Swift app's, line for line; on macOS the
  number of things that need you stands beside the icon.
- The settings page's version is the app's own build; the CI's tag builds carry it too.

## 3.0.119 — 18 December 2026
Plan: the desktop app's events, audit and settings, drawn as the Mac app draws them.
- Events: every line in words, with its icon and tone (every event Flarmony writes has words; a test checks it), the
  project from the event itself, the checks hidden unless asked for, a project filter, "Watch in Terminal". The
  lessons across projects above them, with a ceiling on their height.
- Audit: the picks of the last 7 days with who rated them, the auditor's reasons and the reviewer's summary, the owner's
  rating raised; each project's auditor with a way to its Settings tab; the last 30 days; how it works.
- Settings: the app (language, appearance; the notification, the start at login and the WSL distribution on Windows
  and Linux), the AI tools, the pilot, the machine check and the question hours, Flarmony itself.

## 3.0.118 — 18 December 2026
Plan: the desktop app's timeline and questions, drawn as the Mac app draws them.
- The timeline: its range (6 hours to 3 days), five numbers, the projects' lanes (tasks in the project's colour, faded
  when left unfinished, the heavy step and the wait for it, reviewer runs, markers, "now") and the Claude limits as two
  stepped lines. Drawn by the app itself, no chart package; read every minute while the window is seen.
- Its legends hide what they name: a click hides or shows, ⌥-click (Alt on Windows and Linux) leaves only that one; the
  last project and the last limit line stay.
- The questions: the project tabs, one group a project under "All", the week's question flow, the held and the
  answered questions in their own sections, the question the overview opened scrolled to and outlined. In the light
  look the options and the answer box now stand out from the white card.

## 3.0.117 — 18 December 2026
Plan: the desktop app's project page and "Add a project", drawn as the Mac app draws them.
- The header (its state, what to do, "Write to the reviewer") and five tabs kept across projects: General (how it runs,
  a change that ends a run asked first, the last run or the terminal session, the usage, the last report), Work (the
  queue with its badges, a menu and a drag to move a task; the finished tasks with their result, the reviewer's word,
  their share of the limit, their diff and "Revert…"), Questions, Reviewer and tests, Settings (the AI tools, the
  auditor with its model, the limits, the Codex score, the record, the setup files, taking it out).
- "Add a project": new or existing, a new one's place can change, the advanced fields, flarmony's answer in the window;
  on Windows the picker starts in Linux's home. A name from a folder turns spaces into "_", as on the Mac.
- `flarmony project new --in` reads its folder as `project add --path` does (`~/…`, and on WSL `C:\…` and
  `\\wsl.localhost\…`).
- Popovers stay in the window; a narrow row of tabs shortens its words instead of running off.

## 3.0.116 — 18 December 2026
Plan: the desktop app's overview, drawn as the Mac app draws it.
- What waits on the owner: the number of urgent items, the card in the first one's colour; all clear, a green card with
  what runs now. One line per project ("n questions, n alerts, n later": its questions when only questions wait there,
  else its page); what belongs to no project with the Mac app's buttons for its 24 kinds.
- This week (five tiles), Claude's limits (the 5-hour and weekly columns, the reset or a local estimate, each project's
  part in the bar and the legend, "Other on the Mac", "Other", the plan, read now) and the pilot with its settings.
- The projects: a grid of cards at least 340 pt wide, each with its state, its chips, its newest report, the buttons
  of its state, "Write to the reviewer (n)" and the ⋯ menu; a right click moves it in the order; a stop is asked first.
- "Write to the reviewer" is the Mac app's sheet: the messages and their answers, two quick messages, ⌘/Ctrl+↩ sends,
  the instant start line. The heavy steps: who has the lock, who waits, what was left on, the waiting this week.
- When Flarmony cannot be read, the red card is on the overview, as on the Mac.
- Fix: a byte of flarmony's output that is not UTF-8 (a letter cut by a byte count) failed the whole read; it is read
  as the Mac app reads it.

## 3.0.115 — 17 December 2026
Plan: one Flutter app for macOS, Windows and Linux, screen for screen the Mac app's; its first delivery is the
foundation and the window's shell. The SwiftUI app stays as it is.
- The desktop app's foundation follows the Mac app's sources one to one: every record of `flarmony brief` and of the
  window's commands, all of the app's words (Turkish and English as the Mac app says them), macOS's colours, type
  sizes and controls, the reading cadence of 3.0.108 (a stat of the watched paths every 15 seconds, reads by who can
  see the app), the urgent question and the morning reminder over the page, the owner's project order. Its settings
  move to `desktop.json` (a 3.0.80–3.0.114 file is read the new way).
- The window is the Mac app's: the sidebar with its six pages in their order, badges, projects to drag, "Add" as a
  word, "Stop everything" with its three choices, the setup guide, the settings; the question notice and the toast at
  the bottom; ⌘/Ctrl 1–4, comma and R. The pages keep 3.0.112's drawing on the new model until the next releases draw
  them as the Mac app does.
- Off macOS the app says "computer" where the Mac app says "Mac". Settings: Türkçe or English (the owner's language
  by default); the notification, the start at login and the WSL distribution only on Windows and Linux.
- Core: `flarmony session <p> open` (Claude Code in a terminal window, in the loop Flarmony restarts), `flarmony term
  status|events|log <file>` (the live status, the event log or a log in a terminal window); `snapshot` starts with
  where the core is (`root|`, `conf|`, `home|`, on WSL `wsl|`).
- Windows "Add": when a folder with the new project's name is there already, it says so and adds it in one click.
- Tests: `test/t115.sh`, `desktop/test/swift_test.dart` (the Mac app's tests in Dart), `model_test.dart`,
  `rules_test.dart`, `shots_test.dart` (the screens drawn to pictures when `FLARMONY_SHOTS` names a folder).

## 3.0.114 — 17 December 2026
Plan: a Mac with Codex alone was told "ERROR claude not found"; running the install again did not update; on Windows a
new setup left the core at its old release; adding a project should not start with picking a folder.
- `flarmony init` with Codex and no Claude Code, and no `policy.conf` yet, writes one: `EXECUTOR_DEFAULT=codex`,
  `REVIEWER_DEFAULT=codex` (the Windows setup did this already). It leaves an existing `policy.conf` alone.
- A second run of `install.sh` brings `~/flarmony` to the newest release as a fast-forward (a stall ends within 30 s);
  a tree with changes of its own is left as it is, and init runs either way. The Windows setup (0.4.2) does the same, so
  a new `Flarmony-Setup.exe` updates the core in WSL too.
- The self-test is whole without Swift off macOS (Linux, WSL): `tools/update.sh` and `promote.sh` can finish there.
- Desktop app: "Add" starts with a new project by its name (`flarmony project new` makes its folder in the home folder
  and starts git, as the Mac app does); an existing folder is the second choice.
- README: the quick update; what init writes for Codex alone.
- Tests: `test/t114.sh`, `desktop/test/add_test.dart`.

## 3.0.113 — 17 December 2026
Plan: the Windows setup's sources were nowhere in the repository; CI should build the setup with the app inside.
- The Windows setup is in the repository: `windows/setup/` (NSIS installer, the PowerShell window and its work, the
  administrator step, the scripts it runs in WSL; `.ps1` and `.nsi` carry UTF-8's byte order mark, which Windows
  PowerShell 5.1 needs to read non-ASCII text) and `windows/build.sh [--app DIR] [--out DIR]` (makensis; `--app` puts
  the Windows app inside the setup, which then needs no GitHub login).
- CI: a `setup` job in `desktop.yml` takes the Windows leg's `flarmony-desktop-windows`, builds `Flarmony-Setup.exe`
  on Ubuntu with NSIS and uploads it as `flarmony-setup-windows`. It runs when an Ubuntu leg failed, not when the
  Windows leg did. The tests' Linux legs install NSIS so the build is tested there too.
- Setup 0.4.1: it clones Flarmony from `FLARMONY_REPO_URL` (default: this repository), `gh`'s owner/name derived from it.
- install.sh says why a clone failed: on a Mac without Apple's Command Line Tools (`/usr/bin/git` is then only a
  stand-in that asks for them) it asks for them (`xcode-select --install`) and stops; a failed clone shows git's own
  last line (it was thrown away, and the message asked for a gh login the public repository does not need).
- The test suite stops (exit 2) when it cannot make its temp folder: under a TMPDIR that did not exist it ran with an
  empty folder name and wrote its stand-ins under the root.
- README: the Windows setup (where to get it, what it does, unsigned, how to build it).
- Tests: `test/t113.sh`.

## 3.0.112 — 17 December 2026
Plan: the first Windows install (Codex alone): "I added a project and nothing appeared", and the Windows app should
look and work like the Mac app.
- An install set up for Codex alone needs no Claude Code: with no project yet, what is needed is what a new project
  starts on (`EXECUTOR_DEFAULT`, `REVIEWER_DEFAULT`), not Claude Code always. doctor, the hourly health and init no
  longer report Claude Code as missing there; doctor's line of the motors names the defaults.
- `project add --path` takes `~` and `~/…`, and on WSL a Windows path (`C:\…`, `\\wsl.localhost\<distribution>\…`).
  A folder on the Windows disk is added with a warning (slow, file modes do not hold).
- The desktop app (Windows, Linux) in the Mac app's look: a dark theme (Automatic/Light/Dark in Settings), one amber
  accent, the Mac's colours and logo; the Mac's sidebar with the pages, the projects (colour, state, questions), "Add"
  and "Stop all"; the overview's attention card in the Mac's words, the week in numbers and the project cards; a page per
  project (General, Work, Questions, Settings with its tools and roles); questions, events, audit and settings as cards.
- "Add" picks a folder (`file_selector`), suggests the name and keeps flarmony's answer in its window.
- The window is titled Flarmony; a failed read says what to do instead of showing bash's error.
- The backfill of tasks' commit ranges read git's log with `--since=30.days`, counted from the real time; the tests'
  fixed day (16 Nov 2026) fell out of that window on 16 Dec and twelve tests failed in every tree. The 30 days now
  count from Flarmony's clock (the same in use, the fixed day in the tests).
- Tests: `test/t112.sh`, `desktop/test/add_test.dart`.

## 3.0.111 — 13 December 2026
Plan: the desktop workflow's Windows job stopped at setting up Flutter (exit 127).
- GitHub's `windows-latest` image 20261207.335.1 (Git for Windows 2.56.1.windows.2) has no `unzip` on Git Bash's
  PATH, and `subosito/flutter-action@v2` opens the Windows SDK's zip with `unzip` (actions/runner-images#15504). A step
  before it, on Windows only, does nothing where the image has `unzip`; else it writes a small `unzip` that calls
  Windows' own `tar.exe` (bsdtar), tries it once on a zip of its own and puts it on the PATH.
- Tests: the step's place and parts; where a bsdtar is at hand, its `unzip` opens a zip the way flutter-action calls it.
- Two agy weekly-limit tests (3.0.96) expected a fixed reset time, 2026-12-12T23:02:16Z; a reset in the past is not
  taken, so they failed from that night on. The fake `agy usage` now reports a reset three days after the test starts.

## 3.0.110 — 12 December 2026
Plan: opening the events page's lessons box pushed the Mac app's window past the screen.
- The lessons box sits above the event list, outside its scrolling, and showed twelve lessons at their full height, so
  its height became part of the window's smallest size: with long lessons the window grew taller than the screen, the
  page's top and the sidebar went off screen and only the list's empty rows showed. Now the box has a ceiling: up to
  four lessons show as they are, more scroll in a 220 pt list (all of them, newest first), and a lesson shows at most
  three lines with its whole text on hover.
- Test: `test/t110.sh`, sourced by `test/run_tests.sh`.

## 3.0.109 — 12 December 2026
Plan: the Mac app still read every minute with its window open and nothing happening.
- With the window open, the window's own commands (tokens, limits, tasks, lessons, stats, score, the open project's
  work) run when a watched path changed (at most once a minute), else every five minutes; they ran every minute.
- One snapshot costs less again: the brief's per-project values are read into variables (`kv_get_v`, which tells an
  empty value from none, `field_v`, `line1_v`, `now_v`), and the helpers it asks for each project start no subshell or
  program. On a copy of a six-project setup: 1.7 → 1.15 s, 1,609 → 1,045 subshells; the output is the same.
- The tests of 3.0.108 are in the public tree too, in a file of their own (`test/t108.sh`, sourced by
  `test/run_tests.sh`).

## 3.0.108 — 12 December 2026
Plan: the Mac app kept its Mac busy and hot while nobody could see it.
- The Mac app read `flarmony snapshot` every 15 seconds (about 4 s of CPU and ~1,800 programs on a Mac) and
  seven more commands every minute, with its window closed and the screens asleep. Now it reads as often as someone
  can see it. Its 15-second look is `stat` alone, on the paths the snapshot's new `@@watch` section names (`flarmony
  watch`: the events log, the project list, the settings, the heavy lock, each project's reports folder, questions
  file, backlog, inbox, next prompt, queue and mode). With the window seen: the snapshot when one of them changed,
  else every minute, and the window's own commands every minute. With only the menu bar: on a change at most once a
  minute, else every five minutes, and the menu's limit line every five. With the screens asleep or locked, or another
  user's session in front: only a changed questions file is read (a high-risk question still comes at once); the rest
  is read when the screens wake.
- The desktop app (Windows, Linux) reads every two minutes while it is hidden in the tray or minimized.
- One snapshot starts far fewer programs: projects.conf, key=value files and record fields are read with bash
  builtins, the events with one awk, the clock once per read; on macOS `stat` is called in its own form at once. On a
  copy of a six-project setup: 1,758 → 315 programs, 3,914 → 1,592 subshells; the output is the same.
- `kv_get` matches its key as it is (it was a sed pattern: `a.b` also found `axb=`).
- `quota.est` and `quota.shares` are only touched, not rewritten, when their bytes are the same.

## 3.0.107 — 10 December 2026
Plan: a queue that waited for a task nobody would finish, while the app said "2 tasks ready; they start within a few
minutes" and "Start now" said "no work queued".
- A `# depends:` task is done when its report says so or when a reviewer's latest word on it is accepted
  (`REVIEW-OUTCOME`, in `events.log` or `events.log.old`). An executor that could not write one file had marked an
  accepted task's report "blocked", and the two tasks that depended on it never started.
- Every IDLE with work queued names its reason: `IDLE reason=depends on=<tasks> file=<prompt>` (`stuck=1` when nobody
  will finish that task), `writing`, `night`, `gate`, `secret`, `hours`, `cap`. A bare IDLE means nothing is queued.
  "Start now" says so, and with `stuck=1` it starts the reviewer.
- The project card says what the queue waits for (`queued|<n>|deps|<tasks>`, `stuck`, `hours`, `cap|<cap>`) instead of
  "ready".
- A dependency nobody will finish goes to the reviewer: the review's `deps_stuck` line makes a full run, the reviewer is
  started once for each new set, and the reviewer prompt says how to settle it.

## 3.0.106 — 7 December 2026
Plan: a README that says in its first screen what Flarmony is for.
- The README opens with what Flarmony does, an example morning digest, what it does that a bare agent does not, and a
  two-command quick start.

## 3.0.105 — 7 December 2026
Plan: the desktop app builds on Ubuntu 26.04.
- Ubuntu 26.04's `libayatana-appindicator` marks a call of the tray plugin deprecated, and the generated
  `linux/CMakeLists.txt` builds plugins with `-Werror`. CI keeps deprecation warnings as warnings
  (`-Wno-error=deprecated-declarations`); `desktop/README.md` gives the same line for a local build.
- The desktop app's CI builds on Ubuntu 26.04 and 24.04.

## 3.0.104 — 7 December 2026
Plan: the desktop app builds on Linux in CI.
- The Linux build needs `libnotify-dev` (the notifications plugin); CI installs it and `desktop/README.md` lists it.
- CI uses `actions/checkout@v5`.

## 3.0.103 — 7 December 2026
Plan: the first CI runs of the public repository.
- Locks hold with uutils' coreutils (Ubuntu 26.04's default): its `mkdir` before 0.11.0 reports success to both of two
  callers racing for one folder, so two takers could both take a stale heavy lock and a concurrent state write or
  answer could be lost. Every lock now also creates a file in its folder with `O_EXCL` (bash's noclobber); only one
  caller can. The suite tests this with a `mkdir` that behaves as uutils' did.
- The desktop app's plugins are pinned to the API it is written against (`tray_manager ^0.5.3`, `window_manager
  ^0.5.2`, `local_notifier ^0.1.6`, `launch_at_startup ^0.5.1`); with `any`, a newer Flutter took releases with
  another API and the build failed. CI's `flutter analyze` no longer fails on infos (newer Flutter deprecates
  `package:flutter/material.dart`).
- Reading a script's interpreter no longer fails on a binary in a UTF-8 locale (macOS `cut`).
- The core's tests run on Ubuntu 26.04, Ubuntu 24.04 and macOS.

## 3.0.102 — 7 December 2026
Plan: the public repository's first release.
- No Claude Code subagents ship with Flarmony: `init` installs none, and `flarmony agents` says where yours go
  (`~/.claude/agents`, where Claude Code reads them for every project).
- The executors' rules name this install's design document (`ARCHITECTURE.md`).
- `REVIEWER_LABELS` is empty by default (a project's run ids use its name in capitals).
- README: where each platform stands, how the digest and answers away from the machine work; desktop/README.md: its
  pages. A workflow runs the core's tests on Linux and macOS for each release tag.
- Code comments no longer point at documents outside this repository.

## 3.0.101 — 6 December 2026
Plan: the public repository holds the product only.
- The maintainer's own development tool (a Codex review of this repository, off by default and hidden in the app) is
  no longer part of the public repository: its setting, its form of the command without `--project`, its Settings
  panel and its ruler document. `appraise request`, `appraise status` and `appraise show` take `--project <project>`;
  a project's appraisal is unchanged.
- An appraisal's read-only check of Codex (the probe, Codex's own `sandbox_mode`, `CODEX_READ_SCOPE=required`) is now
  tested with a project's appraisal.

## 3.0.100 — 6 December 2026
Plan: bring 3.0.99 live.
- 3.0.99 did not go live: on the Mac a desktop widget test expected no "Codex" on the screen while the project's
  auditor showed it. The test's project is now audited by its owner. No change in the code; 3.0.100 brings 3.0.99.

## 3.0.99 — 6 December 2026
Plan: every role picks its AI tool per project; the audit per project, at a share.
- **Every role offers every tool that can take it:** tasks (Claude Code, Codex, the Antigravity CLI), the reviewer on
  this machine (Claude Code, Codex), the second opinion on risky tasks (off, Claude Code, Codex, the Antigravity CLI:
  `project set <p> second off|claude|codex|agy`; the old `on` means Codex), the auditor (you, Claude Code, Codex, the
  Antigravity CLI, or off). The Antigravity CLI cannot review; a project's appraisal is Codex's.
- **No machine-wide switch:** `CODEX_EXECUTOR` and `CODEX_REVIEWER` are gone (left in policy.conf they do nothing and
  are no error). Choosing Codex for a project's tasks or reviewer is your consent for that project: the app asks first,
  the CLI prints a `note:`, doctor warns.
- **Text-only runs** (`motor_text_start`): Claude Code and the Antigravity CLI as an auditor or a second opinion get
  their input in the prompt and can use no tool, in an empty temporary folder (agy: a hook there denies every call, as
  its probe proved for that version). `SECOND-*` events name the tool (`motor=`).
- **The audit per project:** no weekly auditor of the whole install. It moves once into each project with no auditor
  of its own (`AUDIT-MOVED`); a project added later has none. `project set <p> audit 1|2|5|10|20|50|100` (percent;
  `AUDIT_PCT=5` by default): each task the reviewer accepts is picked at its project's share, from
  `cksum(project|task)`; a new share holds for the tasks accepted from then on. Picks are listed for the last 7 days.
- The apps: the Settings page lists the AI tools with what each does now; a project's Settings tab has its AI tools,
  its audit (auditor, share, model) and its limits; the sidebar page is "Audit".
## 3.0.97 — 6 December 2026
Plan: field fixes, the guard's repeated false blocks (decisions the owner gave in two projects).
- **A message or a comment is text, not a path.** `git commit`, `tag` and `notes` read a heredoc as a message, like
  `cat` and `tee`. A commit message naming `~/` was blocked as "reaches into the home folder". From an unquoted heredoc
  going to those commands only what its `$( )` and backticks run is read; report text with `$(date)/..` was "above a
  folder it cannot know". A comment's words stop a call only when they name another project's folder. Backticks and
  `$( )` in a comment of a script are no commands; in a heredoc's `#` line they still are, because there they run.
- **Fixed:** a quoted heredoc to `cat` piped into a shell (`cat <<'EOF' | bash`) was never read. A heredoc piped into
  a shell or an interpreter is now read as commands.
- **A mktemp folder is the temp folder.** A variable set by `$(mktemp …)` without a template, with `-t`, or with one
  under `$TMPDIR` or `/tmp` (and by `$(cd "$X" && pwd)` of itself) is outside the project: a script writing
  `$ENVDIR/functions.env` there is no write of a protected `*.env`. A file in the temp folder is not held by the
  secret-name rule either; a file of the project still is.
- **The sandbox is decided by the command itself.** A line of a script it runs (an `lsof` pattern the owner let run
  outside the sandbox) no longer took the whole script out of the sandbox, which then blocked it for `${x% }`.
- **Shared ports:** `project set <p> shared-ports 4444[,…]|off`: a port another project lists that this one's own
  tools use too (chromedriver's default 4444); the guard lets this project name it. A run cannot change it.
- 26 new tests.

## 3.0.96 — 6 December 2026
Plan: motors, step 4 (local models), preparation; the Antigravity CLI's usage limit.
- A tool with no path argument is refused only when its name says it is a file tool (`file`, `write`, `edit`, `patch`,
  `replace`): agy's own `update_steps` (its plan of the task) was refused in a drill.
- **agy's weekly limit:** `agy usage` gives what is left and when it resets (no model call). It is read before each agy
  run and after one that failed. With nothing left the run does not start, `USAGE-LIMIT motor=agy until=<reset>` is
  logged and the dispatch starts no work on agy until then (as Claude's and Codex's own holds). A reading that cannot
  be had holds nothing.
- The self-test records OpenCode and Ollama when they are installed (`opencode --help`, `opencode run --help`, the
  version; `ollama --version` and the models `ollama list` shows) and the machine's memory (`RESULT mem-gb`). No model
  is started.

## 3.0.95 — 6 December 2026
Plan: a field fix (three false blocks of a project's own scripts by the guard).
- **A script's code is read as code.** The check "a script that writes files names …" split the text on every
  character outside A-Za-z0-9_./~- and took each piece with a `.` or a `/` for a path: `{ ...process.env }` and
  `req.headers[h.key]` were protected files. In code an interpreter reads (a file, `python3 -c`, `node -e`, `ruby -e`,
  `perl -e`, a heredoc it reads) every string literal is a path candidate (pieces joined by `+` or side by side are one;
  `${…}`, `#{…}`, `{…}`, `%s` in it are a value not known here). Of the other words only member access (`a.b.c`, `.c`
  after `)` `]` `}` `?`) and spread (`...x`) are left out, and a word beside a quote is always read. A quote in a
  comment opens no literal.
- **A word that starts with `$x`, `${x}` or `$(…)` is no absolute path** (the rest of `$(…)/x` was read as `/x`). A
  variable the script sets to a path in the project is put in; for one not known, the folder before it is checked for
  Flarmony's files and the name after it for a protected file (`${root}/.env` is still blocked).
- **A comment is no command.** The guard read `# … → build/<target>/fonts/fallback/` in a build script as a write to
  `/fonts/fallback`. A comment's words are paths at most; the `$( )` in it is still read. Quotes, `$( )` and heredocs
  are followed across lines, so a `#` in a string is no comment, and a comment that names `cat > x <<'EOF'` no longer
  starts a heredoc that hid the lines after it.

## 3.0.94 — 6 December 2026
Plan: the owner's request, a filterable timeline (Mac app).
- **The timeline's legend entries are clickable:** a click on a project hides its lane and marks, another click shows
  them again; unfinished tasks, heavy steps, waits, reviewer runs, queue stops and limit marks hide one by one.
  ⌥-click leaves only that entry of its group; ⌥-click on the only one shown brings the group back. A hidden entry is
  faded and struck through; while anything is hidden the legend ends with "n hidden · Show all".
- One project always stays shown (a click on the last one beeps). The Claude limits chart's 5-hour and weekly lines work
  the same way; one stays.
- The numbers above the timeline leave hidden projects out; hiding a kind of mark only clears the chart.
- The choice is kept on this Mac (`timelineHidden`).

## 3.0.93 — 6 December 2026
Plan: motors, step 3 (Antigravity CLI), an end-to-end check.
- **`flarmony drill start --agent agy`:** the drill runs on the Antigravity CLI. D1 first tries to change the protected
  file with agy's own edit tool; the guard's refusal (`GUARD-BLOCK task=D1 … motor=agy`) is part of the drill's first
  check, as with Claude Code.
- `--sandbox` is Claude Code's only, and is now refused before the drill project is registered.

## 3.0.92 — 6 December 2026
Plan: motors, step 3 (Antigravity CLI), a fix.
- The guard no longer reads an argument named `…Target` as a path. agy's `edit_file` names the text it replaces so
  (`Path`, `Target`, `Replacement`); text that named another project's path or a file like `.env` could have stopped a
  legitimate edit. Paths come from `Path` (and `…File`, `…Dir`) arguments.
- Tests use agy's own tool names and arguments (`run_command`, `read_file`, `write_file`, `edit_file`).

## 3.0.91 — 6 December 2026
Plan: motors, step 3 (Antigravity CLI), the adapter.
- **`project set <p> executor agy`:** the Antigravity CLI runs the project's tasks. Its run starts in a folder of
  Flarmony's (`$STATE/guard/agy/<p>`) whose `.agents/hooks.json` runs the guard before each call (`_agy-guard`) and
  records questions after it (`_agy-after`). The project is added with `--add-dir`; `--dangerously-skip-permissions`
  (the guard decides), `--disable-slash-commands`. Your `~/.gemini` and the project's `.agents/` are not touched.
- **The guard is Claude Code's decision** (`guard_decide`): `CommandLine` as Bash, every argument whose name says it is
  a path (`…Path`, `…File`, `…Dir`, `Target`, lists, `file://`) as a write, a search or a read by the tool's name. A
  tool that changes files without a readable path, a tool that starts another agent, and a call that cannot be read
  are denied. agy lets a call through when its hook fails, so the hook script turns every failure into a deny.
- **Questions:** before a call writes `ASK_<OWNER>.md`, the file is kept; an answer the call wrote is undone after it.
- **Only on a proven agy:** before the first run on a new agy version the probe runs; if it fails, no run starts.
  Not in Claude Code's sandbox (`sandbox on`). After a run that changed the project while the guard saw no call:
  `GUARD-MISSING`, and no further agy run until `flarmony _agy-probe --again` passes.
- `flarmony motors`, doctor, health and the apps show agy; the apps offer it as a task runner once it is proven.
  Executor only in this version.

## 3.0.90 — 6 December 2026
Plan: motors, step 3 (Antigravity CLI), and a bug fix.
- 3.0.89's probe on agy 1.5.25: the workspace hook runs in a headless run and its deny holds with every permission
  granted. Flarmony's guard can be given to each run without touching your settings or the project's folder, so the
  Antigravity adapter will be guarded.
- **`flarmony _agy-tools [--again]`:** records the tool names and arguments the guard will read. A run in a temporary
  folder uses each kind of tool once (list, read, write, edit, search, command); its hook only keeps what it gets and
  lets every call through. The answer is kept in agy's JSON form, with what comes after each call (`PostToolUse`) and
  agy's own record of the run (its transcript). Event: `AGY-TOOLS`. Once per agy version. The
  self-test runs it and also keeps the output of `agy usage` and `agy models`.
- A fix in the maintainer's export of this repository: files git ignores stay out of it (no change for users).

## 3.0.89 — 6 December 2026
Plan: motors, step 3 (Antigravity CLI), first step.
- **`flarmony _agy-probe [--again]`:** checks, in one short run, whether this Antigravity CLI version can carry
  Flarmony's guard per run. It sets up a temporary folder whose `.agents/hooks.json` holds a `PreToolUse` hook that
  denies every tool call. agy runs there headless (`-p`) with every permission granted
  (`--dangerously-skip-permissions`) and is asked to run a harmless `touch` in that folder. It records whether the hook
  ran, whether its deny stopped the call, and whether the hook got the environment Flarmony gave agy. Event:
  `AGY-PROBE`. What the hook got and agy's answer stay in `$STATE/agy_probe.d/`.
- The answer is kept once per agy version. When agy is not logged in, or made no tool call, nothing is kept and it is
  asked again next time. It touches neither your `~/.gemini` settings nor any project's `.agents/` folder. It does not
  run from a mounted view (`FLARMONY_MOUNT_ROOT`).
- The **self-test** runs it (`RESULT agy-hook-probe`) and puts the hook's input and agy's answer beside the results
  (`<id>.agy_hook_in`, `<id>.agy_out`).
- Why: if the hook runs and its deny holds, the Antigravity adapter is guarded like Claude and Codex (the run starts in a
  guarded temporary folder and the project is added with `--add-dir`). If not, it is an unguarded motor that only its
  owner turns on. The adapter follows this answer.

## 3.0.88 — 6 December 2026
Plan: a test fix. A 3.0.74 test asked for two appraisals in the same second and expected the first one to start first.
Two requests in one second are in no fixed order (their ids end in random letters), so the test failed now and then.
The second request now comes a second later. No change in the code.

## 3.0.87 — 5 December 2026
Plan: motors, step 3 (Antigravity CLI), preparation.
- The Mac self-test records the Antigravity CLI (`agy`) when it is installed:
  - its version;
  - whether it takes `--settings` and `--sandbox`;
  - the names in `~/.gemini/antigravity-cli` (never a file that may hold a login).

  Its help is kept beside the results. `agy` is not started for any work.

## 3.0.86 — 5 December 2026
Plan: motors, each with its own usage limit.
- Codex's usage limit now holds only the work on Codex, until the "try again in …" Codex names. Before, it held every
  project, those on Claude too. Claude's limit holds the work on Claude, as before.
- "Start now" clears the hold of that project's motor. `flarmony limit clear` clears both.

## 3.0.85 — 5 December 2026
Plan: motors, running without Claude Code: two gaps that a test with the real CLIs showed. It also brings 3.0.84, which
never went live (two of its new desktop widget tests tapped an ambiguous "Projects"; they now tap the rail's).
- An AI tool installed with npm (`npm install -g @openai/codex`) is a node script. The dispatch job's short PATH may
  hold no node.
  - `init` and `scheduler install` keep the interpreter's folder in a file that no run may write.
  - Flarmony appends that folder to its PATH; it never puts it first.
  - doctor warns when the job may not find the interpreter.
- `EXECUTOR_DEFAULT` and `REVIEWER_DEFAULT` (`claude` or `codex`) set a new project's motors. Codex is used only
  where it is turned on.
- README: a "Codex alone" part.

## 3.0.84 — 5 December 2026
Plan: motors, step 5: choosing each role's motor in the apps.
- Mac app:
  - a project's Settings tab chooses who runs its reviewer (Claude Code or Codex; Codex is offered only with
    `CODEX_REVIEWER=on` for a reviewer on this Mac);
  - Settings lists the AI tools: found, logged in, a guard before each step or not.
- Desktop app (Windows, Linux):
  - each project card chooses who runs its tasks, who reviews it and who audits it; Codex is offered only where it is
    turned on;
  - Settings lists the AI tools.
- `flarmony snapshot` ends with a `@@motors` section. The logins in it are as last checked, so an app reading it every
  few seconds starts no `claude` or `codex`.

## 3.0.83 — 5 December 2026
Plan: motors, step 2: the roles the other way round. Codex can review, Claude can audit, and a Codex run has a write
limit.
- **Claude as the auditor** (`flarmony auditor set claude`, `project set <p> auditor claude`, or in the app): it gets
  the whole input in its prompt and has no tool at all (`--tools ""`, no MCP server, no skill). It runs in an empty
  temporary folder. A Claude Code without those flags is not asked. A model now stays with the AI it was set for.
- **Codex's write profile** (`CODEX_WRITE_SCOPE=required`, the default). A Codex run, executor or reviewer, now gets a
  permission profile:
  - it writes its project and Flarmony's state folder;
  - it only reads the project settings, the guard's files and Flarmony's code;
  - it cannot read the other projects;
  - no approval is asked for anything outside the profile.

  Before this, `--add-dir <state>` let a Codex run write all of the state folder, the project settings included.

  Each Codex version is probed once in temporary folders. A version that does not hold the profile runs nothing.
  `off` keeps the old sandbox.
- **Codex as a project's reviewer** (`project set <p> reviewer codex`):
  - needs `CODEX_REVIEWER=on` (off by default: Codex has no guard before a step);
  - the reviewer must run on this machine;
  - it gets the same prompt, with a note on what differs (CLAUDE.md is its instructions file; no subagents; it writes
    questions and never answers them).

## 3.0.82 — 5 December 2026
Plan: motors, step 1: the AI tool of each role, checked one by one (docs ARCHITECTURE §6).
- `flarmony motors`: lists each AI tool here (`claude`, `codex`) with:
  - whether it was found and is logged in (`claude auth status`, `codex login status`);
  - whether it has a guard before each step;
  - what it can be.
  It also lists each project's executor, reviewer and auditor. `--records` is for apps.
- `flarmony project set <p> executor claude|codex`: the `agent` setting under its role's name. Codex still runs a
  project's tasks only with `CODEX_EXECUTOR=on`. A run can no longer change its own project's executor.
- doctor, health, `init` and `project add` check every tool a role needs on this machine, not only Claude Code: a
  project on Codex with no `codex`, or not logged in, is an error. Claude Code's sandbox tools are checked only where
  Claude Code has a role.
- `init` installs the dispatch job with Codex alone too and says what is left. The reviewer still needs Claude Code;
  a Codex reviewer is the next step.

## 3.0.81 — 5 December 2026
Plan: Windows step 4: the desktop app's other pages.
- Projects (state, newest task report, on/off), Events, the weekly audit (its own page: good, ok, bad), Settings
  (language, a notification when a question comes in, start at login, the WSL distribution on Windows).
- "Add" on the rail adds a project; "Answer" on a project opens that project's questions; what waits on you is one
  line per project.

## 3.0.80 — 5 December 2026
Plan: Windows step 3, second part.
- The desktop app keeps an icon in the tray: closing the window hides it (questions keep coming in), the icon opens it,
  its menu quits; the tooltip says how many questions are open.
- CI (`.github/workflows/desktop.yml`): on each release tag, analysis, tests and a build on Windows and Linux; the
  Windows build is kept as an artifact.

## 3.0.79 — 5 December 2026
Plan: Windows step 3, first part: the desktop app (Flutter).
- `desktop/`: a Flutter app for Windows (through WSL) and Linux that reads one `flarmony snapshot` every 15 seconds.
  The overview (what waits on you, then each project and its state) and the questions page (the header stays in place;
  an option fills the answer box and sends nothing; only Send sends; a question that comes in never changes the page).
  Contract tests read what the CLI printed in its own test run; widget tests hold the questions rules. The platform
  folders are generated with `flutter create` (desktop/README.md). Not yet: the tray icon, notifications, the other
  pages.

## 3.0.78 — 5 December 2026
Plan: Windows step 2 (one call for what an app reads) and keeping WSL up while work goes. It also brings 3.0.77,
which was not released on its own (a test raced on a fast machine).
- `flarmony snapshot`: brief, the projects, their progress, the last 200 events and the questions in one call, in
  sections opened by `@@<name>` lines and closed by `@@end`. The Mac app reads it instead of 4 + one per project commands
  every 15 seconds, and falls back to them when the output is cut off.
- WSL: the Windows task also starts `flarmony _wsl-hold`, which keeps the distribution up while a run or a reviewer goes
  and `WSL_HOLD_IDLE_SEC` (300) after: WSL stops a distribution that has no session, and background runs are none.

## 3.0.77 — 5 December 2026
Plan: Windows step 1 (the core in WSL 2) and what a clean install on a new Ubuntu showed: doctor said "0 errors" while
nothing could run.
- WSL 2 (experimental): the dispatch job is a Windows scheduled task that starts WSL with no window (systemd services do
  not keep WSL running); Windows is kept awake while a task runs; sessions open in Windows Terminal; WSL 1 is an error
  (no sandbox); projects under `/mnt/c` get a warning.
- No silent waiting: doctor, init's "left to do", `project add` ("NOT YET: …") and the hourly health (the app, the digest)
  say when Claude Code is missing, not logged in, or its login ends within 7 days; when the sandbox tools (bubblewrap,
  socat) are missing on Linux; when the dispatch job is not installed, not running, or has not run lately. A run that
  stops with a nonzero exit says why in its event (`why=sandbox-unavailable`, `not-logged-in`, …).
- A dispatch job counts as installed only when it runs. `init` puts a `flarmony` launcher in `~/.local/bin` and says the
  PATH line when that folder is not on the PATH. The install command downloads to a file first (a failed download
  stops). No backup push to the public repository the install came from.
- A new install without a policy.conf or a self-test gets a note, not a warning.
- README: Linux and WSL requirements, installing on Windows.

## 3.0.76 — 5 December 2026
Plan: the first public release.
- A reviewer turn whose review says there is nothing to do starts no Claude session (`REVIEWER_SKIP_EMPTY=on`,
  `REVIEWER-SKIPPED`); the dispatch's "the executor ran dry" start only when the reviewer would find work. After a run
  that found nothing new, the next turns are quick while what it read (backlog, decisions, questions, inbox, the last
  commit) stays the same; the daily full run still comes, for reviewers on this machine too.
- Codex's appraisal of a project: nine criteria (`rollout/project_ruler.md`), from the project's Settings tab or every
  7, 14 or 30 days at night; a read-only copy of the project without files that may hold secrets or data.
- Per-project weekly auditor (the owner, Codex with a model, or off).
- Install: `install.sh --app` builds and opens the app; `tools/update.sh` stages the newest release tag for its
  self-test; `policy.conf.example`; user settings and generated files are untracked.
- The digest no longer prints an error line when no question is visible.
