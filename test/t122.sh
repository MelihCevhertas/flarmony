# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, $T, $ROOT, $CS, $LOGF): 3.0.122, Flarmony.app
# built from the Flutter app (MAC_APP=flutter; claude/PLAN-FLUTTER.md D4). The build itself is the Mac's (selftest:
# flutter-build-macos); here, the dispatch that switches the app over and back.
echo "== 3.0.122: Flarmony.app from the Flutter app (MAC_APP=flutter)"
reset; mkdir -p "$FLARMONY_STATE_DIR"
V22="$(sed -n 's/^VERSION=//p' "$CS" | head -n 1)"
if [ "$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null)" = "$(cd "$ROOT" && pwd -P)" ]; then R22="$(git -C "$ROOT" rev-parse --short=10 HEAD)"
else R22="$(head -n 1 "$ROOT/.sha" 2>/dev/null)"; fi
A22="$HOME/Applications/Flarmony.app"; S22="$HOME/Applications/Flarmony Flutter.app"
rm -rf "$A22" "$S22" "$HOME/Applications/.Flarmony.app.previous"; mkdir -p "$A22/Contents"
aplist() {  # aplist <dir> <version> <commit> [ui]: an Info.plist as the builds leave it (XML)
  mkdir -p "$1/Contents"
  { printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n'
    printf '\t<key>CFBundleShortVersionString</key>\n\t<string>%s</string>\n\t<key>FlarmonyCommit</key>\n\t<string>%s</string>\n' "$2" "$3"
    [ -z "${4:-}" ] || printf '\t<key>FlarmonyUI</key>\n\t<string>%s</string>\n' "$4"; printf '</dict>\n</plist>\n'; } > "$1/Contents/Info.plist"
}
# the stand-in builders: macapp/build.sh --update leaves the Swift app's Info.plist, build-macos.sh --as main the
# Flutter one's (FlarmonyUI); no swiftc, no flutter, no pkill, no open
{ printf '#!/bin/sh\necho "args: $*" >> "%s"\n' "$T/abuild.calls"
  printf '[ "${FAKE_ABUILD_RC:-0}" = 0 ] || { echo "error: the stand-in build failed"; exit 1; }\n'
  printf 'ui=; case " $* " in *" --as main "*) ui=flutter ;; esac\n'
  printf '. "%s"; aplist "%s" "%s" "%s" "$ui"\n' "$T/aplist.sh" "$A22" "$V22" "$R22"; } > "$T/fake-abuild.sh"
{ printf '#!/bin/sh\n'; declare -f aplist; } > "$T/aplist.sh"
chmod +x "$T/fake-abuild.sh"; : > "$T/abuild.calls"
AU22=""; grep -qx 'APP_UPDATE=on' "$FLARMONY_CONF_DIR/policy.conf" || { printf 'APP_UPDATE=on\n' >> "$FLARMONY_CONF_DIR/policy.conf"; AU22=1; }
printf 'MAC_APP=flutter\n' >> "$FLARMONY_CONF_DIR/policy.conf"
MB() { env FLARMONY_PLATFORM=macos FLARMONY_LAUNCHCTL=true FLARMONY_PKILL=true FLARMONY_APP_BUILD="$T/fake-abuild.sh" \
  FLARMONY_FAPP_BUILD="$T/fake-abuild.sh" FLARMONY_APP_RUNS=false FLARMONY_APP_OPEN=true "$CS" "$@"; }   # never the owner's apps
