# Changelog

Releases of the public repository. Each is a tag `v<version>`; `tools/update.sh` installs the newest. Flarmony was
developed privately before its first public release; its earlier history is not part of this repository.

## 3.0.146 — 2 January 2027
Plan: the hunt for defects, parts 4 to 15 of 30: 325 findings read against the code, 256 fixed; the most serious ones of the app too.
- Stop everything also stops reviewers on this machine, and resume brings back a Hold you had set. A run cannot stop, resume, set the
  budget or ask for a revert. The app says a run "is being stopped" until it has ended.
- Background work (tests, audits, readings, previews, app builds) is known by its process id and start time; only time the machine was
  awake counts for its limit; a hung audit ends after two hours.
- The test gate belongs to one attempt of a task: a second attempt no longer takes the first one's "passed". A test command that
  cannot be read holds the queue. On Linux it runs in your login shell.
- Protected files and secrets: names with spaces, renames, merges, files git calls binary and percent-encoded passwords are seen; a
  commit that could not be scanned is not clean.
- The nightly push: an answer given for another address does not count; a GitHub that does not answer is asked again.
- The guard: rewriting your answers away, quoted `git -C`, several pushes in one command, `--mirror`, `--delete`, symlinks, `cp -t`,
  `xargs docker`, bracket patterns and what follows a string of several lines are caught; `app` next to `app-web`, `command -v killall` and `./README.md` are not blocked by
  mistake. Only `GUARD=off` turns it off, and a rule that cannot be read is named.
- Audits: a conditional answer is not a rating; a rating that could not be written is not called saved; one that waits over a week stays
  in the queue.
- Settings that cannot be read hold the queue and say so. "No limit" lifts a shared daily cap. Hours like 9-9, which hold no hour, are
  refused. Each tool keeps its own model.
- Revert asks for exactly the commits you confirmed. A backup never goes to a public repository. macOS's Keychain question is waited for a
  minute at most.
- The app: changing an answer never replaces one you gave in a chat meanwhile (`asks answer --over`); what you write while a message is
  being sent stays; a lesson that could not be saved stays in its box; a project that works in a Terminal session is not removed.

## 3.0.145 — 2 January 2027
Plan: a project's name as its owner wrote it.
- The app shows a project by the name you typed: "Top Çizimi", not `top_cizimi`. The folder, the commands and the log go by the short
  one (macOS takes "Test" and "test" for one file).
- It can be changed for a project that is there: its Settings, "Shown name", or `flarmony project set <project> title "<name>"`
  (`-`: the short name again). `project add` and `project new` take `--title`; it is the last field of `project list`.
- A folder picked for an existing project puts its own name in the name field.

## 3.0.144 — 1 January 2027
Plan: the first install on a Mac with Codex alone, by someone new to Flarmony: what stood in the way.
- Codex can commit. Codex keeps a project's `.git` closed unless a profile opens it, and Flarmony's did not: no task on Codex could
  commit, its work was turned back, and the reviewer asked the owner about git. `.git` and the temp folders are open now; git's
  config and hooks stay closed. Each Codex version is tried once (`CODEX-WRITESCOPE git=`). Codex starts in a folder without git too.
- Flarmony does its own git steps when a project is added (the reports folder kept out of git, its section in CLAUDE.md, that file
  committed alone), before the reviewer's first run. Where git knows no name, commits carry the owner's. The reviewer never asks
  about git, sandboxes or folders.
- GitHub only when you want it: a project with no GitHub remote gets no CI setup, and nobody brings up GitHub or pushing there.
- Folders macOS keeps from background jobs (Documents, Desktop, Downloads, iCloud Drive, other disks): the dispatch job no longer
  takes what it cannot read for "nothing there". It leaves such a project alone and says so once; the app, while it is open, runs
  its work (`dispatch --app`). The app says so when such a folder is picked.
- An answer or a message that comes while the reviewer runs starts its next run as soon as that one ends. A run that ended without
  saying so no longer counts as going for 45 minutes. A reviewer starts at once when a project is added in the app.
- The limit card and the pilot follow the tool that does the work: Codex's 5-hour and weekly limits where projects work on Codex
  (`CODEX_LIMIT_SEC`), Claude's where they work on Claude Code. Claude's reading is turned on with a button (`quota on`).
