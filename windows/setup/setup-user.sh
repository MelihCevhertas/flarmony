#!/bin/bash
# setup-user.sh <step> …: Flarmony's Windows setup, as the owner's user in the WSL distribution (setup.ps1 runs it).
#   tools <claude,codex>          install the AI tools chosen (into ~/.local/bin)
#   login <claude|codex|codex-device|github>   one login attempt; nothing to do when logged in. setup.ps1 shows the
#                                 code and link in its window (codex, github) and asks again there; claude runs in a
#                                 console window of its own (its login may need a terminal)
#   core <owner> <lang> <quota> <tools>   Flarmony into ~/flarmony, policy.conf (a new one only), flarmony init;
#                                 exit 3: GitHub's download stalls (setup.ps1 lowers WSL's MTU and runs it again)
#   app <windows folder>          the latest released Windows app (GitHub Actions artifact, needs gh's login) into it
#   doctor                        flarmony doctor
# FL_LANG=tr|en: the language of what it says. A second run changes nothing that is already right.
set -u
exec 2>&1   # one stream: setup.ps1 reads stdout line by line (gh writes its one-time code to stderr)
export PATH="$HOME/.local/bin:$HOME/.codex/bin:$PATH"
REPO_URL="${FLARMONY_REPO_URL:-https://github.com/MelihCevhertas/flarmony}"   # where Flarmony comes from (install.sh's)
REPO="${REPO_URL#https://github.com/}"   # owner/name, for gh
tr_() { if [ "${FL_LANG:-en}" = tr ]; then printf '%s\n' "$1"; else printf '%s\n' "$2"; fi; }
say() { printf '%s\n' "$*"; }

browser_helper() {  # BROWSER for the logins: links open in Windows' default browser
  local d="$HOME/.local/share/flarmony-setup" f
  f="$d/open-url"
  mkdir -p "$d"
  cat > "$f" << 'EOF'
#!/bin/sh
# opens a link in Windows' default browser (Flarmony's setup, for the logins in WSL)
command -v wslview > /dev/null 2>&1 && exec wslview "$1"
r=/mnt/c/Windows/System32/rundll32.exe
command -v rundll32.exe > /dev/null 2>&1 && r=rundll32.exe
exec "$r" url.dll,FileProtocolHandler "$1"
EOF
  chmod 755 "$f"
  export BROWSER="$f"
}

claude_in() { command -v claude > /dev/null 2>&1 && claude auth status 2> /dev/null | grep -Eq '"loggedIn": ?true'; }
codex_in() { command -v codex > /dev/null 2>&1 && codex login status < /dev/null 2>&1 | grep -q 'Logged in'; }
github_in() { gh auth status --hostname github.com > /dev/null 2>&1; }

no_tty() {  # no_tty <command…>: without a controlling terminal and with no input, so nothing can wait unseen
  # wsl.exe gives the Linux side a terminal even when all three handles are pipes: a read from /dev/tty then waits
  # for ever and the setup window only sees silence (17 Dec 15:52, the ASUS: Codex's "Start Codex now?")
  if command -v setsid > /dev/null 2>&1; then setsid -w "$@" < /dev/null; else "$@" < /dev/null; fi
}

fetch_run() {  # fetch_run <url> <shell>: an installer script, downloaded to a file first (a failed download stops)
  local f rc
  f="$(mktemp)"
  if ! curl -fsSL "$1" -o "$f"; then rm -f "$f"; return 1; fi
  # Codex's installer asks "Start Codex now?" on /dev/tty after installing; it reads CODEX_NON_INTERACTIVE
  # (NON_INTERACTIVE alone is overwritten by it: 0.1.2-0.3.1 waited there)
  no_tty env CODEX_NON_INTERACTIVE=1 NON_INTERACTIVE=1 "$2" "$f"; rc=$?
  rm -f "$f"
  return $rc
}

