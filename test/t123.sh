# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, $T, $ROOT, $CS, $LOGF): 3.0.123, Flarmony.app
# from the GitHub Release on a Mac without Flutter (claude/PLAN-FLUTTER.md D4): desktop/fetch-macos.sh, build-macos.sh's
# way there, the dispatch waiting for a release whose CI has not put the app on it yet, the CI's macOS job.
echo "== 3.0.123: Flarmony.app from the GitHub Release (desktop/fetch-macos.sh)"
reset; mkdir -p "$FLARMONY_STATE_DIR"
V23="$(sed -n 's/^VERSION=//p' "$CS" | head -n 1)"
if [ "$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null)" = "$(cd "$ROOT" && pwd -P)" ]; then R23="$(git -C "$ROOT" rev-parse --short=10 HEAD)"
else R23="$(head -n 1 "$ROOT/.sha" 2>/dev/null)"; fi
F23="$T/f123"; rm -rf "$F23"; mkdir -p "$F23/bin" "$F23/rel/v$V23" "$F23/none"
# a stand-in pgrep, pkill and open: on the owner's Mac the real ones would quit and open their running app
printf '#!/bin/sh\n[ -f "%s/run" ]\n' "$F23" > "$F23/bin/pgrep"; printf '#!/bin/sh\nexit 0\n' > "$F23/bin/pkill"
printf '#!/bin/sh\necho "$*" >> "%s/open.calls"; : > "%s/run"\n' "$F23" "$F23" > "$F23/bin/open"; chmod +x "$F23/bin/"*
rel23() {  # rel23 <version> <commit> [ui] [id]: the release's zip as the CI makes it, and its SHA-256
  local d="$F23/mk"; rm -rf "$d"; mkdir -p "$d/Flarmony.app/Contents/MacOS"
  printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n\t<key>CFBundleIdentifier</key>\n\t<string>%s</string>\n\t<key>CFBundleShortVersionString</key>\n\t<string>%s</string>\n\t<key>FlarmonyCommit</key>\n\t<string>%s</string>\n\t<key>FlarmonyUI</key>\n\t<string>%s</string>\n</dict>\n</plist>\n' \
    "${4:-com.letsworktr.flarmony}" "$1" "$2" "${3:-flutter}" > "$d/Flarmony.app/Contents/Info.plist"
  printf '#!/bin/sh\n' > "$d/Flarmony.app/Contents/MacOS/Flarmony"
  rm -f "$F23/rel/v$V23/Flarmony-macos.zip"
  (cd "$d" && zip -qr "$F23/rel/v$V23/Flarmony-macos.zip" Flarmony.app)
  (cd "$F23/rel/v$V23" && { if command -v shasum > /dev/null 2>&1; then shasum -a 256 Flarmony-macos.zip; else sha256sum Flarmony-macos.zip; fi; } > Flarmony-macos.zip.sha256)
}
FE() { env PATH="$F23/bin:$PATH" FLARMONY_BUILD_OS=Darwin FLARMONY_RELEASE_URL="file://$F23/rel" bash "$ROOT/desktop/fetch-macos.sh" "$@"; }
rel23 "$V23" "$R23"
check "fetch-macos.sh --out: the release's app, its SHA-256 checked" 0 "^fetched: $F23/o1/Flarmony\\.app \\($V23, $R23\\)$" FE --out "$F23/o1"
ok "… Flarmony.app with its Info.plist"                    'grep -q "<string>$V23</string>" "$F23/o1/Flarmony.app/Contents/Info.plist"'
check "… says whether it carries the quarantine mark"      0 "^fetched: $V23 \\($R23\\), SHA-256 [0-9a-f]{64}, quarantine: (none|present)$" FE --out "$F23/o1"
check "--install: put in through install-app.sh, opened with --open" 0 "^updated: $F23/apps/Flarmony\\.app \\($V23, $R23" FE --install "$F23/apps" --open
ok "… in place, opened once"                               '[ -f "$F23/apps/Flarmony.app/Contents/Info.plist" ] && grep -qx "$F23/apps/Flarmony.app" "$F23/open.calls"'
rm -f "$F23/run"
printf '%s  Flarmony-macos.zip\n' 0000000000000000000000000000000000000000000000000000000000000000 > "$F23/rel/v$V23/Flarmony-macos.zip.sha256"
check "a zip that is not the one the release names: refused" 1 '^error: SHA-256: the zip is [0-9a-f]{64}, the release says 0{64}$' FE --out "$F23/o2"
ok "… nothing left in the folder"                          '[ ! -e "$F23/o2/Flarmony.app" ]'
check "a release with no app yet: exit 3 (its CI builds it)" 3 "^not yet: v$V23 has no Flarmony-macos\\.zip on its release" env PATH="$F23/bin:$PATH" FLARMONY_BUILD_OS=Darwin FLARMONY_RELEASE_URL="file://$F23/none" bash "$ROOT/desktop/fetch-macos.sh" --out "$F23/o3"
rel23 3.0.1 "$R23"
check "an app of another release: refused"                  1 "^error: the release's app is 3\\.0\\.1, this tree is $V23$" FE --out "$F23/o4"
rel23 "$V23" 0123456789
check "an app of another commit: refused"                   1 "^error: the release's app was built from 0123456789, this tree is $R23" FE --out "$F23/o4"
rel23 "$V23" "$R23" "" com.letsworktr.flarmony.flutter
check "the app beside it (Flarmony Flutter): refused"       1 "^error: the zip's app is not Flarmony\\.app itself \\(com\\.letsworktr\\.flarmony\\.flutter, flutter\\)$" FE --out "$F23/o4"
check "not on macOS"                                        2 '^error: the macOS app is for macOS only$' env FLARMONY_BUILD_OS=Linux bash "$ROOT/desktop/fetch-macos.sh" --out "$F23/o4"
check "usage"                                               2 '^usage: fetch-macos\.sh ' env FLARMONY_BUILD_OS=Darwin bash "$ROOT/desktop/fetch-macos.sh" --as side --out "$F23/o4"
# the repository: origin's github.com/OWNER/REPO (a stand-in curl answers 404 and says what it was asked)
G23="$F23/gr"; mkdir -p "$G23/desktop" "$G23/bin"; cp "$ROOT/desktop/fetch-macos.sh" "$G23/desktop/"
printf 'VERSION=3.0.9\n' > "$G23/bin/flarmony"
git -C "$G23" init -q && git -C "$G23" -c user.name=t -c user.email=t@t commit -q --allow-empty -m x
git -C "$G23" remote add origin git@github.com:someone/flarmony.git
printf '#!/bin/sh\nfor a in "$@"; do u="$a"; done; echo "curl: (22) The requested URL returned error: 404 ($u)" >&2; exit 22\n' > "$F23/bin/curl"; chmod +x "$F23/bin/curl"
check "origin on GitHub: that repository's release"         3 '^flarmony 3\.0\.9 \([0-9a-f]+\): the app from https://github\.com/someone/flarmony/releases/download/v3\.0\.9/Flarmony-macos\.zip$' env PATH="$F23/bin:$PATH" FLARMONY_BUILD_OS=Darwin bash "$G23/desktop/fetch-macos.sh" --out "$F23/o5"
git -C "$G23" remote set-url origin https://gitlab.com/someone/flarmony
check "origin elsewhere: nothing to fetch from"             2 '^error: no GitHub origin to fetch the app from \(origin: https://gitlab\.com/someone/flarmony\); build it: desktop/build-macos\.sh$' env PATH="$F23/bin:$PATH" FLARMONY_BUILD_OS=Darwin bash "$G23/desktop/fetch-macos.sh" --out "$F23/o5"
rm -f "$F23/bin/curl"
# build-macos.sh: Flarmony.app itself from the release (test/t137.sh: on every Mac); the one beside it and the self-test's --out need Flutter
printf '#!/bin/sh\necho "fetch: $*"\n' > "$F23/fake-fetch.sh"
check "build-macos.sh --install --as main, no Flutter: fetch-macos.sh" 0 "^fetch: --install $F23/apps --open$" env PATH="$F23/bin:$PATH" FLARMONY_BUILD_OS=Darwin FLARMONY_FLUTTER=none FLARMONY_FETCH="$F23/fake-fetch.sh" bash "$ROOT/desktop/build-macos.sh" --install "$F23/apps" --as main --open
check "… --out: flutter not found"                          1 '^error: flutter not found$' env FLARMONY_BUILD_OS=Darwin FLARMONY_FLUTTER=none FLARMONY_FETCH="$F23/fake-fetch.sh" bash "$ROOT/desktop/build-macos.sh" --out "$F23/o6" --as main
check "… the app beside it: flutter not found"              1 '^error: flutter not found$' env FLARMONY_BUILD_OS=Darwin FLARMONY_FLUTTER=none FLARMONY_FETCH="$F23/fake-fetch.sh" bash "$ROOT/desktop/build-macos.sh" --install "$F23/apps" --as side
# the dispatch: a release whose app is not on its GitHub Release yet is tried again 30 minutes later, not every dispatch
A23="$HOME/Applications/Flarmony.app"; rm -rf "$A23"; mkdir -p "$A23/Contents"
{ printf '<plist version="1.0">\n<dict>\n\t<key>CFBundleShortVersionString</key>\n\t<string>3.0.119</string>\n'
  printf '\t<key>FlarmonyCommit</key>\n\t<string>0000000000</string>\n\t<key>FlarmonyUI</key>\n\t<string>flutter</string>\n</dict>\n</plist>\n'; } > "$A23/Contents/Info.plist"
