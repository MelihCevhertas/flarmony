# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). totals.

# ---- a project's totals (3.0.135, the owner 30 Dec 2026: "how much time was spent on the projects in all; not the time
# gone by since they were added, the time Flarmony worked on this project; and the tokens spent for it in all"; "nothing
# worked out backwards, from now on is enough"). Each piece of work adds one line to <state>/totals/<project>.log when it
# ends:
#   <end>|task, review or test|<seconds>|<new input>|<cache write>|<cache read>|<output>
# (seconds: without the time this machine slept meanwhile; "-" for the input: its tokens could not be read), after a first
# line "since|<epoch>", when the count began. It is a record of its own because the others do not last: events.log keeps
# 30 days, the usage caches 40, Claude Code's session files about 30. <state>/totals/<project> is the log added up, the
# line the brief reads: since|task s|review s|test s|new input|cache write|cache read|output|works whose tokens are unread
# Counted: every background run, every reviewer turn, the test gate (time), a task done in a Terminal session. Not
# counted: an auditor's or a second opinion's short look (they leave no session behind).
total_start() {  # total_start <project>: its count begins now (once)
  [ -f "$STATE/totals/$1.log" ] && return 0
  mkdir -p "$STATE/totals" 2> /dev/null && printf 'since|%s\n' "$(now)" >> "$STATE/totals/$1.log"
}
total_sum() {  # total_sum <project>: the log added up; under a lock, so a slower reader never puts an older sum back
  local f="$STATE/totals/$1"
  file_lock "$f" || return 1   # totals_tend adds it up at the next dispatch
  awk -F'|' '
    $1 == "since" { if (s == "") s = $2; next }
    NF != 7 || $1 !~ /^[0-9]+$/ || $3 !~ /^[0-9]+$/ { next }
    { T[$2] += $3; if ($4 == "-") { u++; next } a += $4; b += $5; c += $6; d += $7 }
    END { printf "%s|%.0f|%.0f|%.0f|%.0f|%.0f|%.0f|%.0f|%d\n", s, T["task"], T["review"], T["test"], a, b, c, d, u }' \
    "$f.log" > "$f.tmp.$$" && mv "$f.tmp.$$" "$f"
  file_unlock "$f"
}
totals_tend() {  # dispatch: a project's count begins with the first dispatch that knows it; a log with lines its sum has
  # not (written from a mounted view, or while another sum held the lock) is added up. No program when nothing is new
  local p
  for p in $(proj_names); do
    total_start "$p" || continue
    if [ ! -f "$STATE/totals/$p" ] || [ "$STATE/totals/$p.log" -nt "$STATE/totals/$p" ]; then total_sum "$p"; fi
  done
}

