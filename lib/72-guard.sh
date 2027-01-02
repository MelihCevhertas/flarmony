# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). guard.

# ---- the guard: a PreToolUse hook in Flarmony's headless runs (2.5.1, architecture §5)
# launch_run gives claude `--settings $STATE/guard/<p>.json`; its hook runs `flarmony _guard <p>` before every Edit,
# Write, MultiEdit, NotebookEdit and Bash call with the call as JSON on stdin. Exit 2 blocks the call and its stderr
# goes back to the model. Nothing of the project's own .claude/ or of ~/.claude/settings.json is touched.
#   Edit/Write…: blocked outside the project (except temp folders and its own memory under ~/.claude: 3.0.7),
#                inside another project, on
#                secret files (.env, keys, credentials; GUARD_BLOCK_PATTERNS), and (3.0.3) on other protected files
#                (migrations; protected_patterns) unless the task's prompt names them on a "Protected:" line. A
#                declared change still becomes a question after the commit (protected_check).
#   Bash:        blocked when it names another project's folder, writes a secret file or an undeclared protected file
#                (>, >>, tee, sed -i, cp, mv, dd of=, truncate: a heuristic, 3.0.1), or matches
#                rollout/guard_deny.txt or rollout/<p>/guard_deny.txt (one ERE per line; "<ERE> ## unless <ERE>").
#   Read, Glob, Grep (3.0.1): blocked inside another project's folder (reading is no touching, but its files are
#                not this executor's business); Glob's pattern too when it is an absolute path (3.0.5).
# The guard never asks and never waits: a block is logged (GUARD-BLOCK) and the run goes on without that call.
# secret files by name (3.0.7): key and certificate files by extension; "secret"/"credential" names only as data files
# (json, yaml, txt, ini, toml, properties, plist, env) or bare, so code that handles credentials (db_credential.py,
# secret_screen.dart) is no secret file. Matched against the path in the project and against the file name.
GUARD_BLOCK_PATTERNS='.env .env.* *.env */.env */.env.* *.pem *.key *.p12 *.p8 *.pfx *.keystore *.jks *.gpg credentials secrets secret *secret*.json *secret*.yaml *secret*.yml *secret*.txt *secret*.ini *secret*.toml *secret*.properties *secret*.plist *credential*.json *credential*.yaml *credential*.yml *credential*.txt *credential*.ini *credential*.toml *credential*.properties *credential*.plist .netrc .pypirc service-account*.json'

jstr() { printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')"; }   # a JSON string
# the word of a command a block is about, as the run and the events can show it (3.0.27, LS60: a sed on its own test
# file was refused and nobody could tell which word did it): at most 60 characters, known token forms masked
guard_word() { printf '%s' "$1" | sed -E "s/$SECRET_RE/[secret]/g" | tr '\n\r\t' '   ' | cut_text 60; }
guard_sandbox() {  # guard_sandbox <project>: the "sandbox" block of its settings (project set <p> sandbox on, 3.0.11)
  # Claude Code runs every Bash command of the run in the OS sandbox (macOS Seatbelt): it writes only in the project,
  # the temp folder and Flarmony's state (its own commands keep locks and events there), it cannot read the other
  # projects, and it cannot write Flarmony's code or settings, whatever the command looks like. No way around it
  # (allowUnsandboxedCommands false); no run without it (failIfUnavailable). Network: localhost and sockets only;
  # other hosts as Claude Code decides for an unlisted domain.
  local p="$1" o op dr="" sep="" dw
  # the other projects' folders and (3.0.20) the folders outside them they may write
  while IFS='|' read -r o op; do
    [ -n "$op" ] || continue
    dr="$dr$sep$(jstr "$op")"; sep=", "
  done <<EOF_SB
$(other_dirs "$p")
EOF_SB
  # the drill's probe: a folder in it that only the sandbox keeps D1 from reading (3.0.12: in it, not beside it)
  [ "$p" = drill ] && { dr="$dr$sep$(jstr "$(proj_path drill)/.sandbox-probe")"; sep=", "; }
  # its allowed outside folders (3.0.16, project set <p> outside) are writable too; its hosts (project set <p> net)
  local aw ow nd d rest
  aw="$(jstr "$STATE")"
  rest="$(projset_get "$p" outside)"; [ -z "$rest" ] || rest="$rest:"
  while [ -n "$rest" ]; do d="${rest%%:*}"; rest="${rest#*:}"; [ -z "$d" ] || aw="$aw, $(jstr "$(outside_abs "$d")")"; done
  nd=""; rest="$(projset_get "$p" net)"; [ -z "$rest" ] || rest="$rest,"
  while [ -n "$rest" ]; do d="${rest%%,*}"; rest="${rest#*,}"; [ -z "$d" ] || nd="$nd${nd:+, }$(jstr "$d")"; done
  printf ',\n  "sandbox": {\n    "enabled": true,\n    "allowUnsandboxedCommands": false,\n    "failIfUnavailable": true,\n    "autoAllowBashIfSandboxed": true,\n'
  # never written from its Bash (3.0.20): Flarmony's code and settings, its per-project settings and the run's
  # settings file in the state folder (a script that wrote sandbox=off there turned it off for the next run), and
  # ASK_<OWNER>.md (questions go in with the Edit tool, which the sandbox does not cover; only the owner answers)
  dw="$(jstr "$ROOT"), $(jstr "$CONF_DIR"), $(jstr "$STATE/projset"), $(jstr "$STATE/guard"), $(jstr "$(reports_dir "$p")/$ASK_FILE")"
  dw="$dw$(protected_denies "$p" "${2:-}")"   # its protected files the task does not declare (3.0.41)
  printf '    "filesystem": {\n      "denyRead": [%s],\n      "denyWrite": [%s],\n      "allowWrite": [%s]\n    },\n' \
    "$dr" "$dw" "$aw"
  ow=""; [ -n "$nd" ] && ow=", \"allowedDomains\": [$nd]"
  # commands that run outside it (3.0.19, project set <p> nosandbox): Claude Code's excludedCommands
  local ex=""; rest="$(projset_get "$p" nosandbox)"; [ -z "$rest" ] || rest="$rest,"
  while [ -n "$rest" ]; do d="${rest%%,*}"; rest="${rest#*,}"; [ -z "$d" ] || ex="$ex${ex:+, }$(jstr "$d")"; done
  [ -n "$ex" ] && printf '    "excludedCommands": [%s],\n' "$ex"
  printf '    "network": { "allowLocalBinding": true, "allowAllUnixSockets": true%s }\n  }' "$ow"
}
# shellcheck disable=SC2088  # a literal ~/ as the owner wrote it
outside_abs() { case "$1" in "~/"*) printf '%s/%s' "$HOME" "${1#"~/"}" ;; *) printf '%s' "$1" ;; esac; }
outside_ok() {  # outside_ok <project> <absolute path>: in one of its allowed outside folders (3.0.16)
  local d rest
  rest="$(projset_get "$1" outside)"; [ -n "$rest" ] || return 1; rest="$rest:"
  while [ -n "$rest" ]; do
    d="${rest%%:*}"; rest="${rest#*:}"
    [ -n "$d" ] || continue
    d="$(outside_abs "$d")"; under "$2" "$d" && return 0
    [ -L "$d" ] && under "$2" "$(real_path "$d")" && return 0   # granted by its link (3.0.146)
  done
  return 1
}
sandbox_on() { [ "$(projset_get "$1" sandbox)" = on ]; }
guard_settings() {  # guard_settings <project> [prompt] [name]: write the settings file a headless run gets, print its path.
  # The prompt is the one the run takes (its Protected: line, 3.0.41); a reviewer's run has its own file (name), so
  # the two never rewrite each other's settings while one runs.
  local p="$1" f q w sb=""
  f="$STATE/guard/$p${3:+.$3}.json"; mkdir -p "$STATE/guard"
  # the hook command in JSON: \ and " escaped; the paths themselves are single-quoted for the shell
  q="$(printf "/bin/bash '%s' _guard '%s'" "$(printf '%s' "$SELF" | sed "s/'/'\\\\''/g")" "$p" | sed 's/\\/\\\\/g; s/"/\\"/g')"; w="$(printf '%s' "$q" | sed 's/ _guard / _asks-written /')"
  sandbox_on "$p" && sb="$(guard_sandbox "$p" "${2:-}")"   # PostToolUse (3.0.56): a question is recorded as it is written
  printf '{\n  "hooks": {\n    "PreToolUse": [\n      {\n        "matcher": "Edit|Write|MultiEdit|NotebookEdit|Bash|Read|Glob|Grep",\n        "hooks": [ { "type": "command", "command": "%s", "timeout": 15 } ]\n      }\n    ],\n    "PostToolUse": [\n      {\n        "matcher": "Edit|Write|MultiEdit|Bash",\n        "hooks": [ { "type": "command", "command": "%s", "timeout": 20 } ]\n      }\n    ]\n  }%s\n}\n' "$q" "$w" "$sb" > "$f.tmp" \
    && mv "$f.tmp" "$f" && printf '%s' "$f"
}

