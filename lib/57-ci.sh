# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). ci: the nightly push and the GitHub Actions run it starts.
#
# 3.0.60 (the owner, 2 Dec 2026: every project gets CI; push once a day, at night; CD only from their own tags). A project
# with a CI record (`flarmony project ci <p> --set <owner/repo>`, rollout/<p>/ci.txt) is pushed by Flarmony once a
# night: the last commit that passed its test gate (ok_head; with no gate, the last task that ended done), on its main
# branch, fast-forward only, after the secret scan, its own pre-push hooks run. Executors never push such a project
# (the guard, ci_push_block). The run of its workflow for that commit is read with gh; a failed one becomes
# R/CI_FAILED.md and the verdict CI-FAILED for the reviewer, who queues one P1 fix. Nothing here deploys, tags or
# releases. State: $STATE/ci/<p> (key=value).

ci_file() { printf '%s/rollout/%s/ci.txt' "$CONF_DIR" "$1"; }
ci_conf() {  # ci_conf <project>: "<owner/repo> <branch> <workflow>" of its CI record, else nothing
  local r b w
  read -r r b w _ <<EOF_CI
$(head -n 1 "$(ci_file "$1")" 2>/dev/null | tr -d '\r')
EOF_CI
  [ -n "$r" ] || return 0
  printf '%s %s %s' "$r" "${b:-main}" "${w:-ci.yml}"
}
ci_state() { printf '%s/ci/%s' "$STATE" "$1"; }
ci_night() { echo $(( ($1 + TZ_OFFSET_SEC - NIGHT_FROM * 3600) / 86400 )); }   # one number per night, local time
ci_short() { printf '%s' "$1" | cut -c1-10; }
or_dash() { if [ -n "${1:-}" ]; then printf '%s' "$1"; else printf -- '-'; fi; }

gh_bin() {  # gh: FLARMONY_GH (tests), else PATH, else where Homebrew puts it
  local g
  if [ -n "${FLARMONY_GH:-}" ]; then [ -x "$FLARMONY_GH" ] && { echo "$FLARMONY_GH"; return 0; }; return 1; fi
  g="$(command -v gh 2>/dev/null)"; [ -n "$g" ] && { echo "$g"; return 0; }
  while IFS= read -r g; do [ -n "$g" ] && [ -x "$g" ] && { echo "$g"; return 0; }; done <<EOF_GH
$(plat_gh_paths)
EOF_GH
  return 1
}
ci_gh() {  # ci_gh <seconds> <gh arguments…>: gh with a time limit (its output; 124 when it ran too long, 127 no gh)
  local s="$1" g o pid i=0 rc
  shift
  g="$(gh_bin)" || return 127
  o="$(mktemp "${TMPDIR:-/tmp}/flarmony-gh.XXXXXX")" || return 1
  ( GH_PROMPT_DISABLED=1 GH_NO_UPDATE_NOTIFIER=1 "$g" "$@" > "$o" 2>&1 < /dev/null; echo "$?" > "$o.rc" ) &
  pid=$!
  while kill -0 "$pid" 2>/dev/null && [ "$i" -lt "$s" ]; do sleep 1; i=$((i + 1)); done
  if kill -0 "$pid" 2>/dev/null; then kill_tree "$pid"; wait "$pid" 2>/dev/null; rm -f "$o" "$o.rc"; return 124; fi
  wait "$pid" 2>/dev/null
  rc="$(cat "$o.rc" 2>/dev/null)"; is_num "$rc" || rc=1
  cat "$o"; rm -f "$o" "$o.rc"
  return "$rc"
}

ci_remote_ok() {  # ci_remote_ok <dir> <owner/repo>: its origin is that GitHub repository (https or ssh, .git or not), where it
  # fetches from and everywhere it pushes to (3.0.146: a push address of its own sent the commits elsewhere)
  local u l r n=0
  # (how this machine reaches GitHub, url.*.pushInsteadOf, is its own)
  l="$(git -C "$1" remote get-url --all origin 2>/dev/null)" || return 1
  u="$(git -C "$1" config --get-all remote.origin.pushurl 2>/dev/null)"; [ -z "$u" ] || l="$l
$u"
  r="$(printf '%s' "$2" | LC_ALL=C tr '[:upper:]' '[:lower:]')"
  while IFS= read -r u; do
    u="$(printf '%s' "$u" | LC_ALL=C tr '[:upper:]' '[:lower:]')"; u="${u%/}"; u="${u%.git}"
    case "$u" in *github.com/"$r"|*github.com:"$r") n=$(( n + 1 )) ;; *) return 1 ;; esac
  done <<EOF_RU
