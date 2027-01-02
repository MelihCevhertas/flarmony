# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). usage.

# ---------------------------------------------------------------------------------------------------- token usage

# Claude Code keeps every session as JSONL under ~/.claude/projects/<working dir, non-alphanumerics as ->/. Each
# model response carries its token counts; usage sums them per project and local day. The format is internal to
# Claude Code and may change: then the numbers are missing, nothing else is affected.
# Since 2.2.0 each cache also keeps "H <10-minute bucket> <µ$>": the response's price at the API list price of its
# model (input, cache writes, cache reads and output weighted as Anthropic bills them). `quota` uses it to split
# Claude's 5-hour and weekly limits between the projects; only the ratios between models matter there.
USAGE_FORMAT=2

claude_dir() { printf '%s' "${FLARMONY_CLAUDE_DIR:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}}"; }
transcripts_dir() { printf '%s/projects/%s' "$(claude_dir)" "$(printf '%s' "$(proj_path "$1")" | sed 's/[^A-Za-z0-9]/-/g')"; }

fmt_day() {  # epoch -> local YYYY-MM-DD
  local e=$(( $1 + TZ_OFFSET_SEC )) z era doe yoe doy mp d m y
  z=$(( e / 86400 + 719468 )); era=$(( z / 146097 )); doe=$(( z - era * 146097 ))
  yoe=$(( (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365 ))
  doy=$(( doe - (365 * yoe + yoe / 4 - yoe / 100) )); mp=$(( (5 * doy + 2) / 153 ))
  d=$(( doy - (153 * mp + 2) / 5 + 1 )); m=$(( mp < 10 ? mp + 3 : mp - 9 ))
  y=$(( yoe + era * 400 )); [ "$m" -le 2 ] && y=$(( y + 1 ))
  printf '%04d-%02d-%02d' "$y" "$m" "$d"
}

usage_scan() {  # usage_scan <jsonl> <cache> [from to]: add the file's new complete lines to its cache (only the answers
  # between two epochs, for a project's totals: a cache of its own then, never the shared one)
  local file="$1" cache="$2" size off=0 lastb partial=0 pl=""
  size="$(fsize "$file")"; is_num "$size" || return 0
  if [ -f "$cache" ]; then off="$(sed -n 's/^off=//p' "$cache" | head -n 1)"; is_num "$off" || off=0; fi
  if [ "$off" -gt "$size" ]; then off=0; rm -f "$cache"; fi
  [ "$off" = "$size" ] && { touch "$cache"; return 0; }
  # one reader at a time, from its offset to its new numbers (3.0.146: the app and the dispatch counted the same lines twice)
  mkdir_excl "$cache.lk" 2> /dev/null || { lock_reclaim "$cache.lk"; mkdir_excl "$cache.lk" 2> /dev/null; } || return 0
  echo "$$" > "$cache.lk/pid"
  if [ -f "$cache" ]; then off="$(sed -n 's/^off=//p' "$cache" | head -n 1)"; is_num "$off" || off=0; pl="$(sed -n 's/^L //p' "$cache" | tail -n 1)"; fi
  [ "$off" -lt "$size" ] || { rm -rf "$cache.lk"; return 0; }
  lastb="$(tail -c +"$size" "$file" 2>/dev/null | head -c 1 | od -An -tx1 | tr -d ' \n')"
  [ "$lastb" = 0a ] || partial=1
  tail -c +$(( off + 1 )) "$file" 2>/dev/null | head -c $(( size - off )) | LC_ALL=C awk -v tzo="$TZ_OFFSET_SEC" -v partial="$partial" -v lo="${3:-0}" -v hi="${4:-0}" -v pl="$pl" '
    function dfc(y, m, d,   era, yoe, doy) {
      y -= (m <= 2); era = int(y / 400); yoe = y - era * 400
      doy = int((153 * (m + (m > 2 ? -3 : 9)) + 2) / 5) + d - 1
      return era * 146097 + yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy - 719468 }
    function cfd(z,   era, doe, yoe, y, doy, mp, d, m) {
      z += 719468; era = int(z / 146097); doe = z - era * 146097
      yoe = int((doe - int(doe / 1460) + int(doe / 36524) - int(doe / 146096)) / 365)
      y = yoe + era * 400; doy = doe - (365 * yoe + int(yoe / 4) - int(yoe / 100)); mp = int((5 * doy + 2) / 153)
      d = doy - int((153 * mp + 2) / 5) + 1; m = mp + (mp < 10 ? 3 : -9); y += (m <= 2)
      return sprintf("%04d-%02d-%02d", y, m, d) }
    function num(s, key,   i) {
      i = index(s, "\"" key "\":"); if (!i) return 0
      s = substr(s, i + length(key) + 3); if (!match(s, /^[0-9]+/)) return 0
      return substr(s, 1, RLENGTH) + 0 }
    function rate(m) {  # list price in $ per million tokens = µ$ per token (Nov 2026): input, 5-min and 1-hour cache write, cache read, output
      if (m ~ /haiku/) { RI = 0.10; RW = 0.125; RH = 0.20; RR = 0.01; RO = 0.50; return }
      if (m ~ /sonnet/) { RI = 2; RW = 2.5; RH = 4; RR = 0.10; RO = 10; return }
      if (m ~ /fable|mythos/) { RI = 10; RW = 12.5; RH = 20; RR = 0.25; RO = 50; return }
      RI = 4; RW = 5; RH = 8; RR = 0.20; RO = 20 }
    function proc(line,   s, id, ts, e, day, a, b, c, o, h, m) {
      cons += length(line) + 1
      if (index(line, "\"role\":\"assistant\"") == 0) return
      if (!match(line, /[^\\]"usage":\{"/)) return
      s = substr(line, RSTART + 1)
      a = num(s, "input_tokens"); b = num(s, "cache_creation_input_tokens"); c = num(s, "cache_read_input_tokens"); o = num(s, "output_tokens")
      h = num(s, "ephemeral_1h_input_tokens"); if (h > b) h = b
      m = ""; if (match(line, /"model":"[^"]*"/)) m = substr(line, RSTART + 9, RLENGTH - 10)
      if (match(line, /"timestamp":"[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]/) == 0) return
      ts = substr(line, RSTART + 13, 19)
      e = dfc(substr(ts, 1, 4) + 0, substr(ts, 6, 2) + 0, substr(ts, 9, 2) + 0) * 86400 + substr(ts, 12, 2) * 3600 + substr(ts, 15, 2) * 60 + substr(ts, 18, 2)
      if (hi > 0 && (e < lo || e > hi)) return
      day = cfd(int((e + tzo) / 86400))
      if (match(line, /"id":"msg_[A-Za-z0-9_]+"/)) id = substr(line, RSTART + 6, RLENGTH - 7); else id = "line" NR
      if (!(id in dd)) ord[++nid] = id
      dd[id] = day; di[id] = a; dw[id] = b; dr[id] = c; dout[id] = o
      rate(m); dc[id] = a * RI + (b - h) * RW + h * RH + c * RR + o * RO; dh[id] = int(e / 600)
      if (index(line, "\"isSidechain\":true") == 0 && e >= xe) { xe = e; xc = a + b + c } }
    NR > 1 { proc(prev) }
    { prev = $0 }
    END {
      if (NR > 0 && partial != 1) proc(prev)
      printf "C %.0f\n", cons
      # the last answer of the last read goes on here: its numbers then are replaced, not added (3.0.146)
      if (split(pl, Z, " ") == 8 && (Z[1] in dd)) { printf "D %s -%s -%s -%s -%s -1\n", Z[2], Z[3], Z[4], Z[5], Z[6]; printf "H %s -%s\n", Z[7], Z[8] }
      if (nid > 0) { id = ord[nid]; printf "L %s %s %.0f %.0f %.0f %.0f %s %.0f\n", id, dd[id], di[id], dw[id], dr[id], dout[id], dh[id], dc[id] }
      for (k = 1; k <= nid; k++) { id = ord[k]; d = dd[id]; I[d] += di[id]; W[d] += dw[id]; R[d] += dr[id]; O[d] += dout[id]; N[d]++; H[dh[id]] += dc[id] }
      for (d in I) printf "D %s %.0f %.0f %.0f %.0f %d\n", d, I[d], W[d], R[d], O[d], N[d]
      for (d in H) printf "H %s %.0f\n", d, H[d]
      if (xe > 0) printf "X %.0f %.0f\n", xc, xe }' > "$cache.new.$$"
  { [ -f "$cache" ] && cat "$cache"; cat "$cache.new.$$"; } | awk -v base="$off" '
    /^off=/ { next }
    $1 == "C" { cons = $2; next }
    $1 == "D" { k = $2; I[k] += $3; W[k] += $4; R[k] += $5; O[k] += $6; N[k] += $7; next }
    $1 == "H" { H[$2] += $3; next }
    $1 == "X" { x = $0; next }
    $1 == "L" { l = $0; next }
    END { printf "off=%.0f\n", base + cons
          for (k in I) printf "D %s %.0f %.0f %.0f %.0f %d\n", k, I[k], W[k], R[k], O[k], N[k]
          for (k in H) printf "H %s %.0f\n", k, H[k]
          if (l != "") print l
          if (x != "") print x }' > "$cache.tmp.$$" && mv "$cache.tmp.$$" "$cache"
  # more came while it was read: older than the file again, so the next look reads the rest (3.0.146)
  [ "$(fsize "$file")" = "$size" ] || touch -t 200001010000 "$cache" 2> /dev/null
  rm -f "$cache.new.$$"; rm -rf "$cache.lk"
}

usage_format() {  # the caches of an older format are dropped once: the next scan reads those sessions from the start
  mkdir -p "$STATE/usage" || return 1
  [ "$(head -n 1 "$STATE/usage/.format" 2>/dev/null)" = "$USAGE_FORMAT" ] && return 0
  find "$STATE/usage" -maxdepth 1 -type f ! -name '.*' -exec rm -f {} + 2>/dev/null
  { echo "$USAGE_FORMAT" > "$STATE/usage/.format"; } 2> /dev/null
}

usage_records() {  # usage_records <days>: U|project|day|input|cache write|cache read|output|responses and C|project|context|epoch
  local days="$1" p d f key cache from list base
  from="$(fmt_day $(( $(now) - (days - 1) * 86400 )))"
  base="$(claude_dir)/projects/"
  usage_format || return 1   # no figures, said (3.0.146: the app showed zeros)
  for p in $(proj_names); do
    d="$(transcripts_dir "$p")"
    [ -d "$d" ] || continue
    list="$STATE/usage/.list.$$"
    : > "$list"
    find "$d" -type f -name '*.jsonl' -mtime -$(( days + 1 )) 2>/dev/null | while IFS= read -r f; do
      key="${f#"$base"}"; key="${key//\//_}"; key="${key// /_}"
      cache="$STATE/usage/$key"
      [ -f "$cache" ] && [ "$cache" -nt "$f" ] || usage_scan "$f" "$cache"
      [ -f "$cache" ] && echo "$key" >> "$list"
    done
    if [ -s "$list" ]; then
      # shellcheck disable=SC2046  # cache names have no spaces
      (cd "$STATE/usage" && awk -v from="$from" -v p="$p" '
        FNR == 1 { side = (index(FILENAME, "_subagents_") > 0) }
        $1 == "D" && $2 >= from { I[$2] += $3; W[$2] += $4; R[$2] += $5; O[$2] += $6; N[$2] += $7 }
        $1 == "X" && !side && $3 > xe { xe = $3; xc = $2 }
        END { for (k in I) printf "U|%s|%s|%.0f|%.0f|%.0f|%.0f|%d\n", p, k, I[k], W[k], R[k], O[k], N[k]
              if (xe > 0) printf "C|%s|%.0f|%.0f\n", p, xc, xe }' $(cat "$list")) | sort
    fi
    rm -f "$list"
  done
  find "$STATE/usage" -type f ! -name '.*' -mtime +40 -exec rm -f {} + 2>/dev/null
  return 0
}

fmt_tok() { awk -v n="${1:-0}" 'BEGIN { if (n >= 999500000) printf "%.1fB", n / 1e9; else if (n >= 999500) printf "%.1fM", n / 1e6; else if (n >= 9950) printf "%.0fk", n / 1e3; else if (n >= 1000) printf "%.1fk", n / 1e3; else printf "%d", n }'; }

cmd_usage() {  # usage [--days N] [--records]: tokens of each project's Claude Code sessions per local day
  local days="$USAGE_DAYS" rec=0 out p today n tot o
  while [ $# -gt 0 ]; do
    case "$1" in
      --days) is_num "${2:-}" && [ "$2" -ge 1 ] || die "bad --days"; days="$((10#$2))"; shift 2 ;;
      --records) rec=1; shift ;;
      *) die "usage: flarmony usage [--days N] [--records]" ;;
    esac
  done
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || { echo "usage is read on the Mac (Claude Code's session files are not in the mounted view)"; return 0; }
  out="$(usage_records "$days")" || die "cannot write $STATE/usage"
  if [ "$rec" = 1 ]; then [ -n "$out" ] && printf '%s\n' "$out"; return 0; fi
  n="$(now)"; today="$(fmt_day "$n")"
  echo "TOKENS — Claude Code sessions in each project folder (input + cache write + cache read + output), $TZ_LABEL days"
  for p in $(proj_names); do
    tot="$(printf '%s\n' "$out" | awk -F'|' -v p="$p" '$1 == "U" && $2 == p { s += $4 + $5 + $6 + $7 } END { printf "%.0f", s }')"
    o="$(printf '%s\n' "$out" | awk -F'|' -v p="$p" -v d="$today" '$1 == "U" && $2 == p && $3 == d { printf "%.0f %.0f %.0f %.0f", $4 + $5 + $6 + $7, $4 + $5, $6, $7 }')"
    # shellcheck disable=SC2086  # o holds space-separated numbers
    set -- $o
    printf '  %-10s today %s (new input %s · cache read %s · output %s) · %s-day total %s' "$p" "$(fmt_tok "${1:-0}")" \
      "$(fmt_tok "${2:-0}")" "$(fmt_tok "${3:-0}")" "$(fmt_tok "${4:-0}")" "$days" "$(fmt_tok "$tot")"
    o="$(printf '%s\n' "$out" | awk -F'|' -v p="$p" '$1 == "C" && $2 == p { print $3, $4 }')"
    # shellcheck disable=SC2086  # o holds space-separated numbers
    if [ -n "$o" ]; then set -- $o; printf ' · last session: context %s, %s ago' "$(fmt_tok "$1")" "$(fmt_dur $(( n - $2 )))"; fi
    echo
  done
}

usage_buckets() {  # usage_buckets <from epoch>: H|project|bucket|µ$ of every Claude Code session on this Mac since then
  # (10-minute buckets, list price); sessions in a folder that is no registered project count as "_mac"
  local from="$1" base f key dir cache list map days p
  base="$(claude_dir)/projects"
  [ -d "$base" ] || return 0
  usage_format || return 0
  days=$(( ($(now) - from) / 86400 + 2 ))
  list="$STATE/usage/.blist.$$"; map="$STATE/usage/.bmap.$$"
  for p in $(proj_names); do printf '%s|%s\n' "$(basename "$(transcripts_dir "$p")")" "$p"; done > "$map"
  : > "$list"
  find "$base" -type f -name '*.jsonl' -mtime -"$days" 2>/dev/null | while IFS= read -r f; do
    key="${f#"$base/"}"; dir="${key%%/*}"; key="${key//\//_}"; key="${key// /_}"
    cache="$STATE/usage/$key"
    [ -f "$cache" ] && [ "$cache" -nt "$f" ] || usage_scan "$f" "$cache"
    [ -f "$cache" ] && printf '%s|%s\n' "$dir" "$key" >> "$list"
  done
  (cd "$STATE/usage" && awk -F'|' -v from="$from" -v mapf="$map" '
    FILENAME == mapf { M[$1] = $2; next }
    {
      p = ($1 in M) ? M[$1] : "_mac"; f = $2
      while ((getline line < f) > 0)
        if (substr(line, 1, 2) == "H ") { split(line, a, " "); if (a[2] * 600 + 600 > from) S[p "|" a[2]] += a[3] }
      close(f)
    }
    END { for (k in S) printf "H|%s|%.0f\n", k, S[k] }' "$map" "$list")
  rm -f "$list" "$map"
  return 0
}
