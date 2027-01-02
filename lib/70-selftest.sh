# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). selftest.

# ---- self-test: the test suite on this Mac's own /bin/bash 3.2, BSD tools and Swift, asked for from a chat (2.4.7)
#
# A chat sees this Mac only through a Linux VM, so it cannot run macOS bash or swiftc itself. It writes a request
# (`flarmony selftest request [--target .next]`, allowed from a mounted view); the next dispatch starts the test in the
# background and `selftest status` shows the result. The target is this repo (.) or its .next copy (a release that is
# tested before it goes live): nothing else can be named, so a request never runs a script from anywhere else.
selftest_dir() { printf '%s/selftest' "$STATE"; }
selftest_root() {  # selftest_root <target>: the folder a target names (. or .next only)
  case "$1" in
    .) printf '%s' "${FLARMONY_SELFTEST_ROOT:-$ROOT}" ;;
    .next) printf '%s/.next' "${FLARMONY_SELFTEST_ROOT:-$ROOT}" ;;
    *) return 1 ;;
  esac
}
selftest_last() {  # the result of the self-test that ended last (selftest/last names it; two can share a second)
  local d i
  d="$(selftest_dir)"; i="$(head -n 1 "$d/last" 2>/dev/null)"
  [ -n "$i" ] && [ -f "$d/$i.result" ] && printf '%s' "$d/$i.result"
}

selftest_tend() {  # dispatch: start a requested self-test; stop one that runs too long
  local d pid id t
  d="$(selftest_dir)"
  pid="$(kv_get "$d/current" pid 2>/dev/null)"; id="$(kv_get "$d/current" id 2>/dev/null)"
  # its result file says it ended (a pid alone can outlive it as a zombie where nothing reaps it)
  if run_is_own "$d/current" && [ ! -f "$d/$id.result" ]; then
    if [ "$SELFTEST_MAX_MIN" -gt 0 ] && awake_over "$d/current" "$SELFTEST_MAX_MIN"; then
      stop_tree "$pid" 5; log_ev SELFTEST-TIMEOUT "id=$id after=${SELFTEST_MAX_MIN}m"; rm -f "$d/current"
      [ -f "$d/$id.result" ] || printf 'id=%s\ntarget=%s\nsha=-\nrc=124\nended=%s\nRESULT|timeout|1|-\n' "$id" "$(kv_get "$d/current" target 2> /dev/null)" "$(now)" > "$d/$id.result"
    fi
    return 0
  fi
  rm -f "$d/current"
  [ -f "$STATE/selftest.request" ] || return 0
  mkdir -p "$d"
  id="$(kv_get "$STATE/selftest.request" id)"; t="$(kv_get "$STATE/selftest.request" target)"
  rm -f "$STATE/selftest.request"
  case "$id" in ""|*[!A-Za-z0-9_-]*) log_ev SELFTEST-REFUSED "reason=bad-id"; return 0 ;; esac
  if ! selftest_root "$t" > /dev/null || [ ! -f "$(selftest_root "$t")/test/run_tests.sh" ]; then
    log_ev SELFTEST-REFUSED "id=$id target=$(clean "$t") reason=no-test-suite"; return 0
  fi
  nohup /bin/bash "$SELF" _selftest-run "$id" "$t" > /dev/null 2>&1 < /dev/null &
  pid="$!"; printf 'pid=%s\nid=%s\ntarget=%s\npst=%s\n' "$pid" "$id" "$t" "$(pid_started "$pid")" > "$d/current"
  log_ev SELFTEST-START "id=$id target=$t"
}

