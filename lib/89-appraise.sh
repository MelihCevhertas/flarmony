# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). appraise.

# ---- Codex's appraisals (3.0.31; a project's since 3.0.74, lib/90-appraise-project.sh): one queue, one at a time.
# `appraise request --project <p>` (also from a mounted view) makes the next dispatch give Codex a read-only copy in a
# temporary folder; Codex writes its appraisal to $STATE/appraise/<p>/<id>.md, first line "SCORE: <n>/100, <k>/<n> at
# 85+". The oldest request starts first; one is stopped after APPRAISE_MAX_MIN. Codex runs as the auditor does:
# `exec` read-only and ephemeral in its folder, nothing it can write.
APPRAISE_MAX_MIN=60

appraise_dir() { printf '%s/appraise' "$STATE"; }

appraise_model() {  # the model when nothing closer names one: the request's, else the appraisal model (3.0.99: the weekly
  # auditor's Codex model, kept when the weekly auditor moved into the projects), else Codex's own; before the move the
  # weekly auditor's
  local m="${1:-}"
  [ -n "$m" ] && { printf '%s' "$m"; return 0; }
  m="$(kv_get "$(audit_conf)" appraise_model 2>/dev/null)"
  [ -n "$m" ] && { printf '%s' "$m"; return 0; }
  audit_moved && return 0
  [ "$(auditor_of)" = codex ] && auditor_model
  return 0
}

appraise_tend() {  # dispatch, on the Mac: start the next appraisal asked for (the oldest request first: 3.0.74), stop
  # one that runs too long. One Codex appraisal at a time
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || return 0
  local d pid id cp nx
  d="$(appraise_dir)"
  pid="$(kv_get "$d/current" pid 2>/dev/null)"; id="$(kv_get "$d/current" id 2>/dev/null)"; cp="$(kv_get "$d/current" project 2>/dev/null)"
  if run_is_own "$d/current"; then
    if awake_over "$d/current" "$APPRAISE_MAX_MIN"; then
      stop_tree "$pid" 5; log_ev APPRAISE-TIMEOUT "id=$id$(appraise_pf "$cp") after=${APPRAISE_MAX_MIN}m"
      appraise_ended "$id" timeout "$cp"
    fi
    return 0
  fi
  if [ -f "$d/current" ]; then   # it ended without telling (the Mac slept through it)
    if [ -n "$id" ]; then appraise_ended "$id" lost "$cp"; else rm -f "$d/current"; fi
  fi
  appraise_taken_tend
  pappraise_sched_tend   # a project whose interval came round, at night (3.0.74)
  nx="$(appraise_next)"
  if [ -n "$nx" ] && motor_held codex; then   # Codex's limit: it waits, said once for each limit (3.0.139)
    local un rq="$d/$nx/request"; un="$(kv_get "$(motor_hold_file codex)" until)"
    if [ "$(head -n 1 "$d/.limit_wait" 2> /dev/null)" != "$un" ]; then
      echo "$un" > "$d/.limit_wait"; log_ev APPRAISE-WAIT "id=$(kv_get "$rq" id)$([ "$nx" = - ] || appraise_pf "$nx") reason=limit until=$un"
    fi
    return 0
  fi
  [ -z "$nx" ] || { ! halted && ! net_held; } || return 0   # "stop everything" is this too (3.0.143)
  # the rest of Codex's limits is the owner's (3.0.142): a whole reading waits for room, said once for each wait
  if [ -n "$nx" ] && ! codex_read_room; then
    local rr="$d/$nx/request"
    codex_room_said "$d/.room_wait" || log_ev APPRAISE-WAIT "id=$(kv_get "$rr" id)$([ "$nx" = - ] || appraise_pf "$nx") reason=room $CR_WHY"
    return 0
  fi
  case "$nx" in
    "") return 0 ;;
    *) pappraise_start "$nx"; rm -f "$d/$nx/request.taken" ;;
  esac
  [ ! -f "$d/current" ] || { rm -f "$d/.room_wait"; : > "$d/.read_at"; codex_limit_used; }   # it reads now
}
appraise_taken_tend() {  # a request is taken as <request>.taken while its run is made ready (a minute: the copy, what the
  # machine prints) and gone after it. One that is still there was left by a dispatch that died in between (the machine
  # went to sleep, a power cut): it is asked for again, once (3.0.140: it was lost without a word)
  local d f q n id
  d="$(appraise_dir)"
  for f in "$STATE/appraise.request.taken" "$d"/*/request.taken; do
    [ -f "$f" ] || continue
    q="${f%.taken}"; n="$(kv_get "$f" again)"
    # it began, or has its answer already (3.0.146: that answer was deleted and the reading done twice)
    id="$(kv_get "$f" id)"
    if [ -n "$id" ] && { [ "$(kv_get "$d/current" id 2> /dev/null)" = "$id" ] || [ -s "$d/$id.md" ] || { [ "${f%/*}" != "$STATE" ] && [ -s "${f%/*}/$id.md" ]; }; }; then rm -f "$f"; continue; fi
    if [ -n "$n" ] || [ -f "$q" ]; then log_ev APPRAISE-FAILED "id=$(clean "$(kv_get "$f" id)") reason=interrupted"; rm -f "$f"; continue; fi
    kv_set "$f" again 1; mv "$f" "$q"
  done
}

appraise_pf() { [ -z "${1:-}" ] || printf ' project=%s' "$1"; }   # the project= field of a project's appraisal

appraise_next() {  # the oldest request waiting: a project's name; nothing when none waits
  local d f p
  d="$(appraise_dir)"
  {
    for f in "$d"/*/request; do
      [ -f "$f" ] || continue
      p="${f%/request}"; p="${p##*/}"
      printf '%s %s\n' "$(kv_get "$f" id)" "$p"
    done; } | sort | head -n 1 | cut -d' ' -f2
}

