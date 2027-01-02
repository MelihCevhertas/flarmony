# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). tend.

# ---- questions: first seen, low-risk defaults, answers from a chat

asks_seen_file() { printf '%s/asks_seen/%s' "$STATE" "$1"; }
ask_next_window() {  # ask_next_window <epoch>: the first ASK_WINDOWS hour after it (today or the next day)
  local t="$1" d h w best=""
  [ -n "$(printf '%s' "$ASK_WINDOWS" | tr -d ' ')" ] || { echo "$t"; return 0; }
  d="$(day_start "$t")"
  for w in 0 1; do
    for h in $ASK_WINDOWS; do
      is_num "$h" && h=$((10#$h)) && [ "$h" -le 23 ] || continue   # "08" is eight (3.0.146)
      [ $(( d + w * 86400 + h * 3600 )) -gt "$t" ] || continue
      if [ -z "$best" ] || [ $(( d + w * 86400 + h * 3600 )) -lt "$best" ]; then best=$(( d + w * 86400 + h * 3600 )); fi
    done
    [ -n "$best" ] && break
  done
  echo "${best:-$t}"
}

ask_shown_this_week() {  # ask_shown_this_week <seen file> <epoch>: questions shown this local week that count to the cap
  awk -F= -v from="$(week_start "$2")" '$1 ~ /\.shown$/ && $2 + 0 >= from { s[substr($1, 1, length($1) - 6)] = 1 }
    $1 ~ /\.urgent$/ { u[substr($1, 1, length($1) - 7)] = 1 }
    END { n = 0; for (q in s) if (!(q in u)) n++; print n }' "$1" 2>/dev/null || echo 0
}

ask_release_at() {  # ask_release_at <seen file> <seen epoch> <now>: when a held question may reach the owner (window, weekly cap)
  local sf="$1" seen="$2" n="$3" at
  at="$(ask_next_window "$seen")"
  if [ "$ASK_WEEKLY_MAX" -gt 0 ] && [ "$(ask_shown_this_week "$sf" "$n")" -ge "$ASK_WEEKLY_MAX" ]; then
    at="$(ask_next_window $(( $(week_start "$n") + 7 * 86400 - 1 )))"   # the cap is full: next week's first window
  fi
  echo "$at"
}

ask_tracked() {  # ask_tracked <project> <Qn>: its answer is the owner's: it came through Flarmony since the question was first seen
  # (ASK-ANSWERED: the app, a chat, the drill, or a message of theirs a reviewer recorded with --from-message), the owner
  # rated its task on the audit card (AUDIT-CLOSED; 3.0.131: that closed the question and it was still shown as not
  # theirs), or they said the decision was theirs (ASK-ANSWER-CONFIRMED, 3.0.131)
  local p="$1" q="$2" sf seen since
  sf="$(asks_seen_file "$p")"; seen="$(kv_get "$sf" "$q" 2>/dev/null)"
  since="$(kv_get "$STATE/asks_seen/.untracked" since 2>/dev/null)"
  # the log could not take it then (3.0.146: the reviewer never got that answer)
  [ "$(kv_get "$sf" "$q.tracked" 2> /dev/null)" = 1 ] && return 0
  # a question Flarmony never saw open, or saw before this check began (3.0.8): taken as it is
  is_num "$seen" && is_num "$since" && [ "$seen" -ge "$since" ] || return 0
  awk -v from="$seen" -v pat=" ASK-ANSWERED project=$p q=$q via=" -v aud=" AUDIT-CLOSED project=$p q=$q " -v own=" ASK-ANSWER-CONFIRMED project=$p q=$q " \
    'substr($2, 3) + 0 >= from && (index($0, pat) || index($0 " ", aud) || index($0 " ", own)) { f = 1 } END { exit !f }' "$LOG" 2>/dev/null
}
ask_writer_default() {  # ask_writer_default <project>: the tool that does both its tasks and its reviews, or "-" when two do
  local e r
  e="$(role_motor "$1" executor)"; r="$(role_motor "$1" reviewer)"
  if [ -n "$e" ] && [ "$e" = "$r" ]; then echo "$e"; else echo -; fi
}
ask_writer() {  # ask_writer <project>: the tool whose run most likely wrote an answer found in the questions file now (3.0.131,
  # the owner: "the AI's name there is the one the user uses"): its reviewer's while a reviewer run goes or ended in the
  # last five minutes, else its executor's while a task is worked on, else the one tool both roles use, else "-"
  local f s e n st
  f="$STATE/reviewer/$1"; n="$(now)"
  s="$(kv_get "$f" started 2>/dev/null)"; e="$(kv_get "$f" ended 2>/dev/null)"
  if is_num "$s" && { ! is_num "$e" || [ "$e" -lt "$s" ] || [ $(( n - e )) -lt 300 ]; } && [ $(( n - s )) -lt "$REVIEWER_BUSY_SEC" ]; then
    role_motor "$1" reviewer; return 0
  fi
  st="$(kv_get "$EXECS/$1" state 2>/dev/null)"
  if [ "$st" = working ]; then role_motor "$1" executor; return 0; fi
  ask_writer_default "$1"
}
ask_words() {  # ask_words <project> <Qn>: "<its question>|<its answer as the file has it>" (no "|" inside), in any state
  local f
  f="$(reports_dir "$1")/$ASK_FILE"
  [ -f "$f" ] || { echo "|"; return 0; }
  awk -v id="$2" "$ASK_AWK"'
    function flush() { if (QID == id && !done) { printf "%s|%s\n", clean(question()), clean(V["Answer"]); done = 1 } reset() }
    /^## / { flush(); if ($0 ~ /^## Q[0-9]+[ \t]/) heading($0); next }
    QID != "" { body($0) }
    END { flush(); if (!done) print "|" }' "$f"
}
asks_reopened() {  # asks_reopened <project>: the questions the owner opened again in the last week (their earlier answer was
  # a run's, not theirs), comma-separated: the reviewer is told that the owner's own answer replaces what was decided
  local sf n
  sf="$(asks_seen_file "$1")"; [ -f "$sf" ] || return 0; n="$(now)"
  awk -F= -v n="$n" '$1 ~ /\.reopened$/ && $2 ~ /^[0-9]+$/ && n - $2 < 604800 { sub(/\.reopened$/, "", $1); printf "%s%s", (c++ ? "," : ""), $1 }' "$sf" 2>/dev/null
}
asks_answered_in() {  # asks_answered_in <project>: Qn|state of the questions with an answer in the file or not open
  local f
  f="$(reports_dir "$1")/$ASK_FILE"
  [ -f "$f" ] || return 0
  awk "$ASK_AWK"'
    function flush() { if (QID != "" && (QSTATE != "open" || clean(V["Answer"]) != "")) printf "%s|%s\n", QID, QSTATE; reset() }
    /^## / { flush(); if ($0 ~ /^## Q[0-9]+[ \t]/) heading($0); next }
    QID != "" { body($0) }
    END { flush() }' "$f"
}
asks_untracked() {  # an answer written into ASK_<OWNER>.md without Flarmony (not the app, a chat or the drill): it is not
  # the owner's, so it is logged, shown to them and kept from the reviewer (3.0.8; review leaves it out of ANSWERS).
  # 3.0.131: with the tool whose run most likely wrote it (<Qn>.by), so the app can ask "who decided: you or <tool>?"
  local p="$1" sf q st v n w
  sf="$(asks_seen_file "$p")"; [ -f "$sf" ] || return 0; n="$(now)"
  is_num "$(kv_get "$STATE/asks_seen/.untracked" since 2>/dev/null)" || kv_set "$STATE/asks_seen/.untracked" since "$n"
  asks_answered_in "$p" | while IFS='|' read -r q st; do
    v="$(kv_get "$sf" "$q.tracked" 2>/dev/null)"
    [ "$v" = 1 ] && continue
    if ask_tracked "$p" "$q"; then kv_set "$sf" "$q.tracked" 1; continue; fi
    case "$v" in
      # shown for a week, or for as long as its answer waits to be applied: nothing applies it before the owner says (3.0.143)
      untracked:*) [ $(( n - ${v#untracked:} )) -lt 604800 ] || [ "$st" = replied ] || kv_set "$sf" "$q.tracked" old ;;
      old) [ "$st" != replied ] || kv_set "$sf" "$q.tracked" "untracked:$n" ;;
      *) w="$(ask_writer "$p")"
         kv_set "$sf" "$q.tracked" "untracked:$n"; kv_set "$sf" "$q.by" "$w"
         log_ev ASK-ANSWER-UNTRACKED "project=$p q=$q state=$(clean "$st") by=$(clean "$w")" ;;
    esac
  done
}
project_first() {  # project_first <project>: added (its PROJECT-ADD is in the log) and none of its tasks has ended well yet: its
  # owner is at the screen setting it up (3.0.144: the first questions of a project added at 10 would have come at 18)
  awk -v p="$1" 'index($0 " ", " project=" p " ") { if ($3 == "PROJECT-ADD") y = 1; else if ($3 == "TASK-DONE" && / status=done( |$)/) y = 0 }
    END { exit !y }' "$LOG" 2> /dev/null
}
asks_tend() {  # first sight, the window and the weekly cap (architecture §9), then low-risk defaults once the owner saw them
  local p="$1" sf q seen n def risk shown held at urgent from wr tk
  [ -d "$(reports_dir "$p")" ] || return 0
  mkdir -p "$STATE/asks_seen"; sf="$(asks_seen_file "$p")"; n="$(now)"
  # when the questions file was last written: a new question was written then at the latest (3.0.41: the
  # trace began at first sight, up to 2 minutes later while the Mac is awake, longer while it sleeps)
  wr="$(mtime "$(reports_dir "$p")/$ASK_FILE")"; is_num "$wr" || wr=-
  asks_full "$p" | while IFS='|' read -r _ _ q _ tk st _ _ _ _ _ def risk _ _ _ _; do
    case "$tk" in ""|-|*[!A-Za-z0-9_-]*) tk="" ;; esac   # its task, said with ASK-NEW (3.0.54)
    [ "$st" = open ] || continue
    seen="$(kv_get "$sf" "$q" 2>/dev/null)"; shown="$(kv_get "$sf" "$q.shown" 2>/dev/null)"; held="$(kv_get "$sf" "$q.held" 2>/dev/null)"
    if ! is_num "$seen"; then
      urgent=0
      [ "$risk" = high ] && urgent=1
      # Flarmony's own question: added in the last day (ids repeat: a new drill starts again at Q1, 3.0.6), and for the
      # drill only since this drill started (3.0.8: two drills on one day)
      from=$(( n - 86400 ))
      [ "$p" = drill ] && is_num "$(kv_get "$(drill_file)" started 2>/dev/null)" && from="$(kv_get "$(drill_file)" started)"
      awk -v from="$from" -v pat=" ASK-ADDED project=$p q=$q by=flarmony" \
        'substr($2, 3) + 0 >= from && index($0, pat) { f = 1 } END { exit !f }' "$LOG" 2>/dev/null && urgent=1
      if [ "$urgent" = 0 ] && project_first "$p"; then at="$n"; else at="$(ask_release_at "$sf" "$n" "$n")"; fi
      if [ "$urgent" = 1 ] || [ "$at" -le "$n" ]; then
        # one write (3.0.146: its hour lost, a question was shown before its time)
        if [ "$urgent" = 1 ]; then kv_set "$sf" "$q" "$n" "$q.shown" "$n" "$q.urgent" 1; else kv_set "$sf" "$q" "$n" "$q.shown" "$n"; fi || continue
        if [ "$urgent" = 1 ]; then log_ev ASK-NEW "project=$p q=$q risk=${risk:--} urgent=1 written=$wr${tk:+ task=$tk}${ASKS_BY:+ by=$ASKS_BY}"; else log_ev ASK-NEW "project=$p q=$q risk=${risk:--} written=$wr${tk:+ task=$tk}${ASKS_BY:+ by=$ASKS_BY}"; fi
        log_ev ASK-SHOWN "project=$p q=$q held=0"   # every question that reaches the owner says so, held or not (3.0.11)
      else
        kv_set "$sf" "$q" "$n" "$q.held" "$at" || continue
        log_ev ASK-NEW "project=$p q=$q risk=${risk:--} held_until=$at written=$wr${tk:+ task=$tk}${ASKS_BY:+ by=$ASKS_BY}"
      fi
      continue
    fi
    if ! is_num "$shown" && ! is_num "$held"; then kv_set "$sf" "$q.shown" "$seen"; shown="$seen"; fi   # seen before 2.5.2: shown then
    if ! is_num "$shown"; then
      if project_first "$p"; then at="$n"; [ "$n" -ge "$held" ] || held="$n"
      else [ "$n" -ge "$held" ] || continue; at="$(ask_release_at "$sf" "$seen" "$n")"; fi
      if [ "$at" -gt "$n" ]; then kv_set "$sf" "$q.held" "$at"; continue; fi   # the week's cap filled up meanwhile
      # shown late (3.0.33: followup Q31/Q32 reached the owner 1h47m after their window, the Mac asleep, and nothing
      # said so): how long after its window, when that is more than one dispatch gap
      if [ $(( n - held )) -gt 600 ]; then log_ev ASK-SHOWN "project=$p q=$q held=$(( n - seen )) late=$(( n - held ))"
      else log_ev ASK-SHOWN "project=$p q=$q held=$(( n - seen ))"; fi
      kv_set "$sf" "$q.shown" "$n"
      continue
    fi
    [ "$ASK_DEFAULT_HOURS" -gt 0 ] || continue
    [ "$risk" = low ] && [ -n "$def" ] || continue
    [ $(( n - shown )) -ge $(( ASK_DEFAULT_HOURS * 3600 )) ] || continue
    ( asks_answer "$p" "$q" "$def" "$(tl "(otomatik: $ASK_DEFAULT_HOURS saatte cevap gelmedi, varsayılan seçildi; $(fmt_local "$n") $TZ_LABEL)" "(automatic: no answer in $ASK_DEFAULT_HOURS hours, the default was chosen; $(fmt_local "$n") $TZ_LABEL)")" default ) > /dev/null 2>&1
  done
  asks_untracked "$p"
  asks_sig "$p" > "$STATE/asks_seen/.$p.mtime"   # the questions file as last read (the hook's test, 3.0.56)
}
asks_sig() {  # asks_sig <project>: its questions file's change time and size (a write in the same second changes the size)
  local f; f="$(reports_dir "$1")/$ASK_FILE"
  [ -f "$f" ] || { echo -; return 0; }
  printf '%s %s\n' "$(mtime "$f")" "$(wc -c 2>/dev/null < "$f" | tr -d ' ')"
}
asks_tend_locked() {  # asks_tend under its project's lock: the dispatch and the hook never record a question twice
  mkdir -p "$STATE/asks_seen"
  file_lock "$STATE/asks_seen/.$1.tend" || return 0
  asks_tend "$1"
  file_unlock "$STATE/asks_seen/.$1.tend"
}
cmd_asks_written() {  # _asks-written <project>: the PostToolUse hook of Flarmony's runs (3.0.56: a question
  # was recorded a dispatch gap, up to 2 minutes, after it was written, and a mounted digest could miss it meanwhile).
  # When the call changed the project's ASK_<OWNER>.md, its new questions are recorded now (ASK-NEW by=hook; a high-risk
  # one shown at once, the others held for their hour as always). It never fails the run.
  local p="${1:-}"
  cat > /dev/null 2>&1   # Claude Code's JSON: what changed is read from the file itself
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || exit 0
  proj_get "$p" 1 > /dev/null 2>&1 || exit 0
  [ -f "$(reports_dir "$p")/$ASK_FILE" ] || exit 0
  [ "$(asks_sig "$p")" = "$(head -n 1 "$STATE/asks_seen/.$p.mtime" 2>/dev/null)" ] && exit 0
  ASKS_BY=hook FLARMONY_KV_TRIES=100 asks_tend_locked "$p" > /dev/null 2>&1
  exit 0
}

# ---- runs that never end, things left running

overdue_tend() {  # a headless run older than RUN_MAX_MIN is stopped (RUN-OVERDUE); _run-ended closes its task as incomplete
  local p="$1" s u sl
  [ "$RUN_MAX_MIN" -gt 0 ] || return 0
  run_active "$p" || return 0
  u="$(runs_dir "$p")/current"; s="$(kv_get "$u" started)"; is_num "$s" || return 0
  sl="$(kv_get "$u" slept)"; is_num "$sl" || sl=0   # the Mac slept this long during the run (sleep_tend): not its time
  [ $(( $(now) - s - sl )) -ge $(( RUN_MAX_MIN * 60 )) ] || return 0
  if [ "$(kv_get "$u" overdue)" != 1 ]; then
    kv_set "$u" overdue 1
    log_ev RUN-OVERDUE "project=$p run=$(kv_get "$u" ts) took=$(( $(now) - s ))"
  fi   # one that did not end is told again; the second time it is killed (cmd_stop, 3.0.143)
  cmd_stop "$p" > /dev/null 2>&1 || true
}

log_rotate() {  # events.log above LOG_MAX_MB: lines older than LOG_KEEP_DAYS move to events.log.old (appended).
  # Every reader needs at most 30 days. Writers never wait: the file is renamed first, so a line written meanwhile
  # goes to a new events.log; the kept days take that file's place only where none is (ln never replaces one), and the
  # lines of each one made meanwhile are taken in first (3.0.47: the cat-then-mv lost 6 of 3000 lines written
  # during a rotation). After each rename a second's pause lets a writer that opened the old name finish its line.
  local sz cut r k nw tl i ok ord=""
  # a dead rotation's lock (10 minutes old) is taken back before anything else (3.0.53: only a rotation the
  # log's size started looked at it)
  [ -d "$STATE/log.rotate" ] && [ "$(age "$STATE/log.rotate")" -gt 600 ] && rm -rf "$STATE/log.rotate"
  # what an earlier rotation left goes back first, whatever the log's size (3.0.52: only the next
  # size-triggered rotation recovered it)
  for r in "$LOG".rot.* "$LOG".keep.* "$LOG".new.* "$LOG".tail.*; do
    [ -f "$r" ] || continue
    if mkdir_excl "$STATE/log.rotate" .claim; then rotate_recover; rm -rf "$STATE/log.rotate"; fi
    break
  done
  [ -f "$LOG" ] || return 0
  sz="$(fsize "$LOG")"; is_num "$sz" || return 0
  [ "$sz" -gt $(( LOG_MAX_MB * 1048576 )) ] || return 0
  if ! mkdir_excl "$STATE/log.rotate" .claim; then   # one rotation at a time; one that died 10 min ago is over
    [ "$(age "$STATE/log.rotate")" -gt 600 ] || return 0
    rm -rf "$STATE/log.rotate"; mkdir_excl "$STATE/log.rotate" .claim || return 0
  fi
  rotate_recover   # what an earlier rotation left beside the log goes back into it first (3.0.51)
  cut=$(( $(now) - LOG_KEEP_DAYS * 86400 )); r="$LOG.rot.$$"; k="$LOG.keep.$$"; nw="$LOG.new.$$"; tl="$LOG.tail.$$"
  if mv "$LOG" "$r"; then
    sleep 1
    # a question still open keeps its ASK-NEW and ASK-SHOWN lines however old (3.0.45: a mounted view and the
    # digest count open questions from the log, and a rotation would have dropped the oldest ones)
    if awk -v cut="$cut" -v old="$LOG.old" -v keep="$k" '
      function key(   i, p, q) { p = q = ""; for (i = 4; i <= NF; i++) { if ($i ~ /^project=/) p = substr($i, 9); if ($i ~ /^q=/) q = substr($i, 3) } return p "|" q }
      NR == FNR { if ($3 ~ /^ASK-(NEW|REOPENED|UNCLEAR)$/) O[key()] = 1; else if ($3 == "ASK-ANSWERED" || $3 == "AUDIT-CLOSED") delete O[key()]; next }
      { t = $2; sub(/^t=/, "", t)
        if (t + 0 < cut && !(($3 == "ASK-NEW" || $3 == "ASK-SHOWN" || $3 == "AUDIT-ASKED") && (key() in O))) print >> old; else print > keep }' "$r" "$r" &&
       { [ -f "$k" ] || : > "$k"; } && mv "$k" "$nw"; then
      i=0; ok=1
      # every write is checked before anything is removed (3.0.50): a failed one leaves its files on disk
      until ln "$nw" "$LOG" 2> /dev/null; do   # a writer made a new events.log meanwhile: its lines come after the kept
        i=$(( i + 1 ))
        # never stuck, never lossy: after 20 tries the kept days are appended after the writers' lines (an append is
        # one write each; nothing is replaced), out of order but all there (3.0.48: it replaced the log)
        if [ "$i" -gt 20 ]; then if cat "$nw" >> "$LOG"; then ord=" order=appended"; else ok=0; fi; break; fi
        if mv "$LOG" "$tl" 2> /dev/null; then sleep 1; if cat "$tl" >> "$nw"; then rm -f "$tl"; else ok=0; break; fi; fi
      done
      if [ "$ok" = 1 ]; then rm -f "$nw" "$r"; log_ev LOG-ROTATED "was=$sz kept_days=$LOG_KEEP_DAYS$ord"
      else log_ev STATE-WRITE-FAILED "file=events.log key=rotate reason=merge"; fi
    else   # the split failed (a full disk): the whole log goes back after the lines written meanwhile; nothing removed
      cat "$r" >> "$LOG" && rm -f "$r" "$k"
      log_ev STATE-WRITE-FAILED "file=events.log key=rotate reason=split"
    fi
  fi
  rm -rf "$STATE/log.rotate"
}

rotate_recover() {  # under the rotation lock: the files a rotation that failed or died left beside events.log go back
  # into it, appended (out of order, nothing lost), each removed only after its append (3.0.51: a failed
  # merge's files were recovered only by a stale lock). Per rotation (its process id): a finished split (new.<id>: the
  # kept days, renamed only after the split succeeded) goes back with its tail and the whole copy goes; an unfinished
  # one (keep.<id> only: maybe partial) is not trusted: the whole copy goes back and the partial file goes (3.0.52,
  # a partial keep could be taken for complete and the original removed)
  local f g id ids="" n=0
  for f in "$LOG".rot.* "$LOG".keep.* "$LOG".new.* "$LOG".tail.*; do
    [ -f "$f" ] || continue
    id="${f##*.}"; [ "$id" = "$$" ] && continue
    case " $ids " in *" $id "*) continue ;; esac
    ids="$ids $id"
    if [ -f "$LOG.new.$id" ]; then
      for g in "$LOG.new.$id" "$LOG.tail.$id"; do
        [ -f "$g" ] || continue; cat "$g" >> "$LOG" && rm -f "$g" && n=$(( n + 1 ))
      done
      [ -f "$LOG.new.$id" ] || rm -f "$LOG.rot.$id" "$LOG.keep.$id"
    else
      for g in "$LOG.tail.$id" "$LOG.rot.$id"; do
        [ -f "$g" ] || continue; cat "$g" >> "$LOG" && rm -f "$g" && n=$(( n + 1 ))
      done
      [ -f "$LOG.rot.$id" ] || rm -f "$LOG.keep.$id"
    fi
  done
  [ "$n" = 0 ] || log_ev LOG-RECOVERED "files=$n"
  return 0
}

lost_tend() {  # lost_tend <project>: a run whose claude and wrapper are both gone without _run-ended (the Mac restarted,
  # the wrapper was killed) is closed here: RUN-LOST, then _run-ended closes its task as incomplete
  local p="$1" u pid wp t f="$EXECS/$1" s
  u="$(runs_dir "$p")/current"
  if [ ! -f "$u" ]; then   # a run whose end was cut off half way (the machine went down in _run-ended; 3.0.143)
    for t in "$(runs_dir "$p")"/last.tmp.*; do
      [ -f "$t" ] || continue
      case "${t##*/last.tmp.}" in *[!0-9]*) continue ;; esac
      { [ "$(age "$t")" -gt 300 ] && ! kill -0 "${t##*.}" 2> /dev/null; } || continue
      s="$(kv_get "$t" started)"; wp="$(mtime "$t")"
      # the task of that run: begun while it went (3.0.146: a later one of a Terminal session was closed in its place)
      if [ "$(kv_get "$f" state 2> /dev/null)" = working ] && is_num "$s" && is_num "$wp" && [ "$(kv_get "$f" since)" -ge "$s" ] 2> /dev/null && [ "$(kv_get "$f" since)" -le "$wp" ]; then
        log_ev RUN-LOST "project=$p run=$(kv_get "$t" ts)"
        cmd_task "done" "$p" "$(kv_get "$f" task)" --status incomplete > /dev/null
      fi
      if [ "$(runs_dir "$p")/last" -nt "$t" ]; then rm -f "$t"; else mv "$t" "$(runs_dir "$p")/last" 2> /dev/null; fi   # never over a later run's
    done
    return 0
  fi
  pid="$(kv_get "$u" pid)"; wp="$(kv_get "$u" wpid)"
  is_num "$pid" || return 0                         # "starting": run_active gives it 120 s
  run_is_own "$u" && return 0
  is_num "$wp" && kill -0 "$wp" 2>/dev/null && return 0   # the wrapper is about to report the end itself
  log_ev RUN-LOST "project=$p run=$(kv_get "$u" ts)"
  cmd_run_ended "$p" "$(kv_get "$u" ts)" 255 > /dev/null
}

