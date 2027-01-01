# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # ok() evals single-quoted conditions (as in run_tests.sh): the names they read look unused
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, cs, at, $T, $CS, $ROOT, $LOGF): 3.0.142, Codex's
# limits are the owner's: a whole reading and an audit by Codex start only with room to spare in them.
echo "== 3.0.142: Codex's limits are the owner's"
reset; mkdir -p "$FLARMONY_STATE_DIR/audit" "$FLARMONY_STATE_DIR/projset" "$HOME/gm/.flarmony-reports"
sed -n -e "s|^ROOT=.*|ROOT='$ROOT'|" -e "s|^SELF=.*|SELF='$CS'|" -e '1,/^# -* main$/p' "$CS" > "$T/fl-lib142.sh"
L142() { bash -c ". '$T/fl-lib142.sh'; $1" _ "${2:-}"; }
S142="$FLARMONY_STATE_DIR"; A142="$S142/appraise"; N142="$(date +%s)"; H142=$((N142 + 9000)); K142=$((N142 + 400000))
P142="$FLARMONY_CONF_DIR/policy.conf"; cp "$P142" "$T/policy142"
sed -e 's/^CODEX_READ_FREE_5H=0/CODEX_READ_FREE_5H=70/' -e 's/^CODEX_READ_FREE_WEEK=0/CODEX_READ_FREE_WEEK=50/' -e 's/^CODEX_AUDIT_FREE=0/CODEX_AUDIT_FREE=20/' "$T/policy142" > "$P142"
# a Codex whose app-server answers as 0.180 does (seen on the owner's Mac, 31 Dec 2026), and whose exec reads
cat > "$T/codex142" <<'FAKE'
#!/bin/bash
[ "${1:-}" = --version ] && { echo "codex-cli 0.180.0"; exit 0; }
if [ "${1:-}" = app-server ]; then
  echo asked >> "$FAKE_LIMIT_LOG"
  [ -n "${FAKE_LIMIT_OLD:-}" ] && { echo "error: unrecognized subcommand" >&2; exit 2; }
  while read -r l; do
    case "$l" in
      *'"initialize"'*) echo '{"id":1,"result":{"userAgent":"x"}}'; echo '{"method":"account/updated","params":{"planType":"plus"}}' ;;
      *account/rateLimits/read*) [ -n "${FAKE_LIMIT_HANG:-}" ] || cat "$FAKE_LIMIT_ANSWER" ;;
    esac
  done
  [ -z "${FAKE_LIMIT_DEAF:-}" ] || exec sleep 60
  exit 0
fi
[ "${1:-}" = exec ] || exit 2
out=""; for a in "$@"; do [ "$prev" = -o ] && out="$a"; prev="$a"; done
printf '## Defects\n\nD1 (P2) `lib/10-core.sh:3`\n\n## Read\n- all\n' > "$out"
FAKE
chmod +x "$T/codex142"
export FLARMONY_CODEX="$T/codex142" FAKE_LIMIT_LOG="$T/limit142.log" FAKE_LIMIT_ANSWER="$T/answer142" FLARMONY_RUN_SHELL=bash FLARMONY_CODEX_LIMIT_TRIES=3
said142() {  # said142 <5 hours used> <week used>: what Codex answers from now on
  printf '{"id":2,"result":{"ordinaryUsageAllowed":true,"rateLimits":{"limitId":"codex","limitName":null,"primary":{"usedPercent":%s,"windowDurationMins":300,"resetsAt":%s},"secondary":{"usedPercent":%s,"windowDurationMins":10080,"resetsAt":%s},"credits":{"balance":"0"},"planType":"plus"},"rateLimitsByLimitId":{"codex":{"primary":{"usedPercent":1,"windowDurationMins":300,"resetsAt":1},"secondary":{"usedPercent":2,"windowDurationMins":10080,"resetsAt":2}}},"accountId":"x"}}\n' "$1" "$H142" "$2" "$K142" > "$T/answer142"
  rm -f "$S142/codex.limit"
}
asked142() { grep -c . "$FAKE_LIMIT_LOG" 2> /dev/null; }

