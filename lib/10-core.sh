# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). core.

# ---------------------------------------------------------------------------------------------------- helpers

die() { echo "flarmony: $*" >&2; exit 2; }
now() { if [ -n "${FLARMONY_NOW:-}" ]; then echo "$FLARMONY_NOW"; else date -u +%s; fi; }
iso() { date -u +%Y-%m-%dT%H:%M:%SZ; }
age() {  # seconds since $1 was modified; 0 when it vanished meanwhile (never "ancient": that would look stale)
  local m
  m="$(mtime "$1")"
  if is_num "$m"; then m=$(( $(now) - m )); [ "$m" -lt 0 ] && m=0; echo "$m"; else echo 0; fi   # clock set back: 0
}
new_token() { od -An -N6 -tx1 /dev/urandom | tr -d ' \n'; }
is_num() { case "${1:-}" in ''|*[!0-9]*) return 1 ;; esac; return 0; }
ask_tr() { case "$ASK_LANG" in [Tt]urkish|[Tt]ürkçe|[Tt]urkce|tr|TR) return 0 ;; *) return 1 ;; esac; }   # (3.0.69)
# shellcheck disable=SC2329  # called inside $( ) all over lib/
tl() {  # tl <Turkish> <English>: the text in the owner's language (ASK_LANG): Turkish, else English (3.0.69)
  if ask_tr; then printf '%s' "$1"; else printf '%s' "$2"; fi
}

clean() {  # a value safe for a space-separated key=value line
  local v
  v="$(printf '%s' "${1:-}" | tr -c 'A-Za-z0-9._:/@+-' '-')"
  [ -n "$v" ] || v=none
  printf '%s' "$v"
}

field() {  # field <key> <line>: the value of key=value in a line
  printf '%s\n' "$2" | awk -v k="$1" '{ for (i = 1; i <= NF; i++) if (index($i, k "=") == 1) { print substr($i, length(k) + 2); exit } }'
}

kv_get() { [ -f "$1" ] && sed -n "s/^$2=//p" "$1" | head -n 1; }
proc_age() {  # proc_age <pid>: seconds since that process started (ps etime: [[dd-]hh:]mm:ss), empty if unknown
  ps -o etime= -p "$1" 2> /dev/null | awk 'NF { s = $1; d = 0; if (i = index(s, "-")) { d = substr(s, 1, i - 1); s = substr(s, i + 1) }
    n = split(s, a, ":"); t = 0; for (j = 1; j <= n; j++) t = t * 60 + a[j]; print d * 86400 + t; exit }'
}
mkdir_excl() {  # mkdir_excl <folder> [<file>]: 0 when this process made <folder> and holds it alone. mkdir, then <file>
  # (pid when not given; it holds $$) made in it with O_EXCL: bash's noclobber, no other program. uutils' mkdir
  # before 0.11.0 (Ubuntu 26.04's) says "made" to both of two callers racing for one folder; only one of them makes
  # the file. The other leaves the folder alone: it is the first one's (3.0.103: on GitHub's Ubuntu 26.04 two takers
  # both took one stale heavy lock, two kv_set writers both wrote, an answer was lost)
  mkdir "$1" 2> /dev/null || return 1
  ( set -C; printf '%s\n' "$$" > "$1/${2:-pid}" ) 2> /dev/null
}
lock_reclaim() {  # lock_reclaim <lock folder>: remove it when its writer is gone: at once when its process id is not
  # running; with no process id, 10 s old; a minute old and its process younger than the lock (the id was reused); an
  # unknown process age, five minutes. One rule for kv_set and file_lock (3.0.47: file_lock kept a lock with no
  # id or a reused one for good, and every answer of that project failed with "try again")
  local lk="$1" w la pa=""
  [ -d "$lk" ] || return 0
  w="$(cat "$lk/pid" 2>/dev/null)"; la="$(age "$lk")"
  is_num "$w" && [ "${la:-0}" -gt 60 ] && pa="$(proc_age "$w")"
  if { is_num "$w" && ! kill -0 "$w" 2>/dev/null; } || { ! is_num "$w" && [ "${la:-0}" -gt 10 ]; } ||
     { [ -n "$pa" ] && [ "$pa" -lt "$la" ]; } || { is_num "$w" && [ -z "$pa" ] && [ "${la:-0}" -gt 300 ]; }; then
    [ "$(cat "$lk/pid" 2>/dev/null)" = "$w" ] && rm -rf "$lk" 2>/dev/null   # still that writer's lock
  fi
  return 0
}
kv_set() {  # kv_set <file> <key> <value>: one key=value per line, rewritten atomically, one writer at a time
  # (3.0.37: the dispatch's tick and a gate's end rewrote executors/<p> in the same second; the gate's pass was
  # lost and a false GATE-TIMEOUT followed). The lock is a folder beside the file (mkdir: atomic, bash 3.2, no flock
  # on macOS) with its writer's process id in it: a lock whose writer is gone is taken at once (3.0.38: by
  # age alone it could be taken from a live writer); one with no process id 10 s old is taken too. A lock over a
  # minute old whose process id is alive is taken only when that process is younger than the lock: the id was reused
  # by a new process, its writer is gone (3.0.43: by age alone a live writer's lock could still be taken). Else
  # a live writer's lock is not taken: after 20 s the write fails (rc 1, the file as it was) instead of racing it.
  local tmp="$1.tmp.$$" lk="$1.lock" i=0 got="" rc=1
  if [ ! -d "${1%/*}" ]; then case "$1" in */*)   # no folder for it: said too (3.0.50)
    printf '%s t=%s STATE-WRITE-FAILED file=%s key=%s held_by=- reason=no-folder\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$(date +%s)" "${1##*/}" "$2" >> "${LOG:-/dev/null}" 2>/dev/null
    return 1 ;; esac; fi
  while [ "$i" -lt "${FLARMONY_KV_TRIES:-400}" ]; do   # 400 x 0.05 s; fewer in tests
    if mkdir_excl "$lk"; then got=1; break; fi
    i=$((i + 1))
    [ $((i % 20)) = 1 ] && lock_reclaim "$lk"
    sleep 0.05
  done
  # a live writer still holds it after 20 s: no racing write, and the record says so (3.0.46: it gave up silently)
  if [ -z "$got" ]; then
    printf '%s t=%s STATE-WRITE-FAILED file=%s key=%s held_by=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$(date +%s)" "${1##*/}" "$2" "$(cat "$lk/pid" 2>/dev/null || echo -)" >> "${LOG:-/dev/null}" 2>/dev/null
    return 1
  fi
  if { [ -f "$1" ] && grep -v "^$2=" "$1"; printf '%s=%s\n' "$2" "$3"; } > "$tmp" && mv "$tmp" "$1"; then rc=0
  else   # disk full or no permission: the old file stays as it was, and the record says so (3.0.48)
    rm -f "$tmp"
    printf '%s t=%s STATE-WRITE-FAILED file=%s key=%s held_by=-\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$(date +%s)" "${1##*/}" "$2" >> "${LOG:-/dev/null}" 2>/dev/null
  fi
  [ -n "$got" ] && rm -rf "$lk" 2>/dev/null
  return "$rc"
}

