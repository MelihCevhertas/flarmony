# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). preview.

# ---- the app's preview for a screen check (2.6.1): `preview request [--target .|.next]` (also from a mounted view)
# makes the next dispatch build "Flarmony Preview.app" into <repo>/.build with macapp/build.sh --preview and open it:
# its own bundle id and process name, so the owner's own app in ~/Applications is neither replaced nor stopped.
# `preview stop` quits it. Building needs this Mac's swiftc: the dispatch does it, never a mounted view.
PREVIEW_MAX_MIN=15

preview_dir() { printf '%s/preview' "$STATE"; }
preview_app_dir() { printf '%s/.build' "$ROOT"; }

preview_refused() {  # preview_refused <id> <why> <target>
  printf 'id=%s\nrc=refused\nwhy=%s\nended=%s\n' "$1" "$2" "$(now)" > "$(preview_dir)/$1.result"
  log_ev PREVIEW-REFUSED "id=$1 target=$(clean "$3") reason=$2"
}

preview_tend() {  # dispatch: start a requested preview build; quit the preview when asked; stop a build that hangs
  local d pid id t root
  d="$(preview_dir)"
  if [ -f "$STATE/preview.stop" ]; then
    rm -f "$STATE/preview.stop"
    "${FLARMONY_PKILL:-pkill}" -x FlarmonyPreview > /dev/null 2>&1 || true
    log_ev PREVIEW-STOP ""
  fi
  pid="$(kv_get "$d/current" pid 2>/dev/null)"; id="$(kv_get "$d/current" id 2>/dev/null)"
  if run_is_own "$d/current" && [ ! -f "$d/$id.result" ]; then
    if awake_over "$d/current" "$PREVIEW_MAX_MIN"; then
      kill_tree "$pid"; log_ev PREVIEW-TIMEOUT "id=$id after=${PREVIEW_MAX_MIN}m"; rm -f "$d/current"
    fi
    return 0
  fi
  rm -f "$d/current"
  [ -f "$STATE/preview.request" ] || return 0
  id="$(kv_get "$STATE/preview.request" id)"; t="$(kv_get "$STATE/preview.request" target)"
  rm -f "$STATE/preview.request"
  case "$id" in ""|*[!A-Za-z0-9_-]*) log_ev PREVIEW-REFUSED "reason=bad-id"; return 0 ;; esac
  mkdir -p "$d" "$(preview_app_dir)"
  # a refused one has an answer too (3.0.146: its id was UNKNOWN)
  root="$(selftest_root "$t")" || { preview_refused "$id" bad-target "$t"; return 0; }
  [ -f "$root/macapp/build.sh" ] || { preview_refused "$id" no-build-script "$t"; return 0; }
  # shellcheck disable=SC2016  # the inner script expands its own variables
  FL_SH="$root/macapp/build.sh" FL_OUT="$(preview_app_dir)" FL_RES="$d/$id.result" FL_SELF="$SELF" FL_ID="$id" \
    nohup /bin/bash -c '/bin/bash "$FL_SH" --preview "$FL_OUT"; rc=$?
      printf "id=%s\nrc=%s\nended=%s\n" "$FL_ID" "$rc" "$(date -u +%s)" > "$FL_RES"
      "$FL_SELF" _preview-ended "$FL_ID" "$rc"' > "$d/$id.log" 2>&1 < /dev/null &
  pid="$!"; printf 'pid=%s\nid=%s\ntarget=%s\npst=%s\n' "$pid" "$id" "$t" "$(pid_started "$pid")" > "$d/current"; printf '%s\n' "$id" > "$d/last"
  log_ev PREVIEW-START "id=$id target=$t"
}

cmd_preview_ended() {  # _preview-ended <id> <exit status>
  local id="${1:-}" rc="${2:-}"
  if [ "$rc" = 0 ]; then log_ev PREVIEW-BUILT "id=$id app=$(clean "$(preview_app_dir)/Flarmony Preview.app")"
  else log_ev PREVIEW-FAILED "id=$id rc=$rc reason=$(clean "$(grep -m 1 'error:' "$(preview_dir)/$id.log" 2>/dev/null | cut -c1-120)")"; fi
}

cmd_preview() {  # preview request [--target .|.next] | preview status [id] | preview stop
  local sub="${1:-status}" t=. id="" f
  [ $# -gt 0 ] && shift
  while [ $# -gt 0 ]; do
    case "$1" in --target) t="${2:-}"; shift 2 || die "preview: --target is . or .next" ;; *) id="$1"; shift ;; esac
  done
  case "$sub" in
    request)
      selftest_root "$t" > /dev/null || die "preview: --target is . or .next"
      [ ! -f "$STATE/preview.request" ] || die "preview: $(kv_get "$STATE/preview.request" id) waits for the next dispatch already"
      id="$(date -u +%Y%m%dT%H%M%SZ)-$(new_token)"
      mkdir -p "$STATE"
      { printf 'id=%s\ntarget=%s\n' "$id" "$t" > "$STATE/preview.request.tmp" && mv "$STATE/preview.request.tmp" "$STATE/preview.request"; } 2> /dev/null || die "cannot write $STATE/preview.request"
      echo "REQUESTED $id (the next dispatch builds \"Flarmony Preview\", the Swift app, and opens it; flarmony preview status $id)" ;;
    stop)
      mkdir -p "$STATE"; { : > "$STATE/preview.stop"; } 2> /dev/null || die "cannot write $STATE/preview.stop"
      echo "STOP REQUESTED (the next dispatch quits Flarmony Preview)" ;;
    status)
      [ -n "$id" ] || id="$(kv_get "$(preview_dir)/current" id 2>/dev/null)"
      [ -n "$id" ] || id="$(kv_get "$STATE/preview.request" id 2>/dev/null)"
      [ -n "$id" ] || id="$(head -n 1 "$(preview_dir)/last" 2>/dev/null)"
      [ -n "$id" ] || { echo "no preview yet"; return 0; }
      f="$(preview_dir)/$id.result"
      if [ -f "$f" ]; then
        if [ "$(kv_get "$f" rc)" = 0 ]; then echo "BUILT $id"
        elif [ "$(kv_get "$f" rc)" = refused ]; then echo "REFUSED $id ($(kv_get "$f" why))"; return 1
        else echo "FAILED $id rc=$(kv_get "$f" rc) (log: $(preview_dir)/$id.log)"; return 1; fi
      elif [ "$(kv_get "$(preview_dir)/current" id 2>/dev/null)" = "$id" ]; then echo "BUILDING $id"
      elif [ "$(kv_get "$STATE/preview.request" id 2>/dev/null)" = "$id" ]; then echo "WAITING $id (for the next dispatch)"
      else echo "UNKNOWN $id"; return 1; fi ;;
    *) die "preview: request [--target .|.next] | status [id] | stop" ;;
  esac
}
