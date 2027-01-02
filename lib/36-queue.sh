# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). queue.

# ---------------------------------------------------------------------------------------------------- prompt queue

# The reviewer may hand out several tasks at once: complete prompts in <reports>/queue/<NN>_<id>.md, taken in name
# order. tick (interactive) and dispatch (headless) move the first one to next_prompt.md when the executor is free,
# the last task ended well (or the reviewer has looked at it) and the daily cap allows it. Each task then starts in
# its own context: a fresh `claude -p` in headless mode.

queue_files() {  # queue_files <project>: queued prompt files in order, one path per line
  local d f
  d="$(reports_dir "$1")/queue"
  [ -d "$d" ] || return 0
  for f in "$d"/*.md; do [ -f "$f" ] && echo "$f"; done
}

tasks_today() {  # tasks_today <project>: TASK-START events since local midnight
  # (1, and nothing, when the log is there and cannot be read: a count that is not known is not 0; 3.0.143)
  local c
  [ -e "$LOG" ] || { echo 0; return 0; }
  { [ -f "$LOG" ] && [ -r "$LOG" ]; } || return 1
  # a task that went back to the queue (TASK-REQUEUED, 3.0.59) did not use the day's room: it starts again. Its own start is
  # taken back, so one started yesterday gives nothing back today (3.0.143)
  c="$(awk -v from="$(day_start "$(now)")" -v p="$1" '($3 == "TASK-START" || $3 == "TASK-REQUEUED") && index($0, " project=" p " ") {
         k = ""; for (i = 4; i <= NF; i++) if (index($i, "task=") == 1) k = substr($i, 6)
         if ($3 == "TASK-START") { S[k] = (substr($2, 3) + 0 >= from); c += S[k] } else if (S[k]) { c--; S[k] = 0 } } END { print (c > 0 ? c : 0) }' "$LOG" 2>/dev/null)"
  is_num "$c" || return 1
  echo "$c"
}

status_ok() {  # status_ok <status>: it says done, in any case and with anything after it ("DONE.", "Done — Ask the owner open")
  case "$(printf '%s' "$1" | LC_ALL=C tr '[:upper:]' '[:lower:]')" in done*) return 0 ;; *) return 1 ;; esac
}

dep_accepted() {  # dep_accepted <project> <task>: the reviewers' latest word on that task is "accepted" (REVIEW-OUTCOME).
  # 3.0.107 (the owner, 10 Dec 2026): a task's report still said "blocked (permission P11)" after its reviewer had
  # accepted it, and the two queued tasks that depended on it waited for hours with nothing that would ever move them.
  # events.log first; the rotated lines (events.log.old) only when it has none
  local pat r f
  pat=" REVIEW-OUTCOME project=$1 task=$2 result="
  for f in "$LOG" "$LOG.old"; do
    [ -f "$f" ] || continue
    r="$(grep -F -- "$pat" "$f" 2> /dev/null | tail -n 1)"
    [ -n "$r" ] || continue
    case "$r" in *" result=accepted"*) return 0 ;; *) return 1 ;; esac
  done
  return 1
}
dep_ok() {  # dep_ok <project> <task>: a "# depends:" task is done: its report says so, or a reviewer accepted it (3.0.107)
  status_ok "$(task_status "$1" "$2")" || dep_accepted "$1" "$2"
}
# The ids in a "# depends:" line, comma-separated: words that name no task are none ("none", "yok", "-"), and a remark in
# parentheses is no id (3.0.140, field cases of 18 and 31 Dec: a prompt with "# depends: none" waited for a task "none"
# until its reviewer looked again and rewrote it). Nor is what Markdown puts around one (`L104`, **L105**), or a Windows line
# end (3.0.143: the first were dropped, and the prompt started before the task it waits for; the second waited for ever).
# shellcheck disable=SC2034  # also read in lib/54-tasks.sh
DEPS_AWK='function depids(l,   n, w, i, o) {
  sub(/^# depends:[ \t]*/, "", l); gsub(/\([^)]*\)/, " ", l); gsub(/[\r`*"\047]|\[|\]/, "", l); n = split(l, w, /[ \t,;]+/); o = ""
  for (i = 1; i <= n; i++) { sub(/[.:]+$/, "", w[i]); gsub(/^_+|_+$/, "", w[i])
    if (w[i] !~ /^[A-Za-z0-9]/ || tolower(w[i]) ~ /^(none|no|nothing|nil|yok|n\/a|and|ve|task|tasks)$/) continue
    o = o (o == "" ? "" : ",") w[i] }
  return o }
'
deps_of() {  # deps_of <prompt file>: the tasks in its "# depends:" lines, one per line
  awk "$DEPS_AWK"'/^# depends:/ { n = split(depids($0), w, ","); for (i = 1; i <= n; i++) print w[i] }' "$1" 2> /dev/null
}
deps_missing() {  # deps_missing <project> <prompt file>: the tasks in its "# depends:" lines that are not done (dep_ok)
  local d
  for d in $(deps_of "$2"); do
    dep_ok "$1" "$d" || printf '%s\n' "$d"
  done
  return 0
}
deps_done() {  # deps_done <project> <prompt file>: every task in its "# depends:" lines is done (dep_ok)
  local d
  for d in $(deps_of "$2"); do
    dep_ok "$1" "$d" || return 1
  done
  return 0
}

queue_first() {  # queue_first <project>: which queued prompt may move up, by the queue's own rules, one line:
  # "take|<file>"; "writing|<file>" (one still being written stops the search, so the order is kept); "deps|<file>|<ids>"
  # when every other one waits for a task that is not done (the first such file, its tasks comma-separated); "night"
  # when only night prompts wait in the day; nothing when the queue is empty. promote_next moves "take"; tick and the
  # brief say why nothing moved (3.0.107: the card said "2 görev hazır; birkaç dakika içinde başlar" and "Şimdi başlat"
  # "sırada iş yok" while both waited on one task)
  local q dw="" ng=0 n
  n="$(now)"
  while IFS= read -r q; do
    [ -n "$q" ] || continue
    prompt_complete "$q" || { printf 'writing|%s\n' "$q"; return 0; }
    if prompt_night "$q" && ! is_night "$n"; then ng=1; continue; fi
    if deps_done "$1" "$q"; then printf 'take|%s\n' "$q"; return 0; fi
    [ -n "$dw" ] || dw="$q"
  done <<EOF_QF
$(queue_files "$1")
EOF_QF
  if [ -n "$dw" ]; then printf 'deps|%s|%s\n' "$dw" "$(deps_missing "$1" "$dw" | tr '\n' ',' | sed 's/,$//')"
  elif [ "$ng" = 1 ]; then echo night; fi
  return 0
}

queue_task_ids() {  # queue_task_ids <project>: the tasks queued, in next_prompt.md or being worked on, one per line
  local q b
  while IFS= read -r q; do
    [ -n "$q" ] || continue
    b="$(basename "$q")"; b="${b#*_}"; echo "${b%.md}"
  done <<EOF_QT
$(queue_files "$1")
EOF_QT
  [ -f "$(prompt_file "$1")" ] && sed -n 's/^# Task \([A-Za-z0-9_.-]*\).*/\1/p' "$(prompt_file "$1")" | head -n 1
  [ "$(kv_get "$EXECS/$1" state 2> /dev/null)" = working ] && kv_get "$EXECS/$1" task
  return 0
}

deps_stuck() {  # deps_stuck <project> [<prompt file>]: "<file>:<task>" for each "# depends:" task of a queued prompt (or of
  # that one) that will not get done by itself (3.0.107): not done, never accepted, not queued, not in next_prompt.md,
  # not being worked on and not waiting for the reviewer's look (unreviewed). The reviewer settles them (its review's
  # deps_stuck line; review_tend starts it once for each new set)
  local p="$1" ids q d
  [ -n "$(queue_files "$p")" ] || return 0
  ids=" $(queue_task_ids "$p" | tr '\n' ' ') $(unreviewed_of "$p" | tr '\n' ' ') "
  while IFS= read -r q; do
    [ -n "$q" ] || continue
    for d in $(deps_missing "$p" "$q"); do
      case "$ids" in *" $d "*) ;; *) printf '%s:%s\n' "$(basename "$q")" "$d" ;; esac
    done
  done <<EOF_DS
$(if [ -n "${2:-}" ]; then printf '%s\n' "$2"; else queue_files "$p"; fi)
EOF_DS
  deps_circle "$p" "${2:-}"
  return 0
}
deps_circle() {  # deps_circle <project> [<prompt file>]: "<file>:<task>" of the queued prompts that wait for each other
  # (3.0.143: A for B and B for A stood for ever and no one was told), or for such a one. What a prompt waits for outside the
  # queue is another matter: it comes, or deps_stuck names it
  local q b
  queue_files "$1" | while IFS= read -r q; do
    [ -n "$q" ] || continue
    b="$(basename "$q" .md)"; printf '%s|%s|%s\n' "$q" "${b#*_}" "$(deps_missing "$1" "$q" | tr '\n' ',')"
  done | awk -F'|' -v only="${2:-}" '
    { f[++n] = $1; Q[$2] = n; D[n] = $3 }
    END {
      do { ch = 0
        for (i = 1; i <= n; i++) if (!ok[i]) { m = split(D[i], w, ","); go = 1
          for (k = 1; k <= m; k++) if (w[k] != "" && (w[k] in Q) && !ok[Q[w[k]]]) go = 0
          if (go) { ok[i] = 1; ch = 1 } }
      } while (ch)
      for (i = 1; i <= n; i++) if (!ok[i] && (only == "" || only == f[i])) { m = split(D[i], w, ",")
        for (k = 1; k <= m; k++) if (w[k] != "" && (w[k] in Q) && !ok[Q[w[k]]]) { b = f[i]; sub(/.*\//, "", b); print b ":" w[k] } }
    }'
}

queue_why() {  # queue_why <project>: why no queued prompt moved up, for tick's IDLE (3.0.107): "depends on=<ids>
  # file=<file>" (" stuck=1" when one of them will not get done by itself) | "writing file=<file>" | "night" | "gate" |
  # "secret" | "hours" | "cap today=<n> cap=<n>"; nothing when the queue is empty or nothing holds it
  local p="$1" qf ds today cap st=""
  qf="$(queue_first "$p")"
  [ -n "$qf" ] || return 0
  if [ "${qf%%|*}" = writing ]; then echo "writing file=$(basename "${qf#writing|}")"; return 0; fi
  if [ "$qf" = night ]; then echo night; return 0; fi
  if [ "${qf%%|*}" = deps ]; then
    ds="${qf#deps|}"
    [ -n "$(deps_stuck "$p" "${ds%|*}")" ] && st=" stuck=1"
    echo "depends on=${ds##*|} file=$(basename "${ds%|*}")$st"; return 0
  fi
  gate_pending "$p" && { echo gate; return 0; }
  secret_held "$p" && { echo secret; return 0; }
  proj_in_hours "$p" || { echo hours; return 0; }
  cap="$(proj_cap "$p")"
  today="$(tasks_today "$p")" || today="$cap"
  [ "$cap" -gt 0 ] && [ "$today" -ge "$cap" ] && echo "cap today=$today cap=$cap"
  return 0
}

task_status() {  # task_status <project> <id>: the Status line of its report as written (empty when there is none);
  # compare it with status_ok, never with a case pattern. "**Status:** done." is "done." (3.0.23: it was " done.",
  # not done, and FU47 waited on FU46)
  local f
  f="$(reports_dir "$1")/task_$2.md"
  [ -f "$f" ] || f="$(proj_path "$1")/$REPORTS/task_$2.md"
  [ -f "$f" ] || f="$(proj_path "$1")/$REPORTS_20/task_$2.md"
  [ -f "$f" ] || f="$(proj_path "$1")/$OLD_REPORTS/task_$2.md"
  [ -f "$f" ] && awk 'match($0, /^[*_]*[ \t]*Status:[ \t]*/) { s = substr($0, RLENGTH + 1); gsub(/[*_]+/, "", s); sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); print s; exit }' "$f"
}

held_after() {  # held_after <project>: "<task>|<status>|<ended>" of the last task when it did not end well and REVIEWED
  # does not name it: the queue waits for the reviewer (promote_next). Nothing when it does not. A view that cannot
  # read the reports folder (a mounted view without it) answers what the executor last recorded (queue_held).
  local p="$1" f="$EXECS/$1" rd lt ls at ld ka le rv rs
  rd="$(reports_dir "$p")"
  if [ ! -d "$rd" ]; then
    lt="$(kv_get "$f" queue_held 2>/dev/null)"
    [ -n "$lt" ] && printf '%s|%s|%s\n' "$lt" "$(clean "$(kv_get "$f" last_status 2>/dev/null)")" "$(kv_get "$f" last_done_at 2>/dev/null)"
    return 0
  fi
  lt="$(kv_get "$f" last_task 2>/dev/null)"; ls="$(kv_get "$f" last_status 2>/dev/null)"; at="$(kv_get "$f" last_done_at 2>/dev/null)"
  # a task's end has a file of its own too (3.0.47: a hold must stand when the state write after a task failed):
  # when it names another task than executors/<p> and is newer than what executors/<p> last recorded, it is the last word
  ld="$(cat "$STATE/tasks/$p.last" 2>/dev/null)"
  if [ -n "$ld" ] && [ "${ld%% *}" != "$lt" ]; then
    ka="$at"; le="${ld##* }"
    if is_num "$le" && { ! is_num "$ka" || [ "$le" -gt "$ka" ]; }; then lt="${ld%% *}"; ls="$(printf '%s' "$ld" | cut -d' ' -f2)"; at="$le"; fi
  fi
  [ -n "$lt" ] || return 0
  rv="$(head -n 1 "$rd/REVIEWED" 2>/dev/null | tr -d ' \t\r')"
  # its tests failed after it ended: looked at since then (3.0.146)
  if [ "$ls" = gate-failed ]; then ka="$(kv_get "$f" gate_done_at 2> /dev/null)"; is_num "$ka" && is_num "$at" && [ "$ka" -gt "$at" ] && at="$ka"; fi
  # looked at since it ended: a second try under the same id is another end (3.0.143: the first one's look released it)
  if [ "$rv" = "$lt" ]; then ka="$(mtime "$rd/REVIEWED")"; { is_num "$ka" && is_num "$at" && [ "$ka" -lt "$at" ]; } || return 0; fi
  rs="$(task_status "$p" "$lt")"
  status_ok "$ls" && status_ok "$rs" && return 0
  [ "$ls" != gate-failed ] || rs="$ls"   # not the report's "done" (3.0.146)
  # blocked, incomplete or no report
  printf '%s|%s|%s\n' "$lt" "$(clean "${rs:-$ls}")" "$at"
}

promote_next() {  # promote_next <project>: the first queued prompt becomes next_prompt.md when the executor may take it
  local p="$1" rd pf f first hd today ds qf lk b
  rd="$(reports_dir "$p")"; pf="$rd/next_prompt.md"; f="$EXECS/$p"
  # a move cut off half way left one prompt under two names (3.0.143): the queue's goes, or the task would run twice
  while IFS= read -r b; do
    [ -n "$b" ] || continue
    hd="$(basename "$b" .md)"; hd="${hd#*_}"
    if [ "$b" -ef "$pf" ] || [ "$b" -ef "$rd/prompt_$hd.taken.md" ]; then rm -f "$b" 2> /dev/null; fi
  done <<EOF_PN
$(queue_files "$p")
EOF_PN
  [ -e "$pf" ] && return 0
  # settings that cannot be read hold no cap and no hours (3.0.143): nothing moves up until they can
  { projset_unread "$p" || policy_unread; } && return 0
  # the first prompt in name order whose "# depends: <id>, <id>" tasks are all done (queue_first; Let's Work's queue
  # convention); one still being written stops the search, so the order is kept
  qf="$(queue_first "$p")"
  if [ "${qf%%|*}" = deps ] && [ "$(kv_get "$f" state 2>/dev/null)" != working ] && ! run_active "$p"; then
    # 3.0.16: nothing may start, every queued prompt waits for a task that is not done: say so (FU37 waited
    # an hour for FU36 without a line in the log)
    ds="${qf#deps|}"; ds="$(basename "${ds%|*}")|${ds##*|}"
    if [ "$(kv_get "$f" deps_logged)" != "$ds" ]; then
      log_ev QUEUE-WAIT "project=$p file=${ds%%|*} reason=depends on=${ds#*|}"
      kv_set "$f" deps_logged "$ds"
    fi
  fi
  [ "${qf%%|*}" = take ] || return 0
  first="${qf#take|}"
  [ "$(kv_get "$f" state 2>/dev/null)" = working ] && return 0
  run_active "$p" && return 0
  gate_pending "$p" && return 0   # the last task's tests run (or failed) first
  [ -z "$(kv_get "$f" check_due 2> /dev/null)" ] || return 0   # its commits are not looked through yet (checks_tend, 3.0.146)
  secret_release "$p"; secret_held "$p" && return 0   # a secret in a commit: The owner answers first (QUEUE-HELD reason=secret)
  # blocked, incomplete or no report: the queue waits until the reviewer has looked at it
  hd="$(held_after "$p")"
  if [ -n "$hd" ]; then
    if [ "$(kv_get "$f" queue_held)" != "${hd%%|*}" ]; then
      log_ev QUEUE-HELD "project=$p after=${hd%%|*} status=$(printf '%s' "$hd" | cut -d'|' -f2)"
      kv_set "$f" queue_held "${hd%%|*}"
    fi
    return 0
  fi
  local cap; cap="$(proj_cap "$p")"
  today="$(tasks_today "$p")" || { [ "$cap" -gt 0 ] && return 0; today=0; }   # the log cannot be read now: not known (3.0.143)
  proj_in_hours "$p" || return 0   # outside the project's hours nothing moves up (tick says PAUSED reason=hours)
  if [ "$cap" -gt 0 ] && [ "$today" -ge "$cap" ]; then
    ds="$(day_start "$(now)")"
    if [ "$(kv_get "$f" cap_logged)" != "$ds" ]; then
      log_ev QUEUE-CAP "project=$p today=$today cap=$cap"
      kv_set "$f" cap_logged "$ds"
    fi
    return 0
  fi
  # not while the owner reorders the queue (3.0.139): the first one is asked for again under the lock
  lk="$(queue_lock "$p")"; file_lock "$lk" || return 0
  if [ "$(queue_first "$p")" != "$qf" ]; then file_unlock "$lk"; return 0; fi   # another one leads now: the next look takes it
  # ln fails when next_prompt.md appeared meanwhile (a reviewer chat wrote one): never overwrite it
  if ! ln "$first" "$pf" 2>/dev/null; then
    # a disk without hard links (3.0.143: the queue stood still there, and said nothing): moved, never over another one
    if [ -e "$pf" ] || ! mv -n "$first" "$pf" 2> /dev/null || [ -e "$first" ]; then file_unlock "$lk"; return 0; fi
  elif ! rm -f "$first"; then rm -f "$pf"; file_unlock "$lk"; return 0; fi
  file_unlock "$lk"
  [ -f "$f" ] && kv_set "$f" queue_held ""
  log_ev PROMPT-PROMOTED "project=$p file=$(basename "$first") left=$(queue_files "$p" | grep -c .)"
}

unreviewed_of() {  # unreviewed_of <project>: ids of finished reports newer than REVIEWED, oldest first; last the task the
  # queue waits for when it has no report (noreport_of): it is the newest, so the id the reviewer writes to REVIEWED
  # when it has looked at them all lifts the hold
  [ -d "$(reports_dir "$1")" ] || return 0
  unreviewed_reports "$1"
  noreport_of "$1"
}
reviewed_from() {  # reviewed_from <project> <when REVIEWED was written>: what ended before this moment was looked at.
  # A report that ended while the reviewer was running, before it wrote REVIEWED, was not read by it (3.0.23: FU46
  # ended 15 s after review 23 started, counted as reviewed, and FU47 waited on it for hours): the start of the last
  # reviewer run counts when REVIEWED was written while it ran (it ended at or after that, or not yet), from the events
  local rvt="$2" rs
  rs="$(awk -v p="project=$1" -v w="$rvt" '
    $4 != p { next }
    $3 == "REVIEWER-START" { t = substr($2, 3) + 0; if (t <= w) { s = t; e = 0 } ; next }
    $3 == "REVIEWER-END" { t = substr($2, 3) + 0; if (s > 0 && e == 0 && t >= s) e = t }
    END { if (s > 0 && (e == 0 || e >= w)) print s; else print 0 }' "$LOG" 2>/dev/null)"
  if is_num "$rs" && [ "$rs" -gt 0 ] && [ "$rs" -lt "$rvt" ]; then rvt="$rs"; fi
  echo "$rvt"
}

unreviewed_reports() {  # unreviewed_reports <project>: ids of finished reports newer than REVIEWED, oldest first
  local rd rv rvt cur f id m rs rv0
  rd="$(reports_dir "$1")"
  [ -d "$rd" ] || return 0
  rv="$(head -n 1 "$rd/REVIEWED" 2>/dev/null | tr -d ' \t\r')"
  cur=""
  [ "$(kv_get "$EXECS/$1" state 2>/dev/null)" = working ] && cur="$(kv_get "$EXECS/$1" task)"
  if [ ! -f "$rd/REVIEWED" ]; then
    # the first look of a project (3.0.143): what Flarmony saw end here, oldest first; reports from before it, only the newest
    rs="$(awk -v p="$1" '$3 == "TASK-DONE" && index($0 " ", " project=" p " ") { for (i = 4; i <= NF; i++) if (index($i, "task=") == 1) { k = substr($i, 6); if (k in S) sub("(^| )" k "( |$)", " ", o); S[k] = 1; o = o " " k } } END { print o }' "$LOG" 2> /dev/null)"
    m=""; for id in $rs; do [ -f "$rd/task_$id.md" ] && [ "$id" != "$cur" ] && { echo "$id"; m=1; }; done
    [ -z "$m" ] || return 0
    # shellcheck disable=SC2012  # task_<id>.md names are plain
    f="$( (cd "$rd" && ls -t task_*.md 2>/dev/null) | head -n 1)"
    [ -n "$f" ] || return 0
    id="${f#task_}"; id="${id%.md}"
    [ "$id" = "$cur" ] || echo "$id"
    return 0
  fi
  rv0="$(mtime "$rd/REVIEWED")"; is_num "$rv0" || rv0=0
  rvt="$(reviewed_from "$1" "$rv0")"
  # shellcheck disable=SC2012
  (cd "$rd" && ls task_*.md 2>/dev/null) | while read -r f; do
    id="${f#task_}"; id="${id%.md}"
    [ "$id" = "$cur" ] && continue
    m="$(mtime "$rd/$f")"; is_num "$m" || continue
    [ "$id" = "$rv" ] && [ "$m" -le "$rv0" ] && continue   # written again after its look: a second try (3.0.143)
    [ "$m" -ge "$rvt" ] && echo "$m $id"
  done | sort -k1,1n -k2,2 | awk '{ print $2 }'
}

noreport_of() {  # noreport_of <project>: the task the queue waits for, when it has no report (its run ended before it
  # wrote one: a crash, a stop, a limit after it had done something). The reviewer lists it like a report (3.0.59, the owner
  # 2 Dec: letswork's L84 held the queue for 28 hours while every review said there was nothing to do, since only a
  # task_<id>.md counted as something to review)
  local hd cur="" at rvd
  hd="$(held_after "$1")"; at="${hd##*|}"; hd="${hd%%|*}"
  [ -n "$hd" ] || return 0
  [ "$(kv_get "$EXECS/$1" state 2>/dev/null)" = working ] && cur="$(kv_get "$EXECS/$1" task)"
  [ "$hd" = "$cur" ] && return 0
  # its report is on the reviewer's list. One from before the last look is on none, though the task ended (a crash after
  # the report's last line) since: nobody was told (3.0.143)
  if [ -f "$(reports_dir "$1")/task_$hd.md" ]; then
    case " $(unreviewed_reports "$1" | tr '\n' ' ') " in *" $hd "*) return 0 ;; esac
    rvd="$(mtime "$(reports_dir "$1")/REVIEWED")"
    { is_num "$rvd" && is_num "$at" && [ "$at" -ge "$(reviewed_from "$1" "$rvd")" ]; } || return 0
  elif [ -n "$(task_status "$1" "$hd")" ]; then return 0; fi
  echo "$hd"
}

last_id_of() {  # last_id_of <project>: the highest task id in reports, taken prompts, the queue and next_prompt.md, of the series
  # its newest report is in. An id is letters and a number ("K95"); a project's label may be more ("MY-APP12", 3.0.143: such
  # ids were not seen, and the reviewer was told to start again at 1)
  local rd
  rd="$(reports_dir "$1")"
  [ -d "$rd" ] || return 0
  {
    # shellcheck disable=SC2012
    (cd "$rd" && ls -t task_*.md 2>/dev/null) | head -n 1 | sed 's/^task_/NEWEST /'
    # shellcheck disable=SC2012
    (cd "$rd" && ls task_*.md prompt_*.taken.md 2>/dev/null) | sed -e 's/^task_//' -e 's/^prompt_//'
    (cd "$rd/queue" 2>/dev/null && ls ./*.md 2>/dev/null) | sed -e 's/^\.\///' -e 's/^[0-9]*_//'
    [ -f "$rd/next_prompt.md" ] && sed -n 's/^# Task \([A-Za-z0-9_.-]*\).*/\1/p' "$rd/next_prompt.md" | head -n 1
  } | awk '
    function split_id(s) {  # px, nm: its letters and its number; 0 when it is no id
      sub(/(\.taken)?\.md$/, "", s); px = ""
      if (match(s, /^[A-Za-z]+[0-9]+/)) s = substr(s, 1, RLENGTH)
      else if (s !~ /^[A-Za-z][A-Za-z0-9_-]*[-_][A-Za-z]*[0-9]+$/) return 0
      match(s, /[0-9]+$/); px = substr(s, 1, RSTART - 1); nm = substr(s, RSTART) + 0; return 1 }
    $1 == "NEWEST" { if (split_id($2)) pre = px; next }
    split_id($1) { if (pre != "" && px != pre) next
      if (bid == "" || nm > best) { best = nm; bid = px nm } }
    END { if (bid != "") print bid }'
}

# A BACKLOG item that waits for something says so on its line: "(waits: Q12)", "(waits: until 2026-12-01)",
# "(waits: the partner's template)" — or in Turkish, "(bekliyor: …)". It is not ready work while it waits; one that
# names only questions is ready again once none of them is open, one with a date once that day has come.
backlog_ready() {  # backlog_ready <project>: the number of "- [ ]" items nothing marks as waiting
  local rd open q
  rd="$(reports_dir "$1")"
  [ -f "$rd/BACKLOG.md" ] || { echo 0; return 0; }
  # (an answer that did not come from the owner's hand leaves its question open for the work it holds: 3.0.143)
  open="$(asks_in "$1" open | awk -F'|' '{ printf " %s", $3 }')"
  for q in $(asks_in "$1" replied | cut -d'|' -f3); do ask_tracked "$1" "$q" || open="$open $q"; done
  LC_ALL=C awk -v open="$open " -v today="$(fmt_day "$(now)")" '
    /^- \[ \]/ {
      low = tolower($0)
      if (!match(low, /(waits|bekliyor)[ ]*:/)) { n++; next }
      w = substr($0, RSTART + RLENGTH); sub(/\).*$/, "", w)
      rest = w; blocked = 0; refs = 0; day = 0
      # a date that has come, and every question named beside it (3.0.143: the day alone made it ready)
      if (match(w, /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/)) { if (substr(w, RSTART, 10) > today) next; day = 1 }
      while (match(rest, /Q[0-9]+/)) {
        q = substr(rest, RSTART, RLENGTH); refs++
        if (index(open, " " q " ")) blocked = 1
        rest = substr(rest, 1, RSTART - 1) " " substr(rest, RSTART + RLENGTH)
      }
      if (day) { if (!blocked) n++; next }
      gsub(/[ ,;.&+\/]+|and|ve|or|veya/, "", rest)
      if (refs > 0 && rest == "" && !blocked) n++
    }
    END { print n + 0 }' "$rd/BACKLOG.md"
}

review_fp() {  # review_fp <project>: one number for what a reviewer run reads that the owner, a partner or a commit
  # changes (3.0.76): its BACKLOG, decisions, questions and inbox, and the project's last commit
  local rd; rd="$(reports_dir "$1")"
  { cat "$rd/BACKLOG.md" "$rd/$DECISIONS_FILE" "$rd/$ASK_FILE" "$(inbox_file "$1")" 2>/dev/null
    git -C "$(proj_path "$1")" rev-parse -q --verify HEAD 2>/dev/null; } | cksum | cut -d' ' -f1
}

reviewer_quick() {  # reviewer_quick <project>: "yes <verdict>" when a reviewer run would end at once (its review's quick
  # line), "no <why>" otherwise (3.0.75: 264 of 281 reviewer runs a day did only that). The dispatch's look: it may
  # start the daily clock, never reset it
  ( FL_REVIEW_CLOCK=start cmd_review "$1" ) 2> /dev/null | awk -F'|' '$1 == "verdict" { v = $2 } $1 == "quick" { q = $2; w = $3 }
    END { if (q == "yes") print "yes " v; else print "no " (w == "" ? "-" : w) }'
}

cmd_review() {  # review <project>: what the (scheduled) reviewer should do now, with the facts behind it
  local p="${1:-}" rd n b mode st task last lid ltitle lstatus lage reviewed backlog handed asks replied today cap verdict pf incomplete
  local queued held unrev noreport lastid pending room capleft has_pf=0 is_working=0 msgs q untr
  need_proj "$p"
  local gr glt sh sht cif ciwf
  rd="$(reports_dir "$p")"; n="$(now)"; b="$(budget_now)"; mode="$(mode_of "$p")"
  st="$(kv_get "$EXECS/$p" state 2>/dev/null)"; [ -n "$st" ] || st=unknown
  task="$(kv_get "$EXECS/$p" task 2>/dev/null)"
  # shellcheck disable=SC2012
  last="$( (cd "$rd" 2>/dev/null && ls -t task_*.md 2>/dev/null) | head -n 1)"
  lid=""; ltitle=""; lstatus=""; lage=""
  if [ -n "$last" ]; then
    lid="${last#task_}"; lid="${lid%.md}"
    ltitle="$(awk '/^# / { print substr($0, 3); exit }' "$rd/$last" | tr '|' '/')"
    lstatus="$(task_status "$p" "$lid" | tr '|' '/')"
    lage="$(mtime "$rd/$last")"; is_num "$lage" || lage="$n"; lage=$(( n - lage ))
  fi
  reviewed="$(head -n 1 "$rd/REVIEWED" 2>/dev/null | tr -d ' \t\r')"
  backlog="$(grep -c '^- \[ \]' "$rd/BACKLOG.md" 2>/dev/null)"; is_num "$backlog" || backlog=0
  local ready; ready="$(backlog_ready "$p")"; is_num "$ready" || ready="$backlog"
  handed="$(grep -c '^- \[~\]' "$rd/BACKLOG.md" 2>/dev/null)"; is_num "$handed" || handed=0
  if asks_unseen "$p"; then asks="$(asks_log_open "$p" | grep -c .)"   # a view without its folder: the log (3.0.41)
  else asks="$(asks_of "$p" | grep -c '^a|')"; fi
  # only the owner's answers (through the app, a chat or the drill): one written into the file otherwise is left out (3.0.8);
  # the weekly audit's questions are Flarmony's to settle, never the reviewer's (3.0.29)
  replied=""; untr=""
  for q in $(asks_in "$p" replied noaudit | awk -F'|' '{ print $3 }'); do
    if ask_tracked "$p" "$q"; then replied="${replied:+$replied,}$q"; else untr="${untr:+$untr,}$q"; fi
  done
  msgs="$(msgs_ids "$p" open)"
  today="$(tasks_today "$p")"; cap="$(proj_cap "$p")"
  pf="none"; [ -f "$rd/next_prompt.md" ] && { if prompt_complete "$rd/next_prompt.md"; then pf=waiting; else pf=writing; fi; }
  queued="$(queue_files "$p" | grep -c .)"
  held="$(held_after "$p")"; held="${held%%|*}"; [ "$queued" -gt 0 ] || held=""
  unrev="$(unreviewed_of "$p" | awk '{ printf "%s%s", (c++ ? "," : ""), $0 }')"
  noreport="$(noreport_of "$p")"
  lastid="$(last_id_of "$p")"
  [ "$pf" != none ] && has_pf=1
  [ "$st" = working ] && is_working=1
  pending=$(( queued + has_pf + is_working ))
  room=$(( QUEUE_MAX - pending ))
  if [ "$cap" -gt 0 ]; then capleft=$(( cap - today - queued - has_pf )); else capleft=999; fi
  gr="-"; glt="$(kv_get "$EXECS/$p" gate_task 2>/dev/null)"
  [ -n "$(gate_cmd "$p")" ] && { gr="$(kv_get "$EXECS/$p" gate_result 2>/dev/null)"; [ -n "$gr" ] || gr=none; }
  cif="$(ci_fact "$p")"; ciwf="$(ci_wf_fact "$p")"
  sht="$(pilot_get "share.$p" "-")"
  sh="$(awk -F'|' -v p="$p" '$1 == "P" && $2 == "seven_day" && $3 == p { v = $5 } END { print (v == "" ? "-" : v) }' "$STATE/quota.shares" 2>/dev/null)"
  if [ "$mode" = off ]; then verdict="OFF reason=project-off"
  elif [ "$b" = stop ]; then verdict="PAUSED reason=budget-stop"
  elif [ "$b" = tight ] && [ "$(proj_prio "$p")" -gt 1 ]; then verdict="PAUSED reason=budget-tight"
  elif [ -n "$replied" ]; then verdict="ANSWERS q=$replied"
  elif [ -n "$msgs" ]; then verdict="MESSAGES m=$msgs"
  elif [ "$gr" = fail ] && gate_unseen "$p" "$glt"; then verdict="GATE-FAILED task=$glt"
  elif [ "${cif%%|*}" = fail ] && ! ci_reviewed "$p" "$(kv_get "$(ci_state "$p")" pushed)"; then verdict="CI-FAILED sha=$(printf '%s' "$cif" | cut -d'|' -f2)"
  elif [ -n "$unrev" ]; then verdict="REVIEW tasks=$unrev"
  elif [ "$pf" = writing ]; then verdict="WAIT reason=prompt-being-written"
  elif [ "$backlog" = 0 ]; then verdict="IDLE reason=backlog-empty"
  elif [ "$ready" = 0 ]; then verdict="IDLE reason=backlog-waiting"
  elif [ "$capleft" -le 0 ]; then verdict="IDLE reason=daily-cap"
  elif [ "$room" -le 0 ]; then verdict="WAIT reason=queue-full"
  elif [ "$(proj_prio "$p")" -gt 1 ] && share_over "$p"; then verdict="IDLE reason=share"
  else
    [ "$capleft" -lt "$room" ] && room="$capleft"
    verdict="WRITE-NEXT room=$room"
  fi
  echo "project|$p|$mode|P$(proj_prio "$p")"
  echo "budget|$b"
  echo "pilot|$(pilot_eval | tr ' ' '|')"
  echo "share|${sh:--}|$sht"
  echo "gate|$gr|${glt:--}|$(gate_cmd "$p" | tr '|' '/' | sed 's/^$/-/')"
  echo "ci|$cif"
  echo "ciwf|$ciwf"
  echo "executor|$st|${task:--}"
  echo "next_prompt|$pf"
  echo "queue|$queued|${held:--}|$QUEUE_MAX"
  echo "last_task|${lid:--}|${ltitle:--}|${lstatus:--}|${lage:--}"
  echo "reviewed|${reviewed:--}"
  echo "unreviewed|${unrev:--}"
  echo "noreport|${noreport:--}"   # 3.0.59: in unreviewed, ended without a report (the reviewer prompt says what to do)
  echo "backlog_open|$backlog"
  echo "backlog_ready|$ready"
  echo "backlog_handed|$handed"
  echo "asks_open|$asks"
  echo "asks_replied|${replied:--}"
  echo "asks_untracked|${untr:--}"
  # 3.0.131: questions the owner opened again because a run, not they, had answered them: their own answer replaces
  # what was decided from the earlier one (the reviewer prompt says how)
  q="$(asks_reopened "$p")"; echo "asks_reopened|${q:--}"
  # open questions that lack a field the owner needs to answer in one step (3.0.4: Dikkat maliyeti, every question with
  # why, options, a recommendation and a risk): Q<n>:<missing+missing>, comma-separated. A full run fills them in; it
  # makes no run full by itself (a question in plain text would make every hourly run a full one)
  incomplete="$(asks_full "$p" | awk -F'|' '$1 == "A" && $6 == "open" {
      m = ""; if ($8 == "") m = m "+why"; if ($9 == "") m = m "+options"; if ($10 == "") m = m "+recommendation"; if ($13 == "") m = m "+risk"
      if (m != "") l = l (l == "" ? "" : ",") $3 ":" substr(m, 2) }
    END { print (l == "" ? "-" : l) }')"
  echo "asks_incomplete|$incomplete"
  echo "messages_open|${msgs:--}"
  local nrp; nrp="$(msgs_noreply "$p")"
  echo "messages_noreply|${nrp:--}"   # 3.0.66: taken in ("read"), its reply not written yet
  echo "task_max_min|$TASK_MAX_MIN"
  echo "took_recent|$(grep " TASK-DONE project=$p " "$LOG" 2>/dev/null | tail -n 8 \
    | sed -n 's/.* task=\([^ ]*\) .*took=\([0-9]*\).*/\1=\2/p' \
    | awk -F= '{ printf "%s%s=%d", (c++ ? "," : ""), $1, ($2 + 30) / 60 }' | sed 's/^$/-/')"
  echo "tasks_today|$today|$cap"
  echo "cost_recent|$(awk -F'|' -v p="$p" '$1 == "C" && $2 == p' "$STATE/task_costs" 2>/dev/null | tail -n 8 \
    | awk -F'|' '{ l = l (l == "" ? "" : ",") $3 "=" $7 } END { print (l == "" ? "-" : l) }')"
  echo "lessons|$(grep -c . "$STATE/lessons.log" 2> /dev/null | grep . || echo 0)"
  echo "last_id|${lastid:--}"
  echo "verdict|$verdict"
  # rules: the scheduler's section in the project's CLAUDE.md is current or outdated (- before the project's migration
  # or without CLAUDE.md); quick: nothing for this run to do, so it ends at once (an empty run costs almost nothing)
  local rules="-" sec cm quick=no
  sec="$CONF_DIR/rollout/$p/CLAUDE_section.md"; cm="$(proj_path "$p")/CLAUDE.md"
  if [ "$(basename "$rd")" = "$REPORTS" ] && [ -f "$sec" ] && [ -f "$cm" ]; then
    case "$(cat "$cm")" in *"$(cat "$sec")"*) rules=current ;; *) rules=outdated ;; esac
    # 3.0.70: Flarmony updates its section itself (section_tend); the reviewer's rules task is only for one it has tried
    # and could not place: until then "pending", which asks nothing of the reviewer
    if [ "$rules" = outdated ] && [ "$SECTION_UPDATE" = on ] && [ "$p" != drill ] \
       && [ "$(kv_get "$STATE/sections/$p" tried 2>/dev/null)" != "$(cat "$sec" "$cm" | cksum | cut -d' ' -f1)" ]; then rules=pending; fi
  fi
  local why="" fa efp rf="$STATE/reviewer/$p"
  case "$verdict" in
    OFF*|PAUSED*|WAIT*) quick=yes ;;
    "IDLE reason=backlog-empty"|"IDLE reason=backlog-waiting")
      { [ "$asks" -gt 0 ] || [ "$pending" -gt 0 ]; } && quick=yes
      # 3.0.76: nothing asked and nothing going made every turn a full one that ended "nothing new" (5 Dec: three
      # projects, about 50 a day each): quick once a run found nothing new and nothing it reads changed
      if [ "$quick" = no ]; then
        efp="$(kv_get "$rf" empty_fp 2>/dev/null)"
        [ -n "$efp" ] && [ "$efp" = "$(review_fp "$p")" ] && quick=yes
      fi
      # once a day a full run anyway: an item may wait for something that came (a partner's file, a date)
      fa="$(kv_get "$rf" full_at 2>/dev/null)"
      if ! is_num "$fa"; then  # the clock starts with the first run that sees it
        fa="$n"
        { [ -n "${FLARMONY_MOUNT_ROOT:-}" ] || [ "${FL_P:-}" = "$p" ] || [ "${FL_REVIEW_CLOCK:-}" = start ]; } && [ -f "$rf" ] && kv_set "$rf" full_at "$n"
      fi
      [ "$quick" = yes ] && [ "$FULL_REVIEW_HOURS" -gt 0 ] && [ $(( n - fa )) -ge $(( FULL_REVIEW_HOURS * 3600 )) ] && { quick=no; why=daily; } ;;
    IDLE*) quick=yes ;;
  esac
  [ "$rules" = outdated ] && { quick=no; why=rules; }
  # ci (3.0.60, the owner 2 Dec 2026: every project gets CI first): no workflow file on its main branch (3.0.61: with a CI
  # record or not) and no "CI setup" item yet
  case "$verdict" in "IDLE reason=backlog-empty"|"IDLE reason=backlog-waiting")
    [ "$CI_SETUP_FIRST" = on ] && [ "$p" != drill ] && [ "${ciwf%%|*}" = missing ] && ! grep -qi 'CI setup' "$rd/BACKLOG.md" 2>/dev/null && { quick=no; why=ci; } ;;
  esac
  # oldreports (3.0.3): an older reports folder still beside R after the migration (doctor warns about it)
  local oldr="-" o
  if [ "$(basename "$rd")" = "$REPORTS" ]; then
    for o in "$REPORTS_20" "$OLD_REPORTS"; do [ -d "$(proj_path "$p")/$o" ] && oldr="$o"; done
  fi
  [ "$oldr" != - ] && [ "$quick" = yes ] && { quick=no; why=oldreports; }
  # ozet_missing (3.0.20, the owner: the audit's card shows a Turkish summary the reviewer writes): the picks of the last 7 days
  # of this project with no R/ozet/<id>.md yet
  local oz="" k
  for k in $(rate_picks | awk -F'|' -v p="$p" '$1 == p { print $2 }'); do
    [ -f "$rd/ozet/$k.md" ] || oz="$oz${oz:+,}$k"
  done
  [ -n "$oz" ] && [ "$quick" = yes ] && { quick=no; why=ozet; }
  # perms_granted (3.0.22): permissions the owner granted whose blocked task the reviewer has not queued again (P3:S51)
  local pg; pg="$(perms_granted_open "$p")"
  [ -n "$pg" ] && [ "$quick" = yes ] && { quick=no; why=perms; }
  # audit_bad (3.0.29): its tasks whose weekly spot-check rating is bad (the owner's), with no R/denetim/<id>.followup yet
  local ab; ab="$(audit_bad_open "$p")"
  [ -n "$ab" ] && [ "$quick" = yes ] && { quick=no; why=audit; }
  # reasons_missing (3.0.34: a decision without a reason stayed so): its tasks of the last 30
  # days the reviewer accepted or turned back with no reason given, in review_notes.md neither
  local rm; rm="$(reasons_missing_open "$p")"
  [ -n "$rm" ] && [ "$quick" = yes ] && { quick=no; why=reasons; }
  # messages_noreply (3.0.66): a message an earlier run took in and left without its reply: a full run writes it
  [ -n "$nrp" ] && [ "$quick" = yes ] && { quick=no; why=reply; }
  # deps_stuck (3.0.107): queued prompts that wait for a task nobody will finish (<file>:<task>, …): a full run settles them
  local dst; dst="$(deps_stuck "$p" | tr '\n' ',' | sed 's/,$//')"
  [ -n "$dst" ] && [ "$quick" = yes ] && { quick=no; why=deps; }
  echo "rules|$rules"
  echo "oldreports|$oldr"
  echo "ozet_missing|${oz:--}"
  echo "perms_granted|${pg:--}"
  echo "audit_bad|${ab:--}"
  echo "reasons_missing|${rm:--}"
  echo "deps_stuck|${dst:--}"
  echo "quick|$quick${why:+|$why}"
  # a scheduled reviewer (mounted view, or 3.0.75 one on this Mac: FL_P is its project) told to do a full run: the daily
  # clock starts again. Before 3.0.75 a local reviewer never set it and the daily full run never came
  { [ -n "${FLARMONY_MOUNT_ROOT:-}" ] || [ "${FL_P:-}" = "$p" ]; } && [ "$quick" = no ] && [ -f "$rf" ] && kv_set "$rf" full_at "$n"
  return 0
}
