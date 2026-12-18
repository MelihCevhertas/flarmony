#!/bin/bash
# desktop/build-macos.sh: the Flutter app for macOS (PLAN-FLUTTER D3, 3.0.120; ADR 0016), beside the Swift app
# (macapp/): its own name and bundle id ("Flarmony Flutter.app", com.letsworktr.flarmony.flutter, process
# FlarmonyFlutter), so the owner's ~/Applications/Flarmony.app is neither replaced nor stopped until they switch (D4).
#   build-macos.sh --out DIR             builds DIR/Flarmony Flutter.app (the self-test: proof that it builds)
#   build-macos.sh --install DIR [--open]  builds it and puts it in DIR (the dispatch: ~/Applications) through
#                                        macapp/install-app.sh: the old one moved aside, back when the new one cannot
#                                        go in; opened again if it was running, or with --open when it is not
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
MODE=""; DIR=""; OPEN=no
usage() { echo "usage: build-macos.sh --out DIR | --install DIR [--open]" >&2; exit 2; }
while [ $# -gt 0 ]; do
  case "$1" in
    --out|--install) MODE="${1#--}"; DIR="${2:-}"; [ $# -ge 2 ] && shift; shift ;;
    --open) OPEN=yes; shift ;;
    *) usage ;;
  esac
done
[ -n "$MODE" ] && [ -n "$DIR" ] || usage
[ "${FLARMONY_BUILD_OS:-$(uname -s)}" = Darwin ] || { echo "error: the macOS app is built on macOS only" >&2; exit 2; }
# CocoaPods comes from Homebrew or a gem; it stops without a UTF-8 locale. The dispatch's PATH is launchd's
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$HOME/.gem/bin"
LANG=en_US.UTF-8; LC_ALL=en_US.UTF-8
export PATH LANG LC_ALL
fl="${FLARMONY_FLUTTER:-$(command -v flutter 2>/dev/null)}"
if [ -z "$fl" ]; then
  for c in "$HOME/development/flutter/bin/flutter" "$HOME/flutter/bin/flutter" "$HOME/fvm/default/bin/flutter" \
           "$HOME/sdk/flutter/bin/flutter" "$HOME/src/flutter/bin/flutter" /opt/homebrew/bin/flutter /usr/local/bin/flutter; do
    [ -x "$c" ] && { fl="$c"; break; }
  done
fi
[ -n "$fl" ] || { echo "error: flutter not found" >&2; exit 1; }
# the release: bin/flarmony's VERSION; the commit: the repository's HEAD, or a tested copy's .sha (.next has no git of
# its own: git would answer for the repository around it), as macapp/build.sh
VER="$(sed -n 's/^VERSION=//p' "$R/bin/flarmony" 2>/dev/null | head -n 1)"
if [ "$(git -C "$R" rev-parse --show-toplevel 2>/dev/null)" = "$R" ]; then SHA="$(git -C "$R" rev-parse --short=10 HEAD 2>/dev/null || true)"
else SHA="$(head -n 1 "$R/.sha" 2>/dev/null || true)"; fi
VER="${VER:-0.0.0}"; SHA="${SHA:-unknown}"
echo "flarmony $VER ($SHA); flutter: $fl; pod: $(command -v pod 2>/dev/null || echo none)"
T="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-macos.XXXXXX")" || exit 1
trap 'rm -rf "$T"' EXIT
cp -R "$HERE/." "$T/desktop" && rm -rf "$T/desktop/build" "$T/desktop/.dart_tool" || exit 1
cd "$T/desktop" || exit 1
fail() { echo "error: $*" >&2; exit 1; }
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
