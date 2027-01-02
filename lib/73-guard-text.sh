# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). guard-text: the paths a script's text names, for the
# guard's "a script that writes files names …" check (72-guard.sh). Until 3.0.92 that check split the whole text on
# every character outside A-Za-z0-9_./~- and took each piece with a . or a / for a path; code was read as paths
# (qrdump K146, K147: `{ ...process.env }`, `req.headers[h.key]`), and the rest of $(…)/x or ${a}/x as /x.

script_lang() {  # script_lang <file>: py, js, rb, pl by its name or its first line, else any
  case "$1" in
    *.py) echo py ;; *.js|*.mjs|*.cjs|*.ts|*.mts|*.cts) echo js ;; *.rb) echo rb ;; *.pl|*.pm) echo pl ;;
    *) case "$(head -n 1 "$1" 2>/dev/null)" in
         *python*) echo py ;; *node*|*deno*|*bun*) echo js ;; *ruby*) echo rb ;; *perl*) echo pl ;; *) echo any ;;
       esac ;;
  esac
}

script_words() {  # script_words <shell text> <files an interpreter runs, one per line> <root>: the path-like words, one
  # per line. Shell text: every word, as before, but $x, ${x}, $(…) and `…` stay in it ($x, $? for one not known) and
  # what $( ) and ` ` run is read too. Code (the files, python3 -c/node -e/ruby -e/perl -e text, a heredoc an
  # interpreter reads): every string literal (pieces joined by + side by side, ${…} #{…} {…} %s in it as $?, a piece
  # after + something else as $? glued in front) and every other word except member access (a.b.c, .c after ) ] } ?)
  # and spread (...x); a word beside a quote is always kept, so a quote read wrong (a regex, a comment) hides nothing.
  # A variable the shell text sets to a path in the project (out=build/site) is put in; one set elsewhere stays $x.
  # Whole-line comments are left out, as before (3.0.21, 3.0.30).
  local f
  { printf '\001S\n%s\n' "$1"
    while IFS= read -r f; do
      [ -n "$f" ] && [ -f "$f" ] || continue
      printf '\001C %s\n' "$(script_lang "$f")"; head -c 100000 "$f" 2>/dev/null; printf '\n'
    done <<EOF_SF
$2
EOF_SF
  } | GT_ROOT="$3" GT_TMP="${TMPDIR:-/tmp}" awk '
    BEGIN { SEP = sprintf("%c", 1); LQ = sprintf("%c", 2); root = ENVIRON["GT_ROOT"]; sub(/\/+$/, "", root); tmpd = ENVIRON["GT_TMP"]; sub(/\/+$/, "", tmpd) }
    substr($0, 1, 1) == SEP { endsec(); sec = substr($0, 2, 1); LANG = substr($0, 4); if (sec == "C") codestart(LANG); next }
    $0 ~ /^[ \t]*(#|\/\/)/ { next }
    sec == "C" { lex($0 "\n"); next }
    sec == "S" { shline($0) }
    END { endsec(); finish() }
    function endsec() { if (icq != "") { codeend(); shtok(craw, 0); icq = "" } if (hdw != "") { codeend(); hdw = "" } if (sec == "C") codeend() }
    # ---- shell text: code handed to an interpreter goes to the code reader, the rest is read word by word
    function shline(l,   t, w, s) {  # (match() sets RSTART: each is used before the next call)
      if (hdw != "") { t = l; sub(/^[ \t]+/, "", t); sub(/[ \t]+$/, "", t); if (t == hdw) { codeend(); hdw = ""; return } lex(l "\n"); return }
      if (icq != "") { l = inl(l); if (icq != "") return }
      if (match(l, /(^|[^A-Za-z0-9_.-])(python[0-9.]*|nodejs|node|ruby|perl)([ \t][^<|;&]*)?<<-?[ \t]*[\047"]?[A-Za-z_][A-Za-z0-9_]*[\047"]?/)) {
        w = substr(l, RSTART, RLENGTH); s = w; sub(/<<.*/, "", s); sub(/.*<<-?[ \t]*/, "", w); gsub(/[\047"]/, "", w)
        assigns(l); shtok(l, 0); hdw = w; codestart(lang(s)); return
      }
      while (match(l, /(^|[^A-Za-z0-9_.-])(python[0-9.]*|nodejs|node|ruby|perl)([ \t]+--?[A-Za-z][A-Za-z0-9_.=-]*)*[ \t]+(-c|-e|-E|-p|--eval|--print|-[A-Za-z]*e)[ \t]+[$]?[\047"]/)) {
        w = substr(l, RSTART, RLENGTH); s = substr(l, 1, RSTART + RLENGTH - 1); l = substr(l, RSTART + RLENGTH)
        icq = substr(w, length(w), 1); if (substr(w, length(w) - 1, 1) == "$") icq = "$\047"
        sub(/[$]?[\047"]$/, "", s); assigns(s); shtok(s, 0)
        codestart(lang(w)); craw = ""; l = inl(l)
        if (icq != "") return
      }
      assigns(l); shtok(l, 0)
    }
    function lang(w) { return (w ~ /python/) ? "py" : (w ~ /node/) ? "js" : (w ~ /ruby/) ? "rb" : "pl" }
    # the code of python3 -c "…" (or \047…\047, $\047…\047) up to its closing quote: the rest of the line, icq "" when it closed
    function inl(l,   i, n, c, d, j, b) {
      n = length(l); b = ""
      for (i = 1; i <= n; i++) {
        c = substr(l, i, 1)
        if (icq == "\047") { if (c == "\047") break; b = b c; continue }
        if (icq == "$\047") { if (c == "\\") { b = b substr(l, i + 1, 1); i++; continue } if (c == "\047") break; b = b c; continue }
        if (c == "\\") { d = substr(l, i + 1, 1); b = b ((d ~ /["\\$`]/) ? d : c d); i++; continue }
        if (c == "$" && substr(l, i + 1, 1) == "(") { j = pmatch(l, i + 1); if (j) { shtok(substr(l, i + 2, j - i - 2), 1); b = b "$?"; i = j; continue } }
        if (c == "`") { j = index(substr(l, i + 1), "`"); if (j) { shtok(substr(l, i + 1, j - 1), 1); b = b "$?"; i += j; continue } }
        if (c == "\"") break
        b = b c
      }
      if (i > n) { lex(b "\n"); craw = craw l "\n"; return "" }
      lex(b); codeend(); icq = ""; return substr(l, i + 1)
    }
    function pmatch(s, k,   d, i, c) { d = 0; for (i = k; i <= length(s); i++) { c = substr(s, i, 1); if (c == "(") d++; else if (c == ")") { d--; if (d == 0) return i } } return 0 }
    # NAME=value in the shell text: a value in the project is put in for $NAME later; any other makes NAME unknown
    function assigns(s,   m, nm, v) {
      tmpas(s)
      while (match(s, /(^|[^A-Za-z0-9_$-])[A-Za-z_][A-Za-z0-9_]*=("[^"]*"|\047[^\047]*\047|[^ \t;&|()<>"\047]*)/)) {
        m = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
        sub(/^[^A-Za-z_]/, "", m); nm = m; sub(/=.*/, "", nm); v = m; sub(/^[^=]*=/, "", v); gsub(/^["\047]|["\047]$/, "", v)
        if (v != "") NSET[nm]++
        if ((v != "" && v !~ /^[\/~$`]/ && v !~ /\.\.|`|[$][(]/) || (root != "" && index(v, root "/") == 1 && v !~ /\.\./)) { if (!(nm in VAL)) VAL[nm] = v }
        else BAD[nm] = 1
      }
    }
    # NAME="$(mktemp …)" in the temp folder (no template, -t, or one under $TMPDIR or /tmp): NAME is a temp folder,
    # outside the project, when every value it gets is one, or NAME="$(cd "$NAME" && pwd …)" (3.0.97, followup K46:
    # $ENVDIR/functions.env in serve_functions_local.sh was read as a protected *.env of the project)
    function tmpas(s,   m, nm, a, n, i, w, ok, tpl) {
      while (match(s, /(^|[^A-Za-z0-9_$-])[A-Za-z_][A-Za-z0-9_]*="?[$][(][ \t]*(mktemp|cd)[ \t][^)]*[)]/)) {
        m = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
        sub(/^[^A-Za-z_]/, "", m); nm = m; sub(/=.*/, "", nm); a = m; sub(/^[^=]*="?[$][(][ \t]*/, "", a); sub(/[)]$/, "", a)
        if (a ~ /^cd[ \t]/) { if (a ~ ("^cd[ \t]+\"?[$][{]?" nm "[}]?\"?[ \t]*(&&|;)[ \t]*pwd([ \t]+-[PL])?[ \t]*$")) TSET[nm]++; continue }
        n = split(a, w, /[ \t]+/); ok = 0; tpl = ""
        for (i = 2; i <= n; i++) { gsub(/["\047]/, "", w[i]); if (w[i] == "") continue
          if (w[i] ~ /^-[a-z]*t/ || w[i] == "--tmpdir") ok = 1
          else if (w[i] !~ /^-/ && tpl == "") tpl = w[i] }
        if (tpl == "" || tpl ~ /^([$][{]?TMPDIR|\/tmp\/|\/private\/tmp\/|\/var\/folders\/)/) ok = 1
        if (ok) { TMPV[nm] = 1; TSET[nm]++ }
      }
    }
    # a word of shell text: $x ${x} kept as $x; ${x…} $(…) `…` $1 as $? (what is inside read too)
    function shtok(s, depth,   n, i, c, d, j, cur, inner, nm) {
      n = length(s); cur = ""
      for (i = 1; i <= n; i++) {
        c = substr(s, i, 1)
        if (c ~ /[A-Za-z0-9_.\/~-]/) { cur = cur c; continue }
        if (c == "$") {
          d = substr(s, i + 1, 1)
          if (d == "(") { j = pmatch(s, i + 1); if (j) { if (depth < 3) shtok(substr(s, i + 2, j - i - 2), depth + 1); cur = cur "$?"; i = j; continue }
            cur = cur "$?"; i++; continue }
          if (d == "{") { j = index(substr(s, i + 2), "}")
            if (j) { inner = substr(s, i + 2, j - 1)
              if (inner ~ /^[A-Za-z_][A-Za-z0-9_]*$/) cur = cur "$" inner
              else { cur = cur "$?"; nm = inner; if (sub(/^[A-Za-z_][A-Za-z0-9_]*:?[-=+?]/, "", nm) && depth < 3) shtok(nm, depth + 1) }
              i = i + 1 + j; continue }
            cur = cur "$?"; i++; continue }
          if (d ~ /[A-Za-z_]/) { nm = substr(s, i + 1); match(nm, /^[A-Za-z_][A-Za-z0-9_]*/); cur = cur "$" substr(nm, 1, RLENGTH); i += RLENGTH; continue }
          if (d ~ /[0-9@*#?$!-]/) { cur = cur "$?"; i++; continue }
        }
        if (c == "`") { j = index(substr(s, i + 1), "`"); if (j) { if (depth < 3) shtok(substr(s, i + 1, j - 1), depth + 1); cur = cur "$?"; i += j; continue } }
        if (cur ~ /[.\/]/) OUT[cur] = 1
        cur = ""
      }
      if (cur ~ /[.\/]/) OUT[cur] = 1
    }
    # ---- code: string literals, and the other words that are no member access or spread
    function codestart(l) { LANG = l; lq = ""; lc = ""; ib = 0; cl = ""; gap = ""; hl = 0; LIT = ""; cmt = "" }
    function codeend() { if (lq != "") litend(); if (hl) lit(LIT); hl = 0; utok(cl); cl = ""; lq = "" }
    function lex(t,   i, n, c, d) {
      n = length(t)
      for (i = 1; i <= n; i++) {
        c = substr(t, i, 1)
        if (ib > 0) { if (c == "{") ib++; else if (c == "}" && --ib == 0) { cl = cl " "; continue } cl = cl c; continue }
        if (lq != "") {
          if (c == "\n" && (lq == "\047" || lq == "\"")) { litend(); code(c); continue }
          if (c == "\\") { lc = lc substr(t, i + 1, 1); i++; continue }
          if (c == "$" && substr(t, i + 1, 1) == "{" && lq == "`" && LANG == "js") { lc = lc "$?"; ib = 1; i++; continue }
          if (c == "#" && substr(t, i + 1, 1) == "{" && LANG == "rb" && (lq == "\"" || lq == "`")) { lc = lc "$?"; ib = 1; i++; continue }
          if (length(lq) == 3) { if (substr(t, i, 3) == lq) { litend(); i += 2; continue } lc = lc c; continue }
          if (substr(lq, 1, 1) == "Q") {
            if (c == substr(lq, 3, 1)) qd++
            else if (c == substr(lq, 2, 1)) { if (qd > 0) qd--; else { litend(); continue } }
            lc = lc c; continue }
          if (c == lq) { litend(); continue }
          lc = lc c; continue
        }
        # a comment is read as code whose quotes open nothing (JSDoc backticks, an apostrophe); \x in code is a pair
        if (cmt != "") { if (cmt == "l" && c == "\n") cmt = ""; else if (cmt == "b" && c == "*" && substr(t, i + 1, 1) == "/") { cmt = ""; code(c); c = "/"; i++ } code(c); continue }
        if (c == "\\") { code(c); code(substr(t, i + 1, 1)); i++; continue }
        if (LANG == "js" && c == "/" && substr(t, i + 1, 1) ~ /[\/*]/) { cmt = (substr(t, i + 1, 1) == "/") ? "l" : "b"; code(c); continue }
        if (LANG ~ /^(py|rb|pl)$/ && c == "#" && cl !~ /[$]$/) { cmt = "l"; code(c); continue }
        if (c == "\047" || c == "\"" || c == "`") { if (LANG == "py" && substr(t, i, 3) == c c c) { litstart(c c c); i += 2 } else litstart(c); continue }
        # perl q{…} qq(…) qw[…], ruby %q(…) %w[…] %(…)
        if (LANG == "pl" && substr(t, i) ~ /^q[qwx]?[ \t]*[^A-Za-z0-9_ \t\n]/ && cl !~ /[A-Za-z0-9_$@%>-]$/) {
          d = substr(t, i); match(d, /^q[qwx]?[ \t]*/); i += RLENGTH; qstart(substr(t, i, 1)); continue }
        if (LANG == "rb" && c == "%" && substr(t, i) ~ /^%[qQwWiIx]?[(\[{<|!\/]/ && cl !~ /[A-Za-z0-9_)\]][ \t]*$/) {
          if (substr(t, i + 1, 1) ~ /[qQwWiIx]/) i++
          i++; qstart(substr(t, i, 1)); continue }
        code(c)
      }
    }
    function qstart(o,   cz) { cz = o; if (o == "(") cz = ")"; else if (o == "[") cz = "]"; else if (o == "{") cz = "}"; else if (o == "<") cz = ">"
      litstart("Q" cz ((cz != o) ? o : "")); qd = 0 }
    function code(c) { cl = cl c; gap = gap c; if (c == "\n") { utok(cl); cl = "" } }
    function litstart(q) { lq = q; lc = ""; lg = gap; gap = "" }
    # pieces side by side or joined by + (perl: .) are one literal; a piece after + something else has $? in front
    function litend(   j) {
      j = (lg ~ /^[ \t\n]*$/ || lg ~ /^[ \t\n]*\+[ \t\n]*$/ || (LANG == "pl" && lg ~ /^[ \t\n]*\.[ \t\n]*$/))
      if (hl && j) LIT = LIT lc
      else { if (hl) lit(LIT); LIT = ((lg ~ /\+[ \t\n]*$/ || (LANG == "pl" && lg ~ /[^.]\.[ \t\n]*$/)) ? "$?" : "") lc }
      hl = 1; lq = ""; cl = cl LQ; gap = ""
    }
    function lit(s,   o, k) {
      while (match(s, /#\{[^}]*\}/)) s = substr(s, 1, RSTART - 1) "$?" substr(s, RSTART + RLENGTH)
      o = ""; while (match(s, /\{[A-Za-z0-9_.!:]*\}/)) { k = (RSTART > 1 && substr(s, RSTART - 1, 1) == "$") ? substr(s, RSTART, RLENGTH) : "$?"
        o = o substr(s, 1, RSTART - 1) k; s = substr(s, RSTART + RLENGTH) }
      s = o s; gsub(/%\([A-Za-z_][A-Za-z0-9_]*\)[sdrif]|%[sdrif]/, "$?", s)
      shtok(s, 1)
    }
    function utok(s,   n, i, c, cur, st) {
      n = length(s); cur = ""
      for (i = 1; i <= n + 1; i++) {
        c = (i <= n) ? substr(s, i, 1) : ""
        if (c != "" && c ~ /[A-Za-z0-9_.\/~-]/) { if (cur == "") st = i; cur = cur c; continue }
        if (cur != "") { uword(cur, (st > 1) ? substr(s, st - 1, 1) : "", c); cur = "" }
      }
    }
    function uword(t, pv, nx) {
      if (t !~ /[.\/]/) return
      if (pv !~ /[\047"`]/ && pv != LQ && nx !~ /[\047"`]/ && nx != LQ) {
        if (t ~ /^\.\.\.[A-Za-z_]/) return
        if (t ~ /^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)+$/) return
        if (pv ~ /[)\]}?]/ && t ~ /^\.[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*$/) return
      }
      OUT[t] = 1
    }
    # ---- $NAME of a value in the project put in (twice: out=$d/x, d=build)
    function finish(   t, u, r) { for (t in OUT) { u = t; for (r = 0; r < 2; r++) u = putvals(u); print u } }
    function putvals(u,   o, nm, rs, rl) {
      o = ""
      while (match(u, /[$][A-Za-z_][A-Za-z0-9_]*/)) {
        rs = RSTART; rl = RLENGTH; nm = substr(u, rs + 1, rl - 1)
        o = o substr(u, 1, rs - 1) (((nm in TMPV) && TSET[nm] == NSET[nm]) ? tmpd "/flarmony-mktemp-" nm : ((nm in VAL) && !(nm in BAD)) ? valw(VAL[nm]) : "$" nm); u = substr(u, rs + rl)
      }
      return o u
    }
    function valw(v,   o, nm) { o = ""
      while (match(v, /[$][{][A-Za-z_][A-Za-z0-9_]*[}]/)) { nm = substr(v, RSTART + 2, RLENGTH - 3); o = o substr(v, 1, RSTART - 1) "$" nm; v = substr(v, RSTART + RLENGTH) }
      return o v }
  ' | sort -u
}

# a string over several lines, in the guard's reading of a command, line by line (3.0.146: what came after its closing quote
# was taken for a string: git commit -m "a⏎b" && …, echo "A=1⏎B=2" > .env). str_in: how deep the outermost string open at a
# line's start is; QE: where in the line it has ended; OP: the command before it, which goes on there with X in its place.
# shellcheck disable=SC2016
GUARD_STR_AWK='
  function str_in(   z) { for (z = 1; z <= nq; z++) if (QS[z] ~ /["\047]$/) return z; return 0 }
  function str_before(t,   z, ch, q, p, b) { b = 1
    for (z = 1; z <= length(t); z++) { ch = substr(t, z, 1); if (q == "" && index(";|&(", ch)) b = z + 1
      if (ch == "\\" && q != "\047") z++; else if (q == "" && (ch == "\"" || ch == "\047")) { q = ch; p = z } else if (q != "" && ch == q) q = "" }
    return (q == "") ? "" : substr(t, b, p - b) }
  function str_after(line, end,   t, r, x) {   # the command that goes on in this line, or nothing
    if (HB0 != "" || (D0 && !QE)) return ""
    t = D0 ? OP "X" substr(line, QE, end - QE) : substr(line, 1, end - 1)
    if (str_in()) OP = str_before(t)
    if (!D0) return ""
    gsub(/\$\(pwd\)|`pwd`|\$\{PWD\}|\$PWD/, cwd, t); gsub(/\$\(git rev-parse --show-toplevel\)|`git rev-parse --show-toplevel`/, root, t)
    while (match(t, /\$\([^()]*\)/)) { x = substr(t, RSTART + 2, RLENGTH - 3); t = substr(t, 1, RSTART - 1) subst(x) substr(t, RSTART + RLENGTH) }
    while (match(t, /`[^`]*`/)) t = substr(t, 1, RSTART - 1) "$SUBST" substr(t, RSTART + RLENGTH)
    return "\n" t }
'
guard_scripts() {  # guard_scripts <command> <cwd> <root>: "sh|<file>", "src|<file>" (sourced) or "code|<file>" for
  # each script in the project the command runs (bash x.sh, ./x.sh, python3 tools/y.py; 3.0.20: bash s.sh with
  # cat ~/qd/… in it). In lib/72-guard.sh until 3.0.125 (that file is at its 700 lines)
  local w want="" a k heads runs
  set -f
  # the words a command starts with (3.0.125, the owner's choice): a word with a / there runs
  # as a path, tool/x.sh as ./tool/x.sh (it was not read); past assignments and exec, time, nohup, env, !, then, do
  heads=" $(printf '%s\n' "$1" | tr ';|&()`{}' '\n' | tr "'\"" ' ' | awk '{ for (i = 1; i <= NF; i++) {
      w = $i; if (w ~ /^[A-Za-z_][A-Za-z0-9_]*=/ || w ~ /^(exec|time|nohup|env|!|then|do|else|elif|if|while|until)$/) continue
      printf "%s ", w; break } }')"
  # ./x after a command that only reads it is not run (3.0.146: cat ./README.md had its examples read as commands)
  runs=" $(printf '%s\n' "$1" | tr ';|&()`{}' '\n' | tr "'\"<>" ' ' | awk '{ h = ""; for (i = 1; i <= NF; i++) {
      if (h == "") { if ($i ~ /^[A-Za-z_][A-Za-z0-9_]*=/ || $i ~ /^(exec|time|nohup|env|!|then|do|else|elif|if|while|until|command)$/) continue; h = $i; sub(/.*\//, "", h) }
      if (h ~ /^(cat|bat|head|tail|less|more|wc|ls|stat|file|grep|egrep|fgrep|rg|diff|cmp|cksum|md5|shasum|sha256sum|cp|mv|rm|mkdir|touch|chmod|ln|open|git|test|\[|sort|uniq|cut|jq|tree|du)$/) break
      if ($i ~ /^\.\.?\//) printf "%s ", $i } }')"
  for w in $(printf '%s\n' "$1" | tr ';|&()<>"`' '         ' | tr "'" ' '); do
    if [ -n "$want" ]; then
      case "$w" in -*) continue ;; esac
      k="$want"; want=""
    else
      case "$w" in
        bash|sh|zsh) want="sh"; continue ;;
        source|.) want="src"; continue ;;
        python|python3|node|ruby|perl) want="code"; continue ;;
        ./*|../*) case "$runs" in *" $w "*) k=auto ;; *) continue ;; esac ;;
        */*) case "$heads" in *" $w "*) k=auto ;; *) continue ;; esac ;;
        *) continue ;;
      esac
    fi
    a="$(norm_path "$w" "$2")"
    under "$a" "$3" && [ -f "$a" ] || continue
    if [ "$k" = auto ]; then
      case "$a" in *.py|*.js|*.mjs|*.rb|*.pl) k="code" ;; *) k="sh"; head -n 1 "$a" 2>/dev/null | grep -Eq 'python|node|ruby|perl' && k="code" ;; esac
    fi
    printf '%s|%s\n' "$k" "$a"
  done
  set +f
}
code_member() {  # code_member <word>: Dart's {super.key}, a map entry's e.key, "].key": a member of a value in the text a
  # script writes, not a file of the *.key pattern (3.0.140: 180 of the Mac's 900 blocks). Only these names, only when no
  # such file is there; h.key or server.key stays a key file
  case "$1" in
    .key|super.key|this.key|self.key|widget.key|child.key|parent.key|e.key|entry.key|item.key|kv.key|pair.key|node.key|element.key|pack.key) return 0 ;;
    event.key|ev.key|error.key|err.key|row.key|col.key|column.key|option.key|opt.key|props.key|config.key|field.key|record.key) return 0 ;;
  esac
  return 1
}
script_names_why() {  # script_names_why <project> <shell text> <files an interpreter runs> <cwd> <root> <1: OS sandbox>:
  # why a script that writes files is blocked for a path it names, else nothing: a protected file (3.0.16: python3 -c
  # "open('db/migrations/…','w')"), Flarmony's own files (3.0.20: open('~/.flarmony-state/projset/gamma','a')
  # turned the sandbox off for the next run) or a folder in the home folder outside the project (3.0.20: python
  # writing into ~/Documents). 3.0.92: a word with $x or $? in it (a variable, a command's output, ${…} in a literal)
  # is no absolute path: the folder before it is checked for Flarmony's files, the name after it for a protected file.
  local p="$1" cw="$4" root="$5" sbx="$6" x a oq ok tmp why k pre r
  set -f
  for x in $(script_words "$2" "$3" "$root"); do
    case "$x" in
      *'$'*)
        k="$x"
        # shellcheck disable=SC2016  # the word $HOME as written
        case "$k" in '$HOME'|'$HOME/'*) k="$HOME${k#\$HOME}" ;; esac
        pre="${k%%\$*}"; case "$pre" in */*) pre="${pre%/*}" ;; *) pre="" ;; esac
        case "$pre" in "~"*|/*)
          a="$(norm_path "$pre" "$cw")"
          if ! under "$a" "$root"; then
            for oq in "$ROOT" "$STATE" "$CONF_DIR"; do
              under "$a" "$oq" || continue
              if [ -n "$sbx" ] && { [ "$oq" != "$STATE" ] || under "$a" "$STATE/projset" || under "$a" "$STATE/guard"; }; then continue 2; fi
              set +f; echo "a script that writes files names $(guard_unknown "$x"), Flarmony's own files: only its commands change them"; return 0
            done
          fi ;;
        esac
        # the name after the last $x or $? ($HOME/…: the path below it), as a path in the project
        case "$k" in
          *'$'*) r="${k##*\$}"; case "$r" in '?'*) r="${r#\?}" ;; *) r="$(printf '%s' "$r" | sed 's/^[A-Za-z_][A-Za-z0-9_]*//')" ;; esac ;;
          *) r="${k#"${HOME%/}"}" ;;
        esac
        case "$r" in "") continue ;; /*) r="$(printf '%s' "$r" | sed 's#^/*##')" ;; *) r="x$r" ;; esac
        [ -n "$r" ] || continue
        why="$(protected_undeclared "$p" "$r")"
        [ -z "$why" ] || { set +f; echo "a script that writes files names $(guard_unknown "$x"): $why"; return 0; }
        continue ;;
    esac
    a="$(norm_path "$x" "$cw")"
    if ! under "$a" "$root"; then
      for oq in "$ROOT" "$STATE" "$CONF_DIR"; do
        under "$a" "$oq" || continue
        # in the sandbox only the state its rules leave writable (events, locks) is worth a guess
        if [ -n "$sbx" ] && { [ "$oq" != "$STATE" ] || under "$a" "$STATE/projset" || under "$a" "$STATE/guard"; }; then continue 2; fi
        set +f; echo "a script that writes files names $x, Flarmony's own files: only its commands change them"; return 0
      done
      [ -z "$sbx" ] || continue
      case "$x" in "~"*|/*) ;; *) continue ;; esac
      under "$a" "$HOME" && [ "$a" != "${HOME%/}" ] || continue
      under "$a" "$HOME/.claude/projects/$(claude_key "$root")" && continue
      outside_ok "$p" "$a" && continue
      tmp="${TMPDIR:-/tmp}"; ok=""
      for oq in $(plat_tmp_dirs) "${tmp%/}"; do under "$a" "$oq" && ok=1; done
      [ -n "$ok" ] && continue
      set +f; echo "a script that writes files names $x, outside the project folder: only its allowed folders (project set $p outside)"; return 0
    fi
    [ "$a" != "${root%/}" ] || continue
    code_member "$x" && [ ! -e "$a" ] && continue
    why="$(protected_undeclared "$p" "${a#"${root%/}"/}")"
    [ -z "$why" ] || { set +f; echo "a script that writes files names $x: $why"; return 0; }
  done
  set +f
}
guard_unknown() { printf '%s' "$1" | sed 's/[$]?/…/g'; }   # $? (a value not known here) as … in a message