cmd_selftest_run() {  # _selftest-run <id> <target>: the test itself (started by selftest_tend, or `selftest run`)
  local id="$1" t="$2" d dir out res rc s sha cb
  d="$(selftest_dir)"; mkdir -p "$d"
  dir="$(selftest_root "$t")" || die "selftest: unknown target $t"
  out="$d/$id.log"; res="$d/$id.result"; s="$(now)"
  sha="$(git -C "$dir" rev-parse --short=10 HEAD 2>/dev/null)"
  [ -n "$sha" ] && [ "$t" = . ] || sha="$(head -n 1 "$dir/.sha" 2>/dev/null)"
  cb="$(claude_bin 2>/dev/null)"
  {
    echo "flarmony selftest $id: $dir (sha ${sha:--})"
    echo "shell: /bin/bash $(/bin/bash -c 'echo "$BASH_VERSION"')"
    plat_sysinfo
  } > "$out" 2>&1
  if [ -f "$dir/test/selftest.sh" ]; then
    ( cd "$dir" && FLARMONY_CLAUDE_BIN="$cb" /bin/bash test/selftest.sh "$d/$id" ) >> "$out" 2>&1; rc=$?
  else
    ( cd "$dir" && /bin/bash test/run_tests.sh ) >> "$out" 2>&1; rc=$?
  fi
  {
    printf 'id=%s\ntarget=%s\nsha=%s\nrc=%s\nstarted=%s\nended=%s\n' "$id" "$t" "${sha:--}" "$rc" "$s" "$(now)"
    grep -E '^== [0-9]+ passed, [0-9]+ failed' "$out" | tail -n 1 | sed 's/^== /tests=/'
    grep -E '^RESULT\|' "$out"
    # the live install's own doctor on this Mac (3.0.3): a chat's mounted view cannot see every project folder
    "$SELF" doctor > "$d/$id.doctor" 2>/dev/null
    printf 'RESULT|doctor|%s|-\n' "$(tail -n 1 "$d/$id.doctor" | sed 's/^doctor: //')"
    # each warning and error on its own line, whole (3.0.7: one joined line was cut off)
    grep -E '^(WARN|ERROR)' "$d/$id.doctor" | head -n 20 | tr '|' '/' | cut_text 300 | sed 's/^/RESULT|doctor-note|0|/'
    rm -f "$d/$id.doctor"
    # the limit estimate on this Mac's own data (3.0.9): what the pilot would go by if the limit service were down
    printf 'RESULT|quota-estimate|0|%s\n' "$("$SELF" quota --estimate --records 2>/dev/null | awk -F'|' '$1 == "X" { printf "%s%s ~%s%% (reading %s%%)", (c++ ? ", " : ""), $2, $3, $4 } END { if (!c) printf "-" }')"
  } > "$res.tmp" && mv "$res.tmp" "$res"
  [ -s "$res" ] || { log_ev SELFTEST-END "id=$id target=$t sha=${sha:--} rc=1 reason=result-not-written"; return 1; }   # no result is no pass (3.0.146)
  echo "$id" > "$d/last.tmp.$$" && mv "$d/last.tmp.$$" "$d/last"
  log_ev SELFTEST-END "id=$id target=$t sha=${sha:--} rc=$rc"
  return "$rc"
}

cmd_selftest() {  # selftest request [--target .|.next] | selftest status [id] | selftest run [--target .|.next]
  local sub="${1:-status}" t=. id f
  [ $# -gt 0 ] && shift
  while [ $# -gt 0 ]; do
    case "$1" in
      --target) t="${2:-}"; shift 2 || die "--target . or .next" ;;
      *) id="$1"; shift ;;
    esac
  done
  case "$sub" in
    request)
      selftest_root "$t" > /dev/null || die "selftest: --target is . or .next"
      # one that waits is not replaced (3.0.146: its id was UNKNOWN for good)
      [ ! -f "$STATE/selftest.request" ] || die "selftest: $(kv_get "$STATE/selftest.request" id) waits for the next dispatch already"
      id="$(date -u +%Y%m%dT%H%M%SZ)-$(new_token)"
      mkdir -p "$STATE"
      { printf 'id=%s\ntarget=%s\nrequested=%s\n' "$id" "$t" "$(now)" > "$STATE/selftest.request.tmp" \
        && mv "$STATE/selftest.request.tmp" "$STATE/selftest.request"; } 2> /dev/null || die "cannot write $STATE/selftest.request"
      echo "REQUESTED $id (the next dispatch starts it; flarmony selftest status $id)" ;;
    status)
      if [ -n "${id:-}" ]; then f="$(selftest_dir)/$id.result"; else f="$(selftest_last)"; fi
      if [ -n "${id:-}" ] && [ ! -f "$f" ]; then
        if [ "$(kv_get "$(selftest_dir)/current" id 2>/dev/null)" = "$id" ]; then echo "RUNNING $id"; return 0; fi
        if [ "$(kv_get "$STATE/selftest.request" id 2>/dev/null)" = "$id" ]; then echo "WAITING $id (for the next dispatch)"; return 0; fi
        echo "UNKNOWN $id"; return 1
      fi
      [ -n "$f" ] && [ -f "$f" ] || { echo "no self-test yet"; return 1; }
      cat "$f" ;;
    run)
      id="$(date -u +%Y%m%dT%H%M%SZ)-$(new_token)"
      cmd_selftest_run "$id" "$t"; f=$?
      cat "$(selftest_dir)/$id.result"; return "$f" ;;
    *) die "selftest: request | status [id] | run [--target .|.next]" ;;
  esac
}