step_tools() {
  local t rc=0
  for t in $(printf '%s' "${1:-}" | tr ',' ' '); do
    case "$t" in
      claude)
        if command -v claude > /dev/null 2>&1; then say "OK    Claude Code: $(claude --version 2> /dev/null | head -n 1)"
        else
          say "...   $(tr_ 'Claude Code kuruluyor' 'Installing Claude Code')"
          fetch_run https://claude.ai/install.sh bash || true
          hash -r
          if command -v claude > /dev/null 2>&1; then say "OK    Claude Code: $(claude --version 2> /dev/null | head -n 1)"
          else say "ERROR $(tr_ 'Claude Code kurulamadı' 'Claude Code could not be installed')"; rc=1; fi
        fi ;;
      codex)
        if command -v codex > /dev/null 2>&1; then say "OK    Codex: $(codex --version 2> /dev/null | head -n 1)"
        else
          say "...   $(tr_ 'Codex kuruluyor' 'Installing Codex')"
          fetch_run https://chatgpt.com/codex/install.sh sh || true
          hash -r
          if command -v codex > /dev/null 2>&1; then say "OK    Codex: $(codex --version 2> /dev/null | head -n 1)"
          else say "ERROR $(tr_ 'Codex kurulamadı' 'Codex could not be installed')"; rc=1; fi
        fi ;;
      '') ;;
      *) say "WARN  unknown tool: $t" ;;
    esac
  done
  return $rc
}

step_login() {
  browser_helper
  case "${1:-}" in
    claude)
      if claude_in; then say "OK    $(tr_ 'Claude Code girişi zaten yapılmış' 'Claude Code is logged in already')"; return 0; fi
      tr_ 'Claude Code girişi: tarayıcı açılır, Claude hesabınla giriş yap ve izin ver.' \
          'Claude Code login: a browser opens; log in with your Claude account and allow it.'
      tr_ 'Kod isterse tarayıcıdaki kodu buraya yapıştır.' 'If it asks for a code, paste the one from the browser here.'
      claude auth login || true
      if claude_in; then say "OK    $(tr_ 'Claude Code girişi tamam' 'Claude Code is logged in')"; sleep 2; return 0; fi
      say "ERROR $(tr_ 'Claude Code girişi olmadı' 'Claude Code is not logged in')"
      printf '%s ' "$(tr_ 'Kapatmak için Enter' 'Press Enter to close')"; read -r _ || true
      return 1 ;;
    codex|codex-device)
      if codex_in; then say "OK    $(tr_ 'Codex girişi zaten yapılmış' 'Codex is logged in already')"; return 0; fi
      if [ "$1" = codex ]; then no_tty codex login || true; else no_tty codex login --device-auth || true; fi
      if codex_in; then say "OK    $(tr_ 'Codex girişi tamam' 'Codex is logged in')"; return 0; fi
      say "ERROR $(tr_ 'Codex girişi olmadı' 'Codex is not logged in')"; return 1 ;;
    github)
      if ! github_in; then
        # without a terminal gh prints the one-time code and the link and waits; setup.ps1 opens the page
        no_tty gh auth login --hostname github.com --git-protocol https --web || true
      fi
      if ! github_in; then say "ERROR $(tr_ 'GitHub girişi olmadı' 'GitHub is not logged in')"; return 1; fi
      gh auth setup-git > /dev/null 2>&1 || say "WARN  gh auth setup-git"
      say "OK    $(tr_ 'GitHub girişi tamam' 'GitHub is logged in')" ;;
    *) say "usage: setup-user.sh login claude|codex|codex-device|github"; return 2 ;;
  esac
}

clone_try() {  # clone_try <label> [git -c options]: one shallow clone into ~/flarmony; a stall ends it within 30 s
  local label="$1" err; shift
  say "...   $(tr_ 'Flarmony GitHub dan indiriliyor' 'downloading Flarmony from GitHub') ($label)"
  rm -rf "$HOME/flarmony.part"
  if err="$(GIT_HTTP_LOW_SPEED_LIMIT=1000 GIT_HTTP_LOW_SPEED_TIME=30 git "$@" clone -q --depth 1 "$REPO_URL.git" "$HOME/flarmony.part" 2>&1)"; then
    mv "$HOME/flarmony.part" "$HOME/flarmony"; return 0
  fi
  say "WARN  git clone ($label): $(printf '%s' "$err" | tail -n 2 | tr '\n' ' ')"
  return 1
}
net_check() {  # what the network looks like from here, for the log (no secrets: public addresses only)
  local u
  say "...   $(tr_ 'ağ denetimi' 'network check')"
  say "      mtu: $(ip -o link show eth0 2> /dev/null | sed -n 's/.* mtu \([0-9]*\).*/\1/p')"
  for u in https://api.github.com/zen https://github.com/MelihCevhertas/flarmony.git/info/refs?service=git-upload-pack \
           https://codeload.github.com/MelihCevhertas/flarmony/tar.gz/refs/heads/main; do
    say "      $(curl -sS -o /dev/null --max-time 60 -w '%{http_code} %{size_download}B %{time_total}s %{http_version}' "$u" 2>&1 | head -n 1)  $u"
  done
}

