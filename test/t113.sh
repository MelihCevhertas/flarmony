# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, $T, $ROOT): 3.0.113, the Windows setup in the
# repository (windows/), built by windows/build.sh here and by CI with the Windows app inside (the owner, 17 Dec 2026:
# "Setup.exe'yi git'e al"; until then its sources were only outside the repository).
echo "== 3.0.113: the Windows setup lives in windows/ and CI builds Flarmony-Setup.exe with the app inside; install.sh says why"
W13="$T/e113"; mkdir -p "$W13/nomake" "$W13/app/data" "$W13/noexe"
ln -s "$(command -v dirname)" "$W13/nomake/dirname"
printf 'MZ' > "$W13/app/flarmony_desktop.exe"; printf 'x' > "$W13/app/flutter_windows.dll"; printf 'y' > "$W13/app/data/icudtl.dat"
for f in installer.nsi setup.ps1 setup-work.ps1 setup-admin.ps1 setup-root.sh setup-user.sh flarmony.ico; do
  ok "windows/setup/$f is in the repository" '[ -s "$ROOT/windows/setup/$f" ]'
done
# Windows PowerShell 5.1 reads a .ps1 without a byte order mark as the machine's ANSI page: the Turkish words break
for f in setup.ps1 setup-work.ps1 setup-admin.ps1 installer.nsi; do
  ok "windows/setup/$f starts with UTF-8's byte order mark" '[ "$(head -c 3 "$ROOT/windows/setup/$f" | od -An -tx1 | tr -d " \n")" = efbbbf ]'
done
ok "the WSL scripts are executable"                         '[ -x "$ROOT/windows/setup/setup-root.sh" ] && [ -x "$ROOT/windows/setup/setup-user.sh" ] && [ -x "$ROOT/windows/build.sh" ]'
ok "the setup clones from install.sh's address, its owner/name derived from it" 'grep -q "^REPO_URL=\"\${FLARMONY_REPO_URL:-https://github.com/" "$ROOT/windows/setup/setup-user.sh" && grep -q "^REPO=\"\${REPO_URL#https://github.com/}\"" "$ROOT/windows/setup/setup-user.sh" && grep -q "clone -q --depth 1 \"\$REPO_URL.git\"" "$ROOT/windows/setup/setup-user.sh"'
ok "git ignores the built setup and a local app folder"     'grep -qx "windows/out/" "$ROOT/.gitignore" && grep -qx "windows/setup/app/" "$ROOT/.gitignore"'
check "build.sh: no makensis, exit 3 and what to install"   3 'makensis not found \(Linux: sudo apt install nsis\)' env PATH="$W13/nomake" /bin/bash "$ROOT/windows/build.sh" --out "$W13/out0"
check "build.sh: --app without the app's exe stops first"  1 'no flarmony_desktop\.exe in .*/noexe$' env PATH="$W13/nomake" /bin/bash "$ROOT/windows/build.sh" --app "$W13/noexe" --out "$W13/out1"
if command -v makensis > /dev/null 2>&1; then
  v13="$(sed -n 's/^VERSION=//p' "$ROOT/bin/flarmony" | head -n 1)"
  check "build.sh: without --app, a setup that downloads the app" 0 '^SETUP .*/Flarmony-Setup\.exe [0-9]+ bytes, app: none' bash "$ROOT/windows/build.sh" --out "$W13/out2"
  check "build.sh: --app, the app inside, its version from bin/flarmony" 0 "^SETUP .*/Flarmony-Setup\\.exe [0-9]+ bytes, app: v${v13//./\\.}\$" bash "$ROOT/windows/build.sh" --app "$W13/app" --out "$W13/out3"
  ok "… a Windows program (PE)"                             '[ "$(head -c 2 "$W13/out3/Flarmony-Setup.exe")" = MZ ]'
  ok "… the app's folder left as it was (no version file written into it)" '[ ! -e "$W13/app/flarmony-version.txt" ]'
  printf 'v9.9.9\n' > "$W13/app/flarmony-version.txt"
  check "build.sh: the app's own flarmony-version.txt wins"  0 'app: v9\.9\.9$' bash "$ROOT/windows/build.sh" --app "$W13/app" --out "$W13/out4"
else
  echo "SKIP  windows/build.sh's builds (no makensis here; CI's Linux legs install nsis)"
fi
# the scripts that run in WSL, under bash: they parse (shellcheck runs on them in tools/lint.sh)
check "setup-root.sh and setup-user.sh parse"               0 '^parsed$' bash -c 'bash -n "$1" && bash -n "$2" && bash -n "$3" && echo parsed' _ "$ROOT/windows/setup/setup-root.sh" "$ROOT/windows/setup/setup-user.sh" "$ROOT/windows/build.sh"
if command -v pwsh > /dev/null 2>&1; then
  cat > "$W13/parse.ps1" << 'EOF_PS'
$bad = 0
foreach ($f in $args) {
  $t = $null; $e = $null
  [void][System.Management.Automation.Language.Parser]::ParseFile($f, [ref]$t, [ref]$e)
  foreach ($x in $e) { $bad++; "{0}:{1}: {2}" -f $f, $x.Extent.StartLineNumber, $x.Message }
}
if ($bad -eq 0) { 'parsed' } else { exit 1 }
EOF_PS
  check "the setup's PowerShell parses (pwsh)"              0 '^parsed$' pwsh -NoProfile -NonInteractive -File "$W13/parse.ps1" "$ROOT/windows/setup/setup.ps1" "$ROOT/windows/setup/setup-work.ps1" "$ROOT/windows/setup/setup-admin.ps1"
