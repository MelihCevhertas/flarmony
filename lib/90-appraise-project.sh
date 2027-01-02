# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). appraise-project.

# ---- Codex's appraisal of a project (3.0.74, the owner 4 Dec 2026 20:35–20:40): the whole
# project scored with nine criteria (rollout/project_ruler.md), each 0-100, the score their mean. Asked for with the
# project's "Puanlat" button (`appraise request --project P`), or by its interval (`project set P appraise 7|14|30`,
# off by default): an interval's appraisal starts at night (NIGHT_FROM-NIGHT_TO), the project appraised longest ago
# first. One Codex appraisal at a time (lib/89-appraise.sh: one queue, the oldest request first). Codex reads, read-only in a temporary folder: ./project (the project's last commit, git archive,
# without the files that may hold secrets or data, generated folders, links, files over 1 MB: ./LEFT_OUT.txt names
# them), ./HISTORY.txt (its last 300 commits), ./EVIDENCE.md (Flarmony's records of it, 30 days: tasks, the test gate,
# CI, security findings, the audit's ratings, its decisions file), ./RULER.md. It writes nothing: its answer is
# $STATE/appraise/<project>/<id>.md, first line "SCORE: <n>/100, <k>/9 at 85+", a summary in the owner's language.
# The project's own files are only read (no filter of the project runs: git-lfs and the like are switched off).
# The model: the request's, else the project's auditor model when its auditor is Codex, else the appraisal model
# (appraise_model: the weekly auditor's Codex model before 3.0.99), else Codex's own default (the architect's proposal,
# 4 Dec 21:55; the owner did not answer and the loop does not wait).
# $STATE/appraise/<project>/: request (id, model, via), last (the last id), state (done_id done_score done_high done_t
# end_id end_result end_reason end_t try_t), <id>.md and <id>.md.log.
APPRAISE_FILE_MAX_KB=1024    # a file over this is left out of the copy
APPRAISE_COPY_MAX_MB=300     # the copy as a whole
APPRAISE_RETRY_H=20          # an interval's appraisal that did not end well is tried again after this many hours
APPRAISE_EVERY="7 14 30"     # the intervals the owner may choose (days)

pappraise_dir() { printf '%s/appraise/%s' "$STATE" "$1"; }

proj_appraise_every() {  # proj_appraise_every <project>: its interval in days, or nothing (off)
  local e; kv_get_v e "$STATE/projset/$1" appraise
  case " $APPRAISE_EVERY " in *" $e "*) is_num "$e" && echo "$e" ;; esac   # one number (3.0.146: "7 14" ended the dispatch)
  return 0
}

proj_appraise_model() {  # proj_appraise_model <project> [the request's model]: the model Codex appraises it with
  [ -n "${2:-}" ] && { printf '%s' "$2"; return 0; }
  local m; if [ "$(proj_auditor "$1")" = codex ]; then m="$(proj_auditor_model "$1")"; printf '%s' "${m%%$'\n'*}"; return 0; fi   # its first line
  appraise_model ""
}

pappraise_request() {  # pappraise_request <project> <model> [schedule]: the next dispatch gives the project to Codex
  local p="$1" m="$2" via="${3:-}" dp id
  dp="$(pappraise_dir "$p")"
  [ ! -f "$dp/request" ] || die "appraise: one of $p is already waiting ($(kv_get "$dp/request" id))"
  [ ! -f "$dp/request.taken" ] || die "appraise: one of $p is being made ready ($(kv_get "$dp/request.taken" id))"
  [ "$(kv_get "$(appraise_dir)/current" project 2>/dev/null)" != "$p" ] || die "appraise: Codex is appraising $p now ($(kv_get "$(appraise_dir)/current" id))"
  id="$(date -u +%Y%m%dT%H%M%SZ)-$(new_token)"
  { mkdir -p "$dp" && printf 'id=%s\nmodel=%s\nvia=%s\n' "$id" "$m" "$via" > "$dp/request.tmp" && mv "$dp/request.tmp" "$dp/request"; } 2> /dev/null || die "cannot write $dp/request"
  printf '%s\n' "$id" > "$dp/last"
  log_ev APPRAISE-REQUESTED "id=$id project=$p$( [ -z "$via" ] || printf ' via=%s' "$via")"
  echo "REQUESTED $id ($p: the next dispatch gives it to Codex when no other appraisal runs; flarmony appraise status --project $p)"
}

