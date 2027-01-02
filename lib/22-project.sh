# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). project.

cmd_budget() {
  case "${1:-}" in
    "") budget_mode ;;
    normal|tight|stop)
      not_from_a_run budget "whether new tasks start is $OWNER_NAME's choice"
      local old; old="$(budget_mode)"
      mkdir -p "$STATE"
      # beside it, then in its place (3.0.141: a full disk left an empty file, and that read as "normal")
      { echo "$1" > "$BUDGET.tmp.$$" && mv "$BUDGET.tmp.$$" "$BUDGET"; } 2> /dev/null || die "$(tl "kaydedilemedi: $BUDGET yazılamıyor; eski mod duruyor" "not saved: $BUDGET cannot be written; the old mode stands") ($old)"
      [ "$old" != "$1" ] && log_ev BUDGET "mode=$1 from=$old"
      echo "budget $1" ;;
    *) die "usage: flarmony budget [normal|tight|stop]" ;;
  esac
}

wait_table() {  # wait_table <from_epoch> <weeks>: per week and project, heavy waits from the log and what was rotated out of it
  [ -f "$LOG" ] || return 0
  local old=/dev/null; [ -r "$LOG.old" ] && old="$LOG.old"   # (3.0.141: "report 8" said 0 for the older weeks)
  awk -v ws="$1" -v nw="$2" '
    $3 == "ACQUIRED" || $3 == "STALE-TAKEN" || $3 == "WAIT-ABANDONED" {
      t = substr($2, 3) + 0; w = int((t - ws) / 604800); if (t < ws || w >= nw) next
      p = ""; s = 0
      for (i = 4; i <= NF; i++) { if (index($i, "project=") == 1) p = substr($i, 9); if (index($i, "waited=") == 1) s = substr($i, 8) + 0 }
      if (s < 0) s = 0
      tot[w, p] += s; all[w] += s; ev[w, p] = 1; if (s >= 60) cnt[w, p]++; if (s > mx[w, p]) mx[w, p] = s; seen[p] = 1 }
    END { for (w = 0; w < nw; w++) { printf "W %d %d\n", w, all[w] + 0
            for (p in seen) if (ev[w, p]) printf "P %d %s %d %d %d\n", w, p, tot[w, p] + 0, cnt[w, p] + 0, mx[w, p] + 0 } }' "$old" "$LOG"
}

cmd_report() {
  local weeks="${1:-4}" n ws0 w line p tot ptot cnt mx prev=0 met=""
  is_num "$weeks" || die "usage: flarmony report [weeks]"
  n="$(now)"; ws0=$(( $(week_start "$n") - (weeks - 1) * 604800 ))
  echo "Heavy-lock waits per week (weeks start Monday 00:00 $TZ_LABEL; a wait counts in the week it ended)"
  w=0
  while [ "$w" -lt "$weeks" ]; do
    tot=0
    line="$(wait_table "$ws0" "$weeks" | awk -v w="$w" '$1 == "W" && $2 == w { print $3 }')"
    is_num "$line" && tot="$line"
    printf 'week of %s: total %s%s\n' "$(fmt_local $(( ws0 + w * 604800 )) | cut -c1-5)" "$(fmt_dur "$tot")" \
      "$([ "$tot" -gt $(( MACMINI_WEEK_HOURS * 3600 )) ] && echo "  (over ${MACMINI_WEEK_HOURS}h)")"
    wait_table "$ws0" "$weeks" | awk -v w="$w" '$1 == "P" && $2 == w { print $3, $4, $5, $6 }' | sort | while read -r p ptot cnt mx; do
      printf '  %-12s %8s  waits>=1m %3s  longest %s\n' "$p" "$(fmt_dur "$ptot")" "$cnt" "$(fmt_dur "$mx")"
    done
    if [ "$tot" -gt $(( MACMINI_WEEK_HOURS * 3600 )) ]; then
      [ "$prev" = 1 ] && met="$(fmt_local $(( ws0 + (w - 1) * 604800 )) | cut -c1-5) and $(fmt_local $(( ws0 + w * 604800 )) | cut -c1-5)"
      prev=1
    else prev=0; fi
    w=$(( w + 1 ))
  done
  if [ -n "$met" ]; then echo "Mac mini criterion: MET (weeks of $met over ${MACMINI_WEEK_HOURS}h each)"
  else echo "Mac mini criterion: not met (needs two weeks in a row over ${MACMINI_WEEK_HOURS}h)"; fi
}