$l
EOF_RU
  [ "$n" -ge 1 ]
}

ci_wf_in() {  # ci_wf_in <dir> <commit> <workflow file>: that commit has .github/workflows/<file> (3.0.61)
  git -C "$1" cat-file -e "$2:.github/workflows/$3" 2>/dev/null
}
ci_github() { git -C "$1" remote -v 2> /dev/null | grep -qi 'github\.com[:/]'; }   # ci_github <folder>: a remote of it is on GitHub
ci_wf_fact() {  # ci_wf_fact <project>: "ok|<path>" or "missing|<path>" on its main branch (record's, else HEAD); "-|-"
  local p="$1" c dir br wf r
  c="$(ci_conf "$p")"; dir="$(proj_path "$p")"
  if [ -n "$c" ]; then read -r _ br wf <<EOF_C
$c
EOF_C
    r="refs/heads/$br"
  else wf=ci.yml; r=HEAD; fi
  git -C "$dir" rev-parse -q --verify "$r^{commit}" > /dev/null 2>&1 || { echo "-|-"; return 0; }
  if ci_wf_in "$dir" "$r" "$wf"; then echo "ok|.github/workflows/$wf"
  elif [ -z "$c" ] && ! ci_github "$dir"; then echo "-|-"   # no GitHub: nothing would run it (3.0.144: a new project's first task was CI)
  else echo "missing|.github/workflows/$wf"; fi
}
ok_head_set() {  # ok_head_set <project> <commit>: the last commit Flarmony may push for it (a task's end that passed)
  { [ -n "$2" ] && [ "$2" != "$EMPTY_TREE" ]; } || return 0
  kv_set "$EXECS/$1" ok_head "$2" ok_gate "$(gate_mark "$1")"
}
ci_ok_backfill() {  # a project's last tested commit from before 3.0.60: its last task's end (last_head, else TASK-DONE's
  # to= in events.log) when that task passed its gate, or ended done in a project with no gate
  local p="$1" e="$EXECS/$1" lt h
  [ -z "$(kv_get "$e" ok_head 2>/dev/null)" ] || return 0
  lt="$(kv_get "$e" last_task 2>/dev/null)"; [ -n "$lt" ] || return 0
  if [ -n "$(gate_cmd "$p")" ]; then
    { [ "$(kv_get "$e" gate_task)" = "$lt" ] && [ "$(kv_get "$e" gate_result)" = pass ]; } || return 0
  else
    [ "$(kv_get "$e" last_status)" = "done" ] || return 0
  fi
  h="$(kv_get "$e" last_head 2>/dev/null)"
  [ -n "$h" ] || h="$(grep " TASK-DONE project=$p task=$lt " "$LOG" 2>/dev/null | tail -n 1 | sed -n 's/.* to=\([^ ]*\).*/\1/p')"
  ok_head_set "$p" "$h"
}

# ---- the nightly push

