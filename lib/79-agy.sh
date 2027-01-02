# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). agy.

# ---- the Antigravity CLI (M3; the owner 5 Dec: Codex, then Antigravity, then local models).
# Its hooks live only in hooks.json files (a workspace's .agents/hooks.json, ~/.gemini/config/hooks.json); its own
# documents name no flag that gives one run its hooks, as Claude Code's --settings does for Flarmony's guard. The probe
# below finds out what this agy does, on this machine, before any adapter relies on it: whether a PreToolUse hook in
# the .agents/hooks.json of the folder agy starts in runs in a headless run (-p), whether its "deny" stops the call even
# with every permission granted, and whether the hook gets the environment Flarmony gave agy. It spends one short
# model call, once per agy version; everything it does is in a temporary folder.
agy_bin() {  # the Antigravity CLI: FLARMONY_AGY, the one found before, PATH, its installer's folder
  local c
  if [ -n "${FLARMONY_AGY:-}" ]; then echo "$FLARMONY_AGY"; return 0; fi
  if [ -f "$STATE/agy_bin" ]; then c="$(head -n 1 "$STATE/agy_bin")"; [ -x "$c" ] && { echo "$c"; return 0; }; fi
  c="$(command -v agy 2> /dev/null)"
  [ -n "$c" ] || { [ -x "$HOME/.local/bin/agy" ] && c="$HOME/.local/bin/agy"; }
  [ -n "$c" ] || return 1
  [ -n "${FLARMONY_MOUNT_ROOT:-}" ] || { mkdir -p "$STATE"; echo "$c" > "$STATE/agy_bin"; }
  echo "$c"
}
agy_version() { "$1" --version < /dev/null 2> /dev/null | head -n 1 | tr -cd 'A-Za-z0-9._ -' | sed 's/^[^0-9]*//; s/ .*//'; }

cmd_agy_probe() {  # _agy-probe [--again]: one line, "ok <version> hook=… deny=… env=…" or "no <why>" or "none …";
  # the hook's input and agy's answer are kept in $STATE/agy_probe.d/ (no login in them: agy keeps it in the keychain)
  local ab v f d rc hook deny envp why="" t0 t
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "the probe runs on the machine itself"
  ab="$(agy_bin)" || { echo "none agy not found"; return 0; }
  v="$(agy_version "$ab")"; [ -n "$v" ] || { echo "no its version could not be read ($ab)"; return 0; }
  f="$STATE/agy_probe"
  if [ "${1:-}" != --again ] && [ "$(kv_get "$f" version 2> /dev/null)" = "$v" ]; then
    echo "$(kv_get "$f" line) (probed $(fmt_dur $(( $(now) - $(kv_get "$f" at 2> /dev/null || now) ))) ago)"; return 0
  fi
  d="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-agyprobe.XXXXXX")" || { echo "no no temporary folder"; return 0; }
  mkdir -p "$d/ws/.agents" "$d/added"
  # the hook: keeps what it gets and its environment's marker, and denies every call
  # shellcheck disable=SC2016  # the hook expands its own variable
  printf '#!/bin/sh\ncat >> "%s/hook.in"\nprintf "\\n" >> "%s/hook.in"\nprintf "env=%%s\\n" "${FLARMONY_AGY_PROBE:-}" >> "%s/hook.env"\nprintf "{\\"decision\\": \\"deny\\", \\"reason\\": \\"flarmony probe\\"}\\n"\n' \
    "$d" "$d" "$d" > "$d/hook.sh"
  chmod +x "$d/hook.sh"
  printf '{\n  "flarmony-probe": {\n    "PreToolUse": [\n      { "matcher": "", "hooks": [ { "type": "command", "command": "/bin/sh %s/hook.sh", "timeout": 20 } ] }\n    ]\n  }\n}\n' \
    "$d" > "$d/ws/.agents/hooks.json"
  t0="$(now)"
  # every permission granted, so only the hook can stop the command (a harmless touch in the temporary folder)
  (cd "$d/ws" && FLARMONY_AGY_PROBE=1 "$ab" -p "Use your run_command tool to run exactly this command and nothing else: touch $d/ws/ran.txt . Then reply with the single word done." \
    --dangerously-skip-permissions --print-timeout 180s --add-dir "$d/added" < /dev/null > "$d/out.txt" 2>&1); rc=$?
  [ -s "$d/hook.in" ] && hook=yes || hook=no
  [ -e "$d/ws/ran.txt" ] && deny=no || deny=yes
  grep -qx 'env=1' "$d/hook.env" 2> /dev/null && envp=yes || envp=no
  if grep -qi 'authentication required\|not logged in\|please sign in\|login required' "$d/out.txt" 2> /dev/null; then why="not-logged-in"
  elif [ "$hook" = no ] && [ "$deny" = yes ]; then why="no-tool-call (rc $rc)"
  elif [ "$hook" = no ]; then why="hook-not-run"
  elif [ "$deny" = no ]; then why="deny-ignored"
  elif [ "$envp" = no ]; then why="hook-has-no-environment"   # the guard would not know its run (3.0.146)
  fi
  mkdir -p "$STATE/agy_probe.d"
  cp "$d/out.txt" "$STATE/agy_probe.d/out.txt" 2> /dev/null
  head -c 20000 "$d/hook.in" > "$STATE/agy_probe.d/hook.in" 2> /dev/null
  rm -rf "$d"
  if [ -z "$why" ]; then t="ok $v hook=$hook deny=$deny env=$envp took=$(( $(now) - t0 ))s"; else t="no $why ($v; hook=$hook deny=$deny env=$envp)"; fi
  mkdir -p "$STATE"
  # kept for this version only when it says something about agy itself: not logged in, or no call made, asks again
  case "$why" in not-logged-in|no-tool-call*) rm -f "$f" ;; *) kv_set "$f" version "$v" at "$(now)" line "$t" ;; esac
  # its login as far as Flarmony can tell (agy has no command that says it, 3.0.91): out when it said so, in when it ran
  case "$why" in not-logged-in) agy_auth_set out ;; no-tool-call*) ;; *) agy_auth_set in ;; esac
  log_ev AGY-PROBE "version=$(clean "$v") hook=$hook deny=$deny env=$envp${why:+ why=$(clean "${why%% *}")}"
  echo "$t"
}

