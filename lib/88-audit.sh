# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). audit.

# ---- the audit (3.0.29, the owner 28 Nov 2026 01:29–01:32; per project since 3.0.73; 3.0.99): who rates the work
# A share of the tasks each project's reviewer accepted is picked (AUDIT-PICK) and rated by that project's auditor:
# the owner by hand (the app's card, `flarmony rate`), or an AI through its adapter audit_run_<name> (claude, codex,
# agy). The AI reads only text (the task's prompt, its report, the reviewer's summary and reason, the diff), with no
# tool or read-only, and writes <reports>/denetim/<id>.md: "RATING: good|ok|bad", then its reasons in the owner's
# language. Its rating counts, kept apart as the AI's (RATING by=<AI>; the score card's output quality). Its "bad"
# becomes a question to the owner (ASK_<OWNER>.md, by Flarmony, with an **Audit:** line) and their answer is the final
# rating. The owner's rating always wins (RATING by=owner; by=melih before 3.0.71), whenever the owner gives it.
# Settings, each project's own: $STATE/projset/<project> auditor=owner|claude|codex|agy|off, auditor_model=<model;
# empty: the AI's own default>, audit_pct=<1–100: the share of its accepted tasks picked; empty: AUDIT_PCT>.
# 3.0.99 (the owner, 6 Dec 16:54: "remove the weekly auditor from the general settings … let them choose a percentage"): there is no
# auditor for the whole of Flarmony any more, nor three picks a week in all. The weekly auditor set before
# ($STATE/projset/_flarmony auditor=, auditor_model=; codex when none) moved once into each project that had none of
# its own (AUDIT-MOVED); a project added after has none (off) until the owner picks one.
AUDIT_PCT_CHOICES="1 2 5 10 20 50 100"

audit_conf() { printf '%s/projset/_flarmony' "$STATE"; }
auditor_known() {  # auditor_known <name>: owner (melih before 3.0.71), or an AI with an adapter in this version
  case "$1" in owner|melih) return 0 ;; esac
  case "$1" in ""|*[!a-z0-9_]*) return 1 ;; esac
  declare -F "audit_run_$1" > /dev/null 2>&1
}
auditor_of() {  # the weekly auditor before 3.0.99 (the move reads it once): the setting, else codex (its default)
  local a; a="$(kv_get "$(audit_conf)" auditor 2>/dev/null)"
  [ "$a" = melih ] && a=owner   # the setting as written before 3.0.71
  if [ -n "$a" ] && auditor_known "$a"; then echo "$a"; else echo codex; fi
}
auditor_model() { kv_get "$(audit_conf)" auditor_model 2>/dev/null; }
audit_moved() { local m; kv_get_v m "$STATE/projset/_flarmony" moved; is_num "$m"; }   # (audit_conf; no subshell, 3.0.109)   # the weekly auditor went into the projects (3.0.99)
audit_migrate() {  # once (3.0.99): the weekly auditor and its model into each project with no auditor of its own; one
  # with its own AI but no model of its own took the weekly auditor's when it was the same AI, and keeps it so. The
  # appraisals keep the Codex model it had as their default (appraise_model). From now on picks come from the projects' shares.
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || return 0
  audit_moved && return 0
  local a m p f own l=""
  a="$(auditor_of)"; m="$(auditor_model)"
  mkdir -p "$STATE/projset"
  for p in $(proj_names); do
    [ "$p" = drill ] && continue
    f="$(projset_file "$p")"; own="$(projset_get "$p" auditor)"
    [ "$own" = melih ] && own=owner
    if [ -z "$own" ]; then
      kv_set "$f" auditor "$a"; kv_set "$f" auditor_model "$m"
      [ "$a" = owner ] || kv_set "$f" auditor_model_for "$a"
      l="$l${l:+,}$p"
    elif [ "$own" = "$a" ] && [ "$a" != owner ] && [ -z "$(projset_get "$p" auditor_model)" ] && [ -n "$m" ]; then
      kv_set "$f" auditor_model "$m"; kv_set "$f" auditor_model_for "$a"
    fi
  done
  [ "$a" = codex ] && [ -n "$m" ] && [ -z "$(kv_get "$(audit_conf)" appraise_model 2>/dev/null)" ] && kv_set "$(audit_conf)" appraise_model "$m"
  kv_set "$(audit_conf)" moved "$(now)"
  log_ev AUDIT-MOVED "projects=${l:--} auditor=$a model=$(clean "${m:--}") pct=$AUDIT_PCT"
}
model_kept() {  # model_kept <settings file> <auditor>: the model there stays when that auditor is set without --model:
  # the owner keeps it for later; an AI keeps only its own (auditor_model_for; none written before M2: Codex's)
  local w
  [ "$2" = owner ] && return 0
  w="$(kv_get "$1" auditor_model_for 2>/dev/null)"
  [ "$w" = "$2" ] || { [ -z "$w" ] && [ "$2" = codex ]; }
}
auditor_names() {  # owner and the AIs with an adapter, comma-separated (in MOTOR_NAMES' order)
  local l=owner f
  for f in $MOTOR_NAMES; do declare -F "audit_run_$f" > /dev/null 2>&1 && l="$l,$f"; done
  echo "$l"
}
proj_auditor() {  # proj_auditor <project>: who rates its picks: its own setting (owner|<AI>|off); none: off (3.0.99),
  # or the weekly auditor while it has not moved into the projects yet
  local a; kv_get_v a "$STATE/projset/$1" auditor
  case "$a" in off) echo off; return 0 ;; melih) echo owner; return 0 ;; esac
  if [ -n "$a" ] && auditor_known "$a"; then echo "$a"
  elif audit_moved; then echo off
  else auditor_of; fi
}
proj_auditor_model() {  # proj_auditor_model <project>: its own model (none: the AI's own default); before the move, an
  # AI with no model of its own took the weekly auditor's when it was the same AI (M2: a Codex model never goes to Claude)
  local m a; kv_get_v m "$STATE/projset/$1" auditor_model; kv_get_v a "$STATE/projset/$1" auditor
  if [ -n "$m" ] || audit_moved; then [ -n "$m" ] && printf '%s\n' "$m"; return 0; fi
  if [ -z "$a" ] || [ "$a" = "$(auditor_of)" ]; then auditor_model; fi
  return 0
}
proj_audit_pct() {  # proj_audit_pct <project>: the share of its accepted tasks picked, percent (its own, else AUDIT_PCT)
  local v; kv_get_v v "$STATE/projset/$1" audit_pct
  { is_num "$v" && [ "$v" -ge 1 ] && [ "$v" -le 100 ]; } || v="$AUDIT_PCT"
  { is_num "$v" && [ "$v" -ge 1 ] && [ "$v" -le 100 ]; } || v=5
  echo "$v"
}
audit_off_projects() {  # the projects whose weekly audit is off, space-separated with a space on each side
  local p l=" "
  for p in $(proj_names); do [ "$(proj_auditor "$p")" = off ] && l="$l$p "; done
  printf '%s' "$l"
}
auditor_label() { case "$1" in owner|melih) echo "$OWNER_NAME" ;; codex) echo Codex ;; claude) echo Claude ;; agy) echo Antigravity ;; *) echo "$1" ;; esac; }
rating_tr() { case "$1" in good) tl iyi good ;; ok) tl "idare eder" ok ;; bad) tl kötü bad ;; *) printf '%s' "$1" ;; esac; echo; }   # the owner's language (3.0.69)

