# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). platform-wsl.

# ---- WSL 2 (W1, 5 Dec 2026): Flarmony on Windows runs inside WSL 2, which is Linux; lib/06
# serves it, and what differs lives here. Windows programs are reached through WSL's interop (powershell.exe, wt.exe,
# schtasks.exe, wscript.exe, cmd.exe, wslpath). Only lib/04-platform.sh calls these.
# - The dispatch job is a Windows scheduled task that starts WSL: a systemd timer is not enough, because systemd
#   services do not keep a WSL instance alive (learn.microsoft.com/windows/wsl/systemd) and the distribution stops
#   soon after its last session. The task runs a small hidden launcher (wscript, window style 0): no console window
#   opens every two minutes.
# - Windows is kept awake while a run goes (SetThreadExecutionState): WSL stops when Windows sleeps.
# - Windows Terminal opens an interactive session; the owner's last input is Windows'.
# Stand-ins (tests): FLARMONY_WSL_RELEASE (the kernel release), FLARMONY_POWERSHELL, FLARMONY_WT, FLARMONY_SCHTASKS,
# FLARMONY_WSLPATH, FLARMONY_CMD.
wsl_release() { if [ -n "${FLARMONY_WSL_RELEASE:-}" ]; then printf '%s' "$FLARMONY_WSL_RELEASE"; else cat /proc/sys/kernel/osrelease 2>/dev/null; fi; }
wsl_is() {
  case "$(wsl_release)" in *[Mm]icrosoft*|*WSL*) return 0 ;; esac
  [ -z "${FLARMONY_WSL_RELEASE:-}" ] && [ -e /proc/sys/fs/binfmt_misc/WSLInterop ]
}
wsl_version() {  # 2: a real Linux kernel ("…-microsoft-standard-WSL2"); 1: WSL 1 ("…-Microsoft"), which has no sandbox
  case "$(wsl_release)" in *WSL2*|*microsoft-standard*) echo 2 ;; *) echo 1 ;; esac
}
wsl_distro() { printf '%s' "${WSL_DISTRO_NAME:-Ubuntu}"; }
wsl_ps() { printf '%s' "${FLARMONY_POWERSHELL:-powershell.exe}"; }
wsl_has() { command -v "$1" > /dev/null 2>&1; }
wsl_winpath() { "${FLARMONY_WSLPATH:-wslpath}" -w "$1" 2>/dev/null | tr -d '\r'; }
wsl_unixpath() { "${FLARMONY_WSLPATH:-wslpath}" -u "$1" 2>/dev/null | tr -d '\r'; }

wsl_unc() {  # wsl_unc <\\wsl.localhost\<distribution>\…>: its path here, when it is this distribution (3.0.141: another one's
  # folder became the folder of that name in this one)
  local r d
  case "$1" in \\\\wsl*\\*) ;; *) return 1 ;; esac
  r="${1#\\\\}"; r="${r#*\\}"; d="${r%%\\*}"; r="${r#"$d"}"
  [ "$(printf '%s' "$d" | LC_ALL=C tr '[:upper:]' '[:lower:]')" = "$(wsl_distro | LC_ALL=C tr '[:upper:]' '[:lower:]')" ] || return 1
  printf '%s' "${r:-\\}" | tr '\134' /
}

# keep Windows awake while the run goes: a PowerShell holds ES_CONTINUOUS | ES_SYSTEM_REQUIRED (0x80000001) until its
# file is gone; Windows clears the request when that process ends
wsl_awake_ps() {
  printf "\$f='%s'; Add-Type -Namespace Fl -Name Awake -MemberDefinition '[DllImport(\"kernel32.dll\")] public static extern uint SetThreadExecutionState(uint f);'; [void][Fl.Awake]::SetThreadExecutionState(2147483649); while (Test-Path -LiteralPath \$f) { Start-Sleep -Seconds 30 }" "$1"
}
wsl_awake() {  # wsl_awake <pid>
  local f w k
  wsl_has "$(wsl_ps)" || { linux_awake "$1"; return 0; }
  mkdir -p "$STATE/awake" 2> /dev/null; f="$STATE/awake/$1"
  : > "$f" 2> /dev/null || return 0
  w="$(wsl_winpath "$f")"
  [ -n "$w" ] || { rm -f "$f"; return 0; }
  "$(wsl_ps)" -NoProfile -NonInteractive -Command "$(wsl_awake_ps "$w")" > /dev/null 2>&1 < /dev/null &
  k=$!
  while kill -0 "$1" 2> /dev/null; do sleep "${FLARMONY_AWAKE_POLL:-30}"; done
  rm -f "$f"
  kill "$k" 2> /dev/null
  return 0
}