pappraise_sched_tend() {  # dispatch: at night, a project whose interval came round gets its request (one at a time)
  local n p e dt tt best="" bt=0 d
  n="$(now)"; d="$(appraise_dir)"
  is_night "$n" || return 0
  halted && return 0
  [ -f "$STATE/appraise.request" ] && return 0
  [ -f "$d/current" ] && return 0
  for p in $(proj_names); do [ -f "$d/$p/request" ] && return 0; done
  for p in $(proj_names); do
    [ "$p" = drill ] && continue
    e="$(proj_appraise_every "$p")"; [ -n "$e" ] || continue
    dt="$(kv_get "$d/$p/state" done_t)"; is_num "$dt" || dt=0
    tt="$(kv_get "$d/$p/state" try_t)"; is_num "$tt" || tt=0
    [ $(( n - dt )) -ge $(( e * 86400 )) ] || continue
    [ $(( n - tt )) -ge $(( APPRAISE_RETRY_H * 3600 )) ] || continue
    if [ -z "$best" ] || [ "$dt" -lt "$bt" ]; then best="$p"; bt="$dt"; fi
  done
  [ -n "$best" ] || return 0
  ( pappraise_request "$best" "" schedule ) > /dev/null 2>&1 || :
}

pappraise_record() {  # pappraise_record <project> <id> <score> <high> <reason>: how its appraisal ended (the app shows it)
  local f; f="$(pappraise_dir "$1")/state"
  mkdir -p "${f%/*}"
  if [ -n "$3" ]; then
    # one write (3.0.146: a new report beside the last one's score)
    kv_set "$f" done_id "$2" done_score "$3" done_high "$4" done_t "$(now)" end_result "done" end_reason "" end_id "$2" end_t "$(now)"
  else
    kv_set "$f" end_result failed end_reason "$(clean "${5:-unknown}")" end_id "$2" end_t "$(now)"
  fi
  return 0
}

pappraise_fail() {  # pappraise_fail <project> <id> <reason>: it did not start
  log_ev APPRAISE-FAILED "id=$2 project=$1 reason=$(clean "$3")"
  pappraise_record "$1" "$2" "" "" "$3"
  kv_set "$(pappraise_dir "$1")/state" try_t "$(now)" || :
}