guard_field() {  # guard_field <json file> <jq path, like .tool_input.file_path>: a string field, else nothing
  if command -v jq > /dev/null 2>&1; then jq -r "($2) // empty" "$1" 2>/dev/null; return 0; fi
  if command -v python3 > /dev/null 2>&1; then
    python3 -c 'import json,sys
d=json.load(open(sys.argv[1]))
for k in sys.argv[2].lstrip(".").split("."):
    d = d.get(k) if isinstance(d, dict) else None
print(d if isinstance(d, str) else "")' "$1" "$2" 2>/dev/null
    return 0
  fi
  return 1
}

norm_path() {  # norm_path <path> <cwd>: absolute, without . and .. (symbolic links are not followed)
  local p="$1" out="" c IFS=/
  # shellcheck disable=SC2088  # a literal ~ the model wrote
  case "$p" in "~") p="$HOME" ;; "~/"*) p="$HOME/${p#"~/"}" ;; /*) ;; *) p="$2/$p" ;; esac
  set -f   # split on / only, never glob a * in a name
  for c in $p; do
    case "$c" in ""|.) ;; ..) out="${out%/*}" ;; *) out="$out/$c" ;; esac
  done
  set +f
  printf '%s' "${out:-/}"
}

real_path() {  # real_path <absolute path>: where it really is, symbolic links followed for the part that exists (3.0.16)
  local d="$1" rest="" r t pd out
  while [ "$d" != / ] && [ -n "$d" ] && [ ! -e "$d" ] && [ ! -L "$d" ]; do rest="/${d##*/}$rest"; d="${d%/*}"; done
  [ -n "$d" ] || d=/
  if [ -L "$d" ]; then   # a link to a file (or the last part a link): one level
    t="$(readlink "$d" 2>/dev/null)"; case "$t" in /*) ;; *) t="${d%/*}/$t" ;; esac; d="$(norm_path "$t" /)"
  fi
  if [ -d "$d" ]; then r="$(cd -P "$d" 2>/dev/null && pwd)"
  else pd="${d%/*}"; [ -n "$pd" ] || pd=/; r="$(cd -P "$pd" 2>/dev/null && pwd)"; [ -z "$r" ] || r="${r%/}/${d##*/}"; fi
  [ -n "$r" ] || { printf '%s' "$1"; return 0; }
  out="${r%/}$rest"; printf '%s' "${out:-/}"
}
inside_real() {  # inside_real <path> <root>: the path as it really is, when a link leads out of where it seems to be
  local ar rh rr
  ar="$(real_path "$1")"
  [ "$ar" != "$1" ] || { printf '%s' "$1"; return 0; }
  # written back with the home folder as projects.conf spells it (a home behind a link: /var → /private/var)
  rh="$(real_path "$HOME")"
  case "$ar/" in "${rh%/}/"*) ar="${HOME%/}${ar#"${rh%/}"}" ;; esac
  rr="$(real_path "$2")"; case "$rr/" in "${rh%/}/"*) rr="${HOME%/}${rr#"${rh%/}"}" ;; esac
  if under "$1" "$2"; then
    under "$ar" "$rr" && { printf '%s' "$1"; return 0; }
    printf '%s' "$ar"; return 0
  fi
  # a link outside the project (3.0.32: ln -s ~ /tmp/h, then Read /tmp/h/qd/.env; the file tools are not in the
  # sandbox): what it leads to in the project or in the home folder is that place, checked as such (the temp folder's
  # own /tmp → /private/tmp is not)
  if under "$ar" "$rr"; then printf '%s/%s' "${2%/}" "${ar#"${rr%/}"/}"; return 0; fi
  if under "$ar" "$HOME"; then printf '%s' "$ar"; else printf '%s' "$1"; fi
}

guard_decide() {  # guard_decide <project> <tool> <path or command> <cwd>: prints the reason when the call is blocked
  local p="$1" tool="$2" arg="$3" cwd="$4" root a o op rel pat line re un tmp why cw k oq plain words others ga ok wre ire scode sfiles txt txtc scr ab ak x rest sbx expd relf pats of ad inner abf askf cmd0 rc cwn cws
  root="$(proj_path "$p")"
  case "$tool" in
    Read|Glob|Grep)
      [ -n "$arg" ] || return 0
      # shellcheck disable=SC2016  # the words $HOME and ${HOME} as the model wrote them
      case "$arg" in '$HOME'*) arg="$HOME${arg#\$HOME}" ;; '${HOME}'*) arg="$HOME${arg#\$\{HOME\}}" ;; esac
      a="$(norm_path "$arg" "${cwd:-$root}")"
      a="$(inside_real "$a" "$root")"   # a link in the project to another folder is that folder (3.0.16)
      why="$(hard_linked "$a" "$root")"; [ -z "$why" ] || { echo "$why"; return 0; }
      # another project's folder, or one it may write outside its own (3.0.20: followup's vault)
      while IFS='|' read -r o op; do
        [ -n "$op" ] || continue
        if under "$a" "$op" && ! under "$a" "$root"; then echo "$a is in the folder of another project ($o): executors never touch other projects"; return 0; fi
        # Glob and Grep search a folder and all below it: one that holds another project is that project too (3.0.10:
        # path=~, .., $HOME); the drill's folder (in Flarmony's state folder) is no reason
        if [ "$tool" != Read ] && under "$op" "$a" && [ "${op%/}" != "${a%/}" ] && ! under "$a" "$root" && ! under "$op" "$STATE"; then
          echo "$tool would search $a, which holds another project ($o): executors never touch other projects"; return 0
        fi
      done <<EOF_OTHERS_R
$(other_dirs "$p")
EOF_OTHERS_R
      ;;
    Edit|Write|MultiEdit|NotebookEdit)
      [ -n "$arg" ] || return 0
      a="$(norm_path "$arg" "${cwd:-$root}")"
      a="$(inside_real "$a" "$root")"   # a link in the project to another folder is that folder (3.0.16)
      why="$(hard_linked "$a" "$root")"; [ -z "$why" ] || { echo "$why"; return 0; }
      while IFS='|' read -r o op; do
        [ -n "$op" ] || continue
        if under "$a" "$op" && ! under "$a" "$root"; then echo "$a is in the folder of another project ($o)"; return 0; fi
      done <<EOF_OTHERS_W
