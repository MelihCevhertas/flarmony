# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). gates.

# ---- protected files: a task that changed one becomes a question

protected_patterns() {  # one glob per line: rollout/<p>/protected.txt, else migrations; and always the secret files
  # (3.0.43: a project's own protected.txt replaced the secret files too, and a script writing .env got through)
  local f="$CONF_DIR/rollout/$1/protected.txt" pat
  # (3.0.146: a line end of Windows is no part of a rule; a list that is there and cannot be read protects everything)
  if [ -f "$f" ] && [ ! -r "$f" ]; then printf '*\n'
  elif [ -f "$f" ]; then sed $'s/\r$//' "$f" | grep -v '^[[:space:]]*\(#\|$\)'; else printf '%s\n' '*migrations/*'; fi
  printf '%s\n' "$CI_PROTECTED"   # 3.0.60: the CI workflows, in every project (written only when a prompt names them)
  set -f; for pat in $GUARD_BLOCK_PATTERNS; do printf '%s\n' "$pat"; done; set +f
}

CI_PROTECTED='.github/workflows/*'   # protected for the guard and the sandbox, but no question after the commit
protected_match() {  # protected_match <project> <path in the project>: prints the protected pattern it matches, else fails
  # (3.0.37: on a disk that ignores case, DB/Migrations/x.sql is db/migrations/x.sql)
  local pat fp r
  r="$(fold_case "$2")"
  while IFS= read -r pat; do
    [ -n "$pat" ] || continue
    fp="$(fold_case "$pat")"
    # shellcheck disable=SC2254
    case "$r" in $fp) printf '%s' "$pat"; return 0 ;; esac
    # shellcheck disable=SC2254  # the file name too, as the guard does (credentials, secrets.yaml at any depth)
    case "${r##*/}" in $fp) printf '%s' "$pat"; return 0 ;; esac
  done <<EOF
$(protected_patterns "$1")
EOF
  return 1
}
task_protected() {  # task_protected <project>: the globs the current task's prompt declares ("Protected: a, b" in its first 15 lines)
  local rd t f
  rd="$(reports_dir "$1")"; t="$(kv_get "$EXECS/$1" task 2>/dev/null)"
  f="$rd/prompt_$t.taken.md"; { [ -n "$t" ] && [ -f "$f" ]; } || f="$rd/next_prompt.md"
  [ -f "$f" ] || return 0
  head -n 15 "$f" | sed -n 's/^Protected:[[:space:]]*//p' | tr ',' '\n' | tr -d '`\r' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s#^\(\./\)*##' | grep -v '^$'
}
protected_undeclared() {  # protected_undeclared <project> <path in the project>: why a write there is blocked, else nothing
  # 3.0.3 (the owner, 27 Nov 2026, S1): a protected file is written only in a task whose prompt names it on a
  # "Protected:" line; the question after the commit still comes (protected_check)
  local p="$1" rel="$2" pat d r
  pat="$(protected_match "$p" "$rel")" || return 0
  r="$(fold_case "$rel")"
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    d="$(fold_case "$d")"
    # shellcheck disable=SC2254
    case "$r" in $d) return 0 ;; esac
  done <<EOF
$(task_protected "$p")
EOF
  echo "$rel is a protected file (pattern $pat) and this task's prompt has no \"Protected: $rel\" line: executors change protected files only in tasks written for that"
}
protected_check() {  # protected_check <project> <task> <from sha> <to sha>: a question for the owner when protected files changed
  local p="$1" id="$2" a="$3" b="$4" dir hits="" f pat
  dir="$(proj_path "$p")"
  { [ -n "$a" ] && [ -n "$b" ] && [ "$a" != "$b" ]; } || return 0
  # -z: each name as it is on disk; a renamed file is its old name too (3.0.146: a name with a space or a Turkish letter,
  # and the old name of a moved one, were not seen)
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    pat="$(protected_match "$p" "$f")" || continue
    [ "$pat" = "$CI_PROTECTED" ] && continue   # a workflow its prompt named (the guard saw to that): no question
    hits="$hits${hits:+,}$f"
  done <<EOF_PC
$(git -C "$dir" diff --no-renames --name-only -z "$a" "$b" 2>/dev/null | tr '\000' '\n')
EOF_PC
  [ -n "$hits" ] || return 0
  hits="$(printf '%s' "$hits" | cut_text 300)"
  log_ev PROTECTED "project=$p task=$id files=$(clean "$(printf '%s' "$hits" | tr ',' '+')")"
  ASKS_PEND=1 asks_add "$p" "$id" "$(tl "$id görevi korunan dosyaları değiştirdi ($hits). Değişiklik kalsın mı?" "Task $id changed protected files ($hits). Keep the change?")" \
    "$(tl "Flarmony, $a ile $b arasında korunan listedeki (migration, gizli bilgi, anahtar) dosyalarda değişiklik buldu." "Flarmony found changes between $a and $b in files on the protected list (migrations, secrets, keys).")" \
    "$(tl "A) Kalsın B) Geri alınsın (reviewer bir geri alma görevi yazar)" "A) Keep it B) Revert it (the reviewer writes a revert task)")" "$(tl "Önce farka bak: git -C $dir diff $a $b" "Look at the diff first: git -C $dir diff $a $b")" high
}