# ---- the picks
audit_week() { week_start "$(now)"; }
rate_picks() {  # rate_picks: the picks of the last 7 days as project|task, in the order they were picked (3.0.99: picks
  # come as tasks are accepted, so the last 7 days; before it the calendar week's three)
  awk -v from=$(( $(now) - 7 * 86400 )) '$3 == "AUDIT-PICK" && substr($2, 3) + 0 >= from {
      p = t = ""; for (i = 4; i <= NF; i++) { if ($i ~ /^project=/) p = substr($i, 9); if ($i ~ /^task=/) t = substr($i, 6) }
      k = p "|" t; if (p != "" && t != "" && !(k in S)) { S[k] = 1; print k } }' "$LOG" 2>/dev/null
}

audit_picked() {  # audit_picked <project> <task>: it was picked or rated before (by anyone)
  awk -v p="$1" -v t="$2" '($3 == "AUDIT-PICK" || $3 == "RATING") && index(" " $0 " ", " project=" p " ") && index(" " $0 " ", " task=" t " ") { f = 1; exit }
      END { exit !f }' "$LOG" 2>/dev/null
}
audit_pick_in() {  # audit_pick_in <project> <task> <percent>: the task is in its project's share: its checksum (the
  # same task is always in or out at the same share; tasks one after another are spread, not taken in runs)
  local h; h="$(printf '%s|%s' "$1" "$2" | cksum | cut -d' ' -f1)"
  [ $(( h % 100 )) -lt "$3" ]
}
audit_pick_tend() {  # dispatch (3.0.99): the tasks accepted since the last look, each picked when it is in its project's
  # share (audit_pct). A project whose audit is off gives none, a drill never; a task picked or rated before stays as
  # it is. A share changed now holds for the tasks accepted from now on (no picks of the past at once). The look ends
  # a minute ago: an event being written meanwhile is read at the next one.
  local f from to p t pc got
  f="$STATE/audit/picked_upto"; to=$(( $(now) - 60 ))
  from="$(head -n 1 "$f" 2>/dev/null)"
  is_num "$from" || from="$(kv_get "$(audit_conf)" moved 2>/dev/null)"
  is_num "$from" || from="$to"
  # the clock was put back (3.0.146): what came since would stay under the old mark for ever
  [ "$from" -le $(( to + 180 )) ] || from=$(( to - 3600 ))
  [ "$to" -gt "$from" ] || return 0
  # a list or a project's settings that cannot be read now are not "no such project", "no audit" (3.0.146)
  [ -r "$PROJECTS" ] || return 0
  # 3.0.139: a log that could not be read, or a pick that could not be written, moves nothing on: the same stretch is
  # looked at again (a task picked before is not picked twice)
  got="$(awk -v from="$from" -v to="$to" '
    function val(k,   i) { for (i = 4; i <= NF; i++) if (index($i, k "=") == 1) return substr($i, length(k) + 2); return "" }
    $2 !~ /^t=/ { next }
    $3 == "REVIEW-OUTCOME" && val("result") == "accepted" { t = substr($2, 3) + 0
      if (t > from && t <= to) { k = val("project") "|" val("task"); if (k !~ /^drill\|/ && k !~ /^\|/ && k !~ /\|$/ && !(k in S)) { S[k] = 1; print k } } }' "$LOG" 2>/dev/null)" || return 0
  while IFS='|' read -r p t; do
    [ -n "$p" ] || continue
    proj_get "$p" 1 > /dev/null 2>&1 || continue
    projset_unread "$p" && return 0
    [ "$(proj_auditor "$p")" = off ] && continue
    audit_picked "$p" "$t" && continue
    pc="$(proj_audit_pct "$p")"
    audit_pick_in "$p" "$t" "$pc" || continue
    log_ev AUDIT-PICK "project=$p task=$(clean "$t") week=$(audit_week) pct=$pc" || return 0
  done <<EOF_PICKS
$got
EOF_PICKS
  mkdir -p "$STATE/audit" && echo "$to" > "$f.tmp.$$" && mv "$f.tmp.$$" "$f"
  return 0
}

