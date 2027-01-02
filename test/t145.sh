# shellcheck shell=bash
# 3.0.145: a project is shown by the name its owner wrote ("Top Çizimi"); files, commands and the log go by its id.
# Sourced by test/run_tests.sh.
# shellcheck disable=SC2016,SC2034,SC2154
echo "== 3.0.145: a project's name as it was written"
S145="$FLARMONY_STATE_DIR"; C145="$FLARMONY_CONF_DIR"; cp "$C145/projects.conf" "$T/projects145"; mkdir -p "$HOME/w145/Eski İş"
check "a new project: its name as written is kept"              0 '^ADDED top_cizimi$' cs project new top_cizimi --in "$HOME/w145" --title '  Top Çizimi '
ok "… its folder goes by the id"                                '[ -d "$HOME/w145/top_cizimi/.git" ]'
check "… the record's last field"                               0 '^P\|top_cizimi\|2\|[^|]*w145/top_cizimi\|[^|]*\|-\|-\|-\|-\|[^|]*\|Top Çizimi$' cs project list
check "… every other project has none"                          0 '^P\|gamma\|([^|]*\|){7}[^|]*$' cs project list
check "… and the app's snapshot carries it"                     0 '^P\|top_cizimi\|.*\|Top Çizimi$' cs snapshot
check "a folder that is there: the same"                        0 '^ADDED eski_is$' cs project add eski_is --path "$HOME/w145/Eski İş" --title "Eski İş"
check "changed"                                                 0 '^SET eski_is title Eski İş 2$' cs project set eski_is title "Eski İş 2"
check "… logged, without the text"                              0 'PROJECT-SET project=eski_is title=set$' cat "$LOGF"
check "… never by a run"                                        2 "a run of gamma never does" env FL_P=gamma "$CS" project set eski_is title "Başka"
check "another project's name is not taken"                     2 "(top_cizimi)" cs project set eski_is title "Top Çizimi"
check "… nor its id"                                            2 "(top_cizimi)" cs project set eski_is title top_cizimi
check "no | in it"                                              2 "no \| in a name|adda \| olamaz" cs project set eski_is title 'a|b'
check "at most 60 letters, not bytes"                           2 "60" cs project set eski_is title "$(printf 'ç%.0s' $(seq 61))"
check "… 60 of two bytes each are fine"                         0 '^SET eski_is title ç' cs project set eski_is title "$(printf 'ç%.0s' $(seq 60))"
check "two lines are one"                                       0 '^SET eski_is title İki Satır$' cs project set eski_is title "İki
Satır"
check "a refused one adds nothing"                              1 "(top_cizimi)" cs project new yeni145 --in "$HOME/w145" --title "Top Çizimi"
ok "… and leaves no folder"                                     '[ ! -e "$HOME/w145/yeni145" ]'
check "taken back: the id"                                      0 '^SET eski_is title eski_is$' cs project set eski_is title -
check "… in the record too"                                     0 '^P\|eski_is\|([^|]*\|){7}[^|]*$' cs project list
check "the id itself is no other name"                          0 '^P\|top_cizimi\|([^|]*\|){7}[^|]*$' bash -c '"$1" project set top_cizimi title top_cizimi > /dev/null; "$1" project list' _ "$CS"
cs project set top_cizimi title "Eskisi" > /dev/null; cs project rm top_cizimi > /dev/null; rm -rf "${HOME:?}/w145/top_cizimi"; cs project new top_cizimi --in "$HOME/w145" > /dev/null
check "one taken out and added again does not get the old name" 0 '^P\|top_cizimi\|([^|]*\|){7}[^|]*$' cs project list
check "the chat's prompt says how"                              0 '--title "<the name as written>"' cs project prompt
for p145 in top_cizimi eski_is; do cs project rm "$p145" > /dev/null 2>&1; rm -f "$S145/projset/$p145" "$S145/mode/$p145"; done
rm -rf "${HOME:?}/w145"; cp "$T/projects145" "$C145/projects.conf"
