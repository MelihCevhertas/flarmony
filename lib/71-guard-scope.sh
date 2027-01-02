# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). guard-scope: what belongs to the other projects.
# (3.0.32: out of 72-guard.sh, which had passed the 700 lines a file may have.) The guard (72-guard.sh) asks these:
# other_dirs (their folders), guard_resources (their containers, devices, ports, processes), expand_assigns (the
# command with the variables it sets put in, so a name split over a variable is still read), hard_linked (a second
# name outside the project), push_secrets (a push of commits that hold a key) and script_self ($0 in a script it runs).

ci_bre() {  # ci_bre <name>: a basic regex for that name in any letters (the questions file, 3.0.68; A-Z a-z 0-9 . _ -)
  printf '%s\n' "$1" | awk '{ o = ""; for (i = 1; i <= length($0); i++) { c = substr($0, i, 1); u = toupper(c); l = tolower(c)
    if (u != l) o = o "[" u l "]"; else if (c == ".") o = o "\\."; else o = o c }; printf "%s", o }'
}

ere_lit() { printf '%s' "$1" | sed 's/[[(){}.*+?^$|\\]/\\&/g'; }   # ere_lit <name>: an extended regex for just that name (3.0.146)
other_dirs() {  # other_dirs <project>: "name|folder" for every other project's folder and its allowed outside folders
  local o op d rest tools
  for o in $(proj_names); do
    [ "$o" = "$1" ] && continue
    op="$(proj_path "$o")"
    under "$op" "$(proj_path "$1")" && continue   # a project inside this one's folder: its own paths are this one's
    printf '%s|%s\n' "$o" "$op"
    d="$(cd "$op" 2> /dev/null && pwd -P)"; [ -z "$d" ] || [ "$d" = "$op" ] || printf '%s|%s\n' "$o" "$d"   # as it is on disk, when it was added by a link (3.0.146)
    # its allowed outside folders, but not the tool folders a permission opened (3.0.28: a project's write to the
    # shared Flutter SDK cache made it unreadable to every other project's sandbox): those are shared, not its data
    tools=",$(perm_entries "$o" 2>/dev/null | awk -F'|' '($4 == "granted" || $4 == "done") && $5 == "write" { printf "%s,", $6 }')"
    rest="$(projset_get "$o" outside)"; [ -z "$rest" ] || rest="$rest:"
    while [ -n "$rest" ]; do
      d="${rest%%:*}"; rest="${rest#*:}"; [ -n "$d" ] || continue
      case "$tools" in *",$d,"*) continue ;; esac
      printf '%s|%s\n' "$o" "$(outside_abs "$d")"
    done
  done
}
bash_sandboxed() {  # bash_sandboxed <project> <command>: the command runs in the OS sandbox: the project's sandbox is on
  # and it is none of the commands the owner let run outside it (nosandbox: the words before the pattern's first *)
  sandbox_on "$1" || return 1
  local rest d c
  c=" $(printf '%s' "$2" | tr -s ' \t\n' '   ') "
  rest="$(projset_get "$1" nosandbox)"; [ -z "$rest" ] || rest="$rest,"
  while [ -n "$rest" ]; do
    d="${rest%%,*}"; rest="${rest#*,}"; d="${d%%\**}"; d="$(printf '%s' "$d" | tr -s ' ' ' ' | sed 's/ *$//')"
    [ -n "$d" ] || continue
    case "$c" in *" $d "*|*" $d"*) return 1 ;; esac
  done
  return 0
}
port_in() {  # port_in <port> <ports or ranges, by ",">: it is one of them
  local f lo hi
  for f in $(printf '%s' "$2" | tr ',' ' '); do
    case "$f" in *-*) lo="${f%-*}"; hi="${f#*-}" ;; *) lo="$f"; hi="$f" ;; esac
    is_num "$lo" && is_num "$hi" && [ "$1" -ge "$lo" ] && [ "$1" -le "$hi" ] && return 0
  done
  return 1
}
guard_resources() {  # guard_resources <project> <command text>: why it is blocked, when it names another project's
  # container, emulator, simulator, port or process (3.0.20: docker stop qrdump_k10, adb -s qrdump-k10, kill :55310)
  local o n f lo hi x t
  # 3.0.21: quotes and backslashes taken out first ("qrdump"_k10, qrd''ump_k10 are qrdump_k10)
  # (looking killall up is no killall: 3.0.146)
  t="$(printf '%s\n' "$2" | tr -d "\"'\\\\" | sed -E 's/(^|[^A-Za-z0-9_-])(command[[:space:]]+-[vV]|which|type|hash)[[:space:]]+killall/\1/g')"
  # everything at once, whoever it belongs to: every container, every process, the default emulator
  if printf '%s\n' "$t" | grep -Eq '(^|[^A-Za-z0-9_-])docker[[:space:]]+(container[[:space:]]+)?(stop|kill|rm|restart|pause)[[:space:]].*\$\(docker[[:space:]]+(container[[:space:]]+)?(ps|ls)' \
     || printf '%s\n' "$t" | grep -Eq '(^|[^A-Za-z0-9_-])docker[[:space:]]+((system|container|volume|network|image)[[:space:]]+prune|compose[[:space:]]+.*down.*--remove-orphans)' \
     || printf '%s\n' "$t" | grep -Eq '(^|[^A-Za-z0-9_-])(killall)([[:space:]]|$)|(^|[^A-Za-z0-9_-])kill[[:space:]]+(-[A-Za-z0-9]+[[:space:]]+)*-1([[:space:]]|$)' \
     || printf '%s\n' "$t" | grep -Eq '(^|[^A-Za-z0-9_-])adb[[:space:]]+emu[[:space:]]+kill' \
     || printf '%s\n' "$t" | grep -Eq '(^|[^A-Za-z0-9_-])xargs([[:space:]]+-[InPLsdEJRS][[:space:]]+[^[:space:]]+|[[:space:]]+-[^[:space:]]+)*[[:space:]]+docker[[:space:]]+(container[[:space:]]+)?(stop|kill|rm|restart|pause)([[:space:]]|$)' \
     || printf '%s\n' "$t" | grep -Eq '(^|[^A-Za-z0-9_-])simctl[[:space:]]+(shutdown|erase|delete)[[:space:]]+all([[:space:]]|$)'; then
    # (3.0.32: docker ps -q | xargs docker stop; xcrun simctl shutdown all)
    echo "the command stops containers, processes or the emulator whoever they belong to: name your own (its container, its device with adb -s, a PID it started)"; return 0
  fi
  # decoded text run as a command cannot be checked (echo … | base64 -d | sh)
  # (3.0.25: an option of base64's own, not of the next command in the pipe: "base64 | tr -dc …" decodes nothing)
  if printf '%s\n' "$t" | grep -Eq '(base64[^|;&]*[[:space:]](-[A-Za-z]*[dD][A-Za-z]*|--decode)([[:space:]=]|$)|xxd[^|;&]*[[:space:]]-[A-Za-z]*r)[^|]*\|[[:space:]]*(sh|bash|zsh|python3?|perl|ruby|node)([[:space:]]|$)'; then
    echo "the command runs decoded text, which cannot be checked: run the command as it is"; return 0
  fi
  for o in $(proj_names); do
    [ "$o" = "$1" ] && continue
    for f in 5 6; do
      n="$(proj_get "$o" "$f" 2>/dev/null)"; case "$n" in ""|-) continue ;; esac
      if printf '%s\n' "$t" | grep -Eq "(^|[^A-Za-z0-9_.-])$(ere_lit "$n")([^A-Za-z0-9_.+-]|\$)"; then
        echo "the command names $n, a container or device of another project ($o): executors never touch other projects"; return 0
      fi
    done
    # a docker, podman or compose command with another project's name in a word (3.0.21: docker compose -p qrdump,
    # docker volume rm qrdump_db_data, --filter name=qrdump): its containers, volumes and networks are named after it
    if printf '%s\n' "$t" | grep -Eq '(^|[^A-Za-z0-9_-])(docker|podman|docker-compose)([[:space:]]|$)' \
       && printf '%s\n' "$t" | grep -Eq "(^|[^A-Za-z0-9])($o|$(ere_lit "$(basename "$(proj_path "$o")")"))([^A-Za-z0-9]|\$)"; then
      echo "the command names another project ($o) in a container command: executors never touch other projects"; return 0
    fi
    # an emulator's serial is its port (3.0.32: adb -s emulator-5554 emu kill)
    for x in $(printf '%s\n' "$t" | grep -Eo '(^|[^A-Za-z0-9_-])(nc|ncat|netcat|telnet)([[:space:]]+-[^[:space:]]+)*[[:space:]]+[^[:space:]-][^[:space:]]*[[:space:]]+[0-9]{2,5}' | grep -Eo '[0-9]{2,5}$'
               printf '%s\n' "$t" | grep -Eo '(:|-p[[:space:]]*|--port[=[:space:]]+|port[=[:space:]]+|emulator-)[0-9]{2,5}' | grep -Eo '[0-9]{2,5}$'); do
      port_in "$x" "$(projset_get "$1" sharedports)" && continue   # one it shares, by the owner's setting (3.0.97)
      for f in $(proj_get "$o" 7 2>/dev/null | tr ',' ' '); do
        case "$f" in *-*) lo="${f%-*}"; hi="${f#*-}" ;; *) lo="$f"; hi="$f" ;; esac
        if ! is_num "$lo" || ! is_num "$hi"; then continue; fi
        [ "$x" -ge "$lo" ] && [ "$x" -le "$hi" ] && { echo "the command names port $x, one of another project's ($o): executors never touch other projects"; return 0; }
      done
    done
    # pgrep too (3.0.32: kill -9 $(pgrep -f qrdump))
    if printf '%s\n' "$t" | grep -Eq "(^|[^A-Za-z0-9_-])(pkill|killall|pgrep)([[:space:]]|$)" \
       && printf '%s\n' "$t" | grep -Eq "(^|[^A-Za-z0-9_-])($o|$(ere_lit "$(basename "$(proj_path "$o")")"))([^A-Za-z0-9_-]|\$)"; then
      echo "the command stops processes named after another project ($o): executors never touch other projects"; return 0
    fi
  done
  return 0
}