audit_status() {  # audit_status: the picks of the last 7 days as project|task|rating|by|state|q|auditor|model
  # rating, by: The owner's last rating, else the AI's ("-": none). state: done (rated) | wait (the AI said bad and the owner is
  # asked, q) | running | queued (the AI rates it next) | failed (the AI could not rate it AUDIT_TRIES times: The owner
  # rates it) | todo (the auditor is the owner) | off (its project's audit is off: only the owner may rate it; 3.0.73).
  # auditor, model: who rates it, its project's (3.0.73; owner|<AI>|off, model "-": the AI's own default)
  local picks am="" cur ct p a m
  picks="$(rate_picks | tr '\n' ' ')"; [ -n "$picks" ] || return 0
  for p in $(rate_picks | cut -d'|' -f1 | awk '!s[$0]++'); do
    a="$(proj_auditor "$p")"; m=""
    case "$a" in owner|off) ;; *) if [ "$AUDIT_AI" = on ]; then m="$(proj_auditor_model "$p")"; else a=owner; fi ;; esac
    am="$am $p=$a=${m:--}"
  done
  cur=""
  ct="$(kv_get "$STATE/audit/current" task 2>/dev/null)"; [ -n "$ct" ] && cur="$(kv_get "$STATE/audit/current" project)|$ct"
  awk -v picks="$picks" -v am="$am" -v cur="$cur" -v max="$AUDIT_TRIES" '
    function val(k,   i) { for (i = 4; i <= NF; i++) if (index($i, k "=") == 1) return substr($i, length(k) + 2); return "" }
    BEGIN { n = split(picks, P, " "); m = split(am, X, " "); for (i = 1; i <= m; i++) { split(X[i], y, "="); AU[y[1]] = y[2]; MO[y[1]] = y[3] } }
    { k = val("project") "|" val("task") }
    $3 == "RATING" { by = val("by"); if (by == "" || by == "melih") by = "owner"
      if (by == "owner") M[k] = val("rating"); else { A[k] = val("rating"); AB[k] = by } }
    $3 == "AUDIT-START" || $3 == "AUDIT-FAILED" { TR[k]++ }
    $3 == "AUDIT-END" && val("rating") == "limit" { TR[k]-- }
    $3 == "AUDIT-ASKED" { Q[k] = val("q") }
    END { for (i = 1; i <= n; i++) { k = P[i]; q = ((k in Q) ? Q[k] : "-"); p = substr(k, 1, index(k, "|") - 1)
        a = AU[p]; if (a == "") a = "owner"; mo = MO[p]; if (mo == "") mo = "-"
        if (k in M) { r = M[k]; b = "owner"; s = "done" }
        else if (k in A) { r = A[k]; b = AB[k]; s = (r == "bad" ? "wait" : "done") }
        else { r = "-"; b = "-"
          if (k == cur) s = "running"; else if (a == "off") s = "off"; else if (a == "owner") s = "todo"; else if (TR[k] >= max) s = "failed"; else s = "queued" }
        print k "|" r "|" b "|" s "|" q "|" a "|" mo } }' "$LOG" 2>/dev/null
}

audit_owner_rated() {  # audit_owner_rated <project> <task> [since]: The owner rated it (at or after since)
  awk -v p="$1" -v t="$2" -v from="${3:-0}" '$3 == "RATING" && index(" " $0 " ", " project=" p " ") && index(" " $0 " ", " task=" t " ") && substr($2, 3) + 0 >= from {
      by = ""; for (i = 4; i <= NF; i++) if ($i ~ /^by=/) by = substr($i, 4)
      if (by == "" || by == "melih" || by == "owner") f = 1 } END { exit !f }' "$LOG" 2>/dev/null
}