pappraise_start() {  # pappraise_start <project>: the dispatch gives its waiting request to Codex
  local p="$1" d dp id m cb rs w tmp rc sha pid path lo md via
  d="$(appraise_dir)"; dp="$(pappraise_dir "$p")"
  id="$(kv_get "$dp/request" id)"; m="$(kv_get "$dp/request" model)"; via="$(kv_get "$dp/request" via)"
  mv "$dp/request" "$dp/request.taken" || return 0   # appraise_taken_tend (3.0.140)
  case "$id" in ""|*[!A-Za-z0-9_-]*) log_ev APPRAISE-REFUSED "project=$p reason=bad-id"; return 0 ;; esac
  proj_get "$p" 1 > /dev/null 2>&1 || { log_ev APPRAISE-REFUSED "id=$id project=$p reason=no-project"; return 0; }
  cb="$(codex_bin)" || { pappraise_fail "$p" "$id" codex-not-found; return 0; }
  [ -f "$ROOT/rollout/project_ruler.md" ] || { pappraise_fail "$p" "$id" no-ruler; return 0; }
  rs="$(codex_read_mode)"   # its folder only (3.0.55, 3.0.56)
  if w="$(codex_read_refused "$rs")"; then pappraise_fail "$p" "$id" "$w"; return 0; fi
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-appraise.XXXXXX")" || { pappraise_fail "$p" "$id" no-temp-folder; return 0; }
  pappraise_copy "$p" "$tmp"; rc=$?
  if [ "$rc" != 0 ]; then
    rm -rf "$tmp"; pappraise_fail "$p" "$id" "$( [ "$rc" = 2 ] && echo no-git || echo copy-failed)"; return 0
  fi
  path="$(proj_path "$p")"
  sha="$(git -C "$path" rev-parse --short=10 HEAD 2>/dev/null)"
  git -C "$path" log --date=short --format='%h %ad %s' -n 300 HEAD > "$tmp/HISTORY.txt" 2>/dev/null
  cp "$ROOT/rollout/project_ruler.md" "$tmp/RULER.md"
  pappraise_evidence "$p" 2>/dev/null | head -n 900 > "$tmp/EVIDENCE.md"
  lo="$(sed -n 's/^left out in all: \([0-9]*\)$/\1/p' "$tmp/LEFT_OUT.txt" 2>/dev/null)"
  md="$(proj_appraise_model "$p" "$m")"
  if halted; then rm -rf "$tmp"; mv "$dp/request.taken" "$dp/request"; return 0; fi   # stopped while it was made ready (3.0.146)
  mkdir -p "$dp"; rm -f "$dp/$id.md"
  pid="$(appraise_launch "$cb" "$tmp" "$dp/$id.md" "$md" "$id" "$(pappraise_prompt)" "$rs" "$p")"
  printf 'pid=%s\nid=%s\ndir=%s\nsha=%s\nproject=%s\nmodel=%s\nvia=%s\npst=%s\n' "$pid" "$id" "$tmp" "$sha" "$p" "$m" "$via" "$(pid_started "$pid")" > "$d/current"
  printf '%s\n' "$id" > "$dp/last"
  kv_set "$dp/state" try_t "$(now)" || :
  log_ev APPRAISE-START "id=$id project=$p sha=${sha:--} model=$(clean "${md:--}") left_out=${lo:-0} sandbox=$(printf '%s' "$rs" | tr ' ' ':')"
}

pappraise_prompt() {
  owner_text <<'EOF_PAPPRAISE_PROMPT'
You are an independent appraiser of the software project in ./project: a read-only copy of its repository at its last commit, without the files ./LEFT_OUT.txt lists. Score it with the ruler in ./RULER.md: each of its 9 criteria gets 0-100, and 85 or more only when that criterion's "85+" line is fully met. Read the code, its tests and its configuration in ./project, ./HISTORY.txt (its last 300 commits) and ./EVIDENCE.md (what Flarmony, the scheduler that runs this project's AI executors and reviewer, recorded about it: tasks, test gate runs, CI nights, security findings, weekly audit ratings, its decisions file). You cannot run anything that writes; read, and use grep, sed, wc and the like.
Be strict and concrete: no point without evidence, no deduction without evidence; cite file:line, the EVIDENCE.md section or the HISTORY.txt line. A criterion whose evidence is in none of what you were given gets at most 60, and you say what is missing.
Answer in Markdown. The first line exactly: SCORE: <the mean of the 9 scores, rounded>/100, <how many are 85 or more>/9 at 85+
Then "## Summary for <owner>": at most 8 short lines in <asklang>: where the project stands, its weakest criteria, the first changes to make.
Then, in English: a table criterion | score | one-line reason; each criterion with its evidence and its deductions; then "To reach 85+": the changes that would raise the most criteria to 85, each with the files it touches. No praise, no restating the project's docs.
EOF_PAPPRAISE_PROMPT
}

