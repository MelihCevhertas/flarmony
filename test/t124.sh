# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, $ROOT): 3.0.124, Windows: Flarmony-Setup.exe on the
# GitHub Release beside the Mac app, the app saying when it is older than its Flarmony; the public tree's app analysed.
echo "== 3.0.124: the Windows setup on the GitHub Release; the public tree's Flutter analysis"
W24="$ROOT/.github/workflows/desktop.yml"
ok "CI: the release waits for the Windows setup alone (the Mac app comes from a Mac, 3.0.129)" 'grep -q "needs: \[setup\]" "$W24" && ! grep -q "needs:.*macos" "$W24" && grep -q "if: \${{ !cancelled() && startsWith(github.ref, .refs/tags/v.)" "$W24"'
ok "… Flarmony-Setup.exe with its SHA-256 on it"           'grep -q "sha256sum Flarmony-Setup.exe > Flarmony-Setup.exe.sha256" "$W24" && grep -q "gh release upload \"\$t\" --clobber \"\$RUNNER_TEMP/win/Flarmony-Setup.exe\"" "$W24"'
ok "… not built: said, the job fails" 'grep -q "::error::not built, not on the release:" "$W24"'
ok "… the Mac app is analysed as on the other systems before it is built" 'grep -q "run: flutter pub get && flutter analyze --no-fatal-infos" "$W24"'
# the run of the release script itself, with a stand-in gh: what is there goes up, what is missing is said
R24="$T/r124"; rm -rf "$R24"; mkdir -p "$R24/bin" "$R24/win" "$R24/repo"
printf '## 3.0.124 — 19 December 2026\nthe notes\n\n## 3.0.123 — x\nold\n' > "$R24/repo/CHANGELOG.md"
printf '#!/bin/sh\necho "gh $*" >> "%s/gh.calls"\ncase "$1 $2" in "release view") [ -f "%s/made" ] ;; "release create") : > "%s/made" ;; esac\n' "$R24" "$R24" "$R24" > "$R24/bin/gh"; printf '#!/bin/sh\necho "0000  $1"\n' > "$R24/bin/sha256sum"; chmod +x "$R24/bin/gh" "$R24/bin/sha256sum"
awk '/- name: The release$/ { on = 1; next } on && /^        run: \|$/ { body = 1; next } body && /^          / { sub(/^          /, ""); print; next } body { exit }' "$W24" > "$R24/release.sh"
check "the release script without the setup: said, nothing made" 1 '^::error::not built, not on the release: Flarmony-Setup\.exe$' env PATH="$R24/bin:$PATH" GITHUB_REF_NAME=v3.0.124 RUNNER_TEMP="$R24" sh -c "cd '$R24/repo' && bash '$R24/release.sh'"
ok "… no release for it"                                    '[ ! -f "$R24/gh.calls" ]'
echo exe > "$R24/win/Flarmony-Setup.exe"; : > "$R24/gh.calls"
check "with it: it goes up"                                 0 '' env PATH="$R24/bin:$PATH" GITHUB_REF_NAME=v3.0.124 RUNNER_TEMP="$R24" sh -c "cd '$R24/repo' && bash '$R24/release.sh'"
ok "… the release made with this release's notes, the setup with its SHA-256" 'grep -q "^gh release create v3.0.124 --verify-tag --title Flarmony 3.0.124 --notes-file $R24/notes.md$" "$R24/gh.calls" && grep -qx "the notes" "$R24/notes.md" && ! grep -q old "$R24/notes.md" && grep -q "^gh release upload v3.0.124 --clobber $R24/win/Flarmony-Setup.exe $R24/win/Flarmony-Setup.exe.sha256$" "$R24/gh.calls" && grep -q " Flarmony-Setup.exe$" "$R24/win/Flarmony-Setup.exe.sha256"' "$R24/gh.calls"
: > "$R24/gh.calls"
check "… again: the release is not made twice"              0 '' env PATH="$R24/bin:$PATH" GITHUB_REF_NAME=v3.0.124 RUNNER_TEMP="$R24" sh -c "cd '$R24/repo' && bash '$R24/release.sh'"
ok "… only the file again"                                  '! grep -q "release create" "$R24/gh.calls" && grep -q "release upload" "$R24/gh.calls"' "$R24/gh.calls"
rm -rf "$R24"
# the app on Windows: older than its Flarmony, it says so and links the newest setup
# shellcheck disable=SC2034  # read by the ok() conditions
SP24="$ROOT/desktop/lib/src/settings_page.dart"
ok "settings: on Windows and Linux, an app older than Flarmony says how the new one comes" 'grep -q "if (!Platform.isMacOS && appBehindText(appBuildVersion, m.version, windows: Platform.isWindows) != null)" "$SP24" && grep -q "the link is in the README" "$SP24"'
RM24="$ROOT/docs/public/README.md"; [ -f "$RM24" ] || RM24="$ROOT/README.md"
ok "README: the setup's download link on the Release"      'grep -q "releases/latest/download/Flarmony-Setup.exe" "$RM24"'
# the public tree's app: analysed by the Mac's self-test too, and no import that only the owner's own test used
[ -d "$ROOT/docs/public" ] || absent "the public tree's settings_test imports no cli.dart (v3.0.119-v3.0.121's CI stopped there)" 'src/cli\.dart' cat "$ROOT/desktop/test/settings_test.dart"
