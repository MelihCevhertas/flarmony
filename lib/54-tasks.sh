# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). tasks.

# ---- prompt headers: "Model: sonnet" and "When: night" in the first 15 lines

prompt_model() {  # the model a prompt asks for (opus, sonnet, haiku), else nothing
  head -n 15 "$1" 2>/dev/null | sed -n 's/^[Mm]odel:[[:space:]]*\([A-Za-z]*\).*/\1/p' | head -n 1 | tr '[:upper:]' '[:lower:]' | grep -E '^(opus|sonnet|haiku)$'
}
prompt_night() { head -n 15 "$1" 2>/dev/null | grep -Eiq '^When:[[:space:]]*night'; }

# ---- tasks: their commits and their cost

git_head() { git -C "$1" rev-parse --short=10 HEAD 2>/dev/null; }

# ---- commits of tasks that ended before TASK-DONE carried them (3.0.9; from= and to= since 26 Nov 12:32Z): the commits
# made in the task's own time (its start to its end) are its commits, when they are one line of history (the one
# from the parent of the first to the last); else it gets none, rather than another's. ranges/<project>: task|from|to.
ranges_file() { printf '%s/ranges/%s' "$STATE" "$1"; }
EMPTY_TREE=4b825dc642cb6eb9a060e54bf8d69288fbee4904   # git's empty tree: what a repo's first commit is diffed from
task_head() {  # task_head <dir>: the commit a task starts or ends at: HEAD, or the empty tree in a repository with no
  # commit yet, so a new project's first tasks have ranges too (3.0.50: one project's had none); nothing outside
  # a repository
  git_head "$1" && return 0
  git -C "$1" rev-parse --git-dir > /dev/null 2>&1 && printf '%s' "$EMPTY_TREE"
}
TREE_MAX_UNTRACKED=2000   # task_tree: more untracked files than this and the fingerprint is "unknown" (the task is not requeued)
task_tree() {  # task_tree <dir> [<reports dir>]: a fingerprint of what is not committed (tracked changes with their content,
  # the untracked files with theirs), the reports folder left out; nothing outside a repository and nothing when git
  # failed. Read-only: git takes no index lock (3.0.59: a task Claude's limit stopped goes back to the queue only when
  # it changed nothing). 3.0.64: untracked files by content, not only by name (a task that rewrote an
  # untracked file it found was requeued as if it had done nothing), and a git error gives no fingerprint, so an
  # unsure check sends the task to the reviewer instead of back to the queue
  local ex="" f rc=0 n
  git -C "$1" rev-parse --git-dir > /dev/null 2>&1 || return 0
  [ -n "${2:-}" ] && case "$2" in "$1"/*) ex="${2#"$1"/}" ;; esac
  f="$(mktemp "${TMPDIR:-/tmp}/flarmony-tree.XXXXXX")" || return 0
  {
    if git_head "$1" > /dev/null; then
      GIT_OPTIONAL_LOCKS=0 git -C "$1" diff HEAD --no-ext-diff --binary -- . ${ex:+":(exclude)$ex"} || rc=1
    fi
    GIT_OPTIONAL_LOCKS=0 git -C "$1" status --porcelain=v1 --untracked-files=all -- . ${ex:+":(exclude)$ex"} || rc=1
  } > "$f" 2> /dev/null
  # -z: a name git would quote (Turkish letters, spaces) reaches hash-object as it is on disk
  GIT_OPTIONAL_LOCKS=0 git -C "$1" ls-files -z --others --exclude-standard -- . ${ex:+":(exclude)$ex"} > "$f.z" 2> /dev/null || rc=1
  tr '\000' '\n' < "$f.z" > "$f.u"
  n="$(wc -l < "$f.u" | tr -d ' ')"
  if [ "$rc" = 0 ] && [ "${n:-0}" -gt "$TREE_MAX_UNTRACKED" ]; then rc=1; fi
  if [ "$rc" = 0 ] && [ "${n:-0}" -gt 0 ]; then
    (cd "$1" && git hash-object --stdin-paths < "$f.u") >> "$f" 2> /dev/null || rc=1
  fi
  [ "$rc" = 0 ] && cksum < "$f" | awk '{ print $1 "-" $2 }'
  rm -f "$f" "$f.u" "$f.z"
  return 0
}
ranges_backfill() {  # once per project folder that is a git repo; again (hourly, 5 times at most) while git failed
  # for one of its tasks (3.0.56: a failed backfill was never retried; RANGES-RETRY)
  local p dir rf r rc fails k
  [ -f "$LOG" ] && [ -r "$LOG" ] || return 0
  for p in $(proj_names); do
    [ "$p" = drill ] && continue
    # .done2 (3.0.11): first commits; .done3 (3.0.16): branches; .done4 (3.0.51): tasks that made no commit
    rf="$(ranges_file "$p")"; [ -f "$rf.done4" ] && continue
    [ -f "$rf.retry" ] && [ "$(age "$rf.retry")" -lt 3600 ] && continue
    dir="$(proj_path "$p")"; git -C "$dir" rev-parse --git-dir > /dev/null 2>&1 || continue
    mkdir -p "$STATE/ranges"
    # a task without from/to, or (3.0.16) one whose HEAD did not move: it may have committed on another branch
    awk -v p="$p" '$3 == "TASK-DONE" && index(" " $0 " ", " project=" p " ") {
        k = ""; took = ""; f = ""; t = ""
        for (i = 4; i <= NF; i++) { if ($i ~ /^task=/) k = substr($i, 6); if ($i ~ /^took=/) took = substr($i, 6)
          if ($i ~ /^from=/) f = substr($i, 6); if ($i ~ /^to=/) t = substr($i, 4) }
        if (f != "" && t != "" && f != t) next
        if (k != "" && took ~ /^[0-9]+$/) print k, substr($2, 3) - took, substr($2, 3) }' "$LOG" > "$rf.want" || { rm -f "$rf.want"; continue; }
    # the 30 days by Flarmony's clock (3.0.112: git's own --since=30.days counted from the real time; the tests' fixed
    # day, 16 Nov 2026, was over 30 days back from 16 Dec on, and ten tests failed in every tree)
    git -C "$dir" log --all --format='%H %ct %P' --since="@$(( $(now) - 30 * 86400 ))" 2>/dev/null > "$rf.log"
    fails=0
    while read -r t s e; do
      r="$(ranges_one "$dir" "$rf.log" "$s" "$e")"; rc=$?
      [ "$rc" = 2 ] && fails=$(( fails + 1 ))
      [ -n "$r" ] && printf '%s|%s\n' "$t" "$r"
    done < "$rf.want" > "$rf.tmp"
    mv "$rf.tmp" "$rf" || continue   # not kept: not done (3.0.146)
    rm -f "$rf.want" "$rf.log" "$rf.done" "$rf.done2" "$rf.done3"
    k="$(head -n 1 "$rf.retry" 2>/dev/null)"; is_num "$k" || k=0
    if [ "$fails" -gt 0 ] && [ "$k" -lt 5 ]; then
      printf '%s\n' "$(( k + 1 ))" > "$rf.retry"; log_ev RANGES-RETRY "project=$p unknown=$fails try=$(( k + 1 ))"
    else : > "$rf.done4"; rm -f "$rf.retry"; fi
  done
}
ranges_one() {  # ranges_one <dir> <log> <start> <end>: "from|to" of the commits made between start and end, else nothing
  # (and status 2 when a git call failed: unknown, tried again; 3.0.56)
  local first last from n c="" h
  first="$(awk -v s="$3" -v e="$4" '$2 >= s && $2 <= e' "$2" | sort -k2,2n | head -n 1)"
  if [ -z "$first" ]; then
    # no commit in its time on any branch (asked of git itself, not of the 30 days the log reads): it made none, and
    # its range says so, from = to = the last commit before it ended, or the empty tree before the repo's first
    # (3.0.51: such tasks had no range at all)
    # a git that fails is no answer: the range stays unknown (3.0.52: an empty failed result read as none)
    c="$(git -C "$1" log --all -1 --format=%H --since="@$3" --until="@$4" 2>/dev/null)" || return 2
    [ -z "$c" ] || return 0
    h="$(git -C "$1" log --all -1 --format=%H --until="@$4" 2>/dev/null)" || return 2
    h="$(printf '%s' "$h" | cut -c1-10)"; [ -n "$h" ] || h="$EMPTY_TREE"
    printf '%s|%s\n' "$h" "$h"; return 0
  fi
  last="$(awk -v s="$3" -v e="$4" '$2 >= s && $2 <= e' "$2" | sort -k2,2n | tail -n 1 | cut -d' ' -f1)"
  from="$(printf '%s\n' "$first" | cut -d' ' -f3)"
  n="$(awk -v s="$3" -v e="$4" '$2 >= s && $2 <= e' "$2" | wc -l | tr -d ' ')"
  if [ -z "$from" ]; then
    # the task made the repo's first commit (3.0.11, a new project's first task): its diff is from the empty tree
    c="$(git -C "$1" rev-list --count "$last" 2>/dev/null)" || return 2
    [ "$c" = "$n" ] || return 0
    printf '%s|%s\n' "$EMPTY_TREE" "$(git -C "$1" rev-parse --short=10 "$last")"; return 0
  fi
  c="$(git -C "$1" rev-list --count "$from..$last" 2>/dev/null)" || return 2
  [ "$c" = "$n" ] || return 0   # not one line of history (branches, a merge, someone else's commit): no guess
  printf '%s|%s\n' "$(git -C "$1" rev-parse --short=10 "$from")" "$(git -C "$1" rev-parse --short=10 "$last")"
}
# ---- the status of tasks that ended before TASK-DONE took it from the report (3.0.20: FU36, K95, K98, LS6, LS18,
# S39 said done in the log while their report said partial or incomplete): once per project, the report's own word.
# status/<project>: task|status, read by the score card over the log's status.
status_backfill() {
  local p sf
  [ -f "$LOG" ] && [ -r "$LOG" ] || return 0
  for p in $(proj_names); do
    [ "$p" = drill ] && continue
    sf="$STATE/status/$p"; [ -f "$sf.done1" ] && continue
    mkdir -p "$STATE/status" || return 0
    awk -v p="$p" '$3 == "TASK-DONE" && index(" " $0 " ", " project=" p " ") && / status=done( |$)/ {
        for (i = 4; i <= NF; i++) if ($i ~ /^task=/) print substr($i, 6) }' "$LOG" | sort -u | while read -r k; do
      rs="$(task_status "$p" "$k")"
      [ -n "$rs" ] && ! status_ok "$rs" || continue
      printf '%s|%s\n' "$k" "$(printf '%s' "$rs" | LC_ALL=C tr '[:upper:]' '[:lower:]' | sed 's/^[^a-z]*//; s/[^a-z-].*//')"
    done > "$sf.tmp" && mv "$sf.tmp" "$sf" && : > "$sf.done1"
  done
  return 0
}
status_fixes() {  # status_fixes <project>: "task:status task:status" from status/<project>
  awk -F'|' '$2 != "" { printf "%s:%s ", $1, $2 }' "$STATE/status/$1" 2>/dev/null
}

