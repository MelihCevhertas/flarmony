# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # ok() evals single-quoted conditions (as in run_tests.sh): the names they read look unused
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, cs, at, $T, $CS, $ROOT, $LOGF): 3.0.144, a Mac with
# Codex alone and a project in ~/Documents (a friend's, 1 Jan 2027).
echo "== 3.0.144: a machine with Codex alone, a new user"
reset; S144="$FLARMONY_STATE_DIR"; C144="$FLARMONY_CONF_DIR"; P144="$C144/policy.conf"; cp "$P144" "$T/policy144"; cp "$C144/projects.conf" "$T/projects144"
mkdir -p "$S144/projset" "$S144/reviewer" "$S144/guard"; G144="$HOME/gm/.flarmony-reports"; rm -f "${G144:?}"/*.md "${G144:?}"/queue/*.md
sed -n -e "s|^ROOT=.*|ROOT='$ROOT'|" -e "s|^SELF=.*|SELF='$CS'|" -e '1,/^# -* main$/p' "$CS" > "$T/fl-lib144.sh"
L144() { bash -c ". '$T/fl-lib144.sh'; $1" _ "${2:-}" "${3:-}"; }
set144() { sed -i.bak "s/^$1=.*/$1=$2/" "$P144"; rm -f "$P144.bak"; grep -q "^$1=" "$P144" || echo "$1=$2" >> "$P144"; }

# ---- the language of the questions is the owner's to choose in the app
set144 ASK_LANG English; cs project files gamma > /dev/null
check "language: as policy.conf has it"                         0 '^English$' cs language
check "language tr: the next questions and replies"             0 '^LANGUAGE Turkish: the next' cs language tr
check "… kept above policy.conf"                                0 '^Turkish$' cs language
check "… the app hears it"                                      0 '^owner\|Deniz\|ASK_DENIZ\.md\|Turkish$' cs brief
check "… the projects' own prompts speak it"                    0 'everything Deniz reads in Turkish\)' cat "$C144/rollout/gamma/headless_prompt.txt"
check "… their rules too"                                       0 'options, recommendation\) in Turkish' cat "$C144/rollout/gamma/CLAUDE_section.md"
check "… and the decisions file keeps the name it has"          0 '^DECISIONS_FILE=DECISIONS\.md$' cat "$S144/guard/owner.conf"
check "… LANGUAGE-SET logged"                                   0 'LANGUAGE-SET lang=Turkish projects=[0-9]' cat "$LOGF"
check "… the same again changes nothing"                        0 '^LANGUAGE Turkish \(as before\)' cs language Turkish
check "… a word it does not know"                               2 'usage: flarmony language' cs language de
check "… never a run's"                                         2 "the language is Deniz's setting: a run of gamma never" env FL_P=gamma "$CS" language en
printf 'GUARD=off\nASK_LANG=Turkish\nMAX_ACTIVE=9\n' > "$S144/guard/owner.conf"
check "only the three settings are taken from that file"        0 '^on 2 Turkish$' L144 'echo "$GUARD $MAX_ACTIVE $ASK_LANG"'
rm -f "$S144/guard/owner.conf"
mkdir -p "$T/st144b"; : > "$T/st144b/guard"
check "a setting that cannot be written is not \"set\""         2 'kaydedilemedi|not saved' env FLARMONY_STATE_DIR="$T/st144b" "$CS" language tr
mkdir -p "$T/conf144"; : > "$T/conf144/projects.conf"
new144() { env FLARMONY_CONF_DIR="$T/conf144" FLARMONY_STATE_DIR="$T/st144" FLARMONY_SYSLANG="$1" bash -c ". '$T/fl-lib144.sh'; CONF_DIR='$T/conf144'; mkdir -p \"\$STATE\"; lang_of_machine; echo \"\$ASK_LANG\""; }
check "a new install speaks the machine's language"             0 '^OK    language: Turkish, as on this' new144 tr-TR
rm -rf "$T/st144"; check "… any other: as it is"                0 '^English$' new144 de-DE
rm -rf "$T/st144"; echo 'ASK_LANG=English' > "$T/conf144/policy.conf"
check "… what policy.conf says stands"                          0 '^English$' new144 tr_TR.UTF-8
printf 'LC_CTYPE=x\nLANG=tr_TR.UTF-8\n' > "$T/loc144"
check "the language of a Linux machine, from its locale"        0 '^tr_TR$' env FLARMONY_PLATFORM=linux bash -c ". '$T/fl-lib144.sh'; OWN_LOCALE=\"\$(cat '$T/loc144')\"; plat_lang"