cmd_status() {
  local n l t m p busy f iv lt st pf pfs line ev rest eff since a x prio task step state touched pos=0 any s h
  n="$(now)"
  busy="$(busy_list "")"
  # what holds now, the pilot's when it is stricter, and beside it what is set (3.0.141: "working 1/2" while one slot was all)
  s="$(slots_now)"; h="$(budget_now)"
  [ "$h" = "$(budget_mode)" ] || h="$h (pilot; set: $(budget_mode))"
  [ "$s" = "$MAX_ACTIVE" ] || s="$s (pilot; set: $MAX_ACTIVE)"
  echo "flarmony status — $(fmt_local "$n") $TZ_LABEL · budget $h · working $(count_words "$busy")/$s · $OWNER_NAME: $(owner_activity)"
  echo
  echo "HEAVY LOCK"
  if [ -d "$LOCK" ]; then
    l="$(lock_line)"; t="$(field t "$l")"; m="$(field max "$l")"
    if is_num "$t"; then since="$(fmt_local "$t") ($(fmt_dur $(( n - t ))) ago)"; else since="$(field since "$l")"; fi
    printf '  %s %s %s · since %s · refreshed %s ago%s%s\n' "$(field project "$l")" "$(field task "$l")" "$(field step "$l")" \
      "$since" "$(fmt_dur "$(lock_age)")" \
      "$(is_num "$t" && is_num "$m" && [ $(( n - t )) -gt $(( m * 60 )) ] && echo " · OVERDUE (max ${m}m)")" \
      "$(lock_stale && echo " · STALE (next acquire takes it)")"
  else
    echo "  free"
  fi
  echo
  echo "QUEUE"
  any=0
  while read -r eff since p a x prio task step state touched; do
    [ -n "${p:-}" ] || continue
    any=1
    if [ "$x" = 1 ]; then st="expired"; else pos=$(( pos + 1 )); st="$state"; [ "$state" = waiting ] && [ "$a" = 0 ] && st="waiting(no poll)"; fi
    printf '  %s %s %s %s P%s · %s · waiting %s%s\n' "$([ "$x" = 1 ] && echo "-" || echo "$pos.")" "$p" "$task" "$step" "$prio" "$st" \
      "$(fmt_dur $(( n - since )))" "$([ "$eff" = 0 ] && [ "$prio" != 0 ] && echo " · aged to front")"
  done <<EOF
$(queue_rows)
EOF
  [ "$any" = 1 ] || echo "  empty"
  echo
  echo "EXECUTORS"
  any=0
  for p in $(proj_names); do
    any=1; f="$EXECS/$p"
    pf="$(prompt_file "$p")"
    if [ -f "$pf" ]; then if prompt_complete "$pf"; then pfs="next_prompt waiting"; else pfs="next_prompt being written"; fi; else pfs="no prompt"; fi
    s="$(queue_files "$p" | grep -c .)"
    [ "$s" -gt 0 ] && pfs="$pfs · $s queued"
    h="$(held_after "$p")"; h="${h%%|*}"   # 3.0.59: as it stands now, not as the last promotion saw it
    [ -n "$h" ] && [ "$s" -gt 0 ] && pfs="$pfs (held after $h: reviewer first)"
    secret_held "$p" && pfs="$pfs (held: a secret in a commit, waits for $OWNER_NAME's answer to $(secret_hold_of "$p" | cut -d' ' -f2))"
    if [ ! -f "$f" ]; then printf '  %-10s P%s · no tick yet · %s\n' "$p" "$(proj_prio "$p")" "$pfs"; continue; fi
    st="$(kv_get "$f" state)"; s="$(kv_get "$f" since)"; is_num "$s" || s="$n"
    [ "$st" = working ] && st="working $(kv_get "$f" task) for $(fmt_dur $(( n - s )))"
    lt="$(kv_get "$f" last_tick)"; iv="$(kv_get "$f" interval)"
    line="$(is_num "$lt" && echo "last tick $(fmt_dur $(( n - lt ))) ago" || echo "no tick yet")"
    # only a session that should tick (3.0.8: an off or headless project has no ticking session; the brief agrees)
    if [ "$(mode_of "$p")" = interactive ] && is_num "$lt" && is_num "$iv" && [ $(( n - lt )) -gt $(( iv * 120 + 300 )) ]; then
      line="$line · NO TICK (session gone?)"
    fi
    printf '  %-10s P%s · %s · %s · %s %sm · %s\n' "$p" "$(proj_prio "$p")" "$st" "$line" "$(kv_get "$f" directive)" "$iv" "$pfs"
  done
  [ "$any" = 1 ] || echo "  no projects in $PROJECTS"
  echo
  echo "LEFT RUNNING"
  cmd_resident list | sed 's/^/  /'
  echo
  echo "HEAVY WAITS"
  local ws; ws="$(week_start "$n")"
  wait_table $(( ws - 604800 )) 2 | awk -v lim=$(( MACMINI_WEEK_HOURS * 3600 )) '
    $1 == "W" { tot[$2] = $3 } $1 == "P" && $4 > 0 { per[$2] = per[$2] sprintf(" %s %dm", $3, int($4 / 60)) }
    END { printf "  this week %dh%02dm%s · last week %dh%02dm%s\n", int(tot[1] / 3600), int(tot[1] % 3600 / 60), (per[1] ? " (" substr(per[1], 2) ")" : ""),
                 int(tot[0] / 3600), int(tot[0] % 3600 / 60), (per[0] ? " (" substr(per[0], 2) ")" : "")
          if (tot[0] > lim && tot[1] > lim) print "  Mac mini criterion MET: both weeks over the limit" }'
  echo
  echo "RECENT EVENTS"
  if [ -f "$LOG" ]; then
    tail -n 8 "$LOG" | while read -r ev t rest; do
      t="${t#t=}"; is_num "$t" || continue
      printf '  %s %s\n' "$(fmt_local "$t")" "$rest"
    done
  else
    echo "  none"
  fi
}

