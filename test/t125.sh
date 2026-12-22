# shellcheck shell=bash
# Part of test/run_tests.sh, sourced by it (its check, guard, $HOME): 3.0.125, a script run by its path without ./
# (tool/x.sh, as the shell runs it) is read as ./tool/x.sh was: its text names another project, so the call is refused.
echo "== 3.0.125: tool/x.sh is read as ./tool/x.sh"
mkdir -p "$HOME/gm/tool"; printf 'cat ~/qd/notes.txt\n' > "$HOME/gm/tool/x.sh"; chmod +x "$HOME/gm/tool/x.sh"
check "tool/x.sh: its text is read, another project: blocked" 2 'another project \(qrdump' guard gamma Bash command 'tool/x.sh --all'
check "… as ./tool/x.sh before"                             2 'another project \(qrdump' guard gamma Bash command './tool/x.sh --all'
check "… after an assignment"                               2 'another project \(qrdump' guard gamma Bash command 'CI=1 tool/x.sh'
check "… after cd and &&"                                   2 'another project \(qrdump' guard gamma Bash command 'cd . && tool/x.sh'
check "… in a pipe, after time"                             2 'another project \(qrdump' guard gamma Bash command 'echo y | time tool/x.sh'
check "… quoted"                                            2 'another project \(qrdump' guard gamma Bash command '\"tool/x.sh\"'
check "… exec"                                              2 'another project \(qrdump' guard gamma Bash command 'exec tool/x.sh'
check "the file only named, not run: cat"                   0 '' guard gamma Bash command 'cat tool/x.sh'
check "… git add"                                           0 '' guard gamma Bash command 'git add tool/x.sh && git status'
check "… an argument of another command"                    0 '' guard gamma Bash command 'shellcheck -x tool/x.sh'
printf 'echo ok\n' > "$HOME/gm/tool/x.sh"
check "a script of its own that names nothing outside: allowed" 0 '' guard gamma Bash command 'tool/x.sh'
rm -rf "$HOME/gm/tool"
