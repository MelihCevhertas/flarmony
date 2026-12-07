# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). migrate.

# ---------------------------------------------------------------------------------------------------- migrate

# Folder names. 2.0.0 renamed cc-sched to Flarmony; 2.1.0 gave the state and the reports folders names of their own, so
# the three folders called "flarmony" no longer look alike:
#   code and config   ~/cc-sched   → ~/flarmony                       (2.0.0)
#   state             ~/.cc-locks  → ~/.flarmony  → ~/.flarmony-state  (2.0.0, 2.1.0)
#   reports           .cc-reports  → .flarmony    → .flarmony-reports  (each project, in its own migration task)
# `flarmony migrate` runs once on the Mac, from Terminal, from either older install: it moves the code and the state to
# the current names and leaves every old path as a link, so a run, a session or a project CLAUDE.md that still uses one
# keeps working. Each project then moves its own side (its reports folder, its CLAUDE.md section) in a task its reviewer
# queues from the message migrate leaves: one per project, the same message since 2.0.0, pointing at
# rollout/<p>/migration_task.md, which migrate rewrites. `migrate --finish` removes the links once no project uses an old
# name. Running migrate again changes nothing.
MIG_MARK="Flarmony'ye geçiş"
# the old names in comments and prompts: cc-sched, ~/.cc-locks and ~/.flarmony (the state; never a project's .flarmony)
MIG_SED='s/cc-sched/flarmony/g; s/CCSched/Flarmony/g; s#\.cc-locks#.flarmony-state#g; s#~/\.flarmony\([^-]\)#~/.flarmony-state\1#g; s#~/\.flarmony$#~/.flarmony-state#; s#mnt/\.flarmony\([^-]\)#mnt/.flarmony-state\1#g; s#mnt/\.flarmony$#mnt/.flarmony-state#'
edit_file() {  # edit_file <file> <sed script>: in place, the same on macOS and Linux
  [ -f "$1" ] || return 0
  sed "$2" "$1" > "$1.tmp.$$" && mv "$1.tmp.$$" "$1"
}
# shellcheck disable=SC2088  # the ~ is text shown to the owner
tpath() { case "$1" in "$HOME"/*) printf '~/%s' "${1#"$HOME"/}" ;; *) printf '%s' "$1" ;; esac; }  # a path as ~/…
claude_md_old() {  # claude_md_old <project path>: 0 when its CLAUDE.md still names a folder of an older install
  [ -f "$1/CLAUDE.md" ] && grep -qE 'cc-sched|cc-locks|cc-reports|CCSched|\.flarmony([^-]|$)' "$1/CLAUDE.md"
}
old_links() {  # the old paths that are links now, comma-separated
  local o l=""
  for o in "$OLD_REPO" "$OLD_STATE" "$STATE_20"; do [ -L "$o" ] && l="$l${l:+, }$(tpath "$o")"; done
  printf '%s' "$l"
}
mig_set_state() {
  STATE="$1"; LOCK="$STATE/heavy.lock"; OWNER="$LOCK/owner.txt"; TAKEOVER="$STATE/heavy.lock.takeover"
  QUEUE="$STATE/queue"; EXECS="$STATE/executors"; RESID="$STATE/residents"; LOG="$STATE/events.log"; BUDGET="$STATE/budget"
}
mig_link() {  # mig_link <old path> <new path>: the old path becomes (or stays) a link to the new one
  if [ -L "$1" ]; then
    [ "$(readlink "$1")" = "$2" ] && return 0
    ln -sfn "$2" "$1" || die "could not point $(tpath "$1") at $(tpath "$2")"
  else
    ln -s "$2" "$1" || die "could not link $(tpath "$1")"
  fi
  # something recreated the folder between the move and the link: ln then put the link inside it
  [ -L "$1" ] || die "$(tpath "$1") is a folder again (something wrote to it during the move): stop it, move what is in it into $(tpath "$2"), remove it, then run migrate again"
}
mig_projects_conf() {  # mig_projects_conf <projects.conf>: the reports column .cc-reports / .flarmony → .flarmony-reports
  [ -f "$1" ] || return 0
  awk -F'|' -v OFS='|' -v to="$REPORTS" '
    /^[ \t]*#/ || NF < 4 { print; next }
    { v = $4; gsub(/^[ \t]+|[ \t]+$/, "", v)
      if (v == ".cc-reports" || v == ".flarmony") sub(/\.[a-z-]+/, to, $4)
      print }' "$1" > "$1.tmp.$$" && mv "$1.tmp.$$" "$1"
  edit_file "$1" "$MIG_SED; s#\\.cc-reports#$REPORTS#g"
}
cmd_migrate() {  # migrate [--finish]
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "migrate runs on the Mac, from Terminal (not from a mounted view)"
  local nrepo="$HOME/flarmony" la oplist nplist osec nsec pk p dir r o n=0 build from=current stopped=""
  nplist="$(sched_file launchd)"; la="$(dirname "$nplist")"; oplist="$la/local.ccsched.dispatch.plist"
  osec="$(plat_secrets_dir_old)"; nsec="$(plat_secrets_dir)"
  pk="${FLARMONY_PKILL:-pkill}"
  case "${1:-}" in
    --finish) migrate_finish; return ;;
    "") ;;
    *) die "usage: flarmony migrate [--finish]" ;;
  esac
  # 0. nothing is stopped or moved when a folder is in the way
  if [ -d "$STATE_20" ] && [ ! -L "$STATE_20" ] && [ -d "$OLD_STATE" ] && [ ! -L "$OLD_STATE" ]; then
    die "both $(tpath "$STATE_20") and $(tpath "$OLD_STATE") are folders: keep one, then run migrate again"
  fi
  for o in "$STATE_20" "$OLD_STATE"; do
    if [ -d "$o" ] && [ ! -L "$o" ] && [ -e "$NEW_STATE" ]; then
      die "both $(tpath "$o") and $(tpath "$NEW_STATE") exist: move what you need by hand, then run migrate again"
    fi
  done
  if [ -d "$OLD_REPO" ] && [ ! -L "$OLD_REPO" ] && [ -e "$nrepo" ]; then
    die "both $(tpath "$OLD_REPO") and $(tpath "$nrepo") exist: keep one, then run migrate again"
  fi
  # 1. the dispatch jobs and the apps stop, so nothing writes to the state while it moves (both come back below)
  if [ -f "$oplist" ]; then
    sched_pause_file "$oplist"
    rm -f "$oplist"; echo "stopped the old dispatch job (local.ccsched.dispatch)"
  fi
  if [ -f "$nplist" ]; then
    sched_pause launchd; stopped=1
    echo "stopped the dispatch job for the move (local.flarmony.dispatch)"
  fi
  "$pk" -x CCSched > /dev/null 2>&1 && echo "quit the old CCSched app"
  "$pk" -x Flarmony > /dev/null 2>&1 && echo "quit Flarmony.app for the move"
  # 2. state: ~/.flarmony (2.0.0) or ~/.cc-locks (cc-sched) → ~/.flarmony-state; every old path that exists is a link
  for o in "$STATE_20" "$OLD_STATE"; do
    [ -d "$o" ] && [ ! -L "$o" ] || continue
    [ -e "$NEW_STATE" ] && die "both $(tpath "$o") and $(tpath "$NEW_STATE") exist: move what you need by hand, then run migrate again"
    mv "$o" "$NEW_STATE" || die "could not move $(tpath "$o")"
    mig_link "$o" "$NEW_STATE"
    if [ "$o" = "$OLD_STATE" ]; then from=cc-sched; else from=2.0.0; fi
    echo "moved $(tpath "$o") → $(tpath "$NEW_STATE") ($(tpath "$o") is a link to it)"
  done
  for o in "$STATE_20" "$OLD_STATE"; do
    [ -L "$o" ] || continue
    [ "$(readlink "$o")" = "$NEW_STATE" ] && continue
    mig_link "$o" "$NEW_STATE"; echo "$(tpath "$o") now points at $(tpath "$NEW_STATE")"
  done
  mig_set_state "$NEW_STATE"; mkdir -p "$STATE"
  # 3. code and config: ~/cc-sched → ~/flarmony, the old path a link
  if [ -d "$OLD_REPO" ] && [ ! -L "$OLD_REPO" ]; then
    [ -e "$nrepo" ] && die "both $(tpath "$OLD_REPO") and $(tpath "$nrepo") exist: keep one, then run migrate again"
    mv "$OLD_REPO" "$nrepo" || die "could not move $(tpath "$OLD_REPO")"
    mig_link "$OLD_REPO" "$nrepo"; from=cc-sched
    echo "moved ~/cc-sched → ~/flarmony (~/cc-sched is a link to it)"
  fi
  case "$ROOT" in "$OLD_REPO") ROOT="$nrepo" ;; esac
  case "$CONF_DIR" in "$OLD_REPO") CONF_DIR="$nrepo" ;; esac
  PROJECTS="$CONF_DIR/projects.conf"; SELF="$ROOT/bin/flarmony"
  # 4. the reviewers' fire tokens
  if [ -d "$osec" ] && [ ! -e "$nsec" ]; then mv "$osec" "$nsec" && echo "moved the fire tokens to $nsec"; fi
  # 5. config: the reports column and the comments (no other value changes)
  mig_projects_conf "$PROJECTS"
  edit_file "$CONF_DIR/policy.conf" "$MIG_SED"
  # 6. each project's rollout files, the start prompts with <reports>, the migration task for its reviewer
  for p in $(proj_names); do
    dir="$CONF_DIR/rollout/$p"; mkdir -p "$dir"
    for f in headless_prompt.txt start_prompt.txt; do
      edit_file "$dir/$f" "s#\\.cc-reports/#<reports>/#g; s#~/cc-sched/bin/cc-sched#~/flarmony/bin/flarmony#g; $MIG_SED"
    done
    project_files "$p" > /dev/null || echo "WARN  could not write $dir"
    fill_template "$ROOT/rollout/migration_task.md" "$p" > "$dir/migration_task.md"
  done
  echo "rewrote the rollout files of: $(proj_names | tr '\n' ' ')"
  # 7. the dispatch job, with the new state folder (its log is there); the old one back if it cannot be written
  if ( cmd_launchd install ) > /dev/null 2>&1; then echo "installed the dispatch job local.flarmony.dispatch"
  else
    [ -n "$stopped" ] && sched_resume launchd
    echo "WARN  dispatch job not rewritten: run ~/flarmony/bin/flarmony launchd install from a terminal where claude works"
  fi
  # 8. one message per project still on .cc-reports that has none yet: its reviewer queues the migration task first
  #    (the 2.0.0 message stays as it is: it points at migration_task.md, rewritten above)
  for p in $(proj_names); do
    r="$(rep_name "$p")"
    [ "$r" = "$OLD_REPORTS" ] || continue
    [ -d "$(reports_dir "$p")" ] || continue
    grep -q "$MIG_MARK" "$(inbox_file "$p")" 2>/dev/null && continue
    msg_add "$p" "$(tl "$MIG_MARK ($OWNER_NAME, 26 Kasım 2026): cc-sched'in adı artık Flarmony. ${DECISIONS_FILE%.md}'a bunu yaz ve BACKLOG'un en başına \"Flarmony'ye geçiş\" maddesini ekle. ~/mnt/flarmony/rollout/$p/migration_task.md dosyasındaki görevi sıradaki görev yap: <ID> yerine senin önekinle sıradaki id'yi, <run_id> yerine bu çalışmanın id'sini koy ve kuyruğa 05_<id>.md adıyla yaz ki diğer bütün işlerden önce çalışsın. Başka bir değişiklik yapma." "$MIG_MARK ($OWNER_NAME, 26 Nov 2026): cc-sched is now called Flarmony. Record this in ${DECISIONS_FILE%.md} and add the item \"Flarmony'ye geçiş\" (the move to Flarmony) at the top of BACKLOG. Make the task in ~/mnt/flarmony/rollout/$p/migration_task.md the next task: your prefix's next id for <ID>, this run's id for <run_id>, written to the queue as 05_<id>.md so that it runs before all other work. Change nothing else.")" > /dev/null \
      && n=$(( n + 1 ))
  done
  [ "$n" -gt 0 ] && echo "left a message for $n reviewer(s): each queues its project's migration task first"
  # 9. the app: Flarmony.app (built again: it reads the new state folder) replaces CCSched.app
  [ -d "$(plat_old_app)" ] && rm -rf "$(plat_old_app)" && echo "removed $(plat_old_app)"
  rm -f "$ROOT/macapp/CCSched.swift"; rm -rf "$ROOT"/.deliv-* "$ROOT"/.sync-*
  build="${FLARMONY_APP_BUILD:-$ROOT/macapp/build.sh}"
  if [ -x "$build" ]; then
    if "$build" > "$STATE/migrate_build.log" 2>&1; then echo "built and started Flarmony.app"
    else echo "WARN  the app did not build: see ~/.flarmony-state/migrate_build.log, then run ~/flarmony/macapp/build.sh"; fi
  fi
  log_ev MIGRATED "from=$from version=$VERSION"
  echo "MIGRATED to Flarmony $VERSION: code ~/flarmony, state ~/.flarmony-state, reports .flarmony-reports. Next: tell Claude \"migrate bitti\" so the reviewer tasks are set up again with the new folders."
}
migrate_finish() {
  local p left="" path r o
  [ "$STATE" = "$NEW_STATE" ] || die "the state is still in $(tpath "$STATE"): run flarmony migrate first"
  for p in $(proj_names); do
    path="$(proj_path "$p")"; r="$(rep_name "$p")"
    rep_old "$r" && left="$left $p($r)"
    claude_md_old "$path" && left="$left $p(CLAUDE.md)"
  done
  [ -z "$left" ] || die "not yet:$left — their migration tasks have not run; the links stay"
  for o in "$OLD_REPO" "$OLD_STATE" "$STATE_20"; do
    [ -L "$o" ] && rm -f "$o" && echo "removed the link $(tpath "$o")"
  done
  rm -f "$ROOT/bin/cc-sched" "$ROOT/bin/cc-sched-mnt" && echo "removed bin/cc-sched and bin/cc-sched-mnt"
  log_ev MIGRATE-FINISHED "version=$VERSION"
  echo "FINISHED: only the current names are left"
}