pappraise_sort() {  # stdin: `git ls-tree -r -l HEAD`; stdout: K<tab>path (into the copy) or <reason><tab>path (left out)
  # secret: its name says it may hold a key, a password or a token (a source file named so is kept: it is code);
  # data: a data file, a large .sql, or a file not of code under a dump, backup, export or prod folder;
  # generated: a dependency, cache or build folder (its folder printed, not each file); links and submodules are not
  # copied at all (a link could point outside the copy)
  awk -F'\t' -v max=$(( APPRAISE_FILE_MAX_KB * 1024 )) -v cap=$(( APPRAISE_COPY_MAX_MB * 1048576 )) '
    function code(b) { return b ~ /\.(dart|swift|kt|kts|java|js|mjs|cjs|ts|tsx|jsx|py|rb|go|rs|gd|cs|c|h|cc|cpp|hpp|m|mm|sh|bash|zsh|php|lua|vue|svelte|scala|ex|exs)$/ }
    NF < 2 { next }
    { split($1, a, " "); mode = a[1]; type = a[2]; size = a[4] + 0; path = substr($0, index($0, "\t") + 1)
      lp = tolower(path); n = split(lp, c, "/"); split(path, oc, "/"); b = c[n]; r = ""; shown = path
      if (type != "blob" || mode == "120000") r = "link-or-submodule"
      else if (substr(path, 1, 1) == "\"") r = "unusual-name"
      else {
        for (i = 1; i < n && r == ""; i++) {
          if (c[i] ~ /^(node_modules|\.dart_tool|pods|\.gradle|\.pub-cache|\.playwright-mcp|\.flarmony-reports|\.cc-reports|\.godot|\.import|deriveddata|build|dist|\.next|\.nuxt|\.venv|venv|__pycache__|\.build|\.swiftpm)$/) {
            r = "generated"; shown = oc[1]; for (j = 2; j <= i; j++) shown = shown "/" oc[j] }
          else if (c[i] ~ /(^|[_.-])(dump|dumps|backup|backups|export|exports|prod|production)([_.-]|$)/ && !code(b)) r = "data"
        }
        if (r != "") { }
        else if (b ~ /^\.env(\..*)?$/ && b !~ /\.(example|sample|template|dist)$/) r = "secret"
        else if (b ~ /\.(pem|key|p12|pfx|jks|keystore|p8|mobileprovision|ppk|der|crt|cer|gpg|kdbx|asc)$/ || b ~ /^id_(rsa|dsa|ecdsa|ed25519)/) r = "secret"
        else if (b ~ /^(google-services\.json|googleservice-info\.plist|key\.properties|local\.properties|\.npmrc|\.netrc|\.pypirc|\.htpasswd)$/ || b ~ /\.tfvars$/ || b ~ /service[-_]?account.*\.json$/) r = "secret"
        else if (!code(b) && b ~ /(secret|credential|passw|(^|[_.-])tokens?([_.-]|$))/) r = "secret"
        else if (b ~ /\.(csv|tsv|xls|xlsx|parquet|sqlite|sqlite3|db|dump|bak|backup|mdb|accdb)$/) r = "data"
        else if (b ~ /\.sql$/ && size > 262144) r = "data"
        else if (size > max) r = "over-1mb"
        else if (tot + size > cap) r = "over-cap"
      }
      if (r == "") { tot += size; print "K\t" path } else print r "\t" shown }'
}

