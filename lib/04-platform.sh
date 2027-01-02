# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). platform.

# ---- the platform adapter (2.7.0, architecture §7): Flarmony's macOS-only and Linux-only commands live in
# lib/05-platform-macos.sh (launchd, Keychain, caffeinate, Terminal) and lib/06-platform-linux.sh (systemd user timer,
# secret-tool, systemd-inhibit); this file picks one. test/run_tests.sh checks no other file calls them.
# FLARMONY_PLATFORM=macos|linux|wsl overrides uname (tests). A test stand-in for one macOS tool (FLARMONY_LAUNCHCTL or
# FLARMONY_LAUNCH_AGENTS, FLARMONY_SECURITY, FLARMONY_CAFFEINATE, FLARMONY_OPEN) picks the macOS side for that tool.
# Windows (W1, 5 Dec 2026, the owner: Windows before the engines and the public repo): Flarmony runs in WSL 2, which is
# Linux: plat_os says linux, plat_wsl says it is WSL, and lib/07-platform-wsl.sh does what differs (keeping Windows
# awake, Windows Terminal, the Windows task scheduler when WSL has no systemd).
plat_os() {   # bash's own OSTYPE first (3.0.108: a uname for each of the ~10 asks of one brief), uname for the rest
  local os="${FLARMONY_PLATFORM:-}"
  if [ -z "$os" ]; then case "${OSTYPE:-}" in darwin*) os=Darwin ;; linux*) os=Linux ;; *) os="$(uname -s)" ;; esac; fi
  case "$os" in
    Darwin|macos) echo macos ;;
    Linux|linux|wsl) echo linux ;;
    *) echo other ;;
  esac
}
plat_wsl() {  # this Linux is WSL (FLARMONY_PLATFORM=wsl in tests; FLARMONY_PLATFORM=linux: plain Linux)
  case "${FLARMONY_PLATFORM:-}" in wsl) return 0 ;; linux|macos) return 1 ;; esac
  [ "$(plat_os)" = linux ] && wsl_is
}
plat_path_in() {  # plat_path_in <path>: the folder a typed or picked path names here (3.0.112): ~ is the home folder; on
  # WSL a Windows path (C:\…, \\wsl.localhost\Ubuntu\…: the Windows app's folder picker) is the Linux path it is
  local p="$1" q
  # shellcheck disable=SC2088  # a literal ~ the app passed on, made the home folder here
  case "$p" in "~") p="$HOME" ;; "~/"*) p="$HOME/${p#\~/}" ;; esac
  if plat_wsl; then
    case "$p" in
      [A-Za-z]:[\\/]*|\\\\*)
        q="$(wsl_unixpath "$p")"
        # \\wsl.localhost\<distro>\… (or \\wsl$\…) where wslpath cannot: the rest is this Linux's path
        [ -n "$q" ] || q="$(wsl_unc "$p")"
        [ -n "$q" ] && p="$q" ;;
    esac
  fi
  printf '%s' "$p"
}
plat_home_win() { printf '\\\\wsl.localhost\\%s%s' "$(wsl_distro)" "$(printf '%s' "$HOME" | tr / '\134')"; }   # WSL: home, as Windows sees it
plat_machine() {  # "this Mac" on macOS, else "this machine" (W1: a Linux install read "this Mac")
  if [ "$(plat_os)" = macos ]; then printf 'this Mac'; else printf 'this machine'; fi
}

