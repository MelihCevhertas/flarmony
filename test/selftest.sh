#!/bin/bash
# The Mac self-test (flarmony selftest): what only this Mac can check. Run by `flarmony _selftest-run` with
# /bin/bash 3.2 from the folder under test; $1 is the prefix for side files (<prefix>.claude_help, …).
# Prints RESULT|<check>|<exit status>|<detail> lines; exits 0 only when every required check passed.
set -u
P="${1:-${TMPDIR:-/tmp}/flarmony-selftest}"
cd "$(dirname "$0")/.." || exit 2
# launchd's PATH is short: add the usual places of claude, codex, gh, brew tools
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$HOME/.npm-global/bin:$HOME/.bun/bin:$HOME/.cargo/bin"
export PATH
fails=0
result() { printf 'RESULT|%s|%s|%s\n' "$1" "$2" "$3"; }
need() {  # need <name> <exit status> <detail>: a required check
  result "$1" "$2" "$3"; [ "$2" = 0 ] || fails=$((fails + 1))
}

echo "== probes (informational)"
result bash 0 "/bin/bash $(/bin/bash -c 'echo "$BASH_VERSION"' 2>/dev/null)"   # the shell the suite runs on (3.0.35)
cb="${FLARMONY_CLAUDE_BIN:-}"; [ -n "$cb" ] && [ -x "$cb" ] || cb="$(command -v claude 2>/dev/null)"
if [ -n "$cb" ]; then
  "$cb" --help > "$P.claude_help" 2>&1; result claude-help $? "$cb"
  result claude-version 0 "$("$cb" --version 2>/dev/null | head -n 1)"
  if grep -q -- '--settings' "$P.claude_help"; then result claude-settings-flag 0 yes; else result claude-settings-flag 1 no; fi
else
  result claude-help 1 "claude not found"
fi
cx="$(command -v codex 2>/dev/null)"
if [ -z "$cx" ]; then   # Codex can also come inside its app (Codex.app, ChatGPT.app) or an editor extension
  for app in /Applications/*.app "$HOME"/Applications/*.app; do
    case "${app##*/}" in *[Cc]odex*|*ChatGPT*)
      result codex-app 0 "$app"
      c="$(find "$app/Contents" -maxdepth 6 -type f -name codex -perm -u+x 2>/dev/null | head -n 1)"
      [ -n "$c" ] && { cx="$c"; result codex-in-app 0 "$c"; } ;;
    esac
  done
fi
if [ -z "$cx" ]; then
  for c in /Applications/Codex.app/Contents/Resources/codex "$HOME"/.nvm/versions/node/*/bin/codex "$HOME/.volta/bin/codex" \
    "$HOME"/.vscode/extensions/openai.chatgpt-*/bin/*/codex "$HOME"/.cursor/extensions/openai.chatgpt-*/bin/*/codex; do
    [ -x "$c" ] && { cx="$c"; break; }
  done
fi
if [ -d "$HOME/.codex" ]; then   # names only, never a file that may hold a login
  names=""; for f in "$HOME"/.codex/*; do b="${f##*/}"; case "$b" in *auth*|*token*|*cred*|'*') ;; *) names="$names $b" ;; esac; done
  result codex-home 0 "$(printf '%s' "$names" | cut -c1-200)"
fi
if [ -n "$cx" ]; then
  "$cx" --help > "$P.codex_help" 2>&1; result codex-help $? "$cx"
  "$cx" exec --help > "$P.codex_exec_help" 2>&1; result codex-exec-help $? "$cx"
  "$cx" exec review --help > "$P.codex_review_help" 2>&1; result codex-review-help $? "$cx"
  result codex-version 0 "$("$cx" --version 2>/dev/null | head -n 1)"
  # the flags lib/78-agents.sh gives codex exec (2.7.0): a CLI update that drops one shows here first
  for fl in --approve-for-me --add-dir --ephemeral --cd; do
    grep -q -- "$fl" "$P.codex_exec_help" || { result codex-exec-flags 1 "codex exec has no $fl"; fl=missing; break; }
  done
  [ "$fl" = missing ] || result codex-exec-flags 0 "--approve-for-me --add-dir --ephemeral --cd"
  # the write profile a Codex run gets (M2, lib/78-agents.sh): probed in temporary folders with a state folder of its
  # own, so nothing real changes (informational: a Codex run probes again before it starts)
  ws="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-ws.XXXXXX")"
  w="$(FLARMONY_STATE_DIR="$ws" FLARMONY_CODEX="$cx" /bin/bash bin/flarmony _codex-writescope 2>&1 | tail -n 1)"; rm -rf "$ws"
  case "$w" in ok\ *) result codex-write-scope 0 "${w#ok }" ;; *) result codex-write-scope 1 "$w" ;; esac