pappraise_copy() {  # pappraise_copy <project> <folder>: <folder>/project (its last commit, left-outs aside) and
  # <folder>/LEFT_OUT.txt; 2: not a git repository with a commit, 3: git could not list or archive it
  local p="$1" t="$2" path gc ff n=0 rc=0 k f hd
  path="$(proj_path "$p")"
  hd="$(git -C "$path" rev-parse -q --verify "HEAD^{commit}" 2>/dev/null)" || return 2   # one commit from here on (3.0.146)
  # the project's filters (git-lfs and the like) never run: the blobs as committed, nothing fetched or executed
  gc="-c core.quotePath=false"
  for ff in $(git -C "$path" config --get-regexp '^filter\.' 2>/dev/null | sed -n 's/^filter\.\(.*\)\.[A-Za-z]* .*/\1/p' | sort -u | grep -E '^[A-Za-z0-9._-]+$'); do
    gc="$gc -c filter.$ff.smudge= -c filter.$ff.process= -c filter.$ff.required=false"
  done
  # shellcheck disable=SC2086  # the -c options, split on purpose
  git $gc -C "$path" ls-tree -r -l "$hd" > "$t/.tree" 2>/dev/null || { rm -f "$t/.tree"; return 3; }
  pappraise_sort < "$t/.tree" > "$t/.sorted" || return 3
  mkdir -p "$t/project"
  set --
  while IFS=$'\t' read -r k f; do
    [ "$k" = K ] || continue
    set -- "$@" "$f"; n=$(( n + 1 ))
    if [ "$n" -ge 300 ]; then
      # shellcheck disable=SC2086
      git $gc --literal-pathspecs -C "$path" archive "$hd" -- "$@" 2>/dev/null | tar -x -C "$t/project" 2>/dev/null || rc=3
      set --; n=0
    fi
  done < "$t/.sorted"
  if [ "$#" -gt 0 ]; then
    # shellcheck disable=SC2086
    git $gc --literal-pathspecs -C "$path" archive "$hd" -- "$@" 2>/dev/null | tar -x -C "$t/project" 2>/dev/null || rc=3
  fi
  # what a .gitattributes line (export-ignore) kept out of the archive is said too (3.0.146)
  while IFS=$'\t' read -r k f; do if [ "$k" = K ] && [ ! -e "$t/project/$f" ]; then printf 'export-ignore\t%s\n' "$f"; else printf '%s\t%s\n' "$k" "$f"; fi; done < "$t/.sorted" > "$t/.sorted2" && mv "$t/.sorted2" "$t/.sorted"
  find "$t/project" -type l -exec rm -f {} + 2>/dev/null   # no link reaches outside the copy, whatever the archive held
  { printf '# Files of the repository that are not in ./project\n\n'
    printf 'Flarmony left these out of your copy before you read it. Do not deduct for their absence and do not guess\n'
    printf 'their content; where a name itself is evidence (a .env committed to git, a data dump in the repository),\n'
    printf 'say so.\n\n'
    printf 'secret: its name says it may hold a key, a password or a token; data: a data file, a large .sql, or a file\n'
    printf 'that is not code in a dump, backup, export or prod folder; generated: a dependency, cache or build folder\n'
    printf '(listed by folder); over-1mb; over-cap: the copy is kept under %s MB; link-or-submodule; unusual-name.\n\n' "$APPRAISE_COPY_MAX_MB"
    awk -F'\t' '$1 != "K" { n++ } END { printf "left out in all: %d\n", n }' "$t/.sorted"
    awk -F'\t' '$1 != "K" { c[$1]++ } END { for (k in c) printf "%s: %d\n", k, c[k] }' "$t/.sorted" | sort
    printf '\n## The first 300 (generated: each folder once)\n\n'
    awk -F'\t' '$1 != "K" && !s[$0]++ { print $1 " " $2 }' "$t/.sorted" | head -n 300
  } > "$t/LEFT_OUT.txt"
  rm -f "$t/.tree" "$t/.sorted"
  return "$rc"
}