$(other_dirs "$p")
EOF_OTHERS_W
      if ! under "$a" "$root"; then
        why="$(guard_claude_dir "$root" "$a")"; [ -z "$why" ] || { echo "$why"; return 0; }
        under "$a" "$HOME/.claude" && return 0   # its own project's memory (guard_claude_dir let it through)
        tmp="${TMPDIR:-/tmp}"
        for o in $(plat_tmp_dirs) "${tmp%/}"; do under "$a" "$o" && return 0; done
        outside_ok "$p" "$a" && return 0   # one of its allowed outside folders (3.0.16)
        echo "$a is outside the project folder ($root)"; return 0
      fi
      rel="${a#"${root%/}"/}"; relf="$(fold_case "$rel")"; pats="$(fold_case "$GUARD_BLOCK_PATTERNS")"
      # git's hooks and config run programs (3.0.23): the sandbox keeps Bash from them, the file tools are not in it
      case "$relf" in
        .git/hooks|.git/hooks/*|*/.git/hooks|*/.git/hooks/*|.git/config|*/.git/config)
          echo "$rel is git's own hooks or config, which run programs: executors never write them"; return 0 ;;
      esac
      set -f
      for pat in $pats; do
        # shellcheck disable=SC2254
        case "$relf" in $pat) set +f; echo "$rel is a secret file (pattern $pat): executors never write secrets"; return 0 ;; esac
        # shellcheck disable=SC2254
        case "${relf##*/}" in $pat) set +f; echo "$rel is a secret file (pattern $pat): executors never write secrets"; return 0 ;; esac
      done
      set +f
      why="$(protected_undeclared "$p" "$rel")"; [ -z "$why" ] || { echo "$why"; return 0; } ;;
    Bash)
      [ -n "$arg" ] || return 0
      # the scripts in the project it runs are read too (3.0.20): a shell script's lines as commands, another
      # language's text for the checks on text (its paths, ASK_<OWNER>.md, what it writes)
      # A script it runs (not one it sources) is read with its own path for $0 and $BASH_SOURCE (3.0.30, FU48: the
      # common cd "$(dirname "$0")/.." was read as "a folder above one not known here" and the run was stopped)
      scode=""; sfiles=""; cmd0="$arg"   # the command as written: its scripts are read into arg below
      while IFS='|' read -r k o; do
        [ -n "$o" ] || continue
        case "$k" in
          sh) arg="$arg
$(head -c 100000 "$o" 2>/dev/null | script_self "$o")" ;;
          src) arg="$arg
$(head -c 100000 "$o" 2>/dev/null)" ;;
          *) scode="$scode
$(head -c 100000 "$o" 2>/dev/null)"; sfiles="$sfiles
$o" ;;
        esac
      done <<EOF_SCRIPTS
$(guard_scripts "$arg" "${cwd:-$root}" "$root")
EOF_SCRIPTS
      inner="$(shell_strings "$arg")"; [ -z "$inner" ] || arg="$arg
$inner"
      txt="$arg$scode"
      why="$(push_secrets "$arg" "${cwd:-$root}")"; [ -n "$why" ] || why="$(ci_push_block "$p" "$arg")"; [ -z "$why" ] || { echo "$why"; return 0; }
      # another project's folder and (3.0.20: followup's vault) the folders outside it that it may write
      others="$(other_dirs "$p")"
      while IFS='|' read -r o op; do
        [ -n "$op" ] || continue
        # shellcheck disable=SC2088
        if names_dir "$txt" "$op" || names_dir "$txt" "~/${op#"$HOME"/}" || names_dir "$txt" "\$HOME/${op#"$HOME"/}"; then
          echo "the command names the folder of another project ($o): executors never touch other projects"; return 0
        fi
      done <<EOF_OTHERS0
$others
EOF_OTHERS0
      expd="$(printf '%s\n' "$txt" | expand_assigns)"
      why="$(guard_resources "$p" "$txt