# time and files: BSD and GNU spell these differently
plat_date() { date -u -r "$1" "$2" 2>/dev/null || date -u -d "@$1" "$2"; }   # plat_date <epoch> <+format>, UTC
plat_epoch_of() {  # plat_epoch_of <ISO 8601 time in UTC, 2026-12-11T09:30:00Z or .123Z>: its epoch, else nothing
  local t="${1%%.*}"; t="${t%Z}"
  case "$t" in [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]) ;; *) return 1 ;; esac
  date -u -d "${t}Z" +%s 2>/dev/null || date -u -j -f '%Y-%m-%dT%H:%M:%S' "$t" +%s 2>/dev/null
}
# On macOS its own stat, at once (3.0.108: "stat -c" failed first there, two programs for each of these); elsewhere
# GNU's form first, BSD's after it.
case "${OSTYPE:-}" in
  darwin*)
    mtime() { /usr/bin/stat -f %m "$1" 2>/dev/null; }
    fsize() { /usr/bin/stat -f %z "$1" 2>/dev/null; } ;;
  *)
    mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null; }
    fsize() { stat -c %s "$1" 2>/dev/null || stat -f %z "$1" 2>/dev/null; } ;;
esac

# the app (3.0.75, init --app): built from source and opened. 0 built, 1 the build failed (its log), 2 not here (why
# on stdout). FLARMONY_APP_BUILD: a stand-in build script (tests)
plat_app_build() {
  if [ -n "${FLARMONY_APP_BUILD:-}" ]; then /bin/bash "$FLARMONY_APP_BUILD" > "$1" 2>&1; return $?; fi
  [ "$(plat_os)" = macos ] || { echo "macOS only"; return 2; }
  mac_app_build "$1"
}

# the dispatch job: a launchd agent (macOS), a systemd user timer (Linux, WSL with systemd) or a Windows scheduled task
# that starts WSL (WSL without systemd, W1), every DISPATCH_SEC
sched_same() { [ -n "$1" ] && { [ "$1" = "$SELF" ] || [ "$1" -ef "$SELF" ]; }; }   # the job starts this flarmony (a link to it too)
# the folders this install was told to use, for a job that starts without them (3.0.141: a scheduler installed with
# FLARMONY_STATE_DIR set ran on the default folder: another halt, another budget, another list)
sched_env() {  # sched_env: KEY=value lines
  [ -z "${FLARMONY_STATE_DIR:-}" ] || printf 'FLARMONY_STATE_DIR=%s\n' "$FLARMONY_STATE_DIR"
  [ -z "${FLARMONY_CONF_DIR:-}" ] || printf 'FLARMONY_CONF_DIR=%s\n' "$FLARMONY_CONF_DIR"
}
sched_env_in() {  # sched_env_in <the job's file> <its quoting>: the job has these folders and no others (3.0.146: after an init with
  # another state folder the old job was "already installed" and went on with the old one)
  local k l
  for k in FLARMONY_STATE_DIR FLARMONY_CONF_DIR; do
    if [ -z "${!k:-}" ]; then ! grep -q "$k" "$1" || return 1; continue; fi
    if [ "$2" = wsl_word ]; then l="$("$2" "$k=${!k}")"; else l="$("$2" "${!k}")"; fi
    grep -q "$k" "$1" && grep -qF -- "$l" "$1" || return 1
  done
}
plat_scheduler() {  # which one this Mac or machine uses
  if [ -n "${FLARMONY_LAUNCHCTL:-}${FLARMONY_LAUNCH_AGENTS:-}" ] || [ "$(plat_os)" = macos ]; then echo launchd
  elif plat_wsl; then echo schtasks   # WSL: a Windows task starts WSL (lib/07: systemd does not keep WSL running)
  elif [ "$(plat_os)" = linux ]; then echo systemd
  else echo none; fi
}
sched_file() { case "${1:-$(plat_scheduler)}" in launchd) mac_plist_path ;; systemd) linux_timer_path ;; schtasks) wsl_task_record ;; *) echo /nonexistent ;; esac; }
sched_installed() { [ -f "$(sched_file "${1:-}")" ]; }
# installed and running (W1, 5 Dec: a timer whose files were written but which systemctl could not start was called
# "already installed" by the next init)
sched_active() { case "${1:-$(plat_scheduler)}" in launchd) mac_launchd_active ;; systemd) linux_timer_active ;; schtasks) wsl_task_active ;; *) return 1 ;; esac; }
sched_current() { case "${1:-$(plat_scheduler)}" in launchd) mac_launchd_current ;; systemd) linux_timer_current ;; schtasks) wsl_task_current ;; *) return 1 ;; esac; }
sched_install() { case "${1:-$(plat_scheduler)}" in launchd) mac_launchd_install ;; systemd) linux_timer_install ;; schtasks) wsl_task_install ;; *) die "no scheduler on this platform ($(uname -s)): run flarmony dispatch every 2 minutes yourself" ;; esac; }
sched_uninstall() { case "${1:-$(plat_scheduler)}" in launchd) mac_launchd_uninstall ;; systemd) linux_timer_uninstall ;; schtasks) wsl_task_uninstall ;; *) return 0 ;; esac; }
sched_pause() { case "${1:-$(plat_scheduler)}" in launchd) mac_launchd_pause "$(sched_file launchd)" ;; systemd) linux_timer_pause ;; schtasks) wsl_task_pause ;; *) return 0 ;; esac; }
sched_resume() { case "${1:-$(plat_scheduler)}" in launchd) mac_launchd_resume "$(sched_file launchd)" ;; systemd) linux_timer_resume ;; schtasks) wsl_task_resume ;; *) return 0 ;; esac; }
sched_pause_file() { mac_launchd_pause "$1"; }   # a launchd job of the old cc-sched (migrate)

