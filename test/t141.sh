# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # ok() evals single-quoted conditions (as in run_tests.sh): the names they read look unused
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, cs, at, $DAY, $T, $CS, $ROOT, $LOGF): 3.0.141, what
# the first part of the hunt for defects found in the core: locks, the heavy lock, tasks, projects, the dispatch job (31 Dec 2026).
echo "== 3.0.141: locks: a chat's view and this machine"
reset; mkdir -p "$FLARMONY_STATE_DIR"; G141="$HOME/gm/.flarmony-reports"; mkdir -p "$G141/queue"; rm -f "$G141/next_prompt.md" "$G141/ASK_DENIZ.md"
sed -n -e "s|^ROOT=.*|ROOT='$ROOT'|" -e "s|^SELF=.*|SELF='$CS'|" -e '1,/^# -* main$/p' "$CS" > "$T/fl-lib141.sh"
L141() { bash -c ". '$T/fl-lib141.sh'; $1" _ "${2:-}" "${3:-}"; }
K141="$FLARMONY_STATE_DIR/k141"
L141 'kv_set "$1" a 1 b "x
y" c 3' "$K141"
check "kv_set: several keys in one write; a line end in a value becomes a space" 0 '^a=1 b=x y c=3 $' sh -c "tr '\n' ' ' < '$K141'"
L141 'kv_set "$1" b 2 d 4' "$K141"
check "… the others stay"                                      0 '^a=1 c=3 b=2 d=4 $' sh -c "tr '\n' ' ' < '$K141'"
ok "… no lock is left"                                         '[ ! -e "$K141.lock" ]'
# a mounted view: a chat sees the machine's files, not its processes, and may not delete there
M141() { FLARMONY_MOUNT_ROOT="$T/mnt141" bash -c ". '$T/fl-lib141.sh'; $1" _ "${2:-}" "${3:-}"; }
mkdir "$K141.lock"; echo 999999 > "$K141.lock/pid"
M141 'FLARMONY_KV_TRIES=3 kv_set "$1" a 9' "$K141" > /dev/null 2>&1
check "a mounted view does not take a lock whose process it cannot see" 0 '^999999$' cat "$K141.lock/pid"
rm -rf "$K141.lock"
# (rm refused: a stand-in rm that says what the mount says)
mkdir -p "$T/norm141"; printf '#!/bin/sh\necho "rm: Operation not permitted" >&2\nexit 1\n' > "$T/norm141/rm"; chmod +x "$T/norm141/rm"
M141n() { PATH="$T/norm141:$PATH" FLARMONY_MOUNT_ROOT="$T/mnt141" bash -c ". '$T/fl-lib141.sh'; $1" _ "${2:-}" "${3:-}"; }
S141="$(date +%s)"
M141n 'kv_set "$1" a 5 && kv_set "$1" a 6 && kv_set "$1" a 7' "$K141" 2> /dev/null; RC141=$?
ok "where nothing may be deleted, three writes in a row go in (it was: the second failed after 20 s)" '[ "$RC141" = 0 ] && [ "$(sed -n s/^a=//p "$K141")" = 7 ] && [ $(( $(date +%s) - S141 )) -lt 15 ]'
ok "… the used locks are renamed out of the way"               '[ "$(ls -d "$K141".lock.gone.* | wc -l | tr -d " ")" = 3 ] && [ ! -e "$K141.lock" ]'
L141 gone_tend
ok "… and the dispatch clears them"                            '! ls -d "$K141".lock.gone.* > /dev/null 2>&1'
# a writer gives back its own lock only
mkdir "$K141.lock"; echo 4242 > "$K141.lock/pid"; L141 'file_unlock "$1"' "$K141"
ok "a lock another writer holds is not given back by this one" '[ -e "$K141.lock/pid" ]'
rm -rf "$K141.lock"
# two find the same dead writer: one reclaims
mkdir "$K141.lock" "$K141.lock.re"; echo 999999 > "$K141.lock/pid"; L141 'lock_reclaim "$1"' "$K141.lock"
ok "one reclaims at a time"                                    '[ -d "$K141.lock" ]'
rmdir "$K141.lock.re"; L141 'lock_reclaim "$1"' "$K141.lock"; ok "… then it is gone"  '[ ! -e "$K141.lock" ] && [ ! -e "$K141.lock.re" ]'
rm -f "$K141"
check "010m is ten minutes; 08m a duration"                    0 '^600 480$' L141 'echo "$(parse_dur 010m) $(parse_dur 08m)"'

