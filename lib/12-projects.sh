# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). projects.

# ---------------------------------------------------------------------------------------------------- projects

proj_get() {  # proj_get <name> <field#>   fields: 1 name | 2 prio | 3 path | 4 reports | 5 emulator | 6 simulator | 7 ports | 8 note
  [ -f "$PROJECTS" ] || return 1
  awk -F'|' -v n="$1" -v f="$2" '
    /^[ \t]*#/ || /^[ \t]*$/ { next }
    { name = $1; gsub(/^[ \t]+|[ \t]+$/, "", name)
      if (name == n) { v = $f; gsub(/^[ \t]+|[ \t]+$/, "", v); print v; found = 1; exit } }
    END { exit !found }' "$PROJECTS"
}
proj_names() {
  [ -f "$PROJECTS" ] || return 0
  awk -F'|' '/^[ \t]*#/ || /^[ \t]*$/ { next } { n = $1; gsub(/^[ \t]+|[ \t]+$/, "", n); print n }' "$PROJECTS"
}
need_proj() { proj_get "${1:-}" 1 >/dev/null || die "unknown project '${1:-}' (register it in $PROJECTS)"; }
proj_path() {
  local p
  p="$(proj_get "$1" 3)"
  # A cloud session sees the Mac's connected folders as $FLARMONY_MOUNT_ROOT/<folder name> (bin/flarmony-mnt).
  # A folder inside the Mac's state folder (a drill's, 3.0.10) is there under the mounted state folder.
  if [ -n "${FLARMONY_MOUNT_ROOT:-}" ]; then
    case "$p" in */.flarmony-state/*) printf '%s/%s' "$STATE" "${p#*/.flarmony-state/}"; return 0 ;; esac
    printf '%s/%s' "$FLARMONY_MOUNT_ROOT" "$(basename "$p")"; return 0
  fi
  # shellcheck disable=SC2088
  case "$p" in "~/"*) p="$HOME/${p#\~/}" ;; esac
  printf '%s' "$p"
}
proj_prio() { local v; v="$(proj_get "$1" 2)"; is_num "$v" || v=2; echo "$v"; }
# The reports folder: projects.conf's column 4 (default .flarmony-reports). A project whose own migration task has not
# run yet still has .flarmony (2.0.0) or .cc-reports (cc-sched): when the configured folder is one of these three names
# and does not exist, the first of .flarmony-reports, .flarmony, .cc-reports that exists is used, so nothing stops while
# the projects move one by one. Any other configured name is used as it is.
rep_name() {
  local r path o
  r="$(proj_get "$1" 4)"; case "$r" in ""|-) r="$REPORTS" ;; esac
  path="$(proj_path "$1")"
  case "$r" in
    "$REPORTS"|"$REPORTS_20"|"$OLD_REPORTS")
      if [ ! -d "$path/$r" ]; then
        for o in "$REPORTS" "$REPORTS_20" "$OLD_REPORTS"; do [ -d "$path/$o" ] && { r="$o"; break; }; done
      fi ;;
  esac
  printf '%s' "$r"
}
rep_old() { case "$1" in "$REPORTS_20"|"$OLD_REPORTS") return 0 ;; esac; return 1; }  # a name a project moves away from
prompt_file() { printf '%s/%s/next_prompt.md' "$(proj_path "$1")" "$(rep_name "$1")"; }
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
