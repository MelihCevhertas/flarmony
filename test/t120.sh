# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, $T, $ROOT, $CS, $LOGF): 3.0.120, the Flutter
# app on macOS beside Flarmony.app (claude/PLAN-FLUTTER.md D3). Its build is the Mac's (selftest: flutter-build-macos);
# here, the dispatch that keeps it, and what its sources must hold.
echo "== 3.0.120: the Flutter app on macOS, beside Flarmony.app"
reset; mkdir -p "$FLARMONY_STATE_DIR"
V20="$(sed -n 's/^VERSION=//p' "$CS" | head -n 1)"
if [ "$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null)" = "$(cd "$ROOT" && pwd -P)" ]; then R20="$(git -C "$ROOT" rev-parse --short=10 HEAD)"
else R20="$(head -n 1 "$ROOT/.sha" 2>/dev/null)"; fi
FA="$HOME/Applications/Flarmony Flutter.app"; rm -rf "$FA" "$HOME/Applications/.Flarmony Flutter.app.previous"
fplist() {  # fplist <version> [commit]: the Flutter app's Info.plist (XML: PlistBuddy reads it on the Mac, sed here)
  mkdir -p "$FA/Contents"
  { printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n\t<key>CFBundleShortVersionString</key>\n\t<string>%s</string>\n' "$1"
    [ -z "${2:-}" ] || printf '\t<key>FlarmonyCommit</key>\n\t<string>%s</string>\n' "$2"; printf '</dict>\n</plist>\n'; } > "$FA/Contents/Info.plist"
}
# the stand-in desktop/build-macos.sh: no Flutter, no Xcode; it writes the app's Info.plist as the real one does
cat > "$T/fake-fbuild.sh" <<EOF
#!/bin/sh
echo "args: \$*" >> "$T/fbuild.calls"
[ "\${FAKE_FAPP_RC:-0}" = 0 ] || { echo "error: no such module 'FlutterMacOS' (a stand-in failure)"; exit 1; }
mkdir -p "\$2/Flarmony Flutter.app/Contents"
printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0">\n<dict>\n\t<key>CFBundleShortVersionString</key>\n\t<string>%s</string>\n\t<key>FlarmonyCommit</key>\n\t<string>%s</string>\n</dict>\n</plist>\n' "$V20" "$R20" > "\$2/Flarmony Flutter.app/Contents/Info.plist"
[ -z "\${FAKE_RUNNING:-}" ] || echo "reopened: FlarmonyFlutter runs again"
exit 0
EOF
chmod +x "$T/fake-fbuild.sh"; : > "$T/fbuild.calls"
AU20=""; grep -qx 'APP_UPDATE=on' "$FLARMONY_CONF_DIR/policy.conf" || { printf 'APP_UPDATE=on\n' >> "$FLARMONY_CONF_DIR/policy.conf"; AU20=1; }
MF() { env FLARMONY_PLATFORM=macos FLARMONY_LAUNCHCTL=true FLARMONY_PKILL=true FLARMONY_APP_BUILD=/nonexistent \
  FLARMONY_FAPP_BUILD="$T/fake-fbuild.sh" FLARMONY_APP_RUNS=false FLARMONY_APP_OPEN=true "$CS" "$@"; }   # never the owner's apps
