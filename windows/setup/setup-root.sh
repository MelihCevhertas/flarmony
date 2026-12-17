#!/bin/bash
# setup-root.sh <user> <new|old>: Flarmony's Windows setup, as root in the WSL distribution (setup.ps1 runs it).
# <new>: the setup creates <user> (the distribution had no user of its own). Makes <user> the default user, turns
# systemd on and installs the packages Flarmony and the AI tools need. A second run changes nothing that is right.
set -u
exec 2>&1   # one stream for setup.ps1
if [ "${1:-}" = --mtu ]; then   # --mtu N: WSL's network packets at most N bytes now and at each start (a stalling download)
  ip link set dev eth0 mtu "${2:?--mtu N}" || exit 1
  c=/etc/wsl.conf; [ -f "$c" ] || : > "$c"
  MTU_FIX="$2"
fi
u="${1:?usage: setup-root.sh <user> <new|old>}"
kind="${2:-old}"
export DEBIAN_FRONTEND=noninteractive
say() { printf '%s\n' "$*"; }

ini_set() {  # ini_set <file> <section> <key> <value>: the key in that section, added or changed; the rest kept
  local t="$1.tmp.$$"
  awk -v s="[$2]" -v k="$3" -v v="$4" '
    { t = $0; gsub(/^[ \t]+|[ \t]+$/, "", t) }
    t ~ /^\[.*\]$/ { if (insec && !done) { print k "=" v; done = 1 } insec = (t == s); print; next }
    insec { kk = t; sub(/[ \t]*=.*/, "", kk); if (kk == k) { if (!done) print k "=" v; done = 1; next } }
    { print }
    END { if (!done) { if (insec) print k "=" v; else { print ""; print s; print k "=" v } } }
  ' "$1" > "$t" && mv "$t" "$1"
}

if [ -n "${MTU_FIX:-}" ]; then
  ini_set /etc/wsl.conf boot command "ip link set dev eth0 mtu $MTU_FIX"
  say "OK    MTU $MTU_FIX ($(tr -d '\n' < /sys/class/net/eth0/mtu 2> /dev/null)); /etc/wsl.conf [boot] command"
  exit 0
fi
if id -u "$u" > /dev/null 2>&1; then
  say "OK    user $u is there"
elif [ "$kind" = new ]; then
  useradd -m -s /bin/bash -G sudo "$u" || { say "ERROR could not create the user $u"; exit 1; }
  say "OK    user $u created"
else
  say "ERROR no user $u in this distribution"; exit 1
fi
if [ "$kind" = new ]; then
  # In WSL whoever can start the distribution can be root anyway (wsl.exe -u root): a sudo password protects nothing
  # here, and the setup leaves no password to remember. Only for a user this setup created.
  printf '%s ALL=(ALL) NOPASSWD:ALL\n' "$u" > /etc/sudoers.d/90-flarmony-setup && chmod 440 /etc/sudoers.d/90-flarmony-setup
fi

c=/etc/wsl.conf
[ -f "$c" ] || : > "$c"
ini_set "$c" user default "$u"
ini_set "$c" boot systemd true
say "OK    /etc/wsl.conf: default user $u, systemd on"

apt_get() { apt-get -o DPkg::Lock::Timeout=600 -y -q "$@"; }
need="git curl ca-certificates bubblewrap socat unzip"
missing=""
for p in $need gh wslu; do dpkg -s "$p" > /dev/null 2>&1 || missing="$missing $p"; done
if [ -z "$missing" ]; then
  say "OK    packages are there"
else
  say "...   packages:$missing"
  apt_get update > /dev/null || say "WARN  apt-get update failed"
  # shellcheck disable=SC2086
  apt_get install $need || { say "ERROR the packages could not be installed: $need"; exit 1; }
  apt_get install gh > /dev/null 2>&1 || {
    # gh from GitHub's own package source when the distribution has none
    curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg -o /usr/share/keyrings/githubcli-archive-keyring.gpg &&
      printf 'deb [arch=%s signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main\n' \
        "$(dpkg --print-architecture)" > /etc/apt/sources.list.d/github-cli.list &&
      apt_get update > /dev/null && apt_get install gh
  } || { say "ERROR gh (GitHub CLI) could not be installed"; exit 1; }
  apt_get install wslu > /dev/null 2>&1 || say "WARN  wslu is not there (links are opened another way)"
  say "OK    packages installed"
fi
exit 0
