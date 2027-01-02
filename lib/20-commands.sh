# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). commands.

# ---------------------------------------------------------------------------------------------------- commands

cmd_acquire() {
  [ $# -ge 3 ] || die "usage: flarmony acquire <project> <task> <step> [--wait D] [--prio N] [--max D]"
  local p="$1" task step wait_s=$(( WAIT_MIN * 60 )) prio="" max="$MAX_HOLD_MIN" token since t0 n deadline
  local new=0 logged=0 last_log got waited holder kept=1 nap
  need_proj "$p"; task="$(clean "$2")"; step="$(clean "$3")"; shift 3
  while [ $# -gt 0 ]; do
    [ $# -ge 2 ] || die "acquire: $1 needs a value"
    case "$1" in
      --wait) wait_s="$(parse_dur "${2:-}")" || exit 2; shift 2 ;;
      --prio) is_num "${2:-}" || die "bad --prio"; prio="$2"; shift 2 ;;
      --max) max="$(parse_dur "${2:-}")" || exit 2; max=$(( (max + 59) / 60 )); shift 2 ;;
      *) die "acquire: unknown option $1" ;;
    esac
  done
  [ -n "$prio" ] || prio="$(default_prio "$p")"
  mkdir -p "$STATE" || die "cannot create $STATE"
  queue_gc
  token="$(new_token)"; t0="$(now)"
  since=""
  [ -f "$QUEUE/$p" ] && since="$(field since "$(head -n 1 "$QUEUE/$p")")"
  is_num "$since" || { since="$t0"; new=1; }
  deadline=$(( t0 + wait_s )); last_log="$t0"
  SLEEP_PID=""
  trap 'kill "$SLEEP_PID" 2>/dev/null; ticket_park "$p"; exit 143' TERM INT HUP
  while :; do
    ticket_write "$p" "$task" "$step" "$prio" "$since" waiting 2> /dev/null || kept=0
    got=0; TAKEN_FROM=""
    if head_ok "$p"; then
      if take "$p" "$task" "$step" "$prio" "$max" "$token"; then got=1
      elif takeover "$p" "$task" "$step" "$prio" "$max" "$token"; then got=2; fi
    fi
    if [ "$got" -gt 0 ]; then
      rm -f "$QUEUE/$p"; trap - TERM INT HUP
      waited=$(( $(now) - since ))
      if [ "$got" = 2 ]; then
        log_ev STALE-TAKEN "project=$p task=$task step=$step prio=$prio waited=$waited from=[$TAKEN_FROM]"
        echo "STALE-TAKEN $TAKEN_FROM"
      else
        log_ev ACQUIRED "project=$p task=$task step=$step prio=$prio waited=$waited"
        echo "ACQUIRED"
      fi
      echo "token=$token waited=$waited"
      return 0
    fi
    n="$(now)"
    if [ -d "$LOCK" ]; then holder="$(lock_line)"; else holder="free, behind $(queue_ahead "$p")"; fi
    if [ "$new" = 1 ] && [ "$logged" = 0 ]; then
      log_ev WAIT-START "project=$p task=$task step=$step prio=$prio position=$(queue_pos "$p") holder=[$holder]"
      logged=1
    fi
    if [ "$n" -ge "$deadline" ]; then
      ticket_park "$p"; trap - TERM INT HUP
      [ "$wait_s" -gt 0 ] && log_ev WAIT-PARKED "project=$p task=$task step=$step waited=$(( n - since )) holder=[$holder]"
      if [ -d "$LOCK" ]; then lock_line; else echo "FREE but queued behind $(queue_ahead "$p")"; fi
      if [ "$kept" = 1 ]; then echo "QUEUED position=$(queue_pos "$p") waited=$(( n - since )) (place kept; call again within ${PARK_TTL_MIN} min)"
      else echo "QUEUED waited=$(( n - since )) (place NOT kept: $QUEUE cannot be written; is the disk full?)"; fi
      [ "$(field project "$holder")" = "$p" ] && echo "NOTE the lock is held by this project ($p): release it if that step is over"
      return 1
    fi
    if [ $(( n - last_log )) -ge 600 ]; then
      log_ev WAITING "project=$p task=$task step=$step waited=$(( n - since )) holder=[$holder]"
      last_log="$n"
    fi
    nap="$POLL_SEC"; [ $(( deadline - n )) -ge "$nap" ] || nap=$(( deadline - n ))   # not past its --wait (3.0.141)
    sleep "$nap" & SLEEP_PID=$!
    wait "$SLEEP_PID"
  done
}

