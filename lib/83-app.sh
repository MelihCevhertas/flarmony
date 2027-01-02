# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). app.

# ---- the owner's own app at the live release (3.0.35). an outside review: the installed app reported 3.0.30 while
# the CLI was 3.0.33, so every app change of 3.0.31–3.0.33 was only in the preview. When a release changes the app
# (its version or its commit differs from the live tree's), the dispatch rebuilds ~/Applications/Flarmony.app with
# macapp/build.sh --update: built beside it first and swapped in only when the build succeeded (the old one stays as
# ~/Applications/.Flarmony.app.previous until the next update), opened again only if it was running. Only an app
# the owner installed is kept up to date (none is installed for them). A failed build is not tried again for the same
# release (APP-UPDATE-FAILED; doctor warns). APP_UPDATE=off leaves it to them: ~/flarmony/macapp/build.sh.
APP_UPDATE_MAX_MIN=15
# 3.0.122 (PLAN-FLUTTER D4, on the owner's word): MAC_APP=flutter builds Flarmony.app from
# desktop/ instead (desktop/build-macos.sh --install ~/Applications --as main: the same name, bundle id and process,
# the same swap through macapp/install-app.sh), and an app built from the other one is behind too (its Info.plist's
# FlarmonyUI). MAC_APP=swift goes back the same way. The Swift sources stay until the owner retires them (D5).

app_want_ui() { if [ "$MAC_APP" = flutter ]; then echo flutter; else echo swift; fi; }
app_builder() {  # the script that builds Flarmony.app for MAC_APP, and how the owner runs it by hand
  if [ "$(app_want_ui)" = flutter ]; then echo "desktop/build-macos.sh --install ~/Applications --as main"; else echo "macapp/build.sh"; fi
}

app_dir() { printf '%s/app' "$STATE"; }

release_sha() {  # the live tree's commit (a tested copy's .sha when it has no git of its own: .next)
  if [ "$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null)" = "$(cd "$ROOT" 2>/dev/null && pwd -P)" ]; then
    git -C "$ROOT" rev-parse --short=10 HEAD 2>/dev/null
  else head -n 1 "$ROOT/.sha" 2>/dev/null; fi
}

app_behind() {  # the app was built from another release than the live one: "<its version> <its commit>", else fails
  local v c s
  v="$(plat_app_version)"; [ -n "$v" ] || return 1
  c="$(plat_app_commit)"; s="$(release_sha)"
  if [ "$v" != "$VERSION" ] || { [ -n "$c" ] && [ -n "$s" ] && [ "$c" != "$s" ]; } || [ -z "$c" ] \
     || [ "$(plat_app_ui)" != "$(app_want_ui)" ]; then
    printf '%s %s\n' "$v" "${c:--}"; return 0
  fi
  return 1
}