# secrets: Keychain (macOS) or the Secret Service (Linux). Exit 0 with the secret, 1 none, 2 denied, 3 locked.
plat_secret_timed() {  # plat_secret, a minute at most (3.0.146: the Keychain's question, unanswered, held up every dispatch): 4 when
  # over. Nothing of it is written anywhere: it goes through the pipe only
  local rc=0
  ( plat_secret "$1" & c=$!
    ( sleep "${FLARMONY_SECRET_WAIT:-60}"; kill_tree "$c" ) > /dev/null 2>&1 & k=$!
    wait "$c"; r=$?; kill_tree "$k"; exit "$r" ) 2> /dev/null || rc=$?
  case "$rc" in 0|1|2|3) return "$rc" ;; *) return 4 ;; esac
}
plat_secret() {
  if [ -n "${FLARMONY_SECURITY:-}" ] || [ "$(plat_os)" = macos ]; then mac_secret "$1"
  elif [ "$(plat_os)" = linux ]; then linux_secret "$1"
  else return 1; fi
}

# keep the machine awake while a run goes: `flarmony _awake <pid>` (started in the background by a run's wrapper)
cmd_awake() {
  local pid="${1:-}"
  is_num "$pid" || return 0
  if [ -n "${FLARMONY_CAFFEINATE:-}" ] || [ "$(plat_os)" = macos ]; then mac_awake "$pid"
  elif plat_wsl; then wsl_awake "$pid"   # WSL stops when Windows sleeps: Windows is kept awake (W1)
  elif [ "$(plat_os)" = linux ]; then linux_awake "$pid"; fi
  return 0
}

# a Terminal window with an executor session (macOS; WSL: Windows Terminal, W1; on Linux it is started by hand)
plat_can_open() { [ -n "${FLARMONY_OPEN:-}" ] || [ "$(plat_os)" = macos ] || plat_wsl; }   # a terminal window can be opened here
plat_pid_cwd() {  # plat_pid_cwd <pid>: the folder that process works in, or nothing when it cannot be told
  if [ -e "/proc/$1/cwd" ]; then readlink "/proc/$1/cwd" 2> /dev/null
  else "${FLARMONY_LSOF:-/usr/sbin/lsof}" -a -p "$1" -d cwd -Fn 2> /dev/null | sed -n 's/^n//p' | head -n 1; fi
}
plat_open_terminal() {
  if [ -n "${FLARMONY_OPEN:-}" ] || [ "$(plat_os)" = macos ]; then mac_open "$1"
  elif plat_wsl; then wsl_open "$1"
  else return 1; fi
}

