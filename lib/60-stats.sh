# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). stats.

# ---- stats: what the reviewers cost in time, what they accepted, how questions flow

# Records (flarmony stats --records), for the app and the digest:
#   R|project|runs 24 h|empty runs 24 h|minutes 24 h|runs 7 d|empty runs 7 d|minutes 7 d   (scheduled reviewer runs)
#   O|project|tasks done 7 d|accepted|rejected                                             (REVIEW-OUTCOME)
#   F|project|new 7 d|answered by the owner|by default|from a chat|average wait in minutes|open|oldest open in minutes
#   X|other 5 h %|other 7 d %   what the projects on this Mac do not explain: claude.ai chats and the reviewers
# The reviewers run in Claude's cloud: their tokens are not in this Mac's session files, so their cost is known only
# as time and as an upper bound (X). An empty run is one that ended at once on "quick yes".
stats_records() {
  local n p sf seen open st
  n="$(now)"
  # scratch files outside the state folder: a mounted view (a reviewer, the digest's chat) may not delete there
  st="$(mktemp "${TMPDIR:-/tmp}/flarmony-st.XXXXXX")" || return 1   # no figures, said (3.0.146: the app showed zeros)
  if [ -e "$LOG" ] && [ ! -r "$LOG" ]; then rm -f "$st"; return 1; fi
  # the drill is Flarmony testing itself: its runs and outcomes are no reviewer work (3.0.9)
  if [ -f "$LOG" ] && ! awk -v n="$n" -v plist=" $(proj_names | grep -v -x drill | tr '\n' ' ') " '
    $2 !~ /^t=[0-9]+$/ { next }
    { t = substr($2, 3) + 0; if (t < n - 7 * 86400) next
      p = ""; for (i = 4; i <= NF; i++) if ($i ~ /^project=/) p = substr($i, 9)
      if (p == "" || !index(plist, " " p " ")) next }
    $3 == "REVIEWER-START" { st[p] = t; next }
    $3 == "REVIEWER-END" {
      q = ($0 ~ / quick=1/); d = (p in st && t >= st[p]) ? t - st[p] : 0; delete st[p]
      r7[p]++; q7[p] += q; s7[p] += d
      if (t >= n - 86400) { r1[p]++; q1[p] += q; s1[p] += d }
      next }
    # only the ones that ended well (3.0.140: "10 done" beside a score card with 6 of 10)
    $3 == "TASK-DONE" { for (i = 4; i <= NF; i++) if ($i ~ /^status=/ && tolower(substr($i, 8)) ~ /^done/) { done[p]++; break }
      for (i = 4; i <= NF; i++) if ($i ~ /^task=/) DT[p "|" substr($i, 6)] = ($0 ~ / status=done/); next }
    $3 == "GATE-FAIL" { for (i = 4; i <= NF; i++) if ($i ~ /^task=/) { k = p "|" substr($i, 6); if (DT[k]) { done[p]--; DT[k] = 0 } }; next }   # its tests failed (3.0.146)
    $3 == "REVIEW-OUTCOME" { k = ""; r = ""; for (i = 4; i <= NF; i++) { if ($i ~ /^task=/) k = substr($i, 6); if ($i ~ /^result=/) r = substr($i, 8) }
      R[p "|" k] = r; next }
    $3 == "ASK-ANSWERED" || $3 == "ASK-ANSWER-CONFIRMED" { v = "app"; q = ""; for (i = 4; i <= NF; i++) { if ($i ~ /^via=/) v = substr($i, 5); if ($i ~ /^q=/) q = substr($i, 3) }
      printf "A|%s|%s|%s|%d\n", p, q, v, t; next }
    END {
      for (x in R) { split(x, a, "|"); if (R[x] == "accepted") acc[a[1]]++; else if (R[x] == "rejected") rej[a[1]]++ }
      m = split(substr(plist, 2), L, " ")
      for (i = 1; i <= m; i++) { p = L[i]; if (p == "") continue
        printf "R|%s|%d|%d|%d|%d|%d|%d\n", p, r1[p], q1[p], (s1[p] + 30) / 60, r7[p], q7[p], (s7[p] + 30) / 60
        printf "O|%s|%d|%d|%d\n", p, done[p], acc[p], rej[p] } }' "$LOG" > "$st"; then rm -f "$st"; return 1; fi
  grep -v '^A|' "$st"
  for p in $(proj_names); do
    [ "$p" = drill ] && continue
    sf="$(asks_seen_file "$p")"; [ -f "$sf" ] || sf=/dev/null
    if asks_unseen "$p"; then open="$(asks_log_open "$p" | awk -F'|' '{ printf " %s", $1 }')"   # (3.0.39)
    else open="$(asks_in "$p" open | awk -F'|' '{ printf " %s", $3 }')"; fi
    awk -F'|' -v p="$p" -v n="$n" -v sf="$sf" -v open="$open " '
      BEGIN { while ((getline l < sf) > 0) { i = index(l, "="); if (i > 1 && substr(l, 1, i - 1) !~ /\./) S[substr(l, 1, i - 1)] = substr(l, i + 1) + 0 }   # Q3, not Q3.shown (3.0.9)
              for (q in S) { if (S[q] >= n - 7 * 86400) nw++; if (index(open, " " q " ")) { no++; if (old == "" || S[q] < old) old = S[q] } } }
      $1 == "A" && $2 == p {
        if ($4 == "default") au++
        else if ($4 != "drill") { if ($4 == "chat") ch++; else me++; if (($3 in S) && S[$3] <= $5) { w += $5 - S[$3]; nwt++ } } }
      END { printf "F|%s|%d|%d|%d|%d|%s|%d|%s\n", p, nw, me, au, ch, (nwt ? sprintf("%d", w / nwt / 60) : "-"), no, (old == "" ? "-" : sprintf("%d", (n - old) / 60)) }' "$st"
  done
  rm -f "$st"
  if [ -f "$STATE/quota.shares" ]; then
    awk -F'|' '$1 == "O" { o[$2] = $3 } END { printf "X|%s|%s\n", ("five_hour" in o) ? o["five_hour"] : "-", ("seven_day" in o) ? o["seven_day"] : "-" }' "$STATE/quota.shares"
  else
    echo "X|-|-"
  fi
  return 0
}

cmd_stats() {  # stats [--records]: reviewer runs, accepted and rejected tasks, the flow of questions (last 24 h / 7 days)
  local out
  out="$(stats_records)" || die "the figures could not be read"
  if [ "${1:-}" = --records ]; then printf '%s\n' "$out"; return 0; fi
  printf '%s\n' "$out" | awk -F'|' -v own="$OWNER_NAME" '
    $1 == "R" { printf "%-14s reviewer 24 h: %d runs (%d empty), %d min · 7 d: %d runs (%d empty), %d min\n", $2, $3, $4, $5, $6, $7, $8 }
    $1 == "O" { t = $4 + $5; printf "%-14s tasks 7 d: %d done · reviewed: %d accepted, %d rejected%s\n", $2, $3, $4, $5, (t ? sprintf(" (%d%% accepted)", $4 * 100 / t) : "") }
    $1 == "F" { printf "%-14s questions 7 d: %d new · answered %d by " own ", %d by default, %d from a chat · average wait %s min · open %d (oldest %s min)\n", $2, $3, $4, $5, $6, $7, $8, $9 }
    $1 == "X" { printf "other use (claude.ai chats, reviewers in the cloud, everything off this machine): 5 h %s%%, week %s%%\n", $2, $3 }'
}