gone_tend() {  # what a view that may not delete renamed out of the way (lock_rm, file_gone) is cleared here, once an hour (3.0.141)
  local f="$STATE/gone.last" p d
  [ "$(age "$f")" -lt 3600 ] && [ -f "$f" ] && return 0
  : > "$f"
  {
    find "$STATE" -maxdepth 4 -name '*.gone.[0-9]*' -prune -print
    for p in $(proj_names); do d="$(reports_dir "$p")"; [ -d "$d" ] && find "$d" -maxdepth 2 -name '*.gone.[0-9]*' -prune -print; done
  } 2> /dev/null | grep -E '\.gone\.[0-9]+\.[0-9]+$' | while IFS= read -r d; do rm -rf "$d" 2> /dev/null; done   # its own names only (3.0.146: not "notes.gone.20261231.md")
  return 0
}

sleep_tend() {  # dispatch: a gap since the last dispatch over 10 minutes is the Mac asleep (SLEPT); every run going
  # gets it as "slept" so its RUN_MAX_MIN counts only time awake
  local last="$1" n gap p u s g
  [ -f "$STATE/sleeps" ] || sleeps_seed
  n="$(now)"; is_num "$last" || return 0
  gap=$(( n - last )); [ "$gap" -gt 600 ] || return 0
  log_ev SLEPT "for=$gap"
  sleeps_add "$n" "$gap"
  for p in $(proj_names); do
    u="$(runs_dir "$p")/current"; [ -f "$u" ] || continue
    # never more than the run is old (3.0.146: one started right after the machine woke got the whole night)
    g="$gap"; s="$(kv_get "$u" started)"; is_num "$s" && [ "$n" -ge "$s" ] && [ $(( n - s )) -lt "$gap" ] && g=$(( n - s ))
    s="$(kv_get "$u" slept)"; is_num "$s" || s=0
    kv_set "$u" slept $(( s + g ))
  done
}