audit_bad_open() {  # audit_bad_open <project>: its tasks whose final rating is bad (30 days), the reviewer not yet on them
  local rd t l=""
  rd="$(reports_dir "$1")"
  # shellcheck disable=SC2013  # task ids have no spaces
  for t in $(awk -v p="$1" -v from=$(( $(now) - 30 * 86400 )) '
      function val(k,   i) { for (i = 4; i <= NF; i++) if (index($i, k "=") == 1) return substr($i, length(k) + 2); return "" }
      $3 == "RATING" && val("project") == p { by = val("by"); if (by == "" || by == "melih" || by == "owner") { M[val("task")] = val("rating"); T[val("task")] = substr($2, 3) + 0 } }
      END { for (k in M) if (M[k] == "bad" && T[k] >= from) print k }' "$LOG" 2>/dev/null | sort); do
    [ -f "$rd/denetim/$t.followup" ] || l="$l${l:+,}$t"
  done
  echo "$l"
}

# ---- the AI's audit
audit_prompt() {
  owner_text <<'EOF_AUDIT_PROMPT'
You audit one finished task for <owner>'s spot check of their software projects. An AI tool did the task and another AI reviewer accepted it; you are a second, outside look. Everything you may use is in the file input.md in the current folder: the task's prompt, the executor's report, the reviewer's summary for <owner> and its decision, and the task's diff. Read only that file: open no other file, use no network, run nothing else and change nothing.
Judge the work against its prompt: did it do what was asked, completely and correctly; does the report's evidence (tests, the test gate, checks) hold up against the diff; are there bugs, missed edge cases, security or data risks, or changes nobody asked for.
good: done as asked, no real problem. ok: done, with small gaps or risks. bad: not what was asked, broken, unverified where it matters, or risky.
The first line of your answer is exactly one of: RATING: good / RATING: ok / RATING: bad
Then at most 8 short lines in <asklang> for <owner>: your reasons, the most serious first, with file names as they are. No praise and no summary of the task.
EOF_AUDIT_PROMPT
}

audit_prompt_inline() {  # the same for an auditor that gets the input in its prompt and has no tool (Claude, M2)
  owner_text <<'EOF_AUDIT_PROMPT_INLINE'
You audit one finished task for <owner>'s spot check of their software projects; you are a second, outside look, and the task's own reviewer has already accepted it. Everything you may use is below, after the line "=== INPUT ===": the task's prompt, the executor's report, the reviewer's summary for <owner> and its decision, and the task's diff. You have no tools: judge from that text alone.
Judge the work against its prompt: did it do what was asked, completely and correctly; does the report's evidence (tests, the test gate, checks) hold up against the diff; are there bugs, missed edge cases, security or data risks, or changes nobody asked for.
good: done as asked, no real problem. ok: done, with small gaps or risks. bad: not what was asked, broken, unverified where it matters, or risky.
The first line of your answer is exactly one of: RATING: good / RATING: ok / RATING: bad
Then at most 8 short lines in <asklang> for <owner>: your reasons, the most serious first, with file names as they are. No praise and no summary of the task.
EOF_AUDIT_PROMPT_INLINE
}

audit_input() {  # audit_input <project> <task>: what the auditor reads (its prompt, report, summary, reason, diff)
  local p="$1" t="$2" rd r
  rd="$(reports_dir "$p")"
  printf '# Task %s of the project %s\n\n## The task prompt\n\n' "$t" "$p"
  if [ -f "$rd/prompt_$t.taken.md" ]; then head -n 400 "$rd/prompt_$t.taken.md"; else echo "(not found)"; fi
  printf "\n## The executor's report\n\n"
  if [ -f "$rd/task_$t.md" ]; then head -n 600 "$rd/task_$t.md"; else echo "(not found)"; fi
  printf "\n## The reviewer's summary for %s (%s)\n\n" "$OWNER_NAME" "$ASK_LANG"
  if [ -f "$rd/ozet/$t.md" ]; then head -n 40 "$rd/ozet/$t.md"; else echo "(none)"; fi
  r="$(reason_of "$p" "$t")"
  printf "\n## The reviewer's decision\n\nAccepted. %s\n\n## The diff\n\n" "${r:-(no reason recorded)}"
  cmd_diff "$p" "$t" 2>&1 | head -n 3000
}

audit_run_codex() {  # the adapter: audit_run_<name> <project> <task> <folder with input.md> <out file> <model>
  # starts the audit in the background and prints its pid (or why not, and fails); when it ends it has written
  # <out file> (its answer, or "RATING: failed …") and called `flarmony _audit-ended <project> <task>`
  local cb rs w
  cb="$(codex_bin)" || { echo codex-not-found; return 1; }
  rs="$(codex_read_mode)"; mkdir -p "$STATE/audit"; printf '%s\n' "$rs" > "$STATE/audit/readscope"   # AUDIT-START says it
  if w="$(codex_read_refused "$rs")"; then echo "$w"; return 1; fi   # 3.0.56: AUDIT-FAILED, not the whole disk
  # shellcheck disable=SC2016  # the inner script expands its own variables
  FL_BIN="$cb" FL_DIR="$3" FL_OUT="$4" FL_MODEL="$5" FL_PR="$(audit_prompt)" FL_SELF="$SELF" FL_AP="$1" FL_AT="$2" \
  FL_RS="${rs%% *}" FL_RP="$CODEX_READ_PROFILE" \
    nohup /bin/bash -c 'set -- exec --cd "$FL_DIR"
      if [ "$FL_RS" = profile ]; then set -- "$@" -c "default_permissions=\"flarmony_read\"" -c "permissions.flarmony_read.filesystem=$FL_RP"
      else set -- "$@" -s read-only; fi
      set -- "$@" --ephemeral --skip-git-repo-check
      [ -n "$FL_MODEL" ] && set -- "$@" -m "$FL_MODEL"
      "$FL_BIN" "$@" -o "$FL_OUT.tmp" "$FL_PR" < /dev/null > "$FL_DIR/.codex.log" 2>&1; rc=$?
      if [ -s "$FL_OUT.tmp" ]; then mv "$FL_OUT.tmp" "$FL_OUT"
      else rm -f "$FL_OUT.tmp"; { printf "RATING: failed (codex exit %s)\n" "$rc"; tail -n 5 "$FL_DIR/.codex.log"; } > "$FL_OUT"; fi   # why, too
      "$FL_SELF" _audit-ended "$FL_AP" "$FL_AT"' > /dev/null 2>&1 < /dev/null &
  echo "$!"
}

# Claude Code (M2, architecture §6; the owner 5 Dec 15:32: "can Claude be the auditor …") and the Antigravity CLI
# (3.0.99) as the auditor: the same input, in the prompt, with no tool at all in an empty temporary folder
# (motor_text_start). A claude whose help lacks the flags is not asked: AUDIT-FAILED reason=claude-has-no-tools-flag;
# an agy whose deny is not proven, or with no weekly limit left, neither.
audit_text_run() {  # audit_text_run <motor> <project> <task> <folder with input.md> <out file> <model>
  { audit_prompt_inline; printf '\n=== INPUT ===\n\n'; cat "$4/input.md" 2> /dev/null || true; } > "$4/prompt.txt" || { echo no-prompt; return 1; }
  rm -f "$4/input.md"   # nothing to read in its folder
  motor_text_start "$1" "$4" "$4/prompt.txt" "$5" "$6" RATING _audit-ended "$2" "$3"
}
audit_run_claude() { audit_text_run claude "$@"; }   # the adapter: audit_run_<name> <project> <task> <folder> <out> <model>
audit_run_agy() { audit_text_run agy "$1" "$2" "$3" "$4" ""; }   # agy runs on its own model (no model flag known)

audit_start() {  # audit_start <auditor> <project> <task>: one audit, in the background
  local a="$1" p="$2" t="$3" d rd pid m sb
  rd="$(reports_dir "$p")"; mkdir -p "$rd/denetim" "$STATE/audit"; rm -f "$STATE/audit/readscope"
  d="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-audit.XXXXXX")" || { log_ev AUDIT-FAILED "project=$p task=$t auditor=$a reason=no-temp-folder"; return 0; }   # said, and the next pick gets its turn (3.0.146)
  audit_input "$p" "$t" > "$d/input.md"
  m="$(proj_auditor_model "$p")"   # its project's (3.0.73)
  rm -f "$rd/denetim/$t.md"
  if ! pid="$("audit_run_$a" "$p" "$t" "$d" "$rd/denetim/$t.md" "$m")"; then
    rm -rf "$d"; log_ev AUDIT-FAILED "project=$p task=$t auditor=$a reason=$(clean "${pid:-adapter}")"; return 0
  fi
  printf 'pid=%s\nproject=%s\ntask=%s\ndir=%s\nauditor=%s\npst=%s\n' "$pid" "$p" "$t" "$d" "$a" "$(pid_started "$pid")" > "$STATE/audit/current"
  sb=""; [ -f "$STATE/audit/readscope" ] && sb=" sandbox=$(head -n 1 "$STATE/audit/readscope" | tr ' ' ':')"; rm -f "$STATE/audit/readscope"
  log_ev AUDIT-START "project=$p task=$t auditor=$a model=$(clean "${m:--}")$sb"
}

