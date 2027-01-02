# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). score.

# ---- the score card (2.6.0): what the work delivers, not only how much of it there is
# Per project, over the last 7 days (the success rate over 30):
#   S|project|done|tasks|success %|accepted|rejected|accept %|came back|shipped|queue-to-done h (median)|questions|
#     held|by default|reviewer runs|empty runs|rated good|ok|bad|of those by the AI auditor: good|ok|AI's bad waiting|
#     came back within 7 days|of the tasks fully seen for 7 days (3.0.34: ended 7 to 30 days ago and decided; the
#     ruler's "came back within 7 days": the week's own count cannot have seen a whole week yet)
# The ratings (3.0.29): one per task, the final one, counted when it was given within the days:
# the owner's last (it always wins), else the AI auditor's good or ok. The AI's bad is not final: it waits for the owner's
# answer (the last field) and then counts as theirs.
# "came back": a task the reviewer did not accept, or one the owner asked to revert, within 7 days of its end.
# "shipped" (3.0.15, the owner's S5): the tasks the reviewer accepted whose commits change product code (code_tasks);
# until 3.0.14 the reviewer's --shipped lines and the repo's tags, which no project made (every week 0).
score_records() {  # score_records [days]
  local days="${1:-7}" n from p codes code rc=0 old=/dev/null lf="$LOG"
  n="$(now)"; from=$(( n - days * 86400 ))
  [ -e "$LOG" ] || lf=/dev/null   # a new install; one that is there and cannot be read is an error, not "nothing done" (3.0.146)
  [ "$days" -ge "$LOG_KEEP_DAYS" ] && [ -r "$LOG.old" ] && old="$LOG.old"   # further back than the log keeps (3.0.146)
  codes="$(code_tasks "$from")"
  for p in $(proj_names); do
    [ "$p" = drill ] && continue   # a drill is Flarmony testing itself, not work (3.0.9: it was counted while it ran)
    code="$(printf '%s\n' "$codes" | awk -v p="$p" '$1 == p { printf "%s ", $2 }')"
    awk -v p="$p" -v from="$from" -v from30=$(( n - 30 * 86400 )) -v seen7=$(( n - 7 * 86400 )) -v code="$code" -v sfix="$(status_fixes "$p")" '
      BEGIN { nc = split(code, CA, " "); for (i = 1; i <= nc; i++) CODE[CA[i]] = 1
        # 3.0.20: the report said otherwise than the log (status_backfill)
        nf = split(sfix, FA, " "); for (i = 1; i <= nf; i++) { j = index(FA[i], ":"); if (j) SF[substr(FA[i], 1, j - 1)] = substr(FA[i], j + 1) } }
      function val(k,   i) { for (i = 4; i <= NF; i++) if (index($i, k "=") == 1) return substr($i, length(k) + 2); return "" }
      $2 !~ /^t=/ { next }
      { t = substr($2, 3) + 0; if (val("project") != p) next }
      $3 == "TASK-DONE" { id = val("task"); END_T[id] = t; st = val("status"); if (st == "done" && (id in SF)) st = SF[id]; ST[id] = st
        if (st == "done" && !(id in D1)) D1[id] = t   # its first "done" end: the completion a return belongs to (3.0.36)
        if (t >= from30) { tot30++; if (st == "done") ok30++ }
        if (t >= from) { tot++; if (st == "done") done++ } }
      $3 == "PROMPT-PROMOTED" { f = val("file"); sub(/^[0-9]+_/, "", f); sub(/\.md$/, "", f); PROM[f] = t }
      $3 == "REVIEW-OUTCOME" { OUT[val("task")] = val("result"); OUT_T[val("task")] = t; if (val("result") == "rejected") { REJ[val("task")] = 1; if (!(val("task") in REJT)) REJT[val("task")] = t }
        id = val("task"); if (id in D1) { DEC[id] = 1; if (val("result") == "rejected" && !(id in RA1)) RA1[id] = t } }
      $3 == "REVERT-ASKED" { REV[val("task")] = t; id = val("task"); if (id in D1) { DEC[id] = 1; if (!(id in RV1)) RV1[id] = t } }
      $3 == "ASK-NEW" && t >= from { asks++; if (val("held_until") != "") held++ }
      $3 == "ASK-ANSWERED" && t >= from && val("via") == "default" { bydef++ }
      $3 == "REVIEWER-END" && t >= from { runs++; if (val("quick") == "1") empty++ }
      $3 == "RATING" { id = val("task"); by = val("by"); if (by == "" || by == "melih" || by == "owner") { RM[id] = val("rating"); RMT[id] = t } else { RA[id] = val("rating"); RAT[id] = t } }
      END {
        for (id in END_T) {
          # the cohort fully seen for a week: the first "done" end 7 to 30 days ago, decided after it (a REVIEW-OUTCOME
          # of the reviewer, logged since 26 Nov 2026, or a revert the owner asked for); back when turned back or reverted
          # within 7 days after that end. 3.0.35: no recorded decision is unknown, not "not back". 3.0.36 (Codex): a
          # rejection before that end belongs to an earlier try, not to this completion
          if ((id in D1) && D1[id] >= from30 && D1[id] <= seen7 && (id in DEC)) { c7++
            if (((id in RA1) && RA1[id] - D1[id] <= 7 * 86400) || ((id in RV1) && RV1[id] - D1[id] <= 7 * 86400)) b7++ }
          if (END_T[id] < from) continue
          if (OUT[id] == "accepted") { acc++; if (id in CODE) shipped++ } else if (OUT[id] == "rejected") rej++
          # came back: not accepted at some point (3.0.11: a rejection later turned into an acceptance counts too)
          if (OUT[id] == "rejected" || (id in REJ) || ((id in REV) && REV[id] - END_T[id] <= 7 * 86400)) back++
          if (id in PROM && END_T[id] >= PROM[id]) L[++nl] = (END_T[id] - PROM[id]) / 3600
        }
        # the median queue-to-done time
        for (i = 1; i <= nl; i++) for (j = i + 1; j <= nl; j++) if (L[j] < L[i]) { x = L[i]; L[i] = L[j]; L[j] = x }
        med = nl ? (nl % 2 ? L[(nl + 1) / 2] : (L[nl / 2] + L[nl / 2 + 1]) / 2) : -1
        for (id in RM) if (RMT[id] >= from) { if (RM[id] == "good") rg++; else if (RM[id] == "ok") ro++; else if (RM[id] == "bad") rb++ }
        for (id in RA) if (!(id in RM) && RAT[id] >= from) { if (RA[id] == "good") { rg++; ag++ } else if (RA[id] == "ok") { ro++; ao++ } else if (RA[id] == "bad") aw++ }
        printf "S|%s|%d|%d|%s|%d|%d|%s|%d|%d|%s|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d\n", p, done, tot,
          (tot30 ? sprintf("%d", ok30 * 100 / tot30) : "-"), acc, rej, (acc + rej ? sprintf("%d", acc * 100 / (acc + rej)) : "-"),
          back, shipped, (med < 0 ? "-" : sprintf("%.1f", med)), asks, held, bydef, runs, empty, rg, ro, rb, ag, ao, aw, b7, c7 }' "$old" "$lf" 2>/dev/null || rc=1
  done
  return "$rc"
}