plat_sysinfo() { uname -a; case "$(plat_os)" in macos) mac_sysinfo ;; linux) linux_sysinfo ;; esac; }
plat_base64_decode() { case "$(plat_os)" in macos) mac_base64_decode ;; *) base64 -d ;; esac; }
# text with composed letters (NFC): the app's words reach flarmony as program arguments, which macOS hands over in
# their file-system form, decomposed ("ü" as u + U+0308; 3.0.66, a field case of 3 Dec 2026). FLARMONY_ICONV: a stand-in (tests)
plat_nfc() { if [ -n "${FLARMONY_ICONV:-}" ] || [ "$(plat_os)" = macos ]; then mac_nfc; else cat; fi; }
text_nfc() { printf '%s' "$1" | plat_nfc; }   # text_nfc <text>: the same for one value
plat_secrets_dir() { case "$(plat_os)" in linux) linux_secrets_dir ;; *) mac_secrets_dir ;; esac; }
plat_secrets_dir_old() { case "$(plat_os)" in macos) mac_secrets_dir_old ;; *) printf '/nonexistent' ;; esac; }
plat_app_runs() {  # the Flarmony app is running (macOS); elsewhere never
  case "$(plat_os)" in macos) mac_app_runs ;; *) return 1 ;; esac
}
plat_app_open() {  # open the Flarmony app (macOS)
  case "$(plat_os)" in macos) mac_app_open ;; *) return 1 ;; esac
}
plat_app_version() {  # the release the Flarmony app was built from (its Info.plist, 3.0.10), else nothing
  case "$(plat_os)" in macos) mac_plist_field "$(mac_app)/Contents/Info.plist" CFBundleShortVersionString ;; esac
}
plat_zsh() { printf '%s' /bin/zsh; }   # the login shell headless runs, gates and sessions start in (macOS's default)
plat_run_shell() {  # the shell headless runs and gates start in: FLARMONY_RUN_SHELL, else zsh where there is one (the
  # Mac's login shell, with the owner's PATH), else bash (3.0.46: a Linux without zsh ended every run with rc 127)
  if [ -n "${FLARMONY_RUN_SHELL:-}" ]; then echo "$FLARMONY_RUN_SHELL"; elif [ -x "$(plat_zsh)" ]; then echo zsh; else echo bash; fi
}