cmd_refresh() {
  [ $# -ge 1 ] || die "usage: flarmony refresh <project> [--token T]"
  need_proj "$1"
  local g="" rc
  [ -d "$LOCK" ] && heavy_gate && g=1
  refresh_in ${1+"$@"}; rc=$?
  [ -z "$g" ] || heavy_gate_end
  return "$rc"
}
refresh_in() {  # cmd_refresh, inside the gate
  local p="$1" token="" l t m n
  shift
  [ "${1:-}" = --token ] && token="${2:-}"
  [ -d "$LOCK" ] || { echo "not held" >&2; return 1; }
  l="$(lock_line)"
  [ "$(field project "$l")" = "$p" ] || { echo "not ours: $l" >&2; return 1; }
  if [ -n "$token" ] && [ "$(field token "$l")" != "$token" ]; then echo "not ours (lost): $l" >&2; return 1; fi
  t="$(field t "$l")"; m="$(field max "$l")"; n="$(now)"
  if is_num "$t" && is_num "$m" && [ $(( n - t )) -gt $(( m * 60 )) ]; then
    if [ ! -f "$LOCK/overdue" ]; then
      : > "$LOCK/overdue"
      log_ev OVERDUE "project=$p task=$(field task "$l") step=$(field step "$l") held=$(( n - t )) max=$(( m * 60 ))"
    fi
    echo "OVERDUE: held $(fmt_dur $(( n - t ))) > max ${m}m; not refreshed, stale after ${STALE_MIN} more minutes" >&2
    return 1
  fi
  touch -c "$OWNER"   # -c: never makes one
}

cmd_release() {
  [ $# -ge 1 ] || die "usage: flarmony release <project> [--token T]"
  need_proj "$1"
  local g="" rc
  [ -d "$LOCK" ] && heavy_gate && g=1
  release_in ${1+"$@"}; rc=$?
  [ -z "$g" ] || heavy_gate_end
  return "$rc"
}
release_in() {  # cmd_release, inside the gate
  local p="$1" token="" l t held=""
  shift
  [ "${1:-}" = --token ] && token="${2:-}"
  if [ ! -d "$LOCK" ]; then echo "not held" >&2; return 1; fi
  l="$(lock_line)"
  [ "$(field project "$l")" = "$p" ] || { echo "not ours: $l" >&2; return 1; }
  if [ -n "$token" ] && [ "$(field token "$l")" != "$token" ]; then echo "not ours (lost): $l" >&2; return 1; fi
  t="$(field t "$l")"; is_num "$t" && held=" held=$(( $(now) - t ))"
  # Rename first, then check it is still the lock we inspected (a takeover may have replaced it in between).
  if ! mv "$LOCK" "$STATE/.release.$$" 2>/dev/null; then echo "not held" >&2; return 1; fi
  if [ "$(head -n 1 "$STATE/.release.$$/owner.txt" 2>/dev/null)" != "$l" ]; then
    mv "$STATE/.release.$$" "$LOCK" 2>/dev/null || rm -rf "$STATE/.release.$$"
    echo "not ours (changed): $(lock_line)" >&2
    return 1
  fi
  rm -rf "$STATE/.release.$$"
  log_ev RELEASED "project=$p task=$(field task "$l") step=$(field step "$l")$held"
  echo "RELEASED"
}

own_locale() {  # own_locale <command…>: becomes the command, in its caller's locale (flarmony itself runs in none, 3.0.138):
  # every one of its variables as it was, set or not (3.0.141: LC_ALL, LC_MESSAGES, LC_NUMERIC and LC_COLLATE were lost)
  local l
  unset LC_NUMERIC LC_COLLATE
  while IFS= read -r l; do [ -z "$l" ] || export "${l?}"; done <<EOF_LOC
$OWN_LOCALE
EOF_LOC
  exec "$@"
}
run_cancel() {  # cmd_run's end by a signal: what it started stops first, with everything that started, then the lock is given back
  # (3.0.141: only its own child got the signal and the lock went at once; a build that was still ending ran beside the
  # next project's heavy step. Between the lock's coming and the child's start nothing caught the signal at all)
  trap '' TERM INT HUP
  if [ -n "$apid" ]; then kill "$apid" 2> /dev/null; wait "$apid" 2> /dev/null; fi
  [ -n "$token" ] || token="$(sed -n 's/^token=\([^ ]*\).*/\1/p' "$out" 2> /dev/null)"
  [ -z "$keeper" ] || kill "$keeper" 2> /dev/null
  [ -z "$child" ] || stop_tree "$child" "${FLARMONY_STOP_SEC:-10}"
  [ -z "$token" ] || "$SELF" release "$p" --token "$token" >&2
  rm -f "$out"
  exit 143
}
cmd_run() {
  [ $# -ge 3 ] || die "usage: flarmony run <project> <task> <step> [--wait D] [--prio N] [--max D] -- <command…>"
  local p="$1" task="$2" step="$3" w="${WAIT_MIN}" pr="" mx="${MAX_HOLD_MIN}" out rc token="" keeper="" child="" apid="" in3=""
  need_proj "$p"; shift 3
  while [ $# -gt 0 ] && [ "$1" != -- ]; do
    case "$1" in --*) [ $# -ge 2 ] || die "run: $1 needs a value" ;; esac   # (3.0.141: it looped for ever)
    case "$1" in
      --wait) w="${2:-}"; shift 2 ;;
      --prio) pr="${2:-}"; shift 2 ;;
      --max) mx="${2:-}"; shift 2 ;;
      *) die "run: unknown option $1 (the command goes after --)" ;;
    esac
  done
  [ "${1:-}" = -- ] || die "run: missing -- before the command"
  shift
  [ $# -ge 1 ] || die "run: no command after --"
  [ -n "$pr" ] || pr="$(default_prio "$p")"
  # acquire runs as our child in the background: a TERM while we wait stops it, and a lock it got just before that
  # is released again (run_cancel, from here to the end).
  mkdir -p "$STATE" || die "cannot create $STATE"
  out="$STATE/.run.$$"
  # the command reads what was piped or sent from a file into `flarmony run`, said outright (3.0.141): bash may give a
  # command it starts in the background nothing to read, and an import from a pipe would then end well with no rows
  if [ -p /dev/stdin ] || [ -f /dev/stdin ]; then exec 3<&0; in3=1; fi
  trap run_cancel TERM INT HUP
  "$SELF" acquire "$p" "$task" "$step" --wait "$w" --prio "$pr" --max "$mx" > "$out" 2>&1 3<&- &
  apid=$!
  wait "$apid"; rc=$?; apid=""
  cat "$out" >&2
  token="$(sed -n 's/^token=\([^ ]*\).*/\1/p' "$out")"
  rm -f "$out"
  if [ "$rc" -ne 0 ]; then
    trap - TERM INT HUP
    if [ "$rc" = 1 ]; then echo "NOT-RUN: heavy lock not acquired within --wait $w; the command did not run" >&2; return 75; fi
    return "$rc"
  fi
  # The keeper must not hold our stdout/stderr (a caller reading them would wait for its sleep) and must take its
  # sleep with it when killed.
  (
    trap 'kill "$s" 2>/dev/null; exit 0' TERM
    while :; do
      sleep "$REFRESH_SEC" & s=$!
      wait "$s"
      "$SELF" refresh "$p" --token "$token" || exit 0
    done
  ) >/dev/null 2>&1 3<&- &
  keeper=$!
  if [ -n "$in3" ]; then own_locale "$@" <&3 3<&- & else own_locale "$@" & fi
  child=$!
  [ -z "$in3" ] || exec 3<&-
  wait "$child"; rc=$?
  trap - TERM INT HUP
  kill "$keeper" 2>/dev/null; wait "$keeper" 2>/dev/null
  "$SELF" release "$p" --token "$token" >&2 || echo "flarmony run: the lock was no longer ours at the end (taken over after it went stale)" >&2
  return "$rc"
}

cmd_lock() { if [ -d "$LOCK" ]; then lock_line; else echo FREE; fi; }

TOTAL_BY_RUN=""   # 1 inside cmd_run_ended: the run's own end counts its time and tokens
cmd_task() {
  local sub="${1:-}" p="${2:-}" id f n prio="" status="done" said="" busy cnt s rf
  [ -n "$sub" ] && [ -n "$p" ] && [ -n "${3:-}" ] || die "usage: flarmony task start|done <project> <task> [--prio N | --status S]"
  need_proj "$p"; id="$(clean "$3")"; shift 3
  while [ $# -gt 0 ]; do
    [ $# -ge 2 ] || die "task: $1 needs a value"
    case "$1" in
      --prio) is_num "${2:-}" || die "bad --prio"; prio="$2"; shift 2 ;;
      # "Done", "done — …" are done, everywhere the same word (3.0.141: "Done" went past the project's test gate)
      --status) status="$(clean "${2:-}")"; said="$status"; status_ok "$status" && status="done"; shift 2 || die "--status needs a value" ;;
      *) die "task: unknown option $1" ;;
    esac
  done
  mkdir -p "$EXECS"; f="$EXECS/$p"; n="$(now)"
  case "$sub" in
    start)
      # what stopped or paused everything since its prompt was offered (3.0.141)
      if halted; then echo "HOLD reason=halt"; return 1; fi
      if proj_dryrun "$p"; then echo "HOLD reason=dryrun"; return 1; fi
      local sl hd0 tr0 sid=""
      hd0="$(task_head "$(proj_path "$p")")"; tr0="$(task_tree "$(proj_path "$p")" "$(reports_dir "$p")")"   # 3.0.59: limit_requeue
      [ -f "$(runs_dir "$p")/current" ] && sid="$(kv_get "$(runs_dir "$p")/current" sid)"
      # the count of the slots and the taking of one are one step (3.0.141: two projects could take the last one)
      file_lock "$STATE/slots" || { echo "HOLD reason=busy (another task is starting; try again)"; return 1; }
      busy="$(busy_list "$p")"; cnt="$(count_words "$busy")"; sl="$(slots_now)"
      if [ "$cnt" -ge "$sl" ]; then
        file_unlock "$STATE/slots"
        if [ "$(kv_get "$f" held_task)" != "$id" ]; then
          log_ev WAIT-SLOT "project=$p task=$id busy=$(echo "$busy" | tr ' ' ',')"
          kv_set "$f" held_task "$id"
        fi
        echo "HOLD slots=$cnt/$sl busy=$(echo "$busy" | tr ' ' ',')"
        return 1
      fi
      [ -n "$prio" ] || prio="$(kv_get "$f" pending_prio)"
      is_num "$prio" || prio="$(proj_prio "$p")"
      if ! kv_set "$f" state working task "$id" prio "$prio" since "$n" last_activity "$n" pending_prio "" held_task "" \
                       start_head "$hd0" start_tree "$tr0" session "$sid"; then
        file_unlock "$STATE/slots"; echo "HOLD reason=state-not-written"; return 1   # (3.0.141: STARTED was said)
      fi
      file_unlock "$STATE/slots"
      log_ev TASK-START "project=$p task=$id prio=$prio${sid:+ session=$sid}"
      echo "STARTED task=$id prio=$prio"
      ;;
    done)
      s="$(kv_get "$f" since)"; is_num "$s" || s="$n"
      local h0 h1 sid rs br
      # 3.0.16: the worse of the report's Status line and --status (FU36 "Status: partial" was logged done, the
      # success rate counted every half-done task); a run that ended before task done stays incomplete
      rs="$(task_status "$p" "$id")"
      if [ -n "$rs" ] && ! status_ok "$rs" && status_ok "$status"; then
        status="$(printf '%s' "$rs" | LC_ALL=C tr '[:upper:]' '[:lower:]' | sed 's/^[^a-z]*//; s/[^a-z-].*//')"; [ -n "$status" ] || status=unclear
      fi
      if [ "$(kv_get "$f" state)" = working ] && [ -n "$(kv_get "$f" task)" ] && [ "$(kv_get "$f" task)" != "$id" ]; then
        echo "NOT-RECORDED: $p is working on $(kv_get "$f" task), not on $id" >&2; return 1   # a late end of an older task (3.0.141)
      fi
      # said again (3.0.141, a task: the same end twice in half a minute, counted as two tasks)
      if [ "$(kv_get "$f" state)" != working ] && [ "$(kv_get "$f" last_task)" = "$id" ] && [ "$(kv_get "$f" last_status)" = "$status" ]; then
        echo "DONE task=$id (already recorded)"; return 0
      fi
      h0="$(kv_get "$f" start_head)"; h1="$(task_head "$(proj_path "$p")")"; sid="$(kv_get "$f" session)"
      # 3.0.16: HEAD did not move, yet the task may have committed on another branch (S45 on savas-hazirligi)
      if [ -n "$h0" ] && [ "$h0" = "$h1" ]; then
        br="$(range_between "$(proj_path "$p")" "$s" "$n")"
        # commits only: a no-commit range (from = to, 3.0.51) keeps this task's own HEAD
        [ -n "$br" ] && [ "${br%|*}" != "${br#*|}" ] && { h0="${br%|*}"; h1="${br#*|}"; }
      fi
      # its own file first, one writer (this task's end), so the queue's hold stands if the next writes fail (3.0.47)
      mkdir -p "$STATE/tasks" && printf '%s %s %s\n' "$id" "$status" "$n" > "$STATE/tasks/$p.last.tmp.$$" && mv "$STATE/tasks/$p.last.tmp.$$" "$STATE/tasks/$p.last"
      kv_set "$f" state idle task "" last_activity "$n" session "" last_task "$id" last_status "$status" last_done_at "$n" last_head "$h1" check_due "$id $h0 $h1 $n" ||
        { echo "NOT-RECORDED: $f could not be written; run flarmony task done $p $id again" >&2; return 1; }
      # the commit the nightly push may send (3.0.60): with a gate, once it passes (gate_record); without, a task done
      [ -z "$(gate_cmd "$p")" ] && status_ok "$status" && ok_head_set "$p" "$h1"
      log_ev TASK-DONE "project=$p task=$id status=$status took=$(( n - s ))${h0:+ from=$h0}${h1:+ to=$h1}${sid:+ session=$sid}${said:+ said=$said}"
      # a task of a Terminal session counts here; a background run's when the run ends (cmd_run_ended, 3.0.135)
      if [ -z "$sid$TOTAL_BY_RUN" ] && [ ! -f "$(runs_dir "$p")/current" ]; then total_add "$p" task "$s" "$n"; fi
      protected_check "$p" "$id" "$h0" "$h1"
      secret_check "$p" "$id" "$h0" "$h1"
      kv_set "$f" check_due ""
      echo "DONE task=$id took=$(fmt_dur $(( n - s )))"
      if [ -d "$LOCK" ] && [ "$(field project "$(lock_line)")" = "$p" ]; then
        echo "WARN heavy lock still held by $p: $(lock_line) — release it"
      fi
      for rf in "$RESID/$p"__*; do
        [ -f "$rf" ] && [ "$(kv_get "$rf" project)" = "$p" ] && echo "WARN still registered as running: $(kv_get "$rf" what) (until $(fmt_local "$(kv_get "$rf" until)"))"
      done
      ;;
    *) die "usage: flarmony task start|done <project> <task>" ;;
  esac
  return 0
}