else
  echo "SKIP  the setup's PowerShell parse (no pwsh here)"
fi
# CI: the setup job takes the Windows leg's app and uploads Flarmony-Setup.exe; the tests' Linux legs have NSIS
ok "desktop.yml: a setup job after the app's build"         'grep -q "^  setup:" "$ROOT/.github/workflows/desktop.yml" && grep -q "needs: desktop" "$ROOT/.github/workflows/desktop.yml"'
ok "… it downloads the Windows app"                         'grep -A3 "actions/download-artifact" "$ROOT/.github/workflows/desktop.yml" | grep -q "name: flarmony-desktop-windows"'
ok "… builds with windows/build.sh --app"                   'grep -q "bash windows/build.sh --app" "$ROOT/.github/workflows/desktop.yml"'
ok "… and uploads flarmony-setup-windows"                   'grep -q "name: flarmony-setup-windows" "$ROOT/.github/workflows/desktop.yml"'
ok "… runs even when an Ubuntu leg failed, not when cancelled" 'grep -A8 "^  setup:" "$ROOT/.github/workflows/desktop.yml" | grep -qF -- "if: \${{ !cancelled() &&"'
ok "tests.yml: NSIS on the Linux legs"                      'grep -q "apt-get install -y nsis" "$ROOT/.github/workflows/tests.yml"'
ok "the setup's version is one: installer.nsi's and setup.ps1's" '[ -n "$(sed -n "s/^!define VERSION \"\(.*\)\"/\1/p" "$ROOT/windows/setup/installer.nsi")" ] && [ "$(sed -n "s/^!define VERSION \"\(.*\)\"/\1/p" "$ROOT/windows/setup/installer.nsi")" = "$(sed -n "s/^\$Version = .\(.*\)./\1/p" "$ROOT/windows/setup/setup.ps1")" ]'
# install.sh on a Mac without Apple's Command Line Tools, and a clone that fails (a Mac at work, 17 Dec 2026: "could
# not clone … (log in once: gh auth login)" for the public repository, git's own words thrown away)
mkdir -p "$W13/ib" "$W13/ih"
cat > "$W13/ib/xs-none" << EOF_XS
#!/bin/sh
echo "\$*" >> "$W13/xs.calls"
[ "\$1" = -p ] && { echo "xcode-select: error: unable to get active developer directory" >&2; exit 2; }
exit 0
EOF_XS
cat > "$W13/ib/git" << 'EOF_G'
#!/bin/sh
[ "$1" = --version ] && { echo "git version 2.50.1"; exit 0; }
echo "Cloning into 'x'..." >&2
echo "fatal: unable to access 'https://github.com/o/r.git/': Could not resolve host: github.com" >&2
exit 128
EOF_G
printf '#!/bin/sh\nexit 1\n' > "$W13/ib/gh"
chmod +x "$W13/ib/xs-none" "$W13/ib/git" "$W13/ib/gh"
check "install.sh, a Mac without Command Line Tools: said, exit 1" 1 "Apple's Command Line Tools are not installed" env HOME="$W13/ih" FLARMONY_PLATFORM=macos FLARMONY_XCODE_SELECT="$W13/ib/xs-none" bash "$ROOT/install.sh" --to "$W13/ih/flarmony"
ok "… their installer asked for (xcode-select --install)"   'grep -qx -- "--install" "$W13/xs.calls"'
ok "… nothing cloned"                                       '[ ! -e "$W13/ih/flarmony" ]'
check "install.sh, a clone that fails: git's own words"    1 '^install\.sh: could not clone https://github\.com/o/r\.git \(git: fatal: unable to access .*Could not resolve host: github\.com\)$' env HOME="$W13/ih" PATH="$W13/ib:$PATH" FLARMONY_PLATFORM=linux bash "$ROOT/install.sh" --from https://github.com/o/r.git --to "$W13/ih/flarmony"
check "… the public repository needs no login: said"       1 'needs no login: check the network' env HOME="$W13/ih" PATH="$W13/ib:$PATH" FLARMONY_PLATFORM=linux bash "$ROOT/install.sh" --from https://github.com/o/r.git --to "$W13/ih/flarmony"
absent "… no gh login asked for a public clone as the first word" '^install\.sh: .*log in once' env HOME="$W13/ih" PATH="$W13/ib:$PATH" FLARMONY_PLATFORM=linux bash "$ROOT/install.sh" --from https://github.com/o/r.git --to "$W13/ih/flarmony"
check "… another address: git's words too"                 1 '^install\.sh: could not clone https://example\.invalid/r\.git \(git: fatal: .*\)$' env HOME="$W13/ih" PATH="$W13/ib:$PATH" FLARMONY_PLATFORM=linux bash "$ROOT/install.sh" --from https://example.invalid/r.git --to "$W13/ih/flarmony"
# the suite itself under a TMPDIR that does not exist: it stops before any test (17 Dec 2026: it ran with an empty $T)
check "run_tests.sh, a TMPDIR that does not exist: stops, exit 2" 2 'no temp folder under .*/no-such-dir .*nothing run$' env TMPDIR="$W13/no-such-dir" bash "$ROOT/test/run_tests.sh"
