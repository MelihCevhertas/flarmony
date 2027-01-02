# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). help.

doctor_own_files() {  # the files this machine rewrites itself, named (3.0.10): a generated one must be what flarmony writes
  local f p t g own=""
  # only a tree that is a repository of its own: a tested copy inside ~/flarmony (.next) reads the parent's changes and
  # compared the live tree's prompts with its own release copies (3.0.49, the Mac's self-test of 3.0.48: three WARNs)
  [ "$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null)" = "$(cd "$ROOT" 2>/dev/null && pwd -P)" ] || return 0
  for f in $(git -C "$ROOT" status --porcelain --untracked-files=no 2>/dev/null | sed -n -E 's/^ M (projects\.conf|rollout\/[^/]+\/[^/]+)$/\1/p'); do
    case "$f" in
      rollout/*/CLAUDE_section.md|rollout/*/prompt_join.md|rollout/*/reviewer_prompt.md)
        p="${f#rollout/}"; p="${p%%/*}"
        if [ -n "${FLARMONY_MOUNT_ROOT:-}" ] || ! proj_get "$p" 1 > /dev/null 2>&1; then own="$own $f"; continue; fi
        # written again from the templates into a scratch folder, with this machine's projects.conf
        t="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-doc.XXXXXX")" || continue
        cp "$PROJECTS" "$t/projects.conf" 2>/dev/null
        mkdir -p "$t/state/guard"; cp "$STATE/guard/owner.conf" "$t/state/guard/" 2>/dev/null   # the owner's language (3.0.144)
        cp "$CONF_DIR/policy.conf" "$t/policy.conf" 2>/dev/null   # its labels too (3.0.48: REVIEWER_LABELS made a false WARN)
        FLARMONY_CONF_DIR="$t" FLARMONY_STATE_DIR="$t/state" "$SELF" project files "$p" > /dev/null 2>&1
        g="$t/rollout/$p/${f##*/}"
        if [ -f "$g" ] && cmp -s "$g" "$ROOT/$f"; then own="$own $f"
        else wrn "release: $f is not what flarmony writes (a hand edit? flarmony project files $p writes it again)"; fi
        rm -rf "$t" ;;
      *) own="$own $f" ;;
    esac
  done
  [ -z "$own" ] || inf "release: this machine's own files (kept across releases):$own"
  return 0
}
cmd_doctor() {
  local err=0 warn=0 p path r o pw bl
  ok() { echo "OK    $*"; }
  bad() { echo "ERROR $*"; err=$(( err + 1 )); }
  wrn() { echo "WARN  $*"; warn=$(( warn + 1 )); }
  offnote() { echo "INFO  $* (the project is off: it waits until it is turned on)"; }
  inf() { echo "INFO  $*"; }
  if [ -f "$PROJECTS" ]; then ok "projects: $PROJECTS"; else bad "missing $PROJECTS"; fi
  # a new install has none: the built-in defaults are a setup, not a fault (W1: a WARN on every new machine)
  if [ -f "$CONF_DIR/policy.conf" ]; then ok "policy: $CONF_DIR/policy.conf"; else inf "policy: none, the built-in defaults (start from $ROOT/policy.conf.example)"; fi
  # a mounted view writes there but may not delete (3.0.32: it reported "not writable" and left .doctor.9 behind)
  if [ -n "${FLARMONY_MOUNT_ROOT:-}" ]; then inf "state dir: $STATE (a mounted view: writing is checked by the Mac's own doctor)"
  elif mkdir -p "$STATE" 2>/dev/null && mkdir "$STATE/.doctor.$$" 2>/dev/null && rmdir "$STATE/.doctor.$$"; then ok "state dir writable: $STATE"
  else bad "state dir not writable: $STATE"; fi
  doctor_loop   # claude, its login, the sandbox tools, the dispatch job: the loop can run here (W1)
  for p in $(proj_names); do
    case "$p" in *[!a-z0-9_-]*|"") bad "project name '$p': use a-z 0-9 _ -" ;; esac
    is_num "$(proj_get "$p" 2)" || bad "$p: prio '$(proj_get "$p" 2)' is not a number"
    path="$(proj_path "$p")"; r="$(rep_name "$p")"
    # its own --settings in headless_args.txt would leave Flarmony's guard out of its runs (3.0.11)
    [ "$(agent_of "$p")" != claude ] || [ "$GUARD" != on ] || case " $(head -n 1 "$CONF_DIR/rollout/$p/headless_args.txt" 2>/dev/null) " in
      *" --settings "*) wrn "$p: rollout/$p/headless_args.txt has --settings: its runs are not started (it would leave Flarmony's guard out)" ;;
    esac
    # on Codex (the owner's choice for the project, 3.0.99): no check before a step, said, not refused
    if [ "$(agent_of "$p")" = codex ] && [ "$p" != drill ]; then
      wrn "$p: its tasks run on Codex: nothing checks a step before it runs (protected files); its write profile keeps it to $p and the state"
    fi
    # on the Antigravity CLI (M3): a run starts only on an agy whose guard was proven, never in Claude Code's sandbox
    if [ "$(agent_of "$p")" = agy ]; then
      case "$(agy_state)" in
        ready) if sandbox_on "$p"; then wrn "$p: its tasks run on agy, but it is set to Claude Code's sandbox (project set $p sandbox on), which agy runs do not have: none starts"
               else ok "$p: its tasks run on agy, with Flarmony's guard in its hook"; fi ;;
        unproven) wrn "$p: its tasks run on agy, but no run starts until agy's guard is proven here: $(agy_guard_line 2> /dev/null || echo "no probe for this version"): flarmony _agy-probe --again" ;;
        *) bad "$p: its tasks run on agy, which is not found here: $(motor_install_hint agy)" ;;
      esac
    fi
    projset_unread "$p" && bad "$p: its settings cannot be read ($STATE/projset/$p): no new task starts until they can"
    if [ -d "$path" ]; then
      # a project that is off (3.0.7): no executor and no reviewer runs there, so its leftovers wait for it to be
      # turned on (its migration task and cleanups run then): noted, not counted as warnings
      pw=wrn; [ "$(mode_of "$p" 2>/dev/null)" = off ] && pw=offnote
      if [ -d "$path/$r" ]; then ok "$p: $path/$r"; else $pw "$p: no $path/$r yet"; fi
      rep_old "$r" && $pw "$p: still on the old name ($r): its migration task has not run yet"
      for o in "$REPORTS_20" "$OLD_REPORTS"; do
        [ "$o" != "$r" ] && [ -d "$path/$o" ] && $pw "$p: both $r and $o exist: move what is left in $o"
      done
      claude_md_old "$path" && $pw "$p: CLAUDE.md still names the old folders (cc-sched, ~/.flarmony or .flarmony)"
    elif [ -n "${FLARMONY_MOUNT_ROOT:-}" ]; then
      echo "INFO  $p: not connected to this view ($path): the Mac's own doctor checks it (selftest RESULT|doctor)"
    else wrn "$p: path not found: $path"; fi
  done
  # CI records (3.0.60): the origin each names, and gh to read the runs (the Mac's own doctor)
  local cip="" c
  if [ -z "${FLARMONY_MOUNT_ROOT:-}" ]; then
    for p in $(proj_names); do
      c="$(ci_conf "$p")"; [ -n "$c" ] || continue
      cip="$cip $p"
      ci_remote_ok "$(proj_path "$p")" "${c%% *}" || wrn "$p: its origin is not github.com/${c%% *} (its CI record): the nightly push skips it"
    done
    if [ -n "$cip" ]; then
      if gh_bin > /dev/null; then ok "ci:$cip (gh: $(gh_bin))"
      else wrn "ci:$cip, but gh is not installed: their CI runs cannot be read (brew install gh, then gh auth login)"; fi
    fi
  fi
  local ce=""; [ -f "$PROJECTS" ] && ce="$(conf_errors "$PROJECTS")"
  if [ -n "$ce" ]; then printf '%s\n' "$ce"; err=$(( err + $(printf '%s\n' "$ce" | wc -l) )); else ok "names, devices and ports do not overlap"; fi
  # the release this Mac runs (2.5.1): a tagged commit, no local edits, a recent passing self-test, a recent backup
  # a tested release copy (.next, its .sha) sits inside the live repo: git would answer for the live tree (3.0.5)
  if [ -f "$ROOT/.sha" ] && [ "$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null)" != "$(cd "$ROOT" && pwd -P)" ]; then
    ok "release: a tested copy of $(head -n 1 "$ROOT/.sha") (not the live tree)"
  elif git -C "$ROOT" rev-parse HEAD > /dev/null 2>&1; then
    r="$(git -C "$ROOT" describe --tags --exact-match HEAD 2>/dev/null)"
    if [ -n "$r" ]; then ok "release: $r ($(git -C "$ROOT" rev-parse --short=10 HEAD))"
    else wrn "release: $(git -C "$ROOT" rev-parse --short=10 HEAD) is no tagged release (tools/release.sh makes one)"; fi
    # what this machine rewrites itself (projects.conf, generated rollout/<p>/ files) is its live data: releases and
    # rollbacks keep it (3.0.5); only other changed files are edits by hand
    o="$(git -C "$ROOT" status --porcelain --untracked-files=no 2>/dev/null | grep -v -E '^ M (projects\.conf|rollout/[^/]+/[^/]+)$' | sed 's/^...//' | head -n 3 | tr '\n' ' ')"
    if [ -z "$o" ]; then ok "release: no local edits"
    else wrn "release: changed by hand in $ROOT: ${o% } (a release refuses them: commit or undo)"; fi
    doctor_own_files
    # the VERSION line names the release the tag says (3.0.5; a tree with edits is a release being made)
    r="$(git -C "$ROOT" describe --tags --exact-match HEAD 2>/dev/null)"
    if [ -z "$o" ] && [ -n "$r" ] && [ "v$VERSION" != "$r" ]; then bad "release: VERSION=$VERSION but the tag is $r"; fi
    if backup_remote > /dev/null; then
      # 3.0.16: the last try decides ("pushed 21m ago" while the push after it had failed)
      bl="$(grep -E ' BACKUP-(PUSH|SETUP|FAILED) ' "$LOG" 2>/dev/null | tail -n 1)"
      r="$(grep -E ' BACKUP-(PUSH|SETUP) ' "$LOG" 2>/dev/null | tail -n 1 | sed 's/.* t=\([0-9]*\) .*/\1/')"
      if printf '%s' "$bl" | grep -q ' BACKUP-FAILED '; then
        wrn "backup: the last push failed ($(printf '%s' "$bl" | sed -n 's/.* reason=//p' | cut -c1-100)); the one before: $(if is_num "$r"; then echo "$(fmt_dur $(( $(now) - r ))) ago"; else echo none; fi)"
      elif is_num "$r" && [ $(( $(now) - r )) -lt 604800 ]; then ok "backup: pushed $(fmt_dur $(( $(now) - r ))) ago"
      else wrn "backup: no push for 7 days (flarmony backup request)"; fi
    fi
  else wrn "release: $ROOT is no git repo"; fi
  # Codex's read-only runs: their folder only, or the whole disk and why (3.0.55)
  r="$(codex_read_status)"
  case "$r" in ok\ *) ok "${r#ok }" ;; wrn\ *) wrn "${r#wrn }" ;; inf\ *) inf "${r#inf }" ;; esac
  # and the ones that write (M2): their project and the state, never the project settings
  r="$(codex_write_status)"
  case "$r" in ok\ *) ok "${r#ok }" ;; wrn\ *) wrn "${r#wrn }" ;; inf\ *) inf "${r#inf }" ;; esac
  # the app the owner built (3.0.10): from which release and commit (3.0.35); the dispatch rebuilds it after a release
  r="$(app_status)"
  case "$r" in
    current:*", no tag v"*|current:*", not tag v"*|behind:*", no tag v"*|behind:*", not tag v"*) wrn "app: ${r#*: } (3.0.48: a bundle that is no tagged release)" ;;
    behind:*"(no commit"*) wrn "app: ${r#*: } (3.0.51: a bundle with no commit cannot be checked against a tag)" ;;
    current:*) ok "app: ${r#current: }" ;;
    failed:*|stale:*|closed:*) wrn "app: ${r#*: }" ;;
    none:*) ;;
    *) inf "app: $r" ;;
  esac
  # the live tree's last test: a self-test of it, or the .next test of the release that went live (DEPLOY)
  r="$(awk '$3 == "SELFTEST-END" && / target=\. / { l = $0 } $3 == "DEPLOY" { l = $1 " " $2 " DEPLOY rc=0" } $3 == "ROLLBACK" { l = "" } END { print l }' "$LOG" 2>/dev/null)"
  if [ -z "$r" ]; then inf "self-test: none yet on $(plat_machine) (flarmony selftest request runs the tests here; tools/update.sh asks for one)"
  elif printf '%s\n' "$r" | grep -q ' rc=0$'; then
    o="$(printf '%s' "$r" | sed 's/.* t=\([0-9]*\) .*/\1/')"
    if is_num "$o" && [ $(( $(now) - o )) -lt 604800 ]; then ok "self-test: passed $(fmt_dur $(( $(now) - o ))) ago"
    else wrn "self-test: last passed over 7 days ago (flarmony selftest request)"; fi
  else bad "self-test: the last one on $(plat_machine) failed (flarmony selftest status)"; fi
  r="$(config_errors)"
  if [ -n "$r" ]; then printf '%s\n' "$r"; err=$(( err + $(printf '%s\n' "$r" | grep -c .) )); else ok "settings: every policy.conf line is a known setting of the right kind"; fi
  if [ -d "$LOCK" ]; then
    p="$(field project "$(lock_line)")"
    need_proj "$p" 2>/dev/null || wrn "heavy lock held by unregistered project: $(lock_line)"
    lock_stale && wrn "heavy lock is stale: $(lock_line)"
  fi
  [ -d "$TAKEOVER" ] && [ "$(age "$TAKEOVER")" -gt 120 ] && wrn "leftover $TAKEOVER (removed by the next takeover)"
  if [ "$STATE" = "$OLD_STATE" ] || [ "$STATE" = "$STATE_20" ]; then wrn "state still in $STATE: run flarmony migrate"; fi
  if [ -L "$OLD_REPO" ] || [ -L "$OLD_STATE" ] || [ -L "$STATE_20" ]; then
    ok "old names kept as links ($(old_links)): flarmony migrate --finish removes them once no project uses them"
  fi
  echo "doctor: $err error(s), $warn warning(s)"
  [ "$err" = 0 ]
}

