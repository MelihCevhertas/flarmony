#!/bin/bash
# desktop/fetch-macos.sh: Flarmony.app for macOS from the GitHub Release of this release (3.0.123, PLAN-FLUTTER D4): the
# maintainer's Mac builds it from the tag's tree (desktop/build-macos.sh --as main; until 3.0.129 a macOS job of the CI)
# and puts it on the Release as Flarmony-macos.zip with its SHA-256. build-macos.sh --install --as main comes here first
# (3.0.137: on every Mac, not only on one without Flutter). Unsigned (ad hoc): curl marks no download for Gatekeeper's quarantine, so it opens without "Open Anyway".
#   fetch-macos.sh --out DIR               DIR/Flarmony.app (the self-test's probe)
#   fetch-macos.sh --install DIR [--open]  put in DIR through macapp/install-app.sh, as build-macos.sh --install
# The release is bin/flarmony's VERSION; its commit must be this tree's (a public install is at the tag's commit). The
# repository: origin's github.com/OWNER/REPO, or FLARMONY_RELEASE_URL (the folder that holds v<version>/; tests).
# Exit 0 done, 1 failed, 2 usage or not here (no macOS, no GitHub origin, a private copy), 3 it cannot be had now, a later
# try may (no app on the release yet, the download broke off: 3.0.137), 4 the new app could not be put in place.
set -u
HERE="$(cd "$(dirname "$0")" && pwd -P)"
R="$(cd "$HERE/.." && pwd -P)"
MODE=""; DIR=""; OPEN=no
usage() { echo "usage: fetch-macos.sh --out DIR | --install DIR [--open]" >&2; exit 2; }
while [ $# -gt 0 ]; do
  case "$1" in
    --out|--install) MODE="${1#--}"; DIR="${2:-}"; [ $# -ge 2 ] && shift; shift ;;
    --open) OPEN=yes; shift ;;
    --as) [ "${2:-}" = main ] || usage; shift 2 ;;   # only Flarmony.app itself is on the Release
    *) usage ;;
  esac
done
[ -n "$MODE" ] && [ -n "$DIR" ] || usage
[ "${FLARMONY_BUILD_OS:-$(uname -s)}" = Darwin ] || { echo "error: the macOS app is for macOS only" >&2; exit 2; }
fail() { echo "error: $*" >&2; exit 1; }
VER="$(sed -n 's/^VERSION=//p' "$R/bin/flarmony" 2>/dev/null | head -n 1)"
[ -n "$VER" ] || fail "no VERSION in $R/bin/flarmony"
if [ "$(git -C "$R" rev-parse --show-toplevel 2>/dev/null)" = "$R" ]; then SHA="$(git -C "$R" rev-parse --short=10 HEAD 2>/dev/null || true)"
else SHA="$(head -n 1 "$R/.sha" 2>/dev/null || true)"; fi
base="${FLARMONY_RELEASE_URL:-}"
if [ -z "$base" ]; then
  o="$(git -C "$R" remote get-url origin 2>/dev/null || true)"
  repo="$(printf '%s\n' "$o" | sed -E -n 's#^(https://|ssh://git@|git@)github\.com[:/]([^/]+/[^/]+)$#\2#p' | sed 's/\.git$//')"
  [ -n "$repo" ] || { echo "error: no GitHub origin to fetch the app from (origin: ${o:-none}); build it: desktop/build-macos.sh" >&2; exit 2; }
  # a private copy (its name ends in -private, as in the CI's jobs) is a backup: it has no releases to ask for (3.0.137)
  case "$repo" in *-private) echo "a private copy ($repo) has no release: its app is built here"; exit 2 ;; esac
  base="https://github.com/$repo/releases/download"