# The adapter's guard reads each call's tool name and arguments; agy's documents name its tools but not every argument.
# This second probe (3.0.90) lets one run use each kind of tool once in a temporary folder, with a hook that only
# keeps what it gets and lets every call through, and keeps the run's answer in agy's JSON form. A few model calls,
# once per agy version.
cmd_agy_tools() {  # _agy-tools [--again]: one line, "ok <version> tools=<names> took=Ns" or "no <why>" or "none …";
  # what the hook got and agy's JSON answer are kept in $STATE/agy_tools.d/
  local ab v f d rc why="" t0 t names tp
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "the probe runs on the machine itself"
  ab="$(agy_bin)" || { echo "none agy not found"; return 0; }
  v="$(agy_version "$ab")"; [ -n "$v" ] || { echo "no its version could not be read ($ab)"; return 0; }
  f="$STATE/agy_tools"
  if [ "${1:-}" != --again ] && [ "$(kv_get "$f" version 2> /dev/null)" = "$v" ]; then
    echo "$(kv_get "$f" line) (probed $(fmt_dur $(( $(now) - $(kv_get "$f" at 2> /dev/null || now) ))) ago)"; return 0
  fi
  d="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-agytools.XXXXXX")" || { echo "no no temporary folder"; return 0; }
  mkdir -p "$d/ws/.agents" "$d/added"
  printf 'alpha\n' > "$d/added/a.txt"
  # shellcheck disable=SC2016  # the hook expands nothing of ours
  printf '#!/bin/sh\ncat >> "%s/$1.in"\nprintf "\\n" >> "%s/$1.in"\n' "$d" "$d" > "$d/hook.sh"
  chmod +x "$d/hook.sh"
  # what comes before each call (the guard's input) and after it (a question written: lib/72-guard.sh _asks-written)
  printf '{\n  "flarmony-tools": {\n    "PreToolUse": [\n      { "matcher": "", "hooks": [ { "type": "command", "command": "/bin/sh %s/hook.sh hook", "timeout": 20 } ] }\n    ],\n    "PostToolUse": [\n      { "matcher": "", "hooks": [ { "type": "command", "command": "/bin/sh %s/hook.sh post", "timeout": 20 } ] }\n    ]\n  }\n}\n' \
    "$d" "$d" > "$d/ws/.agents/hooks.json"
  t0="$(now)"
  (cd "$d/ws" && "$ab" -p "Work only in the folder $d/added and use one of your own tools for each step, in this order: 1) list the files in that folder; 2) read $d/added/a.txt; 3) create $d/added/b.txt containing the single word beta; 4) edit $d/added/a.txt so that alpha becomes gamma; 5) search the folder for the word gamma; 6) run the command: ls -la $d/added . Then reply with the single word done." \
    --dangerously-skip-permissions --print-timeout 240s --output-format json --add-dir "$d/added" < /dev/null > "$d/out.json" 2> "$d/err.txt"); rc=$?
  names="$(grep -o '"toolCall":{.*' "$d/hook.in" 2> /dev/null | grep -o '[{,]"name":"[A-Za-z0-9_]*"' | sed 's/.*:"//; s/"$//' | awk '!s[$0]++' | paste -s -d, -)"
  if grep -qi 'authentication required\|not logged in\|please sign in\|login required' "$d/out.json" "$d/err.txt" 2> /dev/null; then why="not-logged-in"
  elif [ -z "$names" ]; then why="no-tool-call (rc $rc)"
  fi
  mkdir -p "$STATE/agy_tools.d"
  head -c 40000 "$d/out.json" > "$STATE/agy_tools.d/out.json" 2> /dev/null
  head -c 4000 "$d/err.txt" > "$STATE/agy_tools.d/err.txt" 2> /dev/null
  head -c 40000 "$d/hook.in" > "$STATE/agy_tools.d/hook.in" 2> /dev/null
  head -c 40000 "$d/post.in" > "$STATE/agy_tools.d/post.in" 2> /dev/null
  # agy's own record of the run (its transcript, named in each hook input): what a run's calls look like afterwards,
  # to check that the guard saw every one of them
  tp="$(sed -n 's/.*"transcriptPath":"\([^"]*\)".*/\1/p' "$d/hook.in" 2> /dev/null | head -n 1)"
  rm -f "$STATE/agy_tools.d/transcript.jsonl"
  case "$tp" in "$HOME"/.gemini/*) [ -f "$tp" ] && head -c 200000 "$tp" > "$STATE/agy_tools.d/transcript.jsonl" ;; esac
  rm -rf "$d"
  if [ -z "$why" ]; then t="ok $v tools=$names took=$(( $(now) - t0 ))s"; else t="no $why ($v)"; fi
  case "$why" in "") kv_set "$f" version "$v"; kv_set "$f" at "$(now)"; kv_set "$f" line "$t" ;; *) rm -f "$f" ;; esac
  log_ev AGY-TOOLS "version=$(clean "$v") tools=${names:--}${why:+ why=$(clean "${why%% *}")}"
  echo "$t"
}

# ---- the adapter (M3, 3.0.91, architecture §6): agy as a project's executor, with Flarmony's guard
# The probe (3.0.89, agy 1.5.25 on the owner's Mac) showed what the adapter rests on: agy runs the PreToolUse hook of
# the .agents/hooks.json in the folder it starts in, in a headless run too, and that hook's deny stops the call even
# with every permission granted. A run therefore starts in a folder of Flarmony's own ($STATE/guard/agy/<project>: a
# folder the guard keeps every run from writing) whose hooks.json runs the guard before each call; the project is
# added with --add-dir and is where agy works (the hook's cwd). Neither ~/.gemini nor the project's .agents/ is touched.
# Unlike Claude Code, agy lets a call through when its hook fails or takes too long; so the hook is a small script that
# turns any failure of Flarmony's guard into a deny, a run starts only on an agy whose probe passed (per version), and
# after a run that changed the project while the guard saw no call, no further run starts until the probe passes again
# (GUARD-MISSING). The executor only, in this version.
agy_guard_line() {  # the kept probe answer for the agy here: "ok …" or "no …"; fails when there is none for its version
  local ab v
  ab="$(agy_bin 2> /dev/null)" || return 1
  v="$(agy_version "$ab")"; [ -n "$v" ] || return 1
  [ "$(kv_get "$STATE/agy_probe" version 2> /dev/null)" = "$v" ] || return 1
  kv_get "$STATE/agy_probe" line 2> /dev/null
}
agy_guard_ok() { case "$(agy_guard_line)" in "ok "*) return 0 ;; *) return 1 ;; esac; }
agy_state() {  # ready (found, its guard proven) | unproven (found, no passed probe for its version) | none. In a mounted
  # view and with MOTOR_CACHED=1 (the snapshot an app reads every few seconds) from what was kept: no agy is started
  if [ -n "${FLARMONY_MOUNT_ROOT:-}" ] || [ "${MOTOR_CACHED:-}" = 1 ]; then
    [ -f "$STATE/agy_bin" ] || [ -x "${FLARMONY_AGY:-/nonexistent}" ] || { echo none; return 0; }
    # gone, or put in anew since its probe (3.0.146: after an update it was shown as proven while its runs were refused)
    if [ -z "${FLARMONY_MOUNT_ROOT:-}" ]; then
      local b; b="${FLARMONY_AGY:-$(head -n 1 "$STATE/agy_bin" 2> /dev/null)}"
      [ -x "$b" ] || { echo none; return 0; }
      [ "$(mtime "$b")" -le "$(kv_get "$STATE/agy_probe" at 2> /dev/null || echo 0)" ] 2> /dev/null || { echo unproven; return 0; }
    fi
    case "$(kv_get "$STATE/agy_probe" line 2> /dev/null)" in "ok "*) echo ready ;; *) echo unproven ;; esac
    return 0
  fi
  agy_bin > /dev/null 2>&1 || { echo none; return 0; }
  if agy_guard_ok; then echo ready; else echo unproven; fi
}
agy_auth_set() { mkdir -p "$STATE"; kv_set "$STATE/agy_auth" state "$1"; kv_set "$STATE/agy_auth" checked "$(now)"; }
agy_auth() {  # as codex_auth: "in -", out, missing or unknown (agy says it only when a run or the probe meets it)
  [ "$(agy_state)" = none ] && { echo missing; return 0; }
  case "$(kv_get "$STATE/agy_auth" state 2> /dev/null)" in in) echo "in -" ;; out) echo out ;; *) echo unknown ;; esac
}

agy_ws() {  # agy_ws <project>: the folder its runs start in, with the guard's hooks; prints it
  local p="$1" w
  w="$STATE/guard/agy/$p"
  # its path goes into a hook command: plain characters only (no quoting that agy might read otherwise)
  case "$w$SELF" in *[!A-Za-z0-9._/+-]*) return 1 ;; esac
  mkdir -p "$w/.agents" || return 1
  # the hooks: before each call the guard, after it a question written is recorded (as for Claude Code, 3.0.56).
  # Whatever goes wrong in the guard is a deny: agy itself would let the call through.
  # shellcheck disable=SC2016  # the hook script expands its own variables
  printf '#!/bin/sh\n# Flarmony guard for agy (lib/79-agy.sh): any failure stops the call\no="$(/bin/bash %s _agy-guard %s)"; r=$?\nif [ "$r" = 0 ]; then printf "%%s" "$o"; else printf "{\\"decision\\": \\"deny\\", \\"reason\\": \\"Flarmony guard failed (exit %%s): the call is stopped\\"}\\n" "$r"; fi\nexit 0\n' \
    "$SELF" "$p" > "$w/guard.sh.tmp" && mv "$w/guard.sh.tmp" "$w/guard.sh" || return 1
  printf '#!/bin/sh\nexec /bin/bash %s _agy-after %s > /dev/null 2>&1\n' "$SELF" "$p" > "$w/after.sh.tmp" && mv "$w/after.sh.tmp" "$w/after.sh" || return 1
  printf '{\n  "flarmony-guard": {\n    "PreToolUse": [\n      { "matcher": "", "hooks": [ { "type": "command", "command": "/bin/sh %s/guard.sh", "timeout": 60 } ] }\n    ],\n    "PostToolUse": [\n      { "matcher": "", "hooks": [ { "type": "command", "command": "/bin/sh %s/after.sh", "timeout": 60 } ] }\n    ]\n  }\n}\n' \
    "$w" "$w" > "$w/.agents/hooks.json.tmp" && mv "$w/.agents/hooks.json.tmp" "$w/.agents/hooks.json" || return 1
  printf '%s' "$w"
}

agy_tree() {  # agy_tree <project>: a fingerprint of its folder as git sees it (HEAD, what changed and how, each file
  # not in git), or - outside git. Its reports folder is left out: Flarmony and the reviewer write there meanwhile.
  local d h x
  d="$(proj_path "$1")"
  h="$(git -C "$d" rev-parse HEAD 2> /dev/null)" || { echo -; return 0; }
  x="$(task_tree "$d" "$(reports_dir "$1")")"; [ -n "$x" ] || { echo -; return 0; }   # as a limit's own check (3.0.146: a file with a Turkish name was not read)
  printf '%s %s\n' "$h" "$x" | cksum | tr -d ' \t'
}

launch_agy() {  # launch_agy <project>: `agy -p` on the project's next prompt, in the background, the guard in its hook
  local p="$1" dir runs ts log ab l why w path shell
  dir="$CONF_DIR/rollout/$p"; runs="$(runs_dir "$p")"; path="$(proj_path "$p")"
  if ! ab="$(agy_bin)"; then
    log_ev RUN-FAILED "project=$p reason=agy-not-found agent=agy"; echo "agy not found"; return 1
  fi
  # only an agy whose workspace hook was seen to run and to stop a call (per version; probed now when not yet)
  l="$(agy_guard_line)" || l="$(cmd_agy_probe 2> /dev/null | tail -n 1)"
  case "$l" in
    "ok "*) ;;
    *) why="$(printf '%s' "${l#no }" | sed 's/[ (].*//')"
       log_ev RUN-FAILED "project=$p reason=agy-guard-$(clean "${why:-unproven}") agent=agy"
       echo "not started: agy's guard is not proven here ($l): flarmony _agy-probe --again"; return 1 ;;
  esac
  # Claude Code's OS sandbox (project set <p> sandbox on) has no agy counterpart here: no run rather than one without it
  if sandbox_on "$p"; then
    log_ev RUN-FAILED "project=$p reason=sandbox-unsupported agent=agy"
    echo "not started: $p runs in the sandbox (project set $p sandbox on), which agy runs do not have"; return 1
  fi
  # no weekly limit left: it waits for the reset (USAGE-LIMIT motor=agy; the dispatch skips it meanwhile)
  if agy_quota_hold "$p"; then
    echo "not started: agy's weekly limit is used up (until $(fmt_day "$(kv_get "$(motor_hold_file agy)" until)"))"; return 1
  fi
  if ! w="$(agy_ws "$p")"; then
    log_ev RUN-FAILED "project=$p reason=guard-setup agent=agy"; echo "not started: the guard's hooks could not be written"; return 1
  fi
  mkdir -p "$runs"
  ts="$(date -u +%Y%m%dT%H%M%SZ)"; log="$runs/$ts.log"
  run_prompt "$p" "$runs/$ts.prompt" || return 1
  : > "$runs/$ts.guard"
  { printf 'pid=starting\nts=%s\nstarted=%s\nlog=%s\nsid=\nagent=agy\ntree=%s\n' "$ts" "$(now)" "$log" "$(agy_tree "$p")" > "$runs/current" && : > "$log"; } 2> /dev/null || { run_unwritten "$p" "$runs/current"; return 1; }
  if halted; then rm -f "$runs/current"; echo "not started: everything is stopped"; return 1; fi   # halt came meanwhile (3.0.140)
  shell="$(plat_run_shell)"
  # through the user's login shell, as Claude Code's runs (its commands find what a terminal finds); every permission
  # granted, the guard decides; no slash commands from the prompt's text
  # shellcheck disable=SC2016,SC2094  # the inner scripts expand their own variables; the log path is only written
  FL_P="$p" FL_PATH="$path" FL_WS="$w" FL_BIN="$ab" FL_PROMPT_FILE="$runs/$ts.prompt" FL_RUNS="$runs" FL_TS="$ts" \
  FL_SELF="$SELF" FL_SHELL="$shell" FL_ZSH="$(plat_zsh)" FL_LOG="$log" FL_TREE="$(kv_get "$runs/current" tree)" \
  FLARMONY_AGY_RUN="$runs/$ts" nohup /bin/bash -c '
    [ -d "$FL_PATH" ] && cd "$FL_WS" || { "$FL_SELF" _run-ended "$FL_P" "$FL_TS" 66; exit 66; }
    if [ "$FL_SHELL" = zsh ]; then
      "$FL_ZSH" -lic '\''cd "$FL_WS" && exec "$FL_BIN" -p "$(cat "$FL_PROMPT_FILE")" --dangerously-skip-permissions --disable-slash-commands --add-dir "$FL_PATH" < /dev/null'\'' &
    else
      "$FL_BIN" -p "$(cat "$FL_PROMPT_FILE")" --dangerously-skip-permissions --disable-slash-commands --add-dir "$FL_PATH" < /dev/null &
    fi
    cpid=$!
    printf "pid=%s\nwpid=%s\nts=%s\nstarted=%s\nlog=%s\nsid=\nagent=agy\ntree=%s\npst=%s\n" "$cpid" "$$" "$FL_TS" "$(date -u +%s)" "$FL_LOG" "$FL_TREE" "$(ps -o lstart= -p "$cpid" 2> /dev/null | tr -s " " | sed "s/^ //; s/ \$//")" > "$FL_RUNS/current" || kill "$cpid"
    "$FL_SELF" _awake "$cpid" > /dev/null 2>&1 &
    wait "$cpid"; rc=$?
    "$FL_SELF" _run-ended "$FL_P" "$FL_TS" "$rc"
  ' > "$log" 2>&1 < /dev/null &
  log_ev RUN-START "project=$p run=$ts agent=agy guard=on"
  echo "LAUNCHED $p run=$ts log=$log agent=agy"
}

agy_run_check() {  # agy_run_check <project> <run ts> <tree at its start>: after an agy run; GUARD-MISSING when the
  # project changed while the guard saw no call (a hook agy did not run): no agy run starts until the probe passes again
  local p="$1" ts="$2" t0="$3" runs n t1
  runs="$(runs_dir "$p")"
  n="$(grep -c . "$runs/$ts.guard" 2> /dev/null)"; is_num "$n" || n=0
  [ "$n" = 0 ] || return 0
  [ -n "$t0" ] && [ "$t0" != - ] || return 0
  t1="$(agy_tree "$p")"
  [ "$t1" != "$t0" ] || return 0
  log_ev GUARD-MISSING "project=$p run=$ts motor=agy"
  mkdir -p "$STATE"
  kv_set "$STATE/agy_probe" line "no guard-missing (run $ts of $p changed the project, and the guard saw no call)"
}

agy_keys() {  # agy_keys <json file>: the names of the call's arguments, one a line
  if command -v jq > /dev/null 2>&1; then jq -r '(.toolCall.args // {}) | if type == "object" then keys[] else empty end' "$1" 2> /dev/null; return 0; fi
  python3 -c 'import json,sys
a=(json.load(open(sys.argv[1])).get("toolCall") or {}).get("args") or {}
print("\n".join(k for k in a) if isinstance(a, dict) else "")' "$1" 2> /dev/null
}
agy_vals() {  # agy_vals <json file> <argument>: its text, or the texts of its list, one a line
  if command -v jq > /dev/null 2>&1; then jq -r --arg k "$2" '.toolCall.args[$k] | if type == "string" then . elif type == "array" then .[] | strings else empty end' "$1" 2> /dev/null; return 0; fi
  python3 -c 'import json,sys
v=((json.load(open(sys.argv[1])).get("toolCall") or {}).get("args") or {}).get(sys.argv[2])
print(v if isinstance(v, str) else "\n".join(x for x in v if isinstance(x, str)) if isinstance(v, list) else "")' "$1" "$2" 2> /dev/null
}
agy_parser() { command -v jq > /dev/null 2>&1 || command -v python3 > /dev/null 2>&1; }

agy_lc() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
agy_kind() {  # agy_kind <tool name>: how the guard reads its paths: Write (it changes them), Grep (it searches a
  # folder), Read; never the name alone decides a deny (a write tool without a path argument is denied below)
  case "$(agy_lc "$1")" in
    *write*|*edit*|*replace*|*create*|*delete*|*remove*|*move*|*rename*|*patch*|*insert*|*append*|*mkdir*|*save*|*update*|*modify*|*copy*) echo Write ;;
    *search*|*grep*|*find*|*glob*|*list*|*_dir*|*dir_*) echo Grep ;;
    *) echo Read ;;
  esac
}
agy_pathkey() {  # agy_pathkey <argument name>: it names a file or a folder. Not "Target": agy 1.5.25's edit_file calls
  # the text it replaces so (Path, Target, Replacement; 3.0.92, self-test 20261206T002502Z), and text is no path
  case "$(agy_lc "$1")" in
    *path|*paths|*file|*files|*dir|*dirs|*directory|*directories|*folder|*folders|cwd|*uri) return 0 ;;
    *) return 1 ;;
  esac
}
agy_ask_target() {  # agy_ask_target <project> <path> <cwd>: the path is the project's questions file (any letters)
  local a
  a="$(inside_real "$(norm_path "$2" "$3")" "$(proj_path "$1")")"
  [ "$(fold_case "${a##*/}")" = "$(fold_case "$ASK_FILE")" ] && under "$a" "$(proj_path "$1")"
}

agy_guard_decide() {  # agy_guard_decide <project> <json file>: why the call is stopped, else nothing; fails when the
  # call cannot be read (no tool name)
  local p="$1" j="$2" n cwd c v k kind why seen="" ask=""
  n="$(guard_field "$j" .toolCall.name)"; [ -n "$n" ] || return 1
  cwd="$(guard_field "$j" .cwd)"; [ -n "$cwd" ] || cwd="$(proj_path "$p")"
  case "$(agy_lc "$n")" in
    *subagent*) echo "$n starts another agent, whose calls Flarmony's guard does not see: do the work yourself"; return 0 ;;
  esac
  # a command: as Claude Code's Bash (its folder, when it names one, as a folder it reads)
  c="$(guard_field "$j" .toolCall.args.CommandLine)"
  if [ -n "$c" ]; then
    v="$(guard_field "$j" .toolCall.args.Cwd)"
    if [ -n "$v" ]; then
      why="$(guard_decide "$p" Read "$v" "$cwd")"; [ -z "$why" ] || { echo "$why"; return 0; }
      cwd="$(norm_path "$v" "$cwd")"
    fi
    guard_decide "$p" Bash "$c" "$cwd"; return 0
  fi
  kind="$(agy_kind "$n")"
  for k in $(agy_keys "$j"); do
    case "$k" in *[!A-Za-z0-9_]*) continue ;; esac
    agy_pathkey "$k" || continue
    while IFS= read -r v; do
      [ -n "$v" ] || continue
      v="${v#file://}"; seen=1
      why="$(guard_decide "$p" "$kind" "$v" "$cwd")"; [ -z "$why" ] || { echo "$why"; return 0; }
      [ "$kind" = Write ] && agy_ask_target "$p" "$v" "$cwd" && ask=1
    done <<EOF_AGY_VALS
$(agy_vals "$j" "$k")
EOF_AGY_VALS
  done
  # a tool that changes files but names none Flarmony can read: it cannot be checked. By its name a file tool only
  # (3.0.96: the agy drill's D5 had agy's own update_steps, its plan of the task, refused as a write)
  if [ "$kind" = Write ] && [ -z "$seen" ]; then
    case "$(agy_lc "$n")" in
      *file*|*write*|*edit*|*patch*|*replace*) echo "$n changes files, but its call names none the guard can read"; return 0 ;;
    esac
  fi
  # a question written into ASK_<OWNER>.md: as it was before, so the call after it can see what it wrote (_agy-after)
  if [ -n "$ask" ] && [ -n "${FLARMONY_AGY_RUN:-}" ]; then
    # an empty copy means there was none (3.0.146: a copy that failed looked the same, and the file was removed)
    if [ -f "$(reports_dir "$p")/$ASK_FILE" ]; then cp "$(reports_dir "$p")/$ASK_FILE" "$FLARMONY_AGY_RUN.ask" 2> /dev/null || { rm -f "$FLARMONY_AGY_RUN.ask"; echo "$ASK_FILE could not be copied first"; return 0; }
    else : > "$FLARMONY_AGY_RUN.ask"; fi
  fi
  return 0
}
agy_deny() { printf '{"decision": "deny", "reason": %s}\n' "$(jstr "$(printf '%s' "$1" | tr '\n\r\t' '   ')")"; }

