# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034,SC2015  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, $T, $CS, $ROOT): 3.0.108–3.0.109, how often the apps
# read and how much one read costs. A file of its own because shellcheck needs about 6 GB for run_tests.sh as it is.
echo "== 3.0.108: the app reads as often as someone can see it, and a read starts few programs (the owner, 12 Dec 2026)"
# Flarmony.app kept the Mac hot all night with its screen off: every 15 seconds a snapshot (~1,800 programs and ~3,900
# subshells on the owner's Mac, 4 s of CPU) and every minute seven more commands, whoever could see the app.
E8="$T/e108"; mkdir -p "$E8/conf" "$E8/state" "$E8/home/p1/.flarmony-reports/queue" "$E8/home/p2/.flarmony-reports"
cp "$FLARMONY_CONF_DIR/policy.conf" "$E8/conf/policy.conf"
printf '%s\n' '# name | prio | path | reports | emulator | simulator | ports | note' '' \
  "  p1 | 1 | $E8/home/p1 | .flarmony-reports | - | - | 56000-56010 | one	" "p2|2|$E8/home/p2" > "$E8/conf/projects.conf"
printf '#!/bin/sh\nFLARMONY_CONF_DIR="%s/conf" FLARMONY_STATE_DIR="%s/state" HOME="%s/home" exec "%s" "$@"\n' "$E8" "$E8" "$E8" "$CS" > "$E8/run"
chmod +x "$E8/run"
LIB8=". '$ROOT/lib/04-platform.sh'; . '$ROOT/lib/10-core.sh'; PROJECTS='$E8/conf/projects.conf'; . '$ROOT/lib/12-projects.sh'"
check "projects.conf read with builtins: fields trimmed, a missing one empty" 0 '^\[56000-56010\]\[\]\[one\]\[1\]$' bash -c "$LIB8; printf '[%s]' \"\$(proj_get p1 7)\" \"\$(proj_get p2 7)\" \"\$(proj_get p1 8)\" \"\$(proj_get p1 2)\"; echo"
check "… an unknown project: 1 and nothing"               1 '^$' bash -c "$LIB8; proj_get nope 1"
check "… the names, comments and blank lines skipped"     0 '^p1 p2 $' bash -c "$LIB8; proj_names | tr '\n' ' '"
check "… a folder's last name with no program (basename's answer)" 0 '^b / x$' bash -c "$LIB8; base_v a 'a/b/'; base_v r /; base_v x x; echo \"\$a \$r \$x\""
printf 'axb=2\na.b=1\nlast=v' > "$E8/kv"
check "kv_get: the key as it is, not a pattern; a last line with no line end" 0 '^1 v$' bash -c "$LIB8; echo \"\$(kv_get '$E8/kv' a.b) \$(kv_get '$E8/kv' last)\""
check "… a file that is not there: 1"                     1 '^$' bash -c "$LIB8; kv_get '$E8/none' a"
check "field: a word's value, words split at spaces and tabs" 0 '^30\|1\|\|0$' bash -c "$LIB8; l=\$(printf 'pid=1 age=30\tours=1 e='); printf '%s|%s|%s|' \"\$(field age \"\$l\")\" \"\$(field ours \"\$l\")\" \"\$(field e \"\$l\")\"; field xx \"\$l\"; echo \$?"
check "replace_if_changed: the same bytes stay in place (touched), others move in" 0 '^same moved b gone $' bash -c "$LIB8; cd '$E8'; printf 'a\n' > f; i1=\$(ls -i f | awk '{print \$1}'); printf 'a\n' > f.new; replace_if_changed f.new f; i2=\$(ls -i f | awk '{print \$1}'); printf 'b\n' > f.new; replace_if_changed f.new f; i3=\$(ls -i f | awk '{print \$1}'); { [ \"\$i1\" = \"\$i2\" ] && echo same; [ \"\$i2\" != \"\$i3\" ] && echo moved; cat f; [ -e f.new ] || echo gone; } | tr '\n' ' '"
# 3.0.109: the *_v forms read into a variable (no subshell); kv_get_v tells an empty value from none
printf 'e=\nv=1\n' > "$E8/kv2"
check "kv_get_v: a value, an empty one (0) and none (1)"  0 '^\[1\]0\[\]0\[\]1\[\]1$' bash -c "$LIB8; kv_get_v a '$E8/kv2' v; printf '[%s]%s' \"\$a\" \$?; kv_get_v a '$E8/kv2' e; printf '[%s]%s' \"\$a\" \$?; kv_get_v a '$E8/kv2' x; printf '[%s]%s' \"\$a\" \$?; kv_get_v a '$E8/none' x; printf '[%s]%s\n' \"\$a\" \$?"
printf 'first line\nsecond\n' > "$E8/l1"; printf 'no end' > "$E8/l2"
check "line1_v: the first line; one with no line end; none" 0 '^\[first line\]\[no end\]\[\]$' bash -c "$LIB8; line1_v a '$E8/l1'; line1_v b '$E8/l2'; line1_v c '$E8/none'; echo \"[\$a][\$b][\$c]\""
check "field_v: a word's value; 1 when no word has the key" 0 '^\[30\]0\[\]1$' bash -c "$LIB8; field_v a age 'pid=1 age=30'; printf '[%s]%s' \"\$a\" \$?; field_v a xx 'pid=1'; printf '[%s]%s\n' \"\$a\" \$?"
check "now_v: the set time, else the held one"            0 '^5 7$' bash -c "$LIB8; FLARMONY_NOW=5 now_v a; unset FLARMONY_NOW; NOW_HELD=7 now_v b; echo \"\$a \$b\""
# events: one awk now; the same lines as the loop it replaced (read -r ev t rest, fmt_local, tr '|' '/')
printf '%s\n' "x t=1796000000 A-B project=p one|two" "x t=abc BAD" "x t=1796000100" "x t=1796000200   SPACED  a=1   " \
  "x	t=1796000300	TAB	b=2" "  x t=1796000400 LEAD" "x" > "$E8/state/events.log"
