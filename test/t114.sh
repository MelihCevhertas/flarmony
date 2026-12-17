# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, $T, $CS, $ROOT): 3.0.114, the owner, 17 Dec 2026: a
# friend's Mac with Codex alone was told "ERROR claude not found"; "if I installed an old one, does the same command
# update it?"; on the ASUS a new setup left the core at v3.0.111 and the new app's "Add" failed; "picking a folder is silly".
echo "== 3.0.114: Codex alone found by init; a second install run updates; a new project by its name (the owner, 17 Dec 2026)"
W14="$T/e114"; mkdir -p "$W14/bin" "$W14/conf" "$W14/conf2" "$W14/h" "$W14/st"
printf '#!/bin/sh\n[ "$1" = login ] && [ "$2" = status ] && { echo "Logged in using ChatGPT"; exit 0; }\nexit 0\n' > "$W14/bin/codex"
chmod +x "$W14/bin/codex"
I14() { env -u FLARMONY_CLAUDE -u FLARMONY_STATE_DIR HOME="$W14/h" PATH=/usr/bin:/bin FLARMONY_PLATFORM=linux \
  FLARMONY_STATE_DIR="$W14/st" FLARMONY_CODEX="$W14/bin/codex" "$@"; }
I14 env FLARMONY_CONF_DIR="$W14/conf" "$CS" init --no-scheduler --no-agents > "$W14/init.out" 2>&1
check "init, Codex here and no Claude Code, no policy.conf: it writes one" 0 '^OK    policy: .*/e114/conf/policy\.conf \(new projects start on Codex: it is here, Claude Code is not\)$' cat "$W14/init.out"
check "… new projects start on Codex, their reviewer too"  0 '^EXECUTOR_DEFAULT=codex$' grep -x 'EXECUTOR_DEFAULT=codex' "$W14/conf/policy.conf"
check "… (the reviewer)"                                   0 '^REVIEWER_DEFAULT=codex$' grep -x 'REVIEWER_DEFAULT=codex' "$W14/conf/policy.conf"
check "… claude only a note, not a warning"                0 '^INFO  claude not found: no project here needs it \(a new one starts on Codex\)' cat "$W14/init.out"
absent "… no error or warning about Claude Code in doctor" '^(ERROR|WARN)  claude not found' cat "$W14/init.out"
absent "… nothing left to do about Claude Code"            '^- claude not found' cat "$W14/init.out"
printf 'OWNER_NAME=Deniz\n' > "$W14/conf2/policy.conf"
I14 env FLARMONY_CONF_DIR="$W14/conf2" "$CS" init --no-scheduler --no-agents > "$W14/init2.out" 2>&1
check "… a policy.conf that is there: left as it was"       0 '^OWNER_NAME=Deniz$' cat "$W14/conf2/policy.conf"
ok "… (one line, nothing added)"                            '[ "$(wc -l < "$W14/conf2/policy.conf" | tr -d " ")" = 1 ]'
mkdir -p "$W14/conf3"
I14 env FLARMONY_CONF_DIR="$W14/conf3" FLARMONY_CLAUDE="$W14/bin/codex" "$CS" init --no-scheduler --no-agents > /dev/null 2>&1
ok "… Claude Code here too: no policy.conf written"         '[ ! -e "$W14/conf3/policy.conf" ]'
# install.sh a second time: the newest release, as a fast-forward (a repository of its own as GitHub)
if command -v git > /dev/null 2>&1; then
  S14="$W14/src"; mkdir -p "$S14"
  (cd "$ROOT" && tar cf - --exclude=.git --exclude=.next --exclude=.build --exclude=.xfer --exclude='test/.mini.sh' .) | (cd "$S14" && tar xf -)
  (cd "$S14" && git -c init.defaultBranch=main init -q && git add -A && git -c user.name=t -c user.email=t@t commit -q -m one && git tag v1.0.1)
  U14() { env -u FLARMONY_STATE_DIR -u FLARMONY_CONF_DIR HOME="$W14/h2" FLARMONY_PLATFORM=linux FLARMONY_STATE_DIR="$W14/st2" "$@"; }
  U14 bash "$S14/install.sh" --from "$S14" --to "$W14/inst" --no-scheduler --no-agents > "$W14/u1.out" 2>&1
  check "install.sh: the first run clones"                 0 '^OK    repo: .*/e114/inst \(v1\.0\.1\)$' cat "$W14/u1.out"
  (cd "$S14" && echo "# a later release" >> CHANGELOG.md && git -c user.name=t -c user.email=t@t commit -q -am two && git tag v1.0.2)
  U14 bash "$S14/install.sh" --to "$W14/inst" --no-scheduler --no-agents > "$W14/u2.out" 2>&1
  check "install.sh again, a newer release there: updated" 0 '^OK    repo: .*/e114/inst updated, v1\.0\.1 -> v1\.0\.2$' cat "$W14/u2.out"
  check "… then init runs, the newer one"                  0 '^Flarmony .* on linux: .*/e114/inst$' cat "$W14/u2.out"
  U14 bash "$S14/install.sh" --to "$W14/inst" --no-scheduler --no-agents > "$W14/u3.out" 2>&1
  check "… again: the newest already"                      0 '^OK    repo: .*/e114/inst \(v1\.0\.2, the newest\)$' cat "$W14/u3.out"
  echo "# mine" >> "$W14/inst/CHANGELOG.md"
  U14 bash "$S14/install.sh" --to "$W14/inst" --no-scheduler --no-agents > "$W14/u4.out" 2>&1
  check "… a tree with changes of its own: not touched, said" 0 '^WARN  repo: .*/e114/inst \(v1\.0\.2\) has changes of its own: not updated' cat "$W14/u4.out"
  ok "… the change kept"                                    'tail -n 1 "$W14/inst/CHANGELOG.md" | grep -qx "# mine"'
  (cd "$W14/inst" && git checkout -q -- CHANGELOG.md && git remote set-url origin "$W14/no-such-origin")
  U14 bash "$S14/install.sh" --to "$W14/inst" --no-scheduler --no-agents > "$W14/u5.out" 2>&1
  check "… an origin it cannot reach: a warning, it stays at its release" 0 '^WARN  repo: .*/e114/inst not updated, it stays at v1\.0\.2 \(git: .+\)$' cat "$W14/u5.out"
  check "… and init still runs"                            0 '^INIT DONE' cat "$W14/u5.out"