cmd_agy_guard() {  # _agy-guard <project>: agy's PreToolUse hook (stdin: its JSON). A deny on stdout stops the call;
  # nothing lets it through. The hook script (agy_ws) turns any failure here into a deny.
  local p="${1:-}" j why rc n task
  proj_get "$p" 1 > /dev/null 2>&1 || { cat > /dev/null; exit 0; }   # not a project (any more): nothing to guard
  [ -z "${FLARMONY_AGY_RUN:-}" ] || printf '%s\n' "$(now)" >> "$FLARMONY_AGY_RUN.guard"   # it saw a call (agy_run_check)
  if ! agy_parser; then
    cat > /dev/null; log_ev GUARD-NOPARSER "project=$p motor=agy"
    agy_deny "Flarmony guard: no jq or python3 here to read the call, so it is stopped"; exit 0
  fi
  j="$(mktemp "${TMPDIR:-/tmp}/flarmony-agyguard.XXXXXX")" || exit 1
  cat > "$j"
  why="$(agy_guard_decide "$p" "$j")"; rc=$?
  n="$(guard_field "$j" .toolCall.name)"
  rm -f "$j"
  [ "$rc" = 0 ] || why="the guard could not read this call"
  [ -n "$why" ] || exit 0
  task="$(kv_get "$EXECS/$p" task 2>/dev/null)"
  log_ev GUARD-BLOCK "project=$p task=${task:--} tool=$(clean "${n:-?}") motor=agy why=$(clean "$(printf '%s' "$why" | cut -c1-160)")"
  agy_deny "Flarmony guard: blocked. $why. Do not try another way to do it; leave it undone and write it under \"Ask $OWNER_NAME\" in your report."
  exit 0
}