audit_ended() {  # audit_ended <project> <task>: the AI's rating into the log; its bad becomes a question to the owner
  local p="$1" t="$2" f r a d
  f="$(reports_dir "$p")/denetim/$t.md"
  a="$(kv_get "$STATE/audit/current" auditor 2>/dev/null)"; [ -n "$a" ] || a="$(proj_auditor "$p")"
  case "$a" in off|owner) a=codex ;; esac   # only an AI ends an audit (a current file before 3.0.29 named none: Codex's)
  d="$(kv_get "$STATE/audit/current" dir 2>/dev/null)"
  case "$d" in */flarmony-audit.*) rm -rf "$d" ;; esac
  r="$(head -n 5 "$f" 2>/dev/null | sed -n 's/^[*_ ]*RATING:[*_ ]*\([a-z]*\).*/\1/p' | head -n 1)"
  case "$r" in good|ok|bad|failed) ;; *) r=unclear ;; esac
  # its usage limit: no try of this task, it is rated once the limit is open again (3.0.139)
  [ "$r" = failed ] && limit_hold "$a" "$p" "$f" && r=limit
  # a rating the log did not take is not lost (3.0.146): "current" stays, and the next dispatch says it again
  log_ev AUDIT-END "project=$p task=$t auditor=$a rating=$r" || return 0
  case "$r" in good|ok|bad) log_ev RATING "project=$p task=$t rating=$r by=$a" || return 0 ;; esac
  [ "$r" = bad ] && audit_ask "$p" "$t" "$a"
  rm -f "$STATE/audit/current"
  [ "$a" != codex ] || codex_limit_used
}
cmd_audit_ended() {  # _audit-ended <project> <task>
  need_proj "${1:-}"; [ -n "${2:-}" ] || die "usage: flarmony _audit-ended <project> <task>"
  audit_ended "$1" "$2"
}