wsl_idle_seconds() {  # seconds since the owner's last keyboard or mouse input on Windows (display only)
  local v
  wsl_has "$(wsl_ps)" || return 1
  v="$("$(wsl_ps)" -NoProfile -NonInteractive -Command "Add-Type -Namespace Fl -Name Idle -MemberDefinition '[StructLayout(LayoutKind.Sequential)] public struct L { public uint s; public uint t; } [DllImport(\"user32.dll\")] public static extern bool GetLastInputInfo(ref L l);'; \$l = New-Object Fl.Idle+L; \$l.s = 8; [void][Fl.Idle]::GetLastInputInfo([ref]\$l); \$d = [int64][Environment]::TickCount - [int64]\$l.t; while (\$d -lt 0) { \$d += 4294967296 }; [int64][Math]::Floor(\$d / 1000)" 2> /dev/null | tr -d '\r')"
  is_num "$v" || return 1
  echo "$v"
}

wsl_open() {  # wsl_open <script>: an interactive session in Windows Terminal, else a console window
  local d; d="$(wsl_distro)"
  if wsl_has "${FLARMONY_WT:-wt.exe}"; then "${FLARMONY_WT:-wt.exe}" new-tab wsl.exe -d "$d" -- /bin/bash "$1" > /dev/null 2>&1 < /dev/null &
  elif wsl_has "${FLARMONY_CMD:-cmd.exe}"; then "${FLARMONY_CMD:-cmd.exe}" /c start "" wsl.exe -d "$d" -- /bin/bash "$1" > /dev/null 2>&1 < /dev/null &
  else return 1; fi
  return 0
}