pappraise_evidence() {  # pappraise_evidence <project>: what Flarmony recorded about it, for EVIDENCE.md (numbers, task
  # ids, event names; no task, question or report text: those are in the repository or nowhere)
  local p="$1" n f30 f90 g df rd
  n="$(now)"; f30=$(( n - 30 * 86400 )); f90=$(( n - 90 * 86400 ))
  printf '# What Flarmony recorded about this project, %s\n\n' "$(iso)"
  printf 'Flarmony runs the project'"'"'s AI executors (each task: a prompt written by its reviewer, one headless Claude\n'
  printf 'Code run, a report) and its reviewer (an AI that writes the prompts and accepts or turns back each finished\n'
  printf 'task). Every number below comes from Flarmony'"'"'s event log on the owner'"'"'s Mac. Task ids are the reviewer'"'"'s.\n'
  printf '\n## Tasks\n\nThe score card (Flarmony'"'"'s own counts; returned: turned back by the reviewer or reverted at the owner'"'"'s request):\n\n'
  ( ASK_LANG=English; cmd_score --days 30; cmd_score --days 7 ) 2>/dev/null | awk -v p="$p (last " 'index($0, p) == 1'   # its own line, not "web-api" for "api" (3.0.146)
  printf '\nEach task that ended in the last 30 days (its last end): task | ended | status | the reviewer'"'"'s last word | its test gate | times turned back | revert asked\n\n'
  awk -v p="$p" -v f="$f30" '
    function val(k,   i) { for (i = 4; i <= NF; i++) if (index($i, k "=") == 1) return substr($i, length(k) + 2); return "" }
    $2 !~ /^t=/ { next }
    { if (val("project") != p) next; t = substr($2, 3) + 0; k = val("task") }
    $3 == "TASK-DONE" && t >= f { if (!(k in E)) O[++m] = k; E[k] = $1; S[k] = val("status") }
    $3 == "REVIEW-OUTCOME" { R[k] = val("result"); if (val("result") == "rejected") RJ[k]++ }
    $3 ~ /^GATE-(PASS|FAIL|TIMEOUT|BROKEN)$/ { G[k] = tolower(substr($3, 6)) }
    $3 == "REVERT-ASKED" { RV[k] = 1 }
    $3 == "REASON-MISSING" && t >= f { nr++ }
    END { for (i = 1; i <= m; i++) { k = O[i]
            printf "%s | %s | %s | %s | %s | %d | %s\n", k, substr(E[k], 1, 10), S[k], ((k in R) ? R[k] : "-"), ((k in G) ? G[k] : "-"), RJ[k], ((k in RV) ? "yes" : "-") }
          printf "\ndecisions of the reviewer without a recorded reason (REASON-MISSING), 30 days: %d\n", nr }' "$LOG" 2>/dev/null | tail -n 150
  printf '\n## Test gate\n\n'
  g="$(gate_cmd "$p")"
  printf 'its command (run after every task, before the reviewer sees it): %s\n' "${g:-(none: the project has no test gate)}"
  awk -v p="$p" -v f="$f30" '
    function val(k,   i) { for (i = 4; i <= NF; i++) if (index($i, k "=") == 1) return substr($i, length(k) + 2); return "" }
    $2 !~ /^t=/ { next }
    { if (val("project") != p) next; t = substr($2, 3) + 0 }
    $3 == "GATE-START" { ST[val("task")] = t }
    $3 ~ /^GATE-(PASS|FAIL|TIMEOUT|BROKEN)$/ && t >= f { c[$3]++
      if ((val("task") in ST) && $3 != "GATE-TIMEOUT") { d = t - ST[val("task")]; D[++m] = d; if (d > mx) mx = d } }
    END { for (i = 1; i <= m; i++) for (j = i + 1; j <= m; j++) if (D[j] < D[i]) { x = D[i]; D[i] = D[j]; D[j] = x }
      printf "runs in 30 days: passed %d, failed %d, timed out %d, broken (the command itself failed) %d\n", c["GATE-PASS"], c["GATE-FAIL"], c["GATE-TIMEOUT"], c["GATE-BROKEN"]
      if (m) printf "how long a run took: median %d s, longest %d s (%d runs measured)\n", D[int((m + 1) / 2)], mx, m }' "$LOG" 2>/dev/null
  printf '\n## CI\n\n'
  g="$(ci_conf "$p")"
  if [ -n "$g" ]; then printf 'registered: Flarmony pushes the last tested commit at night to branch %s and reads the run of %s\n' "$(echo "$g" | cut -d' ' -f2)" "$(echo "$g" | cut -d' ' -f3)"
  else printf 'not registered: Flarmony pushes nothing and reads no CI result for it\n'; fi
  awk -v p="$p" -v f="$f30" '
    function val(k,   i) { for (i = 4; i <= NF; i++) if (index($i, k "=") == 1) return substr($i, length(k) + 2); return "" }
    $2 !~ /^t=/ || $3 !~ /^CI-/ { next }
    { if (val("project") != p || substr($2, 3) + 0 < f) next; c[$3]++; L[++m] = $1 " " $3 " sha=" val("sha") (val("conclusion") != "" ? " conclusion=" val("conclusion") : "") (val("reason") != "" ? " reason=" val("reason") : "") }
    END { printf "events in 30 days:"; for (k in c) printf " %s %d", k, c[k]; printf "%s\n\nthe last 15:\n", (m ? "" : " none")
      for (i = (m > 15 ? m - 14 : 1); i <= m; i++) print L[i] }' "$LOG" 2>/dev/null
  printf '\n## Security\n\n'
  printf 'its runs'"'"' Bash in the OS sandbox: %s\n' "$(sandbox_on "$p" 2>/dev/null && echo yes || echo no)"
  awk -v p="$p" -v f="$f30" '
    function val(k,   i) { for (i = 4; i <= NF; i++) if (index($i, k "=") == 1) return substr($i, length(k) + 2); return "" }
    $2 !~ /^t=/ { next }
    { if (val("project") != p || substr($2, 3) + 0 < f) next }
    $3 == "SECRET-FOUND" || $3 == "SECRET-SCAN-FAILED" || $3 == "PROTECTED" || $3 == "GUARD-BLOCK" || $3 == "CI-PUSH-HELD" { c[$3]++ }
    $3 == "SECRET-FOUND" { S[++s] = $1 " task=" val("task") " kinds=" val("hits") }
    $3 == "PROTECTED" { P[++q] = $1 " task=" val("task") " files=" val("files") }
    $3 == "GUARD-BLOCK" { w = ""; for (i = 4; i <= NF; i++) if ($i ~ /^why=/) w = substr($i, 5, 70); W[w]++ }
    END { printf "in 30 days: a key or token pattern in a task'"'"'s commits (SECRET-FOUND) %d, commits that could not be scanned %d, protected files changed by a task %d, calls the guard blocked %d, night pushes held for a secret %d\n", c["SECRET-FOUND"], c["SECRET-SCAN-FAILED"], c["PROTECTED"], c["GUARD-BLOCK"], c["CI-PUSH-HELD"]
      for (i = 1; i <= s; i++) print "secret: " S[i]
      for (i = 1; i <= q && i <= 20; i++) print "protected: " P[i]
      if (c["GUARD-BLOCK"]) { print "\nwhy the guard blocked (its first words, how many):"; for (w in W) printf "%d %s\n", W[w], w } }' "$LOG" 2>/dev/null
  printf '\n## Audit (the last 90 days)\n\n'
  printf 'Each week three accepted tasks of all projects are picked; the owner or an AI auditor rates each good, ok or\n'
  printf 'bad. The owner'"'"'s rating always wins; an AI'"'"'s bad waits for the owner. task | rated | rating | by\n\n'
  awk -v p="$p" -v f="$f90" '
    function val(k,   i) { for (i = 4; i <= NF; i++) if (index($i, k "=") == 1) return substr($i, length(k) + 2); return "" }
    $2 !~ /^t=/ { next }
    $3 == "RATING" && val("project") == p && substr($2, 3) + 0 >= f { k = val("task"); by = val("by"); if (by == "" || by == "melih") by = "owner"
      if (!(k in T)) O[++m] = k
      if (by == "owner") { T[k] = $1; R[k] = val("rating"); B[k] = by; OW[k] = 1 } else if (!(k in OW)) { T[k] = $1; R[k] = val("rating"); B[k] = by } }
    END { for (i = 1; i <= m; i++) printf "%s | %s | %s | %s\n", O[i], substr(T[O[i]], 1, 10), R[O[i]], B[O[i]]; if (!m) print "(no rated task)" }' "$([ -r "$LOG.old" ] && echo "$LOG.old" || echo /dev/null)" "$LOG" 2>/dev/null
  printf '\n## Decisions\n\n'
  rd="$(reports_dir "$p")"; df="$rd/$DECISIONS_FILE"
  if [ -f "$df" ]; then
    printf 'the decisions file the reviewer keeps (%s, beside the repository): %s lines, last changed %s; its last 60 lines:\n\n' \
      "$DECISIONS_FILE" "$(wc -l < "$df" | tr -d ' ')" "$(fmt_day "$(mtime "$df")")"
    tail -n 60 "$df"
  else
    printf 'no decisions file (%s) in its reports folder\n' "$DECISIONS_FILE"
  fi
}