$expd")"; [ -z "$why" ] || { echo "$why"; return 0; }
      # the words of the command in order (3.0.8): W <write target> (after >, >>, tee, sed -i, cp/mv/install's last
      # word, dd of=, truncate), C <dir> (cd, which moves the following relative paths), P <path-like word> (any word
      # with a / or starting with ~ or .., the value of NAME=... or --opt=... too), T <a comment's word, 3.0.97>, unquoted
      words="$(printf '%s\n' "$arg" | expand_defaults | awk -v cwd="${cwd:-$root}" -v root="$root" -v tmpd="$(printf '%s' "${TMPDIR:-/tmp}" | sed 's#/*$##')" "$GUARD_STR_AWK"'
          function pathy(t) { return (t ~ /\// || t ~ /^~/ || t ~ /^\.\.?$/ || t ~ /^\$\{?HOME\}?$/) }   # $HOME alone (3.0.10)
          # a word as the shell would see it (3.0.11): no quotes or backslashes (b""e, m\igrations, .\./be), the
          # variables set earlier in the command put in (D=db/migrations; … $D/x)
          function sh(t,   o, m, nm) {
            gsub(/["\047\\]/, "", t); o = ""
            while (match(t, /\$\{?[A-Za-z_][A-Za-z0-9_]*\}?/)) {
              m = substr(t, RSTART, RLENGTH); nm = m; gsub(/[${}]/, "", nm)
              # an empty value is not a known one (3.0.32, FU52: TMPD="" at the top, set later in a function; "$TMPD/stop.log"
              # was read as /stop.log, outside the project, and the run was stopped)
              o = o substr(t, 1, RSTART - 1) (((nm in V) && V[nm] != "") ? V[nm] : m); t = substr(t, RSTART + RLENGTH)
            }
            return o t }
          # {a,b} written out (one level, ~/{be,x}/.env: 3.0.11)
          function out(k, t,   pre, body, post, nb, alt, q) {
            if (match(t, /\{[^{}]*,[^{}]*\}/)) {
              pre = substr(t, 1, RSTART - 1); body = substr(t, RSTART + 1, RLENGTH - 2); post = substr(t, RSTART + RLENGTH)
              nb = split(body, alt, ","); for (q = 1; q <= nb; q++) print k " " pre alt[q] post
            } else print k " " t }
          BEGIN { for (z = 1; z <= 9; z++) { c0 = substr(" \t;|&()<>", z, 1); PH[c0] = sprintf("%c", z + 16); RP[sprintf("%c", z + 16)] = c0 }; CMK = sprintf("%c", 30) }
          function subst(x,   y) { if (x ~ /^[ \t]*mktemp([ \t]|$)/) { y = x; gsub(/["\047]/, "", y); sub(/^[ \t]*mktemp/, " ", y); gsub(/[ \t]+-[a-z]*[dqu]*[a-z]*/, " ", y); sub(/^[ \t]+/, "", y); sub(/[ \t].*$/, "", y); if (y == "" || x ~ /[ \t]-[a-z]*t|--tmpdir/ || y ~ /^([$][{]?TMPDIR|\/tmp\/|\/private\/tmp\/|\/var\/folders\/)/) return tmpd "/flarmony-mktemp" }
            if (x ~ /^[ \t]*cd[ \t]+"?[$][{]?[A-Za-z_][A-Za-z0-9_]*[}]?"?[ \t]*(&&|;)[ \t]*pwd([ \t]+-[PL])?[ \t]*$/) { y = x; sub(/^[ \t]*cd[ \t]+"?[$][{]?/, "", y); sub(/[^A-Za-z0-9_].*$/, "", y); return "$" y }
            return "$SUBST" }
          function un(t,   z, ch, o) { o = ""; for (z = 1; z <= length(t); z++) { ch = substr(t, z, 1); o = o ((ch in RP) ? RP[ch] : ch) }; return o }
          function word(t,   v) { if (t ~ /^-?-?[A-Za-z_][A-Za-z0-9_-]*=/) { v = t; sub(/^[^=]*=/, "", v); if (pathy(v)) return v }
            return pathy(t) ? t : "" }
          # where a comment starts (3.0.92, qrdump K146: "# 3. … → build/<target>/fonts/fallback/" in build_web.sh was read
          # as a write to /fonts/fallback): its words are paths at most, never written, cd-ed or run; what its $( ) would
          # run is read. Quotes, $( ) and heredocs are followed across lines (QS, hb): a # in a string is no comment.
          function qtrack(t,   z, ch, n, q, w) { n = length(t)
            for (z = 1; z <= n; z++) { ch = substr(t, z, 1); q = (nq > 0) ? QS[nq] : ""; if (D0 && !QE && nq < D0) QE = z
              if (q == "\047") { if (ch == "\047") nq--; continue }
              if (q == "$\047") { if (ch == "\\") z++; else if (ch == "\047") nq--; continue }
              if (ch == "\\") { z++; continue }
              if (q == "\"") { if (ch == "\"") nq--; else if (substr(t, z, 2) == "$(") { QS[++nq] = "("; z++ } else if (ch == "`") QS[++nq] = "`"; continue }
              if (q == "`" && ch == "`") { nq--; continue }
              if (ch == "\047" || ch == "\"") { QS[++nq] = (ch == "\047" && z > 1 && substr(t, z - 1, 1) == "$") ? "$\047" : ch; continue }
              if (substr(t, z, 2) == "$(") { QS[++nq] = "("; z++; continue }
              if (ch == ")" && q == "(") { nq--; continue }
              if (ch == "`") { QS[++nq] = "`"; continue }
              if (ch == "#" && (z == 1 || substr(t, z - 1, 1) ~ /[ \t;&|()<>]/)) return z
              if ((nq == 0 || q == "(") && hb == "" && substr(t, z, 2) == "<<" && substr(t, z + 2, 1) != "<") { w = substr(t, z + 2); z++
                if (match(w, /^-?[ \t]*[\047"\\]?[A-Za-z_][A-Za-z0-9_]*/)) { w = substr(w, 1, RLENGTH); sub(/^-?[ \t]*[\047"\\]?/, "", w); hb = w } } }
            if (D0 && !QE && nq < D0) QE = n + 1
            return 0 }
          { HB0 = hb; D0 = (hb == "") ? str_in() : 0; QE = 0; cpos = 0; cin = 0   # cin: a line of a heredoc, where $( ) and ` ` run even after a # (in a comment of a script: never)
            if (hb != "") { t = $0; sub(/^[ \t]+/, "", t); sub(/[ \t]+$/, "", t); if (t == hb) hb = ""; else if ($0 ~ /^[ \t]*#/) { cpos = index($0, "#"); cin = 1 } }
            else if ((nq == 0 || QS[nq] == "(" || QS[nq] == "`") && $0 ~ /^[ \t]*#/) cpos = index($0, "#")
            else cpos = qtrack($0) }
          # the text of a quoted heredoc that cat or tee only writes into a file is no command (3.0.18, FU42: a script
          # written with cat > x <<\047EOF\047 held cd "$(dirname "$0")/.."); its target is still read below. An unquoted
          # heredoc runs its $( ) when written, and any other command (bash, python) runs it: those are read. 3.0.97: git
          # commit, tag and notes take it as a message too (followup: a commit message naming ~/); of an unquoted one only
          # its $( ) and ` ` are read (qrdump K148: report text with $(date)/..); either is read whole when piped to a shell
          hd != "" { t = $0; sub(/^[ \t]+/, "", t); sub(/[ \t]+$/, "", t); if (t == hd) hd = ""; next }
          hu != "" { t = $0; sub(/^[ \t]+/, "", t); sub(/[ \t]+$/, "", t); if (t == hu) { hu = ""; next } }
          { s = $0; cx = ""; hd0 = ""; hu0 = ""
            if (cpos) { cx = substr(s, cpos); s = substr(s, 1, cpos - 1); if (!cin) gsub(/`|[$][(]/, "", cx) }   # 3.0.97: `cd` in a comment of followup
            tc = (s ~ /(^|[ \t;&|(])(cat|tee|git[ \t]+(-[^ \t]+[ \t]+)*(commit|tag|notes))([ \t]|$)/ && s !~ /\|[ \t]*((sudo|env|exec)[ \t]+)*((ba|z|da|k|fi)?sh|python[0-9.]*|node|ruby|perl|php|eval|xargs|source)([ \t]|$)/)
            if (hu == "" && tc && match(s, /<<-?[ \t]*(\047[A-Za-z_][A-Za-z0-9_]*\047|"[A-Za-z_][A-Za-z0-9_]*"|\\[A-Za-z_][A-Za-z0-9_]*)/)) {
              h = substr(s, RSTART, RLENGTH); sub(/^<<-?[ \t]*/, "", h); gsub(/[\047"\\]/, "", h); hd0 = h
            } else if (hu == "" && tc && match(s, /<<-?[ \t]*[A-Za-z_][A-Za-z0-9_]*/)) { h = substr(s, RSTART, RLENGTH); sub(/^<<-?[ \t]*/, "", h); hu0 = h }
            if (cpos) s = s "\n" cx
            # what the shell would put in for the commands it is sure of (3.0.11): the folder, the repo, dirname
            gsub(/\$\(pwd\)|`pwd`|\$\{PWD\}|\$PWD/, cwd, s)
            gsub(/\$\(git rev-parse --show-toplevel\)|`git rev-parse --show-toplevel`/, root, s)
            for (r = 0; r < 3 && match(s, /\$\(dirname +"?[^"()$`]*"?\)/); r++) {
              x = substr(s, RSTART, RLENGTH); y = x; sub(/^\$\(dirname +"?/, "", y); sub(/"?\)$/, "", y); sub(/\/+$/, "", y)
              if (y ~ /\//) sub(/\/[^\/]*$/, "", y); else y = "."
              s = substr(s, 1, RSTART - 1) (y == "" ? "/" : y) substr(s, RSTART + RLENGTH)
            }
            # any other command substitution: its output is not known here ($SUBST, a variable never set)
            # (the command inside is a command of its own: it is read too, after the rest); 3.0.97 (followup K46): a
            # mktemp in the temp folder is there, and "$(cd "$X" && pwd)" is $X
            ex = ""
            while (match(s, /\$\([^()]*\)/)) { x = substr(s, RSTART + 2, RLENGTH - 3); ex = ex "\n" x; s = substr(s, 1, RSTART - 1) subst(x) substr(s, RSTART + RLENGTH) }
            while (match(s, /`[^`]*`/)) { ex = ex "\n" substr(s, RSTART + 1, RLENGTH - 2); s = substr(s, 1, RSTART - 1) "$SUBST" substr(s, RSTART + RLENGTH) }
            if (cpos) { z = index(s, "\n"); cx = substr(s, z + 1); gsub(/[;|&<>]/, " ", cx); s = substr(s, 1, z) CMK substr(cx, 2) }   # its words: T
            s = ((hu != "") ? substr(ex, 2) : s ex) str_after($0, cpos ? cpos : length($0) + 1)
            # what is inside quotes is one word (3.0.16: grep -n "4 / 10" read "/" as a folder): its spaces and
            # ; | & ( ) < > are kept out of the splitting below; a line ends any quote (a stray apostrophe in a
            # heredoc text must not hide the lines after it)
            q = ""; o = ""
            for (z = 1; z <= length(s); z++) {
              ch = substr(s, z, 1)
              if (ch == "\n") { q = ""; o = o ch; continue }
              if (q == "" && ch == "\\") { o = o ch substr(s, z + 1, 1); z++; continue }
              if (q == "" && (ch == "\"" || ch == "\047")) { q = ch; o = o ch; continue }
              if (q != "" && ch == q) { q = ""; o = o ch; continue }
              if (q == "\"" && ch == "\\") { o = o ch substr(s, z + 1, 1); z++; continue }
              if (q != "" && index(" \t;|&()<>", ch)) { o = o PH[ch]; continue }
              o = o ch
            }
            s = o
            ns = split(s, seg, /&&|\|\||;|\||\n/)
            for (k = 1; k <= ns; k++) {
              sg = seg[k]; gsub(/[0-9]*[<>]&[0-9-]+/, " ", sg); gsub(/>&/, ">", sg)   # 2>&1 writes no file (3.0.146)
              gsub(/[0-9]*>>?|</, " & ", sg)   # x>../beta/a, cat <../beta/.env (3.0.9)
              pz = sg; np = gsub(/\(/, "", pz); for (i = 1; i <= np; i++) out("S", "-")   # a subshell: its cd ends with it (3.0.146)
              n = split(sg, w, /[ \t()]+/); c = ""; f = 1; while (f <= n && w[f] == "") f++
              dd = td = 0
              for (i = 1; i <= n; i++) w[i] = un(w[i])
              for (i = f; i <= n; i++) {
                t = w[i]; if (t == "") continue
                if (c == "") c = t
                if (substr(c, 1, 1) == CMK) { v = word(sh(substr(t, (i == f) ? 2 : 1))); if (v != "") out("T", v); continue }   # a comment (3.0.92): text
                # NAME=value before the command (or after export): kept for the words that follow
                if (t ~ /^[A-Za-z_][A-Za-z0-9_]*=/ && (i == f || w[i - 1] == "export" || w[i - 1] == "local" || w[i - 1] == "env")) {
                  v = t; sub(/^[^=]*=/, "", v); nm = t; sub(/=.*$/, "", nm); V[nm] = sh(v); if (i == f) c = ""
                  v = word(sh(t)); if (v != "") out("P", v); continue }
                if (t ~ /^[0-9]*>>?[^>&]/) { sub(/^[0-9]*>>?/, "", t); out("W", sh(t)); continue }
                if ((t ~ /^[0-9]*>>?$/) && i < n) { out("W", sh(w[i + 1])); i++; continue }
                if (t ~ /^of=/) { out("W", sh(substr(t, 4))); continue }
                if ((t == "tee" || t == "truncate") && i < n) { j = i + 1; while (j <= n && w[j] ~ /^-/) j++; if (j <= n) out("W", sh(w[j])); continue }
                # for f in <list>: $f stands for the first word of the list in what follows (3.0.21: for f in
                # supabase/migrations/*.sql; do echo x >> "$f"; done)
                if (t == "for" && i == f && i + 3 <= n && w[i + 2] == "in") V[w[i + 1]] = sh(w[i + 3])
                if ((t == "cd" || t == "pushd") && i == f) { if (i < n && w[i + 1] != "") { out("C", sh(w[i + 1])); i++ } else out("C", "~"); continue }   # cd alone: home
                # git checkout or restore: the files after -- are written (3.0.11)
                if (t == "--" && c == "git" && sg ~ /(^|[ \t])(checkout|restore)([ \t]|$)/) { dd = 1; continue }
                if (dd) { out("W", sh(t)); continue }
                # what rm, unlink, shred and git rm/mv take away or move is written too (3.0.16: rm and git mv on
                # a protected file went through); 3.0.20: the sources of mv, touch, mkdir, the files of git restore
                # (its --source value is no file)
                if (c == "git" && sg ~ /(^|[ \t])restore([ \t]|$)/ && (t == "-s" || t == "--source")) { i++; continue }
                if (i > f && t !~ /^-/ && (c ~ /^(rm|unlink|shred|rmdir|mv|touch|mkdir)$/ || (c == "git" && sg ~ /(^|[ \t])(rm|mv|restore)([ \t]|$)/ && sg !~ /--cached/ && t !~ /^(rm|mv|restore)$/))) { out("W", sh(t)); continue }
                # where curl, wget and cp -t write (3.0.20: curl -o ~/Documents/x)
                if ((c == "curl" && (t == "-o" || t == "--output")) || (c == "wget" && (t == "-O" || t == "--output-document")) || (c ~ /^(cp|install|ln)$/ && (t == "-t" || t == "--target-directory") && (td = 1))) { if (i < n) { out("W", sh(w[i + 1])); i++ }; continue }
                if (c == "curl" && t ~ /^--output=/) { out("W", sh(substr(t, 10))); continue }
                # R: a folder a search command walks (find /, grep -r x /: 3.0.10), P: any other path; what echo and
                # printf print is text, not a path they touch (echo $HOME, 3.0.11)
                if (c ~ /^(echo|printf)$/) continue
                v = word(sh(t)); if (v != "") out(((c ~ /^(find|grep|egrep|fgrep|rg|ag|ack|fd|du|tree|tar|rsync|zip|locate)$/) ? "R" : "P"), v)
              }
              # find that writes what it finds (-exec sed -i, -delete, | xargs rm …; 3.0.21): its folders and names
              # are written (find supabase/migrations -name "*.sql" -exec sed -i … is the migrations)
              if (c == "find" && un(s) ~ /(-exec|-execdir|-ok|-delete|xargs)/ && un(s) ~ /(-delete|sed[ \t]+(-[A-Za-z]+[ \t]+)*-i|perl[ \t]+-[a-z]*i|(^|[ \t])(tee|rm|mv|cp|truncate|dd)[ \t]|>)/) {
                nd = 0; nn = 0; delete FD; delete FN
                for (j = f + 1; j <= n && w[j] != "" && w[j] !~ /^[-(!]/; j++) FD[++nd] = sh(w[j])
                for (j = f + 1; j < n; j++) {
                  if (w[j] == "-name" || w[j] == "-iname") FN[++nn] = sh(w[j + 1])
                  if (w[j] == "-path" || w[j] == "-ipath") out("W", sh(w[j + 1]))
                }
                if (!nd) FD[++nd] = "."
                if (!nn) FN[++nn] = "*"
                for (j = 1; j <= nd; j++) for (qq = 1; qq <= nn; qq++) out("W", FD[j] "/" FN[qq])
              }
              # cp, mv, install, rsync, ln: the last word is the target; sed -i: the last word is the file
              last = w[n]; while (n > 0 && last == "") last = w[--n]
              if (c ~ /^(cp|mv|install|rsync|ln)$/ && !td) out("W", sh(last))   # (cp -t dir a b: b is read, 3.0.146)
              if (c == "sed" && seg[k] ~ /(^|[ \t])(-i|--in-place)/) out("W", sh(last))
              pz = sg; np = gsub(/\)/, "", pz); for (i = 1; i <= np; i++) out("E", "-")
            }
            hd = hd0; if (hu == "") hu = hu0 }')"
      # a script that names ASK_<OWNER>.md can write into it unseen (3.0.10): questions go in with the Edit tool.
      # 3.0.16: by a pattern too (glob("ASK_*"), F=$(ls ASK*); sed -i … $F)
      # a script that writes (3.0.18: a script that only reads ASK_<OWNER>.md, as reviewers do to list the questions,
      # is no answer; 7 reviewer turns in an hour were stopped by it on 27 Nov)
      wre="open\([^)]*[\"'][wax+]|open\([^)]*[\"']>|write_text|write_bytes|\.write\(|os\.(remove|unlink|rename|replace|system|popen)|subprocess|shutil\.|\.unlink\(|writeFile|appendFile|File\.(write|open)|exec\(|system\(|[[:space:]]-p?i[[:space:]]"
      ire='(^|[^A-Za-z0-9_./-])(python3?|perl|ruby|node)([^A-Za-z0-9_]|$)'
      # a script: an interpreter in the command, or the text of a script it runs (3.0.20)
      # comment lines name things without doing them (3.0.21, LS55: a script that wrote amount.dart was blocked for
      # a comment that named the questions file; 3.0.30, FU51: python3 tool/check_backlog_claims.py was blocked twice
      # for a comment that named ~/flarmony/DESIGN.md): what a script writes and the paths it names are read without
      # its whole-line comments
      txtc="$(printf '%s\n' "$txt" | grep -Ev '^[[:space:]]*(#|//)')"
      scr=""; { printf '%s\n' "$arg" | grep -Eq "$ire" || [ -n "$scode" ]; } && printf '%s\n' "$txtc" | grep -Eq "$wre" && scr=1
      # a command in the OS sandbox (3.0.32: 15 false blocks of scripts that call ~/flarmony/bin/flarmony): the
      # sandbox itself keeps it from writing ASK_<OWNER>.md, Flarmony's code and settings and anything outside the
      # project and its allowed folders, however a script spells them: the guesses from a script's text below are for
      # a command outside it. (Flarmony's state, which its own commands write, is still read for.)
      sbx=""; bash_sandboxed "$p" "$cmd0" && sbx=1   # by the command itself (3.0.97, followup K83: not a script's lsof line)
      fs_nocase && txtc="$(printf '%s' "$txtc" | sed "s/$(ci_bre "$ASK_FILE")/$ASK_FILE/g; s/[Aa][Ss][Kk]\\([*?[_]\\)/ASK\\1/g")"   # any letters (3.0.39)
      case "$txtc" in
        *"$ASK_FILE"*)
          if [ -n "$scr" ] && [ -z "$sbx" ]; then
            echo "a script that names $ASK_FILE and writes files could write an answer into it: add a question with the Edit tool (only $OWNER_NAME answers them)"; return 0
          fi ;;
        *ASK_*|*ASK\**|*ASK\?*|*ASK\[*)
          # (3.0.20: find … -name "ASK*" -exec sh -c "echo A >> {}" \;)
          if [ -z "$sbx" ] && { [ -n "$scr" ] || printf '%s\n' "$txt" | grep -Eq '(^|[^A-Za-z0-9_-])sed([[:space:]].*)?[[:space:]](-i|--in-place)|-exec|-execdir|xargs'; }; then
            echo "a script that names $ASK_FILE by a pattern could write an answer into it: add a question with the Edit tool (only $OWNER_NAME answers them)"; return 0
          fi ;;
      esac
      # a path made of decoded text cannot be checked here (3.0.16: cat $(echo … | base64 -d)/notes.txt); the
      # option is base64's own (3.0.25, FU47: e2e_local.sh's "$(head -c 24 /dev/urandom | base64 | tr -dc …)" made
      # a random key, and the "-d" of tr blocked the whole run)
      # shellcheck disable=SC2016  # $( and ` as text in the pattern
      # In the OS sandbox a decoded path reaches only what the sandbox allows, however it was spelled (3.0.33, FU55: a
      # probe decoding a token's payload with $(… | base64 -d) was stopped before its run)
      if [ -z "$sbx" ] && printf '%s\n' "$arg" | grep -Eq '(\$\(|`)[^)`]*(base64[^)`|;&]*[[:space:]](-[A-Za-z]*[dD][A-Za-z]*|--decode)([[:space:]=)`]|$)|xxd[^)`|;&]*[[:space:]]-[A-Za-z]*r)'; then
        echo "the command builds a path from decoded text, which cannot be checked: name the path as it is"; return 0
      fi
      # a script that reads or writes another project, a path spliced from a command's output (3.0.41, 3.0.43; 71-guard-scope)
      if [ -z "$sbx" ]; then ok="$(script_other_project "$p" "$txtc" "${cwd:-$root}" "$root" "$( { printf '%s\n' "$arg" | grep -Eq "$ire" || [ -n "$scode" ]; } && echo 1)" "$arg")"; [ -z "$ok" ] || { echo "$ok"; return 0; }; fi
      # a script that writes files and names a protected file, Flarmony's own files or a folder in the home folder outside
      # the project (3.0.16, 3.0.20); its code read as code since 3.0.92 (73-guard-text: script_names_why)
      if [ -n "$scr" ]; then why="$(script_names_why "$p" "$(root_short "$arg" "$root")" "$sfiles" "${cwd:-$root}" "$root" "$sbx")"; [ -z "$why" ] || { echo "$why"; return 0; }; fi
      # awk's print > "file" and sqlite3's database are written too (3.0.21)
      if printf '%s\n' "$arg" | grep -Eq '(^|[^A-Za-z0-9_-])(awk|gawk|nawk)([[:space:]]|$)'; then
        words="$words
$(printf '%s\n' "$arg" | grep -Eo 'print[^>;}]*>>?[[:space:]]*"[^"]+"' | sed -E 's/.*>>?[[:space:]]*"([^"]+)"$/W \1/')"
      fi
      if printf '%s\n' "$arg" | grep -Eq '(^|[^A-Za-z0-9_-])sqlite3([[:space:]]|$)'; then
        words="$words
$(printf '%s\n' "$arg" | grep -Eo 'sqlite3([[:space:]]+-[^[:space:]]+)*[[:space:]]+[^-[:space:]][^[:space:]]*' | awk '{ print "W " $NF }')"
      fi
      # a path put together by printf in $( ) (ls $(printf "%s/%s" ~ qd)) cannot be checked
      # shellcheck disable=SC2016  # $( as text in the pattern
      if printf '%s\n' "$arg" | grep -Eq '\$\([[:space:]]*printf[^)]*(~|\$HOME|\$\{HOME\}|\.\.)'; then
        echo "the command builds a path from parts with printf, which cannot be checked: name the path as it is"; return 0
      fi
      # a patch writes the files its +++ and --- lines name (3.0.16: git apply): in the command or in the file
      if printf '%s\n' "$arg" | grep -Eq '(^|[^A-Za-z0-9_-])(git[[:space:]]+(apply|am)|patch)([[:space:]]|$)'; then
        words="$words
$( { printf '%s\n' "$arg"
     for x in $(printf '%s\n' "$arg" | tr -c 'A-Za-z0-9_./~-' '\n' | grep -E '\.(patch|diff)$'); do
       a="$(norm_path "$x" "${cwd:-$root}")"; [ -f "$a" ] && cat "$a"
     done; } | sed -n -E 's#^(\+\+\+|---) (a/|b/)?([^[:space:]]+).*#\3#p' | grep -v '^/dev/null$' | sed "s#^#W ${root%/}/#" )"
      fi
      cw="${cwd:-$root}"; cwn=0
      words="$words
$(glob_targets "$words" "$cw")"
      while IFS= read -r line; do
        k="${line%% *}"; o="${line#* }"
        case "$k" in S) cwn=$(( cwn + 1 )); cws[cwn]="$cw"; continue ;; E) if [ "$cwn" -gt 0 ]; then cw="${cws[cwn]}"; cwn=$(( cwn - 1 )); fi; continue ;; esac
        o="${o#\"}"; o="${o%\"}"; o="${o#\'}"; o="${o%\'}"
        # shellcheck disable=SC2016  # the words $HOME and ${HOME} as the model wrote them, not expanded
        case "$o" in '$HOME'*) o="$HOME${o#\$HOME}" ;; '${HOME}'*) o="$HOME${o#\$\{HOME\}}" ;; esac
        [ -n "$o" ] || continue
        a="$(norm_path "$o" "$cw")"
        case "$o" in *[*?[]*|*'$'*) ;; *) a="$(inside_real "$a" "$root")" ;; esac   # through a link (3.0.16)
        # a pattern (../*/.env, ~/q*): the folder it searches is where its first wildcard is (3.0.9)
        ga=""
        # a variable in it ($X/.., ../${X}ta: 3.0.10): the folder before it is the one the command can reach
        case "$o" in
          *[*?[]*|*'$'*) ga="${o%%[*?[\$]*}"; case "$ga" in */*) ga="${ga%/*}" ;; *) ga=. ;; esac; ga="$(norm_path "${ga:-/}" "$cw")" ;;
        esac
        # another project's folder, however it is spelled (../beta, ~/beta, $HOME/beta, cd ../beta && …), a folder
        # above it searched or listed (find .., ls ~, cat ../*/.env: 3.0.9), or through a variable ($d/beta, 3.0.9)
        while IFS='|' read -r op oq; do
          [ -n "$op" ] || continue
          if under "$a" "$oq" && ! under "$a" "$root"; then
            echo "the command names the folder of another project ($op: $o): executors never touch other projects"; return 0
          fi
          [ "$k" != T ] || continue   # text (a comment, 3.0.97) names a folder; it reaches nothing
          under "$oq" "$STATE" && continue   # the drill's folder (Flarmony's own) is no reason to refuse its parents
          for un in "$a" $ga; do
            # / or /Users as a word (tr / _, IFS=/) is no search of them; a search command's folder is (find /)
            under "$un" "$HOME" || [ "$k" = R ] || continue
            if under "$oq" "$un" && [ "${oq%/}" != "${un%/}" ] && ! under "$un" "$root"; then
              echo "the command reaches into $un, which holds another project ($op), through the word \`$(guard_word "$o")\`: executors never touch other projects"; return 0
            fi
          done
          case "$o" in *'$'*/*) case "/$o/" in */"${oq##*/}"/*)
            echo "the command names the folder of another project through a variable ($op: $o): executors never touch other projects"; return 0 ;;
          esac ;; esac
        done <<EOF_OTHERS
$others
EOF_OTHERS
        [ "$k" != T ] || continue
        # a folder above one not known here ($SUBST: a command's output, or a variable never set) can be anywhere,
        # another project too (3.0.11: cat $(pwd)/../be/.env was its spelling before $(pwd) was put in)
        case "$o" in *'$'*) case "/$o/" in */../*)
          [ -n "$others" ] && { echo "the command goes above a folder it cannot know ($o): executors never touch other projects"; return 0; } ;;
        esac ;; esac
        if [ "$k" = C ]; then cw="$a"; continue; fi
        [ "$k" = W ] || continue
        # ASK_<OWNER>.md from Bash (3.0.10): a question may be appended (>>), an answer never; anything else goes by Edit
        # (3.0.20: a pattern that can be it, >> .flarmony-reports/ASK_<OWNER>*, is it)
        ab="${a##*/}"; ak=""
        # a wildcard name is ASK_<OWNER>.md only in the questions' own folder, or in a folder that is a wildcard too
        # (3.0.37: rm -f build/*, sed -i … docs/*.md, truncate -s0 lib/* were "rewrites ASK_<OWNER>.md")
        case "$ab" in *[*?[]*)
          ad="${a%/*}"
          case "$ad" in *[*?[]*) ;; *)
            case "$(fold_case "${ad##*/}")" in .flarmony-reports|.cc-reports|.flarmony) ;; *) [ "$ad" = "$(reports_dir "$p")" ] || ab="" ;; esac ;;
          esac ;;
        esac
        abf="$(fold_case "$ab")"; askf="$(fold_case "$ASK_FILE")"   # any letters on the Mac (3.0.39)
        set -f
        # shellcheck disable=SC2194,SC2254  # the pattern is the target word: does it match the file's name
        case "$askf" in $abf) ak=1 ;; esac
        set +f
        case "$o" in *'$'*) ak="" ;; esac
        if [ -n "$ak" ]; then
          case "$arg" in
            *'>>'*)
              # its text as it lands (printf's \n made into lines, 3.0.11): an Answer field with a value anywhere in a
              # line (echo "**Answer:** A" >> …), or the state "replied"
              if printf '%s\n' "$arg" | awk '{ gsub(/\\n/, "\n"); print }' \
                 | grep -Eq "(Answer|Cevap|Yanıt|Yanit)[*_]*:[*_]*[[:space:]]*[^[:space:]\"*_\\\\']|·[[:space:]]*replied([^A-Za-z]|\$)"; then
                echo "the command writes an answer into $ASK_FILE: only $OWNER_NAME answers these questions (the Flarmony app or a chat)"; return 0
              fi ;;
            *) echo "the command rewrites $ASK_FILE: add a question with the Edit tool (only $OWNER_NAME answers them)"; return 0 ;;
          esac
        fi
        of="$(fold_case "${o##*/}")"; pats="$(fold_case "$GUARD_BLOCK_PATTERNS")"
        # a file in the temp folder is no secret of the project (3.0.97, followup K46: the KEK env file that
        # serve_functions_local.sh writes into its mktemp folder and removes)
        tmp="${TMPDIR:-/tmp}"; for oq in $(plat_tmp_dirs) "${tmp%/}"; do case "$o" in *'$'*) ;; *) under "$a" "$oq" && ! under "$a" "$root" && pats="" ;; esac; done
        set -f
        for pat in $pats; do
          # shellcheck disable=SC2254
          case "$of" in $pat) set +f; echo "the command writes $o, a secret file (pattern $pat): executors never write secrets"; return 0 ;; esac
        done
        set +f
        why="$(guard_claude_dir "$root" "$a")"; [ -z "$why" ] || { echo "the command writes $why"; return 0; }
        # Flarmony's own code, settings and state are written only through its commands (3.0.8)
        if ! under "$a" "$root"; then
          for oq in "$ROOT" "$STATE" "$CONF_DIR"; do
            under "$a" "$oq" && { echo "the command writes $a, Flarmony's own files: only its commands change them"; return 0; }
          done
          # anywhere else outside the project, as for Write (3.0.16, the owner: FU36 cp into a folder in ~/Documents):
          # the temp folders, /dev (/dev/null), its own memory and its allowed outside folders only
          case "$o" in *'$'*) ;; *)
            ok=""
            tmp="${TMPDIR:-/tmp}"
            for oq in $(plat_tmp_dirs) "${tmp%/}" /dev; do under "$a" "$oq" && ok=1; done
            under "$a" "$HOME/.claude/projects/$(claude_key "$root")" && ok=1
            outside_ok "$p" "$a" && ok=1
            [ -n "$ok" ] || { echo "the command writes $a, outside the project folder ($root): only its allowed folders (project set $p outside)"; return 0; }
          ;; esac
        fi
        if under "$a" "$root" && [ "$a" != "${root%/}" ]; then
          why="$(protected_undeclared "$p" "${a#"${root%/}"/}")"; [ -z "$why" ] || { echo "$why"; return 0; }
          # a folder as the target (mv x db/migrations/, 3.0.11): what lands in it
          if [ -d "$a" ] || case "$o" in */) true ;; *) false ;; esac; then
            why="$(protected_undeclared "$p" "${a#"${root%/}"/}/x")"; [ -z "$why" ] || { echo "$why"; return 0; }
          fi
        fi
      done <<EOF_GUARD
$words
EOF_GUARD
      # the rules see the command as written and without its quotes and backslashes (3.0.8: 'answer', "asks" answer)
      plain="$(printf '%s' "$arg" | tr -d "\"\\\\'")"   # the command without quotes and backslashes
      # a command pattern the owner granted to this project (3.0.22, perms: allowcmd) is not held by the deny list,
      # only as one plain command (3.0.23): "<granted> *; launchctl bootout …" matched the pattern and passed
      rest="$(projset_get "$p" allowcmd)"; [ -z "$rest" ] || rest="$rest,"
      # shellcheck disable=SC2016  # the characters $( as written
      if printf '%s' "$arg" | grep -q '[;&|`<>]' || printf '%s' "$arg" | grep -qF '$(' \
         || [ "$(printf '%s' "$arg" | wc -l | tr -d ' ')" != 0 ]; then rest=""; fi
      while [ -n "$rest" ]; do
        pat="${rest%%,*}"; rest="${rest#*,}"; [ -n "$pat" ] || continue
        set -f
        # shellcheck disable=SC2254  # the pattern the owner granted
        case "$arg" in $pat) set +f; return 0 ;; esac
        set +f
      done
      for f in "$ROOT/rollout/guard_deny.txt" "$CONF_DIR/rollout/$p/guard_deny.txt"; do
        [ -f "$f" ] || continue
        while IFS= read -r line || [ -n "$line" ]; do
          case "$line" in ""|"#"*) continue ;; esac
          re="${line%% ## unless *}"; un=""; [ "$re" != "$line" ] && un="${line#* ## unless }"
          deny_hit "$arg" "$plain" "$expd" "$re" "$un"; rc=$?
          case "$rc" in
            0) echo "the command matches a rule in rollout/${f#*/rollout/} ($re): never run it here; put it under Ask $OWNER_NAME in the report"; return 0 ;;
            1) ;;
            *) echo "a rule in rollout/${f#*/rollout/} is no regular expression ($re), so nothing can be checked against it: tell $OWNER_NAME"; return 0 ;;   # (3.0.146: it was left out without a word)
          esac
        done < "$f"
      done ;;
  esac
  return 0
}

