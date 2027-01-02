# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). brief.

cmd_project_args() {  # project args <name> [--set "<claude flags>"]: the flags of its headless runs
  local p="${1:-}" dir
  need_proj "$p"
  dir="$(project_files "$p")" || die "cannot write rollout/$p"
  if [ "${2:-}" = --set ]; then
    # shellcheck disable=SC2016
    case "${3:-}" in *"|"*|*'`'*|*'$('*) die "flags must not contain | \` or \$(" ;; esac
    { printf '%s\n' "${3:-}" > "$dir/headless_args.txt.tmp.$$" && mv "$dir/headless_args.txt.tmp.$$" "$dir/headless_args.txt"; } 2> /dev/null || die "cannot write $dir/headless_args.txt: the flags stay as they were"
    log_ev PROJECT-ARGS "project=$p"
  fi
  head -n 1 "$dir/headless_args.txt"
}

cmd_brief() {  # machine-readable status (menu-bar app): one record per line, fields separated by "|"
  local n l t m a flags eff since x prio task step state touched act pos=0 p f st tk fo lt iv pf pfs nt u ws ev
  local mo ra rage na ss rfv qn qh hd ha sc atn="" tq=0 tp=0 pm psl pwhy eb gr gt la tf rl sq nh q tn=0 th=0 uq ub qf uc
  local fp="" ag bx by bz bw bv fd gc   # 3.0.109: values read into variables, not "$( )" (the app reads the brief)
  local NOW_HELD="${NOW_HELD:-}"; now_hold   # one moment: the clock is asked once (3.0.108)
  bar() { local _b_s; bar_v _b_s "${1:-}"; printf '%s' "$_b_s"; }   # tr '|\n' '/ ' (3.0.108)
  bar_v() { local _bv_s="${2:-}" _bv_p='|' _bv_sl=/ _bv_n=$'\n' _bv_sp=' '; _bv_s="${_bv_s//$_bv_p/$_bv_sl}"; printf -v "$1" '%s' "${_bv_s//$_bv_n/$_bv_sp}"; }   # into a variable (3.0.109)
  n="$(now)"
  read -r pm psl pwhy <<EOF
$(pilot_eval)
EOF
  eb="$(budget_mode)"; [ "$(budget_rank "$pm")" -gt "$(budget_rank "$eb")" ] && eb="$pm"
  echo "v|1"
  echo "now|$n|$(fmt_local "$n")"
  echo "budget|$(budget_mode)"
  # the pilot: its mode, the slots it allows, why, the budget that applies, its settings (reserve by day/night, week)
  echo "pilot|$pm|$psl|$pwhy|$eb|$(pilot_get on "$PILOT")|$(pilot_get reserve "$PILOT_RESERVE")|$(pilot_get reserve_night "$PILOT_RESERVE_NIGHT")|$(pilot_get week "$PILOT_WEEK")|$(pilot_tool)"   # … and the tool whose limits it watches (3.0.144)
  echo "slots|$(count_words "$(busy_list "")")|$psl"
  echo "activity|$(owner_activity)"   # the owner's last input (3.0.71; "melih|" before)
  echo "owner|$OWNER_NAME|$ASK_FILE|$ASK_LANG"   # who answers the questions, their file, their language (3.0.68)
  if [ -d "$LOCK" ]; then
    l="$(lock_line)"; t="$(field t "$l")"; m="$(field max "$l")"; flags=""; a=-1
    is_num "$t" && a=$(( n - t ))
    if is_num "$t" && is_num "$m" && [ $(( n - t )) -gt $(( m * 60 )) ]; then flags="OVERDUE"; fi
    lock_stale && flags="${flags:+$flags,}STALE"
    echo "lock|HELD|$(bar "$(field project "$l")")|$(bar "$(field task "$l")")|$(bar "$(field step "$l")")|$a|$(lock_age)|${flags:--}"
  else
    echo "lock|FREE"
  fi
  while read -r eff since p act x prio task step state touched; do
    [ -n "${p:-}" ] || continue
    if [ "$x" = 1 ]; then st=expired; f="-"; else pos=$(( pos + 1 )); f="$pos"; st="$state"; fi
    [ "$st" = waiting ] && [ "$act" = 0 ] && st="waiting-no-poll"
    echo "q|$f|$p|$task|$step|$prio|$st|$(( n - since ))|$([ "$eff" = 0 ] && [ "$prio" != 0 ] && echo 1 || echo 0)"
  done <<QUEUE
$(queue_rows)
QUEUE
  for p in $(proj_names); do
    [ -n "$fp" ] || fp="$p"   # the first project (proj_names | head -n 1)
    f="$EXECS/$p"; proj_path_v bx "$p"; rep_name_v by "$p"; pf="$bx/$by/next_prompt.md"   # prompt_file
    if [ -f "$pf" ]; then if prompt_complete "$pf"; then pfs=waiting; else pfs=writing; fi; else pfs=none; fi
    kv_get_v st "$f" state; [ -n "$st" ] || st=unknown
    kv_get_v tk "$f" task; fo="-"
    if [ "$st" = working ]; then kv_get_v bx "$f" since; is_num "$bx" && fo=$(( n - bx )); fi
    kv_get_v lt "$f" last_tick; kv_get_v iv "$f" interval; nt=0
    if is_num "$lt"; then
      lt=$(( n - lt ))
      if is_num "$iv" && [ "$lt" -gt $(( iv * 120 + 300 )) ]; then nt=1; fi
    else
      lt="-"
    fi
    proj_get_v bz "$p" 2; is_num "$bz" || bz=2; bar_v bw "$tk"; kv_get_v fd "$f" directive   # proj_prio, bar, kv_get
    echo "x|$p|$bz|$st|$bw|$fo|$lt|${iv:--}|$fd|$pfs|$nt"
    mo="$(mode_of "$p")"; ra=0; rage="-"
    echo "m|$p|$mo"
    u="$STATE/runs/$p"   # runs_dir
    if run_active "$p"; then
      kv_get_v a "$u/current" started; is_num "$a" && a=$(( n - a ))
      ra=1; rage="${a:--}"
      kv_get_v bx "$u/current" pid; kv_get_v by "$u/current" log
      echo "run|$p|running|$bx|${a:--}|$by"
    elif [ -f "$u/last" ]; then
      kv_get_v a "$u/last" ended; is_num "$a" && a=$(( n - a ))
      kv_get_v bx "$u/last" rc; kv_get_v by "$u/last" ts
      echo "run|$p|ended|rc=$bx|${a:--}|$u/$by.log"
    else
      echo "run|$p|none|-|-|-"
    fi
    # only the questions that reached the owner count; the held ones (window, weekly cap) come later (architecture §9)
    if asks_unseen "$p"; then   # a mounted view without the project's folder: from events.log (3.0.39)
      na="$(asks_log_open "$p" | awk -F'|' '$2 == "-"' | grep -c .)"
      nh="$(asks_log_open "$p" | awk -F'|' '$2 != "-" && $2 != "" { print $2 }')"
    else
      na="$(asks_full "$p" | awk -F'|' '$6 == "open" && $16 == "-"' | grep -c .)"
      nh="$(asks_full "$p" | awk -F'|' '$6 == "open" && $16 != "-" { print $16 }')"
    fi
    echo "asks|$p|$na|$(printf '%s' "$nh" | grep -c .)"
    # the held ones too, in what needs the owner (3.0.7): how many come and the earliest hour
    for q in $nh; do is_num "$q" && { [ "$th" = 0 ] || [ "$q" -lt "$th" ]; } && th="$q"; tn=$(( tn + 1 )); done
    u="$(cmd_session "$p" status 2>/dev/null)"; ss="${u%% *}"
    field_v bx pid "$u"; field_v by age "$u"; field_v bz ours "$u"; field_v bw pending "$u"
    echo "sess|$p|$ss|$bx|$by|$bz|$bw"
    rfv="$(run_fails "$p")"
    echo "rf|$p|$rfv|$RUN_FAILS_MAX"
    u="$STATE/reviewer/$p"
    if [ -f "$u" ]; then
      kv_get_v bx "$u" id; bar_v bx "$bx"; kv_get_v by "$u" started; kv_get_v bz "$u" ended; kv_get_v bw "$u" summary; bar_v bw "$bw"
      echo "rv|$p|$bx|$by|$bz|$bw"
    fi
    u="$STATE/reviewer/$p.fire"   # fire_conf
    [ "$p" = "$fp" ] && if usage_held; then
      kv_get_v bx "$STATE/usage_hold" until; kv_get_v by "$STATE/usage_hold" message   # usage_hold_file
      echo "hold|$bx|$by"
    else echo "hold|-|"; fi
    if can_fire "$p"; then bx=1; else bx=0; fi
    kv_get_v by "$u" pending; [ "$by" = 1 ] || by=0
    if kv_get_v bz "$u" fired; then [ -n "$bz" ] || bz=-; fi   # a fired= line with no value: "-"; none: empty
    if reviewer_busy "$p"; then bw=1; else bw=0; fi
    # 3.0.125: where its reviewer runs (local: started on this machine at once; cloud: its API trigger)
    kv_get_v bv "$STATE/projset/$p" runner; [ "$bv" = local ] || bv=cloud
    echo "fire|$p|$bx|$by|$bz|$bw|$bv"
    if kv_get_v bx "$STATE/access/$p" refused && [ -n "$bx" ]; then echo "access|$p|$bx"; fi   # macOS keeps its folder from the dispatch job (3.0.144)
    # has its reviewer set it up (its first run is over)? a folder this view does not see is not called new
    proj_path_v bx "$p"; rep_name_v by "$p"; bz=1   # reviewer_set_up, no subshell
    if [ -d "$bx" ] && [ ! -f "$bx/$by/HANDOFF_reviewer.md" ] && [ ! -f "$bx/.cc-reports/HANDOFF_reviewer.md" ] && ! folder_refused "$p"; then bz=0; fi
    echo "setup|$p|$bz"
    u="$(reports_dir "$p")/BACKLOG.md"
    bx="$(grep -c '^- \[ \]' "$u" 2>/dev/null)"; by="$(grep -c '^- \[~\]' "$u" 2>/dev/null)"; echo "bl|$p|${bx:-0}|${by:-0}"
    msgs_full "$p" | tail -n 8 | sed 's/^M|/msg|/'
    # the hold as it stands now (3.0.59: not as the last promotion saw it), only with something queued behind it
    qn="$(queue_files "$p" | grep -c .)"; hd="$(held_after "$p")"; qh="${hd%%|*}"; [ "$qn" -gt 0 ] || qh=""
    echo "qd|$p|$qn|${qh:--}|$(tasks_today "$p")|$(proj_cap "$p")"
    bx="$(cmd_project_set "$p" show)"; [ -z "$bx" ] || echo "ps|${bx#S|}"   # ps|project|cap|hours|dryrun (2.5.2)|…|auditor|model (3.0.73)|…|share (3.0.99)
    kv_get_v bx "$STATE/projset/$p" dryrun; [ "$bx" = 1 ] && [ "$mo" != off ] && atn="${atn}att|info|dryrun|$p"$'\n'   # proj_dryrun
    gr="-"; kv_get_v gt "$f" gate_task; line1_v gc "$CONF_DIR/rollout/$p/gate.txt"   # gate_cmd
    if [ -n "$gc" ]; then
      kv_get_v gr "$f" gate_result; [ -n "$gr" ] || gr=none
      gate_pending "$p" && [ "$gr" != running ] && [ "$gr" != fail ] && gr=due
      bar_v bx "$gc"; echo "gate|$p|$gr|${gt:--}|$bx"
    fi
    echo "share|$p|$(pilot_get "share.$p" "-")|$(awk -F'|' -v p="$p" '$1 == "P" && $2 == "seven_day" && $3 == p { v = $5 } END { print (v == "" ? "-" : v) }' "$STATE/quota.shares" 2>/dev/null)"
    # its time and tokens since its count began (3.0.135): total|p|since|task s|review s|test s|in|cache w|cache r|out|unread
    line1_v bx "$STATE/totals/$p"; [ -z "$bx" ] || echo "total|$p|$bx"
    # One state per project for the app, as a code (the app words it); the first that applies wins:
    # off | working|<task>|<s> | starting|<s> | limit|<until> | failing|<runs> | nosession | notick|<s since the tick>
    # | asks|<n> | held|<task> | queued|<n>|next,slot,budget | idle
    if [ "$mo" = off ]; then sc=off
    elif [ "$st" = working ]; then sc="working|$(bar "$tk")|$fo"
    elif [ "$ra" = 1 ]; then sc="starting|$rage"
    elif [ "$gr" = running ]; then sc="gate|$(bar "$gt")"
    elif ag="$(agent_of "$p")"; motor_held "$ag"; then sc="limit|$(kv_get "$(motor_hold_file "$ag")" until)"   # its motor's (3.0.86)
    elif [ "$mo" = headless ] && [ "$rfv" -ge "$RUN_FAILS_MAX" ]; then sc="failing|$rfv"
    elif [ "$mo" = interactive ] && [ "$ss" != running ] && { [ "$lt" = - ] || [ "$nt" = 1 ]; }; then sc=nosession
    elif [ "$mo" = interactive ] && [ "$nt" = 1 ]; then sc="notick|$lt"
    elif [ "$na" -gt 0 ]; then sc="asks|$na"
    elif [ "$gr" = fail ] && gate_unseen "$p" "$gt"; then sc="gatefail|$(bar "$gt")"
    elif [ -n "$qh" ]; then sc="held|$(bar "$qh")"
    elif [ "$pfs" != none ] || [ "$qn" -gt 0 ]; then
      a="$qn"; [ "$pfs" != none ] && a=$(( qn + 1 ))
      u=next; uc=""; bz="$(proj_prio "$p")"   # the prompt's own priority decides, as the dispatch does (3.0.146)
      { projset_unread "$p" || policy_unread; } && u=settings
      if [ "$pfs" = waiting ]; then bz="$(prompt_prio "$(prompt_file "$p")" "$p")"; elif [ "$pfs" != none ]; then [ "$u" = next ] && u=writing; fi
      # 3.0.107: what the queue's own rules let move up first (queue_first): a queue that waits for another task is
      # "deps" (or "stuck", when nobody will finish that task) with its tasks, not "ready, starts within minutes"
      if [ "$pfs" = none ] && [ "$u" = next ]; then
        qf="$(queue_first "$p")"
        if [ "${qf%%|*}" = deps ]; then
          uc="${qf##*|}"; u=deps; qf="${qf#deps|}"
          [ -n "$(deps_stuck "$p" "${qf%|*}")" ] && u=stuck
        elif [ "$qf" = night ]; then u=night
        elif [ "${qf%%|*}" = writing ]; then u=writing
        elif [ "${qf%%|*}" = take ]; then bz="$(prompt_prio "${qf#take|}" "$p")"; fi
      fi
      if [ "$u" = next ]; then
        case "$eb" in
          stop) u=budget ;;
          tight) [ "$bz" = 1 ] || u=budget ;;
        esac
      fi
      [ "$u" = next ] && [ "$bz" != 1 ] && share_over "$p" && u=share
      [ "$u" = next ] && [ "$(count_words "$(busy_list "$p")")" -ge "$psl" ] && u=slot
      [ "$u" = next ] && gate_pending "$p" && u=gate
      [ "$u" = next ] && secret_held "$p" && u=secret
      [ "$u" = next ] && ! proj_in_hours "$p" "$n" && u=hours
      if [ "$u" = next ] && [ "$pfs" = none ]; then
        uc="$(proj_cap "$p")"
        if [ "$uc" -gt 0 ] && [ "$(tasks_today "$p")" -ge "$uc" ]; then u=cap; else uc=""; fi
      fi
      sc="queued|$a|$u${uc:+|$(bar "$uc")}"
    else sc=idle; fi
    echo "st|$p|$sc"
    # what needs the owner (att|severity|code|project|…): the app shows these first, each with what to do
    case "$sc" in
      gatefail*) atn="${atn}att|red|gate|$p|$(bar "$gt")"$'\n' ;;
      failing*) atn="${atn}att|red|failing|$p|$rfv"$'\n' ;;
      nosession) atn="${atn}att|orange|nosession|$p"$'\n' ;;
      notick*) atn="${atn}att|orange|notick|$p|$lt"$'\n' ;;
    esac
    case "$gr" in
      broken|timeout) atn="${atn}att|orange|gatebroken|$p|$(bar "$gt")|$gr"$'\n' ;;
    esac
    # a secret in a task's commits (3.0.3): the queue waits for the owner's answer; a=question, b=task
    sq="$(secret_hold_of "$p")"
    [ -n "$sq" ] && secret_held "$p" && atn="${atn}att|red|secret|$p|${sq#* }|${sq%% *}"$'\n'
    # an answer that did not come from the owner (3.0.8): a=question; the reviewer does not apply it. 3.0.131: b=the
    # tool whose run most likely wrote it ("-": not known), then the question's words and the answer as the file has it,
    # so the app can ask who decided, the owner or that tool (asks confirm | asks reopen)
    while IFS='|' read -r uq ub; do
      [ -n "$uq" ] || continue
      [ -n "$ub" ] || ub="$(ask_writer_default "$p")"
      atn="${atn}att|orange|untracked|$p|$uq|$ub|$(ask_words "$p" "$uq")"$'\n'
    done <<EOF_UNTR