parse_dur() {  # N (minutes), Ns, Nm, Nh -> seconds
  local v="${1:-}" n mult=60
  case "$v" in
    *s) n="${v%s}"; mult=1 ;;
    *m) n="${v%m}" ;;
    *h) n="${v%h}"; mult=3600 ;;
    *) n="$v" ;;
  esac
  is_num "$n" || die "bad duration '$v' (use N minutes, Ns, Nm or Nh)"
  echo $(( n * mult ))
}

fmt_dur() {
  local s="${1:-0}"
  [ "$s" -lt 0 ] && s=0
  if [ "$s" -lt 60 ]; then echo "${s}s"
  elif [ "$s" -lt 3600 ]; then echo "$(( s / 60 ))m"
  else printf '%dh%02dm\n' $(( s / 3600 )) $(( s % 3600 / 60 )); fi
}

fmt_local() {  # epoch -> "dd.mm HH:MM" in local time (fixed offset; no BSD/GNU date differences)
  is_num "${1:-}" || { printf '?'; return 0; }
  local e=$(( $1 + TZ_OFFSET_SEC )) z era doe yoe doy mp d m
  z=$(( e / 86400 + 719468 )); era=$(( z / 146097 )); doe=$(( z - era * 146097 ))
  yoe=$(( (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365 ))
  doy=$(( doe - (365 * yoe + yoe / 4 - yoe / 100) )); mp=$(( (5 * doy + 2) / 153 ))
  d=$(( doy - (153 * mp + 2) / 5 + 1 )); m=$(( mp < 10 ? mp + 3 : mp - 9 ))
  printf '%02d.%02d %02d:%02d' "$d" "$m" $(( e % 86400 / 3600 )) $(( e % 3600 / 60 ))
}

is_night() {
  local h=$(( ($1 + TZ_OFFSET_SEC) % 86400 / 3600 ))
  if [ "$NIGHT_FROM" -le "$NIGHT_TO" ]; then [ "$h" -ge "$NIGHT_FROM" ] && [ "$h" -lt "$NIGHT_TO" ]
  else [ "$h" -ge "$NIGHT_FROM" ] || [ "$h" -lt "$NIGHT_TO" ]; fi
}

week_start() {  # epoch of the local Monday 00:00 of the week holding $1
  local e=$(( $1 + TZ_OFFSET_SEC )) d
  d=$(( e / 86400 ))
  echo $(( (d - (d + 3) % 7) * 86400 - TZ_OFFSET_SEC ))
}

file_lock() {  # file_lock <file>: one writer at a time for a read-modify-write of <file> (a folder <file>.lock with its
  # writer's pid; a gone writer's is taken as kv_set takes it, lock_reclaim). Fails after 20 s (3.0.46: two
  # answers at once, one was lost)
  local lk="$1.lock" i=0
  while [ "$i" -lt "${FLARMONY_KV_TRIES:-400}" ]; do
    if mkdir_excl "$lk"; then return 0; fi
    i=$((i + 1))
    [ $((i % 20)) = 1 ] && lock_reclaim "$lk"
    sleep 0.05
  done
  return 1
}
file_unlock() { rm -rf "$1.lock" 2>/dev/null; }

log_ev() {  # log_ev EVENT key=value ...
  mkdir -p "$STATE" 2>/dev/null
  local ev="$1"; shift
  printf '%s t=%s %s %s\n' "$(iso)" "$(now)" "$ev" "$*" >> "$LOG"
}
