# Task <ID> — Move <name> to the Flarmony folder names
Written by: <run_id>

<owner>, 26 Nov 2026: cc-sched is now called Flarmony, and its folders have names of their own. The scheduler is
`~/flarmony/bin/flarmony`, its state `~/.flarmony-state`, and each project's reports folder is `<reports>` (was
`.cc-reports`; `.flarmony` for a few hours on 26 Nov 2026). The old paths (`~/cc-sched/bin/cc-sched`, `~/.cc-locks`,
`~/.flarmony`) still work as links until every project has moved; this task moves this project's side, in one commit.
Nothing here touches production, the app's own code or the project's own rules: only the Flarmony section of CLAUDE.md
and the files that name the old folders.

The old reports folders are `.cc-reports` and `.flarmony` (whichever exist here). The old names to replace: cc-sched
and CCSched, `~/cc-sched/bin/cc-sched`, the state paths `~/.cc-locks` and `~/.flarmony` (`~/flarmony`, without the dot,
is the scheduler and stays), and `.cc-reports` or `.flarmony` used as the reports folder.

## Steps
1. Reports folder: if `<reports>` does not exist, `mv` the old folder to `<reports>` (`.flarmony` when both old ones
   exist). Then, for each old folder still there, move every file and folder it has that `<reports>` lacks into
   `<reports>` with `mv`, and remove it once it is empty. A file that is in both stays where it is: list it under
   Ask <owner> and leave that old folder. This also moves this task's own taken prompt; that is expected.
2. In every prompt in `<reports>/queue/` (and `<reports>/next_prompt.md` if it exists): first change `~/.cc-locks/` and
   `~/.flarmony/` to `~/.flarmony-state/`, then `.cc-reports/` and `.flarmony/` to `<reports>/`.
3. `.gitignore`: change every `.cc-reports` or `.flarmony` entry to `<reports>` and keep its meaning (an ignored folder
   stays ignored, `!/.cc-reports/` becomes `!/<reports>/`). If there is no such entry, leave `.gitignore` as it is.
4. CLAUDE.md: replace the whole section whose heading starts with "## Executor scheduling and the heavy-step lock"
   (down to the next `## ` heading) with the whole of `~/flarmony/rollout/<name>/CLAUDE_section.md`. Elsewhere in
   CLAUDE.md change only lines that name an old name, to the new one.
5. `grep -rInE 'cc-sched|cc-locks|cc-reports|CCSched|\.flarmony([^-]|$)' . --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=build --exclude-dir=.dart_tool`:
   change each hit in this project's own scripts and docs (for example a `heavy_lock.sh` that calls
   `~/cc-sched/bin/cc-sched`, or `<reports>/HANDOFF_reviewer.md`) to `~/flarmony/bin/flarmony`, `~/.flarmony-state`
   and `<reports>`. Leave history as it was written: <decfile>, review_notes.md, earlier task reports and taken
   prompts.
6. Stage exactly these changes: `git add -A -- <reports> .gitignore CLAUDE.md` and the files from step 5, plus
   `git add -A` on each old reports folder git tracked (`git ls-files .cc-reports .flarmony` lists them). Commit
   "Flarmony: current folder names". No push unless CLAUDE.md already allows pushes.
7. `~/flarmony/bin/flarmony doctor` and copy its lines for <name> into the report.

## Done when
- `<reports>` holds everything the old folders held, and neither `.cc-reports` nor `.flarmony` is left (or Ask <owner>
  lists the files that kept one).
- CLAUDE.md, `.gitignore` and the project's own scripts name only `~/flarmony`, `~/.flarmony-state` and `<reports>`
  (history files excepted).
- doctor prints neither "still on the old name" nor "CLAUDE.md still names the old folders" for <name>.
- One commit with only these changes.

## Report
`<reports>/task_<ID>.md` (in the new folder): Status line, append-only Progress with times from `date -u`, the files
changed in step 5, the doctor lines, Ask <owner>.

# end of prompt