app_tend() {  # dispatch: rebuild the owner's app when the live release changed it; stop a build that hangs
  local d pid id was want build prev ff fid op=""
  [ "$(plat_os)" = macos ] || return 0
  [ "$APP_UPDATE" = on ] || return 0
  d="$(app_dir)"
  pid="$(kv_get "$d/current" pid 2>/dev/null)"; id="$(kv_get "$d/current" id 2>/dev/null)"
  if run_is_own "$d/current"; then
    if awake_over "$d/current" "$APP_UPDATE_MAX_MIN"; then
      kill_tree "$pid"; log_ev APP-UPDATE-TIMEOUT "id=$id after=${APP_UPDATE_MAX_MIN}m"; rm -f "$d/current"
    fi
    return 0
  fi
  [ -f "$d/current" ] && { app_ended "$id" lost; return 0; }   # it ended without telling (a restart)
  app_reopen_tend
  # 3.0.43 (a swap whose old app could not be put back left it to the owner): no app where it belongs but the old
  # one beside it, and no update running: the old one goes back, and the next release's update builds it anew
  prev="$(dirname "$(mac_app)")/.Flarmony.app.previous"
  # only after an update that failed or stopped: an app the owner removed themselves stays removed (3.0.46); and only
  # when that update moved the app aside itself, not after one that failed in its build (3.0.47: an older
  # .previous, 3.0.44, came back after the owner removed the app)
  ff="$(grep -E ' APP-UPDATE-(START|FAILED|TIMEOUT) | APP-UPDATED | APP-RESTORED ' "$LOG" 2>/dev/null | tail -n 1)"
  case "$ff" in *" APP-UPDATE-FAILED "*|*" APP-UPDATE-TIMEOUT "*) fid="$(printf '%s\n' "$ff" | sed -n 's/.* id=\([^ ]*\).*/\1/p')" ;; *) fid="" ;; esac
  if [ ! -e "$(mac_app)" ] && [ -d "$prev" ] && [ -n "$fid" ] && grep -q '^moved aside: ' "$d/$fid.log" 2>/dev/null; then
    if mv "$prev" "$(mac_app)"; then log_ev APP-RESTORED "from=.Flarmony.app.previous"
    else log_ev APP-UPDATE-FAILED "id=- rc=1 reason=the-old-app-could-not-be-put-back"; fi
    return 0
  fi
  build="$ROOT/macapp/build.sh"; [ "$(app_want_ui)" = flutter ] && build="$ROOT/desktop/build-macos.sh"
  build="${FLARMONY_APP_BUILD:-$build}"
  [ -f "$build" ] || return 0
  # wanted (3.0.137): init --app could not get the app (the network, a release without it yet): it is put in here when it
  # can be had, and opened, as init would have. Otherwise only an app the owner has is kept up to date
  if [ -d "$(mac_app)" ]; then [ ! -f "$d/wanted" ] || rm -f "$d/wanted"; was="$(app_behind)" || return 0
  elif [ -f "$d/wanted" ]; then was="- -"; op=--open
  else return 0; fi
  want="$VERSION $(release_sha) $(app_want_ui)"
  [ "$(head -n 1 "$d/tried" 2>/dev/null)" = "$want" ] && return 0   # this release's build failed once: The owner's call
  # 3.0.123: the release had no app yet (fetch-macos.sh, a Mac without Flutter: the CI builds it after the tag): again
  # 30 minutes later, not every dispatch
  [ -f "$d/wait" ] && [ "$(age "$d/wait")" -lt 1800 ] && return 0
  mkdir -p "$d"; printf '%s\n' "$want" > "$d/tried"; rm -f "$d/wait"
  id="$(date -u +%Y%m%dT%H%M%SZ)-$(new_token)"
  # shellcheck disable=SC2016  # the inner script expands its own variables
  FL_SH="$build" FL_SELF="$SELF" FL_ID="$id" FL_UI="$(app_want_ui)" FL_OPEN="$op" FL_DIR="$(dirname "$(mac_app)")" \
    nohup /bin/bash -c 'if [ "$FL_UI" = flutter ]; then /bin/bash "$FL_SH" --install "$FL_DIR" --as main $FL_OPEN; else /bin/bash "$FL_SH" --update; fi
      "$FL_SELF" _app-ended "$FL_ID" "$?"' > "$d/$id.log" 2>&1 < /dev/null &
  pid="$!"; printf 'pid=%s\nid=%s\nfrom=%s\nui=%s\nsha=%s\npst=%s\n' "$pid" "$id" "$was" "$(app_want_ui)" "$(release_sha)" "$(pid_started "$pid")" > "$d/current"; printf '%s\n' "$id" > "$d/last"
  log_ev APP-UPDATE-START "id=$id version=$VERSION sha=$(release_sha) from=$(clean "${was% *}") from_sha=$(clean "${was#* }")"
}