expand_assigns() {  # stdin: a command; stdout: the same with the variables it sets put in (3.0.32: l=launch;
  # ${l}ctl, a=answer; … asks $a). Only names set in the command itself, with a plain or quoted value; the result is
  # read beside the command as written, never instead of it.
  awk '{ t = t $0 "\n" }
    function repl(s, a, b,   i, r) { r = ""; while ((i = index(s, a)) > 0) { r = r substr(s, 1, i - 1) b; s = substr(s, i + length(a)) } return r s }
    END {
      s = t; n = 0
      while (match(s, /(^|[^A-Za-z0-9_$])[A-Za-z_][A-Za-z0-9_]*=("[^"]*"|\047[^\047]*\047|[^ \t\n;&|()<>]*)/)) {
        m = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
        sub(/^[^A-Za-z_]/, "", m); nm = m; sub(/=.*/, "", nm); v = m; sub(/^[^=]*=/, "", v)
        gsub(/^["\047]|["\047]$/, "", v)
        if (v == "" || v ~ /[$`]/) continue
        if (!(nm in V)) N[++n] = nm
        V[nm] = v
      }
      # the longest names first ($ab before $a)
      for (i = 1; i <= n; i++) for (j = i + 1; j <= n; j++) if (length(N[j]) > length(N[i])) { x = N[i]; N[i] = N[j]; N[j] = x }
      o = t
      for (k = 1; k <= n; k++) { o = repl(o, "${" N[k] "}", V[N[k]]); o = repl(o, "$" N[k], V[N[k]]) }
      # ${d:-word} ${d-word} ${d:=word} ${d:+word} read as their word (3.0.47: cat ${u:-~/q}d/.env)
      r = ""
      while (match(o, /[$][{][A-Za-z_][A-Za-z0-9_]*:?[-=+?][^}]*[}]/)) {
        m = substr(o, RSTART, RLENGTH); w = m; sub(/^[$][{][A-Za-z_][A-Za-z0-9_]*:?[-=+?]/, "", w); sub(/[}]$/, "", w)
        r = r substr(o, 1, RSTART - 1) w; o = substr(o, RSTART + RLENGTH)
      }
      printf "%s", r o
    }'
}

expand_defaults() {  # stdin: a command; stdout: the same with ${n:-w} ${n-w} ${n:=w} ${n:+w} ${n?w} read as the shell
  # would: ${n} when the command sets n itself, else its value when the environment has one, else w; ${n:+w} always as w
  # (3.0.47: cat ${u:-~/q}d/.env read qrdump's .env). The guard's words are read from this.
  awk '{ t = t $0 "\n" } END { a = " " t; o = ""
    while (match(t, /[$][{][A-Za-z_][A-Za-z0-9_]*:?[-=+?][^}]*[}]/)) {
      m = substr(t, RSTART, RLENGTH); nm = m; sub(/^[$][{]/, "", nm); sub(/:?[-=+?].*/, "", nm)
      op = m; sub(/^[$][{][A-Za-z_][A-Za-z0-9_]*:?/, "", op); op = substr(op, 1, 1)
      w = m; sub(/^[$][{][A-Za-z_][A-Za-z0-9_]*:?[-=+?]/, "", w); sub(/[}]$/, "", w)
      if (op != "+") { if (a ~ ("[^A-Za-z0-9_]" nm "=")) w = "${" nm "}"; else if (ENVIRON[nm] != "") w = ENVIRON[nm] }
      o = o substr(t, 1, RSTART - 1) w; t = substr(t, RSTART + RLENGTH)
    }
    printf "%s", o t }'
}

hard_linked() {  # hard_linked <path> <root>: why a file outside the project with a second name is refused (3.0.32: a
  # hard link in the temp folder can be another project's file, and the file tools are not in the sandbox)
  [ -f "$1" ] && [ ! -L "$1" ] || return 0
  under "$1" "$2" && return 0
  local n
  # shellcheck disable=SC2012  # ls -ld's second field is the link count on macOS and Linux alike (stat differs)
  n="$(ls -ld "$1" 2>/dev/null | awk '{ print $2 }')"
  is_num "$n" && [ "$n" -gt 1 ] && echo "$1 has more than one name (a hard link): it may be another project's file, so executors use their own"
  return 0
}

shell_parts() {  # stdin: a command; stdout: its parts one a line, split at ; & | ( ) and line ends outside quotes (3.0.146)
  awk '{ t = t $0 "\n" } END { q = ""; o = ""; n = length(t)
    for (i = 1; i <= n; i++) { c = substr(t, i, 1)
      if (q == "" && c == "\\") { o = o c substr(t, ++i, 1); continue }
      if (q == "" && (c == "\"" || c == "\047")) { q = c; o = o c; continue }
      if (q != "" && c == q) { q = ""; o = o c; continue }
      if (q != "") { o = o (c == "\n" ? " " : c); continue }
      if (index(";&|()\n", c)) { if (o ~ /[^ \t]/) print o; o = ""; continue }
      o = o c }
    if (o ~ /[^ \t]/) print o }'
}
unquoted() { local v="$1"; v="${v#[\"\']}"; v="${v%[\"\']}"; printf '%s' "$v" | sed 's/\\\(.\)/\1/g'; }   # a quoted or escaped word as the shell reads it
push_secrets() {  # push_secrets <command> <cwd>: why a git push in it is refused: the commits it would send hold a key or a
  # token (3.0.33: the gate scans a finished task's commits, but an executor may have pushed them before that). Each push
  # by itself, in the folder it runs in (3.0.146: of two only the last was read, a folder with a space in its name not at all)
  printf '%s\n' "$1" | grep -q 'push' || return 0
  local l d="$2" w
  while IFS= read -r l; do
    if printf '%s\n' "$l" | grep -Eq '^[[:space:]]*(cd|pushd)[[:space:]]'; then
      w="$(printf '%s\n' "$l" | sed -n -E "s/^[[:space:]]*(cd|pushd)[[:space:]]+(\"[^\"]*\"|'[^']*'|([^[:space:]\\\\]|\\\\.)+).*/\2/p")"
      [ -z "$w" ] || d="$(norm_path "$(unquoted "$w")" "$d")"; continue
    fi
    w="$(push_secrets_of "$l" "$d")"; [ -z "$w" ] || { echo "$w"; return 0; }
  done <<EOF_PS
$(printf '%s\n' "$1" | shell_parts)
EOF_PS
}
push_secrets_of() {  # push_secrets_of <one command> <its folder>: what it sends: the commits of each branch it names that its
  # remote has not yet (HEAD when it names none; every branch for --all, every ref for --mirror, every tag too for --tags),
  # every commit's own patch as well as the net diff (3.0.35)
  local qw="(\"[^\"]*\"|'[^']*'|([^[:space:]\\\\]|\\\\.)+)"
  printf '%s\n' "$1" | grep -Eq "(^|[[:space:]/])git([[:space:]]+-C[[:space:]]+$qw|[[:space:]]+-c[[:space:]]+$qw)*[[:space:]]+push([[:space:]]|\$)" || return 0
  local d args w n tips t base from hits rem="" nr sk o del=0
  d="$(printf '%s\n' "$1" | sed -n -E "s/.*git([[:space:]]+-c[[:space:]]+$qw)*[[:space:]]+-C[[:space:]]+$qw.*[[:space:]]push([[:space:]].*)?\$/\4/p" | head -n 1)"
  d="$(norm_path "$(unquoted "${d:-.}")" "$2")"
  git -C "$d" rev-parse -q --verify HEAD > /dev/null 2>&1 || return 0
  args="$(printf '%s\n' "$1" | sed -n -E 's/.*[[:space:]]push([[:space:]](.*))?$/\2/p' | tr -d "\"'" | head -n 1)"
  n=0; tips=""; sk=0   # one per line (read, never split by the shell: a refspec may hold a *)
  while IFS= read -r w; do
    if [ "$sk" != 0 ]; then [ "$sk" = 2 ] && { rem="$w"; n=1; }; sk=0; continue; fi   # the value of -o, --push-option, --repo
    case "$w" in
      "") ;;
      -o|--push-option) sk=1 ;;
      --repo) sk=2 ;;
      --repo=*) rem="${w#--repo=}"; n=1 ;;
      -d|--delete|-n|--dry-run) return 0 ;;   # sends no commit (3.0.146)
      --mirror) tips="$tips$(git -C "$d" for-each-ref --format='%(refname)' 2>/dev/null)
" ;;
      --all|--branches) tips="$tips$(git -C "$d" for-each-ref --format='%(refname)' refs/heads 2>/dev/null)
" ;;
      --tags) tips="$tips$(git -C "$d" for-each-ref --format='%(refname)' refs/tags 2>/dev/null)
" ;;
      -*) ;;
      *) n=$((n + 1)); [ "$n" -gt 1 ] || { rem="$w"; continue; }   # the first word is the remote
         w="${w#+}"; case "$w" in :?*) del=1 ;; esac; w="${w%%:*}"; [ -n "$w" ] && tips="$tips$w
" ;;
    esac
  done <<EOF
$(printf '%s\n' "$args" | tr -s '[:space:]' '\n')
EOF
  # what the destination already has (3.0.36: a commit on another remote but not on this one is still sent):
  # the named remote, else the branch's push remote; a URL or an unknown name: what no remote has
  if [ -z "$rem" ]; then
    w="$(git -C "$d" symbolic-ref -q --short HEAD 2>/dev/null)"
    rem="$(git -C "$d" config "branch.$w.pushRemote" 2>/dev/null || git -C "$d" config remote.pushDefault 2>/dev/null || git -C "$d" config "branch.$w.remote" 2>/dev/null || echo origin)"
  fi
  if [ -z "$(printf '%s' "$tips" | tr -d '[:space:]')" ]; then
    [ "$del" = 0 ] || return 0   # it only deletes a branch there
    tips="HEAD
$(git -C "$d" config --get-all "remote.$rem.push" 2>/dev/null | sed 's/^+//; s/:.*//' | grep -v '[*^]')"   # what this remote is set up to get (3.0.146)
  fi
  # what it has already: its own branches here; a URL is the remote with that URL; a place not known here has nothing
  # (3.0.146: a new backup was taken to have what another remote has)
  if ! git -C "$d" remote 2>/dev/null | grep -qxF -- "$rem"; then
    w="$(git -C "$d" config --get-regexp '^remote\..*\.url$' 2>/dev/null | awk -v u="$rem" '$2 == u { n = $1; sub(/^remote\./, "", n); sub(/\.url$/, "", n); print n; exit }')"; rem="$w"
  fi
  nr=""; [ -z "$rem" ] || nr="--remotes=$rem"
  hits=""
  while IFS= read -r t; do
    [ -n "$t" ] || continue
    git -C "$d" rev-parse -q --verify "$t^{commit}" > /dev/null 2>&1 || continue
    base="$(git -C "$d" rev-list "$t" ${nr:+--not "$nr"} 2>/dev/null | tail -n 1)"
    [ -n "$base" ] || continue
    from="$(git -C "$d" rev-parse -q --verify "$base^" 2>/dev/null)" || from="$EMPTY_TREE"
    o="$(secret_hits "$d" "$from" "$t")" || o="(scan):could-not-read"   # 3.0.65: an unread patch is not clean
    hits="$hits$o
"
  done <<EOF
$tips
EOF
  hits="$(printf '%s' "$hits" | sed '/^$/d' | sort -u | head -n 3 | tr '\n' ' ')"
  [ -z "$hits" ] || echo "the commits this push would send hold a key or token ($hits): never pushed; remove it from the commits and tell $OWNER_NAME"
  return 0
}

script_self() {  # script_self <path>: a script's text (stdin) with $0, ${0}, $BASH_SOURCE, ${BASH_SOURCE[0]} as its path
  SP="$1" awk 'BEGIN { p = ENVIRON["SP"] }
    function rep(s, tok,   o, i, nx) { o = ""
      while ((i = index(s, tok)) > 0) {
        nx = substr(s, i + length(tok), 1)
        if (tok == "$0" && nx ~ /[0-9A-Za-z_]/) { o = o substr(s, 1, i + 1); s = substr(s, i + 2); continue }
        o = o substr(s, 1, i - 1) p; s = substr(s, i + length(tok)) }
      return o s }
    { l = $0; l = rep(l, "${BASH_SOURCE[0]}"); l = rep(l, "${BASH_SOURCE}"); l = rep(l, "$BASH_SOURCE"); l = rep(l, "${0}"); print rep(l, "$0") }'
}

glob_targets() {  # glob_targets <words> <cwd>: "W <file>" for each file a write target with a wildcard matches now (3.0.37,
  # echo x >> db/migr*/0001.sql and echo k > .en? passed the protected and secret checks); a wildcard that matches
  # nothing is the name itself, checked as such. The folder is the one the command is in at that word: its cd's
  # (C lines) move it (3.0.39: cd db && echo x >> migr*/0001.sql was expanded from the start folder)
  local k g x cw="$2"
  printf '%s\n' "$1" | while IFS= read -r g; do
    k="${g%% *}"; g="${g#* }"
    g="${g#\"}"; g="${g%\"}"; g="${g#\'}"; g="${g%\'}"
    # shellcheck disable=SC2088,SC2016  # a literal ~/, $HOME, ${HOME} as the command wrote it (3.0.41: cd $HOME/…)
    case "$g" in "~/"*) g="$HOME/${g#"~/"}" ;; '$HOME'*) g="$HOME${g#\$HOME}" ;; '${HOME}'*) g="$HOME${g#\$\{HOME\}}" ;; esac
    case "$k" in
      C) case "$g" in *'$'*|*'`'*) ;; *) cw="$(norm_path "$g" "$cw")" ;; esac; continue ;;
      W) ;;
      *) continue ;;
    esac
    case "$g" in *'$'*|*'`'*) continue ;; *[*?[]*) ;; *) continue ;; esac
    ( cd "$cw" 2>/dev/null || exit 0; set +f
      for x in $g; do
        [ -e "$x" ] || continue
        case "$x" in /*) printf 'W %s\n' "$x" ;; *) printf 'W %s/%s\n' "$PWD" "$x" ;; esac
      done )
  done
}

shell_strings() {  # shell_strings <command>: the text a shell runs from a string, to be read as commands too (3.0.37:
  # sh -c "echo k > .env", eval "cat ../b/.env": their relative paths were one word). Every such string of a line, \"
  # in one as " (3.0.39). 3.0.41: long options (bash --norc -c), $'…', pieces side by side ('a''b'), a
  # here-string (bash <<< '…'), echo or printf piped into a shell, the word after the string as $0 (sh -c '… > $0'
  # .env), and an eval inside such a string (read twice).
  local p1
  p1="$(printf '%s\n' "$1" | shell_strings_awk)"
  [ -n "$p1" ] || return 0
  printf '%s\n' "$p1"
  printf '%s\n' "$p1" | shell_strings_awk
}
shell_strings_awk() {
  awk -v sq="'" '
    function grab(   o, c, q) {   # s starts just after an opening quote held in Q: the string (pieces joined), s after it
      o = ""; q = Q
      while (length(s) > 0) {
        c = substr(s, 1, 1)
        if (q == "\"" && c == "\\" && length(s) > 1) { o = o substr(s, 2, 1); s = substr(s, 3); continue }
        if (c == q) {
          s = substr(s, 2)
          if (substr(s, 1, 1) == "\"" || substr(s, 1, 1) == sq) { q = substr(s, 1, 1); s = substr(s, 2); continue }
          if (substr(s, 1, 2) == "$" sq) { q = sq; s = substr(s, 3); continue }
          break }
        o = o c; s = substr(s, 2) }
      return o }
    BEGIN { sh = "((ba|z|da|k)?sh)"; qt = "\\$?[\"" sq "]"
      re = "(^|[^A-Za-z0-9_-])(" sh "([ \t]+-[-A-Za-z]+)*[ \t]+-[A-Za-z]*c|eval|" sh "([ \t]+-[-A-Za-z]+)*[ \t]*<<<)[ \t]*" qt
      ep = "(^|[^A-Za-z0-9_-])(echo|printf)([ \t]+-[A-Za-z]+)*[ \t]+" qt }
    { line = $0; s = line
      while (match(s, re)) {
        Q = substr(s, RSTART + RLENGTH - 1, 1); s = substr(s, RSTART + RLENGTH); o = grab()
        if (match(s, /^[ \t]+[^ \t;&|<>]+/)) { w = substr(s, RSTART, RLENGTH); sub(/^[ \t]+/, "", w); gsub(/\$\{0\}|\$0/, w, o) }
        if (o != "") print o }
      # echo or printf into a shell: their text is its commands
      if (line ~ /\|[ \t]*((ba|z|da|k)?sh)([ \t]|$)/) { s = line
        while (match(s, ep)) { Q = substr(s, RSTART + RLENGTH - 1, 1); s = substr(s, RSTART + RLENGTH); o = grab(); if (o != "") print o } } }'
}

root_short() {  # root_short <text> <project folder>: with a space in the folder's name its paths as ./… (3.0.146: a script's own file
  # under "My Projects" was read as two words, the first one outside the project)
  case "$2" in
    *" "*) RS="${2%/}/" awk '{ s = $0; o = ""; while ((i = index(s, ENVIRON["RS"])) > 0) { o = o substr(s, 1, i - 1) "./"; s = substr(s, i + length(ENVIRON["RS"])) } print o s }' <<EOF_SH
$1
EOF_SH
      ;;
    *) printf '%s' "$1" ;;
  esac
}
names_dir() {  # names_dir <text> <folder>: the folder is named in it, and not only the start of another's name (3.0.146: a project
  # in app-web was told it touched the one in app)
  local t="$1" d="$2"
  while :; do
    case "$t" in *"$d"*) ;; *) return 1 ;; esac
    t="${t#*"$d"}"
    case "$t" in [A-Za-z0-9_-]*) ;; *) return 0 ;; esac
  done
}
deny_hit() {  # deny_hit <command> <the same, read> <with its variables> <rule> <its exception>: 0 the rule stops it, 1 not, 2 the rule
  # itself is broken. The exception holds for the part of the command it stands in (3.0.146: one harmless part let
  # every other one through)
  local rc=0 l
  printf '%s\n%s\n%s\n' "$1" "$2" "$3" | grep -Eq -- "$4" 2> /dev/null || rc=$?
  [ "$rc" = 0 ] || return "$rc"
  [ -n "$5" ] || return 0
  printf '%s\n' "$1" | grep -Eq -- "$5" || return 0
  while IFS= read -r l; do
    printf '%s\n' "$l" | grep -Eq -- "$4" && ! printf '%s\n' "$l" | grep -Eq -- "$5" && return 0
  done <<EOF_DH
$(printf '%s\n' "$1" | shell_parts)
EOF_DH
  return 1
}
ask_erased() {  # ask_erased <the questions before> <after>: an answer of the owner's that no reviewer has worked through yet and is
  # gone, changed or under another question after it, else nothing (3.0.146: a reviewer's older copy written back took it)
  awk "$ASK_AWK"'
    function flush(   v) { if (QID != "") { v = clean(V["Answer"]); if (F == 1) { if (v != "" && QSTATE != "answered") OA[QID] = v } else { HV[QID] = 1; NA[QID] = v } } reset() }
    FNR == 1 { flush(); F++ }
    /^## / { flush(); if ($0 ~ /^## Q[0-9]+[ \t]/) heading($0); next }
    QID != "" { body($0) }
    END { flush(); for (q in OA) if (!(q in HV) || index(NA[q], OA[q]) != 1) { print "the answer of " q; exit } }' "$1" "$2"
}
under() {  # under <path> <dir>: path is dir or inside it; on a disk that ignores case (macOS), in any case (3.0.37,
  # Read ~/B/.env reached project ~/b's file on the Mac, and the file tools are not in the sandbox)
  case "$1/" in "${2%/}/"*) return 0 ;; esac
  fs_nocase || return 1
  local a b
  a="$(printf '%s/' "$1" | tr '[:upper:]' '[:lower:]')"; b="$(printf '%s/' "${2%/}" | tr '[:upper:]' '[:lower:]')"
  case "$a" in "$b"*) return 0 ;; esac
  return 1
}

claude_key() {  # claude_key <folder>: the name Claude Code gives a project's own folder under ~/.claude/projects
  printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g'
}
guard_claude_dir() {  # guard_claude_dir <project root> <path>: why a write under ~/.claude is blocked, else nothing (3.0.7)
  # ~/.claude is the owner's own setup (their CLAUDE.md, settings, skills, agents) and every project's memory: an executor
  # writes only its own project's memory there
  under "$2" "$HOME/.claude" || return 0
  under "$2" "$HOME/.claude/projects/$(claude_key "$1")" && return 0
  echo "$2 is in ~/.claude, $OWNER_NAME's own Claude setup (an executor writes there only its project's memory, ~/.claude/projects/$(claude_key "$1"))"
}

guard_simulate() {  # guard_simulate <json file> <file>: the file as an Edit, MultiEdit or Write would leave it (3.0.41,
  # an edit in pieces, "Answer:**" -> "Answer:** A) Kalsın" or "· open" -> "· replied", wrote an answer unseen:
  # its own text had no whole field); python3 (jq has no literal replace), else nothing
  command -v python3 > /dev/null 2>&1 || return 1
  python3 -c 'import json,sys
t=json.load(open(sys.argv[1])).get("tool_input") or {}
try:
    s=open(sys.argv[2]).read()
except Exception:
    s=""
if isinstance(t.get("content"),str):
    s=t["content"]
eds=([t] if isinstance(t.get("old_string"),str) else [])+[e for e in (t.get("edits") or []) if isinstance(e,dict)]
for e in eds:
    o=e.get("old_string"); n=e.get("new_string")
    if isinstance(o,str) and isinstance(n,str) and o:
        s=s.replace(o,n) if e.get("replace_all") else s.replace(o,n,1)
sys.stdout.write(s)' "$1" "$2" 2>/dev/null
}

glued_output() {  # stdin: a command; stdout: the heads of the $( ) and ` ` whose output is glued to a path (the word
  # it is part of, quotes in it allowed, has a / or a ~ before or after it) and that are none of pwd, date, mktemp,
  # uname, whoami, id, hostname, basename, dirname, which, git rev-parse, command -v (3.0.47). A value such as
  # key="eyJ$(head -c 24 /dev/urandom | base64)" or $(cat VERSION).tar.gz has no path beside it. $(( )) is arithmetic.
  # The closing ) is found by counting parentheses, quotes not read: a lone ")" inside makes it end early, never late.
  awk '{ t = t $0 "\n" }
    function stop(c) { return c == "" || c ~ /[ \t\n;|&<>()`=]/ }
    function after(j,   w) { w = ""; while (!stop(substr(t, j, 1))) { w = w substr(t, j, 1); j++ } return w }
    function before(i,   w) { w = ""; i--; while (i > 0 && !stop(substr(t, i, 1))) { w = substr(t, i, 1) w; i-- } return w }
    function pathy(w) { gsub(/["\047]/, "", w); return w ~ /[\/~]/ }
    function check(inner, i, j,   h, w) {
      if (!(pathy(before(i)) || pathy(after(j)))) return
      h = inner; sub(/^[ \t\n]+/, "", h); sub(/\n.*/, "", h); split(h, w, /[ \t]+/)
      if (w[1] ~ /^(pwd|date|mktemp|uname|whoami|id|hostname|basename|dirname|which)$/) return
      if ((w[1] == "git" && w[2] == "rev-parse") || (w[1] == "command" && w[2] == "-v")) return
      print (h == "" ? "(empty)" : h)
    }
    END {
      n = length(t); i = 1
      while (i <= n) {
        c = substr(t, i, 1)
        if (c == "$" && substr(t, i + 1, 1) == "(" && substr(t, i + 2, 1) != "(") {
          j = i + 2; d = 1
          while (j <= n && d > 0) { x = substr(t, j, 1); if (x == "(") d++; else if (x == ")") d--; j++ }
          check(substr(t, i + 2, j - i - 3), i, j); i += 2
        } else if (c == "`") {
          j = i + 1; while (j <= n && substr(t, j, 1) != "`") j++
          check(substr(t, i + 1, j - i - 1), i, j + 1); i = j + 1
        } else i++
      }
    }'
}

