# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, cs, at, $DAY, $T, $CS, $ROOT, $LOGF): 3.0.128
# (the owner, 28 Dec: "you say the session has expired and that it ends on 4 January; so it is open, why can it not be
# read?"): the login's earliest end, the limits' old token no alert of the owner's, a sleeping machine not counted, and
# a new login seen at the next dispatch, not up to an hour later.
echo "== 3.0.128: the login's earliest end"
reset; mkdir -p "$FLARMONY_STATE_DIR"; S129="$FLARMONY_STATE_DIR"; W129="$T/w129"; mkdir -p "$W129"
cat > "$W129/claude" <<EOF_CL
#!/bin/sh
case "\$1" in
  --help) printf '  --session-id\n  --settings\nCommands:\n  auth                                  Manage authentication\n' ;;
  auth) if [ "\$3" = --text ]; then cat "$W129/text"; else cat "$W129/json"; fi ;;
esac
EOF_CL
chmod +x "$W129/claude"
CL9() { env FLARMONY_CLAUDE="$W129/claude" FLARMONY_NOW="$DAY" "$@"; }
# DAY is 16 Nov 2026 12:00 Istanbul; the login ends between the 20th and the 23rd
printf '{\n  "loggedIn": true,\n  "loginExpiresAt": "2026-11-23T17:04:11.000Z"\n}\n' > "$W129/json"
printf 'Login method: Claude Max account\nEmail: someone@example.com\nSign-in ends: between 2026-11-20 and 2026-11-23 (2026-11-23T17:04:11.000Z)\n' > "$W129/text"
check "health: from the earliest day, and the last one"     0 '^H\|login\|fail\|Claude girişi 3 gün sonra bitebilir \(2026-11-20, en geç 2026-11-23\): ondan önce claude auth login$' CL9 "$CS" health
check "… in English for an English owner"                   0 '^H\|login\|fail\|the Claude login may end in 3 day\(s\) \(2026-11-20, 2026-11-23 at the latest\): claude auth login before then$' CL9 sh -c "sed 's/^ASK_LANG=.*/ASK_LANG=English/' '$FLARMONY_CONF_DIR/policy.conf' > '$W129/policy.conf'; cp '$FLARMONY_CONF_DIR/projects.conf' '$W129/'; FLARMONY_CONF_DIR='$W129' '$CS' health"
check "doctor: a warning with both days"                    0 '^WARN  claude: logged in, but the login may end in 3 day\(s\) \(2026-11-20, 2026-11-23 at the latest\): claude auth login before then$' sh -c "env FLARMONY_CLAUDE='$W129/claude' FLARMONY_NOW='$DAY' '$CS' doctor; true"
check "the app's tools: until the earliest day"             0 "^M\\|claude\\|Claude Code\\|[^|]+\\|in\\|$(( DAY - 12 * 3600 + 4 * 86400 ))\\|" CL9 "$CS" motors --records
check "flarmony motors: the same day"                       0 'logged in \(the login ends 2026-11-20\)' CL9 "$CS" motors
printf 'Sign-in ends: any day now (2026-11-23T17:04:11.000Z)\n' > "$W129/text"
check "'any day now': now"                                  0 '^H\|login\|fail\|Claude girişi her an bitebilir \(en geç 2026-11-23\): şimdi claude auth login$' CL9 "$CS" health
absent "… not an error: it has not ended"                   'login has ended' sh -c "env FLARMONY_CLAUDE='$W129/claude' FLARMONY_NOW='$DAY' '$CS' doctor; true"
printf 'Login method: Claude Max account\n' > "$W129/text"
check "a Claude Code that names one day (before 2.1.318): as before" 0 '^H\|login\|ok\|ends 2026-11-23$' CL9 "$CS" health
printf 'Sign-in ends: between 2026-12-10 and 2026-12-13 (2026-12-13T17:04:11.000Z)\n' > "$W129/text"
printf '{\n  "loggedIn": true,\n  "loginExpiresAt": "2026-12-13T17:04:11.000Z"\n}\n' > "$W129/json"
check "weeks ahead: ok, the earliest day"                   0 '^H\|login\|ok\|ends 2026-12-10$' CL9 "$CS" health
printf 'Sign-in ends: 2026-12-13\n' > "$W129/text"
check "one day in the text, the last one's: said once"      0 '^H\|login\|ok\|ends 2026-12-13$' CL9 "$CS" health
absent "nothing of the account is kept"                     'someone|Max account' cat "$S129/claude_auth"