app_ended() {  # app_ended <id> <exit status|lost>: the log line first, then the "running" mark goes (3.0.34's order)
  local id="$1" rc="$2" d ro sh
  d="$(app_dir)"; sh=""; [ "$(kv_get "$d/current" id 2>/dev/null)" = "$id" ] && sh="$(kv_get "$d/current" sha 2> /dev/null)"   # the release it was for
  # reopen= (3.0.42): yes, no (it was running and is not now: The owner opens it) or - (it was not running)
  # (opened: a first install that was to open it, 3.0.146)
  ro=-; grep -qE '^(re)?opened: ' "$d/$id.log" 2>/dev/null && ro=yes; grep -qE '^not (re)?opened: ' "$d/$id.log" 2>/dev/null && ro=no
  if [ "$rc" = 0 ] && ! app_behind > /dev/null && [ "$ro" = no ]; then
    # in place but not running again: a failed update for the owner, who finds their app closed (3.0.54; 3.0.41
    # left it closed). The dispatch tries to open it again (app_reopen_tend); the build is not redone
    log_ev APP-UPDATE-FAILED "id=$id rc=0 reason=not-reopened version=$VERSION sha=$(release_sha)"
  elif [ "$rc" = 0 ] && ! app_behind > /dev/null; then log_ev APP-UPDATED "id=$id version=$VERSION sha=$(release_sha) reopen=$ro"; rm -f "$d/tried"
  elif [ "$rc" = 3 ]; then   # fetch-macos.sh: not on the release yet (3.0.123), or the download broke off (3.0.137): not a
    # failure of this release, tried again
    log_ev APP-UPDATE-FAILED "id=$id rc=3 reason=not-on-the-release-yet version=$VERSION${sh:+ sha=$sh}"; rm -f "$d/tried"; : > "$d/wait"
  else log_ev APP-UPDATE-FAILED "id=$id rc=$(clean "$rc") reason=$(clean "$(grep -m 1 -E 'error:|not found' "$d/$id.log" 2>/dev/null | cut -c1-120)")${sh:+ sha=$sh}"; fi
  [ "$(kv_get "$d/current" id 2>/dev/null)" = "$id" ] && rm -f "$d/current"
  return 0
}
app_left_closed() {  # prints the time of the last update when it left the app closed (reason=not-reopened) and no
  # APP-REOPEN result=yes came after it; else fails. A later update (START, UPDATED, RESTORED) ends it
  local l t
  l="$(grep -E ' APP-UPDATE-(START|FAILED|TIMEOUT) | APP-UPDATED | APP-RESTORED ' "$LOG" 2>/dev/null | tail -n 1)"
  case "$l" in *" APP-UPDATE-FAILED "*" reason=not-reopened"*) ;; *) return 1 ;; esac
  t="$(printf '%s\n' "$l" | sed -n 's/.* t=\([0-9]*\) .*/\1/p')"; is_num "$t" || return 1
  awk -v t="$t" '$3 == "APP-REOPEN" && substr($2, 3) + 0 >= t && / result=yes/ { f = 1 } END { exit f }' "$LOG" 2>/dev/null || return 1
  printf '%s\n' "$t"
}
# ---- a release's own check (3.0.57: "add release checks for work already running and for app recovery"):
# after a DEPLOY, the runs that were going then end on their own (RUN-END and its rc), and the owner's app is updated and
# running again (APP-UPDATED reopen, APP-REOPEN). Once all of it is known, or RUN_MAX_MIN + 30 minutes after the
# release, one DEPLOY-VERIFIED line says how the release went for the work it found running.
deploy_verify_tend() {
  local l t v r sh ha=0
  l="$(grep ' DEPLOY ' "$LOG" 2>/dev/null | tail -n 1)"; [ -n "$l" ] || return 0
  t="$(printf '%s\n' "$l" | sed -n 's/.* t=\([0-9]*\) .*/\1/p')"; is_num "$t" || return 0
  v="$(printf '%s\n' "$l" | sed -n 's/.* version=\([^ ]*\).*/\1/p')"
  grep -q " DEPLOY-VERIFIED deploy=$t " "$LOG" 2>/dev/null && return 0   # this release's, by its time
  [ "$(plat_os)" = macos ] && [ "$APP_UPDATE" = on ] && [ -n "$(plat_app_version)" ] && ha=1
  sh="$(printf '%s\n' "$l" | sed -n 's/.* sha=\([^ ]*\).*/\1/p')"
  # 3.0.64 (3.0.58's check counted two runs that exited 0 while their tasks ended incomplete and blocked):
  # the tasks of the runs it found going, with how each ended (tasks=<id>:<status>,…; tasks_not_done=<n>); the app
  # counts only when its update names this release's commit. 3.0.65: each run's task is known from its
  # TASK-START (same session), and a run that ended is waited for until its task's TASK-DONE is written (a run that
  # ends incomplete writes RUN-END first) or 5 minutes pass; then its task is said "unknown", never left out
  r="$(awk -v t="$t" -v n="$(now)" -v max=$(( (RUN_MAX_MIN + 30) * 60 )) -v ha="$ha" -v sh="$sh" '
    function val(k,   i) { for (i = 4; i <= NF; i++) if (index($i, k "=") == 1) return substr($i, length(k) + 2); return "" }
    $2 !~ /^t=/ { next }
    # a project has one run at a time, so a task line is of the run that started last (3.0.146: only Claude Code says a
    # session, so the tasks of a run on Codex or agy were left out; and one done before the release counted as unfinished)
    { x = substr($2, 3) + 0; k = val("project") " " val("run"); ps = val("project") }
    $3 == "RUN-START" { S[ps] = k; if (x < t) R[k] = 1 }
    $3 == "RUN-END" && x < t { delete R[k] }
    $3 == "RUN-END" && x >= t && (k in R) { E[k] = val("rc"); ET[k] = x }
    $3 == "TASK-START" && (ps in S) && (S[ps] in R) { TK[S[ps]] = val("task") }
    $3 == "TASK-DONE" && (ps in S) && (S[ps] in R) { TK[S[ps]] = val("task"); TS[S[ps]] = (val("status") == "" ? "done" : val("status")) }
    $3 == "APP-UPDATE-FAILED" && val("rc") == "3" { next }   # not on the release yet: tried again, no verdict (3.0.146)
    ($3 == "APP-UPDATED" || $3 == "APP-UPDATE-FAILED" || $3 == "APP-UPDATE-TIMEOUT") && x >= t && (sh == "" || val("sha") == "" || val("sha") == sh) { own = 1; app = ($3 == "APP-UPDATED" && val("reopen") != "no") ? "yes" : "no" }
    $3 == "APP-REOPEN" && x >= t && own && val("result") == "yes" { app = "yes" }   # the reopening of this update only
    END { run = 0; ok = 0; bad = 0; left = 0; nd = 0; tl = ""
      for (k in R) { run++
        if (k in E) { if (E[k] == "0") ok++; else bad++
          if (TK[k] != "" && !(k in TS) && n - ET[k] < 300) left++ }   # its task line may follow its RUN-END
        else left++
        if (TK[k] != "") { st = (k in TS) ? TS[k] : "unknown"; tl = tl (tl == "" ? "" : ",") TK[k] ":" st; if (st != "done") nd++ } }
      if (!ha) app = "-"
      if ((left == 0 && app != "") || n - t >= max)
        printf "running=%d ended_ok=%d ended_failed=%d still_running=%d app=%s after=%d tasks=%s tasks_not_done=%d\n", run, ok, bad, left, (app == "" ? "unknown" : app), n - t, (tl == "" ? "-" : tl), nd }' "$LOG" 2>/dev/null)"
  [ -z "$r" ] || log_ev DEPLOY-VERIFIED "deploy=$t version=$(clean "$v") $r"
}

