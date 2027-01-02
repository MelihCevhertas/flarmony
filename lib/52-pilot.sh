# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). pilot.

# ---------------------------------------------------------------------------------------------------- autopilot (2.4.0)

# Flarmony measures (quota, usage, events), decides and acts on its own, and says so in events.log and the app:
#   pilot      new work slows down near Claude's limits (a 5-hour reserve for the owner; the weekly pace when on)
#   shares     a project over its weekly share of the limit starts only P1 work
#   model      "Model: sonnet" in a prompt's header runs that task with that model
#   night      "When: night" in a prompt's header waits for the night hours
#   overdue    a headless run older than RUN_MAX_MIN is stopped
#   gate       a finished task's test command runs before the next task starts
#   protected  a task that changed a protected file becomes a question for the owner
#   defaults   a low-risk question with a Default is answered with it after ASK_DEFAULT_HOURS
#   residents  something left running past its time is stopped with the command it was registered with
#   health     the outside things Flarmony depends on are checked every HEALTH_SEC
#   waiting    a BACKLOG item marked "(waits: …)" is no ready work; with nothing ready a reviewer run ends at once,
#              and once in FULL_REVIEW_HOURS it gets a full run anyway
# Every automatic decision can be switched off (policy.conf, or `flarmony pilot` for the pilot's own settings).

pilot_file() { printf '%s/pilot' "$STATE"; }
pilot_get() {  # pilot_get <key> <default>: a setting from `flarmony pilot`, else the default
  local v
  kv_get_v v "$STATE/pilot" "$1"   # pilot_file, no subshell (3.0.109)
  if [ -n "$v" ]; then printf '%s' "$v"; else printf '%s' "${2:-}"; fi
}

pilot_tool() {  # the AI tool whose limits the pilot watches: claude where a project works on Claude Code, else codex, else none
  # (3.0.144: on a machine with Codex alone it watched Claude's, which nobody used). No subshell a project: the brief asks
  local p a r l="" ps
  ps="$(proj_names)"
  for p in $ps; do
    [ "$p" = drill ] && [ "$ps" != drill ] && continue
    line1_v a "$STATE/mode/$p"; [ "$a" != off ] || continue   # one that is off uses no tool (3.0.146: its Claude hid Codex's limit)
    kv_get_v a "$STATE/projset/$p" agent; kv_get_v r "$STATE/projset/$p" reviewer
    if [ "$r" = codex ]; then kv_get_v r "$STATE/projset/$p" runner; [ "$r" = local ] && r=codex; fi   # reviewer_motor
    case "$a" in codex|agy) ;; *) echo claude; return 0 ;; esac
    [ "$r" = codex ] || { echo claude; return 0; }
    l=codex
  done
  if [ -z "$ps" ]; then
    case "$EXECUTOR_DEFAULT" in codex|agy) ;; *) echo claude; return 0 ;; esac
    if [ "$REVIEWER_DEFAULT" = codex ]; then l=codex; else l=claude; fi
  fi
  echo "${l:-none}"
}

