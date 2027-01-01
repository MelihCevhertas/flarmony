# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, $T, $CS, $ROOT, $LOGF): 3.0.115, the owner, 17 Dec
# 2026: one Flutter app for macOS, Windows and Linux (claude/PLAN-FLUTTER.md D1a). The Mac app opened its Terminal
# windows itself (.command files); the Windows app cannot, so flarmony opens them: the session and the watchers.
echo "== 3.0.115: a terminal window from the app on every platform: session <p> open, term status|events|log"
W15="$T/e115"; mkdir -p "$W15"
printf '#!/bin/bash\necho "$*" >> "%s/open.log"\n' "$W15" > "$W15/open"; chmod +x "$W15/open"
O15() { env FLARMONY_OPEN="$W15/open" "$@"; }
check "session open: a terminal window with the project's session" 0 '^OPENED qrdump ' O15 "$CS" session qrdump open
check "… start_session.command is what opens"               0 '/rollout/qrdump/start_session\.command$' cat "$W15/open.log"
check "… SESSION-OPEN in the log"                           0 'SESSION-OPEN project=qrdump' tail -n 5 "$LOGF"
check "… not from a mounted view"                           2 'not from a mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" session qrdump open
check "… plain Linux has no window to open: it says so"     2 'could not open a terminal window here' env -u FLARMONY_OPEN FLARMONY_PLATFORM=linux "$CS" session qrdump open
check "… and SESSION-OPEN-FAILED is logged"                 0 'SESSION-OPEN-FAILED project=qrdump' tail -n 5 "$LOGF"
check "… an unknown project: no"                            2 '' O15 "$CS" session nosuch15 open
check "session: its usage names open"                       2 'status\|open\|restart\|stop' O15 "$CS" session qrdump what
check "term status: a window with the live status"          0 '^OPENED status$' O15 "$CS" term status
check "… flarmony status every 15 seconds"                  0 "^while true; do clear; /bin/bash '.*/bin/flarmony' status; sleep 15; done$" cat "$FLARMONY_STATE_DIR/term/status.command"
ok "… a script that runs"                                   '[ -x "$FLARMONY_STATE_DIR/term/status.command" ] && bash -n "$FLARMONY_STATE_DIR/term/status.command"'
check "… opened"                                            0 '/term/status\.command$' tail -n 1 "$W15/open.log"
check "term events: the event log, followed"                0 '^OPENED events$' O15 "$CS" term events
check "… its last 40 lines, then on"                        0 "^exec tail -n 40 -F '.*/events\.log'$" cat "$FLARMONY_STATE_DIR/term/events.command"
printf 'x\n' > "$W15/it's a log.txt"
check "term log: a run's log, followed"                     0 '^OPENED log$' O15 "$CS" term log "$W15/it's a log.txt"
check "… a name with a quote stays one word"                0 "^$W15/it's a log\.txt$" bash -c "sed 's/^exec tail -n 60 -f /printf \"%s\\\\n\" /' '$FLARMONY_STATE_DIR'/term/log-*.command | bash"
check "… no such file: no"                                  2 'no such file' O15 "$CS" term log "$W15/none"
check "… no file named: no"                                 2 'no such file' O15 "$CS" term log
check "term: anything else, its usage"                      2 'usage: flarmony term status\|events\|log' O15 "$CS" term what
check "… not from a mounted view"                           2 'not from a mounted view' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" term status
check "… plain Linux: no window"                            2 'could not open a terminal window here' env -u FLARMONY_OPEN FLARMONY_PLATFORM=linux "$CS" term status
check "help: session open and term"                         0 'term status\|events\|log <file>' "$CS" help
check "snapshot: where the core is (root, conf, home)"     0 "^root\|$ROOT$" bash -c "'$CS' snapshot | sed -n '/^@@flarmony/,/^@@brief/p'"
check "… its conf"                                         0 "^conf\|$FLARMONY_CONF_DIR$" bash -c "'$CS' snapshot | sed -n '/^@@flarmony/,/^@@brief/p'"
check "… its home"                                         0 "^home\|$HOME$" bash -c "'$CS' snapshot | sed -n '/^@@flarmony/,/^@@brief/p'"
check "… on WSL its distribution (the app's Windows paths)" 0 '^wsl\|Ubuntu-26$' bash -c "WSL_DISTRO_NAME=Ubuntu-26 '$CS' snapshot | sed -n '/^@@flarmony/,/^@@brief/p'"
absent "… none elsewhere"                                  '^wsl\|' bash -c "env -u WSL_DISTRO_NAME '$CS' snapshot | sed -n '/^@@flarmony/,/^@@brief/p'"
