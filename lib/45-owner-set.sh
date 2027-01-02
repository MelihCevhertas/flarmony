# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). what the owner sets in the app.

# ---- what the owner chooses in the app for the whole of Flarmony (3.0.144). The app's language was its own: on a friend's
# Mac set to Turkish the reviewer went on asking and answering in English, because the questions' language stood in
# policy.conf, a file no one there knew of. Kept in <state>/guard/owner.conf, above policy.conf: bin/flarmony takes only
# ASK_LANG, DECISIONS_FILE and QUOTA from it, and no run may write there (the sandboxes of Claude Code and Codex, the guard)
owner_conf() { printf '%s/guard/owner.conf' "$STATE"; }
owner_conf_set() {  # owner_conf_set <KEY> <value> [<KEY> <value>…]
  mkdir -p "$STATE/guard" 2> /dev/null || die "$(tl "kaydedilemedi: $STATE/guard yazılamıyor" "not saved: $STATE/guard cannot be written")"
  kv_must "$(owner_conf)" "$@"
}

cmd_language() {  # language [tr|en]: the language of the questions, the replies, the summaries and the digest
  local v="${1:-}" new old="$ASK_LANG" p f dec="$DECISIONS_FILE" n=0
  case "$v" in
    "") echo "$ASK_LANG"; return 0 ;;
    tr|TR|[Tt]urkish|[Tt]ürkçe|[Tt]urkce) new=Turkish ;;
    en|EN|[Ee]nglish|[İi]ngilizce) new=English ;;
    *) die "usage: flarmony language [tr|en]" ;;
  esac
  not_from_a_run language "the language is $OWNER_NAME's setting"
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "the language is set on $OWNER_NAME's machine (the app's settings), not from a mounted view"
  if [ "$new" = "$old" ]; then echo "LANGUAGE $new (as before)"; return 0; fi
  for p in $(proj_names); do n=$(( n + 1 )); done
  # the decisions file's name follows the language of a new install; the projects here keep the file they have
  if [ "$n" -gt 0 ]; then owner_conf_set ASK_LANG "$new" DECISIONS_FILE "$dec"; else owner_conf_set ASK_LANG "$new"; fi
  ASK_LANG="$new"
  for p in $(proj_names); do
    f="$CONF_DIR/rollout/$p/headless_prompt.txt"   # written once, for its owner to change: only the language in it
    if [ -f "$f" ]; then LS_OLD="reads in $old)" LS_NEW="reads in $new)" awk '
        { i = index($0, ENVIRON["LS_OLD"]); if (i) $0 = substr($0, 1, i - 1) ENVIRON["LS_NEW"] substr($0, i + length(ENVIRON["LS_OLD"])); print }' "$f" | put_whole "$f" || true; fi
    project_files "$p" > /dev/null || echo "WARN $p: its prompts could not be written in $new: flarmony project files $p" >&2
  done
  log_ev LANGUAGE-SET "lang=$new projects=$n"
  echo "LANGUAGE $new: the next questions and replies; what is there already stays as it was written"
}

quota_switch() {  # quota on|off: may Flarmony read Claude's limits with Claude Code's login
  not_from_a_run quota-set "reading the limits is $OWNER_NAME's setting"
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "set on $OWNER_NAME's machine, not from a mounted view"
  owner_conf_set QUOTA "$1"; QUOTA="$1"
  log_ev QUOTA-SET "on=$1"
  [ "$1" = off ] || quota_tend --force > /dev/null 2>&1 || true
  echo "QUOTA $1"
}

lang_of_machine() {  # lang_of_machine: a new install speaks the machine's language: Turkish there, else as it is
  local l
  [ -z "$(proj_names)" ] && [ ! -e "$(owner_conf)" ] || return 0
  grep -q '^[[:space:]]*ASK_LANG=' "$CONF_DIR/policy.conf" 2> /dev/null && return 0
  l="${FLARMONY_SYSLANG:-$(plat_lang)}"
  case "$l" in tr|tr[-_]*) ;; *) return 0 ;; esac
  ( owner_conf_set ASK_LANG Turkish ) || return 0
  ASK_LANG=Turkish
  echo "OK    language: Turkish, as on $(plat_machine) (the app's settings change it)"
}

project_title_v() {  # project_title_v <var> <project> <text>: the name the app shows for a project, as its owner writes it (3.0.145, the
  # owner: "show its name as it was written"). The id stays what files, commands and the log go by. Empty: the id itself
  local pt po pv
  pt="$(text_nfc "${3:-}" | tr '\n\r\t' '   ' | tr -d '\000-\037\177' | sed 's/^ *//; s/ *$//')"
  case "$pt" in "$2"|-) pt="" ;; *"|"*) die "$(tl "adda | olamaz" "no | in a name") ('$pt')" ;; esac
  [ "$(printf '%s' "$pt" | tr -d '\200-\277' | wc -c)" -le 60 ] || die "$(tl "ad en çok 60 harf olabilir" "a name has at most 60 letters")"
  if [ -n "$pt" ]; then
    for po in $(proj_names); do
      [ "$po" != "$2" ] || continue
      kv_get_v pv "$STATE/projset/$po" title
      if [ "$pt" = "$po" ] || [ "$pt" = "$pv" ]; then die "$(tl "başka bir proje zaten bu adla görünüyor" "another project is shown by this name already"): $pt ($po)"; fi
    done
  fi
  printf -v "$1" '%s' "$pt"
}