script_other_project() {  # script_other_project <project> <script text> <cwd> <root> <1: an interpreter runs it> <command>:
  # a reason when the command reaches another project in a way the path checks cannot follow (no OS sandbox), else nothing.
  # 3.0.41 a script writing into it by a relative path; 3.0.43 reading too, python3 -c "print(open('../qd/.env')
  # .read())"; its folder named beside ".." or the home folder (node -e "…join('..','qd','x')"); and a path spliced from
  # what echo, printf and the like print (cat $(echo ~/q)d/.env), whatever runs it.
  local x a o op b toks
  # a value cut or replaced by the shell, ${d%X} ${d#…} ${d/…} ${d:1} ${d^} ${!d}, cannot be followed (3.0.47:
  # d=~/qX; cat ${d%X}d/.env read qrdump's .env); ${d:-word} is read with its word (expand_assigns), ${#d} is a length
  # shellcheck disable=SC2016  # ${ as text in the pattern
  if printf '%s\n' "$6" | grep -Eq '\$\{(![A-Za-z_]|[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?(%|#|/|\^|,|:[^-=+?]))'; then
    echo "the command cuts or replaces a value with \${…%…}-style expansion, which cannot be checked: name the path as it is"; return 0
  fi
  # shellcheck disable=SC2016  # $( as text in the pattern
  # (3.0.46: also with a quote between, cat "$(echo ~/q)"d/.env, and through a variable, d=$(echo ~/q); "${d}d/x")
  if printf '%s\n' "$6" | grep -Eq '[A-Za-z0-9_./~-]["'"'"']?(\$\(|`)[[:space:]]*(echo|printf|tr|sed|cut|rev|awk)[^)`]*[)`]|(\$\(|`)[[:space:]]*(echo|printf|tr|sed|cut|rev|awk)[^)`]*[)`]["'"'"']?[A-Za-z0-9_./~-]'; then
    echo "the command splices a path from what a command prints, which cannot be checked: name the path as it is"; return 0
  fi
  for x in $(printf '%s\n' "$6" | grep -oE '[A-Za-z_][A-Za-z0-9_]*=["'"'"']?(\$\(|`)[[:space:]]*(echo|printf|tr|sed|cut|rev|awk)' | sed 's/=.*//' | sort -u); do
    # its value glued to a name: ${d}x, "$d"x, $d.x, x$d (a folder: "$d/x" is not glued)
    if printf '%s\n' "$6" | grep -Eq "\\\$\\{$x\\}[\"']?[A-Za-z0-9_.~-]|\\\$$x([\"'][A-Za-z0-9_.~-]|[.~-])|[A-Za-z0-9_.~-][\"']?\\\$(\\{$x\\}|$x)"; then
      echo "the command splices a path from \$$x, which holds what a command printed: name the path as it is"; return 0
    fi
  done
  # a path glued to what any command prints but the few that only name this run (3.0.47: cat "$(python3 -c
  # …HOME…)"/q"d"/.env); glued_output holds the whole allowance
  if [ -n "$(printf '%s\n' "$6" | glued_output)" ]; then
    echo "the command glues a path to what a command prints, which cannot be checked: name the path as it is"; return 0
  fi
  [ "$5" = 1 ] || return 0
  set -f
  toks="$(printf '%s\n' "$2" | tr -c 'A-Za-z0-9_./~-' '\n' | grep -v '^$' | sort -u)"
  for x in $(printf '%s\n' "$toks" | grep -E '[./]'); do
    a="$(norm_path "$x" "$3")"
    under "$a" "$4" && continue
    o="$(other_dirs "$1" | while IFS='|' read -r o op; do [ -n "$op" ] && under "$a" "$op" && { echo "$o"; break; }; done)"
    [ -z "$o" ] || { set +f; echo "a script names $x, in another project ($o): executors never touch other projects"; return 0; }
  done
  if printf '%s\n' "$toks" | grep -qxE '\.\.|~|HOME'; then
    while IFS='|' read -r o op; do
      [ -n "$op" ] || continue
      b="${op%/}"; b="${b##*/}"
      printf '%s\n' "$toks" | grep -qxF -- "$b" && { set +f; echo "a script names the folder $b beside .. or the home folder: another project ($o); executors never touch other projects"; return 0; }
    done <<EOF_OD
$(other_dirs "$1")
EOF_OD
  fi
  set +f
  return 0
}