cmd_score() {  # score [--records] [--days N]: the score card (S| records, or in words)
  local rec=0 days=7
  while [ $# -gt 0 ]; do
    case "$1" in --records) rec=1; shift ;; --days)
      is_num "${2:-}" && [ "$((10#$2))" -gt 0 ] || die "score: --days <a number of days>"   # 3.0.146: without one it never ended
      days="$((10#$2))"; shift 2 ;; *) shift ;; esac
  done
  if [ "$rec" = 1 ]; then score_records "$days"; return; fi
  local trk=0; ask_tr && trk=1   # in the owner's language (3.0.69)
  score_records "$days" | awk -F'|' -v d="$days" -v trk="$trk" '
    trk { printf "%s (son %d gün): %d/%d görev bitti, başarı (30 gün) %s%%; kabul %d, geri dönen %d; çıkan iş %d; sıradan bitişe %s saat; soru %d (%d bekletildi, %d varsayılanla); reviewer %d tur (%d boş)%s%s%s\n",
        $2, d, $3, $4, $5, $6, $9, $10, $11, $12, $13, $14, $15, $16, ($17 + $18 + $19 ? sprintf("; denetim: %d iyi, %d idare, %d kötü", $17, $18, $19) : ""),
        ($20 + $21 + $22 ? sprintf(" (yapay zekâ denetçisi: %d iyi, %d idare; senin cevabını bekleyen kötü %d)", $20, $21, $22) : ""),
        ($24 ? sprintf("; 7 gün içinde geri dönen %d/%d (7-30 gün önce biten)", $23, $24) : ""); next }
    { printf "%s (last %d days): %d/%d tasks done, success (30 days) %s%%; accepted %d, returned %d; shipped %d; queue to done %s h; questions %d (%d held, %d by default); reviewer %d runs (%d empty)%s%s%s\n",
        $2, d, $3, $4, $5, $6, $9, $10, $11, $12, $13, $14, $15, $16, ($17 + $18 + $19 ? sprintf("; audit: %d good, %d ok, %d bad", $17, $18, $19) : ""),
        ($20 + $21 + $22 ? sprintf(" (AI auditors: %d good, %d ok; bad ones waiting for your answer %d)", $20, $21, $22) : ""),
        ($24 ? sprintf("; returned within 7 days %d/%d (done 7-30 days ago)", $23, $24) : "") }'
}

# The weekly spot check (2.6.0) and its auditor (3.0.29): lib/88-audit.sh.
