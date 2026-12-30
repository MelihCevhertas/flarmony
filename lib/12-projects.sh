# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). projects.

# ---------------------------------------------------------------------------------------------------- projects

# projects.conf is read with builtins (3.0.108): one brief called proj_get ~150 times and proj_path ~90 times, each an
# awk and a subshell or two, and the app reads the brief every 15 seconds. The *_v forms set a variable (no subshell).
proj_get_v() {  # proj_get_v <var> <name> <field#>   fields: 1 name | 2 prio | 3 path | 4 reports | 5 emulator | 6 simulator | 7 ports | 8 note
  # Lines blank or starting with "#" are skipped; fields are split at "|" and trimmed of spaces and tabs. 1 when the
  # project is not there (the variable is then empty); a missing field is an empty value.
  local _pg_l _pg_n _pg_r _pg_i
  printf -v "$1" '%s' ""
  [ -f "$PROJECTS" ] || return 1
  while IFS= read -r _pg_l || [ -n "$_pg_l" ]; do
    _pg_n="${_pg_l#"${_pg_l%%[![:blank:]]*}"}"
    case "$_pg_n" in ''|'#'*) continue ;; esac
    _pg_n="${_pg_n%%|*}"; _pg_n="${_pg_n%"${_pg_n##*[![:blank:]]}"}"
    [ "$_pg_n" = "$2" ] || continue
    _pg_r="$_pg_l"; _pg_i=1
    while [ "$_pg_i" -lt "$3" ]; do
      case "$_pg_r" in *'|'*) _pg_r="${_pg_r#*|}" ;; *) _pg_r=""; break ;; esac
      _pg_i=$(( _pg_i + 1 ))
    done
    _pg_r="${_pg_r%%|*}"; _pg_r="${_pg_r#"${_pg_r%%[![:blank:]]*}"}"; _pg_r="${_pg_r%"${_pg_r##*[![:blank:]]}"}"
    printf -v "$1" '%s' "$_pg_r"
    return 0
  done < "$PROJECTS"
  return 1
}
proj_get() {  # proj_get <name> <field#>: the field, on its own line; 1 when the project is not there
  local _pgo_v
  proj_get_v _pgo_v "$1" "$2" || return 1
  printf '%s\n' "$_pgo_v"
}
proj_names() {
  local _pn_l _pn_n
  [ -f "$PROJECTS" ] || return 0
  while IFS= read -r _pn_l || [ -n "$_pn_l" ]; do
    _pn_n="${_pn_l#"${_pn_l%%[![:blank:]]*}"}"
    case "$_pn_n" in ''|'#'*) continue ;; esac
    _pn_n="${_pn_n%%|*}"; _pn_n="${_pn_n%"${_pn_n##*[![:blank:]]}"}"
    printf '%s\n' "$_pn_n"
  done < "$PROJECTS"
}
# projects.conf has one writer at a time (3.0.139): projects_lock; the new list into a file beside it; projects_put
projects_lock() { file_lock "$PROJECTS" || die "$(tl "proje listesini şu an başka bir işlem yazıyor; biraz sonra yeniden dene" "another process is writing the project list: try again in a moment") ($PROJECTS)"; }
projects_unlock() { file_unlock "$PROJECTS"; }
projects_put() {  # projects_put <new list> <what stays when it fails>: in its place, the lock given back
  if mv "$1" "$PROJECTS"; then projects_unlock; return 0; fi
  rm -f "$1"; projects_unlock; die "could not write $PROJECTS: $2"
}
need_proj() { proj_get "${1:-}" 1 >/dev/null || die "unknown project '${1:-}' (register it in $PROJECTS)"; }
base_v() {  # base_v <var> <path>: basename's answer, no program (trailing slashes ignored; "/" stays "/")
  local _bv_p="$2"
  while :; do case "$_bv_p" in ?*/) _bv_p="${_bv_p%/}" ;; *) break ;; esac; done
  case "$_bv_p" in /) ;; *) _bv_p="${_bv_p##*/}" ;; esac
  printf -v "$1" '%s' "$_bv_p"
}
proj_path_v() {  # proj_path_v <var> <name>: proj_path into a variable
  local _pp_p _pp_b
  proj_get_v _pp_p "$2"  3
  # A cloud session sees the Mac's connected folders as $FLARMONY_MOUNT_ROOT/<folder name> (bin/flarmony-mnt).
  # A folder inside the Mac's state folder (a drill's, 3.0.10) is there under the mounted state folder.
  if [ -n "${FLARMONY_MOUNT_ROOT:-}" ]; then
    case "$_pp_p" in */.flarmony-state/*) printf -v "$1" '%s/%s' "$STATE" "${_pp_p#*/.flarmony-state/}"; return 0 ;; esac
    base_v _pp_b "$_pp_p"; printf -v "$1" '%s/%s' "$FLARMONY_MOUNT_ROOT" "$_pp_b"; return 0
  fi
  # shellcheck disable=SC2088
  case "$_pp_p" in "~/"*) _pp_p="$HOME/${_pp_p#\~/}" ;; esac
  printf -v "$1" '%s' "$_pp_p"
}
proj_path() { local _ppo_v; proj_path_v _ppo_v "$1"; printf '%s' "$_ppo_v"; }
proj_prio() { local v; proj_get_v v "$1" 2; is_num "$v" || v=2; echo "$v"; }
# The reports folder: projects.conf's column 4 (default .flarmony-reports). A project whose own migration task has not
# run yet still has .flarmony (2.0.0) or .cc-reports (cc-sched): when the configured folder is one of these three names
# and does not exist, the first of .flarmony-reports, .flarmony, .cc-reports that exists is used, so nothing stops while
# the projects move one by one. Any other configured name is used as it is.
rep_name_v() {  # rep_name_v <var> <name>: rep_name into a variable
  local _rn_r _rn_path _rn_o
  proj_get_v _rn_r "$2" 4; case "$_rn_r" in ""|-) _rn_r="$REPORTS" ;; esac
  proj_path_v _rn_path "$2"
  case "$_rn_r" in
    "$REPORTS"|"$REPORTS_20"|"$OLD_REPORTS")
      if [ ! -d "$_rn_path/$_rn_r" ]; then
        for _rn_o in "$REPORTS" "$REPORTS_20" "$OLD_REPORTS"; do [ -d "$_rn_path/$_rn_o" ] && { _rn_r="$_rn_o"; break; }; done
      fi ;;
  esac
  printf -v "$1" '%s' "$_rn_r"
}
rep_name() { local _rno_v; rep_name_v _rno_v "$1"; printf '%s' "$_rno_v"; }
rep_old() { case "$1" in "$REPORTS_20"|"$OLD_REPORTS") return 0 ;; esac; return 1; }  # a name a project moves away from
prompt_file() { local _pf_p _pf_r; proj_path_v _pf_p "$1"; rep_name_v _pf_r "$1"; printf '%s/%s/next_prompt.md' "$_pf_p" "$_pf_r"; }
owner_text() {  # owner_text: stdin with <owner>, <asklang>, <askfile>, <decfile>, <tzlabel>, <designdoc> put in (fixed prompts, 3.0.68)
  FT_DESIGN="$(design_doc)" FT_OWNER="$OWNER_NAME" FT_LANG="$ASK_LANG" FT_ASK="$ASK_FILE" FT_DEC="$DECISIONS_FILE" FT_TZ="$TZ_LABEL" FT_TR="$(ask_tr && echo 1)" awk '
    function rep(s, from, to,   out, i) {
      out = ""
      while ((i = index(s, from)) > 0) { out = out substr(s, 1, i - 1) to; s = substr(s, i + length(from)) }
      return out s
    }
    function pick(s,   out, i, j, k, body) {   # {{tr:…|en:…}} in the language of the owner (3.0.69)
      out = ""
      while ((i = index(s, "{{tr:")) > 0) {
        j = index(substr(s, i), "}}"); if (!j) break
        body = substr(s, i + 5, j - 6); k = index(body, "|en:")
        out = out substr(s, 1, i - 1) (k ? (ENVIRON["FT_TR"] == "1" ? substr(body, 1, k - 1) : substr(body, k + 4)) : body)
        s = substr(s, i + j + 1)
      }
      return out s
    }
    { l = rep(pick($0), "<owner>", ENVIRON["FT_OWNER"]); l = rep(l, "<asklang>", ENVIRON["FT_LANG"]); l = rep(l, "<askfile>", ENVIRON["FT_ASK"])
      l = rep(l, "<decfile>", ENVIRON["FT_DEC"]); l = rep(l, "<decname>", substr(ENVIRON["FT_DEC"], 1, length(ENVIRON["FT_DEC"]) - 3))   # 3.0.71
      l = rep(l, "<tzlabel>", ENVIRON["FT_TZ"]); l = rep(l, "<designdoc>", ENVIRON["FT_DESIGN"])   # 3.0.102
      print rep(l, "<askname>", substr(ENVIRON["FT_ASK"], 1, length(ENVIRON["FT_ASK"]) - 3)) }'
}

design_doc() {  # the design document of this install, as the executors' rules name it (3.0.102): the owner's own
  # DESIGN.md where it is (the private repository), else the public tree's ARCHITECTURE.md
  if [ -f "$ROOT/DESIGN.md" ]; then echo DESIGN.md; else echo ARCHITECTURE.md; fi
}

render_prompt() {  # render_prompt <project> <file>: the file with <reports> replaced by the project's reports folder
  sed "s#<reports>#$(rep_name "$1")#g" "$2"
}