# ---- the limits are those of the tool that does the work
cp "$T/policy144" "$P144"; set144 CODEX_LIMIT_SEC 900; N144="$(date +%s)"
cat > "$T/codex144" <<'FAKE'
#!/bin/bash
[ "${1:-}" = --version ] && { echo "codex-cli 0.180.0"; exit 0; }
[ "${1:-}" = app-server ] || exit 2
echo asked >> "$FAKE_LIMIT_LOG"
while read -r l; do case "$l" in *account/rateLimits/read*) cat "$FAKE_LIMIT_ANSWER" ;; esac; done
FAKE
chmod +x "$T/codex144"; export FAKE_LIMIT_LOG="$T/limit144.log" FAKE_LIMIT_ANSWER="$T/answer144" FLARMONY_CODEX_LIMIT_TRIES=3
OC144="${FLARMONY_CODEX:-}"; export FLARMONY_CODEX="$T/codex144"
said144() { printf '{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":%s,"windowDurationMins":300,"resetsAt":%s},"secondary":{"usedPercent":%s,"windowDurationMins":10080,"resetsAt":%s}}}}\n' "$1" "$((N144 + 9000))" "$2" "$((N144 + 400000))" > "$T/answer144"; rm -f "$S144/codex.limit"; }
said144 42 17; : > "$FAKE_LIMIT_LOG"
check "Claude does the work: the pilot watches Claude's"        0 '^T\|claude\|(no|side)$' cs quota --records
cp "$C144/projects.conf" "$T/pr144"; grep '^gamma' "$T/pr144" > "$C144/projects.conf"
printf 'agent=codex\nreviewer=codex\nrunner=local\n' > "$S144/projset/gamma"
check "Codex does: the pilot watches Codex's"                   0 '^T\|codex\|main$' cs quota --records
check "… its 5 hours"                                           0 "^CW\\|five_hour\\|42\\|$((N144 + 9000))\$" cs quota --records
check "… its week"                                              0 "^CW\\|seven_day\\|17\\|$((N144 + 400000))\$" cs quota --records
ok "… asked once in 15 minutes"                                 '[ "$(grep -c . "$FAKE_LIMIT_LOG")" = 1 ]'
check "… in words"                                              0 '5-hour +42%  resets' cs quota
absent "… not a word of Claude's being off"                     'QUOTA=off' cs quota
check "the brief names the tool"                                0 '^pilot\|normal\|2\|-\|normal\|on\|20\|5\|off\|codex$' cs brief
said144 85 17; L144 'codex_limit 0; :'
check "… the owner's share of its limit is kept"                0 '^stop 2 reserve$' env FLARMONY_NOW="$DAY" bash -c ". '$T/fl-lib144.sh'; sed -i.b -E \"s/^Q.*/Q|\$(now)|\$(now)|-|-/; s/^(W.five_hour.85.).*/\\1\$(( \$(now) + 60 ))/\" \"\$STATE/quota.codex\"; pilot_eval"
said144 85 17; echo '{"id":2,"error":{}}' > "$T/answer144"; L144 'codex_limit 0; :'
check "… when Codex does not say, its last numbers stay"        0 '^CW\|five_hour\|85\|' cs quota --records
check "… and it is said"                                        0 '^CQ\|[1-9][0-9]*\|[0-9]+\|no-answer\|-$' cs quota --records
said144 3 4
check "read now"                                                0 '^CW\|five_hour\|3\|' env FLARMONY_NOW=$((N144 + 120)) "$CS" quota --refresh --records
set144 CODEX_LIMIT_SEC 0; : > "$FAKE_LIMIT_LOG"; rm -f "$S144/codex.limit"; cs quota --records > /dev/null
ok "CODEX_LIMIT_SEC=0: never asked"                             '[ ! -s "$FAKE_LIMIT_LOG" ]'
printf 'agent=agy\nreviewer=codex\nrunner=cloud\n' > "$S144/projset/gamma"
check "a reviewer in the cloud is Claude"                       0 '^claude$' L144 pilot_tool
: > "$C144/projects.conf"; set144 EXECUTOR_DEFAULT codex; set144 REVIEWER_DEFAULT codex
check "no project yet: the tool a new one starts on"            0 '^codex$' L144 pilot_tool
cp "$T/pr144" "$C144/projects.conf"; cp "$T/policy144" "$P144"; rm -f "$S144/projset/gamma"
check "quota on: over policy.conf's off"                        0 '^QUOTA on$' env FLARMONY_CURL=false FLARMONY_SECURITY=false "$CS" quota on
check "… kept"                                                  0 '^QUOTA=on$' cat "$S144/guard/owner.conf"
check "… never a run's"                                         2 'a run of gamma never' env FL_P=gamma "$CS" quota off
rm -f "$S144/guard/owner.conf" "$S144"/quota.*; export FLARMONY_CODEX="$OC144"; [ -n "$OC144" ] || unset FLARMONY_CODEX
unset FAKE_LIMIT_LOG FAKE_LIMIT_ANSWER FLARMONY_CODEX_LIMIT_TRIES