app_reopen_tend() {  # an update that left the app closed: open it again, three tries at most, each said
  # (APP-REOPEN result=yes|no); found running, it is said once (how=found-running) and the tries end
  local t n
  t="$(app_left_closed)" || return 0
  n="$(awk -v t="$t" '$3 == "APP-REOPEN" && substr($2, 3) + 0 >= t' "$LOG" 2>/dev/null | wc -l | tr -d ' ')"
  [ "${n:-0}" -lt 3 ] || return 0
  if plat_app_runs; then log_ev APP-REOPEN "result=yes how=found-running"; return 0; fi
  plat_app_open > /dev/null 2>&1; sleep 3
  if plat_app_runs; then log_ev APP-REOPEN "result=yes try=$(( n + 1 ))"; else log_ev APP-REOPEN "result=no try=$(( n + 1 ))"; fi
}

cmd_app_ended() {  # _app-ended <id> <exit status>
  case "${1:-}" in ""|*[!A-Za-z0-9_-]*) die "usage: flarmony _app-ended <id> <exit status>" ;; esac
  app_ended "$1" "${2:-}"
}

app_tag() {  # app_tag <version> <commit>: "tag v<version>" when that tag is this commit, "not tag v<version>'s build
  # (v<version> is <sha>)" when it is another, "no tag v<version>" when this repository has no such tag (3.0.48, Codex
  # that was an empty verdict and doctor said OK); nothing in a tested copy or for a bundle without a commit
  local t
  # only a tree that is a repository of its own: a tested copy inside ~/flarmony (.next) would find the parent's tags
  # (3.0.44, the Mac's self-test of 3.0.43), as release_sha
  [ "$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null)" = "$(cd "$ROOT" 2>/dev/null && pwd -P)" ] || return 0
  [ -n "$2" ] || return 0
  t="$(git -C "$ROOT" rev-parse -q --verify "refs/tags/v$1^{commit}" 2>/dev/null | cut -c1-10)"
  [ -n "$t" ] || { echo "no tag v$1"; return 0; }
  if [ "$t" = "$(printf '%s' "$2" | cut -c1-10)" ]; then echo "tag v$1"; else echo "not tag v$1's build (v$1 is $t)"; fi
}
app_status() {  # one line for doctor, health and `flarmony app`: where the owner's app stands against the live release
  # (3.0.43: the app's version is looked up as a tag too, and its commit compared with that tag's)
  local v c s l g
  local ui=""
  v="$(plat_app_version)"
  if [ -z "$v" ] && [ -f "$(app_dir)/wanted" ]; then
    if [ -f "$(app_dir)/current" ]; then echo "updating: no Flarmony.app yet → $VERSION (the dispatch is building it)"; return 0; fi
    if [ "$APP_UPDATE" != on ]; then echo "wanted: no Flarmony.app yet, and APP_UPDATE=off: ~/flarmony/$(app_builder)"; return 0; fi
    if [ "$(head -n 1 "$(app_dir)/tried" 2>/dev/null)" = "$VERSION $(release_sha) $(app_want_ui)" ]; then   # (3.0.146: it was said to wait)
      echo "failed: no Flarmony.app yet: putting it in failed (~/.flarmony-state/app/); ~/flarmony/$(app_builder)"; return 0
    fi
    echo "wanted: no Flarmony.app yet (it could not be had when Flarmony was installed): the dispatch puts it in ~/Applications when it can"; return 0
  fi
  [ -n "$v" ] || { echo "none: no Flarmony.app of $OWNER_NAME's ($(app_builder) builds it)"; return 0; }
  [ "$(plat_app_ui)" = flutter ] && ui=", Flutter"
  c="$(plat_app_commit)"; s="$(release_sha)"; g="$(app_tag "$v" "$c")"
  if ! app_behind > /dev/null && app_left_closed > /dev/null && ! plat_app_runs; then
    echo "closed: $v ($c${g:+, $g}), the live release, but it did not open again after its update (open Flarmony from ~/Applications)"; return 0
  fi
  if ! app_behind > /dev/null; then echo "current: $v ($c${g:+, $g}${ui}), the live release"; return 0; fi
  l="$(grep -E ' APP-UPDATE-(START|FAILED|TIMEOUT) | APP-UPDATED ' "$LOG" 2>/dev/null | tail -n 1)"
  if [ -f "$(app_dir)/current" ]; then echo "updating: $v → $VERSION (the dispatch is building it)"
  elif [ -f "$(app_dir)/wait" ] && [ "$APP_UPDATE" = on ]; then
    echo "waiting: $v, the live release is $VERSION ($s): its app could not be had from the GitHub Release yet; tried again every 30 minutes"
  elif [ "$APP_UPDATE" != on ]; then echo "behind: $v (${c:-no commit}${g:+, $g}), the live release is $VERSION ($s): APP_UPDATE=off, ~/flarmony/$(app_builder)"
  elif printf '%s' "$l" | grep -Eq ' APP-UPDATE-(FAILED|TIMEOUT) ' \
       && [ "$(head -n 1 "$(app_dir)/tried" 2>/dev/null)" = "$VERSION $s $(app_want_ui)" ]; then echo "failed: $v, the live release is $VERSION ($s): the build failed (~/.flarmony-state/app/); ~/flarmony/$(app_builder)"
  elif [ -n "$(awk -v f=$(( $(now) - 900 )) '$3 == "DEPLOY" { d = substr($2, 3) + 0 } END { if (d && d < f) print d }' "$LOG" 2>/dev/null)" ]; then
    # 3.0.36 (Codex): behind a release for over 15 minutes is no longer "the next dispatch": the dispatch is not running
    echo "stale: $v (${c:-no commit}${g:+, $g}), the live release is $VERSION ($s) since over 15 minutes: is the dispatch running? ~/flarmony/$(app_builder)"
  else echo "behind: $v (${c:-no commit}${g:+, $g}), the live release is $VERSION ($s): the next dispatch builds it"; fi
}
cmd_app() {  # app [status] | app flutter
  case "${1:-status}" in
    status) printf 'APP %s\n' "$(app_status)"; printf 'FLUTTER-APP %s\n' "$(fapp_status)" ;;
    flutter)
      [ "$(app_want_ui)" != flutter ] || { echo "MAC_APP=flutter: Flarmony.app itself is the Flutter app (flarmony app status)"; return 0; }
      { [ "$(plat_os)" = macos ] && [ "$APP_UPDATE" = on ]; } || [ -n "${FLARMONY_MOUNT_ROOT:-}" ] ||
        die "the dispatch does not build it ($([ "$(plat_os)" = macos ] && echo APP_UPDATE=off || echo "macOS only")): ~/flarmony/desktop/build-macos.sh --install ~/Applications"
      { mkdir -p "$(app_dir)" && : > "$(app_dir)/flutter.request"; } 2> /dev/null || die "cannot write $(app_dir)/flutter.request"
      echo "REQUESTED (the next dispatch builds \"Flarmony Flutter\" beside Flarmony.app, in ~/Applications; flarmony app status)" ;;
    *) die "app: status | flutter (the dispatch keeps $OWNER_NAME's Flarmony.app at the live release, and Flarmony Flutter.app once asked for; APP_UPDATE=off: by hand)" ;;
  esac
}

