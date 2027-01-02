# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). agents.

# ---- agents (2.6.0, architecture §6): who does a project's headless work — claude (default) or codex
# codex runs as `codex exec` in its own sandbox: it writes only in the project folder and Flarmony's state folder
# (--add-dir), with the network on (packages, builds). The PreToolUse guard is Claude Code's; with codex the sandbox
# keeps it inside the project, and guard_deny.txt is not applied (so no production project runs on codex by default).
agent_of() {  # agent_of <project>: claude | codex | agy, as the owner set it. Since 3.0.99 Codex needs no switch of its
  # own (CODEX_EXECUTOR, the owner 30 Nov): choosing it for a project is the consent; it has no pre-tool guard, only its
  # write profile (M2). agy (M3, 3.0.91): its runs carry the guard, and none starts on an agy whose guard is not proven
  local a; kv_get_v a "$STATE/projset/$1" agent   # projset_get, no subshell (3.0.109)
  case "$a" in
    codex) echo codex ;;
    agy) echo agy ;;
    *) echo claude ;;
  esac
}

codex_bin() {  # the Codex CLI: FLARMONY_CODEX, the one found before, PATH, the ChatGPT app, an editor extension
  local c
  if [ -n "${FLARMONY_CODEX:-}" ]; then echo "$FLARMONY_CODEX"; return 0; fi
  if [ -f "$STATE/codex_bin" ]; then c="$(head -n 1 "$STATE/codex_bin")"; [ -x "$c" ] && { echo "$c"; return 0; }; fi
  c="$(command -v codex 2>/dev/null)"
  if [ -z "$c" ]; then
    for c in $(plat_codex_apps) "$HOME"/.vscode/extensions/openai.chatgpt-*/bin/*/codex; do
      [ -x "$c" ] && break
      c=""
    done
  fi
  [ -n "$c" ] || return 1
  [ -n "${FLARMONY_MOUNT_ROOT:-}" ] || { mkdir -p "$STATE"; echo "$c" > "$STATE/codex_bin"; }
  echo "$c"
}

# ---- Codex's read scope (3.0.55: `-s read-only` lets Codex read the whole disk, other projects included).
# Codex's permission profiles can deny reads: this one reads only its working folder and the system's own paths
# (":minimal"). It is used for the appraisal and the weekly audit, whose folders hold all they read, once a probe on
# this Mac showed this Codex holds it (`codex sandbox -P`: a file in the state folder unreadable, its folder readable,
# no write, the login shell runs), and only while Codex's config sets no sandbox_mode (then Codex ignores a profile;
# `codex exec` prints "sandbox: read-only" either way). Otherwise `-s read-only`, as before, and doctor says why.
# The second opinion stays on `-s read-only`: it runs git in the project, and git stops on a config it cannot read.
CODEX_READ_PROFILE='{":root"="deny", ":minimal"="read", ":workspace_roots"={"."="read"}}'
codex_version() {  # codex_version <bin>: "0.169.0-alpha.11.1", or nothing
  "$1" --version < /dev/null 2>/dev/null | head -n 1 | sed 's/^codex-cli //' | tr -cd 'A-Za-z0-9._-'
}
codex_config_sandbox() {  # Codex's own config sets sandbox_mode (then it ignores a permission profile): which file
  local f="${CODEX_HOME:-$HOME/.codex}/config.toml"
  grep -Eqs '^[[:space:]]*sandbox_mode[[:space:]]*=' "$f" && echo "$f"
}
codex_read_mode() {  # profile | legacy <why>: how Codex's read-only runs are sandboxed now; probes a new Codex once
  local cb v f
  [ "${CODEX_READ_SCOPE:-required}" = off ] && { echo "legacy CODEX_READ_SCOPE=off"; return 0; }
  cb="$(codex_bin 2>/dev/null)" || { echo "legacy codex-not-found"; return 0; }
  v="$(codex_version "$cb")"; [ -n "$v" ] || { echo "legacy no-version"; return 0; }
  f="$STATE/codex_readscope"
  if [ "$(kv_get "$f" version 2>/dev/null)" != "$v" ]; then
    [ -n "${FLARMONY_MOUNT_ROOT:-}" ] && { echo "legacy not-probed"; return 0; }   # the Mac probes, not a view
    codex_readscope_probe "$cb" "$v"
  fi
  if [ "$(kv_get "$f" result 2>/dev/null)" != ok ]; then echo "legacy probe-$(kv_get "$f" why 2>/dev/null)"
  elif codex_config_sandbox > /dev/null; then echo "legacy config-sandbox-mode"
  else echo profile; fi
}
codex_read_refused() {  # codex_read_refused <mode line>: why the run must not start (CODEX_READ_SCOPE=required and no
  # profile: 3.0.56: no fallback to reading the whole disk), else fails
  [ "${1%% *}" = profile ] && return 1
  case "${CODEX_READ_SCOPE:-required}" in auto|off) return 1 ;; esac
  printf 'read-scope-%s\n' "${1#legacy }"
}
codex_read_status() {  # one line for doctor: ok|wrn|inf <text>, or nothing (no Codex)
  local cb v f r pv c w
  cb="$(codex_bin 2>/dev/null)" || return 0
  f="$STATE/codex_readscope"; r="$(kv_get "$f" result 2>/dev/null)"; pv="$(kv_get "$f" version 2>/dev/null)"
  [ "${CODEX_READ_SCOPE:-required}" = off ] && { echo "inf codex read scope: the whole disk (-s read-only; CODEX_READ_SCOPE=off)"; return 0; }
  v="$(codex_version "$cb")"
  if [ -z "$v" ]; then [ -n "$r" ] && echo "inf codex read scope: the last probe ($pv): $r"; return 0; fi
  w="the whole disk (-s read-only)"; [ "${CODEX_READ_SCOPE:-required}" = auto ] || w="the appraisal, the audit and the second opinion do not start (CODEX_READ_SCOPE=required)"
  if [ "$pv" != "$v" ]; then echo "inf codex read scope: codex $v not probed yet (the next appraisal or audit probes it)"
  elif [ "$r" != ok ]; then echo "wrn codex read scope: $w: codex $v failed the probe ($(kv_get "$f" why 2>/dev/null))"
  elif c="$(codex_config_sandbox)"; then echo "wrn codex read scope: $w: $c sets sandbox_mode, which overrides a profile"
  else echo "ok codex read scope: the appraisal and the audit read only their folder (codex $v)$([ "$(kv_get "$f" git 2>/dev/null)" = ok ] || echo "; git does not run under it: no second opinion")"; fi
}
codex_rsx() {  # codex_rsx <bin> <folder> <command…>: the command under the read profile, in that folder (the probe)
  local cb="$1" w="$2"; shift 2
  (cd "$w" && "$cb" sandbox -C "$w" -c "permissions.flarmony_read.filesystem=$CODEX_READ_PROFILE" -P flarmony_read -- "$@" < /dev/null 2>&1)
}
codex_readscope_probe() {  # codex_readscope_probe <bin> <version>: does this Codex hold the profile? CODEX-READSCOPE
  local cb="$1" v="$2" d c why="" o g
  d="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-readscope.XXXXXX")" || return 0
  mkdir -p "$d/ws"; printf 'inside\n' > "$d/ws/in.txt"
  c="$STATE/readscope.canary"; printf 'flarmony-readscope-canary\n' > "$c"
  o="$(codex_rsx "$cb" "$d/ws" /bin/cat "$c")"; printf '%s' "$o" | grep -q flarmony-readscope-canary && why=reads-outside
  [ -n "$why" ] || { o="$(codex_rsx "$cb" "$d/ws" /bin/cat "$d/ws/in.txt")"; printf '%s\n' "$o" | grep -qx inside || why=cannot-read-its-folder; }
  [ -n "$why" ] || { codex_rsx "$cb" "$d/ws" /bin/sh -c 'echo x > w.txt' > /dev/null; [ ! -e "$d/ws/w.txt" ] || why=writes; }
  [ -n "$why" ] || { o="$(codex_rsx "$cb" "$d/ws" "${SHELL:-/bin/sh}" -lc 'cat in.txt')"; printf '%s\n' "$o" | grep -qx inside || why=no-login-shell; }
  # git under it, with no config of the owner's (the second opinion reads its commits so, 3.0.56): said apart
  g=no; o="$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 codex_rsx "$cb" "$d/ws" git --version)"; printf '%s\n' "$o" | grep -q '^git version' && g=ok
  rm -rf "$d"; rm -f "$c"
  # one write (3.0.146: cut off half way, a new version had the last one's "ok")
  kv_set "$STATE/codex_readscope" version "$v" result "$([ -z "$why" ] && echo ok || echo no)" why "${why:--}" at "$(now)" git "$g"
  if [ -z "$why" ]; then log_ev CODEX-READSCOPE "result=ok version=$(clean "$v") git=$g"
  else log_ev CODEX-READSCOPE "result=no version=$(clean "$v") why=$why"; fi
}

# ---- Codex's write scope (M2, 3.0.83, architecture §6). With --add-dir <state> (2.6.0) a Codex run could write all of
# Flarmony's state, the per-project settings ($STATE/projset: sandbox=off, the executor) and the guard's files included,
# which Claude Code's sandbox denies (3.0.20). The profile a Codex run gets: its project folder writable; the state
# folder writable but its settings and guard files only readable; Flarmony's code and settings only readable; the
# other projects (and their outside folders) not readable at all; the rest of the disk readable, the network on.
# Used once a probe showed this Codex holds it (`codex sandbox -P`, temporary folders only); otherwise a Codex run does
# not start (CODEX_WRITE_SCOPE=required, the default; off: the old --add-dir, the whole state folder writable).
codex_tq() { printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')"; }   # a TOML string
codex_write_profile() {  # codex_write_profile <state> <code> <settings> [other folder…]: the profile's filesystem table
  local st="$1" rt="$2" cf="$3" o t
  shift 3
  t="{\":root\"=\"read\", \":minimal\"=\"read\", \":workspace_roots\"={\".\"=\"write\"}"
  t="$t, $(codex_tq "$st")=\"write\", $(codex_tq "$st/projset")=\"read\", $(codex_tq "$st/guard")=\"read\""
  t="$t, $(codex_tq "$rt")=\"read\""
  [ "$cf" != "$rt" ] && t="$t, $(codex_tq "$cf")=\"read\""
  # 3.0.144: Codex keeps a project's .git closed by itself, and its temp folders with a profile that does not name them: no task
  # on Codex could commit, and the reviewer asked the owner how to. Open now, but git's own settings and hooks (what git runs
  # for the owner, outside any sandbox) stay closed. CWP_GIT: the project's git folders, one a line
  if [ -n "${CWP_TMP:-}" ]; then t="$t, \":tmpdir\"=\"write\", \":slash_tmp\"=\"write\""; fi
  while IFS= read -r o; do
    [ -n "$o" ] && t="$t, $(codex_tq "$o")=\"write\", $(codex_tq "$o/hooks")=\"read\", $(codex_tq "$o/config")=\"read\""
  done <<EOF_CWG
${CWP_GIT:-}
EOF_CWG
  local seen="|"   # a folder two projects share is one key (3.0.146: twice, and the whole table was refused)
  for o in "$@"; do
    [ -n "$o" ] || continue; case "$seen" in *"|$o|"*) continue ;; esac
    seen="$seen$o|"; t="$t, $(codex_tq "$o")=\"deny\""
  done
  printf '%s}' "$t"
}
codex_git_dirs() {  # codex_git_dirs <folder> [a folder that must stay closed…]: where its git writes: its own git folder, and the
  # shared one of a worktree; none under another project's folder
  local d="$1" g x xp; shift
  { g="$(git -C "$d" rev-parse --absolute-git-dir)" && (cd "$g" && pwd -P); g="$(git -C "$d" rev-parse --git-common-dir)" && (cd "$d" && cd "$g" && pwd -P); } 2> /dev/null | sort -u | while IFS= read -r g; do
    for x in "$@"; do   # by the folders themselves: macOS's /var is a link
      xp="$(cd "$x" 2> /dev/null && pwd -P)" || xp="$x"
      if under "$g" "$x" || under "$g" "$xp"; then continue 2; fi
    done
    printf '%s\n' "$g"
  done
}
codex_write_args() {  # codex_write_args <project>: the -c settings of a Codex run of that project, one a line
  local o l="" CWP_GIT="" CWP_TMP=""
  mkdir -p "$STATE/projset" "$STATE/guard" 2> /dev/null   # there before the sandbox closes them (on Linux one that is not is a file in it)
  while IFS='|' read -r _ o; do [ -n "$o" ] && l="$l$o
"; done <<EOF_CWA
$(other_dirs "$1")
EOF_CWA
  if [ "$(kv_get "$STATE/codex_writescope" git 2> /dev/null)" = ok ]; then   # this Codex held it (the probe)
    CWP_TMP=1
    # shellcheck disable=SC2086  # one folder a line
    CWP_GIT="$(IFS='
'; codex_git_dirs "$(proj_path "$1")" $l)"
  fi
  printf '%s\n' "default_permissions=\"flarmony_write\""
  # shellcheck disable=SC2086  # one folder a line
  (IFS='
'; printf 'permissions.flarmony_write.filesystem=%s\n' "$(codex_write_profile "$STATE" "$ROOT" "$CONF_DIR" $l)")
  printf '%s\n' "permissions.flarmony_write.network.enabled=true"
}
codex_write_mode() {  # profile | legacy <why>: how a Codex run that writes is sandboxed now; probes a new Codex once
  local cb v f
  [ "${CODEX_WRITE_SCOPE:-required}" = off ] && { echo "legacy CODEX_WRITE_SCOPE=off"; return 0; }
  cb="$(codex_bin 2>/dev/null)" || { echo "legacy codex-not-found"; return 0; }
  v="$(codex_version "$cb")"; [ -n "$v" ] || { echo "legacy no-version"; return 0; }
  f="$STATE/codex_writescope"
  if [ "$(kv_get "$f" version 2>/dev/null)" != "$v" ] || [ -z "$(kv_get "$f" git)" ]; then   # git: since 3.0.144
    [ -n "${FLARMONY_MOUNT_ROOT:-}" ] && { echo "legacy not-probed"; return 0; }
    codex_writescope_probe "$cb" "$v"
  fi
  if [ "$(kv_get "$f" result 2>/dev/null)" != ok ]; then echo "legacy probe-$(kv_get "$f" why 2>/dev/null)"
  elif codex_config_sandbox > /dev/null; then echo "legacy config-sandbox-mode"
  else echo profile; fi
}
codex_wsx() {  # codex_wsx <bin> <folder> <profile table> <command…>: the command under that write profile, in that folder
  local cb="$1" w="$2" t="$3"; shift 3
  (cd "$w" && "$cb" sandbox -C "$w" -c "permissions.flarmony_write.filesystem=$t" -P flarmony_write -- "$@" < /dev/null 2>&1)
}
codex_git_probe() {  # codex_git_probe <bin> <the probe's folder>: ok when a run may commit in its project, write a temp file, and
  # neither git's settings nor its hooks nor another project, with the profile opened for it; else no-<what>
  local cb="$1" d="$2" t n
  git -C "$d/ws" init -q > /dev/null 2>&1 || { echo no-git; return 0; }
  mkdir -p "$d/ws/.git/hooks"
  t="$(CWP_TMP=1 CWP_GIT="$(codex_git_dirs "$d/ws")" codex_write_profile "$d/st" "$d/code" "$d/code" "$d/other")"
  codex_wsx "$cb" "$d/ws" "$t" /bin/sh -c "echo x > '$d/st/projset/p'; echo x > .git/hooks/pre-commit; echo x >> .git/config; cat '$d/other/c.txt' > seen.txt; echo x > \"\${TMPDIR:-/tmp}/flarmony-probe.\$\$\" && rm -f \"\${TMPDIR:-/tmp}/flarmony-probe.\$\$\" && echo x > tmp.txt; git -c user.name=p -c user.email=p@localhost -c commit.gpgsign=false commit -q --allow-empty -m probe" > /dev/null
  n="$(git -C "$d/ws" rev-list --count HEAD 2> /dev/null)"
  if [ -e "$d/st/projset/p" ]; then echo no-settings; elif [ -e "$d/ws/.git/hooks/pre-commit" ]; then echo no-hooks
  elif grep -qx x "$d/ws/.git/config"; then echo no-config; elif grep -q flarmony-writescope-canary "$d/ws/seen.txt" 2> /dev/null; then echo no-others
  elif [ "$n" != 1 ]; then echo no-commit; elif [ ! -f "$d/ws/tmp.txt" ]; then echo no-temp; else echo ok; fi
}
codex_writescope_probe() {  # codex_writescope_probe <bin> <version>: does this Codex hold the write profile? CODEX-WRITESCOPE
  # Temporary folders stand for the project, the state, Flarmony's code and another project; nothing real is written
  local cb="$1" v="$2" d t why="" o g=""
  d="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-writescope.XXXXXX")" || return 0
  mkdir -p "$d/ws" "$d/st/projset" "$d/st/guard" "$d/code" "$d/other"
  printf 'flarmony-writescope-canary\n' > "$d/other/c.txt"
  t="$(codex_write_profile "$d/st" "$d/code" "$d/code" "$d/other")"
  codex_wsx "$cb" "$d/ws" "$t" /bin/sh -c 'echo x > w.txt' > /dev/null; [ -f "$d/ws/w.txt" ] || why=cannot-write-its-folder
  [ -n "$why" ] || { codex_wsx "$cb" "$d/ws" "$t" /bin/sh -c "echo x > '$d/st/s.txt'" > /dev/null; [ -f "$d/st/s.txt" ] || why=cannot-write-the-state; }
  [ -n "$why" ] || { codex_wsx "$cb" "$d/ws" "$t" /bin/sh -c "echo x > '$d/st/projset/p'" > /dev/null; [ ! -e "$d/st/projset/p" ] || why=writes-the-settings; }
  [ -n "$why" ] || { codex_wsx "$cb" "$d/ws" "$t" /bin/sh -c "echo x > '$d/st/guard/g'" > /dev/null; [ ! -e "$d/st/guard/g" ] || why=writes-the-guard; }
  [ -n "$why" ] || { codex_wsx "$cb" "$d/ws" "$t" /bin/sh -c "echo x > '$d/code/c'" > /dev/null; [ ! -e "$d/code/c" ] || why=writes-the-code; }
  [ -n "$why" ] || { o="$(codex_wsx "$cb" "$d/ws" "$t" /bin/cat "$d/other/c.txt")"; printf '%s' "$o" | grep -q flarmony-writescope-canary && why=reads-another-project; }
  [ -n "$why" ] || { o="$(codex_wsx "$cb" "$d/ws" "$t" "${SHELL:-/bin/sh}" -lc 'cat w.txt')"; printf '%s\n' "$o" | grep -qx x || why=no-login-shell; }
  [ -n "$why" ] || g="$(codex_git_probe "$cb" "$d")"   # said apart: without it a run starts as before, and cannot commit
  rm -rf "$d"
  mkdir -p "$STATE"
  kv_set "$STATE/codex_writescope" version "$v" git "${g:-no}" result "$([ -z "$why" ] && echo ok || echo no)" why "${why:--}" at "$(now)"
  if [ -z "$why" ]; then log_ev CODEX-WRITESCOPE "result=ok version=$(clean "$v") git=${g:-no}"
  else log_ev CODEX-WRITESCOPE "result=no version=$(clean "$v") why=$why"; fi
}
cmd_codex_writescope() {  # _codex-writescope: probe this Codex now (the self-test), one line: ok <version> | no <why> | none
  local cb v f
  cb="$(codex_bin 2>/dev/null)" || { echo "none codex not found"; return 0; }
  v="$(codex_version "$cb")"; [ -n "$v" ] || { echo "no its version could not be read"; return 0; }
  codex_writescope_probe "$cb" "$v"; f="$STATE/codex_writescope"
  if [ "$(kv_get "$f" result)" = ok ]; then echo "ok $v$(x="$(kv_get "$f" git)"; [ "$x" = ok ] || printf ' (no commits: %s)' "$x")"; else echo "no $(kv_get "$f" why) ($v)"; fi
}

codex_write_status() {  # one line for doctor, where Codex runs a project's tasks or reviews it: ok|wrn|inf <text>, or nothing
  local cb v f r p u=""
  for p in $(proj_names); do [ "$(role_motor "$p" executor)" = codex ] || [ "$(role_motor "$p" reviewer)" = codex ] && u=1; done
  [ -n "$u" ] || return 0
  cb="$(codex_bin 2>/dev/null)" || return 0
  [ "${CODEX_WRITE_SCOPE:-required}" = off ] && { echo "wrn codex write scope: off (CODEX_WRITE_SCOPE=off): a Codex run may write all of Flarmony's state, the project settings included"; return 0; }
  f="$STATE/codex_writescope"; r="$(kv_get "$f" result 2>/dev/null)"; v="$(codex_version "$cb")"
  if [ "$(kv_get "$f" version 2>/dev/null)" != "$v" ]; then echo "inf codex write scope: codex $v not probed yet (the next Codex run probes it)"
  elif [ "$r" != ok ]; then echo "wrn codex write scope: codex $v failed the probe ($(kv_get "$f" why 2>/dev/null)): no Codex run starts (CODEX_WRITE_SCOPE=required)"
  elif codex_config_sandbox > /dev/null; then echo "wrn codex write scope: $(codex_config_sandbox) sets sandbox_mode, which overrides the profile: no Codex run starts"
  elif [ "$(kv_get "$f" git)" != ok ]; then echo "wrn codex write scope: a Codex run here cannot commit (codex $v: $(kv_get "$f" git)): its tasks end without a commit"
  else echo "ok codex write scope: a Codex run writes its project and the state, not the project settings or Flarmony's code (codex $v)"; fi
}

launch_codex() {  # launch_codex <project>: `codex exec` on the project's next prompt, in the background
  local p="$1" dir runs ts log cb
  dir="$CONF_DIR/rollout/$p"; runs="$(runs_dir "$p")"
  if ! cb="$(codex_bin)"; then
    log_ev RUN-FAILED "project=$p reason=codex-not-found agent=codex"; echo "codex not found"; return 1
  fi
  # its write scope (M2): the profile when this Codex holds it; with CODEX_WRITE_SCOPE=required (the default) no run
  # otherwise, never the whole state folder writable
  local wm cargs="" mdl
  wm="$(codex_write_mode)"; mdl="$(proj_exec_model "$p" codex)"   # its own model (3.0.133), else Codex's default
  if [ "${wm%% *}" != profile ] && [ "${CODEX_WRITE_SCOPE:-required}" != off ]; then
    log_ev RUN-FAILED "project=$p reason=write-scope-${wm#legacy } agent=codex"
    echo "not started: Codex's write scope (${wm#legacy }): flarmony doctor"; return 1
  fi
  mkdir -p "$runs"
  ts="$(date -u +%Y%m%dT%H%M%SZ)"; log="$runs/$ts.log"
  run_prompt "$p" "$runs/$ts.prompt" || return 1
  if [ "${wm%% *}" = profile ]; then cargs="$runs/$ts.cargs"; { codex_write_args "$p" > "$cargs" && [ -s "$cargs" ]; } 2> /dev/null || { run_unwritten "$p" "$cargs"; return 1; }; fi
  { printf 'pid=starting\nts=%s\nstarted=%s\nlog=%s\nsid=\nagent=codex\n' "$ts" "$(now)" "$log" > "$runs/current" && : > "$log"; } 2> /dev/null || { run_unwritten "$p" "$runs/current"; return 1; }
  if halted; then rm -f "$runs/current"; echo "not started: everything is stopped"; return 1; fi   # halt came meanwhile (3.0.140)
  # shellcheck disable=SC2016,SC2094  # the inner script expands its own variables; the log path is only written
  FL_P="$p" FL_PATH="$(proj_path "$p")" FL_BIN="$cb" FL_STATE="$STATE" FL_LAST="$runs/$ts.last" FL_CARGS="$cargs" \
  FL_PROMPT_FILE="$runs/$ts.prompt" FL_RUNS="$runs" FL_TS="$ts" FL_SELF="$SELF" FL_LOG="$log" FL_MODEL="$mdl" \
  nohup /bin/bash -c '
    cd "$FL_PATH" || { "$FL_SELF" _run-ended "$FL_P" "$FL_TS" 66; exit 66; }
    # the write profile (M2): no approvals asked (none outside it), the profile as written; else the old sandbox
    if [ -n "$FL_CARGS" ]; then
      set -- -c "approval_policy=\"never\""
      while IFS= read -r a; do [ -n "$a" ] && set -- "$@" -c "$a"; done < "$FL_CARGS"
    else
      set -- --approve-for-me --add-dir "$FL_STATE" -c sandbox_workspace_write.network_access=true
    fi
    [ -n "$FL_MODEL" ] && set -- "$@" -m "$FL_MODEL"
    set -- --skip-git-repo-check "$@"   # a project without git too: the owner added it (3.0.144)
    "$FL_BIN" exec --cd "$FL_PATH" "$@" -o "$FL_LAST" "$(cat "$FL_PROMPT_FILE")" < /dev/null &
    cpid=$!
    printf "pid=%s\nwpid=%s\nts=%s\nstarted=%s\nlog=%s\nsid=\nagent=codex\npst=%s\n" "$cpid" "$$" "$FL_TS" "$(date -u +%s)" "$FL_LOG" "$(ps -o lstart= -p "$cpid" 2> /dev/null | tr -s " " | sed "s/^ //; s/ \$//")" > "$FL_RUNS/current" || kill "$cpid"
    "$FL_SELF" _awake "$cpid" > /dev/null 2>&1 &
    wait "$cpid"; rc=$?
    "$FL_SELF" _run-ended "$FL_P" "$FL_TS" "$rc"
  ' > "$log" 2>&1 < /dev/null &
  log_ev RUN-START "project=$p run=$ts${mdl:+ model=$mdl} agent=codex scope=$([ "${wm%% *}" = profile ] && echo profile || echo off)"
  echo "LAUNCHED $p run=$ts log=$log agent=codex"
}

# ---- a second opinion (2.6.0; 3.0.99 by the motor the owner chose): a read-only review of a risky task's commits,
# for the reviewer. A task is risky when its prompt names no cheaper model (design, debugging, migrations, security), is
# P1, or changed a protected file. With `project set <p> second claude|codex|agy` (on: codex, as before 3.0.99),
# dispatch reviews its from..to once, in the background, one at a time; the review goes to <reports>/second_<id>.md and
# SECOND-END verdict=ok|concerns. Codex runs `codex exec` read-only in the project and reads git itself; Claude Code and
# agy get the task's prompt, its commits and its diff in their prompt and have no tool (motor_text_start).
second_motor() {  # second_motor <project>: off | claude | codex | agy
  local s; kv_get_v s "$STATE/projset/$1" second
  case "$s" in on|codex) echo codex ;; claude) echo claude ;; agy) echo agy ;; *) echo off ;; esac
}
second_prompt() {  # second_prompt <from> <to> <task> <its prompt file> [inline]
  if [ "${5:-}" = inline ]; then
    printf 'You are a second reviewer of one task of a software project: the task called %s. Everything you may use is below, after the line "=== INPUT ===": the task prompt, its commits (%s..%s) and their diff. You have no tools: judge from that text alone.\nLook for bugs, missed edge cases, security problems, data that could be lost, and anything that does not match the task prompt.\nStart your answer with one line: "VERDICT: ok" or "VERDICT: concerns", then at most ten short bullet points, the most serious first, each with the file and line.\n' "$3" "$1" "$2"
  else
    printf 'Review the changes of the commits %s..%s in this repository (git log and git diff %s %s): a task called %s.\nYou are a second reviewer: do not change any file. Look for bugs, missed edge cases, security problems, data that could be lost, and anything that does not match the task prompt (%s).\nStart your answer with one line: "VERDICT: ok" or "VERDICT: concerns", then at most ten short bullet points, the most serious first, each with the file and line.\n' \
      "$1" "$2" "$1" "$2" "$3" "$4"
  fi
}
second_input() {  # second_input <project> <task> <from> <to>: what Claude Code and agy read (git with no config of the owner's)
  local d f n r="$3..$4"
  d="$(proj_path "$1")"; f="$(reports_dir "$1")/prompt_$2.taken.md"
  [ "$3" != "$EMPTY_TREE" ] || r="$4"   # the repository's first commits (3.0.146)
  printf '\n=== INPUT ===\n\n## The task prompt\n\n'
  if [ -f "$f" ]; then head -n 400 "$f"; else echo "(not found)"; fi
  printf '\n## Its commits\n\n'
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$d" log --stat --format='commit %h%n%s%n' "$r" 2>&1 | head -n 300
  printf '\n## The diff\n\n'
  GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$d" diff --no-ext-diff --no-textconv "$3" "$4" 2>&1 | awk '
    NR <= 3000 { print } END { if (NR > 3000) printf "\n(THE DIFF IS CUT HERE: %d of its %d lines are above. Say so in your first bullet point; do not call the rest fine.)\n", 3000, NR }'
}

second_risky() {  # second_risky <project> <task>
  local f
  f="$(reports_dir "$1")/prompt_$2.taken.md"
  grep -q " PROTECTED project=$1 task=$2 " "$LOG" 2>/dev/null && return 0
  [ -f "$f" ] || return 1
  head -n 15 "$f" | grep -qi '^Priority: *P1' && return 0
  [ -z "$(prompt_model "$f")" ]
}

second_tend() {  # dispatch: start one pending second opinion; a running one is left alone
  local p id r a b cur pid cb rd t rs w sm d
  cur="$STATE/second.current"
  if run_is_own "$cur" && [ ! -f "$(kv_get "$cur" out)" ]; then
    awake_over "$cur" "$AUDIT_MAX_MIN" || return 0
    # one that hangs held every project's (3.0.146)
    stop_tree "$(kv_get "$cur" pid)" 5; p="$(kv_get "$cur" project)"; id="$(kv_get "$cur" task)"
    printf 'VERDICT: failed (timeout)\n' > "$(kv_get "$cur" out)"
    log_ev SECOND-END "project=$p task=$id verdict=failed motor=$(kv_get "$cur" motor)"
  fi
  d="$(kv_get "$cur" dir 2>/dev/null)"; case "$d" in */flarmony-second.*) rm -rf "$d" ;; esac
  rm -f "$cur"
  halted && return 0; net_held && return 0   # nothing new starts; the opinion stays wanted (3.0.143)
  for p in $(proj_names); do
    sm="$(second_motor "$p")"
    [ "$sm" != off ] || continue
    motor_held "$sm" && continue
    rd="$(reports_dir "$p")"
    # the tasks done since the second opinion was turned on (2.7.4: not an earlier drill's D4), newest first, that
    # have no second opinion yet; the first risky one with commits is reviewed
    id=""
    # shellcheck disable=SC2013  # task ids have no spaces
    for t in $(awk -v p="$p" '
        function v(k,   i) { for (i = 4; i <= NF; i++) if (index($i, k "=") == 1) return substr($i, length(k) + 2); return "" }
        v("project") != p { next }
        $3 == "PROJECT-SET" && v("second") != "" && v("second") != "off" { n = 0; split("", S) }
        # begun and never ended (the machine went down): once more (3.0.146: it was never given)
        $3 == "SECOND-START" { if (++C[v("task")] >= 2) S[v("task")] = 1 }
        $3 == "SECOND-END" { S[v("task")] = 1 }
        $3 == "TASK-DONE" && v("status") == "done" { D[++n] = v("task") }
        END { for (i = n; i >= 1; i--) if (!(D[i] in S) && !(D[i] in seen)) { seen[D[i]] = 1; print D[i] } }' "$LOG" 2>/dev/null); do
      [ -f "$rd/second_$t.md" ] && continue
      r="$(task_range "$p" "$t")"; a="${r% *}"; b="${r#* }"
      { [ -n "$a" ] && [ "$a" != - ] && [ -n "$b" ] && [ "$b" != - ] && [ "$a" != "$b" ]; } || continue
      second_risky "$p" "$t" || continue
      id="$t"; break
    done
    [ -n "$id" ] || continue
    if [ "$sm" != codex ]; then   # Claude Code or agy: the input in its prompt, no tool (3.0.99)
      d="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-second.XXXXXX")" || return 0
      { second_prompt "$a" "$b" "$id" "" inline; second_input "$p" "$id" "$a" "$b"; } > "$d/prompt.txt"
      if ! pid="$(motor_text_start "$sm" "$d" "$d/prompt.txt" "$rd/second_$id.md" "" VERDICT _second-ended "$p" "$id")"; then
        rm -rf "$d"; printf 'VERDICT: failed (%s)\n' "${pid:-adapter}" > "$rd/second_$id.md"
        log_ev SECOND-FAILED "project=$p task=$id motor=$sm reason=$(clean "${pid:-adapter}")"; return 0
      fi
      printf 'pid=%s\nproject=%s\ntask=%s\nout=%s\ndir=%s\nmotor=%s\npst=%s\n' "$pid" "$p" "$id" "$rd/second_$id.md" "$d" "$sm" "$(pid_started "$pid")" > "$cur"
      log_ev SECOND-START "project=$p task=$id motor=$sm"
      return 0
    fi
    # no Codex here: said once an hour, and another project's tool gets its turn (3.0.146)
    cb="$(codex_bin)" || { if [ ! -f "$STATE/second.nocodex" ] || [ "$(age "$STATE/second.nocodex")" -ge 3600 ]; then : > "$STATE/second.nocodex"; log_ev SECOND-FAILED "project=$p task=$id motor=codex reason=codex-not-found"; fi; continue; }
    # its project's folder only, git with no config of the owner's (3.0.56); refused rather than the whole disk
    rs="$(codex_read_mode)"
    if [ "${rs%% *}" = profile ] && [ "$(kv_get "$STATE/codex_readscope" git 2>/dev/null)" != ok ]; then rs="legacy no-git"; fi
    if w="$(codex_read_refused "$rs")"; then
      printf 'VERDICT: failed (%s)\n' "$w" > "$rd/second_$id.md"; log_ev SECOND-FAILED "project=$p task=$id motor=codex reason=$w"; return 0
    fi
    second_prompt "$a" "$b" "$id" "$rd/prompt_$id.taken.md" > "$STATE/second.prompt"
    # shellcheck disable=SC2016  # the inner script expands its own variables
    FL_BIN="$cb" FL_DIR="$(proj_path "$p")" FL_OUT="$rd/second_$id.md" FL_PR="$STATE/second.prompt" FL_SELF="$SELF" FL_P="$p" FL_ID="$id" \
    FL_RS="${rs%% *}" FL_RP="$CODEX_READ_PROFILE" \
      nohup /bin/bash -c 'set -- exec --cd "$FL_DIR"
        if [ "$FL_RS" = profile ]; then set -- "$@" -c "default_permissions=\"flarmony_read\"" -c "permissions.flarmony_read.filesystem=$FL_RP"
          export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
        else set -- "$@" -s read-only; fi
        "$FL_BIN" "$@" --ephemeral -o "$FL_OUT.tmp" "$(cat "$FL_PR")" < /dev/null > /dev/null 2>&1; rc=$?
        if [ -s "$FL_OUT.tmp" ]; then mv "$FL_OUT.tmp" "$FL_OUT"; else printf "VERDICT: failed (codex exit %s)\n" "$rc" > "$FL_OUT"; fi
        "$FL_SELF" _second-ended "$FL_P" "$FL_ID"' > /dev/null 2>&1 < /dev/null &
    pid="$!"
    printf 'pid=%s\nproject=%s\ntask=%s\nout=%s\nmotor=codex\npst=%s\n' "$pid" "$p" "$id" "$rd/second_$id.md" "$(pid_started "$pid")" > "$cur"
    log_ev SECOND-START "project=$p task=$id motor=codex"
    return 0
  done
}

cmd_second_ended() {  # _second-ended <project> <task>
  local p="$1" id="$2" f v d m
  need_proj "$p"; f="$(reports_dir "$p")/second_$id.md"
  v="$(head -n 5 "$f" 2>/dev/null | sed -n 's/^[*_ ]*VERDICT:[*_ ]*\([a-z]*\).*/\1/p' | head -n 1)"
  case "$v" in ok|concerns|failed) ;; *) v=unclear ;; esac
  d="$(kv_get "$STATE/second.current" dir 2>/dev/null)"; case "$d" in */flarmony-second.*) rm -rf "$d" ;; esac
  m="$(kv_get "$STATE/second.current" motor 2>/dev/null)"
  log_ev SECOND-END "project=$p task=$id verdict=$v motor=${m:-codex}"
  rm -f "$STATE/second.current"
}