# ---- git: Flarmony's own steps are Flarmony's, and a Codex run may commit
set144 AUTO_SETUP on
I144() { GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 "$@"; }
I144 cs project new ball144 --in "$HOME" > /dev/null
check "a new project: its rules are committed"                  0 'Join Flarmony: its section in CLAUDE\.md$' git -C "$HOME/ball144" log --oneline
check "… its reports folder is kept out of git"                 0 '^/\.flarmony-reports/$' cat "$HOME/ball144/.git/info/exclude"
ok "… nothing is left over"                                     '[ -z "$(git -C "$HOME/ball144" status --porcelain)" ]'
check "… PROJECT-SETUP says it"                                 0 'PROJECT-SETUP project=ball144 .* git=excluded,committed ' cat "$LOGF"
ok "… with no name set for git: the owner's, never in its settings" '! grep -q "user" "$HOME/ball144/.git/config" && git -C "$HOME/ball144" log -1 --format=%ae | grep -q .'
mkdir -p "$HOME/old144/sub"; git -C "$HOME/old144" init -q; printf '# Old\n\nIts own rule.' > "$HOME/old144/CLAUDE.md"; echo x > "$HOME/old144/a"
git -C "$HOME/old144" add -A; git -C "$HOME/old144" -c user.name=x -c user.email=x@x -c commit.gpgsign=false commit -qm one; echo y > "$HOME/old144/b"; git -C "$HOME/old144" add b
cs project add old144 --path "$HOME/old144" > /dev/null
check "a project there already: the section at the end of its CLAUDE.md" 0 '^Its own rule\.$' sed -n 3p "$HOME/old144/CLAUDE.md"
check "… once"                                                  0 '^1$' grep -c '^## Executor scheduling and the heavy-step lock' "$HOME/old144/CLAUDE.md"
check "… that file alone committed"                             0 '^CLAUDE\.md$' git -C "$HOME/old144" show --format= --name-only HEAD
check "… the owner's own work stays as it was"                  0 '^A  b$' git -C "$HOME/old144" status --porcelain
check "… again: nothing to do"                                  0 '^kept,clean$' L144 'project_git_ready old144'
echo "my line" >> "$HOME/old144/CLAUDE.md"
check "… a CLAUDE.md the owner is changing is not committed"    0 '^kept,left$' L144 'project_git_ready old144'
mkdir -p "$HOME/nogit144"; cs project add nogit144 --path "$HOME/nogit144" > /dev/null
ok "a project without git stays without"                        '[ ! -e "$HOME/nogit144/.git" ] && grep -q "PROJECT-SETUP project=nogit144 .* git=none " "$LOGF"'
check "no GitHub: no CI is asked for"                           0 '^-\|-$' L144 'ci_wf_fact ball144'
git -C "$HOME/ball144" remote add origin git@github.com:x/ball.git
check "… with one it is, as before"                             0 '^missing\|\.github/workflows/ci\.yml$' L144 'ci_wf_fact ball144'
check "Codex's profile: git open, its settings and hooks closed" 0 '"/g"="write", "/g/hooks"="read", "/g/config"="read"\}$' L144 'CWP_TMP=1 CWP_GIT=/g codex_write_profile /s /r /c'
printf 'version=x\ngit=ok\n' > "$S144/codex_writescope"
check "… a project's own git folder"                            0 "\"$(cd "$HOME/ball144" && pwd -P)/\\.git\"=\"write\"" L144 'codex_write_args ball144'
check "… and the temp folders"                                  0 '":tmpdir"="write", ":slash_tmp"="write"' L144 'codex_write_args ball144'
printf 'version=x\ngit=no-commit\n' > "$S144/codex_writescope"
absent "… not where this Codex did not hold it"                 '\.git"="write"' L144 'codex_write_args ball144'
git -C "$HOME/old144" worktree add -q "$HOME/wt144" -b wt > /dev/null 2>&1
check "… a worktree: its own git folder and the shared one"     0 '^2$' L144 'codex_git_dirs "$HOME/wt144" | grep -c .'
check "… never one under another project"                       0 '^0$' L144 'codex_git_dirs "$HOME/wt144" "$HOME/old144" | grep -c . || :'
rm -f "$S144/codex_writescope"
ok "Codex starts in a folder without git too"                   'grep -q -- "--skip-git-repo-check" "$ROOT/lib/78-agents.sh" && grep -q -- "--skip-git-repo-check" "$ROOT/lib/80-reviewer-local.sh"'

