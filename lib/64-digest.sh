# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). digest.

# ---- lessons that one project learned and the others may use

cmd_lessons() {  # lessons add <project> <text> | lessons [list] [n]
  local f="$STATE/lessons.log" p
  case "${1:-list}" in
    add)
      p="${2:-}"; need_proj "$p"; shift 2
      [ -n "$*" ] || die "usage: flarmony lessons add <project> <text>"
      { mkdir -p "$STATE" && printf '%s|%s|%s\n' "$(now)" "$p" "$(text_nfc "$*" | tr '|\r\n' '/  ' | cut_text 400)" >> "$f"; } 2> /dev/null || die "the lesson could not be saved: $f cannot be written"
      log_ev LESSON "project=$p"
      echo "ADDED" ;;
    list)
      [ -f "$f" ] || return 0
      tail -n "${2:-20}" "$f" | awk -F'|' '{ printf "L|%s|%s|%s\n", $2, $1, $3 }' ;;
    *) die "usage: flarmony lessons add <project> <text> | lessons [list] [n]" ;;
  esac
}

# ---- the daily digest (a scheduled task sends it to the owner's phone)

cmd_revert() {  # revert <project> <task> [<from>..<to>]: ask the reviewer (INBOX message) to undo a task by its commits
  # the range is the one the owner was shown and said yes to (3.0.146: of a task that ended twice, the last one went)
  local p="${1:-}" t="${2:-}" r="${3:-}" a b dir line
  need_proj "$p"; [ -n "$t" ] || die "usage: flarmony revert <project> <task>"
  not_from_a_run revert "only $OWNER_NAME asks for a revert"
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "only $OWNER_NAME asks for a revert (not from a mounted view)"
  line="$(task_records 0 | awk -F'|' -v p="$p" -v t="$t" -v r="$r" '$2 == p && $3 == t && (r == "" || $7 ".." $8 == r)' | tail -n 1)"
  [ -n "$line" ] || die "no finished task $t of $p in events.log${r:+ with the commits $r}"
  a="$(printf '%s' "$line" | cut -d'|' -f7)"; b="$(printf '%s' "$line" | cut -d'|' -f8)"
  dir="$(proj_path "$p")"
  if [ "$a" = - ] || [ "$b" = - ] || [ "$a" = "$b" ]; then
    die "task $t has no commits of its own recorded (its start and end were the same commit, or the project is no git repo)"
  fi
  cmd_msg add "$p" "Revert task $t. Its commits are $a..$b (git -C $dir log --oneline $a..$b). Queue one task that reverts exactly these commits with git revert (no history rewrite, no force push), runs the build and the tests, and reports what else depended on them. If something later builds on them, ask me in ${ASK_FILE%.md} before reverting."
  log_ev REVERT-ASKED "project=$p task=$t from=$a to=$b"   # once it is in the reviewer's inbox (3.0.146)
}