ci_tend() {  # ci_tend <project> (dispatch): stop a push that runs too long; read a pushed commit's run; push at night
  local p="$1" c f n st s pid
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || return 0
  c="$(ci_conf "$p")"; [ -n "$c" ] || return 0
  f="$(ci_state "$p")"; n="$(now)"
  mkdir -p "$STATE/ci" || return 0
  st="$(kv_get "$f" state 2>/dev/null)"
  if [ "$st" = pushing ]; then
    s="$(kv_get "$f" since)"; pid="$(kv_get "$f" pid)"
    if is_num "$s" && [ "$CI_PUSH_MAX_MIN" -gt 0 ] && [ $(( n - s )) -ge $(( CI_PUSH_MAX_MIN * 60 )) ]; then
      kv_set "$f" state idle || return 0
      kv_set "$f" last_try "$n"
      log_ev CI-PUSH-TIMEOUT "project=$p sha=$(ci_short "$(kv_get "$f" sha)") took=$(( n - s ))"
      pid_is "$pid" "$(kv_get "$f" pst 2> /dev/null)" && stop_tree "$pid" 5
    elif is_num "$pid" && ! pid_is "$pid" "$(kv_get "$f" pst 2> /dev/null)" && [ "$(age "$f")" -gt 60 ]; then
      # its process is gone without a result (the Mac restarted): free again, tried again later this night
      kv_set "$f" state idle && log_ev CI-PUSH-FAILED "project=$p sha=$(ci_short "$(kv_get "$f" sha)") rc=- reason=lost try=$(kv_get "$f" tries)"
    fi
    return 0
  fi
  # a failed run whose report could not be written then (3.0.146)
  if [ -n "$(kv_get "$f" note_due 2> /dev/null)" ]; then
    read -r s pid st <<EOF_ND
$c
EOF_ND
    ci_failed_note "$p" "$s" "$(kv_get "$f" pushed)" "$(kv_get "$f" run)" "$(kv_get "$f" url)" "$(kv_get "$f" conclusion)" "$st" && kv_set "$f" note_due ""
  fi
  if [ "$(kv_get "$f" result 2>/dev/null)" = waiting ]; then
    ci_poll "$p"
    # a run that stays queued at GitHub for half a day keeps no later night's commit here (3.0.146)
    s="$(kv_get "$f" pushed_at 2> /dev/null)"; { is_num "$s" && [ $(( n - s )) -ge 43200 ]; } || return 0
  fi
  ci_push_start "$p"
  return 0
}

ci_push_start() {  # ci_push_start <project>: at night, once a night, push its last tested commit (in the background)
  local p="$1" c f n nk sha full dir repo br t lt reason=""
  [ "$CI_PUSH" = on ] || return 0
  halted && return 0
  n="$(now)"; is_night "$n" || return 0
  c="$(ci_conf "$p")"; f="$(ci_state "$p")"; nk="$(ci_night "$n")"
  [ "$(kv_get "$f" night 2>/dev/null)" = "$nk" ] && return 0   # done for this night (pushed, nothing new, or given up)
  if [ "$(kv_get "$f" tries_night 2>/dev/null)" = "$nk" ]; then
    t="$(kv_get "$f" tries)"; is_num "$t" || t=0
    lt="$(kv_get "$f" last_try)"
    is_num "$lt" && [ $(( n - lt )) -lt 1800 ] && return 0   # a failed try waits half an hour
    if [ "$t" -ge 3 ]; then kv_set "$f" night "$nk"; log_ev CI-PUSH-SKIPPED "project=$p reason=tries sha=-"; return 0; fi
  else t=0; fi
  read -r repo br _ <<EOF_C
$c
EOF_C
  dir="$(proj_path "$p")"
  ci_ok_backfill "$p"
  sha="$(kv_get "$EXECS/$p" ok_head 2>/dev/null)"
  if [ -z "$sha" ]; then reason=no-tested-commit
  # let through while the project had no test gate, and it has one now (3.0.146): once the gate passed
  elif [ "$(kv_get "$EXECS/$p" ok_gate 2> /dev/null)" = none ] && [ "$(gate_mark "$p")" = gate ]; then reason=no-tested-commit
  elif ! full="$(git -C "$dir" rev-parse -q --verify "$sha^{commit}" 2>/dev/null)"; then reason=no-commit
  elif ! ci_remote_ok "$dir" "$repo"; then reason=remote
  elif ! git -C "$dir" merge-base --is-ancestor "$full" "refs/heads/$br" 2>/dev/null; then reason=not-on-branch
  elif [ "$(git -C "$dir" rev-parse -q --verify "refs/remotes/origin/$br" 2>/dev/null)" = "$full" ] || [ "$(kv_get "$f" pushed)" = "$full" ]; then reason=up-to-date
  fi
  if [ -n "$reason" ]; then
    # not the night's end: a gate that passes later this night still gets its push. Said once a night.
    [ "$reason" = up-to-date ] && return 0
    [ "$(kv_get "$f" skipped 2>/dev/null)" = "$nk:$reason" ] && return 0
    kv_set "$f" skipped "$nk:$reason" && log_ev CI-PUSH-SKIPPED "project=$p reason=$reason sha=$(ci_short "${sha:--}")"
    return 0
  fi
  kv_set "$f" tries_night "$nk"; kv_set "$f" tries $(( t + 1 )); kv_set "$f" last_try "$n"
  kv_set "$f" sha "$full" since "$n" pid "" pst "" state pushing || return 0
  mkdir -p "$(runs_dir "$p")"
  log_ev CI-PUSH-START "project=$p sha=$(ci_short "$full") branch=$(clean "$br") try=$(( t + 1 ))"
  nohup "$SELF" _ci-push "$p" "$full" > "$(runs_dir "$p")/ci_push.log" 2>&1 < /dev/null &
  t="$!"; kv_set "$f" pid "$t" pst "$(pid_started "$t")"
  return 0
}