pappraise_status() {  # pappraise_status status|show <project> [id]: as `appraise status`, for a project's appraisal
  local sub="$1" p="$2" id="${3:-}" dp f s h st w
  dp="$(pappraise_dir "$p")"; st="$dp/state"
  [ -n "$id" ] || id="$(head -n 1 "$dp/last" 2>/dev/null)"
  [ -n "$id" ] || { echo "no appraisal of $p yet"; return 0; }
  case "$id" in *[!A-Za-z0-9_-]*) die "appraise: an appraisal's id" ;; esac
  f="$dp/$id.md"
  if [ "$sub" = show ]; then [ -f "$f" ] || die "appraise: $id has no answer (yet)"; cat "$f"; return 0; fi
  s="$(appraise_score "$f")"
  if [ "$(kv_get "$(appraise_dir)/current" id 2>/dev/null)" = "$id" ]; then echo "RUNNING $id (since $(fmt_dur "$(age "$(appraise_dir)/current")"))"
  elif [ "$(kv_get "$dp/request" id 2>/dev/null)" = "$id" ]; then
    w="$(codex_room_text "$(appraise_dir)/.room_wait")"; echo "WAITING $id (${w:-for the next dispatch, when no other appraisal runs})"
  elif [ -n "$s" ]; then h="$(appraise_high "$f")"; echo "DONE $id score=$s$( [ -z "$h" ] || printf ' high=%s/9' "$h") ($f)"
  elif [ "$(kv_get "$st" end_id)" = "$id" ] && [ "$(kv_get "$st" end_result)" = failed ]; then echo "FAILED $id ($(kv_get "$st" end_reason))"; return 1
  elif [ -f "$f" ] || [ -f "$f.log" ]; then echo "FAILED $id (no score; $( [ -f "$f" ] && echo "$f" || echo "$f.log"))"; return 1
  else echo "UNKNOWN $id"; return 1; fi
}

