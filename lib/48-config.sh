# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). config.

# ---- settings: policy.conf holds only known KEY=value lines of the right kind (2.5.1)
# Since 2.5.1 policy.conf is read as data (policy_load): only these keys are set, nothing in it ever runs; a misspelt
# key would be silently ignored, so config check reports it.
# config_errors lists what is wrong in it and in projects.conf (one ERROR line each); doctor, health (hourly, so the
# app shows it) and `flarmony config check` use it.
config_known() {  # NAME=default for every setting bin/flarmony defines
  # (awk, not sed: BSD sed reads "t; …" as a label, so a branch there breaks on the Mac)
  awk '/^# Policy defaults/ { on = 1 } on && /^[A-Z][A-Z0-9_]*=/ { k = $0; sub(/=.*/, "", k); v = substr($0, length(k) + 2)
      if (v ~ /^"/) { v = substr(v, 2); sub(/".*/, "", v); v = "\"" v "\"" } else sub(/[ \t].*/, "", v)
      print k "=" v } /^# ---- end of the policy defaults/ { exit }' "$ROOT/bin/flarmony"
}

config_errors() {  # config_errors [policy.conf] [projects.conf]
  local pf="${1:-$CONF_DIR/policy.conf}" jf="${2:-$PROJECTS}"
  # there and not a file that can be read: said, not passed over (3.0.146)
  if [ -e "$pf" ] && { [ -d "$pf" ] || [ ! -r "$pf" ]; }; then echo "ERROR policy.conf is there but cannot be read ($pf): no new task starts until it can"; fi
  if [ -e "$jf" ] && { [ -d "$jf" ] || [ ! -r "$jf" ]; }; then echo "ERROR projects.conf is there but cannot be read ($jf)"; fi
  if [ -f "$pf" ] && [ -r "$pf" ]; then
    CK="$(config_known)" awk "$UCUT_AWK"'
      BEGIN { n = split(ENVIRON["CK"], K, "\n")
        for (i = 1; i <= n; i++) { k = K[i]; sub(/=.*/, "", k); d = substr(K[i], length(k) + 2); gsub(/"/, "", d)
          kind[k] = (d ~ /^[0-9]+$/) ? "number" : ((d == "on" || d == "off") ? "onoff" : "text") } }
      { line = $0; sub(/[ \t]+#.*$/, "", line); sub(/^[ \t]+/, "", line); sub(/[ \t\r]+$/, "", line) }
      line == "" || line ~ /^#/ { next }
      line !~ /^[A-Z][A-Z0-9_]*=/ { printf "ERROR policy.conf:%d is not a KEY=value line: %s\n", FNR, ucut(line, 60); next }
      { k = line; sub(/=.*/, "", k); v = substr(line, length(k) + 2); gsub(/^"|"$/, "", v) }
      # gone in 3.0.99 (each project chooses its motors): read nowhere, no error (doctor says so)
      k == "CODEX_EXECUTOR" || k == "CODEX_REVIEWER" { next }
      !(k in kind) { printf "ERROR policy.conf:%d unknown setting %s (a typo is ignored silently by bash)\n", FNR, k; next }
      kind[k] == "number" && v !~ /^[0-9]+$/ { printf "ERROR policy.conf:%d %s must be a whole number, not \"%s\"\n", FNR, k, v; next }
      kind[k] == "onoff" && v != "on" && v != "off" { printf "ERROR policy.conf:%d %s must be on or off, not \"%s\"\n", FNR, k, v; next }
      v ~ /[$`;&|<>()\\]/ { printf "ERROR policy.conf:%d %s has shell characters in its value\n", FNR, k }
      # the owner (3.0.68): a name the prompts, the questions file and JSON carry as it is
      k == "ASK_FILE" && v != "" && v !~ /^[A-Za-z0-9._-]+\.md$/ { printf "ERROR policy.conf:%d ASK_FILE must be a file name like ASK_OWNER.md (letters, digits, . _ -)\n", FNR }
      (k == "OWNER_NAME" || k == "ASK_LANG") && (v == "" || v ~ /["\/%]/) { printf "ERROR policy.conf:%d %s must be a name, without \" / or %%\n", FNR, k }
      # 3.0.71: these may be empty (the language of the owner, the zone of this machine); a value must be of their kind
      k == "DECISIONS_FILE" && v != "" && v !~ /^[A-Za-z0-9._-]+\.md$/ { printf "ERROR policy.conf:%d DECISIONS_FILE must be a file name like DECISIONS.md (letters, digits, . _ -)\n", FNR }
      k == "TZ_OFFSET_SEC" && v != "" && v !~ /^-?[0-9]+$/ { printf "ERROR policy.conf:%d TZ_OFFSET_SEC must be seconds east of UTC, like 10800 or -18000\n", FNR }
      k == "TZ_LABEL" && v != "" && v !~ /^[A-Za-z0-9_+-]+$/ { printf "ERROR policy.conf:%d TZ_LABEL must be one word, like Istanbul or New_York\n", FNR }
      k == "EXECUTOR_DEFAULT" && v != "claude" && v != "codex" && v != "agy" { printf "ERROR policy.conf:%d EXECUTOR_DEFAULT must be claude, codex or agy\n", FNR }
      k == "REVIEWER_DEFAULT" && v != "claude" && v != "codex" { printf "ERROR policy.conf:%d REVIEWER_DEFAULT must be claude or codex\n", FNR }
      k == "MAC_APP" && v != "swift" && v != "flutter" { printf "ERROR policy.conf:%d MAC_APP must be swift or flutter\n", FNR }
      (k == "CODEX_READ_FREE_5H" || k == "CODEX_READ_FREE_WEEK" || k == "CODEX_AUDIT_FREE") && v + 0 > 100 { printf "ERROR policy.conf:%d %s must be 0 to 100 (percent)\n", FNR, k }
      k == "AUDIT_PCT" && (v + 0 < 1 || v + 0 > 100) { printf "ERROR policy.conf:%d AUDIT_PCT must be 1 to 100 (percent)\n", FNR }
    ' "$pf"
  fi
  if [ -f "$jf" ] && [ -r "$jf" ]; then
    awk -F'|' '
      { line = $0; sub(/^[ \t]+/, "", line) }
      line == "" || line ~ /^#/ { next }
      NF != 8 { printf "ERROR projects.conf:%d has %d fields, needs 8 (name | prio | path | reports | emulator | simulator | ports | note)\n", FNR, NF; next }
      { for (i = 1; i <= NF; i++) { gsub(/^[ \t]+|[ \t]+$/, "", $i) } }
      $1 !~ /^[a-z0-9_-]+$/ { printf "ERROR projects.conf:%d name \"%s\": use a-z 0-9 _ -\n", FNR, $1 }
      $2 !~ /^[0-9]+$/ { printf "ERROR projects.conf:%d %s: prio \"%s\" is not a number\n", FNR, $1, $2 }
      $7 != "-" && $7 != "" && $7 !~ /^[0-9]+(-[0-9]+)?(,[0-9]+(-[0-9]+)?)*$/ { printf "ERROR projects.conf:%d %s: ports \"%s\" (use 8080 or 55300-55399, comma-separated)\n", FNR, $1, $7 }
    ' "$jf"
  fi
}

cmd_config() {  # config check: every problem in policy.conf and projects.conf, exit 1 if any
  local e
  case "${1:-check}" in
    check)
      e="$(config_errors)"
      if [ -n "$e" ]; then printf '%s\n' "$e"; return 1; fi
      echo "OK    policy.conf and projects.conf" ;;
    known) config_known ;;
    *) die "config: check | known" ;;
  esac
}
