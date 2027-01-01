# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). codex's limits.

# ---- Codex's limits are the owner's (3.0.142; the owner 31 Dec 2026: "Claude does the work and Codex gets locked: that
# must not be"). A day of whole-code readings had used up the 5-hour limit five times and 86% of the week, and since
# December 2026 ChatGPT draws on the same allowance: the owner could use neither. What Flarmony starts on Codex by itself
# (an appraisal, a task's audit) now asks Codex first how much is left, and starts only with room to spare:
#   CODEX_READ_FREE_5H, CODEX_READ_FREE_WEEK   what must be free, in percent, before Codex reads a whole project or code
#   CODEX_AUDIT_FREE                           … before it rates one task, of both limits
# 0 asks nothing. A project whose executor or reviewer is Codex is the owner's own choice: its runs do not wait here.
codex_limit_file() { printf '%s/codex.limit' "$STATE"; }

codex_limit_ask() {  # codex_limit_ask <file>: Codex's own word on its limits into <file> (`codex app-server`, its documented
  # interface: account/rateLimits/read; no model is called, nothing is used up). Its input stays open until it answered; one
  # that does not end is stopped. Both watchers end when the caller removes <file>
  local cb o="$1" pid
  cb="$(codex_bin)" && : > "$o" || return 1
  # shellcheck disable=SC2094  # the one that asks looks for the answer the other end writes
  { printf '%s\n' '{"method":"initialize","id":1,"params":{"clientInfo":{"name":"flarmony","title":"Flarmony","version":"'"$VERSION"'"}}}' \
      '{"method":"initialized"}' '{"method":"account/rateLimits/read","id":2}'
    k=0; while [ "$k" -lt "${FLARMONY_CODEX_LIMIT_TRIES:-20}" ] && [ -f "$o" ] && ! grep -q '"id":2[,}]' "$o" 2> /dev/null; do sleep 1; k=$((k + 1)); done
  } 2> /dev/null | "$cb" app-server > "$o" 2> /dev/null &
  pid=$!
  ( k=0; while [ "$k" -lt $(( ${FLARMONY_CODEX_LIMIT_TRIES:-20} + 5 )) ] && [ -f "$o" ]; do sleep 1; k=$((k + 1)); done
    [ ! -f "$o" ] || kill "$pid" ) > /dev/null 2>&1 < /dev/null &
  wait "$pid" 2> /dev/null
  grep -q '"id":2[,}]' "$o"
}

codex_limit_parse() {  # codex_limit_parse <file>: "<5 hours, % used> <its reset> <week, % used> <its reset>", "-" for a limit
  # this plan does not have (or a reset it does not say); fails when there is no such answer. A window is the week's by its
  # length, not by its place: a plan with the week alone names it first
  awk '
    function part(s, k,   i, t) { i = index(s, "\"" k "\":{"); if (!i) return ""; t = substr(s, i); return substr(t, 1, index(t, "}")) }
    function num(t, k,   i, v) { i = index(t, "\"" k "\":"); if (!i) return "-"; v = substr(t, i + length(k) + 3); sub(/^[ \t]+/, "", v)
      return (v ~ /^[0-9]/) ? int(v + 0.5) : "-" }
    /"id":2[,}]/ { i = index($0, "\"rateLimits\":{"); if (!i) next
      s = substr($0, i); i = index(s, "\"rateLimitsByLimitId\""); if (i) s = substr(s, 1, i)
      h = hr = w = wr = "-"
      for (n = 1; n <= 2; n++) { t = part(s, n == 1 ? "primary" : "secondary"); if (t == "" || num(t, "usedPercent") == "-") continue
        d = num(t, "windowDurationMins"); if (d == "-") d = (n == 1) ? 300 : 10080
        if (d >= 1440) { w = num(t, "usedPercent"); wr = num(t, "resetsAt") } else { h = num(t, "usedPercent"); hr = num(t, "resetsAt") } }
      if (h == "-" && w == "-") next
      print h, hr, w, wr; ok = 1; exit }
    END { exit (ok ? 0 : 1) }' "$1" 2> /dev/null
}