claude_tokens() {  # claude_tokens <project> <session> <start> <end>: "in|cache write|cache read|out" of that session and
  # its subagents, from Claude Code's session files, or nothing. With no session id (a Terminal session, an older Claude
  # Code): what the project folder's sessions answered between start and end, without its reviewer's own
  local d c n=0 f id
  d="$(transcripts_dir "$1")"; [ -d "$d" ] || return 0
  c="$STATE/totals/.scan.$$"
  while IFS= read -r f; do
    [ -f "$f" ] || continue
    n=$(( n + 1 ))
    if [ -n "$2" ]; then usage_scan "$f" "$c.$n"
    else
      id="${f#"$d/"}"; id="${id%%/*}"; id="${id%.jsonl}"
      grep -q " REVIEWER-LOCAL-START project=$1 session=$id" "$LOG" 2> /dev/null && continue
      usage_scan "$f" "$c.$n" "$3" "$4"
    fi
  done <<EOF_FILES
$(if [ -n "$2" ]; then
    echo "$d/$2.jsonl"; [ -d "$d/$2" ] && find "$d/$2" -type f -name '*.jsonl' 2> /dev/null
  else find "$d" -type f -name '*.jsonl' -mmin -$(( ($(now) - $3) / 60 + 2 )) 2> /dev/null; fi)
EOF_FILES
  cat "$c".* 2> /dev/null | awk '$1 == "D" { i += $3; w += $4; r += $5; o += $6; n += $7 } END { if (n > 0) printf "%.0f|%.0f|%.0f|%.0f\n", i, w, r, o }'
  rm -f "$c".*
}
codex_tokens() {  # codex_tokens <the run's log>: the same from Codex's own record of the session the log names
  # (~/.codex/sessions/…/rollout-…-<session>.jsonl, its last token_count: the cached input is part of the input); with
  # none, the number `codex exec` prints at its end ("tokens used", new input and output together)
  local id f=""
  [ -f "$1" ] || return 0
  id="$(head -n 60 "$1" | sed -n 's/^session id: \([0-9a-f-]*\)[^0-9a-f-]*$/\1/p' | head -n 1)"
  [ -n "$id" ] && f="$(find "${CODEX_HOME:-$HOME/.codex}/sessions" -type f -name "rollout-*-$id.jsonl" 2> /dev/null | head -n 1)"
  { [ -n "$f" ] && grep '"total_token_usage":{' "$f" | tail -n 1 | awk '
      function num(s, key,   i) {
        i = index(s, "\"" key "\":"); if (!i) return 0
        s = substr(s, i + length(key) + 3); if (!match(s, /^ *[0-9]+/)) return 0
        return substr(s, 1, RLENGTH) + 0 }
      { s = substr($0, index($0, "\"total_token_usage\":{")); i = num(s, "input_tokens"); r = num(s, "cached_input_tokens"); o = num(s, "output_tokens")
        if (r > i) r = i
        if (i + o > 0) printf "%.0f|0|%.0f|%.0f\n", i - r, r, o }' | grep .; } ||
    tail -n 400 "$1" | awk '/^tokens used/ { getline; gsub(/[^0-9]/, ""); v = $0 } END { if (v + 0 > 0) printf "%.0f|0|0|0\n", v }'
}

total_add() {  # total_add <project> task|review|test <start> <end> [<session> [<log> [claude|codex|agy|cloud]]]: a piece of
  # work ended. Never fails its caller. A cloud reviewer's session is not on this machine: its time counts, its tokens
  # are unread; agy says no numbers. In a mounted view only the line is written (totals_tend adds it up)
  local p="$1" k="$2" s="$3" e="$4" sid="${5:-}" lg="${6:-}" m="${7:-claude}" z=0 t="" b="" f="$STATE/totals/$1.log"
  { is_num "$s" && is_num "$e" && [ "$e" -ge "$s" ]; } || return 0
  total_start "$p" || return 0
  line1_v b "$f"; b="${b#since|}"; is_num "$b" && [ "$s" -lt "$b" ] && s="$b"; [ "$e" -ge "$s" ] || return 0
  # (its sleeps are the dispatch's to see: where none is installed, a gap since its last look says nothing)
  if [ "$m" != cloud ] && sched_installed; then asleep_since_v z "$s" "$e"; fi
  z=$(( e - s - z )); [ "$z" -ge 0 ] || z=0
  if [ "$k" != test ]; then
    case "$m" in
      claude) t="$(claude_tokens "$p" "$sid" "$3" "$e")" ;;
      codex) t="$(codex_tokens "$lg")" ;;
    esac
  fi
  # one that ended within a minute and left no session (not logged in, a limit) spent nothing worth a note
  if [ -z "$t" ]; then if [ "$k" = test ] || [ $(( e - s )) -lt 60 ]; then t="0|0|0|0"; else t="-|0|0|0"; fi; fi
  printf '%s|%s|%s|%s\n' "$e" "$k" "$z" "$t" >> "$f" || return 0
  [ -n "${FLARMONY_MOUNT_ROOT:-}" ] || total_sum "$p" || true
  return 0
}

cmd_totals() {  # totals [project] [--records]: each project's time and tokens since its count began
  local p ps="" rec=0 l s a b c i w r o u
  while [ $# -gt 0 ]; do
    case "$1" in --records) rec=1; shift ;; *) need_proj "$1"; ps="$1"; shift ;; esac
  done
  [ -n "$ps" ] || ps="$(proj_names)"
  for p in $ps; do
    line1_v l "$STATE/totals/$p"
    if [ "$rec" = 1 ]; then [ -z "$l" ] || echo "total|$p|$l"; continue; fi
    [ -n "$l" ] || { echo "  $p: its count begins with the next dispatch"; continue; }
    IFS='|' read -r s a b c i w r o u <<EOF_TOTAL
$l
EOF_TOTAL
    printf '  %-14s %s (tasks %s · reviewer %s · tests %s) · %s tokens (new input %s · cache read %s · output %s) since %s%s\n' "$p" \
      "$(fmt_dur $(( a + b + c )))" "$(fmt_dur "$a")" "$(fmt_dur "$b")" "$(fmt_dur "$c")" "$(fmt_tok $(( i + w + r + o )))" \
      "$(fmt_tok $(( i + w )))" "$(fmt_tok "$r")" "$(fmt_tok "$o")" "$(fmt_day "$s")" "$([ "${u:-0}" -gt 0 ] && echo " · $u without token numbers")"
  done
}
