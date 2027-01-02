# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). platform-macos.

# ---- macOS (2.7.0, architecture §7): launchd, the Keychain, caffeinate, Terminal. Only lib/04-platform.sh calls these.
mac_plist_path() { echo "${FLARMONY_LAUNCH_AGENTS:-$HOME/Library/LaunchAgents}/local.flarmony.dispatch.plist"; }
xml_esc() { printf '%s' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'; }
xml_unesc() { sed 's/&lt;/</g; s/&gt;/>/g; s/&amp;/\&/g'; }
# since 1.2.0: without AbandonProcessGroup launchd kills the headless runs and opened windows when dispatch exits
# and since 3.0.141 its interval and its script are looked at too: after a change of DISPATCH_SEC, or a moved folder,
# init said "already installed" and nothing changed
mac_launchd_current() {
  local f; f="$(mac_plist_path)"
  grep -q '<key>AbandonProcessGroup</key>' "$f" 2>/dev/null || return 1
  grep -q "<integer>$DISPATCH_SEC</integer>" "$f" && sched_env_in "$f" xml_esc || return 1
  sched_same "$(sed -n '/<key>ProgramArguments</,/<\/array>/s/.*<string>\(.*\)<\/string>.*/\1/p' "$f" | sed -n 2p | xml_unesc)"
}

mac_launchd_active() {  # the job is loaded in the owner's session (W1): its file alone does not say so
  "${FLARMONY_LAUNCHCTL:-launchctl}" print "gui/$(id -u)/local.flarmony.dispatch" > /dev/null 2>&1
}

mac_launchd_pause() {  # mac_launchd_pause <plist>: the job stops (its file stays)
  local lc="${FLARMONY_LAUNCHCTL:-launchctl}"
  "$lc" bootout "gui/$(id -u)" "$1" > /dev/null 2>&1 || "$lc" unload -w "$1" > /dev/null 2>&1
}
mac_launchd_resume() {  # mac_launchd_resume <plist>
  local lc="${FLARMONY_LAUNCHCTL:-launchctl}"
  "$lc" bootstrap "gui/$(id -u)" "$1" > /dev/null 2>&1 || "$lc" load -w "$1" > /dev/null 2>&1
}

mac_launchd_install() {
  local plist l env=""; plist="$(mac_plist_path)"
  mkdir -p "$(dirname "$plist")"
  while IFS= read -r l; do [ -z "$l" ] || env="$env
		<key>${l%%=*}</key>
		<string>$(xml_esc "${l#*=}")</string>"; done <<EOF_ENV
$(sched_env)
EOF_ENV
  cat > "$plist.tmp.$$" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>local.flarmony.dispatch</string>
	<key>ProgramArguments</key>
	<array>
		<string>/bin/bash</string>
		<string>$(xml_esc "$SELF")</string>
		<string>dispatch</string>
	</array>
	<key>StartInterval</key>
	<integer>$DISPATCH_SEC</integer>
	<key>AbandonProcessGroup</key>
	<true/>
	<key>RunAtLoad</key>
	<true/>
	<key>StandardOutPath</key>
	<string>$(xml_esc "$STATE")/dispatch.log</string>
	<key>StandardErrorPath</key>
	<string>$(xml_esc "$STATE")/dispatch.log</string>
	<key>EnvironmentVariables</key>
	<dict>
		<key>PATH</key>
		<string>/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin:$(xml_esc "$HOME")/.local/bin</string>$env
	</dict>
</dict>
</plist>
PLIST
  { [ -s "$plist.tmp.$$" ] && mv "$plist.tmp.$$" "$plist"; } || { rm -f "$plist.tmp.$$"; die "cannot write $plist"; }
  "${FLARMONY_LAUNCHCTL:-launchctl}" bootout "gui/$(id -u)" "$plist" > /dev/null 2>&1
  if ! "${FLARMONY_LAUNCHCTL:-launchctl}" bootstrap "gui/$(id -u)" "$plist" 2>/dev/null; then
    "${FLARMONY_LAUNCHCTL:-launchctl}" load -w "$plist" || die "launchctl could not load $plist"
  fi
}
mac_launchd_uninstall() {
  local plist; plist="$(mac_plist_path)"
  [ -f "$plist" ] || return 0
  if ! mac_launchd_pause "$plist" && mac_launchd_active; then die "launchctl did not stop the dispatch job: $plist stays"; fi
  rm -f "$plist"
}

mac_secret() {  # the Keychain item's password; the owner denying the prompt is 128, a locked Keychain 36
  local c rc=0
  c="$("${FLARMONY_SECURITY:-security}" find-generic-password -s "$1" -w 2>/dev/null)" || rc=$?
  if [ -n "$c" ]; then printf '%s' "$c"; return 0; fi
  case "$rc" in 128) return 2 ;; 36) return 3 ;; *) return 1 ;; esac
}

mac_awake() {  # the Mac does not go to sleep while the run goes (a closed lid still does)
  local caf="${FLARMONY_CAFFEINATE:-caffeinate}"
  command -v "$caf" > /dev/null 2>&1 || return 0
  exec "$caf" -i -w "$1"
}