# ---- a folder macOS keeps from the background job
mkdir -p "$HOME/Documents"; cs project new doc144 --in "$HOME/Documents" > /dev/null; 
rf144() { FLARMONY_REFUSED=doc144 "$CS" "$@"; }   # as the background job, which macOS keeps from that folder
rf144 dispatch > /dev/null 2>&1
rf144 dispatch > /dev/null 2>&1
check "the job may not read it: said, once"                     0 '^1$' grep -c 'FOLDER-REFUSED project=doc144' "$LOGF"
check "… the app is told"                                       0 '^access\|doc144\|[0-9]+$' rf144 brief
ok "… and nothing of it is started or taken for nothing"        'grep -q "^asap=1$" "$S144/reviewer/doc144.local" && ! grep -q "REVIEWER-LOCAL-[A-Z]* project=doc144" "$LOGF"'
rf144 dispatch --app > /dev/null 2>&1
ok "… the app's own dispatch leaves the word standing"          '[ -f "$S144/access/doc144" ]'
cs dispatch --app > /dev/null 2>&1
ok "… and starts what the job could not"                        '[ -f "$S144/access/doc144" ] && grep -q "REVIEWER-LOCAL-[A-Z]* project=doc144" "$LOGF"'
cs dispatch > /dev/null 2>&1
ok "the job may read it again: over"                            '[ ! -f "$S144/access/doc144" ] && grep -q "FOLDER-OPEN project=doc144" "$LOGF"'
ok "any other folder is not looked at"                          '! L144 "folder_refused ball144"'