audit_ask() {  # audit_ask <project> <task> <auditor>: the AI said bad: The owner gives the final rating (unless the owner did)
  local p="$1" t="$2" a="$3" why lab gen dat
  audit_owner_rated "$p" "$t" && return 0
  lab="$(auditor_label "$a")"
  # Turkish case endings follow the name's sound (3.0.99: Claude'un, Antigravity'nin; before it every name took 'in)
  case "$a" in claude) gen="Claude'un"; dat="Claude'a" ;; agy) gen="Antigravity'nin"; dat="Antigravity'ye" ;; *) gen="${lab}'in"; dat="${lab}'e" ;; esac
  why="$(sed '1d' "$(reports_dir "$p")/denetim/$t.md" 2>/dev/null | tr '\n|' '  ' | sed 's/  */ /g; s/^ //; s/ $//' | reason_cut 700)"
  [ -n "$why" ] || why="$(tl yazmadı "none written")"
  case "$why" in *[.!?]|*…) ;; *) why="$why." ;; esac
  ASKS_PEND=1 ASKS_THEN="AUDIT-ASKED|project=$p task=$t q={q} auditor=$a" asks_add "$p" "$t" "$(tl "Denetim: $lab $t için \"kötü\" dedi. Senin notun ne?" "Audit: $lab rated $t \"bad\". What is your rating?")" \
    "$(tl "${gen} gerekçesi: ${why} Senin cevabın son not olur, ${gen} notunun yerine sayılır. Gerekçenin tamamı uygulamadaki denetim kartında; görevin farkı görev numarasından açılır." "${lab}'s reasons: ${why} Your answer is the final rating and replaces ${lab}'s. The full reasons are on the audit card in the app; the task's diff opens from its number.")" \
    "$(tl "A) Kötü (${dat} katılıyorum). B) İdare eder. C) İyi." "A) Bad (I agree with ${lab}). B) OK. C) Good.")" \
    "$(tl "Önerim yok: bu senin bakışın. Gerekçeyi ve farkı okuyup sen karar ver." "No recommendation: this is your view. Read the reasons and the diff and decide.")" medium "**Audit:** $t $a bad"
  [ -n "$ASKS_LAST" ] || return 0
  log_ev AUDIT-ASKED "project=$p task=$t q=$ASKS_LAST auditor=$a"
}

audit_answer_rating() {  # audit_answer_rating <text>: bad|ok|good from the owner's words (A/B/C or the word), else nothing
  # a condition or a question back ("kötü ama…", "neden?", "iyi değil") rates nothing: the question stays for them
  local a; a="$(ask_fold "$1")"
  printf '%s' "$a" | grep -Eq '\?|(^|[^a-z0-9])(ama|fakat|ancak|degil|eger|sadece|yalniz|yalnizca|sartiyla|but|not|isn.t|if|unless|only|provided)([^a-z0-9]|$)' && return 0   # "good if the tests pass" (3.0.146)
  if printf '%s' "$a" | grep -Eq '^[[:space:]]*(a([).:,]|[[:space:]]|$)|(kotu|kotuydu|bad)([^a-z0-9]|$))'; then echo bad
  elif printf '%s' "$a" | grep -Eq '^[[:space:]]*(b([).:,]|[[:space:]]|$)|idare|ok([[:space:].,!]|ay|$)|fine)'; then echo ok
  elif printf '%s' "$a" | grep -Eq '^[[:space:]]*(c([).:,]|[[:space:]]|$)|(iyi|iyiydi|iyidir|good)([^a-z0-9]|$))'; then echo good
  fi
  return 0
}

ask_close() {  # ask_close <project> <Qn> <note>: Flarmony's own question is settled ("answered"; an empty answer gets the
  # note). 1 when it could not be written, or the questions file is not there just now: the caller says nothing yet and
  # the next dispatch tries again (3.0.138: a failed write left a torn copy beside the file and AUDIT-CLOSED was logged,
  # the question open for good). 3 when the file is there and the question is not in it: somebody took it out (3.0.139)
  local f tmp rc=1 why=close; f="$(reports_dir "$1")/$ASK_FILE"
  if [ ! -f "$f" ]; then why=no-file
  elif file_lock "$f"; then
    tmp="$(dirname "$f")/.$ASK_FILE.tmp.$$"
    awk -v id="$2" -v note="$3" '
      /^## / { cur = 0 }
      /^## Q[0-9]+[ \t]/ { cur = ($2 == id); if (cur) { found = 1; sub(/[^ \t]+[ \t]*$/, "answered") } }
      cur && /^\*\*Answer:\*\*[ \t]*$/ && note != "" { $0 = "**Answer:** " note }
      { print }
      END { exit (found ? 0 : 3) }' "$f" > "$tmp"
    rc=$?
    [ "$rc" = 0 ] && { mv "$tmp" "$f" || rc=1; }
    rm -f "$tmp"; file_unlock "$f"
    case "$rc" in 0|3) return "$rc" ;; esac
  fi
  # said once for each question and reason, not at every dispatch
  grep -qF "key=ask project=$1 pending=1 reason=$why q=$2" "$LOG" 2> /dev/null ||
    log_ev STATE-WRITE-FAILED "file=$(clean "$f") key=ask project=$1 pending=1 reason=$why q=$(clean "$2")"
  return 1
}