mac_open() {  # a .command file opens in Terminal (LaunchServices starts it, outside the launchd job)
  "${FLARMONY_OPEN:-open}" "$1"
}

mac_sysinfo() { sw_vers 2>/dev/null; }
mac_base64_decode() {  # older macOS knows only -D; stdin is read once (3.0.8: the second try had nothing left to read)
  local in; in="$(cat)"
  printf '%s' "$in" | base64 -D 2>/dev/null || printf '%s' "$in" | base64 -d
}
mac_nfc() {  # stdin with its letters composed: iconv's UTF-8-MAC is the decomposed form, so UTF-8-MAC → UTF-8 composes
  # it (already composed text stays as it is). When iconv fails the text goes on unchanged.
  local in out
  in="$(cat; printf x)"; in="${in%x}"
  if out="$(printf '%sx' "$in" | "${FLARMONY_ICONV:-iconv}" -f UTF-8-MAC -t UTF-8 2>/dev/null)"; then
    printf '%s' "${out%x}"
  else
    printf '%s' "$in"
  fi
}
mac_claude_paths() { printf '%s\n' /opt/homebrew/bin/claude /usr/local/bin/claude; }   # Homebrew on Apple silicon, Intel
mac_gh_paths() { printf '%s\n' /opt/homebrew/bin/gh /usr/local/bin/gh; }   # Homebrew on Apple silicon, Intel
mac_lang() { defaults read -g AppleLanguages 2> /dev/null | sed -n -E 's/^[[:space:]]*"?([A-Za-z]{2}[-_A-Za-z]*)"?,?$/\1/p' | head -n 1; }
mac_folder_guarded() {
  case "$1" in "$HOME"/Documents|"$HOME"/Documents/*|"$HOME"/Desktop|"$HOME"/Desktop/*|"$HOME"/Downloads|"$HOME"/Downloads/*|"$HOME/Library/Mobile Documents"/*|/Volumes/*) return 0 ;; esac
  return 1
}
mac_tmp_dirs() { printf '%s\n' /tmp /private/tmp /var/folders /private/var/folders; }   # $TMPDIR is under /var/folders
mac_secrets_dir() { printf '%s' "$HOME/Library/Application Support/flarmony"; }
mac_secrets_dir_old() { printf '%s' "$HOME/Library/Application Support/cc-sched"; }   # before 2.0.0 (migrate)
mac_app() { printf '%s' "$HOME/Applications/Flarmony.app"; }   # the owner's own build (MAC_APP: desktop/ or macapp/)
mac_app_build() {  # mac_app_build <log>: init --app. MAC_APP=flutter (3.0.123): desktop/build-macos.sh, which takes it
  # from the GitHub Release on a Mac without Flutter; swift: macapp/build.sh (it stops a running Flarmony, opens the new)
  if [ "$MAC_APP" = flutter ]; then
    /bin/bash "$ROOT/desktop/build-macos.sh" --install "$(dirname "$(mac_app)")" --as main --open > "$1" 2>&1; return $?
  fi
  command -v xcrun > /dev/null 2>&1 || { echo "no Xcode tools (xcode-select --install), then $ROOT/macapp/build.sh"; return 2; }
  /bin/bash "$ROOT/macapp/build.sh" > "$1" 2>&1
}
mac_app_runs() { ${FLARMONY_APP_RUNS:-pgrep -x Flarmony} > /dev/null 2>&1; }   # its process (install-app.sh's check)
mac_app_open() { [ -d "$(mac_app)" ] && ${FLARMONY_APP_OPEN:-open} "$(mac_app)"; }
mac_old_app() { printf '%s' "$HOME/Applications/CCSched.app"; }
mac_fapp() { printf '%s' "$HOME/Applications/Flarmony Flutter.app"; }   # the Flutter app beside it (3.0.120, PLAN-FLUTTER D3)
mac_plist_field() {  # mac_plist_field <Info.plist> <key>: a text value; an XML one by sed (no program started: the
  # snapshot asks it), a binary one (Xcode's) by PlistBuddy. desktop/build-macos.sh leaves its Info.plist XML (3.0.122)
  local v
  [ -f "$1" ] || return 0
  v="$(sed -n "/<key>$2<\/key>/{n;s/.*<string>\([^<]*\)<\/string>.*/\1/p;}" "$1" 2>/dev/null)"
  if [ -z "$v" ] && [ -x /usr/libexec/PlistBuddy ] && [ -z "${FLARMONY_NO_PLISTBUDDY:-}" ]; then
    v="$(/usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null)"
  fi
  [ -z "$v" ] || printf '%s\n' "$v"
}
mac_codex_apps() {  # Codex inside an app (the ChatGPT app carries its CLI)
  printf '%s\n' /Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex \
    /Applications/Codex.app/Contents/Resources/codex
}
mac_idle_seconds() {  # seconds since the last keyboard or mouse input (IOHIDSystem's HIDIdleTime, in nanoseconds)
  local ns
  ns="$(ioreg -c IOHIDSystem 2>/dev/null | awk '/HIDIdleTime/ { print $NF; exit }')"
  is_num "$ns" && echo $(( ns / 1000000000 ))
}
