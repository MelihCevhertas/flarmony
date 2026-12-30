# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, $T, $CS, $ROOT, $LOGF): 3.0.137 (the owner, 30
# Dec: "let us do this so that no problem comes up … at the very first step"): a new user's Mac gets the release's ready
# app, whatever else is on it; what cannot be had now comes later by itself; install.sh waits for Apple's tools.
echo "== 3.0.137: a new Mac's first step"
reset; mkdir -p "$FLARMONY_STATE_DIR"
W137="$T/w137"; rm -rf "$W137"; mkdir -p "$W137/bin" "$W137/apps"
# stand-ins: a fetch that ends as told, a Flutter, an xcodebuild and a pod that are there or not
printf '#!/bin/bash\necho "fetch: $*" >> "%s/calls"\nr="$(cat "%s/fetch.rc")"\n[ "$r" = 3 ] && echo "not now: the download did not come through (x)" >&2\n[ "$r" = 0 ] && echo "fetched: 9.9.9 (abc)"\nexit "$r"\n' "$W137" "$W137" > "$W137/fetch.sh"
printf '#!/bin/sh\necho "flutter: $*" >> "%s/calls"\necho "this Flutter cannot build" >&2\nexit 1\n' "$W137" > "$W137/flutter"
printf '#!/bin/sh\nexit 0\n' > "$W137/yes"; printf '#!/bin/sh\necho "xcode-select: error: tool xcodebuild requires Xcode" >&2\nexit 1\n' > "$W137/no"; chmod +x "$W137/flutter" "$W137/yes" "$W137/no"
b137() {  # b137 <fetch's exit> <flutter|none> <xcodebuild yes|no> <pod yes|no> [arguments]: build-macos.sh as init --app and the dispatch call it
  local r="$1" f="$2" x="$3" p="$4"; shift 4
  echo "$r" > "$W137/fetch.rc"; : > "$W137/calls"; [ "$f" = none ] || f="$W137/flutter"; [ "$p" = yes ] && p="$W137/yes" || p="$W137/nopod"
  env FLARMONY_BUILD_OS=Darwin FLARMONY_FETCH="$W137/fetch.sh" FLARMONY_FLUTTER="$f" FLARMONY_XCODEBUILD="$W137/$x" FLARMONY_POD="$p" \
    bash "$ROOT/desktop/build-macos.sh" --install "$W137/apps" --as main "$@"
}
check "a Mac with Flutter, no Xcode, no CocoaPods: the release's ready app" 0 '^fetched: ' b137 0 flutter no no --open
ok "… Flutter not even asked"                               '[ "$(cat "$W137/calls")" = "fetch: --install $W137/apps --open" ]' "$W137/calls"
check "a Mac with all three: the ready app too"             0 '^fetched: ' b137 0 flutter yes yes
absent "… nothing built"                                    'flutter: ' cat "$W137/calls"
check "--build: built here, the release not asked"          1 '^error: flutter create$' b137 0 flutter yes yes --build
absent "… "                                                 'fetch: ' cat "$W137/calls"
check "no app to be had now, no Flutter: exit 3, tried again" 3 '^not now: ' b137 3 none yes yes
check "… Flutter without Xcode: the same, no build that must fail" 3 '^not now: ' b137 3 flutter no yes
absent "… "                                                 'flutter: ' cat "$W137/calls"
check "… Flutter, Xcode and CocoaPods: built here"          3 '^no ready app \(above\): built here$' b137 3 flutter yes yes
check "… and when that fails, tried again later too"        3 '^error: flutter create$' b137 3 flutter yes yes
check "a release without a usable app, nothing to build with: what is missing is named" 1 '^error: no ready app \(above\), and none can be built here without Xcode, CocoaPods$' b137 1 flutter no no
check "a private copy (exit 2): built here, a failure is one" 1 '^error: flutter create$' b137 2 flutter yes yes
check "it came but could not be put in place: no second try by a build" 1 '' b137 4 flutter yes yes
absent "… "                                                 'flutter: ' cat "$W137/calls"
# fetch-macos.sh: a private copy asks GitHub for nothing; a download that breaks off is no failure of the release
G137="$W137/g"; mkdir -p "$G137/desktop" "$G137/bin" "$W137/cb"; cp "$ROOT/desktop/fetch-macos.sh" "$G137/desktop/"; printf 'VERSION=9.9.9\n' > "$G137/bin/flarmony"
git -C "$G137" init -q; git -C "$G137" -c user.name=t -c user.email=t@t commit -q --allow-empty -m x
git -C "$G137" remote add origin git@github.com:someone/flarmony-private.git
printf '#!/bin/sh\necho asked >> "%s/curl.calls"\necho "curl: (28) Operation too slow" >&2\nexit 28\n' "$W137" > "$W137/cb/curl"; chmod +x "$W137/cb/curl"; : > "$W137/curl.calls"
g137() { env PATH="$W137/cb:$PATH" FLARMONY_BUILD_OS=Darwin bash "$G137/desktop/fetch-macos.sh" --out "$W137/o"; }
check "a private copy: no release to ask for"               2 '^a private copy \(someone/flarmony-private\) has no release: its app is built here$' g137
ok "… and GitHub not asked"                                 '[ ! -s "$W137/curl.calls" ]'
git -C "$G137" remote set-url origin https://github.com/someone/flarmony.git
check "a download that stands still: later, not failed"     3 '^not now: the download did not come through \(curl: \(28\) Operation too slow\); tried again later$' g137
check "… given up after 30 seconds of standing still"       0 '--speed-limit 1000 --speed-time 30' cat "$ROOT/desktop/fetch-macos.sh"
# init --app: what cannot be had now is brought and opened by the dispatch
H137="$W137/home"; mkdir -p "$H137/bin"; printf '#!/bin/sh\n[ "$1" = --help ] && { echo "  --session-id"; echo "  --settings"; }\nexit 0\n' > "$H137/bin/claude"; chmod +x "$H137/bin/claude"
mkdir -p "$W137/conf"
I137() { env -u FLARMONY_CLAUDE -u FLARMONY_CODEX HOME="$H137" PATH="$H137/bin:$PATH" FLARMONY_STATE_DIR="$H137/st" FLARMONY_CONF_DIR="$W137/conf" FLARMONY_LAUNCH_AGENTS="$H137/la" \
  FLARMONY_LAUNCHCTL=true FLARMONY_PLATFORM=macos FLARMONY_PKILL=true FLARMONY_APP_RUNS=false FLARMONY_APP_OPEN=true FLARMONY_APP_BUILD="$W137/app.sh" "$CS" "$@"; }