echo "== 3.0.128: the limits that could not be read: whose turn it is"
Q129="$(grep '^QUOTA=' "$FLARMONY_CONF_DIR/policy.conf" | tail -n 1)"
printf 'QUOTA=on\n' >> "$FLARMONY_CONF_DIR/policy.conf"
qn() { printf 'Q|%s|%s|%s|max\n' "$1" "$DAY" "$2" > "$S129/quota.now"; }   # qn <last good read> <its error since>
printf '%s\n' "$DAY" > "$S129/dispatch.last"; : > "$LOGF"
qn $(( DAY - 3600 )) network
check "an hour ago: ok"                                     0 '^H\|quota\|ok\|60 min$' at "$DAY" health
qn $(( DAY - 5 * 3600 )) network
check "5 hours awake with no answer: a fail, with why"      0 '^H\|quota\|fail\|network$' at "$DAY" health
printf '%s 14400\n' $(( DAY - 600 )) > "$S129/sleeps"
check "… 4 of them asleep: no fail"                         0 '^H\|quota\|ok\|' at "$DAY" health
rm -f "$S129/sleeps"
qn $(( DAY - 9 * 3600 )) login-expired
{ echo "x t=$(( DAY - 9 * 3600 )) REVIEWER-LOCAL-START project=gamma session=a"; echo "x t=$(( DAY - 5 * 3600 )) QUOTA-FAILED reason=login-expired"; } > "$LOGF"
check "the token is old and Claude Code has not run since: nobody's to do" 0 '^H\|quota\|ok\|token-rests$' at "$DAY" health
at "$DAY" health > "$S129/health"
absent "… no alert for the owner"                           '^att\|orange\|health\|-\|quota' at "$DAY" brief
echo "x t=$(( DAY - 4 * 3600 )) REVIEWER-LOCAL-START project=gamma motor=codex scope=profile" >> "$LOGF"
echo "x t=$(( DAY - 4 * 3600 )) RUN-START project=gamma run=r1 agent=agy guard=on" >> "$LOGF"
check "… a run on Codex or Antigravity does not renew it: the same" 0 '^H\|quota\|ok\|token-rests$' at "$DAY" health
echo "x t=$(( DAY - 600 )) RUN-START project=gamma run=r2 guard=on" >> "$LOGF"
check "… a Claude Code run began 10 minutes ago: still time" 0 '^H\|quota\|ok\|token-rests$' at "$DAY" health
sed -i.bak "s/t=$(( DAY - 600 )) RUN-START/t=$(( DAY - 7200 )) RUN-START/" "$LOGF"; rm -f "$LOGF.bak"
check "… it began 2 hours ago and the token is still old: a fail" 0 '^H\|quota\|fail\|login-expired$' at "$DAY" health
printf '%s 6000\n' $(( DAY - 600 )) > "$S129/sleeps"
check "… 100 minutes of them asleep: still time"            0 '^H\|quota\|ok\|token-rests$' at "$DAY" health
rm -f "$S129/sleeps" "$S129/quota.now"
check "never read: a fail, as before"                       0 '^H\|quota\|fail\|never$' at "$DAY" health
check "flarmony quota says the token, not the login"        0 'the short-lived token that reads them is old; as long as you are logged in' sh -c ". '$ROOT/lib/42-quota.sh'; quota_err_text login-expired"

