# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). platform-linux.

# ---- Linux (2.7.0, architecture §7): a systemd user timer, the Secret Service (secret-tool), systemd-inhibit.
# Only lib/04-platform.sh calls these. The timer needs a user manager: on a server, loginctl enable-linger <user>.
linux_unit_dir() { echo "${FLARMONY_SYSTEMD_USER:-$HOME/.config/systemd/user}"; }
linux_timer_path() { printf '%s/flarmony-dispatch.timer' "$(linux_unit_dir)"; }
linux_service_path() { printf '%s/flarmony-dispatch.service' "$(linux_unit_dir)"; }
linux_systemctl() { "${FLARMONY_SYSTEMCTL:-systemctl}" --user "$@"; }
# KillMode=process: the runs a dispatch starts outlive it (launchd's AbandonProcessGroup)
linux_timer_current() {
  grep -q '^KillMode=process$' "$(linux_service_path)" 2>/dev/null && grep -q "^OnUnitActiveSec=${DISPATCH_SEC}s$" "$(linux_timer_path)" 2>/dev/null && sched_env_in "$(linux_service_path)" unit_esc || return 1
  sched_same "$(sed -n 's/^ExecStart=\/bin\/bash \(.*\) dispatch$/\1/p' "$(linux_service_path)" | sed 's/^"\(.*\)"$/\1/; s/%%/%/g')"
}
unit_esc() { printf '%s' "$1" | sed 's/%/%%/g'; }   # % starts a specifier in a unit
unit_arg() { case "$1" in *[!A-Za-z0-9_./:@+%-]*) printf '"%s"' "$(unit_esc "$1")" ;; *) unit_esc "$1" ;; esac; }   # one word of ExecStart, a space in it too

linux_timer_install() {
  local l env=""
  while IFS= read -r l; do [ -z "$l" ] || env="$env
Environment=\"$(unit_esc "$l")\""; done <<EOF_ENV
$(sched_env)
EOF_ENV
  mkdir -p "$(linux_unit_dir)"
  cat <<UNIT | put_whole "$(linux_service_path)" || die "cannot write $(linux_service_path)"
[Unit]
Description=Flarmony dispatch: headless runs, questions, drills, self-tests

[Service]
Type=oneshot
ExecStart=/bin/bash $(unit_arg "$SELF") dispatch
KillMode=process
Environment=$(unit_arg "PATH=/usr/local/bin:/usr/bin:/bin:$HOME/.local/bin")$env
StandardOutput=append:$(unit_esc "$STATE")/dispatch.log
StandardError=append:$(unit_esc "$STATE")/dispatch.log
UNIT
  cat <<UNIT | put_whole "$(linux_timer_path)" || die "cannot write $(linux_timer_path)"
[Unit]
Description=Flarmony dispatch every ${DISPATCH_SEC} s

[Timer]
OnBootSec=60
OnUnitActiveSec=${DISPATCH_SEC}s
AccuracySec=10s

[Install]
WantedBy=timers.target
UNIT
  linux_systemctl daemon-reload > /dev/null 2>&1
  linux_systemctl enable --now flarmony-dispatch.timer > /dev/null 2>&1 \
    || die "systemctl --user could not start flarmony-dispatch.timer (is there a user manager? loginctl enable-linger $(id -un))"
}
linux_timer_uninstall() {
  [ -f "$(linux_timer_path)" ] || return 0
  if ! linux_systemctl disable --now flarmony-dispatch.timer > /dev/null 2>&1 && linux_timer_active; then
    die "systemctl --user did not stop flarmony-dispatch.timer: its files stay"
  fi
  rm -f "$(linux_timer_path)" "$(linux_service_path)"
  linux_systemctl daemon-reload > /dev/null 2>&1
  return 0
}
linux_timer_active() { linux_systemctl is-active --quiet flarmony-dispatch.timer > /dev/null 2>&1; }   # W1
linux_linger_hint() { printf 'loginctl enable-linger %s' "$(id -un)"; }   # a user manager that outlives the login (W1)
linux_user_manager() {  # a systemd user manager answers (W1: none in a container, nor in WSL without systemd)
  [ -n "${FLARMONY_SYSTEMCTL:-}" ] || command -v systemctl > /dev/null 2>&1 || return 1
  linux_systemctl show-environment > /dev/null 2>&1
}
linux_sandbox_missing() {  # Claude Code's sandbox on Linux: bubblewrap (bwrap) and socat (W1)
  local t
  for t in bwrap socat; do
    if [ -n "${FLARMONY_SANDBOX_PATH:-}" ]; then [ -x "$FLARMONY_SANDBOX_PATH/$t" ] && continue   # tests
    elif command -v "$t" > /dev/null 2>&1; then continue; fi
    case "$t" in bwrap) echo bubblewrap ;; *) echo "$t" ;; esac
  done
  return 0
}
linux_timer_pause() { linux_systemctl stop flarmony-dispatch.timer > /dev/null 2>&1; }
linux_timer_resume() { linux_systemctl start flarmony-dispatch.timer > /dev/null 2>&1; }

linux_has_secret_tool() { command -v "${FLARMONY_SECRET_TOOL:-secret-tool}" > /dev/null 2>&1; }
linux_secret() {  # secret-tool lookup service <name>: stored with secret-tool store --label=… service <name>
  local c
  linux_has_secret_tool || return 1
  c="$("${FLARMONY_SECRET_TOOL:-secret-tool}" lookup service "$1" 2>/dev/null)"
  [ -n "$c" ] || return 1
  printf '%s' "$c"
}

linux_has_inhibit() { command -v "${FLARMONY_INHIBIT:-systemd-inhibit}" > /dev/null 2>&1; }
linux_awake() {  # no suspend while the run goes (tail --pid waits for it)
  linux_has_inhibit || return 0
  exec "${FLARMONY_INHIBIT:-systemd-inhibit}" --what=sleep:idle --who=flarmony --why="a headless run" --mode=block \
    tail --pid="$1" -f /dev/null
}

linux_claude_paths() { printf '%s\n' /usr/local/bin/claude /usr/bin/claude; }
linux_gh_paths() { printf '%s\n' /usr/bin/gh /usr/local/bin/gh; }
linux_tmp_dirs() { printf '%s\n' /tmp /var/tmp; }
linux_secrets_dir() { printf '%s' "${XDG_CONFIG_HOME:-$HOME/.config}/flarmony/secrets"; }
linux_sysinfo() { sed -n 's/^PRETTY_NAME=//p' /etc/os-release 2>/dev/null | tr -d '"'; }