# the answer
said142 100 86
check "Codex's answer: 5 hours, week, their resets"            0 "^100 $H142 86 $K142\$" L142 'codex_limit_parse "$1"' "$T/answer142"
printf '{"id":2,"result":{"rateLimits":{"primary":{"resetsAt":77,"windowDurationMins":10080,"usedPercent":12.6},"secondary":null}}}\n' > "$T/a142"
check "… a plan with the week alone: named by its length"      0 '^- - 13 77$' L142 'codex_limit_parse "$1"' "$T/a142"
printf '{"id":2,"error":{"code":-32600,"message":"chatgpt authentication required"}}\n' > "$T/a142"
check "… an error is no answer"                                1 '^$' L142 'codex_limit_parse "$1"' "$T/a142"
: > "$FAKE_LIMIT_LOG"
check "asked of Codex itself, kept"                            0 "^0 100 86\$" L142 'codex_limit 60; echo "$? $CL_H $CL_W"'
L142 'codex_limit 60'
ok "… a minute old it is not asked again"                      '[ "$(asked142)" = 1 ]'
S0142=$(date +%s); rm -f "$S142/codex.limit"
check "… one that never answers: stopped, not said"            0 '^1 ::$' env FAKE_LIMIT_HANG=1 FAKE_LIMIT_DEAF=1 bash -c ". '$T/fl-lib142.sh'; codex_limit 60; echo \"\$? :\$CL_H:\""
ok "… in seconds"                                              '[ $(( $(date +%s) - S0142 )) -lt 20 ]'
: > "$FAKE_LIMIT_LOG"
L142 'codex_limit 60'
ok "… nor asked at every dispatch"                             '[ "$(asked142)" = 0 ]'
FLARMONY_NOW=$((N142 + 2000)) L142 'codex_limit 60'
ok "… half an hour later it is"                                '[ "$(asked142)" = 1 ]'
said142 100 86; L142 'codex_limit 60'; : > "$FAKE_LIMIT_LOG"
FLARMONY_NOW=$((H142 + 5)) L142 'codex_limit 90000'
ok "… and when the window it speaks of is over"                '[ "$(asked142)" = 1 ]'

# whole readings (a project's appraisal wants a repository)
G142=""; [ -e "$HOME/gm/.git" ] || { G142=1; git -C "$HOME/gm" init -q; }
git -C "$HOME/gm" rev-parse -q --verify HEAD > /dev/null 2>&1 || git -C "$HOME/gm" -c user.name=x -c user.email=x@x commit -q --allow-empty -m one
W142() { local i=0; while [ "$i" -lt 100 ] && [ -f "$A142/current" ]; do sleep 0.2; i=$((i + 1)); done; }
again142() { rm -rf "$A142" "$S142/codex.limit"; mkdir -p "$A142/gamma"; printf 'id=ap2\nmodel=\nafter=\nvia=app\n' > "$A142/gamma/request"; : > "$LOGF"; : > "$FAKE_LIMIT_LOG"; }
again142; said142 100 86
L142 appraise_tend; L142 appraise_tend
check "Codex's limits used up: a reading waits, said"          0 "APPRAISE-WAIT id=ap2 project=gamma reason=room five=100 week=86 until=$K142\$" cat "$LOGF"
ok "… once, asked once"                                        '[ "$(grep -c APPRAISE-WAIT "$LOGF")" = 1 ] && [ "$(asked142)" = 1 ]'
ok "… it is not started, its request stays"                    '[ -f "$A142/gamma/request" ] && [ ! -f "$A142/current" ] && ! grep -q APPRAISE-START "$LOGF"'
printf 'ap2\n' > "$A142/gamma/last"
check "… its status says what it waits for, and until when"    0 "^WAITING ap2 \(for room in Codex's limits: 100% of the 5 hours and 86% of the week are used; the limit in the way opens [0-9.]+ [0-9:]+ Istanbul\)" cs appraise status --project gamma
again142; said142 31 10; L142 appraise_tend
check "31% of the 5 hours used, 70% must be free: it waits"    0 "reason=room five=31 week=10 until=$H142\$" cat "$LOGF"
again142; said142 5 51; L142 appraise_tend
check "… 51% of the week, 50% must be free: too"               0 "reason=room five=5 week=51 until=$K142\$" cat "$LOGF"
FLARMONY_NOW=$((N142 + 1900)) L142 appraise_tend
ok "… half an hour later it looks again, says nothing new"     '[ "$(asked142)" = 2 ] && [ "$(grep -c APPRAISE-WAIT "$LOGF")" = 1 ]'
again142; said142 30 50; L142 appraise_tend; W142
check "room in both: it starts"                                0 'APPRAISE-START id=ap2 project=gamma ' cat "$LOGF"
ok "… and what it used is asked again before the next"         '[ ! -f "$S142/codex.limit" ]'
# Codex does not say (a version without the interface, an API key): one in 5 hours
again142; export FAKE_LIMIT_OLD=1; L142 appraise_tend; W142
check "Codex does not say: the first reading starts"           0 'APPRAISE-START id=ap2 project=gamma ' cat "$LOGF"
printf 'id=ap3\nmodel=\nafter=\nvia=app\n' > "$A142/gamma/request"; L142 appraise_tend
check "… the next one 5 hours later"                           0 'APPRAISE-WAIT id=ap3 project=gamma reason=room five=- week=- until=[0-9]+$' cat "$LOGF"
unset FAKE_LIMIT_OLD
cp "$T/policy142" "$P142"; again142; said142 100 100; L142 appraise_tend; W142
ok "0 0 in policy.conf: as before 3.0.142, never asked"        'grep -q "APPRAISE-START id=ap2" "$LOGF" && [ "$(asked142)" = 0 ]'