cat > "$E8/oldev.sh" <<'EOF_OLDEV'
. "$1/lib/04-platform.sh"; . "$1/lib/10-core.sh"; TZ_OFFSET_SEC=10800
tail -n 20 "$2" | while read -r ev t rest; do
  t="${t#t=}"; is_num "$t" || continue
  printf 'e|%s|%s\n' "$(fmt_local "$t")" "$(printf '%s' "$rest" | tr '|' '/')"
done
EOF_OLDEV
check "events: one awk, the same lines as the loop before it" 0 '^$' bash -c "diff <('$E8/run' events 20) <(bash '$E8/oldev.sh' '$ROOT' '$E8/state/events.log')"
check "… five events of seven"                            0 '^5$' sh -c "'$E8/run' events 20 | grep -c '^e|'"
# the watch list: what the Mac app stats between two snapshots
check "watch: the events log"                             0 "^w\|$E8/state/events\.log$" "$E8/run" watch
check "… each project's questions file, as a|"            0 "^a\|$E8/home/p2/\.flarmony-reports/ASK_DENIZ\.md$" "$E8/run" watch
check "… its reports folder and queue"                    0 "^w\|$E8/home/p1/\.flarmony-reports/queue$" "$E8/run" watch
check "… the snapshot's @@watch is that list"             0 '^$' bash -c "diff <('$E8/run' snapshot | awk '/^@@watch/ { f = 1; next } /^@@/ { f = 0 } f') <('$E8/run' watch)"
touch "$E8/ref"; sleep 1; "$E8/run" snapshot > /dev/null 2>&1
find "$E8/home" "$E8/conf" "$E8/state/events.log" -newer "$E8/ref" > "$E8/newer.txt" 2> /dev/null
ok "… reading the snapshot changes nothing it watches"    '[ ! -s "$E8/newer.txt" ]' "$E8/newer.txt"
# how many programs one snapshot starts: counted by stand-ins on PATH that pass the call on
CB8="$E8/countbin"; mkdir -p "$CB8"; : > "$E8/execs"
for t8 in head sed awk tr grep date basename cat tail cut stat mkdir ls sort dirname wc uname find cmp touch mv rm od cksum; do
  r8="$(command -v "$t8" 2> /dev/null)" || continue
  printf '#!/bin/sh\necho %s >> "%s"\nexec "%s" "$@"\n' "$t8" "$E8/execs" "$r8" > "$CB8/$t8"; chmod +x "$CB8/$t8"