# ---- secrets in a task's commits (2.5.3): the added lines of from..to are scanned for keys and tokens. A hit is a
# high-risk question for the owner at once (revert and rotate the key, or a false alarm). Built-in patterns only (no
# gitleaks); it runs after the task's commits, so it reports a leak; a push during the run is checked by the guard
# (push_secrets, 3.0.33). Since 3.0.35 every commit's own patch is read too, not only the net diff.
# SendGrid: "SG." and 16 or more key characters (3.0.32: with its second part, SG[.]…{16,}[.]…{16,}, mawk 1.3.4 —
# Debian's and Ubuntu's awk — matched nothing, and a SendGrid key went through the gate there)
SECRET_RE='sk-ant-[A-Za-z0-9_-]{20,}|ghp_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|xox[baprs]-[A-Za-z0-9-]{10,}|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY-----|sb_secret_[A-Za-z0-9_-]{16,}|sk_live_[A-Za-z0-9]{16,}|AIza[0-9A-Za-z_-]{35}|sbp_[A-Za-z0-9]{30,}|sk-proj-[A-Za-z0-9_-]{20,}|rk_live_[A-Za-z0-9]{16,}|SG[.][A-Za-z0-9_-]{16,}|glpat-[A-Za-z0-9_-]{20,}'
secret_hits() {  # secret_hits <dir> <from> <to>: "file:kind" per hit (never the secret itself); status 2 and no
  # output when git could not produce the patch (3.0.65: the scan read it three times and dropped git's
  # errors, so a scan that could not run looked clean). The patch is read once, into a file outside the state folder:
  # the added lines of the net diff and of every commit's own patch (3.0.35: a key added in one commit and removed in
  # the next is gone from the net diff but still in the history a push sends); <from> may be git's empty tree
  local d="$1" a="$2" b="$3" pf rc=0
  pf="$(mktemp "${TMPDIR:-/tmp}/flarmony-scan.XXXXXX")" || return 2
  {
    git -C "$d" diff --unified=0 "$a" "$b" || rc=2
    # -c: what a merge itself added too (3.0.146)
    if [ "$a" = "$EMPTY_TREE" ]; then git -C "$d" log -p -c --no-color --unified=0 --format= "$b" || rc=2
    else git -C "$d" log -p -c --no-color --unified=0 --format= "$a..$b" || rc=2; fi
    secret_binaries "$d" "$a" "$b" || rc=2
  } > "$pf" 2> /dev/null
  if [ "$rc" != 0 ]; then rm -f "$pf"; return 2; fi
  secret_scan_file "$pf"; rc=$?
  rm -f "$pf"
  return "$rc"
}
secret_binaries() {  # secret_binaries <dir> <from> <to>: the files git calls binary have no lines in a patch (a .gitattributes line
  # does it to a text file too: 3.0.146): each one up to 2 MB as added lines
  local f n
  git -C "$1" diff --no-renames --numstat -z "$2" "$3" | tr '\000' '\n' | sed -n $'s/^-\t-\t//p' | while IFS= read -r f; do
    n="$(git -C "$1" cat-file -s "$3:$f" 2> /dev/null)"; is_num "$n" && [ "$n" -le 2097152 ] || continue   # removed, or an image or a build of some size
    printf '+++ b/%s\n' "$f"
    git -C "$1" cat-file blob "$3:$f" | LC_ALL=C tr -d '\000\r' | LC_ALL=C sed 's/^/+/'; echo
  done
}
secret_scan_file() {  # secret_scan_file <patch file>: the hits in it; status 2 when a pass over it failed
  local pf="$1" rc=0 j pl LC_ALL=C   # bytes: a file of another encoding stops no awk
  awk -v re="$SECRET_RE" '
    /^\+\+\+ / { f = substr($0, 7); next }
    /^\+/ && !/^\+\+\+/ { l = substr($0, 2)
      if (l !~ re) next
      # the kind only, never a piece of the secret
      k = "key"
      if (l ~ /sk-ant-/) k = "anthropic"; else if (l ~ /ghp_|github_pat_/) k = "github"; else if (l ~ /xox[baprs]-/) k = "slack"
      else if (l ~ /AKIA[0-9A-Z]/) k = "aws"; else if (l ~ /PRIVATE KEY/) k = "private-key"; else if (l ~ /sb_secret_/) k = "supabase-secret"
      else if (l ~ /sk_live_|rk_live_/) k = "stripe"; else if (l ~ /AIza/) k = "google"
      else if (l ~ /sbp_/) k = "supabase-token"; else if (l ~ /sk-proj-/) k = "openai"; else if (l ~ /SG\./) k = "sendgrid"
      else if (l ~ /glpat-/) k = "gitlab"   # 3.0.11
      print f ":" k }' "$pf" > "$pf.k" || rc=2
  # a database or broker URL with a password in it (3.0.10), not a local one and not a placeholder (postgres:postgres
  # at 127.0.0.1 is Supabase's local default; ${PW}, <password>, %s are templates)
  awk '
    /^\+\+\+ / { f = substr($0, 7); next }
    /^\+/ && !/^\+\+\+/ { l = substr($0, 2)
      while (match(l, /(postgres|postgresql|mysql|mariadb|mongodb|mongodb\+srv|redis|rediss|amqp|amqps|mssql|sqlserver):\/\/[^:\/@ \t"]*:[^@\/ \t"]+@[^\/ \t"]+/)) {
        u = substr(l, RSTART, RLENGTH); l = substr(l, RSTART + RLENGTH)
        sub(/^[^:]*:\/\//, "", u); pw = u; sub(/@.*$/, "", pw); sub(/^[^:]*:/, "", pw)
        h = u; sub(/^[^@]*@/, "", h)
        if (h ~ /^\[/) { sub(/^\[/, "", h); sub(/\].*$/, "", h) } else sub(/[^A-Za-z0-9.-].*$/, "", h)   # [::1]:5432, host:port
        if (h ~ /^(localhost|127\.0\.0\.1|0\.0\.0\.0|::1|host\.docker\.internal)$/) continue
        # %40 is a letter of the password, %s and %PASSWORD% are templates (3.0.146: any "%" made it one)
        gsub(/%[0-9A-Fa-f][0-9A-Fa-f]/, "", pw)
        if (tolower(pw) ~ /^(postgres|password|pass|secret|changeme|example|test|x+|\*+)$/ || pw ~ /[$<{%]/) continue
        print f ":connection-string"; break } }' "$pf" > "$pf.u" || rc=2
  # a service-role JWT (Supabase): the tokens first, each decoded after
  awk '/^\+/ { l = $0
      while (match(l, /eyJ[A-Za-z0-9_-]+\.eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/)) { print substr(l, RSTART, RLENGTH); l = substr(l, RSTART + RLENGTH) } }' "$pf" > "$pf.j" || rc=2
  while IFS= read -r j; do
    pl="$(printf '%s' "$j" | cut -d. -f2 | tr '_-' '/+')"
    while [ $(( ${#pl} % 4 )) -ne 0 ]; do pl="$pl="; done
    if printf '%s' "$pl" | plat_base64_decode 2>/dev/null | grep -q '"role":"service_role"'; then echo "(jwt):service_role" || rc=2; break; fi
  done < "$pf.j" > "$pf.s" || rc=2
  # every pass wrote its whole result, or the scan did not finish (3.0.140: a full disk or a failed sort looked clean)
  sort -u "$pf.k" "$pf.u" "$pf.s" || rc=2
  rm -f "$pf.k" "$pf.u" "$pf.j" "$pf.s"
  return "$rc"
}
secret_check() {  # secret_check <project> <task> <from sha> <to sha>
  local p="$1" id="$2" a="$3" b="$4" dir hits rc=0
  dir="$(proj_path "$p")"
  { [ -n "$a" ] && [ -n "$b" ] && [ "$a" != "$b" ]; } || return 0
  # a scan that could not read the patch is tried twice more; then it holds the queue like a hit, with its own question
  # (3.0.65: "require a completed clean result at the task gate")
  local t=1 out rc
  while :; do
    out="$(secret_hits "$dir" "$a" "$b")"; rc=$?
    [ "$rc" = 2 ] && [ "$t" -lt 3 ] || break
    t=$(( t + 1 )); sleep 2
  done
  if [ "$rc" = 2 ]; then hits="(scan):could-not-read"; log_ev SECRET-SCAN-FAILED "project=$p task=$id from=$a to=$b tries=$t"
  else hits="$(printf '%s\n' "$out" | sed '/^$/d' | head -n 5 | tr '\n' ' ' | sed 's/ $//')"; fi
  [ -n "$hits" ] || return 0
  log_ev SECRET-FOUND "project=$p task=$id hits=$(clean "$(printf '%s' "$hits" | tr ' ' '+')")"
  # the owner, 27 Nov 2026 (S2: "stop at once and reach me"): nothing more of this project starts until the owner answers.
  # The hold is written before the question (3.0.48): a question a busy lock keeps out still holds the
  # queue ("<task> -"), and secret_held asks it once the lock is free
  secret_hold_write "$p" "$id -"
  if [ "$rc" = 2 ]; then
    asks_add "$p" "$id" "$(tl "$id görevinin commit'leri gizli bilgi için taranamadı (git farkı üç denemede okuyamadı). Kuyruk durdu. Ne yapalım?" "Task $id's commits could not be scanned for secrets (git could not read the diff in three tries). The queue stopped. What do we do?")" \
      "$(tl "Flarmony her görevin commit'lerini anahtar ve token için tarar; tarayamadığı commit'i temiz saymaz. Projenin kuyruğu sen cevaplayana kadar duruyor." "Flarmony scans every task's commits for keys and tokens; a commit it could not scan is not counted as clean. The project's queue waits until you answer.")" \
      "$(tl "A) Ben farka bakarım; temizse devam etsin B) Geri alınsın" "A) I look at the diff; if it is clean, go on B) Revert it")" "A (git -C $dir diff $a $b)" high
  else
    asks_add "$p" "$id" "$(tl "$id görevi bir gizli bilgiyi (anahtar ya da token) commit'lemiş görünüyor: $hits. Commit'ler geri alınsın ve anahtar yenilensin mi?" "Task $id seems to have committed a secret (a key or a token): $hits. Revert the commits and renew the key?")" \
      "$(tl "Flarmony, $a ile $b arasındaki eklenen satırlarda anahtar biçimi buldu. Repo bir yere gönderildiyse anahtar ifşa olmuş sayılır. Projenin kuyruğu sen cevaplayana kadar duruyor." "Flarmony found a key-shaped value in the lines added between $a and $b. If the repository was pushed anywhere, the key counts as exposed. The project's queue waits until you answer.")" \
      "$(tl "A) Geri alınsın, anahtarı ben yenilerim B) Yanlış alarm, kalsın" "A) Revert them, I renew the key B) False alarm, keep them")" "$(tl "A (önce farka bak: git -C $dir diff $a $b)" "A (look at the diff first: git -C $dir diff $a $b)")" high
  fi
  [ -n "$ASKS_LAST" ] && secret_hold_write "$p" "$id $ASKS_LAST"
  # QUEUE-HELD only for a hold that stands (it was logged even when both writes had failed)
  if [ -n "$(secret_hold_of "$p")" ]; then log_ev QUEUE-HELD "project=$p after=$id reason=secret q=${ASKS_LAST:--}"
  else log_ev STATE-WRITE-FAILED "file=gates/$p.secret key=secret_hold project=$p task=$id"; fi
}
checks_tend() {  # checks_tend <project> (dispatch, 3.0.146): a task's end that was cut off after it was recorded and before its
  # commits were looked through (the machine went down): now, or the queue would go on with them unseen
  local d id a b n f="$EXECS/$1"
  kv_get_v d "$f" check_due; [ -n "$d" ] || return 0
  read -r id a b n <<EOF_CD
$d
EOF_CD
  [ -n "$n" ] || { n="$b"; b="$a"; a=""; }   # no start commit
  is_num "$n" && [ $(( $(now) - n )) -ge 600 ] || return 0
  protected_check "$1" "$id" "$a" "$b"; secret_check "$1" "$id" "$a" "$b"
  kv_set "$f" check_due ""
}
secret_hold_write() {  # secret_hold_write <project> "<task> <Q or ->": its own file first (3.0.45, one writer: this),
  # then executors/<p>; either one holds the queue
  local ok=1
  mkdir -p "$STATE/gates" && printf '%s\n' "$2" > "$STATE/gates/$1.secret.tmp.$$" && mv "$STATE/gates/$1.secret.tmp.$$" "$STATE/gates/$1.secret" && ok=0
  kv_set "$EXECS/$1" secret_hold "$2" || kv_set "$EXECS/$1" secret_hold "$2" || return "$ok"
  return 0
}
secret_hold_of() {  # secret_hold_of <project>: "<task> <Q>" of a held secret, from executors/<p> or its own file;
  # with both lost, from events.log: a hold that could not be written (STATE-WRITE-FAILED key=secret_hold) and no
  # QUEUE-RELEASED after it keeps the queue held (3.0.50: it went on when both writes failed)
  local h
  h="$(kv_get "$EXECS/$1" secret_hold 2>/dev/null)"
  [ -n "$h" ] || h="$(cat "$STATE/gates/$1.secret" 2>/dev/null)"
  [ -n "$h" ] || h="$(awk -v p=" project=$1 " 'index($0 " ", p) {
      if ($3 == "STATE-WRITE-FAILED" && / key=secret_hold /) { t = $0; sub(/.* task=/, "", t); sub(/ .*/, "", t); H = t }
      else if ($3 == "QUEUE-RELEASED" && / reason=secret /) H = "" }
    END { if (H != "") print H " -" }' "$LOG" 2>/dev/null)"
  printf '%s' "$h"
}
secret_held() {  # secret_held <project>: a task's commits held a secret and the owner has not answered its question yet.
  # Only their answer through Flarmony (ASK-ANSWERED) ends it: a question gone from ASK_<OWNER>.md, or closed there, without
  # one is asked again and the hold stays (3.0.47: a run removed it with Edit and the queue went on unanswered)
  local h q since
  h="$(secret_hold_of "$1")"; [ -n "$h" ] || return 1
  q="${h#* }"
  # an answer to that number since the hold began (its file's time): a number used again later never counts
  since="$(mtime "$STATE/gates/$1.secret")"; is_num "$since" || since=0
  awk -v from="$since" -v pat=" ASK-ANSWERED project=$1 q=$q via=" 'substr($2, 3) + 0 >= from && index($0, pat) { f = 1 } END { exit !f }' "$LOG" 2>/dev/null && return 1
  # their answer, when the log could not take it (3.0.146: it was asked again)
  [ "$(kv_get "$(asks_seen_file "$1")" "$q.tracked" 2> /dev/null)" = 1 ] && asks_in "$1" replied | grep -q "^a|$1|$q|" && return 1
  asks_in "$1" open | grep -q "^a|$1|$q|" && return 0
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] && secret_reask "$1" "${h%% *}" "$q"   # asked again on the Mac only
  return 0
}
secret_reask() {  # secret_reask <project> <task> <Q or ->: the held secret's question again, under a new number; "-":
  # its first question could not be written (a busy lock, 3.0.48) and is asked now
  if [ "$3" = - ]; then
    asks_add "$1" "$2" "$(tl "$2 görevi bir gizli bilgiyi (anahtar ya da token) commit'lemiş görünüyor. Commit'ler geri alınsın ve anahtar yenilensin mi?" "Task $2 seems to have committed a secret (a key or a token). Revert the commits and renew the key?")" \
      "$(tl "Flarmony bunu görevin bitişinde buldu (SECRET-FOUND); soru o an yazılamadı, şimdi soruluyor. Projenin kuyruğu sen cevaplayana kadar duruyor." "Flarmony found it when the task ended (SECRET-FOUND); the question could not be written then and is asked now. The project's queue waits until you answer.")" \
      "$(tl "A) Geri alınsın, anahtarı ben yenilerim B) Yanlış alarm, kalsın" "A) Revert them, I renew the key B) False alarm, keep them")" "A" high
  else
    asks_add "$1" "$2" "$(tl "$2 görevinin gizli bilgi sorusu ($3) cevapsız kaldırılmış; soru yeniden soruluyor. Commit'ler geri alınsın ve anahtar yenilensin mi?" "Task $2's secret question ($3) was removed unanswered; it is asked again. Revert the commits and renew the key?")" \
      "$(tl "$3, $ASK_FILE'den sen cevaplamadan çıktı. Flarmony bunu senin cevabın saymaz. Projenin kuyruğu sen cevaplayana kadar duruyor." "$3 left $ASK_FILE without your answer. Flarmony does not count that as your answer. The project's queue waits until you answer.")" \
      "$(tl "A) Geri alınsın, anahtarı ben yenilerim B) Yanlış alarm, kalsın" "A) Revert them, I renew the key B) False alarm, keep them")" "A" high
  fi
  [ -n "$ASKS_LAST" ] || return 0   # no reports folder or a busy lock: still held under the old number
  secret_hold_write "$1" "$2 $ASKS_LAST"
  log_ev QUEUE-HELD "project=$1 after=$2 reason=secret q=$ASKS_LAST was=$3"
}
secret_release() {  # secret_release <project>: once the owner answered its question, the queue goes on
  local h
  h="$(secret_hold_of "$1")"; [ -n "$h" ] || return 0
  secret_held "$1" && return 0
  kv_set "$EXECS/$1" secret_hold "" || return 0   # not written: still held, tried again at the next check
  rm -f "$STATE/gates/$1.secret"
  log_ev QUEUE-RELEASED "project=$1 after=${h%% *} reason=secret q=${h#* }"
}