else
  echo "SKIP  install.sh's second run (git not installed)"
fi
# the Windows setup: a second run updates the core in WSL the same way (its own lines, in Turkish or English)
ok "setup-user.sh: an existing ~/flarmony is fast-forwarded"  'grep -q "pull -q --ff-only" "$ROOT/windows/setup/setup-user.sh" && grep -q "güncellendi" "$ROOT/windows/setup/setup-user.sh"'
ok "… over HTTP/1.1 when the first try fails, as its clone"   'grep -q "http.version=HTTP/1.1 -C \"\$HOME/flarmony\" pull" "$ROOT/windows/setup/setup-user.sh"'
# the self-test off macOS: no Swift there, and the self-test is whole without it (update.sh and promote.sh on WSL)
ok "selftest.sh: no xcrun off macOS is skipped, not a failure" 'grep -q "skipped: not macOS (the app is built only there)" "$ROOT/test/selftest.sh"'
# the desktop app: a new project by its name first, as the Mac (flarmony project new)
ok "desktop: \"Yeni proje\" first, then an existing folder"   'grep -q "String kind = .new.;" "$ROOT/desktop/lib/src/add_project.dart" && grep -q "add-kind" "$ROOT/desktop/lib/src/add_project.dart"'
ok "… the model runs flarmony project new"                   'cat "$ROOT"/desktop/lib/src/model*.dart | grep -q "\[.project., .new., name\]"'