printf '#!/bin/sh\necho "args: $*" >> "%s/b.calls"\necho "not yet: no app on the release" >&2\nexit 3\n' "$F23" > "$F23/fake-build.sh"; : > "$F23/b.calls"
AU23=""; grep -qx 'APP_UPDATE=on' "$FLARMONY_CONF_DIR/policy.conf" || { printf 'APP_UPDATE=on\n' >> "$FLARMONY_CONF_DIR/policy.conf"; AU23=1; }
printf 'MAC_APP=flutter\n' >> "$FLARMONY_CONF_DIR/policy.conf"
MC() { env FLARMONY_PLATFORM=macos FLARMONY_LAUNCHCTL=true FLARMONY_PKILL=true FLARMONY_APP_BUILD="$F23/fake-build.sh" \
  FLARMONY_APP_RUNS=false FLARMONY_APP_OPEN=true "$CS" "$@"; }   # never the owner's app
wait23() { local i=0; while [ "$i" -lt 80 ]; do [ -f "$FLARMONY_STATE_DIR/app/current" ] || return 0; sleep 0.25; i=$((i + 1)); done; return 1; }
MC dispatch > /dev/null 2>&1; wait23
check "dispatch: not on the release yet"                    0 "APP-UPDATE-FAILED id=[0-9TZ]+-[0-9a-f]+ rc=3 reason=not-on-the-release-yet version=$V23 sha=[0-9a-f]+$" cat "$LOGF"
check "… status: waiting, again in 30 minutes"              0 "^APP waiting: 3\\.0\\.119, the live release is $V23 .*its app could not be had from the GitHub Release yet; tried again every 30 minutes$" MC app status
MC dispatch > /dev/null 2>&1; wait23
ok "… not again at the next dispatch"                       '[ "$(grep -c . "$F23/b.calls")" = 1 ]' "$F23/b.calls"
touch -t 200001010000 "$FLARMONY_STATE_DIR/app/wait"
MC dispatch > /dev/null 2>&1; wait23
ok "… 30 minutes later: again"                              '[ "$(grep -c . "$F23/b.calls")" = 2 ]' "$F23/b.calls"
sed '/^MAC_APP=flutter$/d' "$FLARMONY_CONF_DIR/policy.conf" > "$F23/policy" && cat "$F23/policy" > "$FLARMONY_CONF_DIR/policy.conf"
if [ -n "$AU23" ]; then sed '/^APP_UPDATE=on$/d' "$FLARMONY_CONF_DIR/policy.conf" > "$F23/policy" && cat "$F23/policy" > "$FLARMONY_CONF_DIR/policy.conf"; fi
rm -rf "$A23" "$FLARMONY_STATE_DIR/app"
# init --app and the CI
check "init --app: MAC_APP=flutter goes through build-macos.sh (with Flutter, or from the release)" 0 'desktop/build-macos\.sh" --install "\$\(dirname "\$\(mac_app\)"\)" --as main --open' cat "$ROOT/lib/05-platform-macos.sh"
check "… the left-to-do line names that builder"            0 'echo "- the app: \$ROOT/\$\(app_builder\)"' cat "$ROOT/lib/84-init.sh"
# shellcheck disable=SC2034  # read by the ok() conditions
W23="$ROOT/.github/workflows/desktop.yml"
ok "CI: the macOS job, started by hand (3.0.129), builds Flarmony.app itself" 'grep -q "if: \${{ github.event_name == .workflow_dispatch. &&" "$W23" && grep -q "runs-on: macos-latest" "$W23" && grep -q "desktop/build-macos.sh --out \"\$RUNNER_TEMP/out\" --as main" "$W23"'
ok "… zipped by ditto, with its SHA-256"                   'grep -q "ditto -c -k --keepParent Flarmony.app Flarmony-macos.zip" "$W23" && grep -q "shasum -a 256 Flarmony-macos.zip > Flarmony-macos.zip.sha256" "$W23"'
ok "… on the tag's GitHub Release, only for a tag, write access only there" 'grep -q "gh release upload \"\$t\" --clobber" "$W23" && grep -q "startsWith(github.ref, .refs/tags/v.)" "$W23" && [ "$(grep -c "contents: write" "$W23")" = 1 ]'
ok "… not in a private copy"                               '[ "$(grep -c "endsWith(github.repository, .-private.)" "$W23")" = 4 ]'
rm -rf "$F23"