asks_add() {  # asks_add <project> <task> <question> <why> <options> <recommendation> <risk> [<extra line>]: a question
  # from Flarmony (3.0.22: the extra line, e.g. "**Permission:** P3 write ~/x", goes before "**Asked by:**")
  local p="$1" f n got
  ASKS_LAST=""   # the new question's id (Q<n>), for the caller
  f="$(reports_dir "$p")/$ASK_FILE"
  if [ ! -d "$(dirname "$f")" ]; then   # no reports folder: not written, said, and pending when asked to (3.0.51)
    log_ev STATE-WRITE-FAILED "file=$(clean "$f") key=ask project=$p pending=${ASKS_PEND:-0} reason=no-folder"
    [ "${ASKS_PEND:-}" = 1 ] && asks_pend "$@"
    return 1
  fi
  # the same lock as an answer's (3.0.47): a question added while an answer is written is neither lost nor
  # numbered twice. Without the lock in 20 s it is never written unlocked (3.0.48): STATE-WRITE-FAILED, and
  # with ASKS_PEND=1 it waits in asks_pending/ and dispatch writes it under the lock later (ASKS_THEN: the event to log
  # then, "EVENT|fields" with {q} for its number); the secret and permission questions are asked again by their own tend
  got=0; file_lock "$f" && got=1
  if [ "$got" != 1 ]; then
    log_ev STATE-WRITE-FAILED "file=$(clean "$f") key=ask project=$p pending=${ASKS_PEND:-0}"
    [ "${ASKS_PEND:-}" = 1 ] && asks_pend "$@"
    return 1
  fi
  [ -f "$f" ] || printf '# Ask %s — %s\n' "$OWNER_NAME" "$p" > "$f"
  # the numbers must be read, or this one would be given twice (3.0.146)
  n=0
  if [ -f "$f" ] && { ! n="$(awk '/^## Q[0-9]+/ { v = substr($2, 2) + 0; if (v > m) m = v } END { print m + 0 }' "$f" 2> /dev/null)" || ! is_num "$n"; }; then
    file_unlock "$f"
    log_ev STATE-WRITE-FAILED "file=$(clean "$f") key=ask project=$p pending=${ASKS_PEND:-0} reason=unreadable"
    [ "${ASKS_PEND:-}" = 1 ] && asks_pend "$@"
    return 1
  fi
  n=$(( n + 1 ))
  # the write itself checked: a failed append is no question, no ASK-ADDED, no number (3.0.50)
  if ! printf '\n## Q%s · %s · %s · open\n**Question:** %s\n**Why it matters:** %s\n**Options:** %s\n**Recommendation:** %s\n**Risk:** %s\n%s**Asked by:** Flarmony\n**Answer:**\n' \
    "$n" "$(fmt_day "$(now)")" "$2" "$3" "$4" "$5" "$6" "$7" "${8:+$8
}" >> "$f" 2> /dev/null; then
    file_unlock "$f"
    log_ev STATE-WRITE-FAILED "file=$(clean "$f") key=ask project=$p pending=${ASKS_PEND:-0} reason=write"
    [ "${ASKS_PEND:-}" = 1 ] && asks_pend "$@"
    return 1
  fi
  file_unlock "$f"
  log_ev ASK-ADDED "project=$p q=Q$n by=flarmony"
  ASKS_LAST="Q$n"
}
asks_pend() {  # asks_pend <asks_add's arguments>: one line each, then ASKS_THEN, in asks_pending/<p>.<time>.<pid>
  local d="$STATE/asks_pending" a
  mkdir -p "$d" || return 1
  { for a in "$1" "$2" "$3" "$4" "$5" "$6" "$7" "${8:-}" "${ASKS_THEN:-}"; do printf '%s\n' "$a" | tr '\n' ' ' | sed 's/ $//'; echo; done; } \
    > "$d/.$1.$$" && mv "$d/.$1.$$" "$d/$1.$(now).$$"
}
asks_pending_tend() {  # dispatch: the questions a busy lock kept out, written now under it, oldest first
  local f p q ev
  for f in $(find "$STATE/asks_pending" -maxdepth 1 -type f ! -name '.*' 2>/dev/null | awk -F/ '{ print $NF }' | sort -t. -k2,2n); do
    f="$STATE/asks_pending/$f"; p="$(sed -n 1p "$f")"
    proj_get "$p" 1 > /dev/null 2>&1 || { rm -f "$f"; continue; }
    ASKS_PEND=0 asks_add "$p" "$(sed -n 2p "$f")" "$(sed -n 3p "$f")" "$(sed -n 4p "$f")" "$(sed -n 5p "$f")" \
      "$(sed -n 6p "$f")" "$(sed -n 7p "$f")" "$(sed -n 8p "$f")" || continue
    q="$ASKS_LAST"; [ -n "$q" ] || continue   # removed only once its question is in the file (3.0.50)
    ev="$(sed -n 9p "$f")"
    [ -n "$q" ] && [ -n "$ev" ] && log_ev "${ev%%|*}" "$(printf '%s' "${ev#*|}" | sed "s/{q}/$q/g")"
    rm -f "$f"
  done
  return 0
}

# ---- the test gate: a finished task's tests run before the next task starts

gate_file() { printf '%s/rollout/%s/gate.txt' "$CONF_DIR" "$1"; }
gate_cmd() { local g; [ -f "$CONF_DIR/rollout/$1/gate.txt" ] || return 1
  [ -r "$CONF_DIR/rollout/$1/gate.txt" ] || { echo "exit 127"; return 0; }   # there and not readable is no "no gate" (3.0.146): GATE-BROKEN says it, nothing is pushed
  line1_v g "$CONF_DIR/rollout/$1/gate.txt"; printf '%s\n' "$g"; }   # head -n 1 of gate_file (3.0.109)
gate_mark() { local g; g="$(gate_cmd "$1")"; if [ -n "$g" ]; then echo gate; else echo none; fi; }   # what a commit was let through with (ok_gate)
gate_of_last() {  # gate_of_last <executors/<p>>: its gate record is of its last task, as it last ended (3.0.146: a second try under
  # the same id kept the first one's pass)
  local a t
  kv_get_v a "$1" gate_task; kv_get_v t "$1" last_task; [ -n "$t" ] && [ "$a" = "$t" ] || return 1
  kv_get_v a "$1" gate_at; [ -n "$a" ] || return 0   # one from before 3.0.146
  kv_get_v t "$1" last_done_at; [ "$a" = "$t" ]
}
gate_unseen() {  # gate_unseen <project> <task>: its tests failed, and the reviewer has not looked since (3.0.146: a REVIEWED written
  # before the tests ended let the next task start)
  local r a m; r="$(reports_dir "$1")/REVIEWED"
  [ "$(head -n 1 "$r" 2> /dev/null | tr -d ' \t\r')" = "$2" ] || return 0
  kv_get_v a "$EXECS/$1" gate_done_at; is_num "$a" || return 1
  m="$(mtime "$r")"; is_num "$m" && [ "$m" -lt "$a" ]
}
gate_pending() {  # the last finished task waits for (or failed) its test gate
  local f="$EXECS/$1" lt r
  [ -n "$(gate_cmd "$1")" ] || return 1
  lt="$(kv_get "$f" last_task 2>/dev/null)"; [ -n "$lt" ] || return 1
  status_ok "$(kv_get "$f" last_status)" || return 1
  if gate_of_last "$f"; then
    r="$(kv_get "$f" gate_result)"
    # a gate that could not run (command not found) or ran too long says nothing about the task: it holds nothing
    case "$r" in pass|broken|timeout) return 1 ;; esac
  fi
  return 0
}
tree_pids() { local c; for c in $(pgrep -P "$1" 2> /dev/null); do tree_pids "$c"; done; printf '%s\n' "$1"; }   # a process and all it started
stop_tree() {  # stop_tree <pid> <seconds>: TERM to it and everything it started; what is left after <seconds> is killed (3.0.141)
  local all c i=0 on
  all="$(tree_pids "$1")"; on="$all"
  # shellcheck disable=SC2086  # process ids, one a word
  kill $all 2> /dev/null
  while [ "$i" -lt $(( $2 * 10 )) ]; do
    on=""; for c in $all; do kill -0 "$c" 2> /dev/null && on="$on $c"; done
    [ -n "$on" ] || return 0
    sleep 0.1; i=$(( i + 1 ))
  done
  # shellcheck disable=SC2086
  kill -KILL $on 2> /dev/null
  return 0
}
kill_tree() {  # kill_tree <pid>: TERM to the process and everything it started (children first)
  local c
  for c in $(pgrep -P "$1" 2>/dev/null); do kill_tree "$c"; done
  kill -TERM "$1" 2>/dev/null
  return 0
}
gate_tend() {  # start the gate of the last finished task when it has none yet; stop one that runs too long
  local p="$1" f="$EXECS/$1" lt cmd runs s gp rr
  # a result its gate could not write into executors/<p> (3.0.43): applied now, for the task it was for
  rr="$(cat "$STATE/gates/$p.result" 2>/dev/null)"
  if [ -n "$rr" ] && [ "$(age "$STATE/gates/$p.result")" -gt 60 ] && [ "$(kv_get "$f" gate_result 2>/dev/null)" = running ] &&
     [ "$(kv_get "$f" gate_task)" = "${rr% *}" ]; then
    gate_record "$p" "${rr% *}" "${rr#* }" && log_ev GATE-RECORDED "project=$p task=${rr% *} result=${rr#* }"
  elif [ -n "$rr" ] && [ "$(kv_get "$f" gate_result 2>/dev/null)" != running ]; then rm -f "$STATE/gates/$p.result"; fi
  if [ "$(kv_get "$f" gate_result 2>/dev/null)" = running ]; then
    s="$(kv_get "$f" gate_since)"; gp="$(kv_get "$f" gate_pid)"
    if is_num "$s" && [ "$GATE_MAX_MIN" -gt 0 ] && [ $(( $(now) - s )) -ge $(( GATE_MAX_MIN * 60 )) ]; then
      # the state first, then the report: an unwritten timeout is tried again at the next check (3.0.47)
      kv_set "$f" gate_result timeout || return 0
      log_ev GATE-TIMEOUT "project=$p task=$(kv_get "$f" gate_task) took=$(( $(now) - s ))"
      # its own process only, and ended before the next task works in the folder (3.0.146)
      pid_is "$gp" "$(kv_get "$f" gate_pst)" && stop_tree "$gp" 5
      total_add "$p" test "$s" "$(now)"
    fi
    return 0
  fi
  halted && return 0   # (3.0.146) after a stop nothing starts; it is due when things go on
  gate_pending "$p" || return 0
  lt="$(kv_get "$f" last_task)"
  gate_of_last "$f" && return 0   # failed: the reviewer looks at it
  [ "$(kv_get "$f" state)" = working ] && return 0
  cmd="$(gate_cmd "$p")"; runs="$(runs_dir "$p")"; mkdir -p "$runs"
  # one write (3.0.146: cut off half way, a new task had the last one's pass)
  kv_set "$f" gate_task "$lt" gate_at "$(kv_get "$f" last_done_at)" gate_result running gate_since "$(now)" gate_pid "" gate_pst "" \
    gate_head "$(git_head "$(proj_path "$p")")" gate_done_at "" || return 0
  log_ev GATE-START "project=$p task=$lt"
  # Unit tests and analyze need no heavy lock (CLAUDE.md "Heavy steps"); the gate runs in the project folder through
  # the user's login shell, so PATH (flutter, dart, godot, uv, npm) is the one a terminal has.
  # shellcheck disable=SC2016
  FL_SELF="$SELF" FL_P="$p" FL_T="$lt" FL_DIR="$(proj_path "$p")" FL_CMD="$cmd" FL_SHELL="$(plat_run_shell)" FL_ZSH="$(plat_zsh)" \
  nohup /bin/bash -c '
    cd "$FL_DIR" || { "$FL_SELF" _gate-ended "$FL_P" "$FL_T" 127; exit 0; }
    if [ "$FL_SHELL" = zsh ]; then
      "$FL_ZSH" -lic '\''cd "$FL_DIR" && eval "$FL_CMD"'\''
    else
      /bin/bash -lc '\''cd "$FL_DIR" && eval "$FL_CMD"'\''
    fi
    "$FL_SELF" _gate-ended "$FL_P" "$FL_T" "$?"' > "$runs/gate_$lt.log" 2>&1 < /dev/null &
  gp="$!"; kv_set "$f" gate_pid "$gp" gate_pst "$(pid_started "$gp")"
  return 0
}
cmd_gate_ended() {  # _gate-ended <project> <task> <exit status>: pass lets the queue go on; fail holds it for the reviewer
  local p="$1" t="$2" rc="$3" f="$EXECS/$1" rd g r
  need_proj "$p"
  [ "$(kv_get "$f" gate_task)" = "$t" ] || return 0
  [ "$(kv_get "$f" gate_result)" = running ] || return 0   # stopped as too long meanwhile
  total_add "$p" test "$(kv_get "$f" gate_since)" "$(now)"   # 3.0.135
  rd="$(reports_dir "$p")"; g="$rd/GATE_FAILED.md"
  # 3.0.43 (a pass was logged and returned even when its state was not written): the result goes first into a
  # file of its own (one writer: this gate), then into executors/<p>; when that write fails, gate_tend applies it later
  case "$rc" in 0) r=pass ;; 126|127) r=broken ;; *) r=fail ;; esac
  mkdir -p "$STATE/gates" && printf '%s %s\n' "$t" "$r" > "$STATE/gates/$p.result.tmp.$$" && mv "$STATE/gates/$p.result.tmp.$$" "$STATE/gates/$p.result"
  case "$rc" in
    0)
      rm -f "$g"; gate_record "$p" "$t" pass && log_ev GATE-PASS "project=$p task=$t" ;;
    126|127)  # the command was not found: the gate is set up wrong, not the task; the owner sees it, the queue goes on
      gate_record "$p" "$t" broken && log_ev GATE-BROKEN "project=$p task=$t rc=$rc" ;;
    *)
      log_ev GATE-FAIL "project=$p task=$t rc=$rc"
      if [ -d "$rd" ]; then
        { printf '# Test gate failed after %s\n\n' "$t"
          # shellcheck disable=SC2016  # Markdown backticks
          printf -- '- When: %s %s\n- Command: `%s`\n- Exit status: %s\n\n' "$(fmt_local "$(now)")" "$TZ_LABEL" "$(gate_cmd "$p")" "$rc"
          printf 'The queue waits until the reviewer has looked at %s (REVIEWED). Last lines of the output:\n\n```\n' "$t"
          tail -n 80 "$(runs_dir "$p")/gate_$t.log" 2>/dev/null | cut_text 300
          printf '```\n'; } > "$g.tmp.$$" && mv "$g.tmp.$$" "$g"
      fi
      gate_record "$p" "$t" fail
      can_fire "$p" && { reviewer_fire "$p" > /dev/null 2>&1 || true; } ;;
  esac
  return 0
}
gate_record() {  # gate_record <project> <task> <result>: into executors/<p>, three tries; done: its own file goes
  local i=0 h gh p t r
  while [ "$i" -lt 3 ]; do
    # one write with what follows from it (3.0.146): a failure holds the queue; a pass makes that task's end the commit the
    # nightly push may send (3.0.60), when that commit is what was tested (not a branch switched to meanwhile)
    h="$(kv_get "$EXECS/$1" last_head)"; set -- "$1" "$2" "$3"
    if [ "$3" = fail ]; then set -- "$@" last_status gate-failed
    elif [ "$3" = pass ] && gate_of_last "$EXECS/$1" && [ -n "$h" ] && [ "$h" != "$EMPTY_TREE" ]; then
      gh="$(kv_get "$EXECS/$1" gate_head)"
      if { [ -z "$gh" ] || [ "$gh" = "$h" ]; } && [ "$(git_head "$(proj_path "$1")")" = "$h" ]; then set -- "$@" ok_head "$h" ok_gate gate; fi
    fi
    p="$1"; t="$2"; r="$3"; shift 3
    if kv_set "$EXECS/$p" gate_result "$r" gate_done_at "$(now)" ${1+"$@"}; then
      rm -f "$STATE/gates/$p.result"
      return 0
    fi
    set -- "$p" "$t" "$r"; i=$((i + 1))
  done
  # gate_tend applies it from gates/<p>.result; with that file not written either (a full disk), nothing holds the
  # result: the gate stays "running" and its time limit ends it as GATE-TIMEOUT, so the queue never waits forever
  if [ -f "$STATE/gates/$1.result" ]; then log_ev GATE-RECORD-DELAYED "project=$1 task=$2 result=$3"
  else log_ev GATE-RECORD-LOST "project=$1 task=$2 result=$3"; fi
  return 1
}
cmd_project_gate() {  # project gate <name> [--set "<command>" | --clear]: the test command run after each finished task
  local p="${1:-}" g
  need_proj "$p"; g="$(gate_file "$p")"
  case "${2:-}" in
    --set)
      [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "set the gate on the Mac"
      [ -n "$(printf '%s' "${3:-}" | tr -d ' \t\r\n')" ] || die "usage: flarmony project gate <name> --set \"<command>\""
      # one line is what runs (3.0.146: the lines after the first were dropped without a word)
      case "$3" in *$'\n'?*) die "$(tl "test komutu tek satır olmalı: satırları && ile birleştir" "the test command is one line: join the lines with &&")" ;; esac
      mkdir -p "$(dirname "$g")"; printf '%s\n' "${3%$'\n'}" | put_whole "$g" || die "cannot write $g"
      log_ev GATE-SET "project=$p" ;;
    --clear) file_gone "$g" || die "cannot remove $g"; log_ev GATE-SET "project=$p cleared=1" ;;
  esac
  gate_cmd "$p"
  return 0
}