range_between() {  # range_between <dir> <start> <end>: "from|to" of the commits made in that time on any branch
  local lf
  git -C "$1" rev-parse --git-dir > /dev/null 2>&1 || return 0
  lf="$(mktemp "${TMPDIR:-/tmp}/flarmony-rb.XXXXXX")" || return 0   # outside the state folder (a mounted view)
  git -C "$1" log --all --format='%H %ct %P' --max-count=400 > "$lf" 2>/dev/null
  ranges_one "$1" "$lf" "$2" "$3"
  rm -f "$lf"
}

range_of() {  # range_of <project> <task>: "from to" from ranges/<project>, else nothing
  awk -F'|' -v t="$2" '$1 == t { r = $2 " " $3 } END { print r }' "$(ranges_file "$1")" 2>/dev/null
}

# ---- "shipped" (3.0.15, the owner's S5 on 27 Nov): a task the reviewer accepted whose commits change the product.
# A changed file is product code unless it is words (.md .txt .rst), a dotfile or dot-folder at the repo's top
# (.gitignore, .claude/, .github/), or lies in a docs, doc, spec, specs, test, tests, integration_test or e2e folder.
# A task without a known commit range counts as no code: nothing to show for it.
code_file() { printf '%s/code/%s.2' "$STATE" "$1"; }   # .2: 3.0.146, the answers before it took "açıklama.md" for code
code_change() {  # code_change <dir> <from> <to>: 1 if a changed file is product code, else 0; fails when git cannot say
  local l; l="$(git -C "$1" -c core.quotePath=false diff --name-only "$2" "$3" 2>/dev/null)" || return 1
  printf '%s\n' "$l" | sed 's/^"//; s/"$//' | awk '
    { f = $0; low = tolower(f); if (f == "") next
      if (low ~ /\.(md|txt|rst)$/ || f ~ /^\./) next
      if (("/" low "/") ~ /\/(docs?|specs?|tests?|integration_test|e2e)\//) next
      c = 1 }
    END { print c + 0 }'
}
code_tasks() {  # code_tasks <from epoch>: "project task" for tasks ended since whose commits change product code
  local p k f to v dir cf
  task_records "$1" | while IFS='|' read -r _ p k _ _ _ f to _; do
    case "$f" in ""|-) continue ;; esac
    case "$to" in ""|-) continue ;; esac
    cf="$(code_file "$p")"
    v="$(awk -F'|' -v t="$k" -v r="$f|$to" '$1 == t && $2 "|" $3 == r { v = $4 } END { print v }' "$cf" 2>/dev/null)"
    if [ -z "$v" ]; then
      dir="$(proj_path "$p")"
      git -C "$dir" cat-file -e "$to^{commit}" 2>/dev/null || continue   # the commits are gone: unknown, not cached
      [ "$f" = "$EMPTY_TREE" ] || git -C "$dir" cat-file -e "$f^{commit}" 2>/dev/null || continue
      v="$(code_change "$dir" "$f" "$to")" || continue
      { mkdir -p "$STATE/code" && printf '%s|%s|%s|%s\n' "$k" "$f" "$to" "$v" >> "$cf"; } 2>/dev/null   # task|from|to|answer
    fi
    [ "$v" = 1 ] && printf '%s %s\n' "$p" "$k"
  done
  return 0
}

