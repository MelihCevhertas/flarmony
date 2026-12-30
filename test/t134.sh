# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, $ROOT, $T, $CS): 3.0.134 (the owner, 30 Dec: the public
# repository moved to github.com/letsworktr/flarmony).
echo "== 3.0.134: the public repository's new address"
RM134="$ROOT/docs/public/README.md"; [ -f "$RM134" ] || RM134="$ROOT/README.md"
NEW134="$(sed -n 's/^from="\([^"]*\)".*/\1/p' "$ROOT/install.sh")"; WAS134="$(sed -n 's/^was="\([^"]*\)".*/\1/p' "$ROOT/install.sh")"
ok "install.sh clones from the new address"                 '[ "$NEW134" = https://github.com/letsworktr/flarmony.git ]'
ok "… and knows the one before it"                          '[ -n "$WAS134" ] && [ "$WAS134" != "$NEW134" ]'
O134="${WAS134#https://github.com/}"; O134="${O134%.git}"
absent "the README, the Windows setup: not the old one"    "$O134" cat "$RM134" "$ROOT/windows/setup/setup-user.sh"
ok "the README's commands and links are the new one's"      '[ "$(grep -c "letsworktr/flarmony" "$RM134")" -ge 6 ]'
ok "the Windows setup's too, its network check from the same variable" 'grep -q "^REPO_URL=.*github.com/letsworktr/flarmony}" "$ROOT/windows/setup/setup-user.sh" && grep -q "\"\$REPO_URL.git/info/refs" "$ROOT/windows/setup/setup-user.sh"'
if command -v git > /dev/null 2>&1; then
  O134="$T/o134"; rm -rf "$O134"; mkdir -p "$O134/inst"; (cd "$O134/inst" && git init -q && git remote add origin "$WAS134")
  o134() { git -C "$O134/inst" config --get remote.origin.url; }
  absent "an install from the old address: doctor asks no backup of it" 'backup:' env FLARMONY_BACKUP_ROOT="$O134/inst" "$CS" doctor
  check "init moves it to the new address, and says so"     0 '^OK    repo: Flarmony.s public repository moved; updates come from https://github\.com/letsworktr/flarmony\.git$' env FLARMONY_BACKUP_ROOT="$O134/inst" "$CS" init --no-scheduler --no-agents
  check "… its origin"                                      0 '^https://github\.com/letsworktr/flarmony\.git$' o134
  absent "… once"                                           'public repository moved' env FLARMONY_BACKUP_ROOT="$O134/inst" "$CS" init --no-scheduler --no-agents
  git -C "$O134/inst" remote set-url origin https://github.com/someone/flarmony.git
  absent "a repository of one's own stays"                  'public repository moved' env FLARMONY_BACKUP_ROOT="$O134/inst" "$CS" init --no-scheduler --no-agents
  check "… its origin"                                      0 '^https://github\.com/someone/flarmony\.git$' o134
  rm -rf "$O134"
fi