fi
url="$base/v$VER/Flarmony-macos.zip"
echo "flarmony $VER (${SHA:-unknown}): the app from $url"
T="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-fetch.XXXXXX")" || exit 1
trap 'rm -rf "$T"' EXIT
# curl, not a browser: no quarantine attribute on what it writes (the self-test checks it on the Mac)
# a download that stands still for 30 seconds is given up and tried again (3.0.137), not after 10 minutes
get() { curl -fsSL --retry 3 --connect-timeout 20 --speed-limit 1000 --speed-time 30 --max-time 600 -o "$2" "$1" 2> "$T/curl.err"; }
later() { echo "not now: $*" >&2; exit 3; }
if ! get "$url" "$T/a.zip"; then
  if grep -q -E 'error: 404|open file' "$T/curl.err" 2>/dev/null; then   # GitHub's 404; file:// in the tests
    echo "not yet: v$VER has no Flarmony-macos.zip on its release (it is put there after the tag; tried again later)" >&2; exit 3
  fi
  later "the download did not come through ($(tail -n 1 "$T/curl.err")); tried again later"
fi
get "$url.sha256" "$T/a.sha256" || later "no $url.sha256: $(tail -n 1 "$T/curl.err")"
want="$(awk '{ print $1; exit }' "$T/a.sha256")"
if command -v shasum > /dev/null 2>&1; then got="$(shasum -a 256 "$T/a.zip" | awk '{ print $1 }')"
else got="$(sha256sum "$T/a.zip" | awk '{ print $1 }')"; fi
[ -n "$want" ] && [ "$got" = "$want" ] || fail "SHA-256: the zip is $got, the release says ${want:-nothing}"
mkdir "$T/x"
if command -v ditto > /dev/null 2>&1; then ditto -x -k "$T/a.zip" "$T/x" || fail "ditto could not open the zip"
else unzip -q "$T/a.zip" -d "$T/x" || fail "unzip could not open the zip"; fi
APP="$T/x/Flarmony.app"; P="$APP/Contents/Info.plist"
[ -f "$P" ] || fail "no Flarmony.app in the zip"
field() { sed -n "/<key>$1<\/key>/{n;s/.*<string>\([^<]*\)<\/string>.*/\1/p;}" "$P"; }
v="$(field CFBundleShortVersionString)"; c="$(field FlarmonyCommit)"; u="$(field FlarmonyUI)"; i="$(field CFBundleIdentifier)"
[ "$v" = "$VER" ] || fail "the release's app is ${v:-of no version}, this tree is $VER"
[ -z "$SHA" ] || [ "$c" = "$SHA" ] || fail "the release's app was built from ${c:-no commit}, this tree is $SHA (build it: desktop/build-macos.sh)"
[ "$u" = flutter ] && [ "$i" = com.letsworktr.flarmony ] || fail "the zip's app is not Flarmony.app itself (${i:-no id}, ${u:-no FlarmonyUI})"
q=none
if command -v xattr > /dev/null 2>&1 && xattr -r "$APP" 2>/dev/null | grep -q com.apple.quarantine; then q=present; fi
echo "fetched: $v ($c), SHA-256 $got, quarantine: $q"
case "$MODE" in
  out)
    { mkdir -p "$DIR" && rm -rf "${DIR:?}/Flarmony.app" && mv "$APP" "$DIR/Flarmony.app"; } || fail "move to $DIR"
    echo "fetched: $DIR/Flarmony.app ($VER, $c)" ;;
  install)
    NEW="$DIR/.Flarmony.app.new"
    { mkdir -p "$DIR" && rm -rf "$NEW" && mv "$APP" "$NEW"; } || fail "move to $DIR"
    /bin/bash "$R/macapp/install-app.sh" "$NEW" "$DIR/Flarmony.app" Flarmony "$VER" "$c" || exit 4
    if [ "$OPEN" = yes ] && ! pgrep -x Flarmony > /dev/null 2>&1; then
      open "$DIR/Flarmony.app" || true
      i=0; while ! pgrep -x Flarmony > /dev/null 2>&1 && [ "$i" -lt 20 ]; do sleep 0.5; i=$((i + 1)); done
      if pgrep -x Flarmony > /dev/null 2>&1; then echo "opened: Flarmony runs"; else echo "not opened: open $DIR/Flarmony.app" >&2; fi
    fi ;;
esac
exit 0