else
  result codex-help 1 "codex not found"
fi
# the Antigravity CLI (M3; the owner chose it after Codex): what this one takes, kept beside the
# results (<prefix>.agy_help, .agy_settings_help) for the motor's adapter. Informational; agy is not started for work
ag="$(command -v agy 2>/dev/null)"
if [ -n "$ag" ]; then
  "$ag" --help < /dev/null > "$P.agy_help" 2>&1; result agy-help $? "$ag"
  result agy-version 0 "$("$ag" --version < /dev/null 2>/dev/null | head -n 1)"
  if grep -q -- '--settings' "$P.agy_help"; then result agy-settings-flag 0 yes; else result agy-settings-flag 1 no; fi
  if grep -q -- '--sandbox' "$P.agy_help"; then result agy-sandbox-flag 0 yes; else result agy-sandbox-flag 1 no; fi
  names=""   # names only, never a file that may hold a login (as ~/.codex above)
  for f in "$HOME"/.gemini/antigravity-cli/*; do b="${f##*/}"; case "$b" in *[Tt]oken*|*[Cc]red*|*[Aa]uth*|*[Kk]ey*|'*') ;; *) names="$names $b" ;; esac; done
  result agy-home 0 "$(printf '%s' "$names" | cut -c1-300)"
  # M3 (3.0.89): does its workspace hook run and stop a step in a headless run? Once per agy version (one short model
  # call; then the kept answer); what the hook got and agy's answer go beside the results
  w="$(/bin/bash bin/flarmony _agy-probe 2>&1 | tail -n 1)"
  case "$w" in ok\ *) result agy-hook-probe 0 "${w#ok }" ;; *) result agy-hook-probe 1 "$w" ;; esac
  cp "${FLARMONY_STATE_DIR:-$HOME/.flarmony-state}/agy_probe.d/hook.in" "$P.agy_hook_in" 2> /dev/null
  cp "${FLARMONY_STATE_DIR:-$HOME/.flarmony-state}/agy_probe.d/out.txt" "$P.agy_out" 2> /dev/null
  # 3.0.90: its tool names and their arguments (for the adapter's guard), its JSON answer, its quota and models
  w="$(/bin/bash bin/flarmony _agy-tools 2>&1 | tail -n 1)"
  case "$w" in ok\ *) result agy-tools 0 "${w#ok }" ;; *) result agy-tools 1 "$w" ;; esac
  cp "${FLARMONY_STATE_DIR:-$HOME/.flarmony-state}/agy_tools.d/hook.in" "$P.agy_tools_in" 2> /dev/null
  cp "${FLARMONY_STATE_DIR:-$HOME/.flarmony-state}/agy_tools.d/out.json" "$P.agy_tools_out" 2> /dev/null
  cp "${FLARMONY_STATE_DIR:-$HOME/.flarmony-state}/agy_tools.d/err.txt" "$P.agy_tools_err" 2> /dev/null
  cp "${FLARMONY_STATE_DIR:-$HOME/.flarmony-state}/agy_tools.d/post.in" "$P.agy_tools_post" 2> /dev/null
  cp "${FLARMONY_STATE_DIR:-$HOME/.flarmony-state}/agy_tools.d/transcript.jsonl" "$P.agy_transcript" 2> /dev/null
  perl -e 'alarm 30; exec @ARGV' "$ag" usage < /dev/null > "$P.agy_usage" 2>&1; result agy-usage $? "$(head -n 1 "$P.agy_usage" | cut -c1-200)"
  perl -e 'alarm 30; exec @ARGV' "$ag" models < /dev/null > "$P.agy_models" 2>&1; result agy-models $? "$(grep -c . "$P.agy_models") line(s)"
else
  result agy-help 1 "agy not found"