- One language: the one picked in the app is also that of the questions, replies and digests (`flarmony language`). A message is
  answered in the language it was written in. A new install on a Turkish machine starts in Turkish.
- First steps: with no project the app shows what to do. `project prompt` (and "Copy the text") gives a prompt for a chat of Claude
  Code or Codex that sets a project up with you and records your answers. A project that is being set up says so.
- The first questions of a new project come at once, until a first task of it ends well; they used to wait for the question hours
  (`ASK_WINDOWS`, 9 and 18).
- A question with nothing to choose between has only the field to write in. A project's name may be written as you like.

## 3.0.143 — 1 January 2027
Plan: the hunt for defects goes on: headless runs, sessions, the reviewer's files, the queue, the questions page and the timeline.
- Questions: an answer that is written and not sent stays when its card leaves the page; the box is closed while it is sent; a
  card that is out of date does not write over an answer given elsewhere (`asks answer --was`). A new answer replaces the whole
  of the old one. Two questions with one number are never both answered. An answer whose author is not known does not start the
  work that waits for it, and the page asks who decided. Bold or Turkish risk words, short headings, options with an empty line
  between them and a pipe in a text are read as they are meant.
- Messages: a run cannot write one in the owner's name. `msg answers` takes only words that stand in the message, or the one
  option whose letter it names. New `msg read`: the reviewer takes a message in under the inbox's lock.
- Stop means stopped: a run that does not end is killed with all it started a minute later; `halt` does not count it as stopped
  before that, and no audit, second opinion or appraisal starts meanwhile. A process id that another program has now is not a run.
- The queue: `# depends:` ids in Markdown, with a Windows line end, or in a circle are seen; a second try under the same id
  waits for its own review; ids such as `MY-APP12` count on; a log that cannot be read is not "no task today"; a disk without hard
  links works; a P1 that waits in the queue counts when a slot is free.
- Limits and the network: a report that speaks of a limit is no limit, a local server that is down is no outage, and "Start now"
  lifts only its own tool's hold.
- File locks: two writers could be in at once, a few times in a thousand under load (since 3.0.141: a lock made right after
  another was given back was moved away as the old one).
- A run does not start when its record or its prompt cannot be written. One whose end was cut off is closed.
- Sessions: a stale session file never points at another project's Claude; a restart asked for with no session running is
  refused; the window knows this install's folders.
- The timeline keeps its last chart when a read fails, shows waits that were given up and locks that were taken over, and its days
  stay right across a clock change. The app's settings file is written whole.

## 3.0.142 — 31 December 2026
Plan: what is left of Codex's limits is the owner's.
- Since December 2026 ChatGPT and Codex draw on one allowance, so a long Codex reading that Flarmony starts by itself can
  leave its owner without either. Before it starts one, Flarmony now asks Codex what is left (`codex app-server`,
  `account/rateLimits/read`; it uses nothing up): a project's appraisal needs 70% of the 5-hour and 50% of the weekly limit
  free, a task's audit 20% of both (`CODEX_READ_FREE_5H`, `CODEX_READ_FREE_WEEK`, `CODEX_AUDIT_FREE`; 0 never asks). Without
  room the work waits, says so once with the percentages (`APPRAISE-WAIT reason=room`, `AUDIT-WAIT`) and looks again every
  half hour. When Codex does not say, one appraisal in 5 hours. A project whose executor or reviewer is Codex is not held.
- What Flarmony renamed out of the way is cleared by its exact pattern, never another file with ".gone." in its name.

## 3.0.141 — 31 December 2026
Plan: the first part of a hunt for defects through all of the code: the core (locks, tasks, projects, the dispatch job).
- A second answer from a chat no longer fails: a chat that may not delete on this machine could not give its lock back. Nor
  does it take the lock of a process it cannot see.
- "Start now" and the dispatch job in the same second start a prompt once, not twice.
- The heavy lock: the time the machine slept does not make a running step's lock stale; a release, a refresh and a takeover
  take turns; a cancelled step gives the lock back when everything it started has ended.
- `task done` said twice counts once, a late end of an older task does not close the newer one, and "Done" does not go past
  the test gate. `task start` says HOLD when it could not be written, after "stop everything" and in a trial mode.
- A full disk does not turn the budget from "stop" to "normal"; a `policy.conf` that cannot be read starts nothing.
- `project add`: a relative path is kept whole, a link to a project's folder is that folder, and another project's reports
  folder, a line end in a value and a broken port range are refused. A running project is stopped before it is removed.