# ---- the Flutter app beside it (3.0.120, PLAN-FLUTTER D3): "Flarmony Flutter.app" in ~/Applications, built from
# desktop/ by desktop/build-macos.sh with its own name and bundle id, so Flarmony.app stays as it is until the owner
# switches (D4). `flarmony app flutter` asks for it: the next dispatch builds it and puts it there, not opened (an app
# that comes to the front takes the keyboard from the one the owner types in: the owner opens it). From then on each
# release that changed it (its version or its commit differs from the live tree's) builds it again, as
# Flarmony.app is (FLUTTER-APP-START, -UPDATED, -FAILED, -TIMEOUT): opened again if it was running. One the owner
# removed stays removed (only a new `app flutter` brings it back); a failed build is not tried again for the same
# release. Building it takes Flutter, Xcode and CocoaPods, and a few minutes.
FAPP_MAX_MIN=30

fapp_behind() {  # the Flutter app was built from another release than the live one: "<its version> <its commit>"
  local v c s
  v="$(plat_fapp_field CFBundleShortVersionString)"; [ -n "$v" ] || return 1
  c="$(plat_fapp_field FlarmonyCommit)"; s="$(release_sha)"
  if [ "$v" != "$VERSION" ] || { [ -n "$c" ] && [ -n "$s" ] && [ "$c" != "$s" ]; } || [ -z "$c" ]; then
    printf '%s %s\n' "$v" "${c:--}"; return 0
  fi
  return 1
}