task_records() {  # task_records <from epoch>: K|project|task|start|end|status|from sha|to sha|session for tasks that ended since
  [ -f "$LOG" ] || return 0
  local rf f old=""
  # further back than events.log keeps: its rotated lines too (3.0.46: `tasks --older` was empty after a rotation)
  [ "$1" -lt $(( $(now) - LOG_KEEP_DAYS * 86400 )) ] && [ -f "$LOG.old" ] && old="$LOG.old"
  rf="$(mktemp "${TMPDIR:-/tmp}/flarmony-rg.XXXXXX")" || return 0   # outside the state folder (a mounted view)
  for f in "$STATE"/ranges/*; do
    case "$f" in *.done*|*.want|*.log|*.tmp) continue ;; esac
    [ -f "$f" ] && sed "s/^/${f##*/}|/" "$f"
  done > "$rf" 2>/dev/null
  awk -v from="$1" -v rf="$rf" '
    BEGIN { while ((getline l < rf) > 0) { split(l, a, "|"); RGF[a[1] "|" a[2]] = a[3]; RGT[a[1] "|" a[2]] = a[4] } }
    $2 !~ /^t=[0-9]+$/ { next }
    $3 == "TASK-DONE" {
      t = substr($2, 3) + 0; p = ""; k = ""; st = ""; took = ""; f = "-"; to = "-"; se = "-"
      for (i = 4; i <= NF; i++) {
        j = index($i, "="); if (j < 2) continue
        key = substr($i, 1, j - 1); v = substr($i, j + 1)
        if (key == "project") p = v; else if (key == "task") k = v; else if (key == "status") st = v
        else if (key == "took") took = v; else if (key == "from") f = v; else if (key == "to") to = v
        else if (key == "session") se = v
      }
      # 3.0.9: found afterwards; 3.0.16: also when HEAD did not move (its commits on another branch)
      if ((f == "-" || to == "-" || f == to) && ((p "|" k) in RGF)) { f = RGF[p "|" k]; to = RGT[p "|" k] }
      if (t >= from && p != "") { n++; A[n] = "K|" p "|" k "|" t - took "|" t; ST[n] = st; Z[n] = f "|" to "|" se; LN[p "|" k] = n }
    }
    # its tests failed (3.0.146: it stood there as done, with a green mark)
    $3 == "GATE-FAIL" { p = k = ""; for (i = 4; i <= NF; i++) { if ($i ~ /^project=/) p = substr($i, 9); if ($i ~ /^task=/) k = substr($i, 6) }
      if (((p "|" k) in LN) && ST[LN[p "|" k]] ~ /^done/) ST[LN[p "|" k]] = "gate-failed" }
    END { for (i = 1; i <= n; i++) print A[i] "|" ST[i] "|" Z[i] }' ${old:+"$old"} "$LOG"
  rm -f "$rf"
}