conf_errors() {  # conf_errors <projects.conf>: ERROR lines for duplicate names, shared devices, overlapping ports
  awk -F'|' '
    /^[ \t]*#/ || /^[ \t]*$/ { next }
    { for (i = 1; i <= NF; i++) gsub(/^[ \t]+|[ \t]+$/, "", $i)
      if (seen[$1]++) print "ERROR duplicate project " $1
      if ($5 != "" && $5 != "-") { if ($5 in emu) print "ERROR emulator " $5 " used by " emu[$5] " and " $1; emu[$5] = $1 }
      if ($6 != "" && $6 != "-") { if ($6 in sim) print "ERROR simulator " $6 " used by " sim[$6] " and " $1; sim[$6] = $1 }
      n = split($7, parts, ",")
      for (k = 1; k <= n; k++) { r = parts[k]; gsub(/ /, "", r); if (r == "" || r == "-") continue
        if (index(r, "-")) { lo = substr(r, 1, index(r, "-") - 1) + 0; hi = substr(r, index(r, "-") + 1) + 0 } else { lo = r + 0; hi = lo }
        nr++; rp[nr] = $1; rl[nr] = lo; rh[nr] = hi } }
    END { for (a = 1; a <= nr; a++) for (b = a + 1; b <= nr; b++)
            if (rp[a] != rp[b] && rl[a] <= rh[b] && rl[b] <= rh[a])
              print "ERROR ports " rl[a] "-" rh[a] " (" rp[a] ") overlap " rl[b] "-" rh[b] " (" rp[b] ")" }' "$1"
}

ports_ok() {  # ports_ok <list>: numbers and ranges, each whole, 1 to 65535, a range upwards (3.0.141: "8000-" went in)
  printf '%s\n' "$1" | awk -F, '{ for (i = 1; i <= NF; i++) {
      if ($i !~ /^[0-9]+(-[0-9]+)?$/) exit 1
      n = split($i, a, "-"); lo = a[1] + 0; hi = (n > 1 ? a[2] : a[1]) + 0
      if (lo < 1 || hi > 65535 || lo > hi) exit 1 } }'
}