cmd_ci_push() {  # _ci-push <project> <commit>: the secret scan, then git push <commit>:<branch> (dispatch starts it)
  local p="$1" full="$2" f c repo br wf dir base allow hits out rc reason n s nk sc
  need_proj "$p"
  f="$(ci_state "$p")"; c="$(ci_conf "$p")"; [ -n "$c" ] || return 0
  read -r repo br wf <<EOF_C
$c
EOF_C
  dir="$(proj_path "$p")"
  { [ "$(kv_get "$f" state)" = pushing ] && [ "$(kv_get "$f" sha)" = "$full" ]; } || return 0
  s="$(kv_get "$f" since)"; is_num "$s" || s="$(now)"; nk="$(ci_night "$s")"
  # what the remote has not: from its last known head (else the whole history), or from a commit the owner let through
  base="$(git -C "$dir" rev-parse -q --verify "refs/remotes/origin/$br" 2>/dev/null)" || base="$EMPTY_TREE"
  allow="$(head -n 1 "$STATE/ci/$p.allow" 2>/dev/null)"
  if [ -n "$allow" ] && git -C "$dir" merge-base --is-ancestor "$allow" "$full" 2>/dev/null &&
     { [ "$base" = "$EMPTY_TREE" ] || git -C "$dir" merge-base --is-ancestor "$base" "$allow" 2>/dev/null; }; then base="$allow"; fi
  # three outcomes: clean, hits, or a scan that could not run (held: tried again later, never pushed unscanned)
  # 3.0.65: the decision rests on the scan that ran, which reads the patch once and says when it could not
  hits=""; sc=0
  if [ "$base" != "$full" ]; then
    hits="$(secret_hits "$dir" "$base" "$full")"; sc=$?
    hits="$(printf '%s\n' "$hits" | sed '/^$/d' | head -n 5 | tr '\n' ' ' | sed 's/ $//')"
  fi
  if [ "$sc" != 0 ]; then
    kv_set "$f" last_try "$(now)"; kv_set "$f" state idle
    log_ev CI-PUSH-FAILED "project=$p sha=$(ci_short "$full") rc=- reason=scan try=$(kv_get "$f" tries)"
    return 0
  fi
  if [ -n "$hits" ]; then
    kv_set "$f" night "$nk"; kv_set "$f" state idle
    log_ev CI-PUSH-HELD "project=$p sha=$(ci_short "$full") hits=$(clean "$(printf '%s' "$hits" | tr ' ' '+')")"
    [ "$(kv_get "$f" held)" = "$full" ] && return 0   # asked once for this commit
    local sf sb; sf="$(ci_short "$full")"; sb="$(ci_short "$base")"
    asks_add "$p" "-" "$(tl "GitHub'a gidecek commit'lerde ($sf ve öncesi) anahtar ya da token biçimi var: $hits. Gece push'u yapılmadı. Ne yapalım?" \
        "The commits that would go to GitHub ($sf and before) hold a key- or token-shaped value: $hits. The nightly push did not run. What do we do?")" \
      "$(tl "Flarmony gece push'undan önce, uzak repoda olmayan commit'leri taradı. Push edilen bir anahtar ifşa olmuş sayılır; geri almak (revert) onu geçmişten silmez." \
        "Before the nightly push Flarmony scanned the commits the remote does not have. A pushed key counts as exposed; a revert does not remove it from the history.")" \
      "$(tl "A) Push yapılmasın; anahtarı yenilerim, reviewer geçmişi temizleyen bir görev için bana sorsun B) Yanlış alarm: Mac'te \`flarmony project ci $p --allow $sf\` ile izin veririm" \
        "A) No push; I renew the key, and the reviewer asks me about a task that cleans the history B) False alarm: I allow it on the Mac with \`flarmony project ci $p --allow $sf\`")" \
      "$(tl "A (önce farka bak: git -C $dir log -p $sb..$sf)" "A (look at the diff first: git -C $dir log -p $sb..$sf)")" high > /dev/null 2>&1
    [ -n "$ASKS_LAST" ] && kv_set "$f" held "$full"   # asked, or the next night asks (3.0.146: a busy file, and nobody was asked)
    return 0
  fi
  out="$(cd "$dir" 2>/dev/null && GIT_TERMINAL_PROMPT=0 FL_REF="$full:refs/heads/$br" FL_SHELL="$(plat_run_shell)" FL_ZSH="$(plat_zsh)" /bin/bash -c '
    if [ "$FL_SHELL" = zsh ]; then
      "$FL_ZSH" -lic '\''git -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=60 push --no-follow-tags --porcelain origin "$FL_REF"'\''
    else
      git -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=60 push --no-follow-tags --porcelain origin "$FL_REF"
    fi' < /dev/null 2>&1)"; rc=$?
  printf '%s\n' "$out"
  n="$(now)"
  { [ "$(kv_get "$f" state)" = pushing ] && [ "$(kv_get "$f" sha)" = "$full" ]; } || return 0   # stopped as too long meanwhile
  if [ "$rc" = 0 ]; then
    # no workflow in that commit (its CI setup task has not landed yet): nothing to wait for on GitHub (3.0.61)
    reason=noworkflow; ci_wf_in "$dir" "$full" "$wf" && reason=waiting
    # one write (3.0.146: cut off half way, a pushed commit was never asked about)
    kv_set "$f" pushed "$full" pushed_at "$n" run "" url "" polled "" warned "" note_due "" night "$nk" tries 0 result "$reason" state idle
    log_ev CI-PUSHED "project=$p sha=$(ci_short "$full") branch=$(clean "$br") took=$(( n - s ))"
    [ "$(kv_get "$f" result)" = noworkflow ] && log_ev CI-NOWORKFLOW "project=$p sha=$(ci_short "$full") workflow=$(clean "$wf")"
  else
    case "$out" in
      *"[rejected]"*|*non-fast-forward*|*"fetch first"*) reason=rejected ;;
      *"pre-push hook"*|*"hook declined"*) reason=hook ;;
      *"Permission denied"*|*"Authentication failed"*|*"could not read Username"*|*"403"*) reason=auth ;;
      *"Could not resolve"*|*"timed out"*|*"unable to access"*|*"unreachable"*) reason=network ;;
      *) reason=other ;;
    esac
    # a rejected push needs someone to look (the remote has commits this Mac has not): no more tries this night
    [ "$reason" = rejected ] && kv_set "$f" night "$nk"
    kv_set "$f" last_try "$n"; kv_set "$f" state idle
    log_ev CI-PUSH-FAILED "project=$p sha=$(ci_short "$full") rc=$rc reason=$reason try=$(kv_get "$f" tries)"
  fi
  return 0
}

# ---- the run of the pushed commit

ci_poll() {  # ci_poll <project>: ask GitHub (at most every CI_POLL_SEC) how the pushed commit's CI run went
  local p="$1" f c n repo br wf sha pa pl q out rc line id st co url w
  f="$(ci_state "$p")"; c="$(ci_conf "$p")"; n="$(now)"
  read -r repo br wf <<EOF_C
$c
EOF_C
  sha="$(kv_get "$f" pushed)"; [ -n "$sha" ] || { kv_set "$f" result ""; return 0; }
  pa="$(kv_get "$f" pushed_at)"; is_num "$pa" || pa="$n"
  pl="$(kv_get "$f" polled)"
  is_num "$pl" && [ $(( n - pl )) -lt "$CI_POLL_SEC" ] && return 0
  kv_set "$f" polled "$n"
  w=$(( n - pa ))
  q="$(printf '.[] | select(.headSha == "%s") | "\\(.databaseId)|\\(.status)|\\(.conclusion)|\\(.url)"' "$sha")"
  out="$(ci_gh 60 run list --repo "$repo" --branch "$br" --workflow "$wf" --limit 20 --json databaseId,headSha,status,conclusion,url --jq "$q")"; rc=$?
  if [ "$rc" != 0 ]; then
    if [ "$(kv_get "$f" warned)" != "$sha" ]; then
      kv_set "$f" warned "$sha"
      log_ev CI-CHECK-FAILED "project=$p sha=$(ci_short "$sha") rc=$rc why=$(clean "$(printf '%s' "$out" | head -n 1 | cut -c1-120)")"
    fi
    out=""
  fi
  line="$(printf '%s\n' "$out" | grep -E '^[0-9]+\|' | head -n 1)"
  if [ -z "$line" ]; then
    # only GitHub's own word that there is none (3.0.146: a gh that is not logged in was "no run", for good)
    if [ "$rc" = 0 ] && [ "$w" -ge $(( CI_WAIT_MIN * 60 )) ]; then
      kv_set "$f" result norun && log_ev CI-NORUN "project=$p sha=$(ci_short "$sha") waited=$w workflow=$(clean "$wf")"
    fi
    return 0
  fi
  id="${line%%|*}"; line="${line#*|}"; st="${line%%|*}"; line="${line#*|}"; co="${line%%|*}"; url="${line#*|}"
  kv_set "$f" run "$id"; kv_set "$f" url "$url"
  [ "$st" = completed ] || return 0
  kv_set "$f" conclusion "$co"
  case "$co" in
    success|skipped|neutral)
      kv_set "$f" result pass && log_ev CI-PASS "project=$p sha=$(ci_short "$sha") run=$id"
      rm -f "$(reports_dir "$p")/CI_FAILED.md" ;;
    *)
      kv_set "$f" result fail note_due 1 || return 0
      log_ev CI-FAIL "project=$p sha=$(ci_short "$sha") run=$id conclusion=$(clean "$co")"
      ci_failed_note "$p" "$repo" "$sha" "$id" "$url" "$co" "$wf" && kv_set "$f" note_due ""
      can_fire "$p" && { reviewer_fire "$p" > /dev/null 2>&1 || true; } ;;
  esac
  return 0
}
ci_failed_note() {  # ci_failed_note <project> <repo> <sha> <run> <url> <conclusion> <workflow>: R/CI_FAILED.md for the reviewer
  local p="$1" rd g l
  rd="$(reports_dir "$p")"; [ -d "$rd" ] || return 1
  g="$rd/CI_FAILED.md"
  l="$(ci_gh 60 run view "$4" --repo "$2" --log-failed 2>/dev/null)" && [ -n "$l" ] || l="(the logs could not be read from GitHub: open the run above)"
  { printf '# CI failed on %s (%s)\n\n' "$(ci_short "$3")" "$2"
    printf -- '- When: %s %s\n- Commit: %s (pushed by Flarmony at night)\n- Workflow: %s\n- Run: %s (conclusion: %s)\n\n' \
      "$(fmt_local "$(now)")" "$TZ_LABEL" "$3" "$7" "${5:--}" "$6"
    printf 'The reviewer queues one P1 fix for what failed, then writes the commit into CI_REVIEWED. Last lines of the failed jobs:\n\n```\n'
    printf '%s\n' "$l" | tail -n 120 | cut_text 300
    printf '```\n'; } | put_whole "$g"
}

