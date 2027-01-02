# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). control.

# ---- the owner's controls (2.5.2): stop everything, per-project caps and hours, a dry run, the queue's order, a task's diff
# Per-project settings live in $STATE/projset/<project> (key=value): cap (tasks a day), hours (H-H, local), dryrun (1).
projset_file() { printf '%s/projset/%s' "$STATE" "$1"; }
projset_get() { kv_get "$STATE/projset/$1" "$2" 2>/dev/null; }   # projset_file without its subshell (3.0.108)

proj_cap() {  # proj_cap <project>: the day's task cap (its own, else DAILY_TASK_CAP); 0 = none
  local c; kv_get_v c "$STATE/projset/$1" cap
  if is_num "$c"; then echo "$c"; else echo "$DAILY_TASK_CAP"; fi
}

proj_in_hours() {  # proj_in_hours <project> [epoch]: the project may start work now (no hours set: always)
  local h a b t
  h="$(projset_get "$1" hours)"; [ -n "$h" ] || return 0
  a="${h%-*}"; b="${h#*-}"; { is_num "$a" && is_num "$b"; } || return 0
  t="${2:-$(now)}"; t=$(( (t + TZ_OFFSET_SEC) % 86400 / 3600 ))
  if [ "$a" -le "$b" ]; then [ "$t" -ge "$a" ] && [ "$t" -lt "$b" ]; else [ "$t" -ge "$a" ] || [ "$t" -lt "$b" ]; fi
}

proj_dryrun() { [ "$(projset_get "$1" dryrun)" = 1 ]; }
projset_unread() {  # projset_unread <project>: its settings are there and cannot be read. A trial mode, hours or a cap that
  # cannot be seen is not "none": no new task starts meanwhile (3.0.140)
  local f="$STATE/projset/$1"
  if [ -e "$f" ]; then [ ! -f "$f" ] || [ ! -r "$f" ]
  else [ -e "$STATE/projset" ] && ! { [ -r "$STATE/projset" ] && [ -x "$STATE/projset" ]; }; return; fi && return 0   # its folder closed: not "none" (3.0.141)
  # nor is a value that is no setting: a Windows line end ("1\r"), a line cut in the middle ("9-") (3.0.146: a trial ran for real)
  local _pu; kv_get_v _pu "$f" dryrun; case "$_pu" in ""|0|1) ;; *) return 0 ;; esac
  kv_get_v _pu "$f" cap; case "$_pu" in *[!0-9]*) return 0 ;; esac
  kv_get_v _pu "$f" hours; case "$_pu" in ""|[0-9]-[0-9]|[0-9]-[0-9][0-9]|[0-9][0-9]-[0-9]|[0-9][0-9]-[0-9][0-9]) return 1 ;; *) return 0 ;; esac
}