fill_template() {  # fill_template <template> <project>: <name> <emulator> <simulator> <ports> <path> <folder> <reports> <label> <owner> <asklang> <askfile> <askname> <decfile> <decname> <tzlabel> <designdoc> filled
  # Literal replacement in awk (values via ENVIRON, no escape processing): bash's ${var//pat/rep} treats quotes in the
  # replacement differently in 3.2 (kept) and 5.2 (removed, and & means the match).
  local ftr
  ftr="$(proj_get "$2" 4)"; case "$ftr" in ""|-) ftr="$REPORTS" ;; esac
  FT_NAME="$2" FT_EMU="$(proj_get "$2" 5)" FT_SIM="$(proj_get "$2" 6)" FT_PORTS="$(proj_get "$2" 7)" \
  FT_PATH="$(proj_get "$2" 3)" FT_FOLDER="$(basename "$(proj_get "$2" 3)")" FT_REPORTS="$ftr" \
  FT_LABEL="$(reviewer_label "$2")" FT_OWNER="$OWNER_NAME" FT_LANG="$ASK_LANG" FT_ASK="$ASK_FILE" FT_DEC="$DECISIONS_FILE" FT_TZ="$TZ_LABEL" FT_TR="$(ask_tr && echo 1)" FT_DESIGN="$(design_doc)" awk '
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
    { l = rep(pick($0), "<name>", ENVIRON["FT_NAME"]); l = rep(l, "<emulator>", ENVIRON["FT_EMU"])
      l = rep(l, "<simulator>", ENVIRON["FT_SIM"]); l = rep(l, "<ports>", ENVIRON["FT_PORTS"])
      l = rep(l, "<path>", ENVIRON["FT_PATH"]); l = rep(l, "<folder>", ENVIRON["FT_FOLDER"])
      l = rep(l, "<reports>", ENVIRON["FT_REPORTS"]); l = rep(l, "<label>", ENVIRON["FT_LABEL"])
      l = rep(l, "<owner>", ENVIRON["FT_OWNER"]); l = rep(l, "<asklang>", ENVIRON["FT_LANG"]); l = rep(l, "<askfile>", ENVIRON["FT_ASK"])
      l = rep(l, "<decfile>", ENVIRON["FT_DEC"]); l = rep(l, "<decname>", substr(ENVIRON["FT_DEC"], 1, length(ENVIRON["FT_DEC"]) - 3))   # 3.0.71
      l = rep(l, "<tzlabel>", ENVIRON["FT_TZ"]); l = rep(l, "<designdoc>", ENVIRON["FT_DESIGN"])   # 3.0.102
      print rep(l, "<askname>", substr(ENVIRON["FT_ASK"], 1, length(ENVIRON["FT_ASK"]) - 3)) }' "$1"
}

put_whole() {  # put_whole <file>: stdin becomes <file>, whole and not empty, or <file> stays as it was (1)
  if cat > "$1.tmp.$$" && [ -s "$1.tmp.$$" ] && mv "$1.tmp.$$" "$1"; then return 0; fi
  rm -f "$1.tmp.$$"; echo "flarmony: $1 could not be written; the one before stays" >&2; return 1
}
proj_overlap() {  # proj_overlap <folder>: a registered project whose folder is this one, in it or around it, as "name|folder"
  # (by the folders themselves too, 3.0.141: a link to a project's folder went in as another project)
  local p v vp ap
  ap="$(cd "$1" 2> /dev/null && pwd -P)" || ap="$1"
  for p in $(proj_names); do
    v="$(proj_path "$p")"; vp="$(cd "$v" 2> /dev/null && pwd -P)" || vp="$v"
    if under "$1" "$v" || under "$v" "$1" || under "$ap" "$vp" || under "$vp" "$ap"; then printf '%s|%s\n' "$p" "$v"; return 0; fi
  done
  return 1
}

project_files() {  # (re)write rollout/<name>/: CLAUDE_section.md, prompt_join.md; start_prompt.txt and start_args.txt once
  local name="$1" dir="$CONF_DIR/rollout/$1" bad=0
  mkdir -p "$dir" || return 1
  # each beside the old one, then in its place (3.0.141: a missing template or a full disk left an empty prompt, and "OK")
  fill_template "$ROOT/rollout/CLAUDE_block.md" "$name" | awk '/^---$/ { n++; next } n == 1' | sed '1{/^$/d;}' | put_whole "$dir/CLAUDE_section.md" || bad=1
  fill_template "$ROOT/rollout/prompt_join_template.md" "$name" | put_whole "$dir/prompt_join.md" || bad=1
  fill_template "$ROOT/rollout/reviewer_scheduled_prompt.md" "$name" | put_whole "$dir/reviewer_prompt.md" || bad=1
  fill_template "$ROOT/rollout/ci_setup_task.md" "$name" | put_whole "$dir/ci_setup_task.md" || bad=1   # with the owner's name (3.0.68)
  if [ ! -f "$dir/start_prompt.txt" ]; then
    printf '%s\n' "Read CLAUDE.md first. If <reports>/HANDOFF_executor.md or <reports>/HANDOFF_claude_code.md exists, read it and follow it. Then set up the watch cron as CLAUDE.md \"Executor scheduling and the heavy-step lock\" says: run ~/flarmony/bin/flarmony tick $name now, act on its answer, and create the cron at the interval it prints. If CLAUDE.md has no such section yet, do nothing else and tell $OWNER_NAME the project has not joined flarmony yet." > "$dir/start_prompt.txt"
  fi
  [ -f "$dir/start_args.txt" ] || : > "$dir/start_args.txt"
  if [ ! -f "$dir/headless_prompt.txt" ]; then
    cat > "$dir/headless_prompt.txt" <<HEADLESS
You are the executor of the project "$name", started by flarmony in headless mode (claude -p): no human is watching and there is no watch cron in this run.
1. Read CLAUDE.md, then <reports>/HANDOFF_executor.md if it exists.
2. Read <reports>/next_prompt.md. If it is missing or its last line is not "# end of prompt", end the run without changing anything.
3. Run ~/flarmony/bin/flarmony task start $name <task id from the prompt's title>. On HOLD, end the run without changing anything.
4. Rename next_prompt.md to prompt_<id>.taken.md and do the task exactly as CLAUDE.md and the prompt say. Heavy steps go through ~/flarmony/bin/flarmony run. A question only $OWNER_NAME can answer: skip that part, list it under "Ask $OWNER_NAME" in the report and add it to <reports>/$ASK_FILE in the form CLAUDE.md "Questions for $OWNER_NAME" gives (each on its own line, at the start of the line: "## Q<next number> · <YYYY-MM-DD> · <task id> · open", "**Question:** …", "**Why it matters:** …", "**Options:** A) … B) …", "**Recommendation:** …", "**Risk:** low, medium or high", "**Answer:**" left empty; the field names in English, everything $OWNER_NAME reads in $ASK_LANG); never wait for an answer.
5. Wait for every background command you started before you end (this run stays open while they run). Never end with work still running.
6. Write the report <reports>/task_<id>.md, run ~/flarmony/bin/flarmony task done $name <id>, then end the run. Do not create a cron or a scheduled task and do not take a second prompt.
HEADLESS
  fi
  [ -f "$dir/headless_args.txt" ] || printf '%s\n' "--permission-mode auto --permission-prompts none" > "$dir/headless_args.txt"
  session_files "$name" || bad=1
  echo "$dir"
  return "$bad"
}