# a task's audit
sed -e 's/^CODEX_AUDIT_FREE=0/CODEX_AUDIT_FREE=20/' -e 's/^AUDIT_AI=off/AUDIT_AI=on/' "$T/policy142" > "$P142"; rm -rf "$A142"
cs project set gamma auditor codex > /dev/null; : > "$LOGF"
printf 'x t=%s AUDIT-PICK project=gamma task=L1 week=1 pct=100\n' "$((N142 - 90000))" >> "$LOGF"
said142 10 86; L142 audit_tend; L142 audit_tend
check "86% of the week used: a task's audit waits, said"       0 "AUDIT-WAIT project=gamma task=L1 auditor=codex reason=room five=10 week=86 until=$K142\$" cat "$LOGF"
ok "… once; it is not started"                                 '[ "$(grep -c AUDIT-WAIT "$LOGF")" = 1 ] && ! grep -q AUDIT-START "$LOGF"'
check "… the pick stays queued"                                0 '^gamma\|L1\|-\|-\|queued\|-\|codex\|' cs rate status
said142 10 80; L142 audit_tend
check "80%: 20 is free, it starts"                             0 'AUDIT-START project=gamma task=L1 auditor=codex' cat "$LOGF"
sleep 1; rm -rf "$S142/audit/current" "$HOME/gm/.flarmony-reports/denetim"

# the settings
check "the example settings name the three"                    0 '^3$' sh -c "grep -cE '^#CODEX_(READ_FREE_5H=70|READ_FREE_WEEK=50|AUDIT_FREE=20)' '$( [ -d "$ROOT/docs/public" ] && echo "$ROOT/docs/public/policy.conf.example" || echo "$ROOT/policy.conf.example")'"
mkdir -p "$T/conf142"; sed 's/^CODEX_AUDIT_FREE=0/CODEX_AUDIT_FREE=120/' "$T/policy142" > "$T/conf142/policy.conf"
check "… more than 100% is an error"                           0 'CODEX_AUDIT_FREE must be 0 to 100' L142 'config_errors "$1"' "$T/conf142/policy.conf"

# a file of the owner's with ".gone." in its name is not cleared
mkdir -p "$HOME/gm/.flarmony-reports"; : > "$HOME/gm/.flarmony-reports/what.gone.md"; : > "$HOME/gm/.flarmony-reports/x.lock.gone.12.34"; rm -f "$S142/gone.last"
L142 gone_tend
ok "only what Flarmony renamed away is cleared"                '[ -f "$HOME/gm/.flarmony-reports/what.gone.md" ] && [ ! -f "$HOME/gm/.flarmony-reports/x.lock.gone.12.34" ]'
rm -f "$HOME/gm/.flarmony-reports/what.gone.md"; [ -z "$G142" ] || rm -rf "$HOME/gm/.git"
cp "$T/policy142" "$P142"; unset FLARMONY_CODEX FAKE_LIMIT_LOG FAKE_LIMIT_ANSWER FLARMONY_CODEX_LIMIT_TRIES FLARMONY_RUN_SHELL