cmd_project_set() {  # project set <name> prio 1|2|3 | cap N|off | hours H-H|off | dryrun on|off | … | auditor … | appraise … | show
  local p="${1:-}" k="${2:-show}" v="${3:-}" f
  need_proj "$p"; f="$STATE/projset/$p"; [ -d "$STATE/projset" ] || mkdir -p "$STATE/projset"   # projset_file (3.0.109: a mkdir for each project the app read)
  case "$k" in
    show)
      # S|name|cap|hours|dryrun|agent|second|runner|auditor|auditor model|reviewer motor as set|audit share|task model
      # second: off|claude|codex|agy (3.0.99; on|off before); auditor: who rates its picks (proj_auditor, 3.0.99:
      # owner|<AI>|off; its own setting, "-" the weekly auditor's, before); model: "-" the AI's own default;
      # reviewer as set (M5: claude, or codex; reviewer_motor says whether it runs on it); share: percent (3.0.99);
      # then the model its tasks run on ("-": the reviewer's choice per task, else the tool's default; 3.0.133)
      local c h d ag am rw em ew
      kv_get_v c "$f" cap; kv_get_v h "$f" hours; kv_get_v d "$f" dryrun; kv_get_v rw "$f" reviewer
      [ "$rw" = codex ] || rw=claude
      ag="$(agent_of "$p")"; am="$(proj_auditor_model "$p")"; am="${am%%$'\n'*}"   # its first line
      kv_get_v em "$f" executor_model; kv_get_v ew "$f" executor_model_for; [ "$ew" = "$ag" ] || em=""   # proj_exec_model, no subshell
      printf 'S|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s\n' "$p" "${c:--}" "${h:--}" "${d:-0}" "$ag" "$(second_motor "$p")" "$(reviewer_runner "$p")" "$(proj_auditor "$p")" "${am:--}" \
        "$rw" "$(proj_audit_pct "$p")" "${em:--}"
      return 0 ;;
    auditor) shift 2; proj_auditor_set "$p" ${1+"$@"}; return ;;
    audit)   # the share of its accepted tasks its auditor rates, percent (3.0.99, the owner: "let them choose a percentage")
      if [ -n "${FL_P:-}" ]; then
        log_ev GUARD-BLOCK "project=$(clean "$FL_P") task=$(clean "$(kv_get "$EXECS/$FL_P" task 2>/dev/null)") tool=cli why=project-set-audit-from-a-run"
        die "the audit of $p is $OWNER_NAME's setting: a run of $FL_P never changes it"
      fi
      v="${v%\%}"
      case " $AUDIT_PCT_CHOICES " in
        *" $v "*) kv_must "$f" audit_pct "$v" ;;
        *) die "audit: the share of its accepted tasks picked, one of ${AUDIT_PCT_CHOICES// /, } (percent)" ;;
      esac
      log_ev PROJECT-SET "project=$p audit=$v"
      echo "SET $p audit $v%"
      return 0 ;;
    appraise)   # Codex's appraisal of the project every N days, at night (3.0.74; off: only by the button)
      if [ -n "${FL_P:-}" ]; then
        log_ev GUARD-BLOCK "project=$(clean "$FL_P") task=$(clean "$(kv_get "$EXECS/$FL_P" task 2>/dev/null)") tool=cli why=project-set-appraise-from-a-run"
        die "appraise is $OWNER_NAME's setting: a run of $FL_P never changes it"
      fi
      case " off $APPRAISE_EVERY " in
        *" $v "*) [ "$v" = off ] && v=""; kv_must "$f" appraise "$v"; v="${v:-off}" ;;
        *) die "appraise: off or every ${APPRAISE_EVERY// /, } days (Codex scores the project at night)" ;;
      esac ;;
    prio)   # 3.0.131 (the owner, 30 Dec 2026: "each project's priority set from the settings page"): 1 goes first in the
      # heavy-step queue and starts under "priority only" too, 2 is normal, 3 goes last. It is the second column of the
      # project's line in projects.conf, written here so nobody edits that file by hand; never from inside a run
      if [ -n "${FL_P:-}" ]; then
        log_ev GUARD-BLOCK "project=$(clean "$FL_P") task=$(clean "$(kv_get "$EXECS/$FL_P" task 2>/dev/null)") tool=cli why=project-set-prio-from-a-run"
        die "the priority of $p is $OWNER_NAME's setting: a run of $FL_P never changes it"
      fi
      [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "the priority of $p is set on $OWNER_NAME's machine (the app's settings), not from a mounted view"
      case "$v" in 1|2|3) ;; *) die "prio: 1 (first), 2 (normal) or 3 (last)" ;; esac
      projects_lock
      awk -F'|' -v n="$p" -v v="$v" 'BEGIN { OFS = "|" }
        !/^[ \t]*#/ && NF >= 2 { k = $1; gsub(/^[ \t]+|[ \t]+$/, "", k); if (k == n && !done) { $2 = " " v " "; done = 1 } }
        { print }
        END { exit !done }' "$PROJECTS" > "$PROJECTS.tmp.$$" || { rm -f "$PROJECTS.tmp.$$"; projects_unlock; die "no line for $p in $PROJECTS, or it cannot be written: the priority stands"; }
      projects_put "$PROJECTS.tmp.$$" "the priority of $p stands" ;;
    title)   # the name the app shows (3.0.145): "Top Çizimi" for top_cizimi; empty or -: the id itself
      local tt
      not_from_a_run project-set-title "the name $p is shown by is $OWNER_NAME's"
      project_title_v tt "$p" "$v"
      kv_must "$f" title "$tt"
      log_ev PROJECT-SET "project=$p title=$([ -n "$tt" ] && echo set || echo off)"
      echo "SET $p title ${tt:-$p}"
      return 0 ;;
    cap)
      # off is no limit: its own 0 where DAILY_TASK_CAP has one for all (3.0.146: "no limit" fell back to that one)
      case "$v" in off) kv_must "$f" cap "$([ "$DAILY_TASK_CAP" -gt 0 ] 2> /dev/null && echo 0)" ;; *) is_num "$v" || die "cap: a number of tasks a day, or off"; kv_must "$f" cap "$v" ;; esac ;;
    hours)
      case "$v" in
        off) kv_must "$f" hours "" ;;
        *-*)
          { is_num "${v%-*}" && is_num "${v#*-}" && [ "${v%-*}" -le 24 ] && [ "${v#*-}" -le 24 ]; } || die "hours: like 9-18 (local hours), or off"
          [ "$((10#${v%-*}))" != "$((10#${v#*-}))" ] || die "$(tl "saatler: $v aralığında hiç saat yok; her saat için: off" "hours: $v holds no hour at all; for every hour: off")"   # no task ever started (3.0.146)
          kv_must "$f" hours "$v" ;;
        *) die "hours: like 9-18 (local hours), or off" ;;
      esac ;;
    dryrun)
      case "$v" in on) kv_must "$f" dryrun 1 ;; off) kv_must "$f" dryrun 0 ;; *) die "dryrun: on or off" ;; esac ;;
    agent|executor)   # executor (M1, architecture §6): the same setting, by its role's name
      # who does a project's tasks is the owner's choice: never from inside a run (M1: a run that moved itself to a
      # motor with no guard would leave the guard out of the next one)
      if [ -n "${FL_P:-}" ]; then
        log_ev GUARD-BLOCK "project=$(clean "$FL_P") task=$(clean "$(kv_get "$EXECS/$FL_P" task 2>/dev/null)") tool=cli why=project-set-executor-from-a-run"
        die "the executor of $p is $OWNER_NAME's setting: a run of $FL_P never changes it"
      fi
      # each tool keeps the model chosen for it (3.0.146: a model saved for the second one erased the first's)
      local om of nm
      kv_get_v of "$f" executor_model_for; kv_get_v om "$f" executor_model
      case " $MOTOR_NAMES " in *" $v "*) if [ "$of" != "$v" ]; then
        kv_get_v nm "$f" "executor_model_$v"
        if [ -n "$nm" ] || [ -n "$om" ]; then kv_must "$f" "executor_model_${of:-claude}" "$om" executor_model "$nm" executor_model_for "$v"; fi
      fi ;; esac
      case "$v" in
        claude) kv_must "$f" agent "$v" ;;
        codex)   # no pre-tool guard: protected files are not stopped before a step, only its write profile keeps it to
          # this project and Flarmony's state (M2). The owner's choice for this project (3.0.99: no machine-wide switch)
          kv_must "$f" agent "$v"
          echo "note: Codex has no check before a step: $p's protected files are not stopped before a step; its write profile keeps it to $p and Flarmony's state" >&2 ;;
        agy)   # the Antigravity CLI (M3): its runs carry the guard; none starts until its probe passed (doctor says so);
          # the drill too (3.0.93: drill start --agent agy tests its guard end to end)
          kv_must "$f" agent "$v" ;;
        *) die "$k: ${MOTOR_NAMES// / or }" ;;
      esac ;;
    model)   # the model all its tasks run on (3.0.133), for the motor that does them now; default: the reviewer's choice
      # per task again. The owner's setting: a run never picks a dearer model for the next one
      if [ -n "${FL_P:-}" ]; then
        log_ev GUARD-BLOCK "project=$(clean "$FL_P") task=$(clean "$(kv_get "$EXECS/$FL_P" task 2>/dev/null)") tool=cli why=project-set-model-from-a-run"
        die "the model of $p's tasks is $OWNER_NAME's setting: a run of $FL_P never changes it"
      fi
      local mo; mo="$(agent_of "$p")"
      case "$v" in
        "") die "model: a model name (opus, sonnet, haiku, gpt-…), or default" ;;
        default) kv_must "$f" executor_model "" ;;
        *) [ "$mo" != agy ] || die "model: the Antigravity CLI does $p's tasks on its own default model"
           printf '%s' "$v" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9._:-]{0,63}$' || die "model: a model name like opus or gpt-5.1-codex (letters, digits, . _ : -)"
           kv_must "$f" executor_model "$v" executor_model_for "$mo" ;;   # one write (3.0.146)
      esac ;;
    reviewer)   # which motor reviews the project (M2, architecture §6): the owner's setting, never from inside a run
      if [ -n "${FL_P:-}" ]; then
        log_ev GUARD-BLOCK "project=$(clean "$FL_P") task=$(clean "$(kv_get "$EXECS/$FL_P" task 2>/dev/null)") tool=cli why=project-set-reviewer-from-a-run"
        die "the reviewer of $p is $OWNER_NAME's setting: a run of $FL_P never changes it"
      fi
      case "$v" in
        claude) kv_must "$f" reviewer "" ;;
        codex)   # like the Codex executor: no pre-tool guard, the owner's choice for this project; on this machine only
          [ "$(reviewer_runner "$p")" = local ] || die "reviewer codex: its reviewer runs in Claude's cloud; first: flarmony reviewer runner $p local"
          kv_must "$f" reviewer codex
          echo "note: Codex has no check before a step: only its write profile keeps the reviewer to $p and Flarmony's state" >&2 ;;
        *) die "reviewer: claude or codex" ;;
      esac ;;
    second)   # who gives a second opinion on its risky tasks (3.0.99: the motor; on is Codex, as before)
      case "$v" in
        off|"") kv_must "$f" second off; v=off ;;
        on) kv_must "$f" second codex; v=codex ;;
        claude|codex|agy) kv_must "$f" second "$v" ;;
        *) die "second: off, claude, codex or agy (a read-only review of its risky tasks)" ;;
      esac ;;
    sandbox|outside|net|nosandbox|shared-ports)
      # what keeps a run in its folder is never changed from inside a run (3.0.16), however the command is spelled
      if [ -n "${FL_P:-}" ]; then
        log_ev GUARD-BLOCK "project=$(clean "$FL_P") task=$(clean "$(kv_get "$EXECS/$FL_P" task 2>/dev/null)") tool=cli why=project-set-$k-from-a-run"
        die "$k is $OWNER_NAME's setting: a run of $FL_P never changes it"
      fi
      case "$k" in
        sandbox)
          # Claude Code's OS sandbox for the run's Bash commands (3.0.11; lib/72-guard.sh guard_sandbox)
          case "$v" in on|off) kv_must "$f" sandbox "$v" ;; *) die "sandbox: on or off (Bash in Claude Code's OS sandbox)" ;; esac ;;
        outside)
          # folders outside the project its runs may write (3.0.16, the owner: "block it; define allowed folders"):
          # absolute or ~/, separated by ":"; the guard lets writes there through, the sandbox too
          case "$v" in
            off|"") kv_must "$f" outside "" ;;
            *) local d ok="" rest="$v:"
               while [ -n "$rest" ]; do
                 d="${rest%%:*}"; rest="${rest#*:}"; [ -n "$d" ] || continue
                 # shellcheck disable=SC2088  # a literal ~/ as the owner wrote it
                 case "$d" in /*|"~/"*) ;; *) die "outside: absolute folders (or ~/…), separated by :" ;; esac
                 # shellcheck disable=SC2088
                 case "$d" in /|"~/"|"$HOME"|"$HOME/") die "outside: not a whole disk or home folder" ;; esac
                 ok="$ok${ok:+:}$d"
               done
               kv_must "$f" outside "$ok" ;;
          esac ;;
        nosandbox)
          # commands that run outside the sandbox (3.0.19, S50: git push could not read the keychain in it), as
          # Claude Code's sandbox.excludedCommands: patterns separated by ",", each a whole command ("git push *");
          # the guard still reads them
          case "$v" in
            off|"") kv_must "$f" nosandbox "" ;;
            *) printf '%s' "$v" | grep -Eq '^[A-Za-z0-9 ._*:/-]+(,[A-Za-z0-9 ._*:/-]+)*$' || die "nosandbox: command patterns separated by , (git push *,git fetch *)"
               printf '%s' "$v" | grep -Eq '(^|,)[[:space:]]*\*' && die "nosandbox: a pattern names its command (not * alone)"
               kv_must "$f" nosandbox "$v" ;;
          esac ;;
        shared-ports)
          # ports another project lists that this one's own tools use too (3.0.97; the owner, followup K60 and K67:
          # chromedriver's 4444, on qrdump's line): the guard lets this project name them. Numbers or ranges, by ","
          case "$v" in
            off|"") kv_must "$f" sharedports "" ;;
            *) printf '%s' "$v" | grep -Eq '^[0-9]{1,5}(-[0-9]{1,5})?(,[0-9]{1,5}(-[0-9]{1,5})?)*$' || die "shared-ports: ports or ranges separated by , (4444,9515)"
               kv_must "$f" sharedports "$v" ;;
          esac ;;
        net)
          # the hosts the sandboxed Bash may reach (3.0.16): domains separated by "," (github.com,*.github.com)
          case "$v" in
            off|"") kv_must "$f" net "" ;;
            *) printf '%s' "$v" | grep -Eq '^[A-Za-z0-9*.-]+(,[A-Za-z0-9*.-]+)*$' || die "net: domains separated by , (github.com,*.githubusercontent.com)"
               kv_must "$f" net "$v" ;;
          esac ;;
      esac ;;
    *) die "usage: flarmony project set <name> title \"<name as written>\"|- | prio 1|2|3 | cap N|off | hours H-H|off | dryrun on|off | executor claude|codex|agy | model <model>|default | reviewer claude|codex | second off|claude|codex|agy | sandbox on|off | outside <dir>[:<dir>]|off | net <domain>[,<domain>]|off | nosandbox <command pattern>[,…]|off | shared-ports <port>[,…]|off | auditor owner|claude|codex|agy|off [--model <model>|--model default] | audit 1|2|5|10|20|50|100 | appraise off|7|14|30 | show" ;;
  esac
  log_ev PROJECT-SET "project=$p $k=${v:-}"
  echo "SET $p $k ${v:-}"
}

proj_auditor_set() {  # proj_auditor_set <project> owner|<AI>|off [--model <model>|--model default] (3.0.73; 3.0.99:
  # no "default" any more: there is no auditor for the whole of Flarmony)
  local p="$1" a="${2:-}" m="" setm=0 f
  f="$(projset_file "$p")"
  if [ $# -ge 2 ]; then shift 2; else shift $#; fi
  while [ $# -gt 0 ]; do
    case "$1" in
      --model) [ $# -ge 2 ] || die "auditor: --model <model> (or --model default)"; m="$2"; setm=1; shift 2 ;;
      *) die "usage: flarmony project set <name> auditor $(auditor_names | sed 's/,/|/g')|off [--model <model>|--model default]" ;;
    esac
  done
  # who rates a project's work is the owner's setting: never from inside a run
  if [ -n "${FL_P:-}" ]; then
    log_ev GUARD-BLOCK "project=$(clean "$FL_P") task=$(clean "$(kv_get "$EXECS/$FL_P" task 2>/dev/null)") tool=cli why=auditor-from-a-run"
    die "the auditor of $p is $OWNER_NAME's setting: a run of $FL_P never changes it"
  fi
  case "$a" in
    melih) a=owner ;;   # an app before 3.0.71
    off|owner) ;;
    default|"") die "auditor: $(auditor_names | sed 's/,/, /g') or off (each project has its own since 3.0.99; there is no default one)" ;;
    *) auditor_known "$a" || die "auditor: $(auditor_names | sed 's/,/, /g') or off" ;;
  esac
  if [ "$setm" = 1 ]; then
    [ "$a" != off ] || die "auditor: --model goes with owner or an AI, not with off"
    case "$m" in
      default|"") m="" ;;
      *) printf '%s' "$m" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9._:-]{0,63}$' || die "auditor: a model name like gpt-5.1-codex (letters, digits, . _ : -)" ;;
    esac
  elif [ "$a" != off ] && model_kept "$f" "$a"; then
    m="$(projset_get "$p" auditor_model)"   # an AI keeps only its own model; another starts on its default (M2)
  fi
  case "$a" in
    off|owner) kv_must "$f" auditor "$a" auditor_model "$m" ;;
    *) kv_must "$f" auditor "$a" auditor_model "$m" auditor_model_for "$a" ;;   # one write (3.0.146)
  esac
  log_ev AUDITOR-SET "project=$p auditor=$a model=$(clean "${m:--}")"
  echo "SET $p auditor $a${m:+ $m}"
}

halted() { [ -f "$STATE/halt" ]; }

halt_runs() {  # halt_runs <project>: something of it goes: its task's run, or its reviewer's turn on this machine (3.0.146)
  run_active "$1" || reviewer_local_runs "$1"
}
halt_stop() {  # halt_stop <project>: stop what goes of it
  run_active "$1" && cmd_stop "$1" > /dev/null 2>&1
  reviewer_local_runs "$1" && reviewer_local_stop "$1" again
  return 0
}
cmd_halt() {  # halt [--keep-running]: stop everything at once (no new task anywhere; what runs is stopped too, a reviewer's
  # turn here as well: 3.0.146). A run that could not be stopped now (it was just starting, or did not take the signal) is
  # the next dispatch's to stop, and said so (3.0.140: "stopped" was said while it went on)
  local p keep=0 n=0 left="" i=0 asked=1
  not_from_a_run halt "stopping everything is $OWNER_NAME's"
  [ "${1:-}" = --keep-running ] && keep=1
  mkdir -p "$STATE"
  halted || { printf 'since=%s\nbudget=%s\n' "$(now)" "$(budget_mode)" > "$STATE/halt"; } 2> /dev/null ||
    die "$(tl "DURDURULAMADI: $STATE/halt yazılamıyor" "NOT HALTED: $STATE/halt cannot be written")"
  # asked with the halt itself, before anything that can fail (3.0.146)
  [ "$keep" = 1 ] || { : > "$STATE/halt.stop-runs"; } 2> /dev/null || asked=0
  ( cmd_budget stop ) > /dev/null 2>&1 || :   # the halt alone holds every new task
  if [ -n "${FLARMONY_MOUNT_ROOT:-}" ]; then   # from a chat (3.0.1): the Mac stops the running runs at its next dispatch
    log_ev HALT "via=chat keep_running=$keep"
    [ "$asked" = 1 ] || die "$(tl "yeni görev başlamaz, ama çalışanlara dur denemedi: $STATE/halt.stop-runs yazılamıyor" "HALTED: no new task starts; the running ones could not be asked to stop ($STATE/halt.stop-runs cannot be written)")"
    echo "HALTED from a chat: no new task starts$([ "$keep" = 0 ] && echo "; the Mac stops the running runs at its next dispatches, in 2 to 4 minutes") (flarmony resume goes on)"
    return 0
  fi
  if [ "$keep" = 0 ]; then
    for p in $(proj_names); do
      halt_runs "$p" || continue
      halt_stop "$p"; left="$left $p"
    done
    # told is not stopped (3.0.143): a few seconds to end; one that has not is the next dispatch's to stop
    while [ -n "$left" ]; do
      p="$left"; left=""
      for p in $p; do if halt_runs "$p"; then left="$left $p"; else n=$(( n + 1 )); fi; done
      [ -n "$left" ] && [ "$i" -lt "${FLARMONY_HALT_TRIES:-20}" ] || break
      sleep 0.5; i=$(( i + 1 ))
    done
    [ -n "$left" ] || file_gone "$STATE/halt.stop-runs"
  fi
  log_ev HALT "stopped=$n keep_running=$keep${left:+ left=$(clean "${left# }")}"
  echo "HALTED: no new task starts; $n running run(s) stopped${left:+; not stopped yet, the next dispatches stop it (4 minutes at most):$left} (flarmony resume goes on)"
}

halt_tend() {  # dispatch: a halt asked from a chat stops the running runs here
  local p n=0 left=0
  [ -f "$STATE/halt.stop-runs" ] || return 0
  if ! halted; then rm -f "$STATE/halt.stop-runs"; return 0; fi   # resumed meanwhile
  for p in $(proj_names); do
    halt_runs "$p" || continue
    halt_stop "$p"; sleep 1
    if halt_runs "$p"; then left=1; else n=$(( n + 1 )); fi
  done
  [ "$left" = 1 ] || rm -f "$STATE/halt.stop-runs"
  log_ev HALT "stopped=$n via=chat-dispatch"
}

cmd_resume() {  # resume: undo halt (back to the budget mode it had before; a "stop" the owner had set before it stays:
  # 3.0.146, it became "normal" and ready tasks started)
  local b
  not_from_a_run resume "going on after a stop is $OWNER_NAME's"
  halted || { echo "not halted"; return 0; }
  b="$(kv_get "$STATE/halt" budget)"; case "$b" in normal|tight|stop) ;; *) b=normal ;; esac
  ( cmd_budget "$b" ) > /dev/null || die "$(tl "hâlâ durdurulmuş: $BUDGET yazılamıyor" "still halted: $BUDGET cannot be written")"
  file_gone "$STATE/halt" || die "$(tl "hâlâ durdurulmuş: $STATE/halt kaldırılamıyor" "still halted: $STATE/halt cannot be removed")"
  file_gone "$STATE/halt.stop-runs"
  log_ev RESUME "budget=$b"
  echo "RESUMED (budget $b$([ "$b" != stop ] || echo ": new tasks wait, as before the halt"))"
}

queue_lock() { printf '%s/queue/.order' "$(reports_dir "$1")"; }   # what a reorder and a promotion lock (file_lock, 3.0.139)
cmd_queue() {  # queue <project> | queue move <project> <task id> <position>: the queued prompts and their order
  local sub="${1:-}" p id pos f list n i b new w t bad="" lk
  case "$sub" in
    move)
      p="${2:-}"; id="${3:-}"; pos="${4:-}"; need_proj "$p"
      { is_num "$pos" && [ "$pos" -ge 1 ]; } || die "usage: flarmony queue move <project> <task id> <position from 1>"
      [ -n "$(queue_files "$p")" ] || die "$id is not in $p's queue"
      lk="$(queue_lock "$p")"
      file_lock "$lk" || die "$(tl "sıra şu an değişiyor; biraz sonra yeniden dene" "the queue is being changed now: try again in a moment")"
      list="$(queue_files "$p")"
      f="$(printf '%s\n' "$list" | grep -E "/[0-9]+_${id}\\.md$" | head -n 1)"
      [ -n "$f" ] || { file_unlock "$lk"; die "$id is not in $p's queue"; }
      list="$(printf '%s\n' "$list" | grep -v -x -F "$f")"
      n="$(printf '%s\n' "$list" | grep -c .)"; [ "$pos" -gt $(( n + 1 )) ] && pos=$(( n + 1 ))
      new="$(printf '%s\n' "$list" | awk -v f="$f" -v pos="$pos" 'NF { c++; if (c == pos) print f; print } END { if (pos > c) print f }')"
      # renumber 10, 20, 30… (three digits from ten prompts on: "100_" sorts before "20_"). Each prompt goes straight to its
      # new name and is a *.md at every moment: before 3.0.139 all went through .ren names first, and a move that stopped
      # half way left prompts nobody saw any more. The name holds the task's id, so another file has the new name only when
      # one id is queued twice: then the next number. (Paths can hold spaces, "~/Lets Work/…": one path per line.)
      i=0; w=2; [ "$n" -ge 9 ] && w=3
      while IFS= read -r f; do
        [ -n "$f" ] || continue
        i=$(( i + 1 )); b="$(basename "$f")"; b="${b#*_}"; n=$(( i * 10 ))
        t="$(dirname "$f")/$(printf '%0*d' "$w" "$n")_$b"
        while [ "$t" != "$f" ] && [ -e "$t" ]; do n=$(( n + 1 )); t="$(dirname "$f")/$(printf '%0*d' "$w" "$n")_$b"; done
        [ "$t" = "$f" ] || mv "$f" "$t" || bad=1
      done <<QUEUE_ORDER
$new
QUEUE_ORDER
      file_unlock "$lk"
      [ -z "$bad" ] || die "$(tl "sıra tam değişmedi (bir dosyanın adı değiştirilemedi); hiçbir görev kaybolmadı, sıraya bakıp yeniden dene" "the order did not change fully (a file could not be renamed); no task is lost: look at the queue and try again")"
      log_ev QUEUE-MOVED "project=$p task=$id to=$pos"
      queue_files "$p" | sed 's#.*/##' ;;
    *)
      p="$sub"; need_proj "$p"; queue_files "$p" | sed 's#.*/##' ;;
  esac
}