fapp_tend() {  # dispatch: build the Flutter app when it was asked for, or when the live release changed it
  local d pid id was want build why
  [ "$(plat_os)" = macos ] || return 0
  [ "$APP_UPDATE" = on ] || return 0
  d="$(app_dir)"
  # MAC_APP=flutter (3.0.122): Flarmony.app is the Flutter app; the one beside it is no longer kept (the owner removes it)
  [ "$(app_want_ui)" = flutter ] && [ ! -f "$d/flutter.current" ] && { rm -f "$d/flutter.request"; return 0; }
  pid="$(kv_get "$d/flutter.current" pid 2>/dev/null)"; id="$(kv_get "$d/flutter.current" id 2>/dev/null)"
  if run_is_own "$d/flutter.current"; then
    if awake_over "$d/flutter.current" "$FAPP_MAX_MIN"; then
      kill_tree "$pid"; log_ev FLUTTER-APP-TIMEOUT "id=$id after=${FAPP_MAX_MIN}m"; rm -f "$d/flutter.current"
    fi
    return 0
  fi
  [ -f "$d/flutter.current" ] && { fapp_ended "$id" lost; return 0; }   # it ended without telling (a restart)
  build="${FLARMONY_FAPP_BUILD:-$ROOT/desktop/build-macos.sh}"
  [ -f "$build" ] || return 0
  want="$VERSION $(release_sha)"
  if [ -f "$d/flutter.request" ]; then
    rm -f "$d/flutter.request"; why=request
    was="$(fapp_behind)" || was="- -"
  elif [ -d "$(plat_fapp)" ]; then
    was="$(fapp_behind)" || return 0
    [ "$(head -n 1 "$d/flutter.tried" 2>/dev/null)" = "$want" ] && return 0   # this release's build failed once
    why=update
  else return 0; fi
  mkdir -p "$d"; printf '%s\n' "$want" > "$d/flutter.tried"
  id="$(date -u +%Y%m%dT%H%M%SZ)-$(new_token)"
  # shellcheck disable=SC2016  # the inner script expands its own variables
  FL_SH="$build" FL_DIR="$(dirname "$(plat_fapp)")" FL_SELF="$SELF" FL_ID="$id" \
    nohup /bin/bash -c '/bin/bash "$FL_SH" --install "$FL_DIR"; "$FL_SELF" _fapp-ended "$FL_ID" "$?"' > "$d/flutter-$id.log" 2>&1 < /dev/null &
  pid="$!"; printf 'pid=%s\nid=%s\nfrom=%s\npst=%s\n' "$pid" "$id" "$was" "$(pid_started "$pid")" > "$d/flutter.current"
  log_ev FLUTTER-APP-START "id=$id version=$VERSION sha=$(release_sha) why=$why from=$(clean "${was% *}") from_sha=$(clean "${was#* }")"
}

fapp_ended() {  # fapp_ended <id> <exit status|lost>: the log line first, then the "building" mark goes
  local id="$1" rc="$2" d op
  d="$(app_dir)"
  # open= yes (it was running and runs again), no (it was running and did not open again), - (it was not running)
  op=-; grep -q -E '^(re)?opened: ' "$d/flutter-$id.log" 2>/dev/null && op=yes
  grep -q -E '^not (re)?opened: ' "$d/flutter-$id.log" 2>/dev/null && op=no
  if [ "$rc" = 0 ] && [ -n "$(plat_fapp_field CFBundleShortVersionString)" ] && ! fapp_behind > /dev/null; then
    log_ev FLUTTER-APP-UPDATED "id=$id version=$VERSION sha=$(release_sha) open=$op"; rm -f "$d/flutter.tried"
  else
    log_ev FLUTTER-APP-FAILED "id=$id rc=$(clean "$rc") reason=$(clean "$(grep -m 1 -E 'error:|error •|not found' "$d/flutter-$id.log" 2>/dev/null | cut -c1-120)")"
  fi
  [ "$(kv_get "$d/flutter.current" id 2>/dev/null)" = "$id" ] && rm -f "$d/flutter.current"
  return 0
}

cmd_fapp_ended() {  # _fapp-ended <id> <exit status>
  case "${1:-}" in ""|*[!A-Za-z0-9_-]*) die "usage: flarmony _fapp-ended <id> <exit status>" ;; esac
  fapp_ended "$1" "${2:-}"
}