done
env PATH="$CB8:$PATH" "$E8/run" snapshot > "$E8/snap.txt" 2>&1
N8="$(wc -l < "$E8/execs" | tr -d ' ')"
check "… the counted snapshot is whole"                   0 '^@@end$' cat "$E8/snap.txt"
ok "a snapshot of two projects starts under 110 programs (it was $N8; 3.0.107: 229 here, 3.0.108: 102)" '[ "$N8" -lt 110 ]' "$E8/execs"
: > "$E8/execs"; env PATH="$CB8:$PATH" "$E8/run" brief > /dev/null 2>&1
ok "… brief asks the clock once (it was $(grep -c '^date$' "$E8/execs"))" '[ "$(grep -c "^date$" "$E8/execs")" -le 1 ]' "$E8/execs"
# the apps: the Mac app's 15-second look is stat on the watched paths; it reads by who can see it
absent "the Mac app: no snapshot every 15 seconds by the clock alone" 'Timer\(timeInterval: 15, repeats: true\) \{ \[weak self\] _ in self\?\.refresh\(\)' cat "$ROOT/macapp/Sources/Model.swift"
absent "… nor its window's commands every minute whoever sees it" 'Timer\(timeInterval: 60, repeats: true\)' cat "$ROOT/macapp/Sources/Model.swift"
check "… the look decides by PollPlan"                    0 'PollPlan\.decide\(presence' cat "$ROOT/macapp/Sources/Model.swift"
check "… it follows the screens' sleep"                   0 'screensDidSleepNotification' cat "$ROOT/macapp/Sources/App.swift"
check "… the screen's lock"                               0 'com\.apple\.screenIsLocked' cat "$ROOT/macapp/Sources/App.swift"
check "… and the window's being seen"                     0 'didChangeOcclusionStateNotification' cat "$ROOT/macapp/Sources/App.swift"
check "… the timeline reads only with the window seen"    0 'presence == \.window \{ model\.loadTimeline' cat "$ROOT/macapp/Sources/TimelineView.swift"
check "… tested (Swift): away, nothing however long"      0 'poll: away \(screens asleep or locked\): nothing, however long' cat "$ROOT/macapp/Tests/main.swift"
check "… tested (Swift): a changed questions file is read at once" 0 'a changed questions file is read at once' cat "$ROOT/macapp/Tests/main.swift"
# 3.0.115 (PLAN-FLUTTER D1a): the desktop app reads as the Mac app does
check "the desktop app: the look decides by PollPlan"     0 'PollPlan\.decide\(presence' cat "$ROOT/desktop/lib/src/model.dart"
check "… the tray hides it as only the tray seen"         0 'await _seen\(Presence\.menuBar\); // only the menu bar or the tray is seen' cat "$ROOT/desktop/lib/src/desktop.dart"
check "… on macOS AppKit says who sees it (3.0.120)"      0 'Mac\.listen\(model\.setPresence\);' cat "$ROOT/desktop/lib/src/desktop.dart"
check "… tested (Flutter)"                                0 'the 15-second look: stat on the watched paths, the reads by who can see the app' cat "$ROOT/desktop/test/model_test.dart"
check "… the Mac app's own poll tests, in Dart"           0 'poll: away|away \(screens asleep or locked\): nothing, however long' cat "$ROOT/desktop/test/swift_test.dart"
sort "$E8/execs" | uniq -c | sort -rn | head -n 8 | awk '{ printf "%s %s  ", $2, $1 } END { print "" }'   # what is left, for the next look
rm -rf "$E8"