appraise_launch() {  # appraise_launch <codex> <folder> <out file> <model> <id> <prompt> <read mode> [project]: prints the
  # pid of Codex, started in the background, read only in <folder>; at its end <out file> is its answer and
  # `_appraise-ended <id> <exit status> [project]` is called
  # shellcheck disable=SC2016  # the inner script expands its own variables
  FL_BIN="$1" FL_DIR="$2" FL_OUT="$3" FL_MODEL="$4" FL_SELF="$SELF" FL_ID="$5" FL_PR="$6" FL_RS="${7%% *}" \
    FL_RP="$CODEX_READ_PROFILE" FL_PROJ="${8:-}" \
    nohup /bin/bash -c 'set -- exec --cd "$FL_DIR"
      if [ "$FL_RS" = profile ]; then set -- "$@" -c "default_permissions=\"flarmony_read\"" -c "permissions.flarmony_read.filesystem=$FL_RP"
      else set -- "$@" -s read-only; fi
      set -- "$@" --ephemeral --skip-git-repo-check -c model_reasoning_effort=high
      [ -n "$FL_MODEL" ] && set -- "$@" -m "$FL_MODEL"
      "$FL_BIN" "$@" -o "$FL_OUT.tmp" "$FL_PR" < /dev/null > "$FL_OUT.log" 2>&1; rc=$?
      if [ -s "$FL_OUT.tmp" ]; then mv "$FL_OUT.tmp" "$FL_OUT"; else rm -f "$FL_OUT.tmp"; fi
      "$FL_SELF" _appraise-ended "$FL_ID" "$rc" ${FL_PROJ:+"$FL_PROJ"}' > /dev/null 2>&1 < /dev/null &
  echo "$!"
}

appraise_score() {  # the overall score on an appraisal's first lines, or nothing
  head -n 5 "$1" 2>/dev/null | sed -n 's/^[*_# ]*SCORE:[*_ ]*\([0-9][0-9]*\).*/\1/p' | head -n 1
}
appraise_high() {  # how many criteria it put at 85 or more ("SCORE: 64/100, 4/9 at 85+": 3.0.35, a project's 3.0.74),
  # or nothing
  head -n 5 "$1" 2>/dev/null | sed -n 's/^[*_# ]*SCORE:.*[^0-9]\([0-9][0-9]*\)\/[0-9][0-9]* at 85.*/\1/p' | head -n 1
}