echo "== 3.0.128: a new login is seen at the next dispatch"
cat > "$W129/sec" <<'EOF_SEC'
#!/bin/bash
cat "$SEC129"
EOF_SEC
cat > "$W129/curl" <<'EOF_CURL'
#!/bin/bash
cat > /dev/null
printf '%s\n200' '{"five_hour":{"utilization":1,"resets_at":"2026-11-16T12:00:00Z"},"seven_day":{"utilization":2,"resets_at":"2026-11-20T09:00:00Z"}}'
EOF_CURL
chmod +x "$W129/sec" "$W129/curl"
OS129="${FLARMONY_SECURITY:-}"; OC129="${FLARMONY_CURL:-}"
export SEC129="$W129/secret" FLARMONY_SECURITY="$W129/sec" FLARMONY_CURL="$W129/curl"
sec129() { printf '{"claudeAiOauth":{"accessToken":"sk-ant-oat01-T129","expiresAt":%s,"subscriptionType":"max"}}\n' "$(( $1 * 1000 ))" > "$SEC129"; }
N9="$(date +%s)"; rm -f "$S129/quota.next" "$S129/health" "$S129/health.due" "$S129/quota.ends"
sec129 $(( N9 + 3600 )); echo "$N9" > "$S129/dispatch.last"
at "$N9" dispatch > /dev/null 2>&1
ok "the first dispatch: the check is written, nothing left due" '[ -s "$S129/health" ] && [ ! -f "$S129/health.due" ]'
echo "H|login|fail|old" > "$S129/health"
at $(( N9 + 330 )) dispatch > /dev/null 2>&1
check "the same token at the next read: the hourly check waits" 0 '^H\|login\|fail\|old$' cat "$S129/health"
sec129 $(( N9 + 30000 ))
at $(( N9 + 660 )) dispatch > /dev/null 2>&1
absent "another token (a new login): checked again in that dispatch" '^H\|login\|fail\|old$' cat "$S129/health"
absent "… only its end is kept, never the token"            'sk-ant' sh -c "cat '$S129'/quota.* '$LOGF'"
# the limits not read on this machine (QUOTA=off): only the login's alert is asked more often, every 10 minutes
printf 'QUOTA=off\n' >> "$FLARMONY_CONF_DIR/policy.conf"
echo "H|login|fail|old" > "$S129/health"
at $(( $(date +%s) + 60 )) dispatch > /dev/null 2>&1
check "QUOTA=off, a minute later: not yet"                  0 '^H\|login\|fail\|old$' cat "$S129/health"
at $(( $(date +%s) + 700 )) dispatch > /dev/null 2>&1
absent "… 11 minutes later: asked again"                    '^H\|login\|fail\|old$' cat "$S129/health"
echo "H|login|ok|old" > "$S129/health"
at $(( $(date +%s) + 700 )) dispatch > /dev/null 2>&1
check "… with no login alert: hourly, as ever"              0 '^H\|login\|ok\|old$' cat "$S129/health"
unset SEC129
if [ -n "$OS129" ]; then export FLARMONY_SECURITY="$OS129"; else unset FLARMONY_SECURITY; fi
if [ -n "$OC129" ]; then export FLARMONY_CURL="$OC129"; else unset FLARMONY_CURL; fi
awk -v q="${Q129:-QUOTA=off}" '/^QUOTA=/ { next } { print } END { print q }' "$FLARMONY_CONF_DIR/policy.conf" > "$W129/p" && cat "$W129/p" > "$FLARMONY_CONF_DIR/policy.conf"

echo "== 3.0.128: the app's words"
D129="$ROOT/desktop/lib/src"
absent "an old token is not called an expired login"        "girişinin süresi dolmuş|Claude Code's login has expired" cat "$D129/words_more.dart"
check "the limits card says it calmly"                      0 'yerel tahmin · sıradaki Claude Code turunda okunur' cat "$D129/overview.dart"
check "the limits' alert says why"                          0 "quotaErrorText\\(detail\\)" cat "$D129/words.dart"
reset