wait_fapp() { local i=0; while [ "$i" -lt 80 ]; do [ -f "$FLARMONY_STATE_DIR/app/flutter.current" ] || return 0; sleep 0.25; i=$((i + 1)); done; return 1; }
fcalls() { grep -c . "$T/fbuild.calls"; }
check "app status: no Flutter app yet"                     0 '^FLUTTER-APP none: no Flarmony Flutter\.app \(flarmony app flutter' MF app status
check "… Flarmony.app's line stays first"                  0 '^APP ' sh -c "env FLARMONY_PLATFORM=macos '$CS' app status | head -n 1"
MF dispatch > /dev/null 2>&1; wait_fapp
ok "… the dispatch builds none unasked"                     '[ "$(fcalls)" = 0 ]'
check "app flutter: asked for"                             0 '^REQUESTED \(the next dispatch builds "Flarmony Flutter"' MF app flutter
check "… status: asked"                                    0 '^FLUTTER-APP asked: ' MF app status
MF dispatch > /dev/null 2>&1; wait_fapp
check "… the dispatch: FLUTTER-APP-START why=request"     0 "FLUTTER-APP-START id=[0-9TZ]+-[0-9a-f]+ version=$V20 sha=$R20 why=request from=- from_sha=-$" cat "$LOGF"
check "… desktop/build-macos.sh --install ~/Applications, not opened (it would take the keyboard)" 0 '^args: --install .*/Applications$' cat "$T/fbuild.calls"
check "… FLUTTER-APP-UPDATED"                              0 "FLUTTER-APP-UPDATED id=[0-9TZ]+-[0-9a-f]+ version=$V20 sha=$R20 open=-$" cat "$LOGF"
check "… status: current"                                  0 "^FLUTTER-APP current: $V20 \\($R20\\), the live release$" MF app status
ok "… the request is used up"                              '[ ! -f "$FLARMONY_STATE_DIR/app/flutter.request" ]'
MF dispatch > /dev/null 2>&1; wait_fapp
ok "an app at the live release: not built again"            '[ "$(fcalls)" = 1 ]'
fplist 3.0.119 0000000000
check "a release that changed it: behind"                  0 "^FLUTTER-APP behind: 3\\.0\\.119 \\(0000000000\\), the live release is $V20" MF app status
FAKE_RUNNING=1 MF dispatch > /dev/null 2>&1; wait_fapp
check "… FLUTTER-APP-START why=update, from what it was"   0 "FLUTTER-APP-START id=[0-9TZ]+-[0-9a-f]+ version=$V20 sha=$R20 why=update from=3\\.0\\.119 from_sha=0000000000$" cat "$LOGF"
check "… built again in place"                             0 '^args: --install .*/Applications$' sh -c "tail -n 1 '$T/fbuild.calls'"
check "… FLUTTER-APP-UPDATED, opened again as it was running" 0 "FLUTTER-APP-UPDATED id=[0-9TZ]+-[0-9a-f]+ version=$V20 sha=$R20 open=yes$" cat "$LOGF"
fplist 3.0.118 1111111111
FAKE_FAPP_RC=1 MF dispatch > /dev/null 2>&1; wait_fapp
check "a build that fails: FLUTTER-APP-FAILED, with the build's error" 0 "FLUTTER-APP-FAILED id=[0-9TZ]+-[0-9a-f]+ rc=1 reason=error:-no-such-module" cat "$LOGF"
check "… status: failed, the old one stays"                0 '^FLUTTER-APP failed: 3\.0\.118 \(1111111111\)' MF app status
FAKE_FAPP_RC=1 MF dispatch > /dev/null 2>&1; wait_fapp
ok "… not tried again for the same release"                '[ "$(fcalls)" = 3 ]'
rm -rf "$FA"; rm -f "$FLARMONY_STATE_DIR/app/flutter.tried"
MF dispatch > /dev/null 2>&1; wait_fapp
ok "an app the owner removed stays removed"                 '[ "$(fcalls)" = 3 ] && [ ! -e "$FA" ]'
check "… status: none"                                     0 '^FLUTTER-APP none: ' MF app status
printf 'pid=999999\nid=lost20\nfrom=- -\n' > "$FLARMONY_STATE_DIR/app/flutter.current"
MF dispatch > /dev/null 2>&1; wait_fapp
check "a build that ended without a word (a restart): FLUTTER-APP-FAILED rc=lost" 0 'FLUTTER-APP-FAILED id=lost20 rc=lost' cat "$LOGF"
ok "… and its mark goes"                                    '[ ! -f "$FLARMONY_STATE_DIR/app/flutter.current" ]'
MF app flutter > /dev/null
env FLARMONY_PLATFORM=linux FLARMONY_FAPP_BUILD="$T/fake-fbuild.sh" "$CS" dispatch > /dev/null 2>&1; wait_fapp
ok "Linux: nothing built (the Windows and Linux apps come from the CI)" '[ "$(fcalls)" = 3 ]'
rm -f "$FLARMONY_STATE_DIR/app/flutter.request"
check "from a mounted view: app flutter is a request"      0 '^REQUESTED ' env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" app flutter
check "… _fapp-ended is not"                               2 "not allowed from a mounted view" env FLARMONY_MOUNT_ROOT="$T/mnt" "$CS" _fapp-ended x 0
rm -f "$FLARMONY_STATE_DIR/app/flutter.request"
[ -z "$AU20" ] || { sed -i.bak '/^APP_UPDATE=on$/d' "$FLARMONY_CONF_DIR/policy.conf"; rm -f "$FLARMONY_CONF_DIR/policy.conf.bak"; }
# the swap (macapp/install-app.sh) keeps each app's own old copy: .Flarmony Flutter.app.previous
I20="$T/ia120"; rm -rf "$I20"; mkdir -p "$I20/new.app/Contents" "$I20/Applications/Flarmony Flutter.app/Contents"
echo old > "$I20/Applications/Flarmony Flutter.app/Contents/x"; echo new > "$I20/new.app/Contents/x"
# a stand-in pgrep and pkill (3.0.123): on the owner's Mac the real ones would quit their running app
mkdir -p "$I20/bin"; printf '#!/bin/sh\nexit 1\n' > "$I20/bin/pgrep"; printf '#!/bin/sh\nexit 0\n' > "$I20/bin/pkill"; chmod +x "$I20/bin/pgrep" "$I20/bin/pkill"
check "install-app.sh for the Flutter app: the new one in"  0 '^updated: ' env PATH="$I20/bin:$PATH" bash "$ROOT/macapp/install-app.sh" "$I20/new.app" "$I20/Applications/Flarmony Flutter.app" FlarmonyFlutter 3.0.120 abc
ok "… the old one aside as .Flarmony Flutter.app.previous" 'grep -qx old "$I20/Applications/.Flarmony Flutter.app.previous/Contents/x" && grep -qx new "$I20/Applications/Flarmony Flutter.app/Contents/x"'
# the sources (ADR 0016): desktop/macos holds only what is ours; flutter create adds the rest at build time
DM="$ROOT/desktop/macos/Runner"
ok "desktop/macos: the app delegate, the window, both entitlements, the name, the icon" '[ -s "$DM/AppDelegate.swift" ] && [ -s "$DM/MainFlutterWindow.swift" ] && [ -s "$DM/DebugProfile.entitlements" ] && [ -s "$DM/Release.entitlements" ] && [ -s "$DM/Configs/AppInfo.xcconfig" ] && [ -s "$DM/Assets.xcassets/AppIcon.appiconset/Contents.json" ]'
ok "… kept by git (desktop/.gitignore no longer leaves out all of macos/)" '! grep -qx "macos/" "$ROOT/desktop/.gitignore" && grep -qx "macos/Runner.xcodeproj/" "$ROOT/desktop/.gitignore"'
ok "… no App Sandbox in either (it runs ~/flarmony/bin/flarmony, reads ~/.flarmony-state)" '( for e in DebugProfile Release; do grep -A1 "<key>com.apple.security.app-sandbox</key>" "$DM/$e.entitlements" | grep -q "<false/>" || exit 1; done )'
check "… closing the window keeps the app (the menu bar stays)" 0 'applicationShouldTerminateAfterLastWindowClosed.*\{$' cat "$DM/AppDelegate.swift"
ok "… returns false, and the Dock icon opens the window again" 'grep -A1 "applicationShouldTerminateAfterLastWindowClosed" "$DM/AppDelegate.swift" | grep -q "return false" && grep -q "applicationShouldHandleReopen" "$DM/AppDelegate.swift"'
check "… its own name and bundle id beside the Swift app"   0 '^PRODUCT_BUNDLE_IDENTIFIER = com\.letsworktr\.flarmony\.flutter$' cat "$DM/Configs/AppInfo.xcconfig"
ok "… the process the swap and the build wait for: FlarmonyFlutter" 'grep -qx "PRODUCT_NAME = FlarmonyFlutter" "$DM/Configs/AppInfo.xcconfig" && grep -qx "NAME=FlarmonyFlutter" "$ROOT/desktop/build-macos.sh"'
# shellcheck disable=SC2034  # read by ok, in the condition it evals
ICN="$(grep -o '"filename" *: *"[^"]*"' "$DM/Assets.xcassets/AppIcon.appiconset/Contents.json" | sed 's/.*"\([^"]*\)"$/\1/' | sort -u)"
ok "… the Swift app's icon in every size the icon set names" '[ "$(printf "%s\n" "$ICN" | grep -c .)" = 7 ] && ( for f in $ICN; do [ -s "$DM/Assets.xcassets/AppIcon.appiconset/$f" ] || exit 1; done )'
ok "… the menu bar's template icon"                        '[ -s "$ROOT/desktop/assets/menu_icon.png" ] && grep -q "setIcon(.assets/menu_icon.png., isTemplate: true)" "$ROOT/desktop/lib/src/desktop.dart"'
# the channel: the same name on both sides; every method Dart calls is answered by Swift
ok "the channel: flarmony/mac on both sides"               'grep -q "FlutterMethodChannel(name: \"flarmony/mac\"" "$DM/MainFlutterWindow.swift" && grep -q "MethodChannel(.flarmony/mac.)" "$ROOT/desktop/lib/src/mac.dart"'
# shellcheck disable=SC2034  # read by ok, in the condition it evals
MM="$(grep -oE "(_call|invokeMethod<[A-Za-z]+>|invokeMapMethod<[^>]*>)\('[a-zA-Z]+'" "$ROOT/desktop/lib/src/mac.dart" | sed "s/.*('\([a-zA-Z]*\)'/\1/" | sort -u)"
ok "… every method Dart calls has its case in Swift (${MM//$'\n'/, })" '[ "$(printf "%s\n" "$MM" | grep -c .)" -ge 5 ] && ( for x in $MM; do grep -q "case \"$x\":" "$DM/MainFlutterWindow.swift" || exit 1; done )'
ok "… and the presence Swift sends is the one Dart listens for" 'grep -q "invokeMethod(\"presence\"" "$DM/MainFlutterWindow.swift" && grep -q "call.method == .presence." "$ROOT/desktop/lib/src/mac.dart"'
SK20="$(sed -n '/static let swiftKeys/,/]/p' "$DM/MainFlutterWindow.swift" | grep -oE '"[a-zA-Z]+"' | tr -d '"' | tr '\n' ' ')"
# shellcheck disable=SC2034  # read by ok, in the condition it evals
DK20="$(sed -n '/static const swiftKeys/,/];/p' "$ROOT/desktop/lib/src/prefs.dart" | grep -oE "'[a-zA-Z]+'" | tr -d "'" | tr '\n' ' ')"
ok "… the Swift app's settings: the same keys read and taken ($SK20)" '[ -n "$SK20" ] && [ "$SK20" = "$DK20" ]'
# desktop/build-macos.sh
check "build-macos.sh: macOS only"                         2 'built on macOS only' env FLARMONY_BUILD_OS=Linux bash "$ROOT/desktop/build-macos.sh" --out "$T/x120"
check "… usage"                                            2 '^usage: build-macos\.sh --out DIR \| --install DIR \[--open\]' env FLARMONY_BUILD_OS=Darwin bash "$ROOT/desktop/build-macos.sh"
check "… the project made by flutter create in a copy, which keeps desktop/macos's files" 0 'create --no-pub --platforms=macos --org com\.letsworktr --project-name flarmony_desktop \.' cat "$ROOT/desktop/build-macos.sh"
check "… the build carries its release (Info.plist and Dart)" 0 '--build-name="\$VER" --build-number="\$VER" \\$' cat "$ROOT/desktop/build-macos.sh"
ok "… FlarmonyCommit stamped, then signed again for this Mac" 'grep -q "Add :FlarmonyCommit string" "$ROOT/desktop/build-macos.sh" && grep -q "codesign --force --deep --sign -" "$ROOT/desktop/build-macos.sh"'
ok "… the swap is macapp/install-app.sh's"                  'grep -q "macapp/install-app.sh\" \"\$NEW\" \"\$DIR/\$SHOW.app\" \"\$NAME\"" "$ROOT/desktop/build-macos.sh"'
ok "selftest: flutter-build-macos on macOS, after the Flutter tests" 'awk "/need flutter-tests/ { t = NR } /desktop\/build-macos.sh --out/ { b = NR } END { exit !(t && b > t) }" "$ROOT/test/selftest.sh"'
check "the CI's builds carry the tag's release too"        0 'FLARMONY_VERSION=\$v --dart-define=FLARMONY_COMMIT=' cat "$ROOT/.github/workflows/desktop.yml"
ok "… both builds use it"                                  '[ "$(grep -c "release \$FLARMONY_DEFINES$" "$ROOT/.github/workflows/desktop.yml")" = 2 ]'
check "the settings page shows the app's own build"         0 "LabeledRow\(label: L\('Sürüm', 'Version'\), value: appVersionText\(\)\)," cat "$ROOT/desktop/lib/src/settings_page.dart"
rm -rf "$I20" "$FA" "$T/x120"