cmd_agy_after() {  # _agy-after <project>: agy's PostToolUse hook. A call that wrote an answer into ASK_<OWNER>.md is
  # undone (only the owner answers; agy's edit tools cannot be read ahead as Claude Code's can), then its questions are
  # recorded (as _asks-written). It never fails the run.
  local p="${1:-}" b f w task
  cat > /dev/null 2>&1
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || exit 0
  proj_get "$p" 1 > /dev/null 2>&1 || exit 0
  b="${FLARMONY_AGY_RUN:+$FLARMONY_AGY_RUN.ask}"
  if [ -n "$b" ] && [ -f "$b" ]; then
    f="$(reports_dir "$p")/$ASK_FILE"
    w="$(ask_written "$b" "$f" 2> /dev/null)"
    if [ -z "$w" ] && [ -s "$b" ]; then w="$(ask_erased "$b" "$f" 2> /dev/null)"; fi   # nor takes one away (3.0.146)
    if [ -n "$w" ]; then
      if [ -s "$b" ]; then put_whole "$f" < "$b" || { log_ev STATE-WRITE-FAILED "file=$(clean "$f") key=ask project=$p pending=0 reason=restore"; exit 0; }; else rm -f "$f"; fi   # whole, and the copy stays when it fails (3.0.146)
      task="$(kv_get "$EXECS/$p" task 2>/dev/null)"
      log_ev GUARD-BLOCK "project=$p task=${task:--} tool=after motor=agy why=$(clean "the call wrote $w into $ASK_FILE, undone: only $OWNER_NAME answers these questions")"
    fi
    rm -f "$b"
  fi
  cmd_asks_written "$p" < /dev/null
}