# ---- the dispatch job on WSL: a Windows scheduled task, every DISPATCH_SEC rounded up to whole minutes
wsl_task_name() { printf 'Flarmony dispatch (%s)' "$(wsl_distro)"; }
wsl_task_record() { printf '%s/schtasks.task' "$STATE"; }   # what was installed (the scheduler's file for sched_installed)
wsl_launcher_dir() {  # %LOCALAPPDATA%\Flarmony on the Windows side, as a WSL path
  local w; w="$("${FLARMONY_CMD:-cmd.exe}" /c echo %LOCALAPPDATA% 2> /dev/null | tr -d '\r')"
  case "$w" in ""|*%*) return 1 ;; esac
  w="$(wsl_unixpath "$w")"; [ -n "$w" ] || return 1
  printf '%s/Flarmony' "$w"
}
wsl_vbs() {  # the launcher's name: this distribution's own (3.0.141: two distributions had one, so both tasks ran the second)
  case "$(wsl_distro)" in Ubuntu) echo flarmony-dispatch.vbs ;; *) printf 'flarmony-dispatch-%s.vbs\n' "$(clean "$(wsl_distro)" | tr '/:' '--')" ;; esac
}
wsl_word() { case "$1" in *[!A-Za-z0-9_./:@+=-]*) printf '""%s""' "$1" ;; *) printf '%s' "$1" ;; esac; }   # one word of s.Run "…"
wsl_task_current() {
  local l; l="$(kv_get "$(wsl_task_record)" launcher 2> /dev/null)"
  [ -n "$l" ] && [ -f "$l" ] && sched_env_in "$l" wsl_word || return 1
  [ "$(kv_get "$(wsl_task_record)" interval 2> /dev/null)" = "$DISPATCH_SEC" ] && [ "$(kv_get "$(wsl_task_record)" self 2> /dev/null)" = "$SELF" ]
}
wsl_task_active() {  # the task is there and not disabled
  local o
  wsl_has "${FLARMONY_SCHTASKS:-schtasks.exe}" || return 1
  o="$("${FLARMONY_SCHTASKS:-schtasks.exe}" /Query /TN "$(wsl_task_name)" /FO LIST 2> /dev/null | tr -d '\r')" || return 1
  [ -n "$o" ] && ! printf '%s\n' "$o" | grep -qi 'disabled' || return 1
  # the list's words are in Windows' language ("Devre Dışı"); the task's XML is not (3.0.141)
  ! "${FLARMONY_SCHTASKS:-schtasks.exe}" /Query /TN "$(wsl_task_name)" /XML 2> /dev/null | tr -d '\r\000' | grep -qi '<Enabled>false</Enabled>'
}
wsl_task_install() {
  local st="${FLARMONY_SCHTASKS:-schtasks.exe}" dir vbs m l e
  wsl_has "$st" || die "schtasks.exe is not reachable from WSL (Windows interop is off: /etc/wsl.conf [interop] enabled=true), so the dispatch job cannot be set up"
  dir="$(wsl_launcher_dir)" || die "cannot find %LOCALAPPDATA% on the Windows side (cmd.exe through WSL's interop)"
  mkdir -p "$dir" || die "cannot make $dir"
  vbs="$dir/$(wsl_vbs)"; e=""
  while IFS= read -r l; do [ -z "$l" ] || e="$e $(wsl_word "$l")"; done <<EOF_ENV
$(sched_env)
EOF_ENV
  [ -z "$e" ] || e=" /usr/bin/env$e"
  # the launcher, with no window (0) and no waiting (False): the hold (flarmony _wsl-hold: the distribution stays up while
  # a run goes; one at a time), then one dispatch
  printf 'Set s = CreateObject("WScript.Shell")\r\ns.Run "wsl.exe -d %s --%s /bin/bash %s _wsl-hold", 0, False\r\ns.Run "wsl.exe -d %s --%s /bin/bash %s dispatch", 0, False\r\n' \
    "$(wsl_word "$(wsl_distro)")" "$e" "$(wsl_word "$SELF")" "$(wsl_word "$(wsl_distro)")" "$e" "$(wsl_word "$SELF")" | put_whole "$vbs" || die "cannot write $vbs"
  m=$(( (DISPATCH_SEC + 59) / 60 )); [ "$m" -ge 1 ] || m=1
  "$st" /Create /F /TN "$(wsl_task_name)" /SC MINUTE /MO "$m" /TR "wscript.exe //B //Nologo \"$(wsl_winpath "$vbs")\"" > /dev/null 2>&1 \
    || die "schtasks.exe could not create the task \"$(wsl_task_name)\""
  mkdir -p "$STATE"
  printf 'name=%s\ninterval=%s\nself=%s\nlauncher=%s\n' "$(wsl_task_name)" "$DISPATCH_SEC" "$SELF" "$vbs" > "$(wsl_task_record)"
}
wsl_task_uninstall() {
  local l
  [ -f "$(wsl_task_record)" ] || return 0
  l="$(kv_get "$(wsl_task_record)" launcher 2> /dev/null)"
  if ! "${FLARMONY_SCHTASKS:-schtasks.exe}" /Delete /F /TN "$(wsl_task_name)" > /dev/null 2>&1 && wsl_task_active; then
    die "schtasks.exe could not delete the task \"$(wsl_task_name)\": it goes on"
  fi
  [ -n "$l" ] && rm -f "$l"
  rm -f "$(wsl_task_record)"
  return 0
}
wsl_task_pause() { "${FLARMONY_SCHTASKS:-schtasks.exe}" /Change /TN "$(wsl_task_name)" /DISABLE > /dev/null 2>&1; }
wsl_task_resume() { "${FLARMONY_SCHTASKS:-schtasks.exe}" /Change /TN "$(wsl_task_name)" /ENABLE > /dev/null 2>&1; }