# 3.0.127 (the owner, 28 Dec: "reviewer silent" was raised 61 times in a week in which the machine slept 18-24 hours a
# day, each time for nothing): the sleeps as a list (<state>/sleeps: "<epoch it woke> <seconds asleep>" a line, the
# last few hundred), so that a silence is counted in the time this machine was awake
sleeps_add() {  # sleeps_add <woke> <seconds asleep>
  local f="$STATE/sleeps" c
  printf '%s %s\n' "$1" "$2" >> "$f" || return 0
  c="$(wc -l < "$f" 2>/dev/null | tr -d ' ')"
  if is_num "$c" && [ "$c" -gt 400 ]; then tail -n 200 "$f" > "$f.tmp.$$" && mv "$f.tmp.$$" "$f"; fi
  return 0
}
sleeps_seed() {  # the list's first lines, once: the sleeps the events log has (a release from before 3.0.127 kept none)
  mkdir -p "$STATE" 2> /dev/null || return 0
  awk '$3 == "SLEPT" { t = $2; sub(/^t=/, "", t); g = $4; sub(/^for=/, "", g); if (t ~ /^[0-9]+$/ && g ~ /^[0-9]+$/) print t, g }' "$LOG" 2> /dev/null \
    | tail -n 200 > "$STATE/sleeps.tmp.$$" && mv "$STATE/sleeps.tmp.$$" "$STATE/sleeps"
  return 0
}
asleep_since_v() {  # asleep_since_v <var> <since> <now>: the seconds of [since, now] this machine was asleep, into a
  # variable (no subshell: the brief asks): the sleeps the dispatch saw (sleeps_add), and the time since its last look
  # when that is over 10 minutes (asleep now, or just woken and the dispatch has not looked yet)
  local _as_w _as_g _as_lo _as_t=0 _as_d=""
  if [ -f "$STATE/sleeps" ]; then
    while read -r _as_w _as_g; do
      if ! is_num "$_as_w" || ! is_num "$_as_g"; then continue; fi
      [ "$_as_w" -gt "$2" ] || continue
      _as_lo=$(( _as_w - _as_g )); [ "$_as_lo" -ge "$2" ] || _as_lo="$2"
      [ "$_as_w" -le "$3" ] || _as_w="$3"
      [ "$_as_w" -gt "$_as_lo" ] && _as_t=$(( _as_t + _as_w - _as_lo ))
    done 2> /dev/null < "$STATE/sleeps"
  fi
  [ -f "$STATE/dispatch.last" ] && read -r _as_d 2> /dev/null < "$STATE/dispatch.last"
  if is_num "$_as_d" && [ $(( $3 - _as_d )) -gt 600 ]; then
    _as_lo="$_as_d"; [ "$_as_lo" -ge "$2" ] || _as_lo="$2"
    [ "$3" -gt "$_as_lo" ] && _as_t=$(( _as_t + $3 - _as_lo ))
  fi
  printf -v "$1" '%s' "$_as_t"
}