task_costs() {  # C|project|task|start|end|status|$|from|to|method for the last 30 days, newest last; cached in task_costs
  # method "session": the task's own headless session (start-up and subagents included, nothing else); "bucket": the
  # project folder's use in the task's 10-minute buckets (an interactive session, or a run without a session id);
  # "old" (3.0.33): a task ended more than 8 days ago, listed for its commits and reason with no cost (the usage
  # records are read for 8 days: a task's diff and reason were out of the app's reach after 8 days)
  local n b k sid f
  n="$(now)"
  if [ -n "${FLARMONY_MOUNT_ROOT:-}" ]; then cat "$STATE/task_costs" 2>/dev/null; return 0; fi
  b="$STATE/.tc-b.$$"; k="$STATE/.tc-k.$$"
  usage_buckets $(( n - 8 * 86400 )) > "$b"
  # a log that cannot be read is no "no tasks": the last good list stays (3.0.146)
  if ! task_records $(( n - 30 * 86400 )) > "$k" || { [ -e "$LOG" ] && [ ! -r "$LOG" ]; }; then rm -f "$b" "$k"; cat "$STATE/task_costs" 2> /dev/null; return 0; fi
  # S|session|bucket|µ$ from each session's own caches (usage_buckets has just brought them up to date)
  awk -F'|' '$1 == "K" && $9 != "-" && $9 != "" { print $9 }' "$k" | sort -u | while read -r sid; do
    case "$sid" in *[!0-9a-f-]*) continue ;; esac
    for f in "$STATE/usage/"*"_$sid.jsonl" "$STATE/usage/"*"_${sid}_"*; do
      [ -f "$f" ] && awk -v s="$sid" '$1 == "H" { printf "S|%s|%s|%s\n", s, $2, $3 }' "$f"
    done
  done >> "$b"
  awk -F'|' -v fb="$b" -v old=$(( n - 8 * 86400 )) '
    FILENAME == fb { if ($1 == "H") B[$2, $3] += $4; else if ($1 == "S") { S[$2, $3] += $4; HAS[$2] = 1 } next }
    $1 == "K" { nk++; for (i = 1; i <= 9; i++) R[nk, i] = $i; if ($9 in HAS) LASTOF[$9] = nk }
    END {
      for (r = 1; r <= nk; r++) {
        c = 0; m = "bucket"; se = R[r, 9]
        if (R[r, 5] + 0 < old) m = "old"
        else if (se in HAS) {
          # the tasks of one session split it at their ends; the last one takes the rest (its wrap-up)
          m = "session"; lo = (se in PREV) ? int(PREV[se] / 600) + 1 : 0
          hi = (LASTOF[se] == r) ? 1e12 : int(R[r, 5] / 600)
          for (key in S) { split(key, kk, SUBSEP); if (kk[1] == se && kk[2] + 0 >= lo && kk[2] + 0 <= hi) c += S[key] }
          PREV[se] = R[r, 5]
        } else for (x = int(R[r, 4] / 600); x <= int(R[r, 5] / 600); x++) c += B[R[r, 2], x]
        printf "C|%s|%s|%s|%s|%s|%.2f|%s|%s|%s\n", R[r, 2], R[r, 3], R[r, 4], R[r, 5], R[r, 6], c / 1e6, R[r, 7], R[r, 8], m
      } }' "$b" "$k" > "$STATE/task_costs.tmp.$$"
  # shellcheck disable=SC2181  # the awk above is many lines
  if [ $? = 0 ]; then mv "$STATE/task_costs.tmp.$$" "$STATE/task_costs"; else rm -f "$STATE/task_costs.tmp.$$"; fi   # else the last good one stays (3.0.139)
  rm -f "$b" "$k"
  cat "$STATE/task_costs"
}