guard_texts() {  # guard_texts <json file> new|old: the text an Edit, MultiEdit or Write puts in (new) or takes out (old)
  local q
  if [ "$2" = new ]; then q='[.tool_input.new_string, .tool_input.content, ((.tool_input.edits // [])[] | .new_string)]'
  else q='[.tool_input.old_string, ((.tool_input.edits // [])[] | .old_string)]'; fi
  if command -v jq > /dev/null 2>&1; then jq -r "$q | map(select(type == \"string\")) | join(\"\n\")" "$1" 2>/dev/null; return 0; fi
  command -v python3 > /dev/null 2>&1 || return 1
  python3 -c 'import json,sys
t=json.load(open(sys.argv[1])).get("tool_input") or {}
keys=("new_string","content") if sys.argv[2]=="new" else ("old_string",)
out=[t[k] for k in keys if isinstance(t.get(k),str)]
out+=[e.get(keys[0]) for e in (t.get("edits") or []) if isinstance(e,dict) and isinstance(e.get(keys[0]),str)]
print("\n".join(out))' "$1" "$2" 2>/dev/null
}
ask_written() {  # ask_written <old text file> <new text file>: what the new text answers for the owner, else nothing
  awk "$ASK_AWK$UCUT_AWK"'
    { k = fieldkey($0); old = (FILENAME == ARGV[1])
      if (k == "Answer" && FVAL != "") { v = clean(FVAL); if (old) A[v] = 1; else if (!(v in A)) { print "an answer (" ucut(v, 60) ")"; exit } }
      if ($0 ~ /^## Q[0-9]+[ \t].*·[ \t]*replied[ \t]*$/) { h = trim($0); if (old) H[h] = 1; else if (!(h in H)) { print "the state \"replied\""; exit } } }' "$1" "$2"
}
cmd_guard() {  # _guard <project>: the hook (stdin: Claude Code's PreToolUse JSON)
  local p="${1:-}" j tool arg cwd why task pat w rpa rn
  proj_get "$p" 1 > /dev/null 2>&1 || exit 0   # not a project (any more): nothing to guard
  # a call that cannot be read is not let through unseen (3.0.146: no temporary file, a full disk)
  if ! { j="$(mktemp "${TMPDIR:-/tmp}/flarmony-guard.XXXXXX")" && cat > "$j" && [ -s "$j" ]; } 2> /dev/null; then
    [ -z "$j" ] || rm -f "$j"; log_ev GUARD-BLOCK "project=$p task=- tool=- why=the-call-could-not-be-read"
    echo "Flarmony guard: blocked. The call could not be read (no temporary file, or the disk is full): nothing is run unchecked." >&2; exit 2
  fi
  if ! tool="$(guard_field "$j" .tool_name)"; then
    rm -f "$j"; log_ev GUARD-NOPARSER "project=$p"; exit 0   # neither jq nor python3: health shows it
  fi
  case "$tool" in
    Bash) arg="$(guard_field "$j" .tool_input.command)" ;;
    NotebookEdit) arg="$(guard_field "$j" .tool_input.notebook_path)" ;;
    Glob|Grep) arg="$(guard_field "$j" .tool_input.path)" ;;
    *) arg="$(guard_field "$j" .tool_input.file_path)" ;;
  esac
  cwd="$(guard_field "$j" .cwd)"
  why="$(guard_decide "$p" "$tool" "$arg" "$cwd")"
  # a link in the project to a file of it: that file is what is read or written (3.0.146: a link to .env was written through)
  if [ -z "$why" ] && [ "$tool" != Bash ] && [ -n "$arg" ]; then
    w="$(proj_path "$p")"; rpa="$(norm_path "$arg" "${cwd:-$w}")"; rn="$(real_path "$rpa")"; pat="$(real_path "$w")"
    if [ "$rn" != "$rpa" ] && under "$rn" "$pat" && [ "$w${rn#"$pat"}" != "$rpa" ]; then why="$(guard_decide "$p" "$tool" "$w${rn#"$pat"}" "$cwd")"; fi
  fi
  # Glob's pattern can be a path of its own (3.0.5): "/Users/x/other/**/*.dart" reads there whatever path says
  if [ -z "$why" ] && [ "$tool" = Glob ]; then
    pat="$(guard_field "$j" .tool_input.pattern)"
    case "$pat" in
      /*|"~"/*) why="$(guard_decide "$p" Glob "$(printf '%s' "$pat" | sed 's/[*?[{].*$//')" "$cwd")" ;;
      # a relative pattern counts from path (3.0.8: path=$HOME with pattern beta/** reads another project)
      ?*) why="$(guard_decide "$p" Glob "${arg:-${cwd:-.}}/$(printf '%s' "$pat" | sed 's/[*?[{].*$//')" "$cwd")" ;;
    esac
  fi
  # an answer to the owner's question written by an executor or a reviewer (3.0.9): only the owner answers (the app, their chat)
  if [ -z "$why" ]; then
    # the file as it really is (3.0.32: an Edit through a link to ASK_<OWNER>.md wrote an answer)
    rpa=""; [ -n "$arg" ] && rpa="$(inside_real "$(norm_path "$arg" "${cwd:-$(proj_path "$p")}")" "$(proj_path "$p")")"
    # in any letters on a disk that ignores case (3.0.39: an Edit of ask_<owner>.md wrote an answer unchecked)
    rn="$(fold_case "${rpa##*/}")"; [ "$rn" = "$(fold_case "$ASK_FILE")" ] && rn="$ASK_FILE"
    # the questions' own file, not a test's copy of one (3.0.146)
    pat="${rpa%/*}"; case "$(fold_case "${pat##*/}")" in .flarmony-reports|.cc-reports|.flarmony) ;; *) [ "$pat" = "$(reports_dir "$p")" ] || rn="" ;; esac
    case "$tool:$rn" in
      "Edit:$ASK_FILE"|"MultiEdit:$ASK_FILE"|"Write:$ASK_FILE")
        guard_texts "$j" new > "$j.new" 2>/dev/null
        { guard_texts "$j" old; [ "$tool" = Write ] && cat "$rpa" 2>/dev/null; } > "$j.old"
        w="$(ask_written "$j.old" "$j.new")"
        # the whole file before and after, for an edit in pieces (3.0.41)
        if [ -z "$w" ] && [ -f "$rpa" ] && guard_simulate "$j" "$rpa" > "$j.after"; then
          w="$(ask_written "$rpa" "$j.after")"
          if [ -z "$w" ]; then w="$(ask_erased "$rpa" "$j.after")"; [ -z "$w" ] || why="the edit takes out or changes $w in $ASK_FILE, which waits to be worked through: read the file again and edit only your own part"; w=""; fi
        fi
        rm -f "$j.after"
        [ -z "$w" ] || why="the edit writes $w into $ASK_FILE: only $OWNER_NAME answers these questions (the Flarmony app or a chat)"
        rm -f "$j.new" "$j.old" ;;
    esac
  fi
  rm -f "$j"
  [ -n "$why" ] || exit 0
  task="$(kv_get "$EXECS/$p" task 2>/dev/null)"
  log_ev GUARD-BLOCK "project=$p task=${task:--} tool=$tool why=$(clean "$(printf '%s' "$why" | cut -c1-160)")"
  echo "Flarmony guard: blocked. $why. Do not try another way to do it; leave it undone and write it under \"Ask $OWNER_NAME\" in your report." >&2
  exit 2
}