appraise_again() {  # appraise_again <id> <project or "">: its request once more, as it was; 1 when that cannot be
  local d q=""
  d="$(appraise_dir)"
  [ "$(kv_get "$d/current" id 2> /dev/null)" = "$1" ] || return 1
  [ -z "$2" ] || q="$d/$2/request"
  [ -n "$q" ] && [ ! -f "$q" ] || return 1
  printf 'id=%s\nmodel=%s\nafter=%s\nvia=%s\n' "$1" "$(kv_get "$d/current" model)" "$(kv_get "$d/current" after)" "$(kv_get "$d/current" via)" > "$q.tmp" || return 1
  mv "$q.tmp" "$q"
}
appraise_ended() {  # appraise_ended <id> <exit status|timeout|lost> [project]: its score into the log (and into the
  # project's record, 3.0.74), the temporary copy gone
  local id="$1" rc="$2" p="${3:-}" d f s h r=""
  d="$(appraise_dir)"
  if [ -z "$p" ] && [ "$(kv_get "$d/current" id 2>/dev/null)" = "$id" ]; then p="$(kv_get "$d/current" project 2>/dev/null)"; fi
  case "$p" in *[!A-Za-z0-9_-]*) p="" ;; esac
  if [ -n "$p" ]; then f="$d/$p/$id.md"; else f="$d/$id.md"; fi
  s="$(appraise_score "$f")"; h="$(appraise_high "$f")"   # the log line first: "current" gone means the line is there (3.0.34)
  # Codex's usage limit (its log's last lines; the lines above them quote what it read): the request goes back and waits
  # for it (3.0.139: it was lost, "rc-1")
  if [ -z "$s" ] && LIMIT_TAIL=5 limit_hold codex "${p:--}" "$f.log" && appraise_again "$id" "$p"; then r=limit
    log_ev APPRAISE-WAIT "id=$id$(appraise_pf "$p") reason=limit until=$(kv_get "$(motor_hold_file codex)" until)"
    kv_get "$(motor_hold_file codex)" until > "$d/.limit_wait"
  elif [ -n "$s" ]; then log_ev APPRAISE-END "id=$id$(appraise_pf "$p") score=$s$( [ -z "$h" ] || printf ' high=%s' "$h")"
  else r="$( [ -s "$f" ] && echo no-score || echo "rc-$rc")"; log_ev APPRAISE-FAILED "id=$id$(appraise_pf "$p") reason=$(clean "$r")"; fi
  [ -z "$p" ] || [ "$r" = limit ] || pappraise_record "$p" "$id" "$s" "$h" "$r"
  appraise_clean "$id"
}
appraise_clean() {  # appraise_clean <id>: its temporary copy and "current" gone
  codex_limit_used
  local d tmp; d="$(appraise_dir)"
  [ "$(kv_get "$d/current" id 2>/dev/null)" = "$1" ] || return 0
  tmp="$(kv_get "$d/current" dir)"
  case "$tmp" in */flarmony-appraise.*) rm -rf "$tmp" ;; esac
  rm -f "$d/current"
}
cmd_appraise_ended() {  # _appraise-ended <id> <exit status> [project]
  case "${1:-}" in ""|*[!A-Za-z0-9_-]*) die "usage: flarmony _appraise-ended <id> <exit status> [project]" ;; esac
  case "${3:-}" in *[!A-Za-z0-9_-]*) die "usage: flarmony _appraise-ended <id> <exit status> [project]" ;; esac
  appraise_ended "$1" "${2:-}" "${3:-}"
}

cmd_appraise() {  # appraise request --project P [--model M] | appraise status|show --project P [id]
  local sub="${1:-status}" m="" id="" p=""
  [ $# -gt 0 ] && shift
  case "$sub" in
    request)
      while [ $# -gt 0 ]; do
        case "$1" in
          --model) m="${2:-}"; shift 2 || die "--model needs a value" ;;
          --project) p="${2:-}"; [ -n "$p" ] || die "appraise: --project <project>"; shift 2 ;;
          *) die "usage: flarmony appraise request --project <project> [--model <model>]" ;;
        esac
      done
      # an appraisal is asked for by the owner or the architect: never by a run of a project
      if [ -n "${FL_P:-}" ]; then
        log_ev GUARD-BLOCK "project=$(clean "$FL_P") task=$(clean "$(kv_get "$EXECS/$FL_P" task 2>/dev/null)") tool=cli why=appraise-from-a-run"
        die "an appraisal${p:+ of $p} is asked for by $OWNER_NAME or its architect, never by a run of $FL_P"
      fi
      if [ -n "$m" ]; then
        printf '%s' "$m" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9._:-]{0,63}$' || die "appraise: a model name like gpt-5.1-codex (letters, digits, . _ : -)"
      fi
      if [ -n "$p" ]; then   # a project's appraisal (3.0.74)
        need_proj "$p"
        pappraise_request "$p" "$m" ""; return
      fi
      die "usage: flarmony appraise request --project <project> [--model <model>]" ;;
    status|show)
      while [ $# -gt 0 ]; do
        case "$1" in
          --project) p="${2:-}"; [ -n "$p" ] || die "appraise: --project <project>"; shift 2 ;;
          *) id="$1"; shift ;;
        esac
      done
      if [ -n "$p" ]; then need_proj "$p"; pappraise_status "$sub" "$p" "$id"; return; fi
      die "usage: flarmony appraise $sub --project <project> [id]" ;;
    *) die "appraise: request --project P [--model M] | status --project P [id] | show --project P [id]" ;;
  esac
}
