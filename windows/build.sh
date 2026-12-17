#!/bin/bash
# windows/build.sh [--app DIR] [--out DIR]: Flarmony's Windows setup, Flarmony-Setup.exe, with NSIS's makensis (3.x;
# on Linux `sudo apt install nsis`, as CI does; the .nsi asks for amd64-unicode: a 32-bit setup would see System32
# redirected and no wsl.exe).
#   --app DIR   the Windows app (flutter build windows' Release folder: flarmony_desktop.exe, its DLLs, data/). It goes
#               inside the setup, which then needs no GitHub login (the owner, 17 Dec 2026). Its version is its
#               flarmony-version.txt, or VERSION= in bin/flarmony. Without --app the setup downloads the app with gh.
#   --out DIR   where Flarmony-Setup.exe goes (default windows/out, which git ignores).
# Exit 3: no makensis. The sources (windows/setup/) are what the setup runs on Windows; this only packs them.
set -eu
R="$(cd "$(dirname "$0")/.." && pwd)"
app=""; out="$R/windows/out"
while [ $# -gt 0 ]; do
  case "$1" in
    --app) app="${2:?--app needs a folder}"; shift 2 ;;
    --out) out="${2:?--out needs a folder}"; shift 2 ;;
    *) echo "usage: windows/build.sh [--app DIR] [--out DIR]" >&2; exit 2 ;;
  esac
done
if [ -n "$app" ] && [ ! -f "$app/flarmony_desktop.exe" ]; then
  echo "windows/build.sh: no flarmony_desktop.exe in $app" >&2; exit 1
fi
command -v makensis > /dev/null 2>&1 || { echo "windows/build.sh: makensis not found (Linux: sudo apt install nsis)" >&2; exit 3; }
w="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-setup.XXXXXX")"
trap 'rm -rf "$w"' EXIT
for f in installer.nsi setup.ps1 setup-work.ps1 setup-admin.ps1 setup-root.sh setup-user.sh flarmony.ico; do
  cp "$R/windows/setup/$f" "$w/$f"
done
v=""
if [ -n "$app" ]; then
  mkdir "$w/app"
  cp -R "$app"/. "$w/app/"
  if [ ! -s "$w/app/flarmony-version.txt" ]; then
    printf 'v%s\n' "$(sed -n 's/^VERSION=//p' "$R/bin/flarmony" | head -n 1)" > "$w/app/flarmony-version.txt"
  fi
  v="$(head -n 1 "$w/app/flarmony-version.txt")"
fi
mkdir -p "$out"
if ! log="$(cd "$w" && makensis -V2 installer.nsi 2>&1)"; then
  printf '%s\n' "$log" >&2
  echo "windows/build.sh: makensis failed" >&2; exit 1
fi
mv "$w/Flarmony-Setup.exe" "$out/Flarmony-Setup.exe"
echo "SETUP $out/Flarmony-Setup.exe $(wc -c < "$out/Flarmony-Setup.exe" | tr -d ' ') bytes, app: ${v:-none (downloads it with gh)}"