fi
# local models (M4; the owner's order: after Antigravity): OpenCode and Ollama when they are here,
# and the machine's memory (what size of model it can hold). Informational; no model is started
oc="$(command -v opencode 2>/dev/null)"; [ -n "$oc" ] || { [ -x "$HOME/.opencode/bin/opencode" ] && oc="$HOME/.opencode/bin/opencode"; }
if [ -n "$oc" ]; then
  perl -e 'alarm 30; exec @ARGV' "$oc" --help < /dev/null > "$P.opencode_help" 2>&1; result opencode-help $? "$oc"
  result opencode-version 0 "$(perl -e 'alarm 30; exec @ARGV' "$oc" --version < /dev/null 2>/dev/null | head -n 1)"
  perl -e 'alarm 30; exec @ARGV' "$oc" run --help < /dev/null > "$P.opencode_run_help" 2>&1
else
  result opencode-help 1 "opencode not found"
fi
ol="$(command -v ollama 2>/dev/null)"
if [ -n "$ol" ]; then
  result ollama-version 0 "$(perl -e 'alarm 30; exec @ARGV' "$ol" --version < /dev/null 2>&1 | head -n 1 | cut -c1-120)"
  perl -e 'alarm 30; exec @ARGV' "$ol" list < /dev/null > "$P.ollama_list" 2>&1; result ollama-models $? "$(sed 1d "$P.ollama_list" | awk '{print $1}' | paste -s -d' ' - | cut -c1-200)"
else
  result ollama-version 1 "ollama not found"
fi
mb="$(sysctl -n hw.memsize 2>/dev/null)"; [ -n "$mb" ] || mb="$(awk '/^MemTotal:/ { print $2 * 1024 }' /proc/meminfo 2>/dev/null)"
result mem-gb 0 "$(( ${mb:-0} / 1073741824 ))"
for c in gh jq gitleaks shellcheck python3 git xcrun ruby; do
  w="$(command -v "$c" 2>/dev/null)"; if [ -n "$w" ]; then result "have-$c" 0 "$w"; else result "have-$c" 1 -; fi
done
if command -v gh > /dev/null 2>&1; then gh auth status > /dev/null 2>&1; result gh-auth $? -; fi
n="$(pgrep -f 'flarmony-test\.' 2>/dev/null | grep -c .)"; result leftover-test-processes 0 "$n"
result sw "0" "$(sw_vers -productVersion 2>/dev/null) $(uname -m)"
df -g "$HOME" 2>/dev/null | awk 'NR == 2 { print "RESULT|disk-free-gb|0|" $4 }'

echo "== test suite (/bin/bash $BASH_VERSION)"
s=$(date +%s)
C="$P.contract"; rm -rf "$C"   # flarmony's own outputs for the app's parser tests (macapp/tests.sh)
FLARMONY_CONTRACT_OUT="$C" /bin/bash test/run_tests.sh > "$P.tests" 2>&1; rc=$?
sum="$(grep -E '^== [0-9]+ passed, [0-9]+ failed' "$P.tests" | tail -n 1)"
grep -E '^FAIL' -A 8 "$P.tests" | head -n 120
echo "${sum:-== no summary}"
need tests "$rc" "${sum#== } in $(( $(date +%s) - s ))s"