step_core() {
  local owner="${1:?owner}" lang="${2:?lang}" quota="${3:-off}" tools="${4:-claude}" pol k codex_only=0
  case ",$tools," in *,claude,*) ;; *) codex_only=1 ;; esac
  local rc
  if [ -d "$HOME/flarmony/.git" ]; then
    # 3.0.114 (17 Dec, the ASUS: a new setup brought the new app and left the core at v3.0.111; its "Add" then failed):
    # a second run brings Flarmony to the newest release, a fast-forward only; a stall ends a try within 30 s
    local old new err
    old="$(git -C "$HOME/flarmony" describe --tags 2> /dev/null)"
    say "...   $(tr_ 'Flarmony güncelleniyor' 'updating Flarmony') ($old)"
    if [ -n "$(git -C "$HOME/flarmony" status --porcelain --untracked-files=no 2> /dev/null)" ]; then
      say "WARN  ~/flarmony $(tr_ 'içinde elle değişiklik var: güncellenmedi' 'has changes of its own: not updated') ($old)"
    elif err="$(GIT_HTTP_LOW_SPEED_LIMIT=1000 GIT_HTTP_LOW_SPEED_TIME=30 git -C "$HOME/flarmony" pull -q --ff-only 2>&1)" ||
         err="$(GIT_HTTP_LOW_SPEED_LIMIT=1000 GIT_HTTP_LOW_SPEED_TIME=30 git -c http.version=HTTP/1.1 -C "$HOME/flarmony" pull -q --ff-only 2>&1)"; then
      new="$(git -C "$HOME/flarmony" describe --tags 2> /dev/null)"
      if [ "$new" = "$old" ]; then say "OK    ~/flarmony $(tr_ 'en yeni sürümde' 'is the newest release') ($new)"
      else say "OK    ~/flarmony $(tr_ 'güncellendi' 'updated'): $old -> $new"; fi
    else
      say "WARN  ~/flarmony $(tr_ 'güncellenemedi, eski sürümde kaldı' 'not updated, it stays at') $old (git: $(printf '%s' "$err" | tail -n 1))"
    fi
  else
    if [ -e "$HOME/flarmony" ]; then   # a half copy from an earlier try: kept aside, never deleted
      mv "$HOME/flarmony" "$HOME/flarmony.broken.$(date +%s)" && say "WARN  ~/flarmony $(tr_ 'yarımdı, kenara alındı' 'was incomplete, moved aside')"
    fi
    # 16 Dec, the first machine: three plain clones of a repo under 1 MB each stood still ~6 min and ended
    # "early EOF / invalid index-pack output". Now: one release deep, a stall stops a try within 30 s, the second
    # try over HTTP/1.1. Both failing ends with 3: setup.ps1 then lowers WSL's MTU and runs this step again.
    if ! clone_try 1/2 && ! clone_try 2/2 -c http.version=HTTP/1.1; then
      rm -rf "$HOME/flarmony.part"
      say "ERROR $(tr_ 'Flarmony GitHub dan indirilemedi (bağlantı takılıyor)' 'Flarmony could not be downloaded from GitHub (the connection stalls)')"
      net_check
      return 3
    fi
    say "OK    ~/flarmony ($(git -C "$HOME/flarmony" describe --tags 2> /dev/null))"
  fi
  pol="$HOME/flarmony/policy.conf"
  if [ -f "$pol" ]; then
    say "OK    policy.conf $(tr_ 'zaten var' 'is there')"
  else
    printf '# Written by the Windows setup; see policy.conf.example for the rest.\nOWNER_NAME=%s\nASK_LANG=%s\nQUOTA=%s\n' \
      "$owner" "$lang" "$quota" > "$pol"
    say "OK    policy.conf: OWNER_NAME=$owner ASK_LANG=$lang QUOTA=$quota"
  fi
  # Codex alone (README "Codex alone"): new projects start on Codex. Only in a policy.conf this setup wrote.
  if [ "$codex_only" = 1 ] && head -n 1 "$pol" | grep -q '^# Written by the Windows setup'; then
    for k in EXECUTOR_DEFAULT REVIEWER_DEFAULT; do
      grep -q "^$k=" "$pol" || { printf '%s=codex\n' "$k" >> "$pol"; say "OK    policy.conf: $k=codex"; }
    done
  fi
  say "...   flarmony init"
  bash "$HOME/flarmony/install.sh"; rc=$?
  if [ ! -f "$HOME/flarmony/bin/flarmony" ]; then say "ERROR $(tr_ 'Flarmony kurulmadı: ~/flarmony/bin/flarmony yok' 'Flarmony is not installed: no ~/flarmony/bin/flarmony')"; return 1; fi
  # init ends non-zero while something is left to do (the dispatch job, a login): doctor shows it at the end
  [ "$rc" -eq 0 ] || say "WARN  flarmony init: exit $rc"
  say "OK    $(tr_ 'Flarmony kuruldu' 'Flarmony is installed')"
  return 0
}