# ---- releases: a new version goes live only after its self-test passed on this Mac (2.4.7)
# tools/next.sh puts a release into .next, `selftest request --target .next` tests it, tools/promote.sh makes it the
# live tree (git fast-forward) and tools/rollback.sh goes back to a tag. They log here (DEPLOY, ROLLBACK).
cmd_log_release() {  # _log-release DEPLOY|ROLLBACK|NEXT key=value…
  local e="${1:-}"
  case "$e" in DEPLOY|ROLLBACK|NEXT) ;; *) die "_log-release: DEPLOY, ROLLBACK or NEXT" ;; esac
  shift
  log_ev "$e" "$*"
}
version_line() {  # .sha: a tested release copy (.next) has no git of its own
  local sha
  sha="$(head -n 1 "$ROOT/.sha" 2>/dev/null)"
  [ -n "$sha" ] || sha="$(git -C "$ROOT" rev-parse --short=10 HEAD 2>/dev/null)"
  printf 'flarmony %s%s\n' "$VERSION" "${sha:+ ($sha)}"
}

# ---- backup: the repo pushed to a private GitHub repo with this Mac's own git login (2.4.8)
# `backup request --setup <name>` (once) makes the private repo with gh and pushes; `backup request` pushes again
# (tools/promote.sh asks for one after every release). Both run at the next dispatch, here on the Mac, in the
# background: a chat's VM has no GitHub login and must never get one.
backup_remote() {  # the repo's backup: its origin, unless that is the public repository it was installed from (W1, 5 Dec:
  # a public install has the public repository as its origin, where its owner cannot push; doctor warned "no push for 7
  # days" on a new machine)
  local u p
  # the URL as configured (get-url would apply url.*.insteadOf rewrites)
  u="$(git -C "${FLARMONY_BACKUP_ROOT:-$ROOT}" config --get remote.origin.url 2>/dev/null)" || return 1
  for p in $(public_address from) $(public_address was); do
    [ "$(repo_key "$u")" = "$(repo_key "$p")" ] && return 1
  done
  # where it pushes to is the same place (3.0.146)
  p="$(git -C "${FLARMONY_BACKUP_ROOT:-$ROOT}" config --get-all remote.origin.pushurl 2>/dev/null)"
  while IFS= read -r q; do [ -z "$q" ] || [ "$(repo_key "$q")" = "$(repo_key "$u")" ] || return 1; done <<EOF_BR
$p
EOF_BR
  echo "$u"
}
public_address() { sed -n "s/^$1=\"\([^\"]*\)\".*/\1/p" "$ROOT/install.sh" 2>/dev/null; }  # from: install.sh's default source; was: its address before
# 3.0.134 (the owner, 30 Dec 2026: the public repository moved to Let's Work's account): an install that came from the old
# address gets the new one as its origin. GitHub sends the old one on, but only as long as nobody makes a repository there
public_origin_tend() {  # prints the new address when it changed it
  local u from was r="${FLARMONY_BACKUP_ROOT:-$ROOT}"
  u="$(git -C "$r" config --get remote.origin.url 2>/dev/null)" || return 0
  from="$(public_address from)"; was="$(public_address was)"
  case "$u" in https://*) ;; *) return 0 ;; esac
  [ -n "$from" ] && [ -n "$was" ] && [ "$(repo_key "$u")" = "$(repo_key "$was")" ] || return 0
  git -C "$r" remote set-url origin "$from" 2>/dev/null && echo "$from"
  return 0
}
repo_key() {  # repo_key <git URL>: host/owner/repo, the same for its https and ssh forms
  printf '%s' "$1" | sed -e 's#^[a-z+]*://##' -e 's#^[^@/]*@##' -e 's#:#/#' -e 's#\.git$##' -e 's#/$##' | tr '[:upper:]' '[:lower:]'
}
backup_tend() {
  local k n gh r="${FLARMONY_BACKUP_ROOT:-$ROOT}"
  [ -f "$STATE/backup.request" ] || return 0
  k="$(kv_get "$STATE/backup.request" kind)"; n="$(kv_get "$STATE/backup.request" name)"
  rm -f "$STATE/backup.request"
  case "$n" in *[!A-Za-z0-9._-]*) log_ev BACKUP-REFUSED "reason=bad-name"; return 0 ;; esac
  gh="${FLARMONY_GH:-gh}"
  if [ "$k" = setup ] && ! git -C "$r" remote get-url origin > /dev/null 2>&1; then
    [ -n "$n" ] || n=flarmony
    ( if "$gh" repo create "$n" --private --source "$r" --remote origin > "$STATE/backup.log" 2>&1 \
         && git -C "$r" push -q origin HEAD:main --follow-tags >> "$STATE/backup.log" 2>&1 \
         && git -C "$r" push -q origin --tags >> "$STATE/backup.log" 2>&1; then
        log_ev BACKUP-SETUP "name=$n url=$(clean "$(git -C "$r" remote get-url origin)")"
      else log_ev BACKUP-FAILED "step=setup reason=$(clean "$(tail -n 1 "$STATE/backup.log" | cut -c1-120)")"; fi ) &
    return 0
  fi
  git -C "$r" remote get-url origin > /dev/null 2>&1 || { log_ev BACKUP-FAILED "step=push reason=no-remote"; return 0; }
  backup_remote > /dev/null || { log_ev BACKUP-REFUSED "reason=origin-is-the-public-repository"; return 0; }
  # a public repository is no place for a private backup (3.0.146: a fork on GitHub): asked where gh can say it
  if [ "$("$gh" repo view "$(repo_key "$(backup_remote)")" --json isPrivate -q .isPrivate 2> /dev/null < /dev/null)" = false ]; then log_ev BACKUP-REFUSED "reason=origin-is-a-public-repository"; return 0; fi
  # once, by the owner's word (3.0.16): a tag that went to GitHub before it was moved (v3.0.15, 27 Nov) is set to the
  # local one with a forced push of that tag alone; tags are never moved since (tools/next.sh refuses)
  local ft=""
  if [ "$k" = fixtag ]; then
    case "$n" in v[0-9]*) ;; *) log_ev BACKUP-REFUSED "reason=bad-tag"; return 0 ;; esac
    git -C "$r" rev-parse -q --verify "refs/tags/$n" > /dev/null 2>&1 || { log_ev BACKUP-REFUSED "reason=no-such-tag tag=$n"; return 0; }
    ft="$n"
  fi
  : > "$STATE/backup.log"
  ( if { [ -z "$ft" ] || { git -C "$r" push -q -f origin "refs/tags/$ft:refs/tags/$ft" >> "$STATE/backup.log" 2>&1 && log_ev BACKUP-TAG-FIXED "tag=$ft sha=$(git -C "$r" rev-parse --short=10 "refs/tags/$ft^{commit}")"; }; } \
       && git -C "$r" push -q origin HEAD:main >> "$STATE/backup.log" 2>&1 && git -C "$r" push -q origin --tags >> "$STATE/backup.log" 2>&1; then
      log_ev BACKUP-PUSH "sha=$(git -C "$r" rev-parse --short=10 HEAD)"
    else log_ev BACKUP-FAILED "step=push reason=$(clean "$(tail -n 1 "$STATE/backup.log" | cut -c1-120)")"; fi ) &
  return 0
}
cmd_backup() {  # backup request [--setup <name> | --fix-tag <tag>] | backup status
  case "${1:-status}" in
    request)
      local bt="$STATE/backup.request.tmp.$$"; mkdir -p "$STATE"; : > "$bt" || die "cannot write $STATE/backup.request"   # (3.0.146)
      if [ "${2:-}" = --setup ]; then printf 'kind=setup\nname=%s\n' "${3:-flarmony}" > "$bt"
      elif [ "${2:-}" = --fix-tag ]; then
        case "${3:-}" in v[0-9]*) ;; *) rm -f "$bt"; die "backup request --fix-tag v<version>" ;; esac
        printf 'kind=fixtag\nname=%s\n' "$3" > "$bt"
      else printf 'kind=push\n' > "$bt"; fi
      { [ -s "$bt" ] && mv "$bt" "$STATE/backup.request"; } || die "cannot write $STATE/backup.request"
      echo "BACKUP REQUESTED (the next dispatch, on the Mac)" ;;
    status)
      grep -E ' BACKUP-(SETUP|PUSH|FAILED|REFUSED) ' "$LOG" 2>/dev/null | tail -n 3
      [ -f "$STATE/backup.request" ] && echo "waiting: $(tr '\n' ' ' < "$STATE/backup.request")"
      return 0 ;;
    *) die "backup: request [--setup <name> | --fix-tag v<version>] | status" ;;
  esac
}