# this tree's commit as the core sees it: its own repository's, or a tested copy's .sha (.next lies inside another one)
if [ "$(git -C "$ROOT" rev-parse --show-toplevel 2> /dev/null)" = "$(cd "$ROOT" && pwd -P)" ]; then R137="$(git -C "$ROOT" rev-parse --short=10 HEAD)"
else R137="$(head -n 1 "$ROOT/.sha" 2> /dev/null)"; fi
cat > "$W137/app.sh" <<EOF_A
#!/bin/bash
echo "args: \$*" >> "$W137/app.calls"
case "\$(cat "$W137/app.mode")" in
  later) echo "not now: the download did not come through (x); tried again later" >&2; exit 3 ;;
  shut) echo "fetched: 9.9.9 (abc)"; echo "not opened: open x" >&2 ;;
  *) echo "fetched: 9.9.9 (abc)"; echo "opened: Flarmony runs" ;;
esac
[ "\$1" = --install ] || exit 0
mkdir -p "\$2/Flarmony.app/Contents"
printf '<dict>\n\t<key>CFBundleShortVersionString</key>\n\t<string>%s</string>\n\t<key>FlarmonyCommit</key>\n\t<string>%s</string>\n\t<key>FlarmonyUI</key>\n\t<string>flutter</string>\n</dict>\n' "\$(sed -n 's/^VERSION=//p' "$CS" | head -n 1)" "$R137" > "\$2/Flarmony.app/Contents/Info.plist"
EOF_A
echo ready > "$W137/app.mode"; : > "$W137/app.calls"
check "init --app: the ready app, opened"                   0 "^OK    app: the release's ready app, in ~/Applications and opened\$" I137 init --app --no-agents
echo shut > "$W137/app.mode"
check "… it did not open by itself: how to"                 0 "^OK    app: the release's ready app, in ~/Applications; it did not open by itself: open it from there\$" I137 init --app --no-agents
echo later > "$W137/app.mode"
I137 init --app --no-agents > "$W137/init.out" 2>&1
check "not to be had now: said why, and that it comes by itself" 0 "^WARN  app: the download did not come through \(x\); tried again later\. Flarmony's background job tries again and opens it when it is here\$" cat "$W137/init.out"
absent "… nothing left to do for it"                        '^- the app:' cat "$W137/init.out"
check "… flarmony app: wanted"                              0 '^APP wanted: no Flarmony\.app yet ' I137 app status
check "… without a dispatch job: the same command again"    0 'Run the same command again in a few minutes$' I137 init --app --no-agents --no-scheduler
w137() { local i=0; while [ "$i" -lt 80 ]; do [ -f "$H137/st/app/current" ] || return 0; sleep 0.25; i=$((i + 1)); done; return 1; }
: > "$W137/app.calls"; I137 dispatch > /dev/null 2>&1; w137
check "the next dispatch tries"                             0 '^args: --install .*/home/Applications --as main --open$' cat "$W137/app.calls"
check "… still not: tried again, no failure of the release" 0 ' APP-UPDATE-FAILED id=.* rc=3 ' cat "$H137/st/events.log"
I137 dispatch > /dev/null 2>&1; w137
ok "… 30 minutes later, not at every dispatch"              '[ "$(grep -c . "$W137/app.calls")" = 1 ]' "$W137/app.calls"
echo ready > "$W137/app.mode"; touch -t 200001010000 "$H137/st/app/wait"
I137 dispatch > /dev/null 2>&1; w137
check "… then it is there: put in and opened"               0 ' APP-UPDATE-START id=.* from=- from_sha=-$' cat "$H137/st/events.log"
ok "… in ~/Applications"                                    '[ -f "$H137/Applications/Flarmony.app/Contents/Info.plist" ] && grep -q " APP-UPDATED " "$H137/st/events.log"' "$H137/st/events.log"
I137 dispatch > /dev/null 2>&1; w137
ok "… and that is the end of it"                            '[ ! -f "$H137/st/app/wanted" ] && [ "$(grep -c . "$W137/app.calls")" = 2 ]' "$W137/app.calls"
rm -rf "$H137/Applications/Flarmony.app"; I137 dispatch > /dev/null 2>&1; w137
ok "an app its owner removed stays removed"                 '[ ! -e "$H137/Applications/Flarmony.app" ]'
# install.sh: Apple's tools are waited for; a git that does not run says why
mkdir -p "$W137/dev/usr/bin"; ln -sf "$(command -v git)" "$W137/dev/usr/bin/git"
printf '#!/bin/sh\necho "$*" >> "%s/xs.calls"\n[ "$1" = -p ] || exit 0\nn="$(cat "%s/xs.n")"; echo $((n + 1)) > "%s/xs.n"\n[ "$n" -ge 3 ] || exit 2\necho "%s/dev"\n' "$W137" "$W137" "$W137" "$W137" > "$W137/xs"; chmod +x "$W137/xs"
i137() { env HOME="$W137/ih" FLARMONY_PLATFORM=macos FLARMONY_XCODE_SELECT="$W137/xs" FLARMONY_INSTALL_STEP=0 "$@"; }
mkdir -p "$W137/ih/taken"; echo 0 > "$W137/xs.n"
check "Apple's tools missing, in a terminal: waited for, then on" 1 "^OK    Apple's Command Line Tools are in\$" i137 FLARMONY_INSTALL_WAIT=20 bash "$ROOT/install.sh" --to "$W137/ih/taken"
ok "… their window asked for once"                          '[ "$(grep -cx -- "--install" "$W137/xs.calls")" = 1 ]' "$W137/xs.calls"
echo -999 > "$W137/xs.n"
check "… never in: said, not waited for for ever"           1 'When they are in, run this again\.$' i137 FLARMONY_INSTALL_WAIT=2 bash "$ROOT/install.sh" --to "$W137/ih/taken"
mkdir -p "$W137/lic"; printf '#!/bin/sh\necho "You have not agreed to the Xcode license agreements. Please run sudo xcodebuild -license" >&2\nexit 69\n' > "$W137/lic/git"; chmod +x "$W137/lic/git"
l137() { env HOME="$W137/ih" PATH="$W137/lic:$PATH" FLARMONY_PLATFORM=linux bash "$ROOT/install.sh" --to "$W137/ih/new"; }
check "Xcode's license not agreed to: git's own words"      1 '^  You have not agreed to the Xcode license agreements' l137
check "… and the command for it"                            1 'sudo xcodebuild -license accept' l137
absent "… not a word about the network"                     'check the network' l137
Y137="$ROOT/.github/workflows/install.yml"
ok "a clean Mac at GitHub runs the README's command, started by hand only" 'grep -q "workflow_dispatch:" "$Y137" && ! grep -qE "^  (push|schedule|pull_request):" "$Y137" && grep -q "bash /tmp/flarmony-install.sh --app" "$Y137" && grep -q "endsWith(github.repository, .-private.)" "$Y137"'
ok "the self-test does too, in a scratch HOME, this Mac's app and job untouched" 'grep -q "result install-public" "$ROOT/test/selftest.sh" && grep -q "FLARMONY_LAUNCHCTL=true FLARMONY_LAUNCH_AGENTS=\"\$X/home/Library/LaunchAgents\" /bin/bash \"\$X/install.sh\" --app" "$ROOT/test/selftest.sh"'
rm -rf "$W137"
reset