task_range() {  # task_range <project> <task>: "from to" of its last TASK-DONE (its commits), else nothing
  local old=""; [ -f "$LOG.old" ] && old="$LOG.old"   # 3.0.46: a task whose TASK-DONE was rotated out too
  awk -v p="$1" -v t="$2" '$3 == "TASK-DONE" && index(" " $0 " ", " project=" p " ") && index(" " $0 " ", " task=" t " ") {
    f = ""; o = ""; for (i = 4; i <= NF; i++) { if ($i ~ /^from=/) f = substr($i, 6); if ($i ~ /^to=/) o = substr($i, 4) } l = f " " o }
    END { print l }' ${old:+"$old"} "$LOG" 2>/dev/null
}

cmd_diff() {  # diff <project> <task> [--stat|--full]: what the task changed (its commits, from its TASK-DONE)
  local p="${1:-}" t="${2:-}" r a b dir n
  need_proj "$p"; [ -n "$t" ] || die "usage: flarmony diff <project> <task> [--stat|--full]"
  r="$(task_range "$p" "$t")"; a="${r% *}"; b="${r#* }"
  # before 26 Nov TASK-DONE had no commits: the ones made in the task's time (3.0.9, ranges_backfill)
  # 3.0.16: also when HEAD did not move (its commits on another branch: shaman-healer S45)
  if [ -z "$a" ] || [ "$a" = - ] || [ -z "$b" ] || [ "$b" = - ] || [ "$a" = "$b" ]; then r="$(range_of "$p" "$t")"; [ -n "$r" ] && { a="${r% *}"; b="${r#* }"; }; fi
  dir="$(proj_path "$p")"
  # no commits only when the record says so (from = to); a range found nowhere is said to be unknown (3.0.48:
  # "made no commits" stood for both)
  if [ -n "$a" ] && [ "$a" != - ] && [ "$a" = "$b" ]; then echo "$t made no commits"; return 0; fi
  if [ -z "$a" ] || [ "$a" = - ] || [ -z "$b" ] || [ "$b" = - ]; then echo "$t: its commits are not known (no commit range in the record)"; return 0; fi
  # 3.0.64 (a failed read still answered 0 with an empty or partial patch): both ends must be there, and a
  # git error ends the answer with "# could not read …" and status 1, which the app shows instead of a patch
  git -C "$dir" rev-parse -q --verify "$b^{commit}" > /dev/null 2>&1 || { echo "$b is not in $dir any more"; return 1; }
  if [ "$a" = "$EMPTY_TREE" ]; then
    echo "# $p $t: the repo's first commits, up to $b"
    git -C "$dir" log --format='- %h %s' "$b" 2>/dev/null
  else
    git -C "$dir" rev-parse -q --verify "$a^{commit}" > /dev/null 2>&1 || { echo "$a is not in $dir any more"; return 1; }
    echo "# $p $t: $a..$b"
    git -C "$dir" log --format='- %h %s' "$a..$b" 2>/dev/null
  fi
  n="$(git -C "$dir" diff --stat "$a" "$b" 2>/dev/null)" || { echo "# could not read the diff: git could not compare the two commits"; return 1; }
  [ -z "$n" ] || printf '%s\n' "$n" | tail -n 40
  [ "${3:-}" = --stat ] && return 0
  echo
  # 2000 lines in the app's view; --full all of it, and a cut view says how much more there is (3.0.41)
  local d e rc=0
  d="$(mktemp "${TMPDIR:-/tmp}/flarmony-diff.XXXXXX")" || { echo "# could not read the diff: no temp file"; return 1; }
  e="$d.err"
  git -C "$dir" diff "$a" "$b" > "$d" 2> "$e" || rc=$?
  if [ "$rc" != 0 ]; then
    [ "${3:-}" = --full ] && cat "$d"
    echo "# could not read the diff (git: $(head -n 1 "$e" | tr -d '\r' | cut_text 200))"
    rm -f "$d" "$e"; return 1
  fi
  if [ "${3:-}" = --full ]; then cat "$d"; rm -f "$d" "$e"; return 0; fi
  n="$(wc -l < "$d" | tr -d ' ')"
  head -n 2000 "$d"
  [ "$n" -le 2000 ] || printf '\n# cut: %s more lines (flarmony diff %s %s --full)\n' "$(( n - 2000 ))" "$p" "$t"
  rm -f "$d" "$e"
}