usage() {
  cat <<'EOF'
flarmony — scheduler for the Claude Code executors on this Mac or Linux machine (WSL 2 on Windows) (README.md)

Executor, every watch-cron tick:
  tick <project>                         one line: TAKE | IDLE | HOLD | PAUSED | CONTINUE, interval=<min> [note=…]
  task start <project> <task> [--prio N] before taking next_prompt.md (STARTED, or HOLD exit 1)
  task done  <project> <task> [--status S]

Heavy steps (one at a time on this Mac, queue order: priority, then arrival; 60 min waiting goes first):
  run <project> <task> <step> [--wait D] [--prio N] [--max D] -- <command…>
                                         wait, hold, refresh, release (also on failure); exit = the command's,
                                         75 = not acquired within --wait (command not run, queue place kept)
  acquire <project> <task> <step> [--wait D] [--prio N] [--max D]
                                         ACQUIRED / STALE-TAKEN <old owner> + token=… (exit 0);
                                         held: owner line + QUEUED position=N (exit 1)
  refresh <project> [--token T]          at least every 10 minutes while holding; refused after --max (OVERDUE)
  release <project> [--token T]
  lock                                   owner line or FREE
  D = N minutes, or Ns / Nm / Nh. Defaults: --wait 20, --max 90.

Things left running after a step:
  resident add <project> <what> --until D [--note TEXT] | resident rm <project> <what> | resident list

Modes (per project) and headless runs:
  mode <project> [interactive|headless|off]
                                         interactive: a Claude Code session with the tick cron (default)
                                         headless: `flarmony dispatch` starts `claude -p` per prompt; off: no new work
  dispatch [--now <project>]             start headless runs where a prompt is ready (launchd calls it every 2 min)
  stop <project>                         end the project's headless run
  session <project> [status|open|restart|stop]
                                         the interactive session (start_session.command loop): open = a terminal
                                         window with it (macOS Terminal, Windows Terminal on WSL); restart = a fresh
                                         session at its first idle moment; also every SESSION_MAX_HOURS hours; in
                                         headless/off mode dispatch ends it at its first idle moment
  term status|events|log <file>          a terminal window that watches the live status, the event log or a log
  scheduler install|uninstall|status     the dispatch job: a launchd agent (macOS) or a systemd user timer (Linux)
  launchd install|uninstall|status       the same, always launchd (macOS)
  platform                               what this machine uses: P|os, P|scheduler, P|secrets, P|awake, P|app
  init [--no-scheduler] [--no-agents] [--app]
                                         a new machine: state folder, claude, the dispatch job, doctor, the subagents
                                         of agents/ if this folder has one (Flarmony ships none: yours go in
                                         ~/.claude/agents); with --app the app built and opened (install.sh clones
                                         the repo and runs it)
  project args <name> [--set FLAGS]      claude flags of its headless runs (default: --permission-mode auto
                                         --permission-prompts none)
  project ci <name> [--set <owner/repo> [BRANCH] [WORKFLOW] | --clear | --allow <commit>]
                                         its GitHub repository (3.0.60): Flarmony pushes its last tested commit once a
                                         night and reads the run of .github/workflows/WORKFLOW (ci.yml) with gh

Reviewer (also from a cloud session through bin/flarmony-mnt):
  review <project>                       facts + verdict: ANSWERS | GATE-FAILED | CI-FAILED | REVIEW | WRITE-NEXT room=N | WAIT | IDLE | PAUSED | OFF
                                         prompts go to <reports>/queue/<NN>_<id>.md (tick / dispatch move the next one
                                         to next_prompt.md when the executor is free and the last task ended well)
  asks [project]                         open questions in <reports>/ASK_<OWNER>.md (policy.conf ASK_FILE)
  asks full [project]                    open and replied questions with every field (app)
  asks answer [--was open|replied] <project> <Qn> <text>  the owner's answer (app; not from a mounted view): the question
                                         becomes "replied" (--was: only while it is still in that state)
  asks confirm|reopen <project> <Qn>     an answer that did not come through Flarmony: the owner decided it (confirm),
                                         or a run did and the question opens again (reopen); the owner's only
  reviewer start <project>               a scheduled run's id ("LW Reviewer - 3 - 14.11.2026") and the next run's name
  reviewer end <project> [--accepted IDS] [--rejected IDS] <summary>
                                         the run's one-line result (the app shows it) and the tasks it accepted and
                                         did not accept (comma-separated, - for none)
  reviewer fire <project>                start the scheduled reviewer now (its API trigger; not from a mounted view)
  reviewer fire-setup <project> <url>    store the API trigger: Fire URL here, token on stdin (--remove to drop it)
  reviewer runner <project> [local|cloud] [--minute M]
                                         where its reviewer runs: a scheduled task in Claude's cloud (default) or
                                         this Mac's dispatch, hourly at its minute (on the Mac only)
  reviewer prompt <project>              what a reviewer run on this Mac is given (the template, this Mac's paths)
  agents [status|install]                the subagents in agents/ of this folder, if it has one (Flarmony ships none):
                                         are they in ~/.claude/agents; copy them
  motors [--records]                     the AI tools here (claude, codex): found, logged in, a guard before each
                                         step or not, what each can be; each project's executor, reviewer, auditor
  limit [clear]                          Claude's usage-limit hold: HELD|until|message or FREE; clear lifts it
  msg add <project> <text>               the owner's message to the reviewer (app): <reports>/INBOX.md, then reviewer fire
  msg read <project> <Mn>…               the reviewer takes a message in: open → read (3.0.143)
  msg reply <project> <Mn> < text        the reviewer's reply to that message (stdin), state answered (3.0.66)
  msg answers <project> <Mn> <Qn> <text> the reviewer records the owner's words in that message (copied) as the answer
                                         to an open question (the message must have come through Flarmony)
  msg list <project>                     the messages: M|project|id|time|state|owner|reply

Owner:
  status                                 who runs, who waits, what is left running, recent events
  brief                                  the same as "|"-separated records (menu-bar app; st| = each project's
                                         state, att| = what needs the owner)
  snapshot                               what the app reads, in one call: brief, projects, progress, events, asks
  watch                                  what the Mac app watches (stat only) before it reads the snapshot again
  timeline [--hours N]                   tasks, heavy-lock holds, waits, reviewer runs and limits per project (app)
  project list | add <name> --path DIR [--prio N] [--reports DIR] [--emulator AVD] [--simulator NAME]
          [--ports LIST] [--note TEXT] | new <name> [--in DIR] [add's options] | rm <name> | setup <name>
          | files <name> | prompt [<name>]
                                         register a project (checked like doctor) and write rollout/<name>/;
                                         add (with AUTO_SETUP=on) and setup: headless, its reviewer on this Mac at
                                         once, whose first run sets the project up and asks the owner in the app;
                                         prompt: what to paste into a chat of Claude Code or Codex that sets a
                                         project up with you (no name: a new one from the start)
  language [tr|en]                       the language of the questions, replies, summaries and the digest
  progress <project> [n]                 the newest task report: title, status, last n Progress lines
  events [n]                             the last n events
  budget [normal|tight|stop]             tight: only P1 prompts are taken; stop: no new prompts
  report [weeks]                         heavy-lock waits per week (Mac mini criterion)
  usage [--days N] [--records]           tokens of each project's Claude Code sessions per day (from ~/.claude)
  totals [project] [--records]           the time Flarmony worked on each project and the tokens spent, since its count began
  quota [--refresh] [--records]          Claude's 5-hour and weekly limits (as claude.ai shows them, read with Claude
                                         Code's login at most every QUOTA_SEC) and each project's estimated share;
                                         Codex's, where a project works on it (CODEX_LIMIT_SEC)
  quota on | off                         read Claude's limits, or not (over QUOTA in policy.conf)
  quota --estimate [--records]           what this Mac's own estimate would say if the limit service were down
  work <project>                         its queued and finished tasks: title, brief for the owner, goal, result (app)
  tasks [project] [--refresh]            finished tasks of 30 days: time, API value, commits, the reviewer's word
  tasks <project> --older                those that ended 30 to 365 days ago (commits and word, no cost)
  stats [--records]                      reviewer runs (empty ones too), accepted and rejected tasks, the flow of
                                         questions: last 24 hours and 7 days
  drill start [--dir D] [--agent claude|codex] [--second] [--local] | status | stop
                                         a sandbox project that runs the self-healing paths once on this Mac
                                         (--local: its reviewer on this Mac; DRILL_MONTHLY=on: the 1st of each month)
  selftest request [--target .|.next]    ask the next dispatch to run the tests with this Mac's /bin/bash and Swift compiler
  selftest status [id] | selftest run    the result (tests=N passed, M failed; RESULT| lines) | run it here, now
  preview request [--target .|.next] | preview status [id] | preview stop
                                         build "Flarmony Preview" into ~/flarmony/.build and open it (a screen check;
                                         the owner's own app is not touched) | its state | quit it
  config check                           policy.conf and projects.conf: unknown keys, wrong kinds, bad lines
  asks budget <project>                  this week's questions of the cap, held ones, the next window (reviewers)
  score [--records] [--days N]           the score card: done, success, accepted, came back, shipped, questions
  rate [--from-chat] <project> <task> good|ok|bad
                                         the owner's rating of a task; it always wins over the auditor's (rate picks:
                                         the last 7 days' picks; rate status: each with its rating, who gave it, state)
  auditor | auditor models               each project's auditor, its model and share (set with project set <p>
                                         auditor … and audit N); the models Codex lists (from ~/.codex)
EOF
  cat <<'EOF'
  appraise request --project P [--model M] | appraise status|show --project P [id]
                                         Codex scores a project with rollout/project_ruler.md (9 criteria; a
                                         read-only copy of its last commit without files that may hold secrets or
                                         data, and Flarmony's records of it); one appraisal at a time
  sandbox-probe request | status         one small Claude Code session (haiku) in a throwaway project with
                                         Flarmony's settings tries to write a protected file the guard cannot
                                         see: refused (the OS sandbox held) or written (red for the owner)
  app status                             the owner's Flarmony.app against the live release (the dispatch
                                         rebuilds it when a release changed it; APP_UPDATE=off: by hand);
                                         MAC_APP=flutter in policy.conf: built from desktop/ (the Flutter app)
  app flutter                            the Flutter app beside it (macOS, MAC_APP=swift): the next dispatch
                                         builds Flarmony Flutter.app into ~/Applications, then keeps it current
  halt [--keep-running] | resume         stop everything at once | go on
  project set <p> prio 1|2|3|cap N|hours H-H|dryrun on|off|executor claude|codex|agy|sandbox on|off
                                         a project's own limits; which motor runs its tasks (agent: the same;
                                         Codex has no check before a step, only its write profile)
  models claude|codex                    the models to choose from here (records: alias, ok, or old and the version it needs)
  project set <p> title "<name>"|-       the name the app shows for it, as you write it (Top Çizimi); its id stays
  project set <p> model <model>|default  the model all its tasks run on, for the tool that does them now (opus, sonnet,
                                         haiku, gpt-…); default: the reviewer picks one per task, else the tool's own
  project set <p> second off|claude|codex|agy
                                         who gives a read-only second opinion on its risky tasks (protected
                                         files, P1, no Model line); on: codex
  project set <p> reviewer claude|codex  which motor reviews it (Codex: its reviewer on this machine; no check
                                         before a step, its write profile keeps it in its project)
  project set <p> auditor owner|claude|codex|agy|off [--model <model>|--model default]
                                         who rates the tasks picked from the project: the owner, an AI (its model;
                                         empty: its own default; agy on its own) or nobody (off: none is picked)
  project set <p> audit 1|2|5|10|20|50|100
                                         the share of its accepted tasks picked for its auditor, percent
                                         (AUDIT_PCT, 5, unless set)
  project set <p> appraise off|7|14|30   Codex's appraisal of the project every N days, at night (off: only when
                                         asked for, the app's "Puanlat" button)
  project set <p> shared-ports <port>[,…]|off
                                         ports another project lists that this one's own tools use too (a default
                                         port like chromedriver's 4444): the guard lets this project name them
  queue <p> | queue move <p> <task> <pos>  the queued prompts | their order
  diff <project> <task> [--stat|--full] what a task changed (its commits; the patch cut at 2000 lines unless --full)
  backup request [--setup NAME] | status push the repo to its private GitHub repo (made once with gh) at the next dispatch
  doctor                                 check config and state
  migrate [--finish]                     move an install to the current folder names (once, from Terminal): code
                                         ~/flarmony, state ~/.flarmony-state, reports .flarmony-reports
EOF
}
