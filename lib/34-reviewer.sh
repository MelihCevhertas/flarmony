# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). reviewer.

# ---------------------------------------------------------------------------------------------------- reviewer support

reports_dir() { local _rd_p _rd_r; proj_path_v _rd_p "$1"; rep_name_v _rd_r "$1"; printf '%s/%s' "$_rd_p" "$_rd_r"; }

# ASK_<OWNER>.md: "## Q<n> · <date> · <task> · <state>" headings, then "**Question:** …", "**Why it matters:** …",
# "**Options:** …", "**Recommendation:** …", "**Answer:** …". Executors without the format at hand write the fields in
# other ways (indented, as list items, "**Question**:", "Question:", in Turkish); ASK_AWK reads those too, and a
# question whose text is in no field shows its free lines, so no question reaches the app empty.
ASK_AWK='
function trim(s) { sub(/^[ \t\r]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
function unlist(s) { s = trim(s); sub(/^([-*+]|[0-9]+[.)])[ \t]+/, "", s); return s }
function canon(k) {
  k = tolower(trim(k))
  if (k == "question" || k == "soru" || k == "the question") return "Question"
  if (k == "why it matters" || k == "why" || k == "why this matters" || k == "context" || k == "neden önemli" || k == "neden" || k == "bağlam" || k == "baglam") return "Why it matters"
  if (k == "options" || k == "choices" || k == "seçenekler" || k == "secenekler") return "Options"
  if (k == "recommendation" || k == "recommended" || k == "suggestion" || k == "öneri" || k == "Öneri" || k == "oneri" || k == "tavsiye") return "Recommendation"
  if (k == "answer" || k == "cevap" || k == "yanıt" || k == "yanit") return "Answer"
  if (k == "earlier answer") return "Earlier"   # what a run wrote before the owner opened the question again (3.0.131)
  if (k == "asked by" || k == "soran") return "Asked by"
  if (k == "default" || k == "varsayılan" || k == "varsayilan") return "Default"
  if (k == "risk") return "Risk"
  if (k == "permission") return "Permission"   # the questions Flarmony itself asks (3.0.22, 3.0.29): fields of
  if (k == "audit") return "Audit"             # their own, not more Risk text
  return ""
}
function fieldkey(line,   s, i, k) {  # the field a line starts, or ""; its value in FVAL
  s = unlist(line); FVAL = ""
  i = index(s, ":"); if (i < 2 || i > 40) return ""
  k = substr(s, 1, i - 1); gsub(/[*_]/, "", k); k = canon(k)
  if (k == "") return ""
  FVAL = substr(s, i + 1); sub(/^[*_]+/, "", FVAL); FVAL = trim(FVAL)
  return k
}
function clean(s) { gsub(/\|/, "/", s); gsub(/\r/, "", s); return trim(s) }
function isstate(s) { return tolower(trim(s)) ~ /^(open|replied|answered)$/ }
function heading(line,   n, part) {  # "## Q4 · 2026-11-26 · FU2 · open" → QID QDATE QTASK QSTATE
  n = split(substr(line, 4), part, / · /)
  QID = trim(part[1]); QDATE = (n >= 2 ? trim(part[2]) : ""); QTASK = (n >= 3 ? trim(part[3]) : "")
  QSTATE = (n >= 4 ? tolower(trim(part[n])) : "open")
  if (n == 3 && isstate(part[3])) { QSTATE = tolower(QTASK); QTASK = "" }   # "## Q4 · 2026-11-26 · answered" (3.0.143)
}
function body(line,   k, t) {  # one line under a heading: into its field, the current field, or the free text
  k = fieldkey(line)
  if (k != "") { CUR = k; V[k] = FVAL; OPT = 0; return }
  t = trim(line)
  if (t == "") { if (CUR != "" && (V[CUR] != "" || CUR == "Answer")) { OPT = (CUR == "Options"); CUR = "" }; return }  # "**Options:**", blank, list
  # an empty line between two options is no end of them (3.0.143: the second one was not in the app)
  if (CUR == "" && OPT && t ~ /^([-*+][ \t]|[0-9]+[.)][ \t]|[(*_]*[A-Za-z][*_]*[.)])/) CUR = "Options"
  OPT = 0
  t = unlist(line)
  if (CUR != "") V[CUR] = (V[CUR] == "" ? t : V[CUR] " " t)
  else FREE = (FREE == "" ? t : FREE " " t)
}
function question() { return (V["Question"] != "" ? V["Question"] : FREE) }
function risk(   r) {  # high, medium or low; "" when it says none of them. In bold and in Turkish too (3.0.143)
  r = tolower(clean(V["Risk"])); gsub(/[*_`]/, "", r); gsub(/Ü/, "ü", r); gsub(/Ş/, "ş", r); r = trim(r)   # YÜKSEK (3.0.146)
  if (index(r, "yüksek") == 1) return "high"; if (index(r, "orta") == 1) return "medium"; if (index(r, "düşük") == 1) return "low"
  sub(/[^a-z].*/, "", r); return r }
function reset() { QID = ""; CUR = ""; FREE = ""; OPT = 0; split("", V) }
'
asks_unseen() {  # asks_unseen <project>: a mounted view that cannot see the project's questions: its folder, its
  # reports folder or (3.0.47: a partly mounted project dropped out of the digest) the questions file itself
  [ -n "${FLARMONY_MOUNT_ROOT:-}" ] && [ ! -r "$(reports_dir "$1")/$ASK_FILE" ]   # there but not readable is not seen either (3.0.143)
}
asks_log_open() {  # asks_log_open <project>: "Q<n>|<held until, or - once shown>|<first seen>" for the questions events.log has open:
  # what a mounted view without the project's folder can know (3.0.39: brief and stats said 0 while the Mac had 18)
  awk -v p=" project=$1 " -v n="$(now)" 'index($0 " ", p) && $3 ~ /^(ASK-(NEW|SHOWN|ANSWERED|ANSWER-CONFIRMED|REOPENED|UNCLEAR)|AUDIT-CLOSED)$/ {
      q = ""; h = ""; for (i = 4; i <= NF; i++) { if ($i ~ /^q=/) q = substr($i, 3); if ($i ~ /^held_until=/) h = substr($i, 12) }
      if (q == "") next
      if ($3 == "ASK-NEW") { O[q] = 1; H[q] = h; S[q] = 0; if (!(q in F)) F[q] = substr($2, 3) } else if ($3 == "ASK-SHOWN") S[q] = 1; else if ($3 ~ /^ASK-ANSWER/ || $3 == "AUDIT-CLOSED") delete O[q]   # confirmed (3.0.146) or rated on its card (3.0.143)
      else { O[q] = S[q] = 1; F[q] = substr($2, 3) } }   # open again (3.0.140: a digest from the log left it out)
    END { for (q in O) print q "|" ((S[q] || H[q] == "" || H[q] + 0 <= n) ? "-" : H[q]) "|" F[q] }' "$LOG" 2>/dev/null
}
asks_in() {  # asks_in <project> <state> [noaudit]: questions in that state in <reports>/ASK_<OWNER>.md as
  # a|project|id|date|task|question (noaudit, 3.0.29: without the weekly audit's questions, which Flarmony settles)
  local f
  f="$(reports_dir "$1")/$ASK_FILE"
  [ -f "$f" ] || return 0
  awk -v p="$1" -v want="$2" -v na="${3:-}" "$ASK_AWK"'
    function flush() { if (QID != "" && QSTATE == want && !(na != "" && V["Audit"] != "")) printf "a|%s|%s|%s|%s|%s\n", p, QID, clean(QDATE), clean(QTASK), clean(question()); reset() }
    /^## / { flush(); if ($0 ~ /^## Q[0-9]+[ \t]/) heading($0); next }
    QID != "" { body($0) }
    END { flush() }' "$f"
}
asks_of() { asks_in "$1" open; }  # open questions (the reviewer and the menu bar count these)

asks_full() {  # asks_full <project>: open and replied questions with every field (Flarmony app), one A| record each
  local f
  f="$(reports_dir "$1")/$ASK_FILE"
  [ -f "$f" ] || return 0
  [ -r "$f" ] || { echo "E|$1|unreadable"; return 0; }   # there and not readable is not "no question" (3.0.143)
  local sf hrs
  sf="$(asks_seen_file "$1")"; [ -f "$sf" ] || sf=/dev/null
  hrs="$ASK_DEFAULT_HOURS"
  awk -v p="$1" -v sf="$sf" -v hrs="$hrs" "$ASK_AWK"'
    BEGIN { while ((getline l < sf) > 0) { i = index(l, "="); if (i > 1) SEEN[substr(l, 1, i - 1)] = substr(l, i + 1) } }
    # a pipe in the options stays one for the app (3.0.143: "read|write" was sent as "read/write"): as a broken bar
    function whole(s) { gsub(/\|/, "¦", s); return clean(s) }
    # field 17 (3.0.143): 1 when it came at once though its risk is not high (one of the questions Flarmony itself asks)
    # fields 15 and 16 (2.5.2): when it reached the owner ("-": held), and until when it is held (window, weekly cap)
    function flush(   r, d, at, sh, hd) {
      if (QID != "" && (QSTATE == "open" || QSTATE == "replied")) {
        r = risk(); d = clean(V["Default"]); at = "-"
        sh = ((QID ".shown") in SEEN) ? SEEN[QID ".shown"] : (((QID ".held") in SEEN) ? "-" : ((QID in SEEN) ? SEEN[QID] : "-"))
        hd = (sh == "-" && ((QID ".held") in SEEN)) ? SEEN[QID ".held"] : "-"
        if (QSTATE == "open" && r == "low" && d != "" && hrs + 0 > 0 && sh != "-") at = sh + hrs * 3600
        printf "A|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s%s\n", p, QID, clean(QDATE), clean(QTASK), QSTATE, clean(question()), clean(V["Why it matters"]), whole(V["Options"]), whole(V["Recommendation"]), clean(V["Answer"]), d, r, at, sh, hd, (((QID ".urgent") in SEEN) && r != "high") ? "|1" : ""
      }
      reset() }
    /^## / { flush(); if ($0 ~ /^## Q[0-9]+[ \t]/) heading($0); next }
    QID != "" { body($0) }
    END { flush() }' "$f"
}

ask_edit() {  # ask_edit <project> <Qn> answer|reopen|replied <text> <stamp> [<only from this state>] [<only over this answer>]: one question of the file, in
  # one whole write under its lock. answer: the owner's words are its answer, all of it (3.0.143: a second line of an older
  # answer stayed under the new one), and it is replied; reopen: open again, an answer that was there becomes the line
  # "**Earlier answer:** … <stamp>" under an empty "**Answer:**", so nobody reads it as the owner's (3.0.131); replied: only
  # its state. A heading with fewer fields gets them all: without the task field "replied" was read as the task (3.0.143)
  local p="$1" q="$2" f tmp rc
  f="$(reports_dir "$p")/$ASK_FILE"
  [ -f "$f" ] || die "no $f"
  file_lock "$f" || die "$f is being written by another answer (process $(cat "$f.lock/pid" 2>/dev/null)): try again"
  tmp="$(dirname "$f")/.$ASK_FILE.tmp.$$"
  AW_ID="$q" AW_DO="$3" AW_TEXT="$4" AW_STAMP="$5" AW_FROM="${6:-}" AW_OVER="${7:-}" awk "$ASK_AWK"'
    BEGIN { id = ENVIRON["AW_ID"]; act = ENVIRON["AW_DO"]; txt = ENVIRON["AW_TEXT"]; stamp = ENVIRON["AW_STAMP"]; from = ENVIRON["AW_FROM"]; over = ENVIRON["AW_OVER"] }
    function put() { if (act == "answer" && !done) print "**Answer:** " txt " " stamp; done = 1 }
    function keep() { if (old != "") print "**Earlier answer:** " old " " stamp; old = ""; cont = 0 }
    # two questions may have got one number: the one that still waits is meant; two that wait are nobody (4, 3.0.143)
    function which(   i, w) {
      if (!c) return 3
      for (i = 1; i <= c; i++) if (c == 1 || ST[i] != "answered") { at = i; w++ }
      if (w != 1) return 4
      # nor over an answer that stands there under a heading that says open (3.0.146: a default took its place)
      # nor over another answer than the one the card showed (3.0.146: one given in a chat meanwhile was replaced)
      if (over != "" && act == "answer" && AX[at] != over) return 5
      return (from != "" && (ST[at] != from || (act == "answer" && from == "open" && AN[at]))) ? 5 : 0 }
    function sofar() { if (QID == id && c) AX[c] = clean(V["Answer"]); if (AX[c] != "") AN[c] = 1 }
    NR == FNR { if ($0 ~ /^## /) { sofar(); reset(); if ($0 ~ /^## Q[0-9]+[ \t]/) { heading($0); if (QID == id) ST[++c] = QSTATE } }
      else if (QID == id) body($0); next }
    FNR == 1 { sofar(); reset(); bad = which(); if (bad) exit bad }
    /^## / {
      if (cont) keep()
      if (insec && act == "answer" && !done) { put(); print "" }
      insec = skip = 0
      if ($0 ~ /^## Q[0-9]+[ \t]/) {
        n = split(substr($0, 4), part, / · /)
        if (trim(part[1]) == id && ++k == at) {
          insec = 1; done = 0
          last = (n >= 4 || (n == 3 && isstate(part[3]))) ? n - 1 : n; h = "## " trim(part[1])
          for (i = 2; i <= last; i++) h = h " · " trim(part[i])
          for (; i <= 3; i++) h = h " · -"
          $0 = h " · " (act == "reopen" ? "open" : "replied")
        }
      }
      print; next }
    insec && (skip || cont) {
      if (fieldkey($0) == "" && trim($0) != "") { if (cont) old = (old == "" ? unlist($0) : old " " unlist($0)); next }
      if (cont) keep()
      skip = 0
    }
    insec && act != "replied" && fieldkey($0) == "Answer" {
      if (act == "answer") { put(); skip = 1 } else { old = FVAL; cont = 1; print "**Answer:**" }
      next }
    { print }
    END { if (bad) exit bad; if (!c) exit 3; if (cont) keep(); if (insec && act == "answer" && !done) put() }' "$f" "$f" > "$tmp"
  rc=$?
  if [ "$rc" != 0 ]; then
    rm -f "$tmp"; file_unlock "$f"
    case "$rc" in
      3) die "no question $q in $f" ;;
      4) die "$(tl "$q numarası $p projesinde birden çok soruda var: hangisi olduğu belli değil. Projenin reviewer'ı birine yeni numara versin" "$q is the number of more than one question of $p, so it is not clear which one is meant: its reviewer gives one of them a new number")" ;;
      5) die "$(tl "$q bu arada değişti (artık bekleyen hâliyle değil): cevap yazılmadı. Sayfa yenilenince soruya yeniden bak" "$q changed meanwhile (it is no longer $6): nothing was written. Look at the question again")" ;;
    esac
    die "could not write $f"
  fi
  mv "$tmp" "$f" || { rm -f "$tmp"; file_unlock "$f"; die "could not write $f"; }
  file_unlock "$f"
}
asks_answer() {  # asks_answer <project> <Qn> <text> [stamp] [via] [<only from this state>] [<only over this answer>]: an answer; the heading's state becomes "replied"
  # (one the owner did not write, a default or words from a message, never goes over an answer that came meanwhile; 3.0.143)
  local p="$1" q="$2" text="$3" stamp="${4:-}" via="${5:-app}" from="${6:-}"
  [ -n "$stamp" ] || stamp="($OWNER_NAME, $(fmt_local "$(now)") $TZ_LABEL)"
  case "$via" in default|message*) from=open ;; esac
  ask_edit "$p" "$q" answer "$text" "$stamp" "$from" "${7:-}"
  perm_rec_answer "$p" "$q" "$via" "$text" || die "$(tl "cevap dosyaya yazıldı ama izin kaydı yazılamadı ($STATE/guard/perms): cevabı bir daha gönder" "the answer is in the file, but the permission could not be kept ($STATE/guard/perms): send it once more")"
  # the log cannot be written now: the answer is still theirs (3.0.143: it was then shown as one a run had written)
  log_ev ASK-ANSWERED "project=$p q=$(clean "$q") via=$via" || kv_set "$(asks_seen_file "$p")" "$q.tracked" 1
  echo "ANSWERED $p $q"
}
asks_reopen() { ask_edit "$1" "$2" reopen "" "$3"; perm_rec_answer "$1" "$2" "" ""; }   # asks_reopen <project> <Qn> <stamp>: the question is open again
ask_kind() {  # ask_kind <project> <Qn>: "<state>|own" for a question Flarmony itself asked (a permission, an audit, a secret,
  # protected files), "<state>|-" for any other, nothing when the file has no such question
  local f
  f="$(reports_dir "$1")/$ASK_FILE"
  [ -f "$f" ] || return 0
  awk -v id="$2" "$ASK_AWK"'
    function flush(   o) {
      if (QID == id && !done) { o = (V["Audit"] != "" || V["Permission"] != "" || tolower(clean(V["Asked by"])) == "flarmony") ? "own" : "-"
        printf "%s|%s\n", QSTATE, o; done = 1 }
      reset() }
    /^## / { flush(); if ($0 ~ /^## Q[0-9]+[ \t]/) heading($0); next }
    QID != "" { body($0) }
    END { flush() }' "$f"
}
ask_fold() {  # ask_fold <answer>: its words in plain small letters, to be compared: Turkish letters as their Latin ones,
  # signs as spaces, any other letter as x. 3.0.140: with no locale "ş" and "ç" are two bytes that are no letters, so
  # "amaç" and "aşama" held the word "ama" (but), and an answer in capitals ("TAMAM") was no answer
  # the marks of decomposed letters go first (3.0.143: "eğer" as g + U+0306 was no "if" where the text is not composed)
  printf '%s' "$1" | LC_ALL=C sed -e $'s/\xcc[\x80-\xbf]//g; s/\xcd[\x80-\xaf]//g' -e 's/ı/i/g; s/İ/i/g; s/ş/s/g; s/Ş/s/g; s/ğ/g/g; s/Ğ/g/g; s/ü/u/g; s/Ü/u/g; s/ö/o/g; s/Ö/o/g; s/ç/c/g; s/Ç/c/g; s/â/a/g; s/î/i/g' \
    -e $'s/\xe2[\x80\x81]./ /g; s/\xc2./ /g' | LC_ALL=C tr 'A-Z\200-\377' 'a-zx'
}
plain_words() { ask_fold " $1 " | LC_ALL=C tr -cs 'a-z0-9' ' '; }   # plain_words <text>: only its words, a space before, between and after
told_in() {  # told_in <their message> <the answer to record> <the question's options>: it is what they said: its words stand in
  # the message, or it is the one option whose letter the message names (3.0.143: whatever a reviewer wrote became theirs)
  local m k o l x
  m="$(plain_words "$1")"; k="$(plain_words "$2")"; o="$(plain_words "$3")"
  [ -n "${k// /}" ] || return 1
  case "$m" in *"$k"*) return 0 ;; esac
  l="${k# }"; l="${l%% *}"
  case "$l" in [a-h]) ;; *) return 1 ;; esac
  case "$o" in *"$k"*) ;; *) return 1 ;; esac
  case "$m" in *" $l "*) ;; *) return 1 ;; esac
  for x in a b c d e f g h; do
    [ "$x" = "$l" ] && continue
    case "$o" in *" $x "*) case "$m" in *" $x "*) return 1 ;; esac ;; esac   # it names two of them: their words then
  done
  return 0
}
ask_unclear() {  # ask_unclear <project> <Qn> <the choices>: the owner answered a question of Flarmony's own (a permission, an
  # audit) and the answer names none of its choices ("neden?", "ver ama …"): the question is open again, its answer kept
  # as the earlier one with the reason (3.0.140: it stayed answered, nothing was done and nobody said so)
  local sf n
  ( asks_reopen "$1" "$2" "($(tl "Flarmony bu cevaptan seçimini çıkaramadı; soru yeniden açıldı, cevabın $3 ile başlasın" "Flarmony could not tell your choice from this answer; the question is open again, start your answer with $3"), $(fmt_local "$(now)") $TZ_LABEL)" ) > /dev/null 2>&1 || return 1
  sf="$(asks_seen_file "$1")"; n="$(now)"
  kv_set "$sf" "$2" "$n" "$2.shown" "$n" "$2.tracked" ""
  log_ev ASK-UNCLEAR "project=$1 q=$2"
}
not_from_a_run() {  # not_from_a_run <what> <said>: inside a Flarmony run (an executor, a local reviewer, Codex: FL_P is set for the
  # agent and all it starts) it is never the owner, however the command is spelled (3.0.9: python's subprocess, a=answer)
  [ -n "${FL_P:-}" ] || return 0
  local t; t="$(kv_get "$EXECS/$FL_P" task 2>/dev/null)"
  log_ev GUARD-BLOCK "project=$(clean "$FL_P") task=$(clean "${t:--}") tool=cli why=$1-from-a-run"
  die "$2: a run of $FL_P never does"
}
ask_owner_only() {  # ask_owner_only <what>: these are the owner's own acts: never a run's, and from a mounted view only for
  # what they said in a chat (--from-chat). Sets ASK_VIA (app|chat); "$@" after <what> are the command's words from $2 on
  not_from_a_run "asks-$1" "only $OWNER_NAME says whose decision it was (the Flarmony app or a chat)"
  ASK_VIA=app
  if [ "${2:-}" = --from-chat ]; then ASK_VIA=chat
  elif [ -n "${FLARMONY_MOUNT_ROOT:-}" ]; then
    die "only $OWNER_NAME says whose decision it was (from a mounted view only with --from-chat, when $OWNER_NAME said it in the chat)"
  fi
}

cmd_asks() {  # asks [project] | asks full [project] | asks budget <project> | asks answer <project> <Qn> <text…> |
  # asks confirm <project> <Qn> | asks reopen <project> <Qn>
  local p q
  case "${1:-}" in
    budget)
      # what a reviewer checks before it adds a question (architecture §9): shown this week of the cap, held, next window
      p="${2:-}"; need_proj "$p"
      local sf u h w
      sf="$(asks_seen_file "$p")"; u="$(ask_shown_this_week "$sf" "$(now)")"
      h="$(asks_full "$p" | awk -F'|' '$6 == "open" && $16 != "-"' | grep -c .)"
      w="$(ask_next_window "$(now)")"
      echo "B|$p|$u|$ASK_WEEKLY_MAX|$h|$w"
      if [ "$ASK_WEEKLY_MAX" -gt 0 ] && [ "$u" -ge "$ASK_WEEKLY_MAX" ]; then
        echo "FULL: $p has brought $u of $ASK_WEEKLY_MAX questions to $OWNER_NAME this week. Add a new one only if it is high risk; otherwise decide from ${DECISIONS_FILE%.md} (precedent) or leave the item waiting: (waits: next week)."
      else
        [ "$ASK_WEEKLY_MAX" -gt 0 ] && w="$u of $ASK_WEEKLY_MAX this week|$w" || w="$u this week, no weekly cap|$w"
        echo "OK: ${w%|*}; a new low or medium risk question reaches $OWNER_NAME at $(fmt_local "${w##*|}") $TZ_LABEL, high risk at once."
      fi
      return 0 ;;
    full)
      if [ -n "${2:-}" ]; then need_proj "$2"; asks_full "$2"; return 0; fi
      for p in $(proj_names); do asks_full "$p"; done
      return 0 ;;
    answer)
      # from a mounted view only with --from-chat: The owner answering in a Claude chat (the digest's session); a reviewer
      # never answers its own questions
      local via=app stamp="" was="" over=""
      not_from_a_run asks-answer "only $OWNER_NAME answers these questions (the Flarmony app or a chat)"
      if [ "${2:-}" = --from-chat ]; then
        via=chat; stamp="($OWNER_NAME, $(tl sohbetten "from a chat"), $(fmt_local "$(now)") $TZ_LABEL)"; shift
      elif [ -n "${FLARMONY_MOUNT_ROOT:-}" ]; then
        die "only $OWNER_NAME answers questions (from a mounted view only with --from-chat, when $OWNER_NAME wrote the answer in the chat)"
      fi
      # what the app showed when the owner wrote it (3.0.143): an answer that came meanwhile (a chat) is not written over
      if [ "${2:-}" = --was ]; then was="${3:-}"; shift 2; case "$was" in open|replied) ;; *) die "bad --was (open or replied)" ;; esac; fi
      if [ "${2:-}" = --over ]; then over="${3:-}"; shift 2; fi   # the answer the app showed (3.0.146)
      p="${2:-}"; need_proj "$p"
      [ -n "${3:-}" ] && [ -n "${4:-}" ] || die "usage: flarmony asks answer [--from-chat] [--was open|replied] <project> <Qn> <text>"
      q="$(printf '%s' "$3" | tr q Q)"; shift 3
      asks_answer "$p" "$q" "$(text_nfc "$*" | tr '\r\n' '  ')" "$stamp" "$via" "$was" "$over"
      return $? ;;
    confirm|reopen)
      # 3.0.131 (the owner, 30 Dec 2026: "Cevap benim" says nothing; the button is who decided, with the tool's name): an
      # answer that did not come through Flarmony is the owner's when they say so (confirm: the reviewer then applies
      # it), or a run's (reopen: the question is open again and the owner answers it themself)
      local sub="$1" sf v w
      ask_owner_only "$sub" ${2+"$2"}
      [ "$ASK_VIA" = chat ] && shift
      p="${2:-}"; need_proj "$p"
      [ -n "${3:-}" ] || die "usage: flarmony asks $sub [--from-chat] <project> <Qn>"
      q="$(printf '%s' "$3" | tr q Q)"
      case "$q" in Q[0-9]*) ;; *) die "usage: flarmony asks $sub [--from-chat] <project> <Qn>" ;; esac
      case "${q#Q}" in *[!0-9]*) die "usage: flarmony asks $sub [--from-chat] <project> <Qn>" ;; esac
      sf="$(asks_seen_file "$p")"; v="$(kv_get "$sf" "$q.tracked" 2>/dev/null)"
      case "$v" in untracked:*|old) ;; *) die "$q of $p has no answer whose owner is in doubt" ;; esac
      w="$(kv_get "$sf" "$q.by" 2>/dev/null)"; [ -n "$w" ] || w="$(ask_writer_default "$p")"
      if [ "$sub" = confirm ]; then
        # an answer written under a heading that still says open (3.0.143: the card went away and no reviewer ever got it)
        v="$(ask_kind "$p" "$q")"; if [ "${v%%|*}" = open ]; then ask_edit "$p" "$q" replied "" "" open; fi
        # a permission's answer is applied from its own record (3.0.146: a confirmed one never was)
        perm_rec_answer "$p" "$q" "$ASK_VIA" "$(perm_question_line "$p" "$q" Answer)" || die "could not write $STATE/guard/perms: try again"
        kv_set "$sf" "$q.tracked" 1 || die "could not write $sf: try again"
        log_ev ASK-ANSWER-CONFIRMED "project=$p q=$q via=$ASK_VIA"
        echo "CONFIRMED $p $q"
        return 0
      fi
      asks_reopen "$p" "$q" "($(tl "bunu bir çalışma yazdı, $OWNER_NAME değil; soru yeniden açıldı" "a run wrote this, not $OWNER_NAME; the question was opened again"), $(fmt_local "$(now)") $TZ_LABEL)"
      # seen from now on: only an answer that comes after this is theirs; shown now, so no default answers it at once
      v="$(now)"
      kv_set "$sf" "$q" "$v" "$q.shown" "$v" "$q.tracked" "" "$q.reopened" "$v" || die "$q is open again, but $sf could not be written: do it once more"
      log_ev ASK-REOPENED "project=$p q=$q via=$ASK_VIA by=$(clean "$w")"
      echo "REOPENED $p $q"
      return 0 ;;
  esac
  if [ -n "${1:-}" ]; then need_proj "$1"; asks_of "$1"; return 0; fi
  for p in $(proj_names); do asks_of "$p"; done
}

# ---------------------------------------------------------------------------------------------------- messages

# The owner writes to a project's reviewer from the Flarmony app ("Where are we?"). The message goes to <reports>/INBOX.md
# as "## M<n> · <YYYY-MM-DD HH:MM> · open" with "**<OWNER_NAME>:** …" and an empty "**Reply:**". A reviewer run marks it
# "read", acts on it like an answer, writes its reply and marks it "answered". With the scheduled task's API trigger
# set up (reviewer fire-setup), sending a message also starts the reviewer at once instead of at its next hour.

inbox_file() { printf '%s/INBOX.md' "$(reports_dir "$1")"; }

msgs_full() {  # msgs_full <project>: M|project|id|time|state|owner's text|reply, oldest first; lines inside a text joined by \n
  local f
  f="$(inbox_file "$1")"
  [ -f "$f" ] || return 0
  awk -v p="$1" '
    function c(s) {
      gsub(/\|/, "/", s); gsub(/\r/, "", s); sub(/^[ \t]+/, "", s)
      while (substr(s, 1, 2) == "\\n") { s = substr(s, 3); sub(/^[ \t]+/, "", s) }
      while (1) { sub(/[ \t]+$/, "", s); if (length(s) >= 2 && substr(s, length(s) - 1) == "\\n") s = substr(s, 1, length(s) - 2); else break }
      return s }
    # a backslash and an n that someone wrote are not a line end (3.0.143: C:\new became two lines): a zero-width space keeps them apart
    function lit(s) { gsub(/\\n/, "\\\342\200\213n", s); return s }
    function flush() {
      if (id != "") printf "M|%s|%s|%s|%s|%s|%s\n", p, id, tm, st, c(v["owner"]), c(v["Reply"])
      id = ""; cur = ""; split("", v) }
    /^## / {
      flush()
      if ($0 ~ /^## M[0-9]+ /) {
        n = split(substr($0, 4), part, / · /)
        id = part[1]; tm = (n >= 3 ? part[2] : ""); st = (n >= 2 ? tolower(part[n]) : "open")
        gsub(/[ \t\r]+$/, "", st)
      }
      next }
    id == "" { next }
    # the first field is the words of the owner, under the name they had then (3.0.143: a changed OWNER_NAME hid the older ones)
    /^\*\*Reply:\*\*/ || (cur == "" && /^\*\*[^*]+:\*\*/) {
      k = (/^\*\*Reply:\*\*/ ? "Reply" : "owner")
      t = $0; sub(/^\*\*[^*]+:\*\* */, "", t)
      cur = k; v[k] = lit(t); next }
    cur != "" { v[cur] = v[cur] "\\n" lit($0) }
    END { flush() }' "$f"
}
msgs_ids() {  # msgs_ids <project> <state>: the ids in that state, comma-separated
  msgs_full "$1" | awk -F'|' -v want="$2" '$5 == want { printf "%s%s", (c++ ? "," : ""), $3 }'
}

msg_add() {  # msg_add <project> <text>: a new message from the owner, state "open"
  # under the lock a reply is written with (3.0.139: a reply saved in the same moment put its older copy over the message,
  # and two messages at once could get one number)
  local p="$1" text="$2" f n id
  f="$(inbox_file "$p")"
  [ -d "$(dirname "$f")" ] || die "no reports folder for $p yet: $(dirname "$f")"
  # an inbox that cannot be read has no last number (3.0.143: the next message was M1 again)
  [ ! -e "$f" ] || [ -r "$f" ] || die "cannot read $f: the message was not written"
  file_lock "$f" || die "$(tl "mesaj yazılamadı: gelen kutusunu şu an başka bir işlem yazıyor; biraz sonra yeniden gönder" "the message was not written: another process is writing the inbox; send it again in a moment")"
  n="$(msgs_full "$p" | awk -F'|' '{ x = substr($3, 2) + 0; if (x > m) m = x } END { print m + 0 }')"
  id="M$(( n + 1 ))"
  if [ ! -f "$f" ]; then
    printf '%s\n\n%s\n' "# Messages from $OWNER_NAME" \
      "Written by the Flarmony app. States: open ($OWNER_NAME wrote it) → read (a reviewer run took it in) → answered (its reply is below it)." > "$f"
  fi
  n="$(now)"
  printf '\n## %s · %s %s · open\n**%s:** %s\n**Reply:**\n' "$id" "$(fmt_day "$n")" "$(fmt_local "$n" | cut -c7-)" "$OWNER_NAME" "$text" >> "$f" \
    || { file_unlock "$f"; die "could not write $f"; }
  file_unlock "$f"
  log_ev MSG-ADDED "project=$p id=$id"
  echo "ADDED|$id"
}

# A reviewer writes its reply with `msg reply <project> <Mn>` (the text on stdin), found by the message's id. 3.0.66,
# a field case (3 Dec 2026): a reviewer's python looked for the owner's line to put the reply under it; the app had written
# their words decomposed (ü as u + U+0308), nothing matched, the heading still became "answered" and the reply stayed
# empty, with no error anywhere. A reply that did not land is caught when the run ends (msgs_reply_check).
# shellcheck disable=SC2016  # an awk program: its $0 is awk's
MSG_AWK='
  function put(  i, l) {
    for (i = 1; i <= nl; i++) {
      l = line[i]
      if (l ~ /^## / || index(l, "**" own ":**") == 1 || l ~ /^\*\*Reply:\*\*/) l = " " l   # a line of the reply never starts a message or a field
      print (i == 1 ? "**Reply:** " l : l)
    }
    done = 1 }
  BEGIN { id = ENVIRON["MW_ID"]; st = ENVIRON["MW_STATE"]; rep = (ENVIRON["MW_REPLY"] == "1"); own = ENVIRON["MW_OWNER"]
    nl = split(ENVIRON["MW_TEXT"], line, "\n") }
  /^## / {
    if (insec && rep && !done) put()
    if (insec && skip) print ""
    insec = 0; skip = 0
    if ($0 ~ /^## M[0-9]+ /) {
      k = split(substr($0, 4), part, / · /)
      if (part[1] == id) {
        insec = 1; found = 1; done = 0; h = "## " part[1]
        for (i = 2; i < k; i++) h = h " · " part[i]
        $0 = h " · " st
      }
    }
    print; next }
  insec && rep && /^\*\*Reply:\*\*/ { put(); skip = 1; next }
  insec && skip { next }
  { print }
  END { if (insec && rep && !done) put(); if (!found) exit 3 }'

msg_write() {  # msg_write <project> <Mn> <state> [reply]: the heading's state, and with a reply its "**Reply:**" lines
  local p="$1" id="$2" st="$3" rep=0 f tmp rc
  [ $# -ge 4 ] && rep=1
  f="$(inbox_file "$p")"
  [ -f "$f" ] || die "no $f"
  file_lock "$f" || die "$f is being written by another reply (process $(cat "$f.lock/pid" 2>/dev/null)): try again"
  tmp="$(dirname "$f")/.INBOX.md.tmp.$$"
  MW_ID="$id" MW_STATE="$st" MW_REPLY="$rep" MW_OWNER="$OWNER_NAME" MW_TEXT="${4:-}" awk "$MSG_AWK" "$f" > "$tmp"
  rc=$?
  if [ "$rc" != 0 ]; then
    rm -f "$tmp"; file_unlock "$f"
    [ "$rc" = 3 ] && die "no message $id in $f"
    die "could not write $f"
  fi
  mv "$tmp" "$f" || { rm -f "$tmp"; file_unlock "$f"; die "could not write $f"; }
  file_unlock "$f"
}

msg_reply() {  # msg_reply <project> <Mn> <text>: the reply, the state "answered", and a check that it is in the file
  local p="$1" id="$2" text="$3"
  msg_write "$p" "$id" answered "$text"
  msgs_full "$p" | awk -F'|' -v id="$id" '$3 == id && $5 == "answered" && $7 != "" { ok = 1 } END { exit !ok }' \
    || die "the reply to $id is not in $(inbox_file "$p") after writing it"
  log_ev MSG-REPLIED "project=$p id=$id"
  echo "REPLIED|$id"
}

msgs_noreply() {  # msgs_noreply <project> [state…]: ids of messages taken in (read; or the states named) with no reply
  local p="$1"; shift
  msgs_full "$p" | awk -F'|' -v sts=" ${*:-read} " 'index(sts, " " $5 " ") && $7 == "" { printf "%s%s", (c++ ? "," : ""), $3 }'
}

msgs_reply_check() {  # msgs_reply_check <project>: a reviewer run ended (reviewer end, or the local run's process);
  # a message it took in ("read") or marked "answered" with no reply goes back to "read" and the reviewer starts again
  # for it, once; when that run leaves it without a reply too it becomes "noreply" and the app says so. Once per run
  local p="$1" cf run id v c
  [ -f "$(inbox_file "$p")" ] || return 0
  cf="$(fire_conf "$p")"; run="$STATE/reviewer/$p"
  run="$(kv_get "$run" day 2>/dev/null)/$(kv_get "$run" count 2>/dev/null)/$(kv_get "$run" started 2>/dev/null)"
  for id in $(msgs_noreply "$p" read answered | tr ',' ' '); do
    v="$(kv_get "$cf" "noreply_$id" 2>/dev/null)"; c="${v%%:*}"; is_num "$c" || c=0
    [ "${v#*:}" = "$run" ] && continue
    mkdir -p "$STATE/reviewer"
    if [ "$c" = 0 ]; then
      ( msg_write "$p" "$id" read ) > /dev/null 2>&1 || continue
      kv_set "$cf" "noreply_$id" "1:$run" pending 1 || continue   # both or neither: the next look tries again (3.0.143)
      log_ev MSG-REPLY-MISSING "project=$p id=$id action=retry"
    else
      ( msg_write "$p" "$id" noreply ) > /dev/null 2>&1 || continue
      kv_set "$cf" "noreply_$id" "2:$run" || continue
      log_ev MSG-REPLY-MISSING "project=$p id=$id action=gave-up"
    fi
  done
  return 0
}

fire_conf() { printf '%s/reviewer/%s.fire' "$STATE" "$1"; }
secrets_dir() {  # where the fire tokens live (0600 files, never in a mounted folder); cc-sched's folder until migrate
  local d="${FLARMONY_SECRETS:-$(plat_secrets_dir)}"
  if [ -z "${FLARMONY_SECRETS:-}" ] && [ ! -d "$d" ] && [ -d "$(plat_secrets_dir_old)" ]; then
    d="$(plat_secrets_dir_old)"
  fi
  printf '%s' "$d"
}
fire_token_file() { printf '%s/fire_%s.token' "$(secrets_dir)" "$1"; }
fire_ready() { local u; kv_get_v u "$STATE/reviewer/$1.fire" url; [ -n "$u" ] && [ -s "$(fire_token_file "$1")" ]; }   # fire_conf
# the reviewer can be started now: its API trigger is set, or it runs on this Mac (2.7.1: dispatch starts it at once)
can_fire() { local r; fire_ready "$1" && return 0; kv_get_v r "$STATE/projset/$1" runner; [ "$r" = local ]; }   # reviewer_runner local

reviewer_busy() {  # reviewer_busy <project>: a reviewer run started, has not ended, and is younger than REVIEWER_BUSY_SEC
  local f="$STATE/reviewer/$1" s e tn d
  kv_get_v s "$f" started; kv_get_v e "$f" ended
  is_num "$s" || return 1
  is_num "$e" && [ "$e" -ge "$s" ] && return 1
  now_v tn; d=$(( tn - s ))
  [ "$d" -lt "$REVIEWER_BUSY_SEC" ] && [ "$d" -gt -600 ]   # a start hours ahead: the clock was set back, not a run (3.0.143)
}

fire_unsaved() {  # what the app is told when the wish could not be written down (3.0.143: it said "at its next chance", and nothing came)
  printf 'FIRE-FAILED|-|%s\n' "$(tl "istek kaydedilemedi: Flarmony klasörüne yazılamıyor" "the request could not be saved: Flarmony's folder cannot be written")"
}
reviewer_fire() {  # reviewer_fire <project>: start the project's scheduled reviewer now (its API trigger)
  local p="$1" cf url tok out code body sess last n
  cf="$(fire_conf "$p")"; n="$(now)"
  can_fire "$p" || { echo "NOT-SET"; return 2; }
  if reviewer_busy "$p"; then kv_set "$cf" pending 1 || { fire_unsaved; return 1; }; echo "PENDING|busy"; return 0; fi
  last="$(kv_get "$cf" fired)"
  if is_num "$last" && [ $(( n - last )) -lt 120 ] && [ $(( last - n )) -lt 120 ]; then
    kv_set "$cf" pending 1 || { fire_unsaved; return 1; }; echo "PENDING|just-fired"; return 0; fi
  if [ "$(reviewer_runner "$p")" = local ]; then
    mkdir -p "$STATE/reviewer"; [ -f "$(reviewer_local_file "$p")" ] || : > "$(reviewer_local_file "$p")"
    { kv_set "$(reviewer_local_file "$p")" asap 1 && kv_set "$cf" fired "$n" pending ""; } || { fire_unsaved; return 1; }
    log_ev REVIEWER-FIRED "project=$p runner=local"
    # 3.0.125 (the owner, 13 Dec: the app said "started now" and the reviewer began 100 s later, at the next dispatch):
    # started here at once; "local-next" when something holds it (a limit, the network, a halt, its mode), and the
    # dispatch starts it when that clears
    if reviewer_local_now "$p"; then echo "FIRED|local"; else echo "FIRED|local-next"; fi
    return 0
  fi
  url="$(kv_get "$cf" url)"; tok="$(head -n 1 "$(fire_token_file "$p")" | tr -d ' \t\r\n')"
  # the token goes through curl's config on stdin, never on a command line
  out="$(printf 'header = "Authorization: Bearer %s"\n' "$tok" | "${FLARMONY_CURL:-curl}" -sS -m 30 -K - -X POST "$url" \
    -H "anthropic-beta: $FIRE_BETA" -H "anthropic-version: 2023-06-01" -H "Content-Type: application/json" \
    -d '{"text": "Flarmony started this run because something waits for this reviewer: a finished task, a failed test gate, '"$OWNER_NAME"''"'"'s answer or a message in INBOX.md. Act on the files as your prompt says."}' \
    -w '\n%{http_code}' 2>&1)"
  code="$(printf '%s\n' "$out" | tail -n 1)"; body="$(printf '%s\n' "$out" | sed '$d' | tr '\r\n' '  ')"
  case "$code" in
    200|201|202)
      sess="$(printf '%s' "$body" | sed -n 's/.*"claude_code_session_url"[ ]*:[ ]*"\([^"]*\)".*/\1/p')"
      kv_set "$cf" fired "$n" pending ""
      log_ev REVIEWER-FIRED "project=$p"
      echo "FIRED|${sess:--}" ;;
    *)
      kv_set "$cf" pending ""
      log_ev REVIEWER-FIRE-FAILED "project=$p http=$(clean "$code")"
      echo "FIRE-FAILED|$code|$(printf '%s' "$body" | tr '|' '/' | cut_text 200)"
      return 1 ;;
  esac
}

fire_setup() {  # fire_setup <project> <fire url> (token on stdin) | fire_setup <project> --remove
  local p="$1" url="${2:-}" tf tok d old
  tf="$(fire_token_file "$p")"
  if [ "$url" = --remove ]; then
    rm -f "$tf" 2> /dev/null; [ ! -e "$tf" ] || die "cannot delete $tf: the instant start is still set"
    kv_must "$(fire_conf "$p")" url ""
    echo "FIRE-REMOVED $p"; return 0
  fi
  case "$url" in
    https://api.anthropic.com/v1/claude_code/routines/trig_*/fire) ;;
    *) die "the Fire URL looks like https://api.anthropic.com/v1/claude_code/routines/trig_…/fire" ;;
  esac
  case "$url" in *[!A-Za-z0-9:/._-]*) die "unexpected characters in the Fire URL" ;; esac
  IFS= read -r tok || true
  tok="$(printf '%s' "$tok" | tr -d ' \t\r\n')"
  [ -n "$tok" ] || die "no token on stdin"
  case "$tok" in *[!A-Za-z0-9_-]*) die "unexpected characters in the token" ;; esac
  d="$(dirname "$tf")"
  if ! { mkdir -p "$d" && chmod 700 "$d"; }; then die "cannot write $d"; fi
  # the new pair or the old one, never one of each (3.0.143)
  if ! { ( umask 077; printf '%s\n' "$tok" > "$tf.new.$$" ) 2> /dev/null && chmod 600 "$tf.new.$$" && [ "$(cat "$tf.new.$$")" = "$tok" ]; }; then
    rm -f "$tf.new.$$"; die "cannot write $tf"; fi
  mkdir -p "$STATE/reviewer"; old="$(kv_get "$(fire_conf "$p")" url 2> /dev/null)"
  kv_set "$(fire_conf "$p")" url "$url" || { rm -f "$tf.new.$$"; die "cannot write $(fire_conf "$p")"; }
  mv "$tf.new.$$" "$tf" || { rm -f "$tf.new.$$"; kv_set "$(fire_conf "$p")" url "$old"; die "cannot write $tf"; }
  log_ev REVIEWER-FIRE-SETUP "project=$p"
  echo "FIRE-SET $p"
}

cmd_msg() {  # msg add <project> <text…> | msg read <project> <Mn>… | msg reply <project> <Mn> (text on stdin) | msg answers <project> <Mn> <Qn> <text…> |
  # msg list <project>
  local sub="${1:-}" p="${2:-}" text r id
  need_proj "$p"
  case "$sub" in
    add)
      not_from_a_run msg-add "only $OWNER_NAME writes messages to a reviewer"   # (3.0.143)
      [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "only $OWNER_NAME writes messages (not from a mounted view)"
      shift 2
      text="$(text_nfc "$*" | tr '\r\n' '  ' | sed 's/^ *//; s/ *$//')"   # composed letters (3.0.66)
      [ -n "$text" ] || die "usage: flarmony msg add <project> <text>"
      msg_add "$p" "$text" || return 1
      r="$(reviewer_fire "$p")"; echo "$r"
      return 0 ;;
    read)
      # a message the reviewer takes in, under the inbox's lock (3.0.143: edited by hand, a message that came in the
      # same moment was lost)
      shift 2; [ $# -gt 0 ] || die "usage: flarmony msg read <project> <Mn> [<Mn> …]"
      for id in $(printf '%s' "$*" | tr 'm,' 'M '); do
        r="$(msgs_full "$p" | awk -F'|' -v id="$id" '$3 == id { print $5; exit }')"
        case "$r" in
          open) msg_write "$p" "$id" read; echo "READ|$id" ;;
          read) echo "READ|$id" ;;
          "") die "no message $id in $(inbox_file "$p")" ;;
          *) die "$id is $r: nothing to take in" ;;
        esac
      done ;;
    reply)
      # the reviewer's reply, by the message's id (3.0.66): from its run or a mounted view; the text on stdin, never
      # on the command line (quotes, several lines)
      id="$(printf '%s' "${3:-}" | tr m M)"
      case "$id" in M[0-9]*) ;; *) die "usage: flarmony msg reply <project> <Mn> < reply (the text on stdin)" ;; esac
      case "${id#M}" in *[!0-9]*) die "usage: flarmony msg reply <project> <Mn> < reply (the text on stdin)" ;; esac
      [ $# -le 3 ] || die "the reply goes on stdin, not on the command line: flarmony msg reply $p $id <<'EOF' … EOF"
      [ -t 0 ] && die "the reply goes on stdin: flarmony msg reply $p $id <<'EOF' … EOF"
      text="$(plat_nfc | tr -d '\r' | sed 's/[[:blank:]]*$//' | awk 'NF { f = 1 } f')"
      [ -n "$(printf '%s' "$text" | tr -d ' \t\n')" ] || die "empty reply: write what this run did about $id"
      msg_reply "$p" "$id" "$text" ;;
    answers)
      # 3.0.131: what the owner decided in a message to the reviewer settles an open question — recorded by the
      # reviewer that reads the message (its run here, or a mounted view), never by a task's run. Before this a
      # reviewer could only close such a question by hand (the guard keeps every run from "asks answer", as it
      # should), and the owner was then told that their own decision was not theirs. The message must have come
      # through Flarmony (MSG-ADDED) after the question did, and the question is not one Flarmony itself asked.
      local q k mt seen
      id="$(printf '%s' "${3:-}" | tr m M)"; q="$(printf '%s' "${4:-}" | tr q Q)"
      case "$id" in M[0-9]*) ;; *) die "usage: flarmony msg answers <project> <Mn> <Qn> <the owner's words>" ;; esac
      case "${id#M}" in *[!0-9]*) die "usage: flarmony msg answers <project> <Mn> <Qn> <the owner's words>" ;; esac
      case "$q" in Q[0-9]*) ;; *) die "usage: flarmony msg answers <project> <Mn> <Qn> <the owner's words>" ;; esac
      case "${q#Q}" in *[!0-9]*) die "usage: flarmony msg answers <project> <Mn> <Qn> <the owner's words>" ;; esac
      [ -n "${5:-}" ] || die "usage: flarmony msg answers <project> <Mn> <Qn> <the owner's words>"
      shift 4
      if [ -n "${FL_P:-}" ]; then
        case "${FL_PR:-}" in */reviewer.prompt) k=reviewer ;; *) k=other ;; esac
        if [ "$k" != reviewer ] || [ -n "${FL_PROMPT_FILE:-}${FL_OUT:-}" ] || [ "$FL_P" != "$p" ]; then
          k="$(kv_get "$EXECS/$FL_P" task 2>/dev/null)"; log_ev GUARD-BLOCK "project=$(clean "$FL_P") task=$(clean "${k:--}") tool=cli why=msg-answers-from-a-run"
          die "only the reviewer of $p records what $OWNER_NAME decided in a message to it: this run never does"
        fi
      fi
      msgs_full "$p" | grep -q "^M|$p|$id|" || die "no message $id in $(inbox_file "$p")"
      mt=/dev/null; [ -r "$LOG.old" ] && mt="$LOG.old"   # an older one's line was rotated out (3.0.143)
      mt="$(awk -v pat=" MSG-ADDED project=$p id=$id" 'index($0 " ", pat " ") { t = substr($2, 3) } END { print t }' "$mt" "$LOG" 2>/dev/null)"
      is_num "$mt" || die "$id was not written through Flarmony (the app): its words are not taken as $OWNER_NAME's answer. Leave $q as it is and say so in your reply; $OWNER_NAME answers it in the app or a chat"
      k="$(ask_kind "$p" "$q")"
      [ -n "$k" ] || die "no question $q in $(reports_dir "$p")/$ASK_FILE"
      [ "${k#*|}" = own ] && die "$q is Flarmony's own question (a permission, an audit, a secret or protected files): only $OWNER_NAME's answer in the app or a chat settles it"
      [ "${k%%|*}" = open ] || die "$q is not open (${k%%|*}): nothing to record"
      seen="$(kv_get "$(asks_seen_file "$p")" "$q" 2>/dev/null)"
      # a question Flarmony has not seen yet came just now, after the message (3.0.143: it was taken as answered by it)
      is_num "$seen" || die "$q is newer than $id: it cannot answer it. Leave it open; $OWNER_NAME answers it in the app or a chat"
      [ "$mt" -ge "$seen" ] || die "$id is older than $q: it cannot answer it"
      told_in "$(msgs_full "$p" | awk -F'|' -v id="$id" '$3 == id { print $6; exit }')" "$*" "$(asks_full "$p" | awk -F'|' -v q="$q" '$3 == q { print $9; exit }')" \
        || die "these are not $OWNER_NAME's words in $id: copy the part of the message that answers $q, as it stands there (or the one option whose letter it names)"
      asks_answer "$p" "$q" "$(text_nfc "$*" | tr '\r\n' '  ')" "($OWNER_NAME, $(tl "$id mesajından" "from message $id"), $(fmt_local "$(now)") $TZ_LABEL)" "message m=$id" ;;
    list) msgs_full "$p" ;;
    *) die "usage: flarmony msg add <project> <text> | msg read <project> <Mn> | msg reply <project> <Mn> (text on stdin) | msg answers <project> <Mn> <Qn> <text> | msg list <project>" ;;
  esac
}