wait_a() {
  local i=0
  while [ "$i" -lt 80 ]; do
    [ -f "$FLARMONY_STATE_DIR/app/current" ] || [ -f "$FLARMONY_STATE_DIR/app/flutter.current" ] || return 0
    sleep 0.25; i=$((i + 1))
  done
  return 1
}
acalls() { grep -c . "$T/abuild.calls"; }
aplist "$A22" "$V22" "$R22"
check "MAC_APP=flutter: the Swift app at the live release is behind" 0 "^APP behind: $V22 \\($R22" MB app status
MB dispatch > /dev/null 2>&1; wait_a
check "… APP-UPDATE-START, from the same release"          0 "APP-UPDATE-START id=[0-9TZ]+-[0-9a-f]+ version=$V22 sha=$R22 from=$V22 from_sha=$R22$" cat "$LOGF"
check "… desktop/build-macos.sh --install ~/Applications --as main" 0 '^args: --install .*/Applications --as main$' cat "$T/abuild.calls"
check "… APP-UPDATED"                                      0 "APP-UPDATED id=[0-9TZ]+-[0-9a-f]+ version=$V22 sha=$R22 reopen=[-a-z]+$" cat "$LOGF"
check "… status: current, the Flutter app"                 0 "^APP current: $V22 \\($R22.*, Flutter\\), the live release$" MB app status
check "… the app beside it: not kept"                      0 '^FLUTTER-APP not kept: Flarmony\.app itself is the Flutter app \(MAC_APP=flutter\)$' MB app status
MB dispatch > /dev/null 2>&1; wait_a
ok "… at the live release: not built again"                 '[ "$(acalls)" = 1 ]' "$T/abuild.calls"
check "app flutter: says Flarmony.app is the Flutter app"  0 '^MAC_APP=flutter: Flarmony\.app itself is the Flutter app' MB app flutter
ok "… and asks for nothing"                                 '[ ! -f "$FLARMONY_STATE_DIR/app/flutter.request" ]'
aplist "$S22" 3.0.119 0000000000
check "… the one beside it, though behind, stays as it is" 0 '^FLUTTER-APP not kept: .*Flarmony Flutter\.app 3\.0\.119 stays as it is until you remove it$' MB app status
MB dispatch > /dev/null 2>&1; wait_a
ok "… and is not built"                                     '[ "$(acalls)" = 1 ]' "$T/abuild.calls"
rm -rf "$S22"
# a build that fails is not tried again for the same release and the same MAC_APP
aplist "$A22" 3.0.119 0000000000 flutter
FAKE_ABUILD_RC=1 MB dispatch > /dev/null 2>&1; wait_a
check "a failed build: APP-UPDATE-FAILED"                  0 "APP-UPDATE-FAILED id=[0-9TZ]+-[0-9a-f]+ rc=1 reason=error:" cat "$LOGF"
check "… status: failed"                                   0 '^APP failed: 3\.0\.119, the live release is .*desktop/build-macos\.sh --install ~/Applications --as main$' MB app status
FAKE_ABUILD_RC=1 MB dispatch > /dev/null 2>&1; wait_a
ok "… not tried again for the same release"                '[ "$(acalls)" = 2 ]' "$T/abuild.calls"
# back to the Swift app: MAC_APP=swift (the tests' own policy.conf says so) builds it again with macapp/build.sh
sed '/^MAC_APP=flutter$/d' "$FLARMONY_CONF_DIR/policy.conf" > "$T/policy22" && cat "$T/policy22" > "$FLARMONY_CONF_DIR/policy.conf"
check "MAC_APP=swift: the Flutter app is behind"           0 "^APP behind: 3\\.0\\.119 " MB app status
ok "… after a failed Flutter build: not \"failed\" (the Swift build is still to be tried)" '! MB app status | grep -q "^APP failed"'
MB dispatch > /dev/null 2>&1; wait_a
check "… macapp/build.sh --update again"                   0 '^args: --update$' tail -n 1 "$T/abuild.calls"
check "… status: current, the Swift app"                   0 "^APP current: $V22 \\($R22.*\\), the live release$" MB app status
absent "… without the word Flutter"                         ', Flutter\)' MB app status
if [ -n "$AU22" ]; then sed '/^APP_UPDATE=on$/d' "$FLARMONY_CONF_DIR/policy.conf" > "$T/policy22" && cat "$T/policy22" > "$FLARMONY_CONF_DIR/policy.conf"; fi
rm -rf "$A22" "$S22" "$HOME/Applications/.Flarmony.app.previous" "$FLARMONY_STATE_DIR/app" "$T/policy22"
# the sources
check "MAC_APP: a setting, flutter by default (3.0.123)"   0 '^MAC_APP=flutter +# macOS: what Flarmony\.app is built from: flutter \(desktop/' cat "$CS"
mkdir -p "$T/cf22"; printf 'MAC_APP=kotlin\nMAC_APP=flutter\n' > "$T/cf22/policy.conf"
check "config check: MAC_APP is swift or flutter"          1 '^ERROR policy\.conf:1 MAC_APP must be swift or flutter$' env FLARMONY_CONF_DIR="$T/cf22" "$CS" config check
absent "… flutter is"                                       'policy\.conf:2' env FLARMONY_CONF_DIR="$T/cf22" "$CS" config check
rm -rf "$T/cf22"
EX22="$ROOT/docs/public/policy.conf.example"; [ -f "$EX22" ] || EX22="$ROOT/policy.conf.example"   # the public tree: at its root
check "… in the example settings"                          0 '^#MAC_APP=flutter$' cat "$EX22"
check "build-macos.sh --as main: the Swift app's name, bundle id and process" 0 '^  main\) NAME=Flarmony; SHOW=Flarmony; BID=com\.letsworktr\.flarmony ;;$' cat "$ROOT/desktop/build-macos.sh"
check "… --as anything else: usage"                        2 '^usage: build-macos\.sh .*\[--as main\|side\]' env FLARMONY_BUILD_OS=Darwin bash "$ROOT/desktop/build-macos.sh" --out "$T/x122" --as other
ok "… the copy's AppInfo.xcconfig made so, and checked" 'grep -q "s/^PRODUCT_BUNDLE_IDENTIFIER = .*/PRODUCT_BUNDLE_IDENTIFIER = \$BID/" "$ROOT/desktop/build-macos.sh" && grep -q "grep -qx \"PRODUCT_BUNDLE_IDENTIFIER = \$BID\"" "$ROOT/desktop/build-macos.sh"'
ok "… FlarmonyUI=flutter in its Info.plist, kept XML (sed reads it, no program started)" 'grep -q "Add :FlarmonyUI string flutter" "$ROOT/desktop/build-macos.sh" && grep -q "plutil -convert xml1" "$ROOT/desktop/build-macos.sh"'
ok "the app's Info.plist read by sed first, PlistBuddy only for a binary one" 'sed -n "/^mac_plist_field()/,/^}/p" "$ROOT/lib/05-platform-macos.sh" | awk "/sed -n/ { s = NR } /PlistBuddy -c/ { p = NR } END { exit !(s && p > s) }"'
ok "selftest: the macOS build as Flarmony.app itself, its Info.plist read as the core reads it" 'grep -q "desktop/build-macos.sh --out \"\$P.macapp\" --as main" "$ROOT/test/selftest.sh" && grep -q "Flarmony.app.s Info.plist: no FlarmonyUI" "$ROOT/test/selftest.sh"'
rm -rf "$T/x122"
