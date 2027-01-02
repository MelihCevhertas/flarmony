# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). sections: Flarmony's own section of each project's CLAUDE.md.
# 3.0.70 (owner's decision, 4 Dec 2026: Flarmony updates its section itself). Until 3.0.69 a changed section made
# every project's reviewer queue a "rules update" task, and some of those tasks asked a question. Now dispatch
# rewrites the section itself while the project is idle, commits CLAUDE.md alone, and changes nothing else in it.
# Once per release it also rewrites rollout/<p>/, so no copy there stays behind the templates (the doctor's
# "not what flarmony writes"). A section it cannot place (none, or two), or a CLAUDE.md with changes of its own,
# stays as it is: the reviewer's rules update (review's rules|outdated) still covers that case.

section_replace() {  # section_replace <CLAUDE.md> <section file>: the CLAUDE.md with Flarmony's section replaced
  # The section runs from its heading to the next heading of its level or above ("## ", "# ") outside a code block, or to the end.
  # Exit 3 when there is not exactly one such heading.
  awk -v newf="$2" '
    BEGIN { while ((getline l < newf) > 0) N = N l "\n"; close(newf) }
    { L[NR] = $0 }
    END {
      s = 0; e = 0; c = 0; fence = ""
      for (i = 1; i <= NR; i++) {
        # a fence of ``` or ~~~, up to three spaces in, closed by its own kind; a heading up to three spaces in too
        # (3.0.146: "  ## Our rules" after the section was no end of it, and went away with it)
        h = L[i]; if (h ~ /^ ? ? ?[^ ]/) sub(/^ +/, "", h)
        if (h ~ /^(```|~~~)/) { if (!fence) fence = substr(h, 1, 3); else if (index(h, fence) == 1) fence = ""; continue }
        if (fence) continue
        if (L[i] ~ /^## Executor scheduling and the heavy-step lock/) { c++; if (!s) s = i; continue }
        if (s && !e && h ~ /^#?#[ \t]/) e = i
      }
      if (c != 1) exit 3
      if (!e) e = NR + 1
      for (i = 1; i < s; i++) print L[i]
      printf "%s", N
      for (i = e; i <= NR; i++) print L[i]
    }' "$1"
}

section_tend() {  # section_tend <project>: dispatch, on the Mac
  local p="$1" dir cm sec f k tmp sha bak tracked=0
  [ "$SECTION_UPDATE" = on ] || return 0
  [ "$p" = drill ] && return 0   # the drill writes its own CLAUDE.md
  [ "$(basename "$(reports_dir "$p")")" = "$REPORTS" ] || return 0   # before its migration: the migration task does it
  mkdir -p "$STATE/sections"; f="$STATE/sections/$p"
  if [ "$(kv_get "$f" version 2>/dev/null)" != "$VERSION" ]; then
    project_files "$p" > /dev/null 2>&1 || return 0
    kv_set "$f" version "$VERSION"
  fi
  dir="$(proj_path "$p")"; cm="$dir/CLAUDE.md"; sec="$CONF_DIR/rollout/$p/CLAUDE_section.md"
  [ -f "$cm" ] && [ -f "$sec" ] || return 0
  case "$(cat "$cm")" in *"$(cat "$sec")"*) return 0 ;; esac
  # nothing works in the folder now: no run, no session, no task in progress, the heavy lock not its own
  run_active "$p" && return 0
  [ "$(session_of "$p")" = none ] || return 0
  [ "$(kv_get "$EXECS/$p" state 2>/dev/null)" = working ] && return 0
  [ -d "$LOCK" ] && [ "$(field project "$(lock_line)")" = "$p" ] && return 0
  # one try per section text and CLAUDE.md: a skipped or failed one is not tried again every two minutes
  k="$(cat "$sec" "$cm" | cksum | cut -d' ' -f1)"
  [ "$(kv_get "$f" tried 2>/dev/null)" = "$k" ] && return 0
  kv_set "$f" tried "$k"
  if git -C "$dir" rev-parse --is-inside-work-tree > /dev/null 2>&1 && git -C "$dir" ls-files --error-unmatch CLAUDE.md > /dev/null 2>&1; then
    tracked=1
    if ! git -C "$dir" diff --quiet -- CLAUDE.md || ! git -C "$dir" diff --cached --quiet -- CLAUDE.md; then
      log_ev SECTION-SKIP "project=$p reason=uncommitted"; return 0
    fi
  fi
  tmp="$cm.flarmony.$$"
  if ! section_replace "$cm" "$sec" > "$tmp" 2> /dev/null; then
    rm -f "$tmp"; log_ev SECTION-SKIP "project=$p reason=not-found"; return 0
  fi
  # a whole copy first, and the whole new text after (3.0.146: on a full disk CLAUDE.md was left cut off and committed)
  bak="$STATE/sections/$p.CLAUDE.md.$(now)"
  if ! { cp "$cm" "$bak" && cmp -s "$cm" "$bak"; } 2> /dev/null; then
    rm -f "$tmp" "$bak"; log_ev SECTION-FAILED "project=$p reason=backup"; return 0
  fi
  if ! { cat "$tmp" > "$cm" && cmp -s "$tmp" "$cm"; } 2> /dev/null; then   # in place: the file keeps its mode, its links and its owner
    cat "$bak" > "$cm"; rm -f "$tmp"; log_ev SECTION-FAILED "project=$p reason=write"; return 0
  fi
  rm -f "$tmp"
  sha=-
  if [ "$tracked" = 1 ]; then
    if git -C "$dir" commit -q -m "Flarmony $VERSION: its section of CLAUDE.md" -- CLAUDE.md > "$f.commit" 2>&1; then
      sha="$(git -C "$dir" rev-parse --short=10 HEAD 2> /dev/null)"
    else
      cat "$bak" > "$cm"   # the commit was refused (a hook, no identity): CLAUDE.md as it was
      log_ev SECTION-FAILED "project=$p reason=commit"; return 0
    fi
  fi
  log_ev SECTION-UPDATED "project=$p version=$VERSION commit=$sha"
}