cmd_tick() {
  [ $# -ge 1 ] || die "usage: flarmony tick <project>"
  local p="$1" f n la state base iv dir notes="" ov prompt pp b busy cnt word prev previv mode disp=0 hd qw
  need_proj "$p"
  [ "${2:-}" = --dispatch ] && disp=1
  mode="$(mode_of "$p")"
  mkdir -p "$EXECS"; f="$EXECS/$p"; n="$(now)"
  queue_gc
  if [ ! -f "$f" ]; then kv_set "$f" state idle; kv_set "$f" last_activity "$n"; fi
  kv_set "$f" last_tick "$n"
  la="$(kv_get "$f" last_activity)"; is_num "$la" || la="$n"
  state="$(kv_get "$f" state)"
  # an interactive session that ended in the middle of a task (3.0.141: its next one was told CONTINUE for ever)
  if [ "$state" = working ] && ! run_active "$p"; then
    prev="$(kv_get "$f" since)"
    if is_num "$prev" && [ $(( n - prev )) -ge $(( WORKING_TTL_MIN * 60 )) ]; then
      cmd_task "done" "$p" "$(kv_get "$f" task)" --status incomplete > /dev/null; state="$(kv_get "$f" state)"
    fi
  fi
  if is_night "$n"; then base="$TICK_NIGHT_MIN"; else base="$TICK_DAY_MIN"; fi
  ov="$(resident_overdue "$p")"
  [ -n "$ov" ] && notes="$notes note=resident-overdue:$ov"
  if [ "$state" != working ] && [ -d "$LOCK" ] && [ "$(field project "$(lock_line)")" = "$p" ]; then
    notes="$notes note=heavy-lock-held"
  fi
  prompt="$(prompt_file "$p")"
  if [ "$state" != working ]; then
    # the reviewer queues prompts in <reports>/queue/; the next one becomes next_prompt.md when this executor may take it
    if { [ "$mode" = interactive ] && [ "$disp" = 0 ]; } || { [ "$mode" = headless ] && [ "$disp" = 1 ]; }; then
      promote_next "$p"
    fi
  fi
  iv="$base"
  if [ "$state" = working ]; then
    dir="CONTINUE task=$(kv_get "$f" task)"
  elif [ "$mode" = off ]; then
    dir="PAUSED reason=off"; iv="$TICK_PAUSED_MIN"
  elif [ "$mode" = headless ] && [ "$disp" = 0 ]; then
    # headless projects are run by `flarmony dispatch`; an interactive session left open must not take prompts too
    dir="PAUSED reason=headless"; iv="$TICK_PAUSED_MIN"
  elif [ ! -f "$prompt" ]; then
    dir=IDLE
    # 3.0.59: a queue that waits for the reviewer says so ("Şimdi başlat" said "no work queued" for 28 hours)
    hd="$(held_after "$p")"
    if [ -n "$(queue_files "$p")" ]; then
      if [ -n "$hd" ]; then dir="IDLE reason=held after=${hd%%|*}"
      else
        # 3.0.107: and so does one that waits for another task (# depends:), a prompt being written,
        # the night, the project's hours or its daily cap
        qw="$(queue_why "$p")"; [ -n "$qw" ] && dir="IDLE reason=$qw"
      fi
    fi
    [ $(( n - la )) -ge $(( IDLE_AFTER_MIN * 60 )) ] && iv="$TICK_IDLE_MIN"
  elif ! prompt_complete "$prompt"; then
    dir=IDLE; notes="$notes note=prompt-incomplete"
  else
    pp="$(prompt_prio "$prompt" "$p")"; b="$(budget_now)"
    if secret_held "$p"; then dir="HOLD reason=secret"
    elif gate_pending "$p"; then dir="HOLD reason=gate"
    elif projset_unread "$p" || policy_unread; then dir="PAUSED reason=settings"; iv="$TICK_PAUSED_MIN"
    elif prompt_night "$prompt" && ! is_night "$n"; then dir="PAUSED reason=night"; iv="$TICK_PAUSED_MIN"
    elif ! proj_in_hours "$p" "$n"; then dir="PAUSED reason=hours"; iv="$TICK_PAUSED_MIN"
    elif halted; then dir="PAUSED reason=halt"; iv="$TICK_PAUSED_MIN"
    elif [ "$b" = stop ]; then dir="PAUSED reason=budget-stop"; iv="$TICK_PAUSED_MIN"
    elif [ "$b" = tight ] && [ "$pp" -gt 1 ]; then dir="PAUSED reason=budget-tight"; iv="$TICK_PAUSED_MIN"
    elif [ "$pp" -gt 1 ] && share_over "$p"; then dir="PAUSED reason=share"; iv="$TICK_PAUSED_MIN"
    else
      busy="$(busy_list "$p")"; cnt="$(count_words "$busy")"
      if [ "$cnt" -ge "$(slots_now)" ]; then dir="HOLD reason=slots busy=$(echo "$busy" | tr ' ' ',')"
      elif proj_dryrun "$p"; then
        # a dry run: the task would start now; it is logged once and stays where it is
        dir="PAUSED reason=dryrun"; iv="$TICK_PAUSED_MIN"
        if [ "$(kv_get "$f" dry_logged)" != "$(mtime "$prompt")" ]; then
          log_ev RUN-DRY "project=$p task=$(sed -n 's/^# Task \([A-Za-z0-9]*\).*/\1/p' "$prompt" | head -n 1)"
          kv_set "$f" dry_logged "$(mtime "$prompt")"
        fi
      else dir="TAKE prio=$pp"; kv_set "$f" pending_prio "$pp"; fi
    fi
  fi
  echo "$dir interval=$iv$notes"
  word="${dir%% *}"; prev="$(kv_get "$f" directive)"; previv="$(kv_get "$f" interval)"
  if [ "$word" != "$prev" ] || [ "$iv" != "$previv" ]; then
    log_ev TICK "project=$p directive=$word interval=$iv${dir#"$word"}"
    kv_set "$f" directive "$word"; kv_set "$f" interval "$iv"
  fi
  return 0
}

cmd_resident() {
  local sub="${1:-}" p="${2:-}" what f until_s="" note="" n u s stopcmd=""
  case "$sub" in
    list)
      [ -d "$RESID" ] || { echo "none"; return 0; }
      n="$(now)"; local any=0
      for f in "$RESID"/*__*; do
        [ -f "$f" ] || continue; any=1
        u="$(kv_get "$f" until)"; is_num "$u" || u="$n"
        printf '%s %s since %s until %s%s %s\n' "$(kv_get "$f" project)" "$(kv_get "$f" what)" \
          "$(fmt_local "$(kv_get "$f" since)")" "$(fmt_local "$u")" "$([ "$n" -gt "$u" ] && echo " OVERDUE")" "$(kv_get "$f" note)"
      done
      [ "$any" = 1 ] || echo "none"
      return 0 ;;
    add|rm) ;;
    *) die "usage: flarmony resident add <project> <what> --until D [--note TEXT] [--stop CMD] | rm <project> <what> | list" ;;
  esac
  [ -n "$p" ] && [ -n "${3:-}" ] || die "usage: flarmony resident $sub <project> <what> ..."
  need_proj "$p"; what="$(clean "$3")"; shift 3
  f="$RESID/${p}__${what//\//_}"; n="$(now)"
  # web's "api__db" and web__api's "db" have one file name (3.0.141)
  if [ -f "$f" ] && { [ "$(kv_get "$f" project)" != "$p" ] || [ "$(kv_get "$f" what)" != "$what" ]; }; then
    [ "$sub" = add ] || { echo "not registered: $p $what" >&2; return 1; }
    die "resident: $what has the same file as $(kv_get "$f" project)'s $(kv_get "$f" what): give it another name"
  fi
  if [ "$sub" = rm ]; then
    [ -f "$f" ] || { echo "not registered: $p $what" >&2; return 1; }
    s="$(kv_get "$f" since)"; is_num "$s" || s="$n"
    file_gone "$f" || die "resident: $f cannot be removed: $p $what is still registered"
    log_ev RESIDENT-RM "project=$p what=$what up=$(( n - s ))"
    echo "REMOVED $p $what"; return 0
  fi
  while [ $# -gt 0 ]; do
    [ $# -ge 2 ] || die "resident: $1 needs a value"
    case "$1" in
      --until) until_s="$(parse_dur "${2:-}")" || exit 2; shift 2 ;;
      --note) note="${2:-}"; shift 2 || die "--note needs a value" ;;
      --stop) stopcmd="${2:-}"; shift 2 || die "--stop needs a value" ;;
      *) die "resident: unknown option $1" ;;
    esac
  done
  [ -n "$until_s" ] || die "resident add needs --until (how long it may stay up)"
  mkdir -p "$RESID"
  u=ADD; s="$n"
  if [ -f "$f" ]; then u=EXTEND; s="$(kv_get "$f" since)"; [ -n "$stopcmd" ] || stopcmd="$(kv_get "$f" stop)"; fi
  # one write, then it is said (3.0.141: a record without its end was "registered" and never stopped)
  kv_set "$f" project "$p" what "$what" since "$s" until $(( n + until_s )) note "$note" overdue_logged 0 stop "$stopcmd" \
    || die "resident: $f cannot be written: $p $what is not registered"
  log_ev "RESIDENT-$u" "project=$p what=$what until=$(( n + until_s ))"
  echo "REGISTERED $p $what until $(fmt_local $(( n + until_s )))"
}