resident_tend() {  # something left running 10 minutes past its time, registered with --stop, is stopped with it
  local f n u cmd p w at
  [ -d "$RESID" ] || return 0
  n="$(now)"
  for f in "$RESID"/*__*; do
    [ -f "$f" ] || continue
    u="$(kv_get "$f" until)"; cmd="$(kv_get "$f" stop)"
    is_num "$u" && [ -n "$cmd" ] && [ "$n" -gt $(( u + 600 )) ] || continue
    # one that failed is tried again every 10 minutes, and its record stays (3.0.146: "closed" was said before it ran)
    at="$(kv_get "$f" stop_at 2> /dev/null)"; is_num "$at" && [ $(( n - at )) -lt 600 ] && continue
    p="$(kv_get "$f" project)"; w="$(kv_get "$f" what)"
    mkdir -p "$(runs_dir "$p")"; kv_set "$f" stop_at "$n" || continue
    # with the owner's login environment, as a test gate: adb or docker is on their PATH, not on the dispatch job's
    (cd "$(proj_path "$p")" 2>/dev/null && FL_SELF="$SELF" FL_F="${f##*/}" FL_U="$u" FL_CMD="$cmd" FL_SHELL="$(plat_run_shell)" FL_ZSH="$(plat_zsh)" \
      nohup /bin/bash -c 'if [ "$FL_SHELL" = zsh ]; then "$FL_ZSH" -lic "eval \"\$FL_CMD\""; else /bin/bash -lc "eval \"\$FL_CMD\""; fi
        "$FL_SELF" _resident-stopped "$FL_F" "$?" "$FL_U"' > "$(runs_dir "$p")/stop_$w.log" 2>&1 < /dev/null &)
  done
}
cmd_resident_stopped() {  # _resident-stopped <record> <exit status> <its until>
  local f="$RESID/${1##*/}" rc="$2" p w
  [ -f "$f" ] || return 0
  p="$(kv_get "$f" project)"; w="$(kv_get "$f" what)"
  [ "$(kv_get "$f" until)" = "$3" ] || return 0   # extended meanwhile: it stays
  if [ "$rc" = 0 ]; then rm -f "$f"; log_ev RESIDENT-STOP "project=$p what=$w"
  else log_ev RESIDENT-STOP "project=$p what=$w rc=$(clean "$rc")"; fi
}