codex_limit() {  # codex_limit <seconds a reading may be old>: sets CL_H CL_HE CL_W CL_WE (as codex_limit_parse prints them); 1
  # when Codex did not say (that is kept for half an hour). A reading ends with the window it speaks of
  local f o l n at old; f="$(codex_limit_file)"; n="$(now)"
  at="$(kv_get "$f" at 2> /dev/null)"
  if is_num "$at" && [ "$at" -le "$n" ]; then
    CL_H="$(kv_get "$f" five)"; CL_HE="$(kv_get "$f" five_ends)"; CL_W="$(kv_get "$f" week)"; CL_WE="$(kv_get "$f" week_ends)"
    [ -n "$CL_H" ] || [ $(( n - at )) -ge 1800 ] || return 1
    old=0; [ -n "$CL_H" ] && [ $(( n - at )) -lt "$1" ] || old=1
    for l in "$CL_HE" "$CL_WE"; do is_num "$l" && [ "$l" -le "$n" ] && old=1; done
    [ "$old" = 1 ] || return 0
  fi
  o="$(mktemp "${TMPDIR:-/tmp}/flarmony-codex-limit.XXXXXX")" || return 1
  l=""; codex_limit_ask "$o" && l="$(codex_limit_parse "$o")"
  rm -f "$o"
  read -r CL_H CL_HE CL_W CL_WE <<EOF_CL
$l
EOF_CL
  kv_set "$f" at "$n" five "$CL_H" five_ends "$CL_HE" week "$CL_W" week_ends "$CL_WE" || :
  codex_seen_put "$n"
  [ -n "$CL_H" ]
}

codex_room() {  # codex_room <free % of the 5 hours> <free % of the week>: 0 when Codex has that much left; 1 when not (CR_UNTIL:
  # when the limit in the way opens; CR_WHY: the fields of the log line); 2 when it did not say. "No room" stands for half an
  # hour (the owner may get a reset); "room" is asked anew each time
  local n u=0; n="$(now)"; CR_UNTIL=""; CR_WHY=""
  [ "$1" -gt 0 ] || [ "$2" -gt 0 ] || return 0
  codex_limit 1800 || return 2
  if codex_room_in "$1" "$2"; then
    codex_limit 60 || return 2
    codex_room_in "$1" "$2" && return 0
  fi
  is_num "$CL_H" && [ $(( 100 - CL_H )) -lt "$1" ] && is_num "$CL_HE" && u="$CL_HE"
  is_num "$CL_W" && [ $(( 100 - CL_W )) -lt "$2" ] && is_num "$CL_WE" && [ "$CL_WE" -gt "$u" ] && u="$CL_WE"
  [ "$u" -gt "$n" ] || u=$(( n + 1800 ))
  CR_UNTIL="$u"; CR_WHY="five=$CL_H week=$CL_W until=$u"
  return 1
}
codex_room_in() {  # codex_room_in <free 5 hours> <free week>: does the last reading leave that much
  is_num "$CL_H" && [ $(( 100 - CL_H )) -lt "$1" ] && return 1
  is_num "$CL_W" && [ $(( 100 - CL_W )) -lt "$2" ] && return 1
  return 0
}

codex_room_said() {  # codex_room_said <file>: 0 when this wait (CR_UNTIL) was said already; else it is kept there and 1. The reset
  # Codex names moves by seconds from one answer to the next: the same wait
  local o; o="$(kv_get "$1" until 2> /dev/null)"
  is_num "$o" && [ $(( CR_UNTIL - o )) -lt 3600 ] && [ $(( o - CR_UNTIL )) -lt 3600 ] && [ "$o" -gt "$(now)" ] && return 0
  printf 'until=%s\nfive=%s\nweek=%s\n' "$CR_UNTIL" "${CL_H:--}" "${CL_W:--}" > "$1"
  return 1
}