session_of() {  # session_of <project>: "running <pid>" when the project's Claude Code session (scheduled_tasks.lock) is alive
  local lockf pid
  lockf="$(proj_path "$1")/.claude/scheduled_tasks.lock"
  [ -f "$lockf" ] || { echo none; return 0; }
  pid="$(sed -n 's/.*"pid":\([0-9]*\).*/\1/p' "$lockf" | head -n 1)"
  if is_num "$pid" && ps -p "$pid" -o command= 2>/dev/null | grep -qi claude; then echo "running $pid"; else echo none; fi
}

cmd_project() {
  local sub="${1:-}" name="${2:-}" path="" prio=2 reports="$REPORTS" emu=- sim=- ports=- note=- title="" p v dir errs bak ap
  case "$sub" in
    set) shift; cmd_project_set ${1+"$@"}; return $? ;;
    list)
      for p in $(proj_names); do
        kv_get_v v "$STATE/projset/$p" title   # the name the app shows (3.0.145): a field more where there is one
        printf 'P|%s|%s|%s|%s|%s|%s|%s|%s|%s%s\n' "$p" "$(proj_prio "$p")" "$(proj_path "$p")" "$(rep_name "$p")" \
          "$(proj_get "$p" 5)" "$(proj_get "$p" 6)" "$(proj_get "$p" 7)" "$(proj_get "$p" 8)" "$(session_of "$p")" "${v:+|$v}"
      done
      return 0 ;;
    add)
      [ -n "$name" ] || die "usage: flarmony project add <name> --path DIR [--prio N] [--reports DIR] [--emulator AVD] [--simulator NAME] [--ports LIST] [--note TEXT] [--title "NAME AS WRITTEN"]"
      shift 2
      while [ $# -gt 0 ]; do
        [ $# -ge 2 ] || die "project add: $1 needs a value"
        case "$1" in
          --path) path="${2:-}" ;; --prio) prio="${2:-}" ;; --reports) reports="${2:-}" ;;
          --emulator) emu="${2:-}" ;; --simulator) sim="${2:-}" ;; --ports) ports="${2:-}" ;; --note) note="${2:-}" ;; --title) title="${2:-}" ;;
          *) die "project add: unknown option $1" ;;
        esac
        shift 2
      done
      case "$name" in -*|*[!a-z0-9_-]*) die "project name '$name': use a-z 0-9 _ - (not - first)" ;; esac
      proj_get "$name" 1 >/dev/null && die "project '$name' is already registered"
      project_title_v title "$name" "$title"
      [ -n "$path" ] && path="$(plat_path_in "$path")"   # ~, and a Windows path on WSL (3.0.112)
      [ -n "$path" ] && [ -d "$path" ] || die "--path: '$path' is not a folder"
      # one project's folder never inside or around another's (3.0.47: both registration paths)
      ap="$(cd "$path" 2> /dev/null && pwd)" || ap="$path"   # a relative --path compared as the folder it names
      v="$(proj_overlap "$ap")" && die "--path: '$path' and the project ${v%%|*}'s folder (${v#*|}) are one inside the other"
      path="$ap"   # what is kept is the whole path (3.0.141: "--path ." was another folder for the dispatch job)
      case "$prio" in 1|2|3) ;; *) die "--prio: 1, 2 or 3" ;; esac
      for v in "$path" "$reports" "$emu" "$sim" "$ports" "$note"; do
        case "$v" in *"|"*) die "no | in values ('$v')" ;; *$'\n'*|*$'\r'*) die "no line end in values ('$v')" ;; esac   # (3.0.141: a second line became a project)
      done
      # the reports folder is one of the project's own (3.0.141: ../other/.flarmony-reports was another project's)
      case "/$reports/" in */../*|*/./*|*[!A-Za-z0-9._/\ -]*) die "--reports: '$reports' is not a plain folder name in the project (letters, digits, . _ - and /)" ;; esac
      case "$reports" in /*) die "--reports: '$reports' must be inside the project" ;; esac
      # the list's fields lose the spaces at their ends (3.0.146: "My App " set up "My App" beside it)
      case "$path" in *[[:space:]]) die "--path: the folder's name ends with a space: give it another name first" ;; esac
      case "$ports" in ""|-) ;; *) ports_ok "$ports" || die "--ports: numbers and ranges like 56320-56390,8080 (1 to 65535)" ;; esac
      [ -n "$emu" ] || emu=-; [ -n "$sim" ] || sim=-; [ -n "$ports" ] || ports=-; [ -n "$note" ] || note=-
      # shellcheck disable=SC2088
      case "$path" in "$HOME"/*) path="~/${path#"$HOME"/}" ;; esac
      # the new list beside the old one, checked, then put in its place under the list's lock (3.0.139: a priority set in
      # the same moment put its older copy over the line just added)
      projects_lock
      if proj_get "$name" 1 > /dev/null; then projects_unlock; die "project '$name' is already registered"; fi
      if v="$(proj_overlap "$ap")"; then projects_unlock; die "--path: '$ap' and the project ${v%%|*}'s folder (${v#*|}) are one inside the other"; fi
      bak="$PROJECTS.tmp.$$"
      if ! { { [ ! -e "$PROJECTS" ] || awk 1 "$PROJECTS"; } && printf '%s | %s | %s | %s | %s | %s | %s | %s\n' "$name" "$prio" "$path" "$reports" "$emu" "$sim" "$ports" "$note"; } > "$bak"; then
        rm -f "$bak"; projects_unlock; die "could not write $PROJECTS: $name is not added"
      fi
      errs="$(conf_errors "$bak")"
      if [ -n "$errs" ]; then
        rm -f "$bak"; projects_unlock
        echo "$errs"
        echo "NOT ADDED: fix the values above" >&2
        return 1
      fi
      projects_put "$bak" "$name is not added"
      dir="$(project_files "$name")"
      log_ev PROJECT-ADD "project=$name prio=$prio"
      # (a project of this id that was taken out may have left another name there)
      kv_get_v v "$STATE/projset/$name" title
      if [ "$v" != "$title" ]; then mkdir -p "$STATE/projset"; kv_set "$STATE/projset/$name" title "$title" || echo "WARN the name to show is not kept: flarmony project set $name title \"$title\""; fi
      echo "ADDED $name"
      echo "files=$dir"
      # on WSL a folder on the Windows disk works, slowly (3.0.112: the Windows app's folder picker can pick one)
      case "$ap" in /mnt/[a-z]/*) plat_wsl && echo "WARN $ap is on the Windows disk: git and the tests run slowly there and file modes do not hold; a folder in Linux's home ($(plat_home_win)) is better" ;; esac
      # 3.0.42 (the owner: setting a project up as simple as it can be): adding it is the only step the owner takes
      [ "$AUTO_SETUP" = on ] && [ -z "${FLARMONY_MOUNT_ROOT:-}" ] && project_autosetup "$name"
      ready_note
      [ -d "$(proj_path "$name")/$reports" ] || echo "WARN no $(proj_path "$name")/$reports yet (the reviewer loop creates it)"
      return 0 ;;
    rm)
      [ -n "$name" ] || die "usage: flarmony project rm <name>"
      need_proj "$name"
      # what still runs could not end properly once its project is gone: its lock would stay, its run be lost (3.0.141)
      if run_active "$name"; then die "$(tl "$name şu an çalışıyor: önce durdur (Durdur düğmesi ya da flarmony stop $name), sonra kaldır" "$name is running now: stop it first (flarmony stop $name), then remove it")"; fi
      if [ -d "$LOCK" ] && [ "$(field project "$(lock_line)")" = "$name" ] && ! lock_stale; then
        die "$(tl "$name şu an ağır bir adımda ($(field step "$(lock_line)")): bitince kaldır" "$name is in a heavy step now ($(field step "$(lock_line)")): remove it when that is over")"
      fi
      if [ "$(kv_get "$EXECS/$name" state 2>/dev/null)" = working ]; then
        # a Terminal session's task too, while that session is open (3.0.146)
        [ "$(session_of "$name")" = none ] || die "$(tl "$name Terminal oturumunda $(kv_get "$EXECS/$name" task) görevini yapıyor: bitince ya da oturumu kapatınca kaldır" "$name works on $(kv_get "$EXECS/$name" task) in its Terminal session: remove it when that is done or the session is closed")"
        echo "WARN $name is working on $(kv_get "$EXECS/$name" task)"
      fi
      projects_lock
      if ! awk -F'|' -v n="$name" '{ k = $1; gsub(/^[ \t]+|[ \t]+$/, "", k) } k != n' "$PROJECTS" > "$PROJECTS.tmp.$$"; then
        rm -f "$PROJECTS.tmp.$$"; projects_unlock; die "could not write $PROJECTS: $name is not removed"
      fi
      projects_put "$PROJECTS.tmp.$$" "$name is not removed"
      log_ev PROJECT-RM "project=$name"
      echo "REMOVED $name (its files in rollout/$name stay)"
      return 0 ;;
    args)
      shift
      cmd_project_args ${1+"$@"}
      return $? ;;
    gate)
      shift
      cmd_project_gate ${1+"$@"}
      return $? ;;
    ci)   # 3.0.60: its GitHub repository; Flarmony pushes it once a night and reads its CI run
      shift
      cmd_project_ci ${1+"$@"}
      return $? ;;
    new)   # 3.0.42 (the owner): a project that does not exist yet: its folder (in --in DIR, else NEW_PROJECT_DIR), git, add
      [ -n "$name" ] || die "usage: flarmony project new <name> [--in DIR] [the options of add]"
      case "$name" in -*|*[!a-z0-9_-]*) die "project name '$name': use a-z 0-9 _ - (not - first)" ;; esac
      proj_get "$name" 1 >/dev/null && die "project '$name' is already registered"
      shift 2; v="${NEW_PROJECT_DIR:-$HOME}"
      # shellcheck disable=SC2088  # a literal ~ in policy.conf, made the home folder here
      case "$v" in "~") v="$HOME" ;; "~/"*) v="$HOME/${v#\~/}" ;; esac
      # --in as add's --path reads it (3.0.117: the Windows app's "Konumu değiştir…" gives \\wsl.localhost\…)
      if [ "${1:-}" = --in ]; then [ -n "${2:-}" ] || die "project new: --in needs a folder"; v="$(plat_path_in "$2")"; shift 2; fi
      [ -d "$v" ] || die "--in: '$v' is not a folder"
      v="$(cd "$v" && pwd)"   # an absolute path is registered (3.0.43: --in . registered a relative one)
      for bak in "$@"; do [ "$bak" = --path ] && die "project new makes its own folder: no --path (an existing folder: flarmony project add)"; done
      dir="${v%/}/$name"
      [ -e "$dir" ] && die "$dir already exists: add it as an existing project (flarmony project add $name --path $dir)"
      # never inside another project's folder (3.0.46: --in ~/qd made one whose sandbox and guard each claimed the other)
      for p in $(proj_names); do under "$dir" "$(proj_path "$p")" && die "$dir would be inside the project $p's folder: choose another place (--in)"; done
      errs="$(mktemp "${TMPDIR:-/tmp}/flarmony-new.XXXXXX")" || die "no temp file"   # before the folder (3.0.141: the folder stayed)
      mkdir "$dir" || { rm -f "$errs"; die "cannot make $dir"; }
      command -v git > /dev/null 2>&1 && git -C "$dir" init -q > /dev/null 2>&1
      # in a subshell: a refused add (a port, a device, a bad option) takes the folder it was made for with it. Whether it
      # was added is read from projects.conf, not from the exit status (3.0.43: `project new x | head -n 1` ended
      # the add with SIGPIPE after its first line, and the registered project lost its folder)
      ( cmd_project add "$name" --path "$dir" ${1+"$@"} ) > "$errs" 2>&1
      # (and it is this folder that was added: another `project new` may have made the name its own meanwhile, 3.0.141)
      if ! proj_get "$name" 1 > /dev/null 2>&1 || ! [ "$(proj_path "$name")" -ef "$dir" ]; then cat "$errs" >&2; rm -f "$errs"; rm -rf "${dir:?}"; echo "NOT MADE: $dir removed again" >&2; return 1; fi
      log_ev PROJECT-NEW "project=$name"
      cat "$errs"; rm -f "$errs"
      return 0 ;;
    setup)   # 3.0.42: what adding a project does now, for one added before (headless, its reviewer here, at once)
      [ -n "$name" ] || die "usage: flarmony project setup <name>"
      need_proj "$name"
      project_autosetup "$name"
      ready_note
      return 0 ;;
    prompt) shift; cmd_project_prompt ${1+"$@"}; return $? ;;   # 3.0.144: for a chat (lib/81)
    files)
      [ -n "$name" ] || die "usage: flarmony project files <name>"
      need_proj "$name"
      dir="$(project_files "$name")" || die "cannot write $CONF_DIR/rollout/$name"
      echo "files=$dir"
      return 0 ;;
    *) die "usage: flarmony project list | add <name> --path DIR … | new <name> [--in DIR] | rm <name> | setup <name> | files <name> | prompt [<name>] | args <name> [--set FLAGS] | gate <name> [--set CMD | --clear]" ;;
  esac
}

cmd_progress() {  # progress <project> [n]: the newest task report — title, status and its last n Progress lines
  local p="${1:-}" n="${2:-8}" dir f
  need_proj "$p"; is_num "$n" || n=8
  dir="$(reports_dir "$p")"   # (3.0.141: a project still in .cc-reports, or with "-" there, showed no progress)
  # shellcheck disable=SC2012  # task_<id>.md names are plain; ls -t is the portable newest-first
  f="$(ls -t "$dir"/task_*.md 2>/dev/null | head -n 1)"
  [ -n "$f" ] || { echo "T|-|-|-|-"; return 0; }
  awk -v n="$n" -v file="$(basename "$f")" -v age=$(( $(now) - $(mtime "$f") )) '
    function bar(s) { gsub(/\|/, "/", s); return s }
    title == "" && /^# / { title = substr($0, 3) }
    status == "" && match($0, /^[*_]*[ \t]*Status:[ \t]*/) { status = substr($0, RLENGTH + 1); gsub(/[*_]+/, "", status); sub(/^[ \t]+/, "", status); sub(/[ \t\r]+$/, "", status) }
    /^## / { inprog = ($0 ~ /^## Progress/); next }
    inprog && /^- / { lines[++c] = substr($0, 3) }
    END { printf "T|%s|%s|%s|%d\n", file, bar(title), bar(status), age
          for (i = (c > n ? c - n + 1 : 1); i <= c; i++) printf "L|%s\n", bar(lines[i]) }' "$f"
}