outcomes() {  # outcomes [older]: O|project|task|accepted or rejected — the reviewers' latest word on each task (REVIEW-OUTCOME);
  # older: the rotated lines too (3.0.146: the older tasks had lost theirs)
  local old=""; [ "${1:-}" = older ] && [ -f "$LOG.old" ] && old="$LOG.old"
  [ -f "$LOG" ] || return 0
  awk '$3 == "REVIEW-OUTCOME" {
      p = ""; k = ""; r = ""
      for (i = 4; i <= NF; i++) { if ($i ~ /^project=/) p = substr($i, 9); else if ($i ~ /^task=/) k = substr($i, 6); else if ($i ~ /^result=/) r = substr($i, 8) }
      if (p != "" && k != "") R[p "|" k] = r }
    END { for (x in R) printf "O|%s|%s\n", x, R[x] }' ${old:+"$old"} "$LOG"
}

cmd_tasks() {  # tasks [project] [--refresh] | tasks <project> --older: the recent tasks with their time, API value and commits
  # (the API value is what the work would have cost through the paid API; on a plan it comes out of the limits)
  local p="" refresh=0 older=0 oc
  while [ $# -gt 0 ]; do
    case "$1" in
      --refresh) refresh=1; shift ;;
      --older) older=1; shift ;;
      *) need_proj "$1"; p="$1"; shift ;;
    esac
  done
  if [ "$older" = 1 ]; then   # 3.0.43 (Codex): tasks that ended 30 to 365 days ago, for their commits and reason, no cost
    [ -n "$p" ] || die "usage: flarmony tasks <project> --older"
    oc="$(mktemp "${TMPDIR:-/tmp}/flarmony-oc.XXXXXX")" || return 0
    outcomes older > "$oc"
    # and each one's reason (R|project|task|reason, 3.0.47: the older rows came without it)
    task_records $(( $(now) - 365 * 86400 )) | awk -F'|' -v fo="$oc" -v p="$p" -v to30=$(( $(now) - 30 * 86400 )) -v rf="$(reasons_file "$p")" '
      BEGIN { while ((getline l < rf) > 0) { k = l; sub(/\|.*/, "", k); w = l; sub(/^[^|]*\|[^|]*\|/, "", w); if (w != "") W[k] = w } }
      FILENAME == fo { R[$2 "|" $3] = $4; next }
      $1 == "K" && $2 == p && $5 + 0 < to30 { r = R[$2 "|" $3]
        printf "C|%s|%s|%s|%s|%s|0.00|%s|%s|old|%s\n", $2, $3, $4, $5, $6, $7, $8, (r == "" ? "-" : r)
        if ($3 in W) { w = W[$3]; gsub(/\|/, "/", w); printf "R|%s|%s|%s\n", $2, $3, w } }' "$oc" -
    rm -f "$oc"; return 0
  fi
  if [ "$refresh" = 1 ] || [ ! -f "$STATE/task_costs" ]; then task_costs > /dev/null; fi
  [ -f "$STATE/task_costs" ] || return 0
  # each row ends with the reviewer's word on the task: accepted, rejected or - (not yet, or not reported)
  oc="$(mktemp "${TMPDIR:-/tmp}/flarmony-oc.XXXXXX")" || return 0
  outcomes > "$oc"
  awk -F'|' -v fo="$oc" -v p="$p" '
    FILENAME == fo { R[$2 "|" $3] = $4; next }
    $1 == "C" && (p == "" || $2 == p) { if (NF == 9) $0 = $0 "|bucket"; r = R[$2 "|" $3]; print $0 "|" (r == "" ? "-" : r) }' "$oc" "$STATE/task_costs"
  rm -f "$oc"
  return 0
}