# ---- health: the outside things Flarmony depends on

cmd_health() {  # health: H|check|ok or fail|detail (dispatch writes it to health every HEALTH_SEC; brief shows the fails)
  local n p a e dir runs d ld lf m
  if [ -n "${FLARMONY_MOUNT_ROOT:-}" ] || [ "${1:-}" = --cached ]; then cat "$STATE/health" 2>/dev/null; return 0; fi
  n="$(now)"
  # Claude Code where a role needs it or it is there (M1: a machine on Codex alone has no claude fail)
  if claude_bin > /dev/null; then echo "H|claude|ok|$(claude_bin)"; elif motor_in_use claude; then echo "H|claude|fail|claude not found"; fi
  # Codex's login, kept for the apps' motors list (M5: the snapshot does not ask it); a fail where a role runs on it (M1)
  if ! motor_in_use codex; then codex_bin > /dev/null 2>&1 && codex_auth_refresh
  else
    case "$(codex_auth)" in
      missing) echo "H|codex|fail|$(tl "codex bulunamadı: bir projenin görevleri Codex'te" "codex not found: a project's tasks run on Codex")" ;;
      out) echo "H|codex|fail|$(tl "Codex'e giriş yapılmamış: codex login" "Codex is not logged in: codex login")" ;;
      *) echo "H|codex|ok|$(codex_bin 2> /dev/null)" ;;
    esac
  fi
  # the Antigravity CLI where a project's tasks run on it (M3): found, and its guard proven for the version here
  if motor_in_use agy; then
    case "$(agy_state)" in
      ready) echo "H|agy|ok|$(agy_bin 2> /dev/null)" ;;
      unproven) echo "H|agy|fail|$(tl "agy'nin guard'ı bu sürümde doğrulanmadı: flarmony _agy-probe --again" "agy's guard is not proven on this version: flarmony _agy-probe --again")" ;;
      *) echo "H|agy|fail|$(tl "agy bulunamadı: bir projenin görevleri agy'de" "agy not found: a project's tasks run on agy")" ;;
    esac
  fi
  # its login, and when it ends (W1, 5 Dec: a login that ends in a week reached the owner only through a run's log);
  # the sandbox tools on Linux and WSL; WSL 1, which has no sandbox. The app and the digest show a fail.
  a="$(claude_auth)"; motor_in_use claude || a=-
  case "$a" in
    out) echo "H|login|fail|$(tl "Claude Code'a giriş yapılmamış: claude auth login" "Claude Code is not logged in: claude auth login")" ;;
    in\ *)
      e="${a#in }"
      if ! is_num "$e"; then echo "H|login|ok|"
      elif [ "$e" -le "$n" ]; then echo "H|login|fail|$(tl "Claude girişi bitti: claude auth login" "the Claude login has ended: claude auth login")"
      else
        # from its earliest day (login_from, 3.0.128)
        lf="$(login_from claude "$e")"; ld="$(login_days_left "$lf")"
        if [ "$ld" -ge 7 ]; then echo "H|login|ok|ends $(fmt_day "$lf")"
        elif [ "$lf" = "$e" ]; then echo "H|login|fail|$(tl "Claude girişi $ld gün sonra bitiyor ($(fmt_day "$e")): ondan önce claude auth login" "the Claude login ends in $ld day(s) ($(fmt_day "$e")): claude auth login before then")"
        elif [ "$ld" -lt 1 ]; then echo "H|login|fail|$(tl "Claude girişi her an bitebilir (en geç $(fmt_day "$e")): şimdi claude auth login" "the Claude login may end any time now ($(fmt_day "$e") at the latest): claude auth login now")"
        else echo "H|login|fail|$(tl "Claude girişi $ld gün sonra bitebilir ($(fmt_day "$lf"), en geç $(fmt_day "$e")): ondan önce claude auth login" "the Claude login may end in $ld day(s) ($(fmt_day "$lf"), $(fmt_day "$e") at the latest): claude auth login before then")"; fi
      fi ;;
  esac
  if [ "$a" != - ]; then
    m="$(plat_sandbox_missing | tr '\n' ' ' | sed 's/ $//')"
    [ -n "$m" ] && echo "H|sandbox|fail|Claude Code's sandbox needs $m: $(plat_install_hint "$m")"
    plat_wsl && [ "$(wsl_version)" = 1 ] && echo "H|wsl|fail|WSL 1 has no sandbox for Claude Code: wsl --set-version $(wsl_distro) 2"
  fi
  if [ "$GUARD" = on ] && claude_bin > /dev/null; then
    if ! claude_has_settings "$(claude_bin)"; then echo "H|guard|fail|this claude has no --settings: headless runs go without the guard"
    elif grep -q " GUARD-NOPARSER " "$LOG" 2>/dev/null && [ "$(grep " GUARD-NOPARSER " "$LOG" | tail -n 1 | sed 's/.* t=\([0-9]*\) .*/\1/')" -gt $(( n - 86400 )) ]; then
      echo "H|guard|fail|neither jq nor python3: the guard lets every call through"
    else echo "H|guard|ok|"; fi
  fi
  a="$(config_errors | head -n 1)"
  if [ -n "$a" ]; then echo "H|config|fail|$(printf '%s' "${a#ERROR }" | tr '|' '/')"; else echo "H|config|ok|"; fi
  [ "$QUOTA" = on ] && quota_health "$n"
  # a project whose headless runs ended today must have token data from today: else Claude Code's file format changed.
  # Only Claude Code's runs of a minute or more: Codex keeps no Claude transcript, a run that fails at once writes none
  runs="$(awk -v from=$(( n - 86400 )) '
    function v(k,   i) { for (i = 4; i <= NF; i++) if (index($i, k "=") == 1) return substr($i, length(k) + 2); return "" }
    $2 !~ /^t=/ || substr($2, 3) + 0 < from { next }
    $3 == "RUN-START" && v("agent") != "" && v("agent") != "claude" { CX[v("project") " " v("run")] = 1 }
    $3 == "RUN-END" && !((v("project") " " v("run")) in CX) && v("took") + 0 >= 60 { print v("project") }' "$LOG" 2>/dev/null | sort -u)"
  if [ -n "$runs" ]; then
    d="$(usage_buckets $(( n - 86400 )) | awk -F'|' '{ print $2 }' | sort -u)"
    for p in $runs; do
      proj_get "$p" 1 > /dev/null || continue   # taken out since (the monthly drill): its sessions are nobody's now (3.0.144)
      if printf '%s\n' "$d" | grep -qx "$p"; then echo "H|transcripts:$p|ok|"
      else echo "H|transcripts:$p|fail|runs today but no token data: Claude Code's session format may have changed"; fi
    done
  fi
  for p in $(proj_names); do
    fire_ready "$p" || continue
    a="$(grep " REVIEWER-FIRED project=$p\$" "$LOG" 2>/dev/null | tail -n 1 | sed 's/.* t=\([0-9]*\) .*/\1/')"
    e="$(grep " REVIEWER-FIRE-FAILED project=$p " "$LOG" 2>/dev/null | tail -n 1 | sed 's/.* t=\([0-9]*\) .*/\1/')"
    if is_num "$e" && { ! is_num "$a" || [ "$e" -gt "$a" ]; }; then echo "H|fire:$p|fail|the last reviewer start was refused"
    else echo "H|fire:$p|ok|"; fi
  done
  dir="$HOME"
  a="$(df -Pk "$dir" 2>/dev/null | awk 'NR == 2 { print int($4 / 1048576) }')"
  if is_num "$a" && [ "$a" -lt "$HEALTH_DISK_GB" ]; then echo "H|disk|fail|$a GB free"; elif is_num "$a"; then echo "H|disk|ok|$a GB free"; fi
  return 0
}
health_due() { mkdir -p "$STATE" 2> /dev/null && : > "$STATE/health.due"; }   # what a check said has changed: the next dispatch asks again
health_tend() {  # (also: events.log rotation, at most hourly)
  local h="$STATE/health" s="$HEALTH_SEC"
  # 3.0.128 (28 Dec: after a new login its alert stood for up to an hour): at once when health_due was asked (a new
  # Claude login or token, quota_fetch); with QUOTA=off nothing here sees a new login, so while the login's alert
  # stands it is asked every 10 minutes
  if [ "$QUOTA" != on ] && [ "$s" -gt 600 ] && grep -q '^H|login|fail|' "$h" 2> /dev/null; then s=600; fi
  [ -f "$h" ] && [ ! -f "$STATE/health.due" ] && [ "$(age "$h")" -lt "$s" ] && return 0
  rm -f "$STATE/health.due"
  log_rotate
  # what a doctor in a mounted view could not remove (3.0.32: .doctor.9 and .doctor.out.9, left by a VM that
  # may not delete): on the Mac, an hour later
  find "$STATE" -maxdepth 1 -name '.doctor.*' -mmin +60 -exec rm -rf {} + 2>/dev/null
  cmd_health > "$h.tmp.$$" 2>/dev/null && mv "$h.tmp.$$" "$h"
  rm -f "$h.tmp.$$"
  # what the machine itself uses, for a mounted view (its own uname is the chat's Linux VM)
  cmd_platform > "$STATE/platform.tmp.$$" 2>/dev/null && mv "$STATE/platform.tmp.$$" "$STATE/platform"
  rm -f "$STATE/platform.tmp.$$"
}