echo "== a new machine from GitHub (informational): this checkout's origin cloned, installed and its app built, in a scratch HOME"
X="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-install.XXXXXX")"; mkdir -p "$X/home"; s=$(date +%s)
# cloned with this Mac's own git/gh login; install.sh then runs with a scratch HOME: its dispatch job and subagents go
# there (launchctl is a stand-in that does nothing: the live job is never touched), and the app is compiled there
# without being opened. Reviewer tasks are set up in Claude's cloud and are not part of it.
# the repository this checkout came from (3.0.68: the public repo and a private copy each test their own)
origin="$(git remote get-url origin 2>/dev/null | sed -n 's#^https://github.com/\(.*\)\.git$#\1#p; s#^git@github.com:\(.*\)\.git$#\1#p' | head -n 1)"
if [ -n "$origin" ] && command -v gh > /dev/null 2>&1 && gh repo clone "$origin" "$X/src" -- -q > "$P.install" 2>&1; then
  env -u FLARMONY_STATE_DIR -u FLARMONY_CONF_DIR HOME="$X/home" FLARMONY_LAUNCHCTL=true \
    FLARMONY_LAUNCH_AGENTS="$X/home/Library/LaunchAgents" \
    /bin/bash "$X/src/install.sh" --from "$X/src" --to "$X/home/flarmony" >> "$P.install" 2>&1
  rc=$?
  job="$(grep -c '^OK    dispatch job' "$P.install")"
  app=no
  if command -v xcrun > /dev/null 2>&1 && xcrun --sdk macosx swiftc -O -parse-as-library -target "$(uname -m)-apple-macos13.0" \
       -o "$X/FlarmonyApp" "$X/home/flarmony"/macapp/Sources/*.swift >> "$P.install" 2>&1; then app=yes; fi
  [ "$app" = yes ] || rc=1
  result install-github "$rc" "$(sed -n 's/^OK    repo: .*(\(.*\))$/\1/p' "$P.install" | head -n 1) in $(( $(date +%s) - s ))s (clone, init, dispatch job $job, app built $app), $(grep -c '^ERROR' "$P.install") error(s)"
else
  result install-github 1 "clone failed: $(tail -n 1 "$P.install" 2>/dev/null | cut -c1-120)"
fi
rm -rf "$X"

echo "== a new user's Mac (informational): the README's command, no login, the app too, in a scratch HOME"
# 3.0.137: the public repository as install.sh names it, over the network, as someone who has never seen Flarmony gets it.
# pgrep, pkill, open and launchctl are stand-ins: this Mac's own app and dispatch job are never touched
X="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-newuser.XXXXXX")"; mkdir -p "$X/home" "$X/bin"; s=$(date +%s)
printf '#!/bin/sh\n[ -f "%s/opened" ]\n' "$X" > "$X/bin/pgrep"; printf '#!/bin/sh\nexit 0\n' > "$X/bin/pkill"
printf '#!/bin/sh\necho "$*" > "%s/opened"\n' "$X" > "$X/bin/open"; chmod +x "$X/bin/"*
pa="$(sed -n 's#^from="https://github.com/\(.*\)\.git".*#\1#p' install.sh | head -n 1)"
if curl -fsSL --max-time 60 "https://raw.githubusercontent.com/$pa/main/install.sh" -o "$X/install.sh" 2> "$P.newuser"; then
  env -u FLARMONY_STATE_DIR -u FLARMONY_CONF_DIR -u GH_TOKEN -u GITHUB_TOKEN HOME="$X/home" PATH="$X/bin:$PATH" GIT_TERMINAL_PROMPT=0 \
    FLARMONY_LAUNCHCTL=true FLARMONY_LAUNCH_AGENTS="$X/home/Library/LaunchAgents" /bin/bash "$X/install.sh" --app >> "$P.newuser" 2>&1; rc=$?
  A="$X/home/Applications/Flarmony.app"; app=no
  if [ -d "$A" ] && codesign --verify --deep "$A" 2>> "$P.newuser" && [ -f "$X/opened" ]; then app=yes; else rc=1; fi
  result install-public "$rc" "$(sed -n 's/^OK    repo: .*(\(.*\))$/\1/p' "$P.newuser" | head -n 1) in $(( $(date +%s) - s ))s, app $app: $(grep -E '^(OK|WARN|ERROR) +app' "$P.newuser" | head -n 1 | cut -c1-160)"
else result install-public 1 "install.sh could not be downloaded: $(tail -n 1 "$P.newuser" | cut -c1-120)"; fi
rm -rf "$X"

echo "== swift"
if command -v xcrun > /dev/null 2>&1; then
  src="macapp/Flarmony.swift"; [ -d macapp/Sources ] && src="$(printf '%s ' macapp/Sources/*.swift)"
  # shellcheck disable=SC2086
  xcrun --sdk macosx swiftc -typecheck -parse-as-library -target "$(uname -m)-apple-macos13.0" $src > "$P.swift" 2>&1
  rc=$?; head -n 60 "$P.swift"
  need swift-typecheck "$rc" "$(grep -c 'error:' "$P.swift") error(s), $(grep -c 'warning:' "$P.swift") warning(s)"
  if [ -f macapp/tests.sh ]; then
    /bin/bash macapp/tests.sh "$C" > "$P.swifttests" 2>&1; rc=$?
    grep -E '^FAIL|error:' "$P.swifttests" | head -n 40
    need swift-tests "$rc" "$(tail -n 1 "$P.swifttests")"
  fi
else
  # 3.0.114: the app is macOS-only; on Linux and WSL a self-test without it is whole (tools/update.sh and promote.sh
  # could never finish there: "xcrun not found" failed every one)
  case "${FLARMONY_PLATFORM:-$(uname -s)}" in
    macos|Darwin) need swift-typecheck 1 "xcrun not found" ;;
    *) result swift-typecheck 0 "skipped: not macOS (the app is built only there)" ;;
  esac
fi
# the desktop app (W3, Flutter: Windows and Linux): its analysis and tests, on a copy (pub get writes into the folder).
# Required where Flutter is (3.0.81: they passed here in 3.0.80); a machine without Flutter only notes it.
echo "== flutter"
if [ -d desktop ]; then
  fl="${FLARMONY_FLUTTER:-$(command -v flutter 2>/dev/null)}"
  if [ -z "$fl" ]; then
    for c in "$HOME/development/flutter/bin/flutter" "$HOME/flutter/bin/flutter" "$HOME/fvm/default/bin/flutter" \
             "$HOME/sdk/flutter/bin/flutter" "$HOME/src/flutter/bin/flutter" /opt/homebrew/bin/flutter /usr/local/bin/flutter; do
      [ -x "$c" ] && { fl="$c"; break; }
    done
  fi
  if [ -n "$fl" ]; then
    D="$P.desktop"; rm -rf "$D"; cp -R desktop "$D"
    ( cd "$D" && "$fl" --suppress-analytics pub get ) > "$P.flutter" 2>&1; rc=$?
    if [ "$rc" = 0 ]; then
      ( cd "$D" && "$fl" --suppress-analytics analyze ) > "$P.flutteranalyze" 2>&1; rc=$?
      grep -E '(^| )(error|warning|info) •' "$P.flutteranalyze" | head -n 40
      need flutter-analyze "$rc" "$(grep -c -E '(^| )error •' "$P.flutteranalyze") error(s), $(grep -c -E '(^| )warning •' "$P.flutteranalyze") warning(s), $(grep -c -E '(^| )info •' "$P.flutteranalyze") info(s)"
      ( cd "$D" && FLARMONY_SHOTS="${shots:-}" FLARMONY_CONTRACT_OUT="$C" "$fl" --suppress-analytics test ) > "$P.fluttertests" 2>&1; rc=$?
      grep -E 'FAILED|Error:|Expected:|Actual:|error:' "$P.fluttertests" | head -n 40
      need flutter-tests "$rc" "$(tail -n 1 "$P.fluttertests" | cut -c1-200)"
      # 3.0.120 (PLAN-FLUTTER D3): the macOS app beside the Swift one. desktop/build-macos.sh makes its project in a
      # copy (flutter create keeps desktop/macos's own files) and builds it with Xcode and CocoaPods; macOS only
      case "${FLARMONY_PLATFORM:-$(uname -s)}" in
        macos|Darwin)
          # 3.0.122 (D4): as Flarmony.app itself (--as main, MAC_APP=flutter), the one the dispatch builds for its owner;
          # its Info.plist read as the core reads it (sed: XML, FlarmonyUI, the Swift app's bundle id)
          FLARMONY_FLUTTER="$fl" /bin/bash desktop/build-macos.sh --out "$P.macapp" --as main > "$P.flutterbuild" 2>&1; rc=$?
          ip="$P.macapp/Flarmony.app/Contents/Info.plist"
          if [ "$rc" = 0 ] && { ! grep -q '<key>FlarmonyUI</key>' "$ip" 2>/dev/null \
               || [ "$(sed -n '/<key>CFBundleIdentifier<\/key>/{n;s/.*<string>\([^<]*\)<\/string>.*/\1/p;}' "$ip")" != com.letsworktr.flarmony ]; }; then
            echo "error: Flarmony.app's Info.plist: no FlarmonyUI or not com.letsworktr.flarmony (or not XML)" >> "$P.flutterbuild"; rc=1
          fi
          grep -E '(^| )error( •|:)|Error:' "$P.flutterbuild" | head -n 40
          if [ "$rc" = 0 ]; then need flutter-build-macos 0 "$(tail -n 1 "$P.flutterbuild" | cut -c1-200)"
          else need flutter-build-macos "$rc" "$(grep -m 1 -E '(^| )error( •|:)|Error:' "$P.flutterbuild" | cut -c1-200)"; fi
          rm -rf "$P.macapp" ;;
      esac
    else
      tail -n 20 "$P.flutter"
      result flutter-tests "$rc" "pub get failed (no network?): $(tail -n 1 "$P.flutter" | cut -c1-160)"
    fi
    rm -rf "$D"
  else
    result flutter-tests 1 "flutter not found"
  fi
fi
echo "== selftest: $fails required check(s) failed"
[ "$fails" = 0 ]