$(awk -F= '$1 ~ /\.by$/ { B[substr($1, 1, length($1) - 3)] = $2 } $1 ~ /\.tracked$/ && $2 ~ /^untracked:/ { sub(/\.tracked$/, "", $1); U[++n] = $1 } END { for (i = 1; i <= n; i++) print U[i] "|" B[U[i]] }' "$(asks_seen_file "$p")" 2>/dev/null)
EOF_UNTR
    [ "$na" -gt 0 ] && { tq=$(( tq + na )); tp=$(( tp + 1 )); }
    # a project with nothing to do for IDLE_ASK_DAYS: give it work or turn it off
    if [ "$sc" = idle ] && [ "$IDLE_ASK_DAYS" -gt 0 ]; then
      la="$(kv_get "$f" last_activity 2>/dev/null)"
      if is_num "$la" && [ $(( n - la )) -ge $(( IDLE_ASK_DAYS * 86400 )) ] \
         && ! grep -q '^- \[ \]' "$(reports_dir "$p")/BACKLOG.md" 2>/dev/null; then
        atn="${atn}att|info|idle|$p|$(( (n - la) / 86400 ))"$'\n'
      fi
    fi
    # a project that is off but whose scheduled reviewer ran after it was turned off, in the last 3 hours (it runs at
    # least every 2): it spends Claude's limit for nothing. A reviewer paused since then clears this by itself.
    if [ "$mo" = off ]; then
      la="$(kv_get "$STATE/reviewer/$p" started 2>/dev/null)"; u="$(mtime "$STATE/mode/$p" 2>/dev/null)"; is_num "$u" || u=0
      is_num "$la" && [ "$la" -gt "$u" ] && [ $(( n - la )) -lt 10800 ] && atn="${atn}att|info|offreviewer|$p"$'\n'
    fi
    # anomalies (2.5.1): the last 3 tasks did not finish; a ready prompt has not started for 2 hours although nothing
    # holds it; the reviewer of a project that is on has not run for 3 hours in which it could have (it runs at least
    # every 2)
    if [ "$mo" != off ]; then
      # a task that said blocked and then waited on the owner (a question or a permission asked from 10 min before its end
      # to 30 min after) did not fall over: it is theirs to answer, and the questions say so (3.0.53, the owner 30 Nov:
      # FollowUp's five blocked builds, each waiting on a sandbox permission, were "unfinished or fell over" for hours).
      # The count says how many of the rest said blocked. Since 3.0.54 (any question of the project
      # matched) a question or permission that names its task must name this one; one with no task, by time. Since
      # 3.0.64 (a reviewer's own question, which has no task, hid a blocked task that had asked nothing just
      # because it came in the same half hour) a question with no task counts so only from before 3.0.54 wrote task=
      # (ASK_TASK_SINCE); a permission is always a task's
      tf="$(awk -v p="$p" -v tk0="$ASK_TASK_SINCE" 'index(" " $0 " ", " project=" p " ") {
        t = $2; sub(/^t=/, "", t); k = ""; for (i = 4; i <= NF; i++) if ($i ~ /^task=/) k = substr($i, 6)
        if ($3 == "ASK-NEW" || $3 == "PERMISSION-ASKED") { Q[++nq] = t + 0; QK[nq] = k; QP[nq] = ($3 == "PERMISSION-ASKED") }
        if ($3 != "TASK-DONE") next
        s = "done"; for (i = 4; i <= NF; i++) if ($i ~ /^status=/) s = substr($i, 8); l[++c] = s; T[c] = t + 0; K[c] = k }
        END { k = 0; b = 0
          for (i = c; i > 0 && l[i] != "done"; i--) {
            if (l[i] == "blocked") {
              w = 0; for (j = 1; j <= nq; j++) if (Q[j] >= T[i] - 600 && Q[j] <= T[i] + 1800 && ((QK[j] == "" && (QP[j] || Q[j] < tk0 + 0)) || QK[j] == K[i])) w = 1
              if (w) continue; b++ }
            k++ }
          print k "|" b }' "$LOG" 2>/dev/null)"
      is_num "${tf%|*}" && [ "${tf%|*}" -ge 3 ] && atn="${atn}att|orange|tasksfail|$p|$tf"$'\n'
      rl="$(kv_get "$STATE/reviewer/$p" started 2>/dev/null)"
      # 3.0.127 (the owner, 28 Dec: three of the six things "waiting on him" were this, after a week of a sleeping
      # Mac): 3 hours in which it could have run (reviewer_silent_v): not the time this machine slept, and for a
      # reviewer on this machine not the time Flarmony itself held it; b says where it runs (the app's words differ)
      if is_num "$rl" && [ $(( n - rl )) -ge 10800 ]; then
        reviewer_silent_v bx "$p" "$rl" "$n"
        if [ "$bx" -ge 10800 ]; then
          kv_get_v by "$STATE/projset/$p" runner; [ "$by" = local ] || by=cloud
          atn="${atn}att|amber|reviewersilent|$p|$(( bx / 3600 ))|$by"$'\n'
        fi
      fi
      if [ "$mo" = headless ] && [ "$ra" != 1 ] && [ "$pfs" = waiting ] && [ "${sc##*|}" = next ] \
         && [ "$(age "$(prompt_file "$p")")" -ge 7200 ]; then
        atn="${atn}att|orange|stuck|$p|$(( $(age "$(prompt_file "$p")") / 60 ))"$'\n'
      fi
      # 3.0.59 (the owner, 2 Dec: letswork's queue waited 28 hours for the reviewer, "stuck" never counted a held queue): a
      # queue held for 2 hours although a reviewer run ended after its task did; a=task, b=minutes since that task ended
      ha="$(printf '%s' "$hd" | cut -d'|' -f3)"; rl="$(kv_get "$STATE/reviewer/$p" ended 2>/dev/null)"
      if [ -n "$qh" ] && is_num "$ha" && is_num "$rl" && [ "$rl" -gt "$ha" ] && [ $(( n - ha )) -ge 7200 ]; then
        atn="${atn}att|orange|heldstuck|$p|$(bar "$qh")|$(( (n - ha) / 60 ))"$'\n'
      fi
    fi
  done
  echo "cfg|ask_hour|$ASK_HOUR"
  echo "cfg|session_hours|$SESSION_MAX_HOURS"
  echo "cfg|tz_offset|$TZ_OFFSET_SEC"   # the app counts hours and days in Flarmony's own zone (3.0.71)
  echo "cfg|tz_label|$TZ_LABEL"
  # 3.0.99: no cfg|codex_executor, cfg|codex_reviewer (each project chooses its motors; the app offers every motor
  # found here, from @@motors)
  echo "cfg|agy|$(MOTOR_CACHED=1 agy_state)"   # whether Flarmony's check of the Antigravity CLI is proven (M3)
  a="$(head -n 1 "$STATE/dispatch.last" 2>/dev/null)"; is_num "$a" && a=$(( n - a ))
  echo "disp|$(sched_installed && echo 1 || echo 0)|${a:--}|$(sched_current && echo 1 || echo 0)"
  if [ -d "$RESID" ]; then
    for f in "$RESID"/*__*; do
      [ -f "$f" ] || continue
      u="$(kv_get "$f" until)"; is_num "$u" || u="$n"
      echo "r|$(kv_get "$f" project)|$(kv_get "$f" what)|$(fmt_local "$(kv_get "$f" since)")|$(fmt_local "$u")|$([ "$n" -gt "$u" ] && echo 1 || echo 0)|$(bar "$(kv_get "$f" note)")"
    done
  fi
  ws="$(week_start "$n")"
  wait_table $(( ws - 604800 )) 2 | awk -v lim=$(( MACMINI_WEEK_HOURS * 3600 )) '
    $1 == "W" { tot[$2] = $3 } END { printf "w|%d|%d|%d\n", tot[1], tot[0], (tot[0] > lim && tot[1] > lim) ? 1 : 0 }'
  if [ -f "$LOG" ]; then
    tail -n 6 "$LOG" | while read -r ev t l; do
      t="${t#t=}"; is_num "$t" || continue
      echo "e|$(fmt_local "$t")|$(bar "$l")"
    done
  fi
  [ "$tq" -gt 0 ] && echo "att|amber|asks|-|$tq|$tp"
  [ "$tn" -gt 0 ] && echo "att|info|asksheld|-|$tn|$th"
  printf '%s' "$atn"
  usage_held && echo "att|orange|limit|-|$(kv_get "$(usage_hold_file)" until)"
  net_held && echo "att|orange|net|-|$(kv_get "$(net_hold_file)" until)|$(kv_get "$(net_hold_file)" since)"
  halted && echo "att|red|halt|-|$(kv_get "$STATE/halt" since)"
  # the audit's picks of the last 7 days (2.6.0; 3.0.29: rate|project|task|rating|by|state|q; 3.0.73: rate|…|q|
  # auditor|model, who rates that pick: its project's auditor). 3.0.99: no auditor| line (there is no weekly auditor)
  audit_status | sed 's/^/rate|/'
  pappraise_brief   # each project's Codex appraisal: its interval, now, the last score (pa|, 3.0.74)
  # the live tree's last self-test on this Mac failed (a .next that fails is only a release that did not go live)
  # (a DEPLOY after it is a release whose .next passed: that is the live tree's test now)
  awk '$3 == "SELFTEST-END" && / target=\. / { r = $0 } $3 == "DEPLOY" || $3 == "ROLLBACK" { r = "" }   # (3.0.146: a release taken back took its failure with it)
    END { if (r != "" && r !~ / rc=0( |$)/) { split(r, a, " id="); split(a[2], b, " "); print "att|red|selftest|-|" b[1] } }' "$LOG" 2>/dev/null
  # the last sandbox probe found a protected file written through the OS sandbox (3.0.45): until a probe holds again;
  # only a conclusive one (written or refused) decides: an unclear, lost or stopped one leaves it red (3.0.48)
  grep ' SANDBOX-PROBE id=' "$LOG" 2>/dev/null | grep -E ' result=(written|refused)( |$)' | tail -n 1 | grep ' result=written' | sed 's/.* id=\([^ ]*\).*/att|red|sandboxprobe|-|\1/'
  # the GitHub backup's last try failed (3.0.16: a moved tag made every push fail, unseen)
  grep -E ' BACKUP-(PUSH|SETUP|FAILED) ' "$LOG" 2>/dev/null | tail -n 1 | grep ' BACKUP-FAILED ' | sed 's/.* t=\([0-9]*\) .*/att|orange|backup|-|\1/'
  if [ -n "${FLARMONY_MOUNT_ROOT:-}" ]; then
    # a mounted view cannot see the Mac's launchd (3.0.8): it judges by the last dispatch, and says it cannot see more
    a="$(head -n 1 "$STATE/dispatch.last" 2>/dev/null)"
    if ! is_num "$a" || [ $(( n - a )) -gt 600 ]; then echo "att|orange|dispatch|-|unseen|${a:--}"; fi
  elif ! sched_installed; then echo "att|orange|dispatch|-|missing"
  elif ! sched_current; then echo "att|orange|dispatch|-|outdated"
  else   # there, and not loaded (3.0.146: nothing ran and all was well): asked only when no dispatch came for 10 minutes
    a="$(head -n 1 "$STATE/dispatch.last" 2>/dev/null)"
    if is_num "$a" && [ $(( n - a )) -gt 600 ] && ! sched_active; then echo "att|orange|dispatch|-|missing"; fi
  fi
  [ "$(budget_mode)" = normal ] || echo "att|info|budget|-|$(budget_mode)"
  [ "$pm" = normal ] || echo "att|info|pilot|-|$pm|$pwhy"
  [ -f "$STATE/health" ] && awk -F'|' '$1 == "H" && $3 == "fail" { printf "att|orange|health|-|%s|%s\n", $2, $4 }' "$STATE/health"
  if [ -d "$RESID" ]; then
    for f in "$RESID"/*__*; do
      [ -f "$f" ] || continue
      u="$(kv_get "$f" until)"
      is_num "$u" && [ "$n" -gt "$u" ] && echo "att|orange|resident|$(kv_get "$f" project)|$(bar "$(kv_get "$f" what)")"
    done
  fi
  return 0
}

cmd_timeline() {  # timeline [--hours N]: what each project did, for the app's lanes (from events.log and quota.log)
  # tl|from|now
  # T|project|task|start|end or -|status    a task (end "-": still going)
  # L|project|task|step|start|end or -      the heavy lock held
  # W|project|task|step|start|end           waited for the heavy lock (3.0.143: a wait that was given up too)
  # V|project|start|end or -                a scheduled reviewer run
  # M|project|time|held,limit,incomplete|detail
  # U|time|5-hour %|weekly %                Claude's limits
  local hours=12 n from working="" lp="" p
  while [ $# -gt 0 ]; do
    case "$1" in
      --hours) { is_num "${2:-}" && [ "$2" -ge 1 ] && [ "$2" -le 168 ]; } || die "bad --hours (1 to 168)"; hours="$((10#$2))"; shift 2 ;;
      *) die "usage: flarmony timeline [--hours N]" ;;
    esac
  done
  n="$(now)"; from=$(( n - hours * 3600 ))
  for p in $(proj_names); do [ "$(kv_get "$EXECS/$p" state 2>/dev/null)" = working ] && working="$working $p "; done
  [ -d "$LOCK" ] && lp="$(field project "$(lock_line)")"
  echo "tl|$from|$n"
  [ ! -e "$LOG" ] || { [ -f "$LOG" ] && [ -r "$LOG" ]; } || die "cannot read $LOG"
  [ ! -e "$LOG" ] || awk -v from="$from" -v n="$n" -v working="$working" -v lp="$lp" -v busy="$REVIEWER_BUSY_SEC" '
    function v(k) { return (k in F) ? F[k] : "" }
    $2 !~ /^t=[0-9]+$/ { next }
    {
      t = substr($2, 3) + 0; ev = $3; split("", F)
      # what a takeover says of the old holder ("from=[project=… task=…]") is not about this one (3.0.143)
      for (i = 4; i <= NF && $i !~ /^from=\[/; i++) { j = index($i, "="); if (j > 1) F[substr($i, 1, j - 1)] = substr($i, j + 1) }
      p = v("project")
    }
    ev == "TASK-START" { ts[p] = t; tn[p] = v("task"); next }
    ev == "TASK-REQUEUED" {   # 3.0.59: the usage limit stopped it before it did anything; its prompt went back to the queue
      s = (p in ts) ? ts[p] : t
      if (t >= from) printf "T|%s|%s|%d|%d|requeued\n", p, v("task"), s, t
      delete ts[p]; next }
    ev == "TASK-DONE" {
      s = (v("took") != "") ? t - v("took") : ((p in ts) ? ts[p] : t)
      if (t >= from) printf "T|%s|%s|%d|%d|%s\n", p, v("task"), s, t, v("status")
      delete ts[p]; next }
    ev == "STALE-TAKEN" {   # one lock: who held it without a word holds it until now (3.0.143: that time was not there)
      for (o in la) { if (t >= from) printf "L|%s|%s|%s|%d|%d\n", o, lk[o], ls[o], la[o], t; delete la[o] } }
    ev == "WAIT-ABANDONED" {
      w = v("waited") + 0; e = (v("until") != "") ? v("until") + 0 : t
      if (w > 0 && e >= from) printf "W|%s|%s|%s|%d|%d\n", p, v("task"), v("step"), e - w, e
      next }
    ev == "ACQUIRED" || ev == "STALE-TAKEN" {
      la[p] = t; lk[p] = v("task"); ls[p] = v("step"); w = v("waited") + 0
      if (w > 0 && t >= from) printf "W|%s|%s|%s|%d|%d\n", p, v("task"), v("step"), t - w, t
      next }
    ev == "RELEASED" {
      s = (v("held") != "") ? t - v("held") : ((p in la) ? la[p] : t)
      if (t >= from) printf "L|%s|%s|%s|%d|%d\n", p, v("task"), v("step"), s, t
      delete la[p]; next }
    ev == "REVIEWER-START" { rs[p] = t; next }
    ev == "REVIEWER-END" { if ((p in rs) && t >= from) printf "V|%s|%d|%d\n", p, rs[p], t; delete rs[p]; next }
    # one on this machine that ended without saying so (3.0.146: it was drawn as running, then not at all)
    ev == "REVIEWER-LOCAL-END" || ev == "REVIEWER-LOCAL-TIMEOUT" { if ((p in rs) && t >= from) printf "V|%s|%d|%d\n", p, rs[p], t; delete rs[p]; next }
    ev == "QUEUE-HELD" { if (t >= from) printf "M|%s|%d|held|%s\n", p, t, v("after"); next }
    ev == "USAGE-LIMIT" { if (t >= from) printf "M|%s|%d|limit|%s\n", p, t, v("until"); next }
    ev == "RUN-INCOMPLETE" { if (t >= from) printf "M|%s|%d|incomplete|%s\n", p, t, v("task"); next }
    END {
      for (p in ts) if (index(working, " " p " ")) printf "T|%s|%s|%d|-|working\n", p, tn[p], ts[p]
      if (lp != "" && (lp in la)) printf "L|%s|%s|%s|%d|-\n", lp, lk[lp], ls[lp], la[lp]
      for (p in rs) if (n - rs[p] < busy + 0) printf "V|%s|%d|-\n", p, rs[p]
    }' "$LOG" || die "cannot read $LOG"
  if [ -f "$(quota_log)" ]; then awk -F'|' -v from="$from" '$1 + 0 >= from { printf "U|%s|%s|%s\n", $1, $2, $4 }' "$(quota_log)" || die "cannot read $(quota_log)"; fi
  return 0
}

# ---- snapshot (W2): what an app reads, in one call — brief, the project list, each project's
# progress, the last 200 events, the questions (and since 3.0.108 what to watch for a change: cmd_watch). Every 15 s the Mac app ran 4 + one per project commands, each a bash
# that loads the whole of lib/; the Windows app reaches flarmony through wsl.exe, where each call costs more. A line
# "@@<name>[ <arg>]" opens a section (no record of these commands starts with "@@"); "@@brief <exit status>";
# "@@end" closes it (an output without it was cut off).
cmd_snapshot() {  # snapshot
  local o rc p NOW_HELD="${NOW_HELD:-}"
  now_hold   # every section the same moment, the clock asked once (3.0.108)
  o="$( ( cmd_brief ) 2>&1 )"; rc=$?
  printf '@@flarmony %s\n' "$VERSION"
  # 3.0.115: where the core is, for the app's links ("README'yi aç", the setup files) and, on Windows, its paths as
  # \\wsl.localhost\<distro>\… (no fork: the shell's own values)
  printf 'root|%s\nconf|%s\nhome|%s\n' "$ROOT" "$CONF_DIR" "$HOME"
  [ -z "${WSL_DISTRO_NAME:-}" ] || printf 'wsl|%s\n' "$WSL_DISTRO_NAME"
  printf '@@brief %s\n' "$rc"; [ -z "$o" ] || printf '%s\n' "$o"
  printf '@@projects\n'; ( cmd_project list ) 2>&1
  for p in $(proj_names); do
    printf '@@progress %s\n' "$p"; ( cmd_progress "$p" 10 ) 2>&1
  done
  printf '@@events\n'; ( cmd_events 200 ) 2>&1
  printf '@@asks\n'; ( cmd_asks full ) 2>&1
  # the motors and each project's roles (M5), their logins as last checked (no claude or codex started for it)
  printf '@@motors\n'; ( MOTOR_CACHED=1 cmd_motors --records ) 2>&1
  printf '@@watch\n'; ( cmd_watch ) 2>&1   # what the Mac app looks at before it reads this again (3.0.108)
  printf '@@end\n'
}

# ---- watch (3.0.108): what the Mac app looks at between two snapshots, with stat alone (no program started). While
# none of these changed it does not read the snapshot again (the owner, 12 Dec 2026: Flarmony.app kept the Mac hot all
# night with its screen off; every 15 seconds a snapshot, ~4,000 processes, whatever was on screen). "w|<path>": a
# change reads the snapshot while the window or the menu bar can be seen; "a|<path>": a questions file, read at once
# even while the screens sleep (a high-risk question reaches the owner day or night, 27 Nov). A path that is not there
# counts too: its coming is a change. The app also reads the snapshot every minute while its window is seen and every
# five while only the menu bar is, so what this list leaves out is late, never missing.
cmd_watch() {  # watch: w|<path> and a|<path> records, one per line
  local p d
  printf 'w|%s\n' "$LOG" "$PROJECTS" "$CONF_DIR/policy.conf" "$LOCK" "$STATE/halt" "$BUDGET"
  for p in $(proj_names); do
    d="$(reports_dir "$p")"
    printf 'a|%s\n' "$d/$ASK_FILE" "$STATE/asks_seen/$p"   # the second: it is urgent, or shown now (3.0.146)
    printf 'w|%s\n' "$d" "$d/BACKLOG.md" "$d/INBOX.md" "$d/next_prompt.md" "$d/queue" "$STATE/mode/$p"
  done
}