step_app() {
  local win="${1:?windows folder}" dest id tag tmp
  github_in || { say "ERROR $(tr_ 'GitHub girişi yok' 'not logged in to GitHub')"; return 1; }
  dest="$(wslpath -a "$win")" || { say "ERROR wslpath $win"; return 1; }
  id="$(gh run list -R "$REPO" --workflow desktop.yml --status success --limit 30 --json databaseId,headBranch \
    --jq '[.[] | select(.headBranch | startswith("v"))][0] | "\(.databaseId) \(.headBranch)"' 2> /dev/null)"
  tag="${id#* }"; id="${id%% *}"
  case "$id" in ''|*[!0-9]*) say "ERROR $(tr_ 'uygulamanın derlemesi bulunamadı' 'no build of the app was found')"; return 1 ;; esac
  say "...   $(tr_ 'uygulama indiriliyor' 'downloading the app'): $tag"
  tmp="$(mktemp -d)"
  if ! gh run download "$id" -R "$REPO" -n flarmony-desktop-windows -D "$tmp"; then
    rm -rf "$tmp"; say "ERROR $(tr_ 'uygulama indirilemedi' 'the app could not be downloaded')"; return 1
  fi
  [ -f "$tmp/flarmony_desktop.exe" ] || { rm -rf "$tmp"; say "ERROR flarmony_desktop.exe $(tr_ 'pakette yok' 'is not in the package')"; return 1; }
  printf '%s\n' "$tag" > "$tmp/flarmony-version.txt"
  mkdir -p "$(dirname "$dest")"
  rm -rf "$dest.new" "$dest.old"
  if ! cp -R "$tmp" "$dest.new"; then rm -rf "$tmp" "$dest.new"; say "ERROR copy to $dest"; return 1; fi
  rm -rf "$tmp"
  if [ -d "$dest" ] && ! mv "$dest" "$dest.old"; then
    say "ERROR $(tr_ 'Flarmony uygulaması açık olabilir: kapatıp kurulumu yeniden çalıştır' 'the Flarmony app may be open: close it and run the setup again')"
    rm -rf "$dest.new"; return 1
  fi
  mv "$dest.new" "$dest" && rm -rf "$dest.old"
  say "OK    $(tr_ 'uygulama' 'the app'): $tag"
}

case "${1:-}" in
  tools) step_tools "${2:-}" ;;
  login) step_login "${2:-}" ;;
  core) shift; step_core "$@" ;;
  app) step_app "${2:-}" ;;
  doctor) "$HOME/flarmony/bin/flarmony" doctor ;;
  net) net_check ;;
  *) say "usage: setup-user.sh tools|login|core|app|doctor …"; exit 2 ;;
esac
