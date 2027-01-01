# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). lock.

# ---------------------------------------------------------------------------------------------------- heavy lock

lock_line() { if [ -f "$OWNER" ]; then head -n 1 "$OWNER"; else echo "(lock without owner.txt)"; fi; }
lock_age() { if [ -f "$OWNER" ]; then age "$OWNER"; else age "$LOCK"; fi; }
lock_stale() {  # not refreshed for STALE_MIN minutes of the time this machine was awake (3.0.141: after a sleep the lock of a
  # step that was still going looked stale, and a waiting project could take it before its keeper had refreshed it)
  local a z=0
  [ -d "$LOCK" ] || return 1
  a="$(lock_age)"
  [ "$a" -gt $(( STALE_MIN * 60 )) ] || return 1
  if sched_installed; then asleep_since_v z "$(( $(now) - a ))" "$(now)"; fi
  [ $(( a - z )) -gt $(( STALE_MIN * 60 )) ]
}
# The heavy lock changes hands, is refreshed and is given back one at a time (3.0.141: a refresh or a release that came
# while a takeover moved the lock could refresh, or move aside, the next holder's). A gate left by a process that died
# in it is over after two minutes; nobody waits for it longer than 5 s
heavy_gate() {
  local i=0
  while ! mkdir_excl "$TAKEOVER" .claim; do
    [ "$(age "$TAKEOVER")" -gt 120 ] && rm -rf "$TAKEOVER"
    i=$(( i + 1 )); [ "$i" -lt 50 ] || return 1
    sleep 0.1
  done
}
heavy_gate_end() { rm -rf "$TAKEOVER"; }   # not rmdir: .claim is in it

take() {  # take <project> <task> <step> <prio> <max_min> <token>: 0 when we created the lock
  mkdir_excl "$LOCK" .claim || return 1   # .claim: only one of two racing takers has it (mkdir_excl, 3.0.103)
  # A failed write leaves the bare directory behind: it reads as "(lock without owner.txt)" and goes stale after
  # STALE_MIN. Removing it here could remove a lock somebody else created after a takeover moved ours away.
  printf 'project=%s task=%s step=%s since=%s token=%s prio=%s max=%s t=%s\n' \
    "$1" "$2" "$3" "$(iso)" "$6" "$4" "$5" "$(now)" > "$LOCK/.owner.$$" && mv "$LOCK/.owner.$$" "$OWNER"
}

takeover() {  # same arguments as take; only one process at a time may replace a stale lock (heavy.lock.takeover)
  TAKEN_FROM=""
  if ! mkdir_excl "$TAKEOVER" .claim; then
    [ "$(age "$TAKEOVER")" -gt 120 ] && rm -rf "$TAKEOVER"  # a taker that died inside the mutex
    return 1
  fi
  local rc=1 moved="$STATE/.stale.$$" seen
  if lock_stale; then
    TAKEN_FROM="$(lock_line)"
    # Move the stale lock aside (atomic rename), then make sure it is the one we judged stale: its holder may have
    # released it in between and someone else may have created a fresh one at the same path.
    if mv "$LOCK" "$moved" 2>/dev/null; then
      # Same owner line = same lock. A lock without owner.txt has no line to compare: then its own age decides.
      if [ -f "$moved/owner.txt" ]; then seen="$(head -n 1 "$moved/owner.txt")"
      elif [ "$(age "$moved")" -gt $(( STALE_MIN * 60 )) ]; then seen="(lock without owner.txt)"
      else seen="(fresh lock without owner.txt)"; fi
      if [ "$seen" = "$TAKEN_FROM" ]; then
        rm -rf "$moved"
        take "$@" && rc=0
      else
        mv "$moved" "$LOCK" 2>/dev/null || rm -rf "$moved"
        log_ev TAKEOVER-ABORT "moved=[$seen] expected=[$TAKEN_FROM]"
      fi
    fi
  fi
  rm -rf "$TAKEOVER"   # not rmdir: .claim is in it
  return $rc
}

# ---------------------------------------------------------------------------------------------------- queue

ticket_write() {  # ticket_write <project> <task> <step> <prio> <since> <state>
  mkdir -p "$QUEUE"
  printf 'project=%s task=%s step=%s prio=%s since=%s state=%s touched=%s\n' "$1" "$2" "$3" "$4" "$5" "$6" "$(now)" \
    > "$QUEUE/.$1.$$" && mv "$QUEUE/.$1.$$" "$QUEUE/$1"
}
ticket_park() {
  local l
  l="$(head -n 1 "$QUEUE/$1" 2>/dev/null)" || return 0
  [ -n "$l" ] || return 0
  ticket_write "$1" "$(field task "$l")" "$(field step "$l")" "$(field prio "$l")" "$(field since "$l")" parked
}