fs_nocase() {  # the disk ignores the case of names (macOS's APFS default, 3.0.37); FLARMONY_FS_NOCASE=1|0 for tests
  case "${FLARMONY_FS_NOCASE:-}" in 1) return 0 ;; 0) return 1 ;; esac
  [ -n "${_FS_NC:-}" ] || { _FS_NC=no; [ "$(plat_os)" = macos ] && _FS_NC=yes; }
  [ "$_FS_NC" = yes ]
}
fold_case() {  # fold_case <text>: in lower case on such a disk, else as it is (a name and a pattern compared alike)
  if fs_nocase; then printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; else printf '%s' "$1"; fi
}
plat_app_commit() {  # the commit the app was built from (its Info.plist's FlarmonyCommit, 3.0.35), else nothing
  case "$(plat_os)" in macos) mac_plist_field "$(mac_app)/Contents/Info.plist" FlarmonyCommit ;; esac
}
plat_app_ui() {  # what the Flarmony app was built from (its Info.plist's FlarmonyUI, 3.0.122): flutter, else swift
  [ "$(plat_os)" = macos ] || return 0
  if [ "$(mac_plist_field "$(mac_app)/Contents/Info.plist" FlarmonyUI)" = flutter ]; then echo flutter; else echo swift; fi
}
plat_fapp() { case "$(plat_os)" in macos) mac_fapp ;; esac; }   # the Flutter app's place (3.0.120), else nothing
plat_fapp_field() {  # plat_fapp_field <Info.plist key>: the Flutter app's (CFBundleShortVersionString, FlarmonyCommit)
  case "$(plat_os)" in macos) mac_plist_field "$(mac_fapp)/Contents/Info.plist" "$1" ;; esac
}
plat_old_app() { case "$(plat_os)" in macos) mac_old_app ;; *) printf '/nonexistent' ;; esac; }
plat_job_path() {  # the PATH the dispatch job runs with (the launchd plist, the systemd unit; WSL: a plain bash's)
  case "$(plat_os)" in
    macos) echo "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin" ;;
    *) echo "/usr/local/bin:/usr/bin:/bin:$HOME/.local/bin" ;;
  esac
}
plat_codex_apps() { case "$(plat_os)" in macos) mac_codex_apps ;; esac; }
plat_claude_paths() {  # plat_claude_paths [macos|linux]: where claude may be installed besides PATH (3.0.9)
  printf '%s\n' "$HOME/.local/bin/claude" "$HOME/.claude/local/claude"
  case "${1:-$(plat_os)}" in macos) mac_claude_paths ;; linux) linux_claude_paths ;; esac
}
plat_gh_paths() { case "$(plat_os)" in macos) mac_gh_paths ;; linux) linux_gh_paths ;; esac; }   # GitHub's gh (3.0.60)
plat_lang() {  # the language of this machine's own screens, like "tr" or "tr-TR", else nothing (3.0.144: a new install speaks it)
  if [ "$(plat_os)" = macos ]; then mac_lang; else printf '%s' "$OWN_LOCALE" | sed -n -E 's/^(LC_ALL|LC_MESSAGES|LANG)=([A-Za-z]{2}[-_A-Za-z]*).*/\2/p' | head -n 1; fi
}
plat_folder_guarded() {  # plat_folder_guarded <path>: macOS guards this folder from a background job (3.0.144): Documents, Desktop,
  # Downloads, iCloud Drive, another disk. An app the owner allowed reads it; the dispatch job may be refused
  [ "$(plat_os)" = macos ] || [ -n "${FLARMONY_REFUSED:-}" ] || return 1
  mac_folder_guarded "$1"
}
plat_tmp_dirs() { case "$(plat_os)" in macos) mac_tmp_dirs ;; *) linux_tmp_dirs ;; esac; }   # where temp files go
plat_idle_seconds() {  # the owner's last input (display only): macOS, and Windows from WSL (W1)
  if [ "$(plat_os)" = macos ]; then mac_idle_seconds; elif plat_wsl; then wsl_idle_seconds; else return 1; fi
}
plat_sandbox_missing() {  # what Claude Code's sandbox still needs here, one tool a line (W1: Linux and WSL need
  # bubblewrap and socat; without them a project with the sandbox on fails at once, "sandbox required but unavailable")
  [ "$(plat_os)" = linux ] || return 0
  linux_sandbox_missing
}
plat_sched_hint() {  # what makes an installed dispatch job run (W1)
  case "$(plat_scheduler)" in systemd) printf '%s, then: flarmony scheduler install' "$(linux_linger_hint)" ;; *) printf 'flarmony scheduler install' ;; esac
}
plat_install_hint() {  # how a missing tool is installed here (Linux, WSL: the distribution's packages)
  case "$(plat_os)" in macos) printf 'brew install %s' "$*" ;; *) printf 'sudo apt install %s (or your distribution'"'"'s packages)' "$*" ;; esac
}