cmd_events() {  # events [n]: the last n events, newest last
  # One awk (3.0.108): a subshell and a tr for each of the 200 events the app read every 15 seconds. The time is
  # fmt_local's, the rest of the line as `read -r ev t rest` gave it, its "|" as "/".
  local n="${1:-100}"
  is_num "$n" || n=100
  [ -f "$LOG" ] || return 0
  tail -n "$n" "$LOG" | LC_ALL=C awk -v tzo="${TZ_OFFSET_SEC:-0}" '
    function fl(t,   e, z, era, doe, yoe, doy, mp, d, m) {
      e = t + tzo; z = int(e / 86400) + 719468; era = int(z / 146097); doe = z - era * 146097
      yoe = int((doe - int(doe / 1460) + int(doe / 36524) - int(doe / 146096)) / 365)
      doy = doe - (365 * yoe + int(yoe / 4) - int(yoe / 100)); mp = int((5 * doy + 2) / 153)
      d = doy - int((153 * mp + 2) / 5) + 1; m = (mp < 10) ? mp + 3 : mp - 9
      return sprintf("%02d.%02d %02d:%02d", d, m, int((e % 86400) / 3600), int((e % 3600) / 60)) }
    { t = $2; sub(/^t=/, "", t); if (t !~ /^[0-9]+$/) next
      rest = $0; sub(/^[ \t]*[^ \t]+[ \t]+[^ \t]+[ \t]*/, "", rest); sub(/[ \t]+$/, "", rest); gsub(/\|/, "/", rest)
      printf "e|%s|%s\n", fl(t), rest }'
}
