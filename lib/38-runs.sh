# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). runs.

# ---------------------------------------------------------------------------------------------------- reviewer runs

# Every scheduled reviewer run takes an id, "<label> Reviewer - <n> - <dd.mm.yyyy>" (n counts the runs of that local
# day), writes it into every line it adds to the project's files, and renames its scheduled task to the next run's id
# so the next session carries that name. The app shows each project's last run.

reviewer_label() {
  local kv
  for kv in $REVIEWER_LABELS; do case "$kv" in "$1="*) echo "${kv#*=}"; return 0 ;; esac; done
  printf '%s' "$1" | tr '[:lower:]' '[:upper:]'
}
dmy() { local d="$1"; printf '%s.%s.%s' "${d#*-*-}" "$(printf '%s' "$d" | cut -d- -f2)" "${d%%-*}"; }  # YYYY-MM-DD -> DD.MM.YYYY
reviewer_next_same_day() {  # reviewer_next_same_day <epoch>: 0 when a later hour of REVIEWER_HOURS is left that local day
  local h=$(( ($1 + TZ_OFFSET_SEC) % 86400 / 3600 ))
  printf '%s\n' "$REVIEWER_HOURS" | tr ',' '\n' | awk -v h="$h" '
    /-/ { split($0, r, "-"); if (r[2] + 0 > h) ok = 1; next }
    NF && $0 + 0 > h { ok = 1 }
    END { exit !ok }'
}

cmd_reviewer() {  # reviewer start|end <project> [summary] | reviewer fire <project> | reviewer fire-setup <project> <url>
  local sub="${1:-}" p="${2:-}" f n day today id next label sm
  need_proj "$p"
  mkdir -p "$STATE/reviewer"; f="$STATE/reviewer/$p"; n="$(now)"; today="$(fmt_day "$n")"; label="$(reviewer_label "$p")"
  case "$sub" in
    runner) shift 2; cmd_reviewer_runner "$p" ${1+"$@"}; return $? ;;
    prompt) reviewer_local_prompt "$p"; return 0 ;;   # what a local reviewer run is given (2.6.0)
    start)
      # 2.6.0: the reviewer runs on the Mac (reviewer runner local): its scheduled task in the cloud ends at once
      if [ -n "${FLARMONY_MOUNT_ROOT:-}" ] && [ "$(reviewer_runner "$p")" = local ]; then
        log_ev REVIEWER-CLOUD-SKIPPED "project=$p"
        echo "busy|$p's reviewer runs on $OWNER_NAME's Mac now (reviewer runner local); this scheduled task has nothing to do"
        return 0
      fi
      if reviewer_busy "$p"; then
        [ -n "$(msgs_ids "$p" open)" ] && kv_set "$(fire_conf "$p")" pending 1
        echo "busy|$(kv_get "$f" id) started $(( n - $(kv_get "$f" started) ))s ago and has not ended"
        return 0
      fi
      day="$(kv_get "$f" day 2>/dev/null)"; sm="$(kv_get "$f" count 2>/dev/null)"; is_num "$sm" || sm=0
      [ "$day" = "$today" ] || sm=0
      sm=$(( sm + 1 ))
      id="$label Reviewer - $sm - $(dmy "$today")"
      if reviewer_next_same_day "$n"; then next="$label Reviewer - $(( sm + 1 )) - $(dmy "$today")"
      else next="$label Reviewer - 1 - $(dmy "$(fmt_day $(( n + 86400 )))")"; fi
      # had: what waits for this run; what comes later is the next one's (3.0.144). One write, and no run without it (3.0.146)
      kv_set "$f" day "$today" count "$sm" id "$id" started "$n" ended "" had "- $(review_waits "$p")" summary "" ||
        { echo "busy|$f could not be written: end now, the next run tries again"; return 0; }
      log_ev REVIEWER-START "project=$p run=$sm"
      echo "run_id|$id"
      echo "next_name|$next" ;;
    end)
      # reviewer end <project> [--accepted <ids>] [--rejected <ids>] <summary>: the tasks this run accepted (ticked in
      # BACKLOG.md) and did not accept (set back, a fix item, a failed gate), comma-separated, "-" for none
      shift 2
      local acc="" rej="" t na=0 nr=0 q=0 rn why="" shp=""
      while [ $# -gt 0 ]; do
        case "$1" in
          --accepted) acc="${2:-}"; shift; [ $# -gt 0 ] && shift ;;
          --reasons) why="${2:-}"; shift; [ $# -gt 0 ] && shift ;;
          --shipped) shp="${2:-}"; shift; [ $# -gt 0 ] && shift ;;
          --rejected) rej="${2:-}"; shift; [ $# -gt 0 ] && shift ;;
          --) shift; break ;;
          *) break ;;
        esac
      done
      sm="$(printf '%s' "$*" | tr '|\r\n' '/  ' | cut_text 300)"
      rn="$(kv_get "$f" count)"
      for t in $(printf '%s' "$acc" | tr ',;' '  '); do
        case "$t" in -|*[!A-Za-z0-9_.-]*) continue ;; esac
        log_ev REVIEW-OUTCOME "project=$p task=$t result=accepted run=$rn"; na=$(( na + 1 ))
      done
      for t in $(printf '%s' "$rej" | tr ',;' '  '); do
        case "$t" in -|*[!A-Za-z0-9_.-]*) continue ;; esac
        log_ev REVIEW-OUTCOME "project=$p task=$t result=rejected run=$rn"; nr=$(( nr + 1 ))
      done
      [ -n "$why" ] && reasons_add "$p" "$rn" "$why"
      reasons_fill "$p" "$rn" "$acc,$rej" "$why"
      # what reached users in this run (a release, a deploy the owner approved, a store build): the score card counts it
      [ -n "$shp" ] && [ "$shp" != - ] && log_ev SHIPPED "project=$p run=$rn what=$(clean "$(printf '%s' "$shp" | cut -c1-120)")"
      case "$sm" in *"nothing new ("*) q=1 ;; esac
      # 3.0.76: what this empty run read; while it stays the same, the next turns are quick (review_fp)
      if [ "$q" = 1 ]; then kv_set "$f" empty_fp "$(review_fp "$p")"; else kv_set "$f" empty_fp ""; fi
      # one in Claude's cloud ends here (one on this machine: when its process does), once (3.0.135)
      [ -n "$(kv_get "$f" ended)" ] || [ "$(reviewer_runner "$p")" = local ] || total_add "$p" review "$(kv_get "$f" started)" "$n" "" "" cloud
      kv_set "$f" ended "$n"; kv_set "$f" summary "$sm"; kv_set "$f" accepted "$na"; kv_set "$f" rejected "$nr"
      log_ev REVIEWER-END "project=$p run=$rn accepted=$na rejected=$nr quick=$q"
      msgs_reply_check "$p"   # a message it took in and left without a reply (3.0.66)
      echo "ENDED $(kv_get "$f" id)" ;;
    fire)
      [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "a reviewer is started from the Mac (not from a mounted view)"
      reviewer_fire "$p" ;;
    fire-setup)
      [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "not from a mounted view"
      fire_setup "$p" "${3:-}" ;;
    *) die "usage: flarmony reviewer start|end|fire|fire-setup <project> …" ;;
  esac
}