# ---- the local time zone (3.0.71): TZ_OFFSET_SEC and TZ_LABEL in policy.conf, else this machine's own, read once a
# run (the offset stays fixed for a run: a daylight saving change is taken up by the next one)
plat_tz_offset() {  # seconds east of UTC (date +%z: +0300 is 10800, -0530 is -19800); 0 when date cannot say
  local z h m
  z="$(date +%z 2>/dev/null)"
  case "$z" in [+-][0-9][0-9][0-9][0-9]) ;; *) echo 0; return 0 ;; esac
  h="${z:1:2}"; m="${z:3:2}"
  echo $(( ${z%????}1 * (10#$h * 3600 + 10#$m * 60) ))
}
plat_tz_label() {  # the zone's city: TZ, else the /etc/localtime link (Europe/Istanbul is Istanbul), else date +%Z
  local z="${TZ:-}"
  case "$z" in */*) ;; *) z="$(readlink /etc/localtime 2>/dev/null)" ;; esac
  case "$z" in */*) z="${z##*/}" ;; *) z="$(date +%Z 2>/dev/null)" ;; esac
  z="$(printf '%s' "$z" | LC_ALL=C tr -cd 'A-Za-z0-9_+-')"
  printf '%s\n' "${z:-UTC}"
}
tz_settle() {  # what policy.conf left empty: a mounted view takes the Mac's (P|tz|offset|label), else this machine's
  local l=""
  [ -n "$TZ_OFFSET_SEC" ] && [ -n "$TZ_LABEL" ] && return 0
  [ -n "${FLARMONY_MOUNT_ROOT:-}" ] && l="$(grep -m 1 '^P|tz|' "$STATE/platform" 2>/dev/null)"
  if [ -n "$l" ]; then
    l="${l#P|tz|}"
    [ -n "$TZ_OFFSET_SEC" ] || TZ_OFFSET_SEC="${l%%|*}"
    [ -n "$TZ_LABEL" ] || TZ_LABEL="${l#*|}"
  fi
  case "$TZ_OFFSET_SEC" in ""|-|*[!0-9-]*|?*-*) TZ_OFFSET_SEC="$(plat_tz_offset)" ;; esac
  [ -n "$TZ_LABEL" ] || TZ_LABEL="$(plat_tz_label)"
}

cmd_platform() {  # platform: what Flarmony uses here (P|key|value records)
  local os sec awk_ st
  if [ -n "${FLARMONY_MOUNT_ROOT:-}" ]; then   # the Mac's own answer, written by its hourly health check
    if [ -f "$STATE/platform" ]; then cat "$STATE/platform"; else echo "P|os|unknown (the Mac writes it at its next hourly health check)"; fi
    return 0
  fi
  os="$(plat_os)"
  if [ -n "${FLARMONY_SECURITY:-}" ] || [ "$os" = macos ]; then sec=keychain
  elif [ "$os" = linux ] && linux_has_secret_tool; then sec=secret-service; else sec=none; fi
  if [ -n "${FLARMONY_CAFFEINATE:-}" ] || [ "$os" = macos ]; then awk_=caffeinate
  elif plat_wsl && wsl_has "$(wsl_ps)"; then awk_=windows   # what _awake does there (3.0.141: "none", or systemd-inhibit)
  elif [ "$os" = linux ] && linux_has_inhibit; then awk_=systemd-inhibit; else awk_=none; fi
  if ! sched_installed; then st=not-installed; elif ! sched_active; then st=inactive; elif sched_current; then st=current; else st=outdated; fi
  printf 'P|os|%s\n' "$os"
  plat_wsl && printf 'P|wsl|%s|%s\n' "$(wsl_version)" "$(wsl_distro)"   # W1
  printf 'P|scheduler|%s|%s\n' "$(plat_scheduler)" "$st"
  printf 'P|secrets|%s\n' "$sec"
  printf 'P|awake|%s\n' "$awk_"
  if [ "$os" = macos ]; then printf 'P|app|Flarmony.app\n'; else printf 'P|app|none: flarmony status\n'; fi
  printf 'P|tz|%s|%s\n' "$TZ_OFFSET_SEC" "$TZ_LABEL"   # the hours and days Flarmony counts in (3.0.71)
}