# ---- what came while the reviewer ran is its next run's at once
W144="$S144/reviewer/gamma"; printf 'agent=claude\nrunner=local\n' > "$S144/projset/gamma"; cs mode gamma headless > /dev/null; printf '# b\n' > "$G144/BACKLOG.md"; : > "$G144/HANDOFF_reviewer.md"
ask144() { printf '# Ask\n\n## Q1 · 2027-01-01 · - · %s\n**Question:** x\n**Options:** -\n**Risk:** medium\n**Answer:** %s\n' "$1" "$2" > "$G144/ASK_DENIZ.md"; }
ask144 open ''; cs reviewer start gamma > /dev/null
check "a run's start notes what waits for it"                   0 '^had=- $' cat "$W144"
ask144 replied 'evet'; touch -t 202701010000 "$G144/ASK_DENIZ.md"; cs reviewer end gamma --accepted - --rejected - "x nothing new" > /dev/null; rm -f "$W144.fire"
L144 'reviewer_fire() { echo "$1" >> "'"$T"'/rf144"; }; review_tend gamma'
ok "an answer given while it ran starts the next one"           '[ "$(cat "$T/rf144")" = gamma ]'
check "… which is written down"                                 0 '^auto_had=Q1 $' cat "$W144.fire"
kv144() { sed -i.b "s/^auto=.*/auto=1/" "$W144.fire"; rm -f "$W144.fire.b"; }; kv144; rm -f "$T/rf144"
L144 'reviewer_fire() { echo "$1" >> "'"$T"'/rf144"; }; review_tend gamma'
ok "… once: not again and again for what a run left"            '[ ! -e "$T/rf144" ]'
printf 'running=1\nstarted=%s\npid=1\n' "$((N144 - 50))" > "$W144.local"; printf 'started=%s\nended=\nhad=- \n' "$((N144 - 40))" > "$W144"
cs _reviewer-local-ended gamma 0
ok "a run that never said its end is over with its process"     'grep -q "^ended=[0-9]" "$W144"'
printf 'running=1\nstarted=%s\npid=1\n' "$((N144 - 50))" > "$W144.local"; printf 'pending=1\nfired=1\n' > "$W144.fire"; L144 'msg_add gamma "neden"' > /dev/null
L144 'reviewer_fire() { echo "$1" >> "'"$T"'/rf144"; }; cmd_reviewer_local_ended gamma 0'
ok "… and a message that came meanwhile starts the next at once" '[ "$(cat "$T/rf144")" = gamma ]'
rm -f "$T/rf144"
check "from a chat's own shell: left to the dispatch"           0 '^next$' env CODEX_SANDBOX=seatbelt bash -c ". '$T/fl-lib144.sh'; reviewer_local_now gamma || echo next"

# ---- the first questions of a new project come at once: its owner is at the screen, the question hours are for later
set144 ASK_WINDOWS '"9 18"'; Y144=1798880400   # 12:00 in Istanbul, between two question hours
yq144() { printf '# Ask\n' > "$HOME/young144/.flarmony-reports/ASK_DENIZ.md"; for q in "$@"; do printf '\n## %s · 2027-01-02 · - · open\n**Question:** x\n**Options:** -\n**Risk:** medium\n**Answer:**\n' "$q" >> "$HOME/young144/.flarmony-reports/ASK_DENIZ.md"; done; }
ya144() { FLARMONY_NOW="$1" L144 'asks_tend young144; asks_full young144 | cut -d"|" -f3,16'; }
mkdir -p "$HOME/young144/.flarmony-reports"; FLARMONY_NOW=$((Y144 - 600)) "$CS" project add young144 --path "$HOME/young144" > /dev/null; yq144 Q1
check "a new project's first question does not wait for 18:00"  0 '^Q1\|-$' ya144 "$Y144"
check "… and is logged as shown"                                0 'ASK-SHOWN project=young144 q=Q1 held=0$' cat "$LOGF"
printf 'Q1=%s\nQ1.held=%s\n' "$Y144" "$((Y144 + 21600))" > "$S144/asks_seen/young144"
check "… one held by an earlier version comes now"              0 '^Q1\|-$' ya144 "$((Y144 + 60))"
echo "x t=$((Y144 + 90)) TASK-DONE project=young144 task=Y1 status=partial took=9" >> "$LOGF"; yq144 Q1 Q2
check "… while no task of it has ended well"                    0 '^Q2\|-$' ya144 "$((Y144 + 120))"
echo "x t=$((Y144 + 150)) TASK-DONE project=young144 task=Y2 status=done took=9" >> "$LOGF"; yq144 Q1 Q2 Q3
check "… after the first that did, they come at their hours"    0 "^Q3\\|$((Y144 + 21600))\$" ya144 "$((Y144 + 180))"
set144 ASK_WINDOWS '""'