ci_reviewed() {  # ci_reviewed <project> <sha>: the reviewer wrote that commit (or its first 7+ characters) into CI_REVIEWED
  local r
  r="$(head -n 1 "$(reports_dir "$1")/CI_REVIEWED" 2>/dev/null | tr -d ' \t\r')"
  [ "${#r}" -ge 7 ] || return 1
  case "$2" in "$r"*) return 0 ;; esac
  return 1
}
ci_fact() {  # ci_fact <project>: "result|sha|repo|run url" for the review (none: no CI record)
  local c f
  c="$(ci_conf "$1")"; [ -n "$c" ] || { echo "none|-|-|-"; return 0; }
  f="$(ci_state "$1")"
  printf '%s|%s|%s|%s\n' "$(or_dash "$(kv_get "$f" result 2>/dev/null)")" "$(or_dash "$(ci_short "$(kv_get "$f" pushed 2>/dev/null)")")" \
    "${c%% *}" "$(or_dash "$(kv_get "$f" url 2>/dev/null | tr '|' '/')")"
}

ci_push_block() {  # ci_push_block <project> <command>: why an executor's git push is refused in a project with CI
  [ -n "$(ci_conf "$1")" ] || return 0
  # quotes and backslashes out first ("git" push, gi\t push), a path before git too (/usr/bin/git push)
  printf '%s\n' "$2" | tr -d "\"'\\\\" | grep -Eq '(^|[;&|(/][[:space:]]*|[[:space:]])git([[:space:]]+-[Cc][[:space:]]+[^[:space:]]+)*[[:space:]]+push([[:space:]]|$)' || return 0
  echo "Flarmony pushes this project once a night, the last commit that passed its test gate ($OWNER_NAME, 2 Dec 2026): executors never push it; commit and leave it there"
}

