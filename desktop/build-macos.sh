#!/bin/bash
# desktop/build-macos.sh: the Flutter app for macOS (PLAN-FLUTTER D3, 3.0.120; ADR 0016), beside the Swift app
# (macapp/): its own name and bundle id ("Flarmony Flutter.app", com.letsworktr.flarmony.flutter, process
# FlarmonyFlutter), so the owner's ~/Applications/Flarmony.app is neither replaced nor stopped until they switch (D4).
#   build-macos.sh --out DIR             builds DIR/Flarmony Flutter.app (the self-test: proof that it builds)
#   build-macos.sh --install DIR [--open]  builds it and puts it in DIR (the dispatch: ~/Applications) through
#                                        macapp/install-app.sh: the old one moved aside, back when the new one cannot
#                                        go in; opened again if it was running, or with --open when it is not
#   --as main                            (3.0.122, PLAN-FLUTTER D4, MAC_APP=flutter) Flarmony.app itself: the Swift
#                                        app's name, bundle id and process (Flarmony, com.letsworktr.flarmony), so it
#                                        takes the Swift app's place; --as side (the default) is the one beside it
#   --build                              with --install --as main: builds it here even when the release has it ready
# --install --as main (install.sh --app, the dispatch's update) takes the release's ready app from its GitHub Release
# (fetch-macos.sh) and builds one only where that cannot be had and Flutter, Xcode and CocoaPods are all here (3.0.137;
# the owner, 30 Dec 2026: "let it not fail at the very first step". Until then any Flutter on the Mac meant a build, and
# a Mac with Flutter but no Xcode or CocoaPods was left without the app)
# The macOS project is made in a copy of desktop/ by `flutter create --platforms=macos`, which writes only the files
# it misses: desktop/macos holds ours (the window and its channel, the app delegate, the entitlements without the App
# Sandbox, the name and id, the icon). The build carries the release it is built from: CFBundleShortVersionString,
# FlarmonyCommit in its Info.plist (as macapp/build.sh) and the same two in the Dart code (the settings page's
# "Sürüm"). Needs Flutter, Xcode and CocoaPods (the plugins).
set -u
HERE="$(cd "$(dirname "$0")" && pwd -P)"
R="$(cd "$HERE/.." && pwd -P)"
NAME=FlarmonyFlutter
SHOW="Flarmony Flutter"
BID=com.letsworktr.flarmony.flutter
MODE=""; DIR=""; OPEN=no; AS=side; BUILD=no
usage() { echo "usage: build-macos.sh --out DIR | --install DIR [--open] [--as main|side] [--build]" >&2; exit 2; }
while [ $# -gt 0 ]; do
  case "$1" in
    --out|--install) MODE="${1#--}"; DIR="${2:-}"; [ $# -ge 2 ] && shift; shift ;;
    --open) OPEN=yes; shift ;;
    --build) BUILD=yes; shift ;;
    --as) AS="${2:-}"; [ $# -ge 2 ] && shift; shift ;;
    *) usage ;;
  esac
done
[ -n "$MODE" ] && [ -n "$DIR" ] || usage
case "$AS" in
  side) ;;
  main) NAME=Flarmony; SHOW=Flarmony; BID=com.letsworktr.flarmony ;;
  *) usage ;;
esac
[ "${FLARMONY_BUILD_OS:-$(uname -s)}" = Darwin ] || { echo "error: the macOS app is built on macOS only" >&2; exit 2; }
# CocoaPods comes from Homebrew or a gem; it stops without a UTF-8 locale. The dispatch's PATH is launchd's
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$HOME/.gem/bin"
LANG=en_US.UTF-8; LC_ALL=en_US.UTF-8
export PATH LANG LC_ALL
fl="${FLARMONY_FLUTTER:-$(command -v flutter 2>/dev/null)}"
[ "$fl" = none ] && fl=""   # FLARMONY_FLUTTER=none: as on a Mac without it (tests)
if [ -z "$fl" ] && [ "${FLARMONY_FLUTTER:-}" != none ]; then
  for c in "$HOME/development/flutter/bin/flutter" "$HOME/flutter/bin/flutter" "$HOME/fvm/default/bin/flutter" \
           "$HOME/sdk/flutter/bin/flutter" "$HOME/src/flutter/bin/flutter" /opt/homebrew/bin/flutter /usr/local/bin/flutter; do
    [ -x "$c" ] && { fl="$c"; break; }
  done
fi
FAILRC=1   # what a build that fails ends with
if [ "$AS" = main ] && [ "$MODE" = install ] && [ "$BUILD" = no ]; then
  # 3.0.123 (PLAN-FLUTTER D4), first on every Mac since 3.0.137: this release's ready app, which the maintainer's Mac
  # built with this script (the dispatch's update and init --app come here; the self-test's --out does not)
  if [ "$OPEN" = yes ]; then /bin/bash "${FLARMONY_FETCH:-$HERE/fetch-macos.sh}" --install "$DIR" --open; rc=$?
  else /bin/bash "${FLARMONY_FETCH:-$HERE/fetch-macos.sh}" --install "$DIR"; rc=$?; fi
  [ "$rc" = 0 ] && exit 0
  [ "$rc" = 4 ] && exit 1   # it came, but could not be put in place: neither could one built here
  # a build needs all three. Asked for here, not found out by one that fails after minutes
  miss=""
  [ -n "$fl" ] || miss="Flutter"
  "${FLARMONY_XCODEBUILD:-xcodebuild}" -version > /dev/null 2>&1 || miss="${miss:+$miss, }Xcode"
  command -v "${FLARMONY_POD:-pod}" > /dev/null 2>&1 || miss="${miss:+$miss, }CocoaPods"
  if [ -n "$miss" ]; then
    [ "$rc" = 3 ] && exit 3   # the release's app comes later: tried again
    echo "error: no ready app (above), and none can be built here without $miss" >&2; exit 1
  fi
  [ "$rc" = 3 ] && FAILRC=3
  echo "no ready app (above): built here"