pappraise_brief() {  # brief: pa|project|every (days|off)|now (idle|waiting|running)|model|score|high|done at|report|
  # failed: reason|its time (the last try, when it is newer than the last score; "-" otherwise)
  local d cp p e st m
  d="$(appraise_dir)"; cp="$(kv_get "$d/current" project 2>/dev/null)"
  for p in $(proj_names); do
    [ "$p" = drill ] && continue
    e="$(proj_appraise_every "$p")"; st=idle; m="$(proj_appraise_model "$p" | tr '|' '/')"
    { [ -f "$d/$p/request" ] || [ -f "$d/$p/request.taken" ]; } && st=waiting; [ "$cp" = "$p" ] && st=running
    if [ ! -f "$d/$p/state" ]; then printf 'pa|%s|%s|%s|%s|-|-|-|-|-|-\n' "$p" "${e:-off}" "$st" "${m:--}"; continue; fi
    awk -F= -v p="$p" -v e="${e:-off}" -v st="$st" -v m="$m" -v dir="$d/$p" '
      { V[$1] = substr($0, length($1) + 2) }
      END { s = V["done_score"]; sc = (s == "" ? "-" : s); hi = (V["done_high"] == "" ? "-" : V["done_high"])
        dt = (V["done_t"] == "" ? "-" : V["done_t"]); fl = (s == "" || V["done_id"] == "" ? "-" : dir "/" V["done_id"] ".md")
        fr = "-"; ft = "-"
        if (V["end_result"] == "failed" && V["end_t"] != "" && (V["done_t"] == "" || V["end_t"] + 0 > V["done_t"] + 0)) { fr = (V["end_reason"] == "" ? "unknown" : V["end_reason"]); ft = V["end_t"] }
        printf "pa|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s\n", p, e, st, (m == "" ? "-" : m), sc, hi, dt, fl, fr, ft }' "$d/$p/state"
  done
}