cmd_project_ci() {  # project ci <name> [--set <owner/repo> [<branch>] [<workflow>] | --clear | --allow <commit>]
  local p="${1:-}" g dir u full c
  need_proj "$p"; g="$(ci_file "$p")"; dir="$(proj_path "$p")"
  case "${2:-}" in
    --set)
      [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "set the CI record on the Mac"
      printf '%s' "${3:-}" | grep -Eq '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$' || die "usage: flarmony project ci <name> --set <owner/repo> [<branch>] [<workflow>]"
      printf '%s' "${4:-main}" | grep -Eq '^[A-Za-z0-9._/-]+$' || die "bad branch '${4:-}'"
      printf '%s' "${5:-ci.yml}" | grep -Eq '^[A-Za-z0-9._-]+[.]ya?ml$' || die "bad workflow '${5:-}' (a file name in .github/workflows/)"
      git -C "$dir" rev-parse --git-dir > /dev/null 2>&1 || die "$dir is not a git repository"
      if u="$(git -C "$dir" remote get-url origin 2>/dev/null)"; then
        ci_remote_ok "$dir" "$3" || die "origin of $p is $u, not github.com/$3: fix origin first"
      else
        git -C "$dir" remote add origin "https://github.com/$3.git" || die "could not add origin"
        echo "ADDED origin https://github.com/$3.git"
      fi
      c="$(ci_conf "$p")"
      mkdir -p "$(dirname "$g")"; printf '%s %s %s\n' "$3" "${4:-main}" "${5:-ci.yml}" | put_whole "$g" || die "cannot write $g"
      # another place: what was pushed to the old one says nothing about it (3.0.146)
      if [ -n "$c" ] && [ "$c" != "$(ci_conf "$p")" ]; then kv_set "$(ci_state "$p")" pushed "" result "" run "" url "" held "" night "" note_due ""; fi
      log_ev CI-SET "project=$p repo=$(clean "$3") branch=$(clean "${4:-main}") workflow=$(clean "${5:-ci.yml}")" ;;
    --clear)
      [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "clear the CI record on the Mac"
      file_gone "$g" || die "cannot remove $g"; log_ev CI-SET "project=$p cleared=1" ;;
    --allow)   # the owner: a secret-scan hit up to this commit is a false alarm (the CI-PUSH-HELD question's B)
      [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "allow it on the Mac"
      full="$(git -C "$dir" rev-parse -q --verify "${3:-}^{commit}" 2>/dev/null)" || die "usage: flarmony project ci <name> --allow <commit>"
      { mkdir -p "$STATE/ci" && printf '%s\n' "$full" > "$STATE/ci/$p.allow"; } || die "could not write $STATE/ci/$p.allow"
      kv_set "$(ci_state "$p")" night ""; kv_set "$(ci_state "$p")" last_try ""   # pushed at the next dispatch
      log_ev CI-ALLOW "project=$p sha=$(ci_short "$full")" ;;
    "") ;;
    *) die "usage: flarmony project ci <name> [--set <owner/repo> [<branch>] [<workflow>] | --clear | --allow <commit>]" ;;
  esac
  c="$(ci_conf "$p")"
  if [ -z "$c" ]; then echo "CI|$p|none"; return 0; fi
  echo "CI|$p|$(printf '%s' "$c" | tr ' ' '|')|$(ci_fact "$p" | cut -d'|' -f1,2,4)"
  return 0
}