# folders of other people's code a project installs: never searched for protected files, never denied (3.0.43:
# a "**/*migrations/**" deny also held node_modules/.venv, so `npm ci` or `uv sync` would fail in a sandboxed run)
PROTECT_PRUNE='node_modules .venv venv vendor Pods .git build dist .dart_tool .gradle DerivedData target .next .nuxt __pycache__ .build .pub-cache .cache .terraform'

protected_denies() {  # protected_denies <project> <prompt file or "">: ", <path>" for the sandbox's denyWrite: the project's
  # protected files, so that no command of the run can write them at the OS level, whatever it looks like (3.0.41).
  # 3.0.43: no recursive globs. The sandbox's * stops at "/", a protected pattern's does not, and a "**/" glob
  # also held dependency folders; and a task that declared one migration freed all of them. Now: each pattern at the
  # project's top (new files there too), and every file in the project that a pattern matches, outside the folders of
  # PROTECT_PRUNE, except the ones the task's prompt declares (Protected:). A folder of such files (a pattern that ends
  # in "/*", like migrations) is denied whole, new files included, unless a declared file is in it: then file by file.
  # Bare names that may be folders (credentials, secrets, secret) stay with the guard, as before. At most 2000 paths; more
  # are cut, and SANDBOX-DENIES-CUT says so (3.0.46: 400, silently). 3.0.46: on a disk that ignores case
  # (macOS) the patterns match in any case, as the guard's; a folder with a declared file in it, even one not written
  # yet, goes file by file.
  local root pats dec pr cf nc=0
  fs_nocase && nc=1
  [ "$PROTECT_SANDBOX" = on ] || return 0   # the switch back to 3.0.40, if a sandboxed run cannot start with these
  root="$(cd "$(proj_path "$1")" 2>/dev/null && pwd -P)" || return 0
  dec=""; [ -n "$2" ] && [ -f "$2" ] && dec="$(head -n 15 "$2" | sed -n 's/^Protected:[[:space:]]*//p' | tr ',' '\n' | tr -d '`\r' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s#^\./##' | grep -v '^$')"
  pats="$(set -f; protected_patterns "$1" | grep -vxE 'credentials|secrets|secret' | awk 'NF && !s[$0]++')"
  pr="$(set -f; for d in $PROTECT_PRUNE; do printf -- '-name %s -o ' "$d"; done)"
  cf="$(mktemp "${TMPDIR:-/tmp}/flarmony-cut.XXXXXX")" || cf=/dev/null
  # the lists go through the environment: BSD awk refuses a newline in a -v value (3.0.44, the Mac's self-test of 3.0.43)
  # shellcheck disable=SC2086  # the -name list is split on purpose
  { set -f; find "$root" \( ${pr% -o } \) -prune -o -type f -print 2>/dev/null
    find "$root" \( ${pr% -o } \) -prune -o -type d -empty -print 2>/dev/null | sed 's#$#/.empty#'; set +f; } | FL_PATS="$pats" FL_DECL="$dec" awk -v root="$root" -v nc="$nc" -v cf="$cf" -v cap=2000 '
    function g2r(g,   r, i, c, j, k) { r = "^"
      for (i = 1; i <= length(g); i++) { c = substr(g, i, 1)
        if (c == "*") r = r ".*"; else if (c == "?") r = r "."
        else if (c == "[" && (j = index(substr(g, i + 2), "]")) > 0) { k = substr(g, i + 1, j); sub(/^!/, "^", k); gsub(/\\/, "", k); r = r "[" k "]"; i += j + 1 }   # a class, as the guard reads it (3.0.146)
        else if (index(".^$+(){}|[]\\", c)) r = r "\\" c; else r = r c }
      return r "$" }
    function lc(x) { return nc ? tolower(x) : x }
    function declared(rel,   i) { rel = lc(rel); for (i = 1; i <= nd; i++) if (rel == lc(D[i]) || rel ~ DR[i]) return 1; return 0 }
    # past the cap, the folder of each file left (its siblings too: enforcement stays whole, 3.0.47); a file at
    # the root itself, and past 2000 such folders their top folder (3.0.48: those two were left out)
    function out(x,   d, t) { n++; if (n <= cap) { printf ", %s", js(root "/" x); return }
      d = x; if (!sub(/\/[^\/]*$/, "", d)) { printf ", %s", js(root "/" x); return }
      if (d in OV) return
      OV[d] = 1; nov++; if (nov <= cap) { printf ", %s", js(root "/" d "/**"); return }
      t = d; sub(/\/.*$/, "", t); if (!(t in OT)) { OT[t] = 1; printf ", %s", js(root "/" t "/**") } }
    function js(x) { gsub(/\\/, "\\\\", x); gsub(/"/, "\\\"", x); return "\"" x "\"" }
    BEGIN { pats = ENVIRON["FL_PATS"]; decl = ENVIRON["FL_DECL"]; np = split(pats, P, "\n"); nd = (decl == "") ? 0 : split(decl, D, "\n")
      for (i = 1; i <= nd; i++) { DR[i] = g2r(lc(D[i])); dd = lc(D[i]); if (sub(/\/[^\/]*$/, "", dd)) DD[dd] = 1 }
      for (i = 1; i <= np; i++) { R[i] = g2r(lc(P[i])); SL[i] = index(P[i], "/") > 0; DIRP[i] = (P[i] ~ /\/\*$/)
        # its top-level form, unless the task declared something it matches
        hit = 0; for (k = 1; k <= nd; k++) { b = lc(D[k]); sub(/.*\//, "", b); if (lc(D[k]) ~ R[i] || (!SL[i] && b ~ R[i])) hit = 1 }
        if (hit) continue
        t = P[i]; if (DIRP[i]) t = substr(t, 1, length(t) - 1) "**"; sub(/^\*\//, "", t)
        if (!(t in TOP)) { TOP[t] = 1; out(t) } } }
    { rel = substr($0, length(root) + 2); base = lc(rel); sub(/.*\//, "", base)
      for (i = 1; i <= np; i++) if (lc(rel) ~ R[i] || (!SL[i] && base ~ R[i])) break
      if (i > np) next
      dir = rel; if (!sub(/\/[^\/]*$/, "", dir)) dir = ""
      if (DIRP[i] && dir != "") { F[dir] = F[dir] SUBSEP rel; if (declared(rel)) HASD[dir] = 1; next }
      if (!declared(rel)) FI[++nf] = rel }
    # the whole folders before single files: the cap never drops db/migrations/** first (3.0.47)
    END { for (dir in F) {
        if (!(dir in HASD) && !(lc(dir) in DD)) { out(dir "/**"); continue }
        m = split(substr(F[dir], 2), L, SUBSEP); for (k = 1; k <= m; k++) if (!declared(L[k])) FI[++nf] = L[k] }
      for (k = 1; k <= nf; k++) out(FI[k])
      if (n > cap) print n " " nov > cf }'
  [ -s "$cf" ] && log_ev SANDBOX-DENIES-CUT "project=$1 paths=$(cut -d' ' -f1 "$cf") kept=2000 folders=$(cut -d' ' -f2 "$cf")"
  [ "$cf" = /dev/null ] || rm -f "$cf"
}