reasons_file() { printf '%s/reasons/%s' "$STATE" "$1"; }
reason_of() {  # reason_of <project> <task>: the reviewer's last word on it (why it was accepted or not), else nothing
  awk -F'|' -v t="$2" '$1 == t { r = $3 } END { print r }' "$(reasons_file "$1")" 2>/dev/null
}
notes_entry() {  # notes_entry <project> <task>: the last review_notes.md entry about that task, whole (3.0.8), else nothing
  # An entry is a "- " (or "* ") line with the indented lines under it. It is about the task when the task is the first
  # id of its kind in it (same letters: K131 for a K task, past "Q65", past the "QR Reviewer - 16 - 26.11.2026" head;
  # an entry about LS33 that names LS32 on the way is not LS32's).
  awk -v t="$2" '
    function idfirst(s, pre,   i, r, c, d) {   # pre may hold a "-" (MY-APP12, 3.0.146)
      sub(/^[A-Za-z][A-Za-z]* Reviewer - [0-9][0-9]* - [0-9.][0-9.]*/, "", s); c = ""
      if (pre == "") return ""
      while ((i = index(s, pre)) > 0) {
        if (i > 1) c = substr(s, i - 1, 1)
        r = substr(s, i + length(pre)); d = ""
        while (substr(r, length(d) + 1, 1) ~ /[0-9]/) d = d substr(r, length(d) + 1, 1)
        if (d != "" && c !~ /[A-Za-z0-9]/ && substr(r, length(d) + 1, 1) !~ /[A-Za-z0-9]/) return pre d
        c = substr(pre, length(pre), 1); s = r
      }
      return ""
    }
    function flush() { if (e != "" && idfirst(e, pre) == t) last = e; e = "" }
    BEGIN { pre = t; sub(/[0-9]+$/, "", pre) }
    /^[-*][ \t]/ { flush(); e = $0; sub(/^[-*][ \t]+/, "", e); next }
    /^[ \t]+[^ \t]/ && e != "" { l = $0; sub(/^[ \t]+/, "", l); e = e " " l; next }
    { flush() }
    END { flush(); gsub(/[|\r]/, "/", last); print last }' "$(reports_dir "$1")/review_notes.md" 2>/dev/null
}
reason_cut() {  # reason_cut [n]: a reason of at most n (1200) bytes, cut at the end of a sentence when it is longer
  awk -v n="${1:-1200}" "$UCUT_AWK"'{ if (length($0) <= n) { print; next }
         s = ucut($0, n); i = 0
         for (k = n - 1; k > n / 3; k--) if (substr(s, k, 2) ~ /^[.;] $/) { i = k; break }
         print (i ? substr(s, 1, i) : s) " …" }'
}
reasons_fill() {  # reasons_fill <project> <run> <ids> <--reasons text> [backfill]: every outcome gets a reason (3.0.3)
  # one the reviewer left out of --reasons comes from its review_notes.md entry for that task; with none, REASON-MISSING
  local p="$1" rn="$2" t w
  for t in $(printf '%s' "$3" | tr ',;' '  '); do
    case "$t" in -|*[!A-Za-z0-9_.-]*) continue ;; esac
    # given in this call and kept (3.0.146: by the file, not by the words: one that could not be written, or whose id was
    # not taken, was neither shown nor missed)
    [ "${5:-}" != backfill ] && printf '%s' "$4" | grep -qF -- "$t" && awk -F'|' -v t="$t" -v r="$rn" '$1 == t && $2 == r { f = 1 } END { exit !f }' "$(reasons_file "$p")" 2> /dev/null && continue
    w="$(notes_entry "$p" "$t" | reason_cut)"
    if [ -n "$w" ] && mkdir -p "$STATE/reasons" && { printf '%s|%s|%s\n' "$t" "$rn" "(review_notes) $w" >> "$(reasons_file "$p")"; } 2> /dev/null; then :
    elif [ "${5:-}" = backfill ]; then
      log_ev REASON-MISSING "project=$p task=$t run=$rn via=backfill"   # 3.0.8: the backfill says so too
    else
      log_ev REASON-MISSING "project=$p task=$t run=$rn"
      echo "WARN no reason for $t: give it with --reasons \"$t: <why>\" (the app shows it with the task)"
    fi
  done
}
reasons_backfill() {  # once (3.0.8): outcomes logged before reasons_fill get theirs from review_notes.md too
  local m="$STATE/reasons/.backfilled3" p t rn f
  [ -f "$m" ] && return 0
  mkdir -p "$STATE/reasons"
  # 3.0.5's backfill took any entry that named the task, some of them a neighbour's, 3.0.7's only an entry's first line
  # (and lost K131, whose entry starts with a question): those are all taken again, from whole entries (3.0.8)
  for f in "$STATE"/reasons/*; do
    [ -f "$f" ] || continue
    grep -v '^[^|]*|[^|]*|(review_notes) ' "$f" > "$f.tmp.$$"
    if [ $? -le 1 ]; then mv "$f.tmp.$$" "$f"; else rm -f "$f.tmp.$$"; fi   # 2: it could not be read
  done
  awk '$3 == "REVIEW-OUTCOME" { p = t = r = ""
      for (i = 4; i <= NF; i++) { if ($i ~ /^project=/) p = substr($i, 9); if ($i ~ /^task=/) t = substr($i, 6); if ($i ~ /^run=/) r = substr($i, 5) }
      if (p != "" && t != "") print p, t, r }' "$LOG" 2>/dev/null | sort -u | while read -r p t rn; do
    proj_get "$p" 1 > /dev/null 2>&1 || continue
    # a drill's outcomes are an earlier drill's, its folder gone (3.0.9: 3.0.8's backfill wrote 7 REASON-MISSING for them)
    [ "$p" = drill ] && continue
    [ -n "$(reason_of "$p" "$t")" ] && continue
    reasons_fill "$p" "${rn:-0}" "$t" "" backfill
  done
  : > "$m"
}
reasons_backfill_tasks() {  # (3.0.11) tasks with no REVIEW-OUTCOME get their review_notes entry too. 3.0.65 ("import surviving
  # notes, and retry when the evidence becomes available"): again every hour, for the tasks of the
  # last 30 days still without a reason (a reviewer may write the entry later); once for all before that
  local m="$STATE/reasons/.backfilled4" p t w from=0
  if [ -f "$m" ]; then
    [ "$(age "$m")" -ge 3600 ] || return 0
    from=$(( $(now) - 30 * 86400 ))
  fi
  mkdir -p "$STATE/reasons"
  awk -v from="$from" '$3 == "TASK-DONE" && substr($2, 3) + 0 >= from { p = t = ""
      for (i = 4; i <= NF; i++) { if ($i ~ /^project=/) p = substr($i, 9); if ($i ~ /^task=/) t = substr($i, 6) }
      if (p != "" && p != "drill" && t != "") print p, t }' "$LOG" 2>/dev/null | sort -u | while read -r p t; do
    proj_get "$p" 1 > /dev/null 2>&1 || continue
    case "$t" in *[!A-Za-z0-9_.-]*) continue ;; esac
    [ -n "$(reason_of "$p" "$t")" ] && continue
    w="$(notes_entry "$p" "$t" | reason_cut)"
    [ -n "$w" ] && printf '%s|%s|%s\n' "$t" - "(review_notes) $w" >> "$(reasons_file "$p")"
  done
  : > "$m"
}
reasons_missing_open() {  # reasons_missing_open <project>: its tasks finished or decided in the last 30 days with no
  # reason (at most 10). 3.0.64 (40 of 402 finished tasks had no reason and this list said none): from every
  # TASK-DONE too, not only REVIEW-OUTCOME, so a task finished while no decision reached the log is named as well. A task
  # the reviewer has yet to look at (unreviewed_of) or one still running is left for its review.
  local p="$1" t skip
  skip=" $(unreviewed_of "$p" 2>/dev/null | tr '\n' ' ')"
  [ "$(kv_get "$EXECS/$p" state 2>/dev/null)" = working ] && skip="$skip$(kv_get "$EXECS/$p" task 2>/dev/null) "
  awk -v p="$p" -v from=$(( $(now) - 30 * 86400 )) '($3 == "REVIEW-OUTCOME" || $3 == "TASK-DONE") && $2 ~ /^t=/ && substr($2, 3) + 0 >= from && index(" " $0 " ", " project=" p " ") {
      for (i = 4; i <= NF; i++) if ($i ~ /^task=/) print substr($i, 6) }' "$LOG" 2>/dev/null | awk '!s[$0]++' | while read -r t; do
    case "$t" in ""|*[!A-Za-z0-9_.-]*) continue ;; esac
    case "$skip " in *" $t "*) continue ;; esac
    [ -n "$(reason_of "$p" "$t")" ] && continue
    [ -n "$(notes_entry "$p" "$t")" ] && continue   # (its entry is taken at the next reviewer end or backfill)
    printf '%s\n' "$t"
  done | head -n 10 | paste -s -d, -
}
reasons_add() {  # reasons_add <project> <run> "<id>: <text>; <id>: <text>"
  local p="$1" rn="$2" s="$3" item id txt
  mkdir -p "$STATE/reasons"
  printf '%s\n' "$s" | tr ';' '\n' | while IFS= read -r item; do
    id="$(printf '%s' "$item" | sed -n 's/^[[:space:]]*\([A-Za-z0-9_.-]*\)[[:space:]]*:.*/\1/p')"   # as the outcomes (MY-APP12)
    txt="$(printf '%s' "$item" | sed 's/^[^:]*:[[:space:]]*//' | tr '|\r\n' '/  ' | cut_text 300)"
    [ -n "$id" ] && [ -n "$txt" ] && printf '%s|%s|%s\n' "$id" "$rn" "$txt" >> "$(reasons_file "$p")"
  done
}