cmd_digest() {  # digest [--hours N]: what happened, what waits for the owner, Claude's limits — in ASK_LANG, for a push
  local hours=12 n from q h un="" lo fs sf t a ql="" li kn mi od=0
  [ "${1:-}" = --hours ] && { is_num "${2:-}" && [ "$((10#$2))" -gt 0 ] || die "bad --hours"; hours="$((10#$2))"; }
  n="$(now)"; from=$(( n - hours * 3600 ))
  local old=/dev/null; [ "$hours" -lt $(( LOG_KEEP_DAYS * 24 )) ] || [ ! -r "$LOG.old" ] || old="$LOG.old"   # further back than the log (3.0.146)
  local trk=0 wt; ask_tr && trk=1; wt="$(tl "gündür bekliyor" "days waiting")"   # the owner's language (3.0.69)
  echo "$(tl "Flarmony özeti — son $hours saat" "Flarmony digest — last $hours hours") ($(fmt_local "$n"))"
  [ -f "$LOG" ] && awk -v from="$from" -v trk="$trk" '
    $2 !~ /^t=[0-9]+$/ || substr($2, 3) + 0 < from { next }
    { p = ""; k = ""; st = ""; for (i = 4; i <= NF; i++) { if ($i ~ /^project=/) p = substr($i, 9); if ($i ~ /^task=/) k = substr($i, 6); if ($i ~ /^status=/) st = substr($i, 8) } }
    p == "drill" && $3 ~ /^(TASK-DONE|GATE-FAIL|RUN-OVERDUE)$/ { next }   # the drill is no work (3.0.9)
    $3 == "TASK-DONE" && st == "done" { done++; D[p]++ }
    $3 == "TASK-DONE" && st != "done" { half++; H = H (H == "" ? "" : ", ") p " " k }
    $3 == "GATE-FAIL" { gf = gf (gf == "" ? "" : ", ") p " " k }
    $3 == "RUN-OVERDUE" { ov++ }
    # the nightly push and its CI run (3.0.60): the last word per project
    $3 == "CI-PUSHED" { C[p] = (trk ? "push edildi, CI çalışıyor" : "pushed, CI is running") }   # not the last commit again (3.0.146)
    $3 == "CI-PASS" { C[p] = (trk ? "geçti" : "passed") }
    $3 == "CI-FAIL" { C[p] = (trk ? "kırmızı, reviewer düzeltme yazıyor" : "red, the reviewer writes a fix") }
    $3 == "CI-NORUN" { C[p] = (trk ? "çalışmadı (workflow yok ya da takıldı)" : "did not run (no workflow, or it got stuck)") }
    $3 == "CI-NOWORKFLOW" { C[p] = (trk ? "push edildi; workflow yok, CI setup bekleniyor" : "pushed; no workflow yet, CI setup is waiting") }
    $3 == "CI-PUSH-FAILED" { r = ""; for (i = 4; i <= NF; i++) if ($i ~ /^reason=/) r = substr($i, 8); C[p] = (trk ? "push olmadı (" : "not pushed (") r ")" }
    $3 == "CI-PUSH-HELD" { C[p] = (trk ? "push durdu: commit içinde anahtar biçimi, sana soruldu" : "push held: a key-shaped value in a commit, you were asked") }
    $3 == "CI-PUSH-TIMEOUT" { C[p] = (trk ? "push zaman aşımına uğradı" : "push timed out") }
    $3 == "PILOT" { pilot = $0 }
    END {
      s = ""; for (p in D) s = s (s == "" ? "" : ", ") p " " D[p]
      fm = (trk ? "Biten görev: %d%s\n" : "Tasks done: %d%s\n"); printf fm, done, (s == "" ? "" : " (" s ")")
      if (half) { fm = (trk ? "Yarım kalan: %d (%s)\n" : "Left unfinished: %d (%s)\n"); printf fm, half, H }
      if (gf != "") { fm = (trk ? "Testi geçmeyen: %s\n" : "Failed the test gate: %s\n"); printf fm, gf }
      if (ov) { fm = (trk ? "Süresini aşıp durdurulan çalışma: %d\n" : "Runs stopped for running over: %d\n"); printf fm, ov }
      c = ""; for (p in C) c = c (c == "" ? "" : ", ") p " " C[p]
      if (c != "") { fm = (trk ? "CI (gece): %s\n" : "CI (night): %s\n"); printf fm, c }
    }' "$old" "$LOG"
  # a project whose folder this view cannot see (a mounted view without it, 3.0.32: "no question waits for you"
  # while a project had 14 open): said, never counted as none
  # its questions file too: a folder seen without it is read from events.log as well (3.0.48: brief and stats
  # used asks_unseen, the digest only the folder, and a partly mounted project's questions dropped out)
  if [ -n "${FLARMONY_MOUNT_ROOT:-}" ]; then
    for p in $(proj_names); do
      if [ ! -d "$(proj_path "$p")" ] || { asks_unseen "$p" && [ -n "$(asks_log_open "$p")" ]; }; then un="$un${un:+, }$p"; fi
    done
  fi
  q="$(for p in $(proj_names); do asks_full "$p"; done)"
  # a questions file that is there and cannot be read is said, never "none" (3.0.146)
  un="$un$(printf '%s\n' "$q" | awk -F'|' -v u="$un" '$1 == "E" { printf "%s%s", (u != "" || c++ ? ", " : ""), $2 }')"
  q="$(printf '%s\n' "$q" | awk -F'|' '$6 == "open"')"
  # when Flarmony first saw each question: "<project> <Qn> <epoch>" triples (3.0.41)
  fs="$(for p in $(proj_names); do sf="$(asks_seen_file "$p")"; [ -f "$sf" ] && awk -F= -v p="$p" '$1 ~ /^Q[0-9]+$/ { printf "%s %s %s ", p, $1, $2 }' "$sf"; done)"
  h="$(printf '%s\n' "$q" | awk -F'|' '$16 != "" && $16 != "-"')"
  q="$(printf '%s\n' "$q" | awk -F'|' 'NF && $16 == "-"')"
  if [ -n "$q" ]; then
    echo "$(tl "Seni bekleyen soru" "Questions waiting for you"): $(printf '%s\n' "$q" | grep -c .)"
    # a question open for more than a day says so: nothing waits on the owner silently (27 Nov). Counted from when
    # Flarmony first saw it, not from when it was shown (3.0.41: the time held for its hour did not count)
    ql="$(printf '%s\n' "$q" | awk -F'|' -v n="$n" -v seen="$fs" -v wt="$wt" "$UCUT_AWK"'BEGIN { m = split(seen, S, " "); for (i = 1; i + 2 <= m; i += 3) F[S[i] "|" S[i + 1]] = S[i + 2] }
      { t = ((($2 "|" $3) in F) ? F[$2 "|" $3] : $15); a = (t ~ /^[0-9]+$/) ? int((n - t) / 86400) : 0
      printf "- %s %s: %s%s\n", $2, $3, ucut($7, 160), (a >= 1 ? " (" a " " wt ")" : "") }')"
    printf '%s\n' "$ql"
  elif [ -n "$un" ]; then
    tl "Görebildiğim projelerde seni bekleyen soru yok." "No question waits for you in the projects I can see."; echo
  else
    tl "Seni bekleyen soru yok." "No question waits for you."; echo
  fi
  # their questions by number from events.log, no text (3.0.40: the digest left them out)
  if [ -n "$un" ]; then
    for p in $(printf '%s' "$un" | tr ',' ' '); do
      lo="$(asks_log_open "$p")"; [ -n "$lo" ] || continue
      od=$(( od + $(printf '%s\n' "$lo" | awk -F'|' -v n="$n" '$3 ~ /^[0-9]+$/ && n - $3 >= 86400' | wc -l) ))
      printf -- '- %s: %s %s (%s); %s\n' "$p" "$(printf '%s\n' "$lo" | grep -c .)" "$(tl açık open)" \
        "$(printf '%s\n' "$lo" | awk -F'|' -v n="$n" -v trk="$trk" '{ d = ($3 ~ /^[0-9]+$/) ? int((n - $3) / 86400) : 0   # its age too (3.0.43)
            printf "%s%s%s%s", (c++ ? ", " : ""), $1, ($2 == "-" ? "" : (trk ? " sonra" : " later")), (d >= 1 ? " " d (trk ? " gündür" : " days") : "") }')" \
        "$(tl "metinleri uygulamada" "their texts are in the app")"
    done
    tl "Klasörünü ya da soru dosyasını göremediğim proje: $un (soruları events.log'dan; metinleri Mac'teki uygulamada ve özette)." "Projects whose folder or questions file I cannot see: $un (their questions from events.log; their texts in the app on the Mac and in the digest)."; echo
  fi
  # the held ones by name (3.0.5): The owner sees what is coming and when, not only how many
  if [ -n "$h" ]; then
    echo "$(tl "Sonra gelecek soru" "Questions coming later"): $(printf '%s\n' "$h" | grep -c .) ($(tl "soru saatleri" "question hours"): $ASK_WINDOWS$([ "$ASK_WEEKLY_MAX" -gt 0 ] && echo "; $(tl "haftalık sınır: proje başına" "weekly cap per project:") $ASK_WEEKLY_MAX"))"
    printf '%s\n' "$h" | while IFS='|' read -r _ p qid _ _ _ qt _ _ _ _ _ _ _ _ hu _; do
      # its age too, from when Flarmony first saw it (3.0.41: the held list had none)
      t="$(printf '%s\n' "$fs" | tr ' ' '\n' | paste - - - 2>/dev/null | awk -v p="$p" -v q="$qid" '$1 == p && $2 == q { print $3; exit }')"
      a=""; is_num "$t" && [ $(( (n - t) / 86400 )) -ge 1 ] && a="; $(( (n - t) / 86400 )) $wt"
      printf -- '- %s %s: %s (%s%s)\n' "$p" "$qid" "$(printf '%s' "$qt" | cut_text 120)" "$(if is_num "$hu"; then fmt_local "$hu"; else tl yakında soon; fi)" "$a"
    done
  fi
  # 3.0.56 (no digest was reconciled against the open questions): what a mounted view's digest (the
  # scheduled one, sent to the phone) listed is recorded as DIGEST with its ids, and with how many questions events.log
  # has open that are neither listed nor in their project's questions file in any state (withdrawn there, or the file
  # replaced): not said to the owner, the app reads the same files; the appraisal reconciles each DIGEST with the log
  # each id with the age in days the digest gave it (3.0.57: the ages rendered, reconciled too)
  li="$( { printf '%s\n%s\n' "$q" "$h" | awk -F'|' -v n="$n" -v seen="$fs" 'BEGIN { m = split(seen, S, " "); for (i = 1; i + 2 <= m; i += 3) F[S[i] "|" S[i + 1]] = S[i + 2] }
            NF > 3 { t = ((($2 "|" $3) in F) ? F[$2 "|" $3] : $15); print $2 ":" $3 "@" ((t ~ /^[0-9]+$/) ? int((n - t) / 86400) : 0) }'
          for p in $(printf '%s' "$un" | tr ',' ' '); do asks_log_open "$p" | awk -F'|' -v p="$p" -v n="$n" 'NF { print p ":" $1 "@" (($3 ~ /^[0-9]+$/) ? int((n - $3) / 86400) : 0) }'; done; } | sort -u)"
  kn="$(for p in $(proj_names); do asks_full "$p"; done | awk -F'|' 'NF > 3 { print $2 ":" $3 }')"
  lo="$(for p in $(proj_names); do [ "$p" = drill ] || asks_log_open "$p" | awk -F'|' -v p="$p" 'NF { print p ":" $1 }'; done | sort -u)"
  mi="$(printf '%s\n%s\n' "$li" "$kn" | LO="$lo" awk 'BEGIN { n = split(ENVIRON["LO"], L, "\n") } NF { sub(/@.*/, ""); K[$0] = 1 }
    END { for (i = 1; i <= n; i++) if (L[i] != "" && !(L[i] in K)) printf "%s%s", (c++ ? " " : ""), L[i] }')"
  if [ -n "${FLARMONY_MOUNT_ROOT:-}" ]; then
    t="$(printf '%s\n' "$li" | grep . | head -n 60 | paste -s -d, -)"
    log_ev DIGEST "listed=$(printf '%s\n' "$li" | grep -c .) old=$(( od + $(printf '%s\n' "$ql" | grep -c "$wt") )) missing=$(printf '%s' "$mi" | wc -w | tr -d ' ') ids=${t:--}${mi:+ not_in_files=$(printf '%s' "$mi" | tr ' ' ',' | cut_text 300)}"
  fi
  if [ -f "$(quota_now)" ]; then
    awk -F'|' -v n="$n" -v trk="$trk" '$1 == "W" && ($2 == "five_hour" || $2 == "seven_day") {
      u = ($4 + 0 > n) ? $3 : 0; printf "%s %%%s", ($2 == "five_hour" ? (trk ? "Claude limiti: 5 saat" : "Claude limits: 5 hours") : (trk ? " · hafta" : " · week")), u } END { print "" }' "$(quota_now)"
  fi
  stats_records | awk -F'|' -v trk="$trk" '
    $1 == "R" { r += $3; e += $4; m += $5 }
    $1 == "O" { a += $4; j += $5 }
    $1 == "F" { nq += $3; me += $4; au += $5; ch += $6; if ($7 != "-") { w += $7 * ($4 + $6); nw += $4 + $6 } }
    END {
      if (r) { fm = (trk ? "Reviewer (24 saat): %d tur, %d boş, %d dk\n" : "Reviewer (24 hours): %d runs, %d empty, %d min\n"); printf fm, r, e, m }
      if (a + j) { fm = (trk ? "Reviewer kararı (7 gün): %d kabul, %d geri (%%%d kabul)\n" : "Reviewer decisions (7 days): %d accepted, %d turned back (%%%d accepted)\n"); printf fm, a, j, a * 100 / (a + j) }
      if (nq || me) { fm = (trk ? "Sorular (7 gün): %d geldi, %d cevabın%s%s\n" : "Questions (7 days): %d came, %d answered by you%s%s\n"); printf fm, nq, me + ch, (au ? sprintf((trk ? ", %d otomatik" : ", %d automatic"), au) : ""), (nw ? sprintf((trk ? ", ortalama bekleme %d dk" : ", average wait %d min"), w / nw) : "") } }'
  # the week in numbers (score card)
  score_records 7 | awk -F'|' -v trk="$trk" '{ d += $3; t += $4; a += $6; r += $7; b += $9; s += $10 } END {
    if (t) { fm = (trk ? "Bu hafta: %d/%d görev bitti, kabul %d, geri dönen %d, çıkan iş %d\n" : "This week: %d/%d tasks done, %d accepted, %d returned, %d shipped\n"); printf fm, d, t, a, b, s } }'
  # shellcheck disable=SC2046  # its words are the fields
  set -- $(pilot_eval) normal "$MAX_ACTIVE" -
  [ "$1" = normal ] && [ "$3" = - ] || echo "Pilot: $1, $(tl "aynı anda $2 görev" "$2 tasks at a time") ($3)"
  [ "$(budget_mode)" = normal ] || echo "$(tl "Yeni görevler" "New tasks"): $(budget_mode)"
  awk -F'|' -v trk="$trk" '$3 == "fail" { fm = (trk ? "Sorun: %s — %s\n" : "Problem: %s — %s\n"); printf fm, $2, $4 }' "$STATE/health" 2>/dev/null
  return 0
}