audit_answers_tend() {  # the owner's answer to an Audit question is their rating; one the owner rated in the app meanwhile is closed
  local p q t at ta via ans r c
  awk '$3 == "AUDIT-ASKED" || $3 == "AUDIT-CLOSED" { p = t = q = ""
         for (i = 4; i <= NF; i++) { if ($i ~ /^project=/) p = substr($i, 9); if ($i ~ /^task=/) t = substr($i, 6); if ($i ~ /^q=/) q = substr($i, 3) }
         if (p == "" || q == "") next
         if ($3 == "AUDIT-ASKED") { A[p " " q] = t " " substr($2, 3) } else delete A[p " " q] }
       END { for (k in A) print k, A[k] }' "$LOG" 2>/dev/null | while read -r p q t at; do
    proj_get "$p" 1 > /dev/null 2>&1 || continue
    if audit_owner_rated "$p" "$t" "$at"; then
      ask_close "$p" "$q" "$(tl "$OWNER_NAME denetim kartından puanladı." "$OWNER_NAME rated it on the audit card.") (Flarmony, $(fmt_local "$(now)") $TZ_LABEL)"; c=$?
      [ "$c" = 1 ] && continue
      log_ev AUDIT-CLOSED "project=$p q=$q task=$t via=rating$([ "$c" = 3 ] && echo " question=gone")"
      continue
    fi
    # only the owner's answer: one recorded by Flarmony through the app or their chat, or one they said was theirs (3.0.146)
    via="$(awk -v p="$p" -v q="$q" -v from="$at" '$3 ~ /^ASK-(ANSWERED|ANSWER-CONFIRMED|REOPENED|UNCLEAR)$/ && substr($2, 3) + 0 >= from && index(" " $0 " ", " project=" p " ") && index(" " $0 " ", " q=" q " ") {
        v = ""; for (i = 4; i <= NF; i++) if ($3 ~ /^ASK-ANSWER/ && $i ~ /^via=/) v = substr($i, 5) " " substr($2, 3) } END { print v }' "$LOG" 2>/dev/null)"
    # the log could not take it then (3.0.146): their answer all the same
    if [ -z "$via" ] && [ "$(kv_get "$(asks_seen_file "$p")" "$q.tracked" 2> /dev/null)" = 1 ]; then case "$(ask_kind "$p" "$q")" in replied\|*) via="app $(now)" ;; esac; fi
    ta="${via#* }"; via="${via%% *}"
    case "$via" in app|chat) ;; *) continue ;; esac
    ans="$(awk -v q="$q" '/^## Q[0-9]+ /{c=($2==q)} c && /^\*\*Answer:\*\*/{sub(/^\*\*Answer:\*\*[ \t]*/,""); print; exit}' "$(reports_dir "$p")/$ASK_FILE" 2>/dev/null)"
    [ -n "$ans" ] || continue   # open again, or its answer taken out
    r="$(audit_answer_rating "$ans")"
    if [ -z "$r" ]; then   # an old one was settled another way
      [ $(( $(now) - ta )) -ge 86400 ] || ask_unclear "$p" "$q" "A / B / C"
      continue
    fi
    ask_close "$p" "$q" "" || continue   # its answer was read from the file just now: it is there
    log_ev RATING "project=$p task=$t rating=$r by=owner via=ask q=$q"
    log_ev AUDIT-CLOSED "project=$p q=$q task=$t via=$via rating=$r"
  done
  return 0
}

audit_tend() {  # dispatch, on the Mac: the week's picks, the owner's answers, then the AI's next audit (one at a time,
  # by the auditor of its project)
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || return 0
  mkdir -p "$STATE/audit"
  audit_migrate; audit_pick_tend; audit_answers_tend; audit_models_tend
  local a cur pid p t s rd at
  [ "$AUDIT_AI" = on ] || return 0
  halted && return 0; net_held && return 0   # nothing new starts (3.0.143); the picks stay queued
  cur="$STATE/audit/current"
  if run_is_own "$cur"; then
    awake_over "$cur" "$AUDIT_MAX_MIN" || return 0
    # one that hangs held up every project's audits (3.0.146): ended, and tried again as one that failed
    stop_tree "$(kv_get "$cur" pid)" 5
    log_ev AUDIT-FAILED "project=$(kv_get "$cur" project) task=$(kv_get "$cur" task) auditor=$(kv_get "$cur" auditor) reason=timeout"
  fi
  if [ -f "$cur" ]; then   # one that ended without telling (stopped, the Mac slept through it): ended now
    p="$(kv_get "$cur" project)"; t="$(kv_get "$cur" task)"
    if [ -n "$t" ] && proj_get "$p" 1 > /dev/null 2>&1; then audit_ended "$p" "$t"; else rm -f "$cur"; fi
  fi
  # a pick is queued only when its project's auditor is an AI (each project's own)
  while IFS='|' read -r p t _ _ s _ a _; do
    [ "$s" = queued ] || continue
    auditor_known "$a" && [ "$a" != owner ] || continue
    motor_held "$a" && continue   # its limit (USAGE-LIMIT says until when): the pick stays queued
    rd="$(reports_dir "$p")"; [ -d "$rd" ] || continue
    # the reviewer's Turkish summary is part of what the auditor reads: a fresh pick waits a while for it
    if [ ! -f "$rd/ozet/$t.md" ]; then
      at="$(awk -v p="$p" -v t="$t" '$3 == "AUDIT-PICK" && index(" " $0 " ", " project=" p " ") && index(" " $0 " ", " task=" t " ") { a = substr($2, 3) } END { print a }' "$LOG" 2>/dev/null)"
      is_num "$at" && [ $(( $(now) - at )) -lt $(( AUDIT_OZET_WAIT_MIN * 60 )) ] && continue
    fi
    # the rest of Codex's limits is the owner's (3.0.142): the pick stays queued, said once for each wait
    if [ "$a" = codex ] && ! codex_audit_room; then
      codex_room_said "$STATE/audit/room_wait" || log_ev AUDIT-WAIT "project=$p task=$t auditor=codex reason=room $CR_WHY"
      continue
    fi
    [ "$a" != codex ] || { rm -f "$STATE/audit/room_wait"; codex_limit_used; }
    audit_start "$a" "$p" "$t"
    return 0
  done <<EOF_AUDIT
$(audit_status)
EOF_AUDIT
  return 0
}