codex_room_text() {  # codex_room_text <file codex_room_said keeps>: what a request waits for, for a person; nothing when it does not
  local u h w; u="$(kv_get "$1" until 2> /dev/null)"
  is_num "$u" && [ "$u" -gt "$(now)" ] || return 0
  h="$(kv_get "$1" five)"; w="$(kv_get "$1" week)"
  if is_num "$h" || is_num "$w"; then echo "for room in Codex's limits: $h% of the 5 hours and $w% of the week are used; the limit in the way opens $(fmt_local "$u") $TZ_LABEL"
  else echo "Codex does not say what is left of its limits: one whole reading in 5 hours, the next after $(fmt_local "$u") $TZ_LABEL"; fi
}

codex_read_room() {  # may Codex read a whole project or code now? When it does not say what is left: one such reading in 5
  # hours, which alone never fills a limit
  local at rc=0
  codex_room "$CODEX_READ_FREE_5H" "$CODEX_READ_FREE_WEEK" || rc=$?
  [ "$rc" = 2 ] || return "$rc"
  at="$(mtime "$(appraise_dir)/.read_at" 2> /dev/null)"
  is_num "$at" && [ $(( $(now) - at )) -lt 18000 ] || return 0
  CL_H="-"; CL_W="-"; CR_UNTIL=$(( at + 18000 )); CR_WHY="five=- week=- until=$CR_UNTIL"
  return 1
}
codex_audit_room() { local rc=0; codex_room "$CODEX_AUDIT_FREE" "$CODEX_AUDIT_FREE" || rc=$?; [ "$rc" != 1 ]; }   # not said: as before, its limit message holds it
# What Codex said last, for the app and the pilot (3.0.144: on a Mac with Codex alone the limit card spoke of Claude, and the
# pilot kept a share of a limit nobody used there). In quota.now's own form: Q|read|tried|error|plan, W|window|% used|reset
codex_seen() { printf '%s/quota.codex' "$STATE"; }
codex_seen_put() {  # codex_seen_put <now>: after a reading (CL_H …); when Codex did not say, the numbers before stay
  local f ok; f="$(codex_seen)"
  if [ -n "$CL_H" ]; then
    { printf 'Q|%s|%s|-|-\n' "$1" "$1"; codex_seen_w five_hour "$CL_H" "$CL_HE" $(( $1 + 18000 )); codex_seen_w seven_day "$CL_W" "$CL_WE" $(( $1 + 604800 )); } > "$f.tmp.$$"
  else
    ok="$(sed -n 's/^Q|\([0-9]*\)|.*/\1/p' "$f" 2> /dev/null | head -n 1)"
    { printf 'Q|%s|%s|no-answer|-\n' "${ok:-0}" "$1"; grep '^W|' "$f" 2> /dev/null; } > "$f.tmp.$$"
  fi
  mv "$f.tmp.$$" "$f" 2> /dev/null || rm -f "$f.tmp.$$"
}
codex_seen_w() { is_num "$2" || return 0; printf 'W|%s|%s|%s\n' "$1" "$2" "$(if is_num "$3"; then echo "$3"; else echo "$4"; fi)"; }
codex_here() {  # codex_here: main (a project works on Codex, or a new one would), side (it audits or gives a second opinion), or no
  if motor_in_use codex; then echo main; elif motor_side_use codex > /dev/null; then echo side; else echo no; fi
}
codex_limit_tend() {  # codex_limit_tend [--force]: the dispatch, and the app's "read now": Codex asked what is left (it uses nothing up)
  local at n
  [ "$CODEX_LIMIT_SEC" -gt 0 ] && [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || return 0
  n="$(now)"; at="$(kv_get "$(codex_limit_file)" at 2> /dev/null)"; is_num "$at" && [ "$at" -le "$n" ] || at=0
  if [ "${1:-}" = --force ]; then [ $(( n - at )) -ge 30 ] || return 0
  else [ $(( n - at )) -ge "$CODEX_LIMIT_SEC" ] || return 0; fi
  [ "$(codex_here)" != no ] && codex_bin > /dev/null 2>&1 || return 0
  if [ "${1:-}" = --force ]; then rm -f "$(codex_limit_file)" 2> /dev/null; codex_limit 0 || true; else codex_limit "$CODEX_LIMIT_SEC" || true; fi
}
codex_limit_used() { rm -f "$(codex_limit_file)" 2> /dev/null; :; }   # Codex just worked for Flarmony: the last reading is old