fapp_status() {  # one line for `flarmony app status`: the Flutter app against the live release
  local v c
  v="$(plat_fapp_field CFBundleShortVersionString)"
  if [ "$(app_want_ui)" = flutter ] && [ ! -f "$(app_dir)/flutter.current" ]; then
    echo "not kept: Flarmony.app itself is the Flutter app (MAC_APP=flutter)${v:+; Flarmony Flutter.app $v stays as it is until you remove it}"; return 0
  fi
  if [ -f "$(app_dir)/flutter.current" ]; then echo "building: Flarmony Flutter ${v:+$v → }$VERSION (the dispatch is building it)"; return 0; fi
  if [ -z "$v" ]; then
    if [ -f "$(app_dir)/flutter.request" ]; then echo "asked: the next dispatch builds Flarmony Flutter"
    else echo "none: no Flarmony Flutter.app (flarmony app flutter builds it beside Flarmony.app)"; fi
    return 0
  fi
  c="$(plat_fapp_field FlarmonyCommit)"
  if ! fapp_behind > /dev/null; then echo "current: $v (${c:-no commit}), the live release"
  elif grep -E ' FLUTTER-APP-(START|UPDATED|FAILED|TIMEOUT) ' "$LOG" 2>/dev/null | tail -n 1 | grep -q -E ' FLUTTER-APP-(FAILED|TIMEOUT) '; then
    echo "failed: $v (${c:-no commit}), the live release is $VERSION ($(release_sha)): the build failed (~/.flarmony-state/app/flutter-*.log)"
  else echo "behind: $v (${c:-no commit}), the live release is $VERSION ($(release_sha)): the next dispatch builds it"; fi
}