# ---- work: what each task is, for the app (queued and finished, with a short brief)

# Records (flarmony work <project>), one per task; text fields have | and line breaks made safe:
#   W|project|id|state|order|title|brief|priority|model|when|depends|goal
#      state: running (the executor works on it), next (next_prompt.md), queued, night (waits for the night hours),
#      depends (waits for a task in its "# depends:" line), writing (the reviewer is still writing it)
#   F|project|id|title|brief|goal|result      for every task of the last 30 days in task_costs
# title is the prompt's "# Task <id> — <title>"; brief its "Brief:" line (a sentence in Turkish for the owner, when the
# reviewer wrote one); goal the prompt's text before its first "## " section; result the report's Results section
# (else its last Progress line).
WORK_AWK="$UCUT_AWK$DEPS_AWK"'
function clean(s) { gsub(/\|/, "/", s); gsub(/\r/, "", s); gsub(/[ \t]+/, " ", s); sub(/^ /, "", s); sub(/ $/, "", s); return s }
function cut(s, n) { return (length(s) > n) ? ucut(s, n - 1) "…" : s }
function prompt(f,   l, n, hdr, intro) {
  ID = ""; T = ""; BR = ""; PR = ""; MD = ""; WH = ""; DP = ""; GO = ""; n = 0; hdr = 1; intro = 1
  while ((getline l < f) > 0) {
    n++
    if (T == "" && match(l, /^# Task [A-Za-z0-9_.-]+/)) { ID = substr(l, 8, RLENGTH - 7); l = substr(l, RLENGTH + 1); sub(/^[ ]*(—|–|-)*[ ]*/, "", l); T = l; continue }
    if (n <= 15 && match(l, /^(Brief|Özet):[ ]*/)) { BR = substr(l, RLENGTH + 1); continue }
    if (n <= 15 && match(l, /^Priority:[ ]*/)) { PR = substr(l, RLENGTH + 1); continue }
    if (n <= 15 && match(l, /^Model:[ ]*/)) { MD = substr(l, RLENGTH + 1); continue }
    if (n <= 15 && match(l, /^When:[ ]*/)) { WH = substr(l, RLENGTH + 1); continue }
    if (l ~ /^# depends:/) { l = depids(l); if (l != "") DP = DP (DP == "" ? "" : ",") l; continue }
    if (n <= 15 && l ~ /^Written by:/) continue
    if (l ~ /^## /) intro = 0
    if (intro && l !~ /^# end of prompt/) { sub(/^Context:[ ]*/, "", l); GO = GO " " l }
  }
  close(f)
  T = cut(clean(T), 200); BR = cut(clean(BR), 300); GO = cut(clean(GO), 700)
  PR = clean(PR); MD = clean(MD); WH = clean(WH); DP = clean(DP)
}
function report(f,   l, sec, lastp) {
  RTI = ""; RRES = ""; sec = 0; lastp = ""
  while ((getline l < f) > 0) {
    if (RTI == "" && match(l, /^# Task [A-Za-z0-9_.-]+/)) { l = substr(l, RLENGTH + 1); sub(/^[ ]*(—|–|-)*[ ]*/, "", l); RTI = l; continue }
    if (l ~ /^## /) { sec = (l ~ /^## (Results?|Outcome|Summary|Sonuç|Özet)/) ? 1 : 0; if (l ~ /^## Progress/) sec = 2; continue }
    if (sec == 1) RRES = RRES " " l
    if (sec == 2 && l ~ /[^ \t]/) lastp = l
  }
  close(f)
  if (RRES ~ /^[ \t]*$/) RRES = lastp
  RTI = cut(clean(RTI), 200); RRES = cut(clean(RRES), 700)
}
'
work_records() {  # work_records <project>: W| and F| records (above)
  local p="$1" rd f st cur ord=0 id lst
  rd="$(reports_dir "$p")"
  [ -d "$rd" ] || return 0
  lst="$(mktemp "${TMPDIR:-/tmp}/flarmony-work.XXXXXX")" || return 0
  # W lines in order: the running task, next_prompt.md, then the queue
  if [ "$(kv_get "$EXECS/$p" state 2>/dev/null)" = working ]; then
    cur="$(kv_get "$EXECS/$p" task)"
    f="$rd/prompt_$cur.taken.md"; [ -f "$f" ] || f="$rd/next_prompt.md"
    ord=$(( ord + 1 )); printf 'W|%s|running|%s|%s\n' "$cur" "$ord" "$f" >> "$lst"
  fi
  if [ -f "$rd/next_prompt.md" ] && [ -z "${cur:-}" ]; then
    st=next; prompt_complete "$rd/next_prompt.md" || st=writing
    ord=$(( ord + 1 )); printf 'W|-|%s|%s|%s\n' "$st" "$ord" "$rd/next_prompt.md" >> "$lst"
  fi
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    st=queued
    if ! prompt_complete "$f"; then st=writing
    elif prompt_night "$f" && ! is_night "$(now)"; then st=night
    elif ! deps_done "$p" "$f"; then st=depends; fi
    id="$(basename "$f" .md)"; id="${id#*_}"
    ord=$(( ord + 1 )); printf 'W|%s|%s|%s|%s\n' "$id" "$st" "$ord" "$f" >> "$lst"
  done <<EOF
$(queue_files "$p")
EOF
  # F lines: the tasks of the last 30 days
  [ -f "$STATE/task_costs" ] && awk -F'|' -v p="$p" '$1 == "C" && $2 == p { print $3 }' "$STATE/task_costs" | while read -r id; do
    printf 'F|%s|-|-|%s|%s\n' "$id" "$rd/prompt_$id.taken.md" "$rd/task_$id.md"
  done >> "$lst"
  # F's 8th field (2.5.2): the reviewer's reason (reviewer end --reasons), from $STATE/reasons/<project>
  awk -F'|' -v p="$p" -v rf="$(reasons_file "$p")" "$WORK_AWK"'
    BEGIN { while ((getline l < rf) > 0) { split(l, r, "|"); WHY[r[1]] = r[3] } }
    $1 == "W" { prompt($5); id = $2; if (id == "-") id = (ID == "" ? "?" : ID)
      printf "W|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s\n", p, id, $3, $4, T, BR, PR, MD, WH, DP, GO }
    $1 == "F" { prompt($5); report($6); if (T == "") T = RTI
      printf "F|%s|%s|%s|%s|%s|%s|%s\n", p, $2, T, BR, GO, RRES, clean(WHY[$2]) }' "$lst"
  rm -f "$lst"
}

cmd_work() {  # work <project>: its queued and finished tasks with titles and briefs (W| and F| records)
  local p="${1:-}"
  need_proj "$p"
  work_records "$p"
}
