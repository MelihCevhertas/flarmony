#!/bin/bash
# Builds Flarmony.app into ~/Applications and starts it. Needs Xcode or the Command Line Tools (swiftc); macOS 13+.
# Run again after every change in macapp/Sources (the app is all the .swift files there, built together).
# build.sh --preview DIR: a preview for a screen check instead (2.6.1): "Flarmony Preview.app" in DIR, its own
# bundle id and process name, so the owner's own app in ~/Applications is neither replaced nor stopped.
# build.sh --update: what the dispatch runs when a release changed the app (3.0.35): it is built beside the old one
# first and swapped in only when the build succeeded (the old one stays as .Flarmony.app.previous), and opened again
# only if it was running. Every build carries the commit it was built from (FlarmonyCommit; doctor compares it).
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
# the bundle id: com.letsworktr.flarmony since 3.0.72 (the app moves its settings from the old one, Identity in Tools.swift)
NAME=Flarmony; ID=com.letsworktr.flarmony; APP="$HOME/Applications/Flarmony.app"; UPDATE=no
if [ "${1:-}" = --preview ]; then
  NAME=FlarmonyPreview; ID=com.letsworktr.flarmony.preview; APP="${2:?--preview needs a folder}/Flarmony Preview.app"
elif [ "${1:-}" = --update ]; then UPDATE=yes; fi
FINAL="$APP"
# the commit: the repo's HEAD, or a tested copy's .sha (.next has no git of its own: git would answer for the repo
# around it)
R="$(cd "$HERE/.." && pwd -P)"
if [ "$(git -C "$R" rev-parse --show-toplevel 2>/dev/null)" = "$R" ]; then SHA="$(git -C "$R" rev-parse --short=10 HEAD 2>/dev/null || true)"
else SHA="$(head -n 1 "$R/.sha" 2>/dev/null || true)"; fi
if ! command -v xcrun >/dev/null 2>&1; then
  echo "xcrun not found: install Xcode or run: xcode-select --install" >&2
  exit 1
fi
if [ "$UPDATE" = yes ]; then APP="$(dirname "$FINAL")/.Flarmony.app.new"
else pkill -x "$NAME" 2>/dev/null || true; fi
mkdir -p "$(dirname "$APP")"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
xcrun --sdk macosx swiftc -O -parse-as-library -target "$(uname -m)-apple-macos13.0" \
  -o "$APP/Contents/MacOS/$NAME" "$HERE"/Sources/*.swift
# the app's version is the release it is built from (3.0.10): bin/flarmony's VERSION; doctor compares the two
VER="$(sed -n 's/^VERSION=//p' "$HERE/../bin/flarmony" 2>/dev/null | head -n 1)"
sed -e "s|<string>com.letsworktr.flarmony</string>|<string>$ID</string>|" \
    -e "s|<string>Flarmony</string>|<string>$NAME</string>|g" \
    -e "/<key>CFBundleShortVersionString<\/key>/{n;s|<string>[^<]*</string>|<string>${VER:-1.0}</string>|;}" \
    -e "/<key>CFBundleVersion<\/key>/{n;s|<string>[^<]*</string>|<string>${VER:-1}</string>|;}" \
    -e "s|^</dict>|	<key>FlarmonyCommit</key>\\
	<string>${SHA:-unknown}</string>\\
</dict>|" \
    "$HERE/Info.plist" > "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
iconutil -c icns "$HERE/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns" 2>/dev/null \
  || echo "iconutil failed: the app runs with the default icon" >&2
codesign --force --sign - "$APP" >/dev/null 2>&1 || echo "codesign failed (the app may still run)" >&2
if [ "$UPDATE" = yes ]; then
  bash "$HERE/install-app.sh" "$APP" "$FINAL" "$NAME" "${VER:-?}" "${SHA:-?}"
  exit $?
fi
echo "built: $APP"
open "$APP"