echo "== 3.0.141: the heavy lock"
O141="$FLARMONY_STATE_DIR/heavy.lock"
cs acquire gamma A1 build --wait 0 > /dev/null; TZ=UTC touch -t 202601010000 "$O141/owner.txt"
mkdir -p "$T/agents141"; : > "$T/agents141/local.flarmony.dispatch.plist"
SL141() { FLARMONY_PLATFORM=macos FLARMONY_LAUNCHCTL=true FLARMONY_LAUNCH_AGENTS="$T/agents141" L141 "$1"; }
date +%s > "$FLARMONY_STATE_DIR/dispatch.last"; rm -f "$FLARMONY_STATE_DIR/sleeps"
ok "not refreshed for long: stale"                             'SL141 lock_stale'
printf '%s %s\n' "$(date +%s)" "$(( $(date +%s) - 1767225600 - 60 ))" > "$FLARMONY_STATE_DIR/sleeps"
ok "… the machine slept meanwhile: not stale"                  '! SL141 lock_stale'
rm -f "$FLARMONY_STATE_DIR/sleeps" "$FLARMONY_STATE_DIR/dispatch.last"; rm -rf "$O141"
cs acquire gamma A1 build --wait 0 > /dev/null; mkdir "$O141.takeover"; : > "$O141.takeover/.claim"
( sleep 1; rm -rf "$O141.takeover" ) & S141="$(date +%s)"
check "a release waits while a takeover is going on"           0 '^RELEASED$' cs release gamma
ok "… (it did wait)"                                           '[ $(( $(date +%s) - S141 )) -ge 1 ] && [ ! -e "$O141.takeover" ]'
cs acquire gamma A1 build --wait 0 > /dev/null; S141="$(date +%s)"
check "acquire --wait 2s ends after two seconds, not at the next look" 1 '^QUEUED ' cs acquire letswork B1 build --wait 2s
ok "… (it was 30)"                                             '[ $(( $(date +%s) - S141 )) -lt 12 ]'
cs release gamma > /dev/null; rm -rf "$FLARMONY_STATE_DIR/queue"
check "run: an option without its value is said (it looped for ever)" 2 'run: --max needs a value' \
  sh -c "'$CS' run gamma A1 build --max & p=\$!; ( sleep 8; kill -9 \$p ) > /dev/null 2>&1 & wait \$p"
check "acquire, task, resident too"                            0 '^3$' sh -c "{ '$CS' acquire gamma A1 b --wait; '$CS' task start gamma A1 --prio; '$CS' resident add gamma x --until; } 2>&1 | grep -c 'needs a value'"
check "run: what is piped in reaches the command"              0 '^two words$' sh -c "echo 'two words' | '$CS' run gamma A1 imp -- cat 2> /dev/null"
printf 'from a file\n' > "$T/in141"
check "… and a file"                                           0 '^from a file$' sh -c "'$CS' run gamma A1 imp -- cat < '$T/in141' 2> /dev/null"
check "run: the caller's whole locale comes back"              0 '^C\.UTF-8,unset,tr_TR\.UTF-8,unset$' \
  env -u LC_ALL -u LC_COLLATE LANG=C.UTF-8 LC_NUMERIC=tr_TR.UTF-8 "$CS" run gamma A1 loc -- sh -c 'echo "$LANG,${LC_ALL-unset},${LC_NUMERIC-unset},${LC_COLLATE-unset}"'