queue_rows() {  # eff since project active expired prio task step state touched — in queue order
  local n f
  n="$(now)"
  [ -d "$QUEUE" ] || return 0
  for f in "$QUEUE"/*; do [ -f "$f" ] && head -n 1 "$f"; done | awk -v now="$n" -v aging=$(( AGING_MIN * 60 )) \
      -v act="$ACTIVE_TTL_SEC" -v ttl=$(( PARK_TTL_MIN * 60 )) '
    { split("", v)
      for (i = 1; i <= NF; i++) { j = index($i, "="); if (j) v[substr($i, 1, j - 1)] = substr($i, j + 1) }
      eff = v["prio"] + 0; if (now - v["since"] >= aging) eff = 0
      a = (v["state"] == "waiting" && now - v["touched"] <= act) ? 1 : 0
      x = (now - v["touched"] > ttl) ? 1 : 0
      print eff, v["since"], v["project"], a, x, v["prio"], v["task"], v["step"], v["state"], v["touched"] }' \
    | sort -k1,1n -k2,2n -k3,3
}
head_ok() {  # no active ticket of another project is ahead of ours
  queue_rows | awk -v me="$1" '$5 == 1 { next } $3 == me { ok = 1; exit } $4 == 1 { exit } END { exit !ok }'
}
queue_pos() { queue_rows | awk -v me="$1" '$5 == 1 { next } { n++ } $3 == me { print n; exit }'; }
queue_ahead() { queue_rows | awk -v me="$1" '$5 == 1 { next } $3 == me { exit } $4 == 1 { print $3 " (" $7 " " $8 ")"; exit }'; }
queue_gc() {
  local eff since p a x prio task step state touched
  queue_rows | while read -r eff since p a x prio task step state touched; do
    [ "$x" = 1 ] || continue
    if mv "$QUEUE/$p" "$QUEUE/.gc.$p.$$" 2>/dev/null; then
      rm -f "$QUEUE/.gc.$p.$$"
      log_ev WAIT-ABANDONED "project=$p task=$task step=$step waited=$(( touched - since )) until=$touched"
    fi
  done
}

# ---------------------------------------------------------------------------------------------------- executors

busy_list() {  # executors working on a task (other than $1), as "name name"
  local f n s out=""
  n="$(now)"
  [ -d "$EXECS" ] || return 0
  # by the projects' names, not by what lies in the folder (3.0.141: half a write left by a crash counted as an executor
  # at work, for a day)
  for f in $(proj_names); do
    [ "$f" = "${1:-}" ] && continue
    [ "$(kv_get "$EXECS/$f" state 2> /dev/null)" = working ] || continue
    s="$(kv_get "$EXECS/$f" since)"; is_num "$s" || s=0
    [ $(( n - s )) -lt $(( WORKING_TTL_MIN * 60 )) ] || continue
    out="$out $f"
  done
  # a headless run launched but not yet at its task start counts too: two runs launched in one dispatch could
  # otherwise take more slots than there are (3.0.0; seen in the Claude drill: WAIT-SLOT after a run was started)
  for f in $(proj_names); do
    [ "$f" = "${1:-}" ] && continue
    case " $out " in *" $f "*) continue ;; esac
    run_active "$f" && out="$out $f"
  done
  echo "${out# }"
}
count_words() {
  # shellcheck disable=SC2086
  set -- $1
  echo $#
}
default_prio() {  # the prio of the task being worked on, else the project's
  local f="$EXECS/$1" p=""
  [ "$(kv_get "$f" state 2>/dev/null)" = working ] && p="$(kv_get "$f" prio)"
  is_num "$p" || p="$(proj_prio "$1")"
  echo "$p"
}
budget_mode() {
  local b=normal
  # there and unreadable or empty (a disk that was full): not "normal" (3.0.141: a "stop" was then no stop)
  if [ -e "$BUDGET" ]; then if [ -f "$BUDGET" ] && [ -r "$BUDGET" ] && [ -s "$BUDGET" ]; then b="$(head -n 1 "$BUDGET")"; else b=stop; fi; fi
  case "$b" in normal|tight|stop) ;; *) b=normal ;; esac
  echo "$b"
}
prompt_complete() { [ "$(awk '{ sub(/[ \t\r]+$/, "") } NF { l = $0 } END { print l }' "$1")" = "# end of prompt" ]; }   # (Windows line ends too)
prompt_prio() {  # 1 when the prompt header says "Priority: P1", else the project's prio
  if head -n 15 "$1" | grep -Eiq '^Priority: *P1([^0-9]|$)'; then echo 1; else proj_prio "$2"; fi
}

resident_overdue() {  # names of $1's residents past their until; logs RESIDENT-OVERDUE once each
  local f n out="" u
  n="$(now)"
  [ -d "$RESID" ] || return 0
  for f in "$RESID/$1"__*; do
    [ -f "$f" ] || continue
    [ "$(kv_get "$f" project)" = "$1" ] || continue   # web's, not web__api's (3.0.141)
    u="$(kv_get "$f" until)"; is_num "$u" || continue
    [ "$n" -gt "$u" ] || continue
    out="$out,$(kv_get "$f" what)"
    if [ "$(kv_get "$f" overdue_logged)" != 1 ]; then
      log_ev RESIDENT-OVERDUE "project=$1 what=$(kv_get "$f" what) over=$(( n - u ))"
      kv_set "$f" overdue_logged 1
    fi
  done
  echo "${out#,}"
}

owner_activity() {  # display only (K7 C): time since the last keyboard/mouse input (the platform module reads it)
  local s
  s="$(plat_idle_seconds 2>/dev/null)"
  if is_num "$s"; then echo "last input $(fmt_dur "$s") ago"; else echo "activity unknown"; fi
}