- The dispatch job follows a changed interval or a moved folder; spaces, `&` and `%` in paths work; a job that could not be
  removed is not said to be. Windows: each distribution has its own launcher, a disabled task is seen in every language.
- An option without its value ends the command instead of looping; `--wait 2s` takes two seconds; `010m` is ten minutes.

## 3.0.140 — 31 December 2026
Plan: stopped means stopped, none means none (the second round of the hunt for defects).
- "Stop everything" also stops a run that is just starting: it waits for its process, and names the project when it could
  not stop one (the next dispatch does). A run that comes to its start after the stop does not start.
- `# depends: none` (or "yok", "-", a remark in brackets) waits for nothing: the prompt used to wait for a task named "none".
- The scan for secrets counts as clean only when every step of it finished.
- The guard no longer takes a member of a value in a script's text (`super.key`, `e.key`, `entry.key`) for a key file.
  `server.key`, and any such file that is there, stay protected.
- A project whose settings cannot be read starts nothing until they can: its trial mode, hours or cap may be in there.
- An appraisal that was asked for is asked for again when the machine slept or went off while it was made ready.
- Your answer to a permission or an audit question is read as words: letters outside ASCII are letters ("amaç" is not
  "ama"), capitals count. One that names none of the choices opens the question again and says so; it stayed answered and
  nothing happened.
- `stats` counts only tasks that ended "done" as done. The app no longer says that every reviewer runs in Claude's cloud.

## 3.0.139 — 30 December 2026
Plan: nothing is confirmed that was not written (what a hunt for defects through the code found).
- A setting that could not be written (another process held its file, or it cannot be written) says so and the old one
  stands: project settings, the auditor, the pilot, the reviewer's place, the mode and "stop everything". They said "saved".
- Reordering a queue never hides a prompt when it stops half way, does not run beside a promotion, and keeps the order from
  ten prompts on.
- A message to the reviewer takes the lock its replies take: a reply saved in the same moment could erase it. The project
  list has one writer at a time too: a priority set while a project was added could drop the new project.
- A state file that cannot be read is not rewritten with one key. An audit's question counts as closed, and a permission as
  granted, only once that is in the file.
- Codex's usage limit is recognized in its newer words ("try again at Dec 31st, 2026 3:50 AM"). An audit or an appraisal
  that meets a usage limit waits for it instead of failing for good, and the log says so.
- `install.sh --to` puts a link at `~/flarmony`, where the app and the projects' rules look. The app keeps the numbers it
  read last when a read fails, and says so. The Windows setup (0.4.3) says "no problems" only when its check finished.

## 3.0.138 — 30 December 2026
Plan: half a letter in a file stops nothing, and Flarmony writes none.
- An auditor's reasons longer than the limit could be cut inside a letter that takes two bytes. In the app's UTF-8 locale
  the Mac's awk ends at such a byte, so no answer to that project's questions could be saved and the question itself was
  not shown. Flarmony now runs in the same locale (none) whoever starts it, as its scheduler always did, and reads past it.
  The command of a heavy step (`flarmony run`) gets its caller's locale back.
- Free text is shortened between letters everywhere; an auditor's long reasons end with a sentence and say they were cut.
- A question that could not be closed in its file is no longer logged as closed: it is tried again.

## 3.0.137 — 30 December 2026
Plan: nothing goes wrong at the first step on a new Mac.
- `install.sh --app` puts in the release's ready app on every Mac. One with Flutter but without Xcode or CocoaPods used to
  try a build, fail and end without the app. It is built only where there is no ready one and all three are there, or with
  `build-macos.sh … --build`.
- An app that cannot be downloaded just then is brought by the dispatch job later and opened (`flarmony app` says
  "wanted"); an update whose download broke off is tried again, not given up for that release.
- The repository's main moves to a release only when its Mac app is on the GitHub Release.
- install.sh waits for Apple's Command Line Tools and goes on by itself; a git that does not run (Xcode's license) is
  named, with its own words.
- `install.yml`, started by hand, runs the README's command on a clean Mac at GitHub.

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

---

Older releases, 3.0.76 to 3.0.99: [docs/CHANGELOG-3.0.76-3.0.99.md](docs/CHANGELOG-3.0.76-3.0.99.md).