fi
[ -n "$fl" ] || { echo "error: flutter not found" >&2; exit 1; }
# the release: bin/flarmony's VERSION; the commit: the repository's HEAD, or a tested copy's .sha (.next has no git of
# its own: git would answer for the repository around it), as macapp/build.sh
VER="$(sed -n 's/^VERSION=//p' "$R/bin/flarmony" 2>/dev/null | head -n 1)"
if [ "$(git -C "$R" rev-parse --show-toplevel 2>/dev/null)" = "$R" ]; then SHA="$(git -C "$R" rev-parse --short=10 HEAD 2>/dev/null || true)"
else SHA="$(head -n 1 "$R/.sha" 2>/dev/null || true)"; fi
VER="${VER:-0.0.0}"; SHA="${SHA:-unknown}"
echo "flarmony $VER ($SHA) as $AS ($NAME.app, $BID); flutter: $fl; pod: $(command -v pod 2>/dev/null || echo none)"
T="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-macos.XXXXXX")" || exit 1
trap 'rm -rf "$T"' EXIT
cp -R "$HERE/." "$T/desktop" && rm -rf "$T/desktop/build" "$T/desktop/.dart_tool" || exit 1
cd "$T/desktop" || exit 1
fail() { echo "error: $*" >&2; exit "$FAILRC"; }
# the name and the bundle id this build is made as (desktop/macos's AppInfo.xcconfig holds the side one's)
X=macos/Runner/Configs/AppInfo.xcconfig
{ sed -e "s/^PRODUCT_NAME = .*/PRODUCT_NAME = $NAME/" -e "s/^PRODUCT_BUNDLE_IDENTIFIER = .*/PRODUCT_BUNDLE_IDENTIFIER = $BID/" "$X" > "$X.new" \
  && mv "$X.new" "$X"; } || fail "AppInfo.xcconfig"
grep -qx "PRODUCT_BUNDLE_IDENTIFIER = $BID" "$X" || fail "AppInfo.xcconfig: no bundle id $BID"
echo "== flutter create"
"$fl" --suppress-analytics create --no-pub --platforms=macos --org com.letsworktr --project-name flarmony_desktop . || fail "flutter create"
echo "== flutter pub get"
"$fl" --suppress-analytics pub get || fail "flutter pub get"
echo "== flutter build macos"
"$fl" --suppress-analytics build macos --release --build-name="$VER" --build-number="$VER" \
  --dart-define=FLARMONY_VERSION="$VER" --dart-define=FLARMONY_COMMIT="$SHA" || fail "flutter build macos"
APP="$T/desktop/build/macos/Build/Products/Release/$NAME.app"
[ -d "$APP" ] || fail "no $NAME.app after the build"
PB=/usr/libexec/PlistBuddy
"$PB" -c "Delete :FlarmonyCommit" "$APP/Contents/Info.plist" > /dev/null 2>&1
"$PB" -c "Add :FlarmonyCommit string $SHA" "$APP/Contents/Info.plist" || fail "FlarmonyCommit"
# FlarmonyUI (3.0.122): the core tells a Flutter Flarmony.app from the Swift one (MAC_APP); XML, so it reads it with sed
"$PB" -c "Delete :FlarmonyUI" "$APP/Contents/Info.plist" > /dev/null 2>&1
"$PB" -c "Add :FlarmonyUI string flutter" "$APP/Contents/Info.plist" || fail "FlarmonyUI"
plutil -convert xml1 "$APP/Contents/Info.plist" || fail "Info.plist to XML"
# the Info.plist changed after Xcode signed it: signed again, for this Mac (as Xcode's "Sign to Run Locally")
codesign --force --deep --sign - "$APP" > /dev/null 2>&1 || echo "codesign failed (the app may still run)" >&2
case "$MODE" in
  out)
    { mkdir -p "$DIR" && rm -rf "${DIR:?}/$SHOW.app" && ditto "$APP" "$DIR/$SHOW.app"; } || fail "copy to $DIR"
    echo "built: $DIR/$SHOW.app ($VER, $SHA)" ;;
  install)
    NEW="$DIR/.$SHOW.app.new"
    { mkdir -p "$DIR" && rm -rf "$NEW" && ditto "$APP" "$NEW"; } || fail "copy to $DIR"
    /bin/bash "$R/macapp/install-app.sh" "$NEW" "$DIR/$SHOW.app" "$NAME" "$VER" "$SHA" || exit 1
    if [ "$OPEN" = yes ] && ! pgrep -x "$NAME" > /dev/null 2>&1; then
      open "$DIR/$SHOW.app" || true
      i=0; while ! pgrep -x "$NAME" > /dev/null 2>&1 && [ "$i" -lt 20 ]; do sleep 0.5; i=$((i + 1)); done
      if pgrep -x "$NAME" > /dev/null 2>&1; then echo "opened: $NAME runs"; else echo "not opened: open $DIR/$SHOW.app" >&2; fi
    fi ;;
esac
exit 0