attention_tend() {  # brief's red, orange and amber alerts become events: ATTENTION when one appears, ATTENTION-CLEARED
  # when it goes (3.0.3), so what needed the owner and for how long is in events.log, not only on the screen of the moment
  local f="$STATE/attention" cur old key lv kd pj v
  [ -f "$f" ] && [ "$(age "$f")" -lt "$ATTENTION_SEC" ] && return 0
  cur="$(cmd_brief 2>/dev/null | awk -F'|' '$1 == "att" && $2 != "info" && $2 != "" { print $2 "|" $3 "|" $4 "|" $5 }' | sort -u)"
  old="$(cat "$f" 2>/dev/null)"
  printf '%s\n' "$cur" | while IFS='|' read -r lv kd pj v; do
    [ -n "$kd" ] || continue
    key="$lv|$kd|$pj|"
    printf '%s\n' "$old" | grep -qF -- "$key" && continue
    log_ev ATTENTION "level=$lv$( [ "$pj" != "-" ] && [ -n "$pj" ] && printf ' project=%s' "$pj") kind=$kd$( [ -n "$v" ] && printf ' value=%s' "$(clean "$(printf '%s' "$v" | cut -c1-60)")")"
  done
  printf '%s\n' "$old" | while IFS='|' read -r lv kd pj v; do
    [ -n "$kd" ] || continue
    key="$lv|$kd|$pj|"
    printf '%s\n' "$cur" | grep -qF -- "$key" && continue
    log_ev ATTENTION-CLEARED "level=$lv$( [ "$pj" != "-" ] && [ -n "$pj" ] && printf ' project=%s' "$pj") kind=$kd"
  done
  mkdir -p "$STATE"; printf '%s\n' "$cur" > "$f.tmp.$$" && mv "$f.tmp.$$" "$f"
}

shares_tend() {  # quota.shares (each project's estimated share) and task_costs, each at most every 10 minutes
  # (the app's `quota --records` also rewrites quota.shares every minute; task_costs has its own clock)
  if [ "$QUOTA" = on ] && ! { [ -f "$STATE/quota.shares" ] && [ "$(age "$STATE/quota.shares")" -lt 600 ]; }; then
    quota_report > /dev/null 2>&1
  fi
  if ! { [ -f "$STATE/task_costs" ] && [ "$(age "$STATE/task_costs")" -lt 600 ]; }; then
    task_costs > /dev/null 2>&1
  fi
  return 0
}