# ---- the monthly drill is taken out when it is over: its runs of the day are no "session format may have changed"
H144="$(date +%s)"; printf '%s t=%s RUN-END project=gone144 run=1 rc=0 took=99\n%s t=%s RUN-END project=gamma run=1 rc=0 took=99\n' x "$((H144 - 60))" x "$((H144 - 60))" >> "$LOGF"
absent "a project taken out: its token data is not missed"      '^H\|transcripts:gone144' cs health
check "… one that is there: it is"                              0 '^H\|transcripts:gamma\|' cs health

# ---- what the reviewer asks, and the prompt for a chat
R144="$(cs reviewer prompt ball144)"
ok "a first run: no git step of its own, no git question"       'case "$R144" in *"git commit -m"*|*"info/exclude lacks"*) false ;; *"Never ask Deniz about Flarmony"*) true ;; *) false ;; esac'
ok "… an open question has no made-up option"                   'case "$R144" in *"Kendi sözlerinle yaz"*) false ;; *"gets \"-\" as its Options line"*) true ;; *) false ;; esac'
check "a message is answered in the language it was written in" 0 'in the language Deniz wrote that message in' cs reviewer prompt gamma
check "the prompt for a chat: the project, its owner, the language" 0 'set up and steer the project "gamma"' cs project prompt gamma
check "… Flarmony's command by its path"                        0 "$ROOT/bin/flarmony asks answer --from-chat gamma" cs project prompt gamma
check "… a new project from the start"                          0 "$ROOT/bin/flarmony project new <the name>" cs project prompt
check "… on Windows the chat is beside Linux: through wsl.exe"   0 "wsl\.exe -d Ubuntu-24 -e $ROOT/bin/flarmony asks full gamma" env FLARMONY_PLATFORM=wsl WSL_DISTRO_NAME=Ubuntu-24 "$CS" project prompt gamma
ok "… no placeholder left"                                      '! { cs project prompt gamma; cs project prompt; } | grep -E "<(owner|asklang|askfile|name|path|reports|flarmony|decfile|tzlabel)>"'
check "… a project it does not know"                            2 "unknown project 'nope'" cs project prompt nope

git -C "$HOME/old144" worktree remove --force "$HOME/wt144" > /dev/null 2>&1
for p144 in ball144 old144 nogit144 doc144 young144; do cs project rm "$p144" > /dev/null 2>&1; rm -f "$S144/projset/$p144" "$S144/mode/$p144"; done
rm -rf "${HOME:?}/ball144" "${HOME:?}/old144" "${HOME:?}/nogit144" "${HOME:?}/young144" "${HOME:?}/Documents" "${S144:?}/access"; rm -f "$W144" "$W144.local" "$W144.fire" "$S144/projset/gamma" "${G144:?}"/*.md
cs mode gamma interactive > /dev/null
cp "$T/policy144" "$P144"; cp "$T/projects144" "$C144/projects.conf"; cs project files gamma > /dev/null