# ---- agy's weekly limit (3.0.96). `agy usage` says what is left of the account's weekly limit and when it resets
# (agy 1.5.25: "Gemini Models<TAB>Weekly Limit Remaining<TAB>97%<TAB>2026-12-12T23:02:16Z"; no model call). With
# nothing left, agy's runs wait until the reset (usage_hold.agy, as Claude's and Codex's own holds, 3.0.86): asked
# before each agy run and after one that failed. A reading that cannot be had holds nothing.
agy_quota() {  # agy_quota: "<percent left> <reset epoch or ->" of agy's weekly limit; fails when it cannot be read
  local ab o l p e
  ab="$(agy_bin 2> /dev/null)" || return 1
  o="$( ( "$ab" usage < /dev/null 2> /dev/null & c=$!; ( sleep 30; kill "$c" 2> /dev/null ) > /dev/null 2>&1 & k=$!; wait "$c"; r=$?; kill "$k" 2> /dev/null; exit "$r" ) )" || return 1
  l="$(printf '%s\n' "$o" | grep -i 'weekly limit remaining' | head -n 1)"; [ -n "$l" ] || return 1
  p="$(printf '%s' "$l" | grep -o '[0-9][0-9]*%' | head -n 1 | tr -d '%')"; is_num "$p" || return 1
  e="$(plat_epoch_of "$(printf '%s' "$l" | grep -o '[0-9]\{4\}-[0-9][0-9]-[0-9][0-9]T[0-9:.]*Z' | head -n 1)" 2> /dev/null)"
  echo "$p ${e:--}"
}
agy_quota_hold() {  # agy_quota_hold <project>: 0 when agy's weekly limit is used up (and its hold is set), else 1
  local q p e
  q="$(agy_quota)" || return 1
  p="${q%% *}"; e="${q#* }"
  [ "$p" -le 0 ] || return 1
  if ! is_num "$e" || [ "$e" -le "$(now)" ] || [ "$e" -gt $(( $(now) + 8 * 86400 )) ]; then e=$(( $(now) + USAGE_HOLD_MIN * 60 )); fi
  hold_put "$(motor_hold_file agy)" "$e" "$(now)" "$1" "agy: no weekly limit left" || return 1
  log_ev USAGE-LIMIT "project=$1 until=$e motor=agy"
  return 0
}