# a cancelled step: what it started is over before the lock is given back
cat > "$T/deep141.sh" <<DEEP
#!/bin/bash
( trap '' TERM; echo "\$BASHPID" > "$T/deep141.pid"; while :; do sleep 0.2; done ) &
wait
DEEP
rm -f "$T/deep141.pid"
FLARMONY_STOP_SEC=1 "$CS" run gamma A1 deep -- bash "$T/deep141.sh" > /dev/null 2>&1 & P141=$!
i=0; while [ ! -s "$T/deep141.pid" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
kill -TERM "$P141"; wait "$P141"; RC141=$?
ok "a cancelled run: 143, the lock free"                       '[ "$RC141" = 143 ] && [ ! -d "$O141" ]'
ok "… and nothing it started goes on, a deaf grandchild too"   '! ps -o stat= -p "$(cat "$T/deep141.pid")" | grep -v "^Z" | grep -q .'

echo "== 3.0.141: tasks and the dispatch"
rm -rf "$FLARMONY_STATE_DIR/executors" "$FLARMONY_STATE_DIR/tasks"; : > "$LOGF"
cs task start gamma A1 > /dev/null
check "a late end of another task is not this one's"           1 'NOT-RECORDED: gamma is working on A1, not on A0' cs task "done" gamma A0
check "… A1 goes on"                                           0 '^state=working$' cat "$FLARMONY_STATE_DIR/executors/gamma"
check "done, in capitals and with more after it"               0 '^DONE task=A1' cs task "done" gamma A1 --status "Done — Ask Deniz open"
check "… is done"                                              0 ' TASK-DONE project=gamma task=A1 status=done ' cat "$LOGF"
check "said twice"                                             0 '^DONE task=A1 \(already recorded\)$' cs task "done" gamma A1
check "… counted once"                                         0 '^1$' grep -c ' TASK-DONE ' "$LOGF"
check "… another status is another word"                       0 '^DONE task=A1 took' cs task "done" gamma A1 --status blocked
cs halt > /dev/null; check "task start after \"stop everything\"" 1 '^HOLD reason=halt$' cs task start gamma A2; cs resume > /dev/null
cs project set gamma dryrun on > /dev/null; check "… and in a trial mode" 1 '^HOLD reason=dryrun$' cs task start gamma A2; cs project set gamma dryrun off > /dev/null
mkdir "$FLARMONY_STATE_DIR/executors/gamma.lock"; echo $$ > "$FLARMONY_STATE_DIR/executors/gamma.lock/pid"
check "a start that cannot be written is no start"             1 '^HOLD reason=state-not-written$' env FLARMONY_KV_TRIES=2 "$CS" task start gamma A2
absent "… and is not logged"                                   'TASK-START project=gamma task=A2' cat "$LOGF"
rm -rf "$FLARMONY_STATE_DIR/executors/gamma.lock"
printf 'state=working\ntask=X\nsince=%s\n' "$(date +%s)" > "$FLARMONY_STATE_DIR/executors/gamma.tmp.77"
check "half a write left by a crash is no executor at work"    0 '^0$' L141 'count_words "$(busy_list "")"'
rm -f "$FLARMONY_STATE_DIR/executors/gamma.tmp.77"
printf 'state=working\ntask=OLD1\nsince=%s\n' "$(( $(date +%s) - 90000 ))" > "$FLARMONY_STATE_DIR/executors/gamma"
printf '# Task A3 — t\r\n\r\nx\r\n# end of prompt\r\n\r\n' > "$G141/next_prompt.md"
check "a task whose session ended a day ago does not keep its project; a prompt with Windows line ends is whole" 0 '^TAKE ' cs tick gamma
check "… it is recorded as incomplete"                         0 ' TASK-DONE project=gamma task=OLD1 status=incomplete ' cat "$LOGF"
rm -f "$FLARMONY_STATE_DIR/executors/gamma"
# "start now" while the dispatch job starts the same prompt
cs mode gamma headless > /dev/null; mkdir -p "$FLARMONY_STATE_DIR/runs/gamma/starting"; echo $$ > "$FLARMONY_STATE_DIR/runs/gamma/starting/pid"
printf '#!/bin/sh\n[ "$1" = --help ] && { echo "  --settings <file-or-json>"; exit 0; }\necho run >> "%s/runs141"\n' "$T" > "$T/claude141"; chmod +x "$T/claude141"; rm -f "$T/runs141"
check "a prompt that is being started is not started again"    1 'gamma: a run is already going' env FLARMONY_CLAUDE="$T/claude141" "$CS" dispatch --now gamma
sleep 0.5; ok "… claude was not called"                        '[ ! -e "$T/runs141" ] && [ -f "$G141/next_prompt.md" ]'
rm -rf "$FLARMONY_STATE_DIR/runs/gamma"; cs mode gamma interactive > /dev/null; rm -f "$G141/next_prompt.md"
: > "$FLARMONY_STATE_DIR/budget"; check "an empty budget file (a full disk) is not \"normal\"" 0 '^stop$' cs budget
cs budget normal > /dev/null; check "… set again"              0 '^normal$' cs budget
mv "$FLARMONY_CONF_DIR/policy.conf" "$T/policy141"; mkdir "$FLARMONY_CONF_DIR/policy.conf"   # (a folder: root reads any file)
printf '# Task A4 — t\n\nx\n# end of prompt\n' > "$G141/next_prompt.md"
check "a policy that cannot be read: nothing starts"           0 '^PAUSED reason=settings ' cs tick gamma
rmdir "$FLARMONY_CONF_DIR/policy.conf"; mv "$T/policy141" "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$G141/next_prompt.md"

echo "== 3.0.141: things left running, projects"
cs resident add gamma "a/b" --until 1m --stop "true x" > /dev/null
check "a name with a slash in it is kept"                      0 '^gamma a/b ' cs resident list
cs resident add gamma "a/b" --until 2h > /dev/null
check "… longer: its stop command stays"                       0 '^stop=true x$' sh -c "cat '$FLARMONY_STATE_DIR'/residents/gamma__a_b"
check "… another name on the same file is refused"             2 'has the same file as' cs resident add gamma a_b --until 1m
check "… removed"                                              0 '^REMOVED gamma a/b$' cs resident rm gamma a/b
mkdir -p "$T/p141/one" "$T/p141/two/one"; ln -s "$T/p141/one" "$T/p141/link"
( cd "$T/p141/one" && "$CS" project add rel141 --path . > "$T/add141" 2>&1 )
check "project add --path . keeps the whole path"              0 "\| $T/p141/one \|" cat "$FLARMONY_CONF_DIR/projects.conf"
check "a link to a project's folder is that folder"            2 'one inside the other' cs project add lnk141 --path "$T/p141/link"
check "another project's reports folder is refused"            2 'not a plain folder name' cs project add two141 --path "$T/p141/two/one" --reports ../../one/.flarmony-reports
check "a line end in a value too"                              2 'no line end in values' cs project add two141 --path "$T/p141/two/one" --note "a
b"
check "ports: half a range, a range downwards, 0"              0 '^3$' sh -c "for q in 8000- 9000-8000 0; do '$CS' project add two141 --path '$T/p141/two/one' --ports \$q; done 2>&1 | grep -c 'numbers and ranges'"
check "a name that starts with -"                              2 "not - first" cs project add -n --path "$T/p141/two/one"
cs project add two141 --path "$T/p141/two/one" > /dev/null 2>&1
mkdir -p "$T/mnt141/one/.flarmony-reports"; printf '# q\n' > "$T/mnt141/one/.flarmony-reports/ASK_DENIZ.md"
check "two folders of one name: a chat's view writes to neither" 0 'two projects have a folder of this name' M141 'proj_path two141' 
sleep 60 & P141=$!; mkdir -p "$FLARMONY_STATE_DIR/runs/two141"; printf 'pid=%s\nts=x\n' "$P141" > "$FLARMONY_STATE_DIR/runs/two141/current"
check "a project that is running is not removed"               2 'önce durdur|stop it first' cs project rm two141
kill "$P141"; wait "$P141" 2> /dev/null; rm -rf "$FLARMONY_STATE_DIR/runs/two141"
cs acquire two141 A1 build --wait 0 > /dev/null
check "… nor one in a heavy step"                              2 'ağır bir adımda|in a heavy step' cs project rm two141
cs release two141 > /dev/null; check "… then it is"            0 '^REMOVED two141' cs project rm two141
mkdir -p "$T/p141/one/.cc-reports"; printf '# Task C1 — old folder\nStatus: done\n' > "$T/p141/one/.cc-reports/task_C1.md"
check "progress reads the folder the project really has"       0 '^T\|task_C1\.md\|' cs progress rel141
cs project rm rel141 > /dev/null
D141="$FLARMONY_CONF_DIR/rollout/gamma"; cs project files gamma > /dev/null; cp "$D141/prompt_join.md" "$T/join141"
L141 'fill_template() { return 1; }; project_files gamma' > /dev/null 2>&1; RC141=$?
ok "a template that cannot be read: said, and the prompt before stays" '[ "$RC141" != 0 ] && cmp -s "$D141/prompt_join.md" "$T/join141"'
printf 'read <reports>/x\n' > "$T/rp141"
check "a reports folder with & in its name reaches the prompt as it is" 0 '^read R&D#1/x$' L141 'rep_name() { printf "R&D#1"; }; render_prompt gamma "$1"' "$T/rp141"
check "the session script runs in bash too (Windows Terminal starts it so)" 0 '' bash -n "$D141/start_session.command"
absent "… nothing only zsh reads"                              '\$\{=ARGS\}' cat "$D141/start_session.command"
printf 'x t=%s ACQUIRED project=gamma task=A step=b prio=1 waited=7200\n' "$(( DAY - 40 * 86400 ))" > "$LOGF.old"
check "report 8 counts what was rotated out of the log"        0 'gamma +2h00m' at "$DAY" report 8
rm -f "$LOGF.old"

echo "== 3.0.141: the dispatch job"
A141="$T/a&b agents"; mkdir -p "$A141"
MC141() { env FLARMONY_PLATFORM=macos FLARMONY_LAUNCHCTL=true FLARMONY_LAUNCH_AGENTS="$A141" FLARMONY_CLAUDE="$T/claude141" "$@"; }
MC141 "$CS" scheduler install > /dev/null
check "launchd: the job gets the folders this install uses"    0 "<string>$FLARMONY_STATE_DIR</string>" cat "$A141/local.flarmony.dispatch.plist"
check "… it is current"                                        0 '^P\|scheduler\|launchd\|current$' MC141 "$CS" platform
printf 'DISPATCH_SEC=300\n' >> "$FLARMONY_CONF_DIR/policy.conf"
check "… not after another interval was set"                   0 '^P\|scheduler\|launchd\|outdated$' MC141 "$CS" platform
sed -i.bak '/^DISPATCH_SEC=300$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"
sed -i.bak "s|$CS|/elsewhere/bin/flarmony|" "$A141/local.flarmony.dispatch.plist"
check "… nor when it starts another folder's flarmony"         0 '^P\|scheduler\|launchd\|outdated$' MC141 "$CS" platform
check "a & in a path is written as XML wants it"               0 '^/x&amp;y /x&y$' bash -c ". '$ROOT/lib/05-platform-macos.sh'; echo \"\$(xml_esc '/x&y') \$(xml_esc '/x&y' | xml_unesc)\""
check "a space in the path stays one word in a unit"           0 '^"/a b/100%%/flarmony" /a/flarmony$' bash -c ". '$ROOT/lib/06-platform-linux.sh'; echo \"\$(unit_arg '/a b/100%/flarmony') \$(unit_arg /a/flarmony)\""
W141() { bash -c "WSL_DISTRO_NAME=\"\$2\"; clean() { printf '%s' \"\$1\" | tr -c 'A-Za-z0-9._:/@+-' '-'; }; . '$ROOT/lib/07-platform-wsl.sh'; $1" _ x "${2:-Ubuntu}" "${3:-}"; }
check "each Windows distribution its own launcher"             0 '^flarmony-dispatch\.vbs flarmony-dispatch-Debian\.vbs$' bash -c "$(declare -f W141); ROOT='$ROOT'; echo \"\$(W141 wsl_vbs) \$(W141 wsl_vbs Debian)\""
check "a Windows folder of this distribution"                  0 '^/home/a b/x$' W141 'wsl_unc "$3"' Ubuntu '\\wsl.localhost\ubuntu\home\a b\x'
check "… of another one is not this one's"                     1 '^$' W141 'wsl_unc "$3"' Ubuntu '\\wsl.localhost\Debian\home\ubuntu\x'
printf '#!/bin/sh\ncase "$*" in *XML*) printf "<Settings><Enabled>false</Enabled></Settings>" ;; *) printf "Durum:  Devre Disi\\r\\n" ;; esac\n' > "$T/st141"; chmod +x "$T/st141"
check "a task disabled on a Windows that speaks Turkish: not running" 1 '' env FLARMONY_SCHTASKS="$T/st141" bash -c ". '$ROOT/lib/07-platform-wsl.sh'; wsl_task_active"
printf '/opt/x y/bin\n' > "$T/px141"; mkdir -p "$FLARMONY_STATE_DIR/guard"; cp "$T/px141" "$FLARMONY_STATE_DIR/guard/path.extra"
check "an interpreter's folder with a space in it is on the PATH" 0 ':/opt/x y/bin$' L141 'echo "$PATH"'
rm -f "$FLARMONY_STATE_DIR/guard/path.extra"