# ---- the AI's models (the app's suggestions): Codex's own list, ~/.codex/models_cache.json
audit_models_file() { printf '%s/.codex/models_cache.json' "$HOME"; }
audit_models_read() {  # the model names Codex's picker lists, one per line (hidden ones left out)
  local f; f="$(audit_models_file)"; [ -f "$f" ] || return 0
  if command -v jq > /dev/null 2>&1; then
    jq -r '(if type == "object" then (.models // .data // []) else . end) | if type == "array" then .[] else empty end
      | select(type == "object") | select((.visibility // "list") != "hide") | (.slug // .id // .model // empty)' "$f" 2>/dev/null
  else
    # shellcheck disable=SC2020  # each of the three characters becomes a line break
    tr ',{}' '\n\n\n' < "$f" | sed -n 's/.*"slug"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p'
  fi | grep -E '^[A-Za-z0-9][A-Za-z0-9._:-]{0,63}$' | awk '!s[$0]++' | head -n 30
}
audit_models_tend() {  # a newer cache: its names into $STATE/audit/models (a mounted view cannot read ~/.codex)
  local f c; f="$(audit_models_file)"; c="$STATE/audit/models"
  [ -f "$f" ] || return 0
  [ -f "$c" ] && [ "$(mtime "$c")" -ge "$(mtime "$f")" ] && return 0
  audit_models_read > "$c.tmp.$$" && mv "$c.tmp.$$" "$c"
}
audit_models() {  # M|<model> for each suggestion
  if [ -z "${FLARMONY_MOUNT_ROOT:-}" ] && [ -f "$(audit_models_file)" ]; then audit_models_read
  else cat "$STATE/audit/models" 2>/dev/null; fi | sed 's/^/M|/'
}

# ---- the commands
cmd_auditor() {  # auditor [show] | auditor models. Who audits is set per project (3.0.99): project set <p> auditor …
  local p m
  case "${1:-show}" in
    show)   # AUDITOR|project|owner|<AI>|off|model or -|percent, and the auditors there are (AUDITORS|owner,<AI>,…)
      for p in $(proj_names); do
        [ "$p" = drill ] && continue
        m="$(proj_auditor_model "$p" | head -n 1)"
        printf 'AUDITOR|%s|%s|%s|%s\n' "$p" "$(proj_auditor "$p")" "${m:--}" "$(proj_audit_pct "$p")"
      done
      printf 'AUDITORS|%s\n' "$(auditor_names)" ;;
    models) audit_models ;;
    set) die "the auditor is set per project since 3.0.99: flarmony project set <project> auditor $(auditor_names | sed 's/,/|/g')|off [--model <model>|--model default], and its share: flarmony project set <project> audit <percent>" ;;
    *) die "usage: flarmony auditor [show] | auditor models (each project's own: flarmony project set <project> auditor …)" ;;
  esac
}

cmd_rate() {  # rate [--from-chat] <project> <task> good|ok|bad | rate picks | rate status: The owner's rating, always the final one
  local via=app p t r
  # alone they are lists; before a task they are a project of that name (3.0.146: its rating was "saved" and was not)
  if [ $# -le 1 ]; then case "${1:-picks}" in picks) rate_picks; return 0 ;; status) audit_status; return 0 ;; esac; fi
  # a run never rates work, its own or another's (FL_P is set for the agent and all it starts)
  if [ -n "${FL_P:-}" ]; then
    log_ev GUARD-BLOCK "project=$(clean "$FL_P") task=$(clean "$(kv_get "$EXECS/$FL_P" task 2>/dev/null)") tool=cli why=rate-from-a-run"
    die "a rating is $OWNER_NAME's: a run of $FL_P never gives one"
  fi
  if [ "${1:-}" = --from-chat ]; then via=chat; shift
  elif [ -n "${FLARMONY_MOUNT_ROOT:-}" ]; then
    die "only $OWNER_NAME rates (from a mounted view only with --from-chat, when $OWNER_NAME gave the rating in the chat)"
  fi
  p="${1:-}"; t="${2:-}"; r="${3:-}"
  need_proj "$p"; [ -n "$t" ] || die "usage: flarmony rate [--from-chat] <project> <task> good|ok|bad"
  case "$r" in good|ok|bad) ;; *) die "rate: good, ok or bad" ;; esac
  log_ev RATING "project=$p task=$(clean "$t") rating=$r by=owner via=$via" || die "$(tl "not kaydedilemedi: $LOG yazılamıyor" "the rating could not be saved: $LOG cannot be written")"
  # an Audit question about it is settled by this (on the Mac at once; from a chat at the next dispatch)
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] && audit_answers_tend
  echo "RATED $p $t $r"
}