pilot_eval() {  # "<normal|tight|stop> <slots> <reason>" from the limits of the tool it watches now
  local n res wk qf tool ef
  n="$(now)"; qf="$(quota_now)"; tool="$(pilot_tool)"
  if [ "$(pilot_get on "$PILOT")" != on ] || { [ "$tool" = claude ] && [ "$QUOTA" != on ]; } || { [ "$tool" = codex ] && [ "$CODEX_LIMIT_SEC" = 0 ]; }; then
    echo "normal $MAX_ACTIVE off"; return 0; fi
  ef="$STATE/quota.est"   # Claude's alone: the use of its sessions on this machine
  if [ "$tool" = codex ]; then qf="$(codex_seen)"; ef=""; fi
  if is_night "$n"; then res="$(pilot_get reserve_night "$PILOT_RESERVE_NIGHT")"; else res="$(pilot_get reserve "$PILOT_RESERVE")"; fi
  wk="$(pilot_get week "$PILOT_WEEK")"
  [ -f "$qf" ] || { echo "normal $MAX_ACTIVE no-data"; return 0; }
  [ -n "$ef" ] && [ -f "$ef" ] || ef=/dev/null
  awk -F'|' -v n="$n" -v res="$res" -v wk="$wk" -v tgt="$PILOT_WEEK_TARGET" -v max="$MAX_ACTIVE" '
    $1 == "Q" { ok = $2 } $1 == "W" && $2 == "five_hour" { f5 = $3; r5 = $4 } $1 == "W" && $2 == "seven_day" { f7 = $3; r7 = $4 }
    $1 == "E" && n - $5 < 1800 { E[$2] = $3; B[$2] = $4; est = 1 }
    END {
      mode = "normal"; s = max; why = "-"
      if (ok + 0 == 0 || n - ok > 1800) {
        # no fresh reading: brake on this Mac'"'"'s own estimate (quota.est) rather than not at all (2.6.0)
        if (!est) { print mode, s, "no-data"; exit }
        f5 = E["five_hour"] + 0; f7 = E["seven_day"] + 0; r5 = n + 1; r7 = (r7 + 0 > n) ? r7 : n + 1; mark = "-est"
        # 3.0.20: a window with no reading at all ("rolling") was estimated 20-44 points high on 27 Nov; on that
        # alone the pilot slows to one slot but never stops everything. From a reading ("since-reading") it may stop.
        # 3.0.21: carried on from a reading over an hour old, it drifts as well (+16 on 27 Nov): rough too
        if (B["five_hour"] == "rolling" || n - ok > 3600) rough5 = 1
        if (B["seven_day"] == "rolling" || n - ok > 3600) rough7 = 1
      }
      if (r5 + 0 <= n) f5 = 0
      if (r7 + 0 <= n) f7 = 0
      if (f5 >= 100 - res) { if (rough5) { s = 1; why = "reserve" } else { mode = "stop"; why = "reserve" } }
      else if (f5 >= 90 - res) { s = 1; why = "near-reserve" }
      if (wk == "on" && r7 + 0 > n) {
        ex = (1 - (r7 - n) / 604800) * tgt
        if (f7 >= 98) { if (rough7) { mode = "tight"; s = 1 } else mode = "stop"; why = "week-full" }
        else if (f7 > ex + 15) { if (mode != "stop") mode = "tight"; s = 1; if (why == "-" || why == "near-reserve") why = "week-ahead" }
        else if (f7 > ex + 5) { s = 1; if (why == "-") why = "week-ahead" }
        else if (f7 < ex - 15 && f5 < 50 && mode == "normal" && why == "-") { s = max + 1; why = "week-behind" }
      }
      if (mark != "" && why != "-") why = why mark
      print mode, s, why }' "$qf" "$ef" 2> /dev/null || echo "normal $MAX_ACTIVE no-data"   # not readable: as no reading (3.0.146: the whole dispatch ended there)
}
budget_rank() { case "$1" in stop) echo 2 ;; tight) echo 1 ;; *) echo 0 ;; esac; }
budget_now() {  # the owner's budget, or the pilot's when that is stricter
  local m p
  m="$(budget_mode)"
  # shellcheck disable=SC2046  # its words are the fields
  set -- $(pilot_eval) normal "$MAX_ACTIVE" -
  p="$1"
  if [ "$(budget_rank "$p")" -gt "$(budget_rank "$m")" ]; then echo "$p"; else echo "$m"; fi
}
# shellcheck disable=SC2046  # its words are the fields
slots_now() { set -- $(pilot_eval) normal "$MAX_ACTIVE" -; echo "$2"; }
pilot_tend() {  # log the pilot's decision when it changes (PILOT mode=… slots=… why=…)
  local cur last
  cur="$(pilot_eval)"
  last="$(head -n 1 "$STATE/pilot.last" 2>/dev/null)"
  [ "$cur" = "$last" ] && return 0
  echo "$cur" > "$STATE/pilot.last"
  # shellcheck disable=SC2086  # its words are the fields
  set -- $cur
  log_ev PILOT "mode=$1 slots=$2 why=$3"
}

share_over() {  # share_over <project>: its weekly share of the limit (estimated) has reached its target
  local t sf
  [ "$QUOTA" = on ] || return 1   # not measured any more: an old reading holds nothing (3.0.146)
  t="$(pilot_get "share.$1" "")"; is_num "$t" || return 1
  sf="$STATE/quota.shares"; [ -f "$sf" ] || return 1
  awk -F'|' -v p="$1" -v t="$t" '$1 == "P" && $2 == "seven_day" && $3 == p && $5 != "-" && $5 + 0 >= t + 0 { f = 1 } END { exit !f }' "$sf"
}

cmd_pilot() {  # pilot [status] | pilot on|off | pilot week on|off | pilot reserve N | pilot share <project> N|off
  local f
  f="$(pilot_file)"
  case "${1:-status}" in
    status)
      # shellcheck disable=SC2046  # its words are the fields
      set -- $(pilot_eval) normal "$MAX_ACTIVE" -
      echo "P|$1|$2|$3"
      echo "S|on|$(pilot_get on "$PILOT")"
      echo "S|week|$(pilot_get week "$PILOT_WEEK")"
      echo "S|reserve|$(pilot_get reserve "$PILOT_RESERVE")"
      echo "S|reserve_night|$(pilot_get reserve_night "$PILOT_RESERVE_NIGHT")"
      for p in $(proj_names); do
        echo "T|$p|$(pilot_get "share.$p" "-")"
      done
      return 0 ;;
  esac
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "the pilot is set on the Mac (not from a mounted view)"
  mkdir -p "$STATE"
  case "${1:-}" in
    on|off) kv_must "$f" on "$1"; log_ev PILOT-SET "on=$1"; echo "PILOT $1" ;;
    week) case "${2:-}" in on|off) kv_must "$f" week "$2"; log_ev PILOT-SET "week=$2"; echo "WEEK $2" ;; *) die "usage: flarmony pilot week on|off" ;; esac ;;
    reserve)
      { is_num "${2:-}" && [ "$2" -le 60 ]; } || die "usage: flarmony pilot reserve N (0-60, % of the 5-hour window)"
      kv_must "$f" reserve "$2"; log_ev PILOT-SET "reserve=$2"; echo "RESERVE $2" ;;
    share)
      need_proj "${2:-}"
      case "${3:-}" in
        off) kv_must "$f" "share.$2" ""; log_ev PILOT-SET "share.$2=off"; echo "SHARE $2 off" ;;
        *) { is_num "${3:-}" && [ "$3" -ge 1 ] && [ "$3" -le 100 ]; } || die "usage: flarmony pilot share <project> N|off (1-100, % of the weekly limit)"
           kv_must "$f" "share.$2" "$3"; log_ev PILOT-SET "share.$2=$3"; echo "SHARE $2 $3" ;;
      esac ;;
    *) die "usage: flarmony pilot [status] | on|off | week on|off | reserve N | share <project> N|off" ;;
  esac
}
