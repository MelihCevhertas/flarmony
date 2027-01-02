# shellcheck shell=bash
# Part of flarmony (sourced by bin/flarmony; see its header). quota.

# ---------------------------------------------------------------------------------------------------- Claude's limits

# Claude's plan has a 5-hour and a weekly limit (claude.ai's usage page and Claude Code's /usage show them). Flarmony
# reads the same numbers from QUOTA_URL with Claude Code's own login: the token comes from the Keychain item Claude Code
# keeps, goes to curl on stdin and is never written anywhere. At most every QUOTA_SEC, from dispatch and from the app.
# The endpoint is not documented: when it changes, quota says so and nothing else is affected.
# Anthropic does not say which project used what; quota estimates it. Every closed 5-hour window gives an upper bound
# for "percent of the limit per µ$ of Claude Code use on this Mac": its last percentage over the Mac's use until then
# (claude.ai chats and the cloud reviewers only add to the percentage). The smallest bound is the estimate. A project's
# share of an open window is that times its use in it; what the projects do not explain is "other". The weekly limit
# is estimated the same way, scaled by how much the weekly percentage grew per 5-hour percentage in the same windows.

quota_now() { printf '%s/quota.now' "$STATE"; }
quota_log() { printf '%s/quota.log' "$STATE"; }
quota_calib() { printf '%s/quota.calib' "$STATE"; }

quota_login() {  # tok=… exp=… plan=… of Claude Code's login (Keychain, else <claude dir>/.credentials.json)
  # exit 1: no login, 2: the owner denied the Keychain prompt, 3: the Keychain is locked
  local c="" rc=0
  c="$(plat_secret_timed "$QUOTA_KEYCHAIN")" || { rc=$?; c=""; }
  if [ -z "$c" ] && [ -f "$(claude_dir)/.credentials.json" ]; then c="$(cat "$(claude_dir)/.credentials.json" 2>/dev/null)"; fi
  if [ -z "$c" ]; then
    case "$rc" in 2|3|4) return "$rc" ;; *) return 1 ;; esac
  fi
  printf '%s' "$c" | awk '
    function val(re,   t) { if (!match(s, re)) return ""; t = substr(s, RSTART, RLENGTH); sub(/^"[A-Za-z]+"[ ]*:[ ]*"?/, "", t); sub(/"$/, "", t); return t }
    { s = s $0 }
    END {
      i = index(s, "\"claudeAiOauth\""); if (!i) exit 1
      s = substr(s, i); t = val("\"accessToken\"[ ]*:[ ]*\"[^\"]*\""); if (t == "") exit 1
      print "tok=" t; print "exp=" val("\"expiresAt\"[ ]*:[ ]*[0-9]+"); print "plan=" val("\"subscriptionType\"[ ]*:[ ]*\"[^\"]*\"")
    }'
}

quota_parse() {  # the usage endpoint's JSON on stdin → W|<window>|<used %>|<reset epoch, 0 if none>
  awk '
    function dfc(y, m, d,   era, yoe, doy) {
      y -= (m <= 2); era = int(y / 400); yoe = y - era * 400
      doy = int((153 * (m + (m > 2 ? -3 : 9)) + 2) / 5) + d - 1
      return era * 146097 + yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy - 719468 }
    function epoch(t,   e, z, sg) {  # ISO 8601 with Z or an offset, fractions allowed
      if (t !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]/) return 0
      e = dfc(substr(t, 1, 4) + 0, substr(t, 6, 2) + 0, substr(t, 9, 2) + 0) * 86400 + substr(t, 12, 2) * 3600 + substr(t, 15, 2) * 60 + substr(t, 18, 2)
      z = substr(t, 20); sub(/^\.[0-9]+/, "", z); gsub(/:/, "", z)
      if (z ~ /^[+-][0-9][0-9][0-9][0-9]$/) { sg = (substr(z, 1, 1) == "-") ? -1 : 1; e -= sg * (substr(z, 2, 2) * 3600 + substr(z, 4, 2) * 60) }
      return e }
    { s = s $0 }
    END {
      while (match(s, /"(five_hour|seven_day[a-z_]*)"[ ]*:[ ]*\{[^}]*\}/)) {
        o = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
        k = substr(o, 2); sub(/".*/, "", k)
        if (!match(o, /"utilization"[ ]*:[ ]*-?[0-9.]+/)) continue
        u = substr(o, RSTART, RLENGTH); sub(/^[^:]*:[ ]*/, "", u)
        r = 0
        if (match(o, /"resets_at"[ ]*:[ ]*"[^"]*"/)) { r = substr(o, RSTART, RLENGTH); sub(/^[^:]*:[ ]*"/, "", r); sub(/"$/, "", r); r = epoch(r) }
        printf "W|%s|%s|%d\n", k, u + 0, r
      }
    }'
}

quota_fetch() {  # one read of QUOTA_URL → quota.now (and a quota.log line); prints OK or the reason it failed
  local n login tok="" exp="" plan="" out code body w="" err="" crc nx qf okt oldplan olderr
  n="$(now)"; qf="$(quota_now)"
  login="$(quota_login)"
  case $? in
    0)
      tok="$(printf '%s\n' "$login" | sed -n 's/^tok=//p')"
      exp="$(printf '%s\n' "$login" | sed -n 's/^exp=//p')"
      plan="$(printf '%s\n' "$login" | sed -n 's/^plan=//p')"
      case "$tok" in ''|*[!A-Za-z0-9._-]*) err=no-login ;; esac
      [ -z "$err" ] && is_num "$exp" && [ "$exp" -lt $(( n * 1000 )) ] && err="login-expired" ;;
    2) err=keychain-denied ;;
    3) err=keychain-locked ;;
    4) err=keychain-waits ;;
    *) err=no-login ;;
  esac
  login=""
  if [ -z "$err" ]; then
    # the token goes through curl's config on stdin, never on a command line
    out="$(printf 'header = "Authorization: Bearer %s"\n' "$tok" | "${FLARMONY_CURL:-curl}" -sS -m 15 -K - "$QUOTA_URL" \
      -H "anthropic-beta: oauth-2025-04-20" -H "Accept: application/json" -H "User-Agent: flarmony/$VERSION" \
      -w '\n%{http_code}' 2>&1)"; crc=$?
    code="$(printf '%s\n' "$out" | tail -n 1)"; body="$(printf '%s\n' "$out" | sed '$d')"
    [ "$crc" = 0 ] || [ "$code" != 200 ] || code=000   # broken off half way: one window of two would be taken as the whole answer (3.0.146)
    case "$code" in
      200) w="$(printf '%s\n' "$body" | quota_parse)"; [ -n "$w" ] || err=format ;;
      ''|000) err=network ;;
      *) if is_num "$code"; then err="http-$code"; else err=network; fi ;;
    esac
  fi
  tok=""
  # 3.0.128: another token than at the last read (a new login, or Claude Code renewed its own): the hourly check looks
  # again now. Kept: when it runs out (not a secret), never the token
  if is_num "$exp" && [ "$exp" != "$(head -n 1 "$STATE/quota.ends" 2> /dev/null)" ]; then echo "$exp" > "$STATE/quota.ends"; health_due; fi
  okt="$(sed -n 's/^Q|\([0-9]*\)|.*/\1/p' "$qf" 2>/dev/null | head -n 1)"
  olderr="$(sed -n 's/^Q|[0-9]*|[0-9]*|\([^|]*\)|.*/\1/p' "$qf" 2>/dev/null | head -n 1)"
  oldplan="$(sed -n 's/^Q|[0-9]*|[0-9]*|[^|]*|\(.*\)$/\1/p' "$qf" 2>/dev/null | head -n 1)"
  [ -n "$plan" ] || plan="${oldplan:--}"
  if [ -z "$err" ]; then
    { printf 'Q|%s|%s|-|%s\n' "$n" "$n" "$(clean "$plan")"; printf '%s\n' "$w"; } > "$qf.tmp.$$" && mv "$qf.tmp.$$" "$qf"
    [ ! -f "$qf.tmp.$$" ] || { rm -f "$qf.tmp.$$"; echo "$(( n + QUOTA_SEC ))" > "$STATE/quota.next"; echo "FAILED state"; return 1; }   # not kept: not read (3.0.146)
    printf '%s\n' "$w" | awk -F'|' -v t="$n" '
      $2 == "five_hour" { u5 = $3; r5 = $4 } $2 == "seven_day" { u7 = $3; r7 = $4 }
      END { printf "%s|%s|%s|%s|%s\n", t, u5 + 0, r5 + 0, u7 + 0, r7 + 0 }' >> "$(quota_log)"
    if [ $(( $(wc -l < "$(quota_log)") )) -gt 4000 ]; then
      tail -n 3000 "$(quota_log)" > "$(quota_log).tmp.$$" && mv "$(quota_log).tmp.$$" "$(quota_log)"
    fi
    [ "$olderr" = - ] || [ -z "$olderr" ] || { log_ev QUOTA-OK ""; health_due; }
    nx=$(( n + QUOTA_SEC ))
    echo "OK"
  else
    { printf 'Q|%s|%s|%s|%s\n' "${okt:-0}" "$n" "$err" "$(clean "$plan")"; grep '^W|' "$qf" 2>/dev/null || :; } > "$qf.tmp.$$" && mv "$qf.tmp.$$" "$qf"
    [ "$olderr" = "$err" ] || log_ev QUOTA-FAILED "reason=$err"
    case "$err" in
      http-429) nx=$(( n + 900 )) ;;
      no-login|keychain-waits) nx=$(( n + 3600 )) ;;
      keychain-denied) nx=$(( n + 86400 )) ;;   # no new Keychain prompt every few minutes; quota --refresh asks again
      keychain-locked) nx=$(( n + 600 )) ;;
      http-401|http-403) nx=$(( n + 600 )) ;;
      *) nx=$(( n + QUOTA_SEC )) ;;
    esac
    echo "FAILED $err"
  fi
  echo "$nx" > "$STATE/quota.next"
}

quota_tend() {  # quota_tend [--force]: read Claude's limits when it is time; never from a mounted view
  local n nx t lk
  [ "$QUOTA" = on ] || return 0
  [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || return 0
  mkdir -p "$STATE" || return 0
  n="$(now)"
  if [ "${1:-}" = --force ]; then
    t="$(sed -n 's/^Q|[0-9]*|\([0-9]*\)|.*/\1/p' "$(quota_now)" 2>/dev/null | head -n 1)"
    is_num "$t" && [ $(( n - t )) -lt 30 ] && [ "$n" -ge "$t" ] && return 0
  else
    nx="$(head -n 1 "$STATE/quota.next" 2>/dev/null)"
    is_num "$nx" && [ "$n" -lt "$nx" ] && return 0
  fi
  lk="$STATE/quota.lock"
  if ! mkdir_excl "$lk" .claim; then   # one fetch at a time (mkdir_excl: uutils' mkdir, 3.0.103)
    [ "$(age "$lk")" -gt 60 ] || return 0
    rm -rf "$lk"; mkdir_excl "$lk" .claim || return 0
  fi
  quota_fetch > /dev/null
  rm -rf "$lk"
  return 0
}

quota_report() {  # Q|ok epoch|tried epoch|error or -|plan, W|window|%|reset, K|$ per 5 h|$ per week|windows,
  # P|window|project|$ in it|estimated % or -, O|window|% the projects do not explain or - (see cmd_quota)
  local n qf b c
  n="$(now)"; qf="$(quota_now)"
  [ -f "$qf" ] || { echo "Q|0|0|never|-"; return 0; }
  if [ -n "${FLARMONY_MOUNT_ROOT:-}" ]; then grep -E '^(Q|W)\|' "$qf"; grep -E '^E\|' "$STATE/quota.est" 2>/dev/null; return 0; fi
  b="$STATE/.quota-b.$$"; c="$STATE/.quota-c.$$"
  usage_buckets $(( n - 8 * 86400 )) > "$b"
  : >> "$(quota_log)"; : >> "$(quota_calib)"; : > "$c"
  : > "$STATE/quota.shares.tmp.$$"
  : > "$STATE/quota.est.tmp.$$"
  awk -F'|' -v n="$n" -v calmin="$QUOTA_CAL_MIN" -v newc="$c" -v fq="$qf" -v fl="$(quota_log)" -v fc="$(quota_calib)" -v shares="$STATE/quota.shares.tmp.$$" -v estf="$STATE/quota.est.tmp.$$" -v probe="${QUOTA_PROBE:-0}" '
    FILENAME == fq { if ($1 == "Q" || $1 == "W") print; if ($1 == "Q") OK = $2 + 0; if ($1 == "W") { U[$2] = $3; R[$2] = $4 }; next }
    FILENAME == fl { if ($1 + 0 > 0) { ns++; St[ns] = $1; S5[ns] = $2; SR5[ns] = $3; S7[ns] = $4; SR7[ns] = $5 }; next }
    FILENAME == fc { if ($1 + 0 > 0) { CR[$1] = 1; nc++; Cu[nc] = $2; Cc[nc] = $3; Cd5[nc] = $4; Cd7[nc] = $5 }; next }
    $1 == "H" { B[$2, $3] += $4; T[$3] += $4; P[$2] = 1 }
    function spent(p, from, to,   b, s) {  # µ$ of project p ("" = all) in [from, to]
      for (b = int(from / 600); b <= int(to / 600); b++) s += (p == "") ? T[b] : B[p, b]
      return s }
    END {
      # closed 5-hour windows of the last 7 days that are not calibrated yet
      for (i = 1; i <= ns; i++) {
        r = SR5[i] + 0
        if (r <= 0 || r > n || r <= n - 604800 || (r in CR) || St[i] < r - 18000 || St[i] >= r) continue
        if (!(r in A) || St[i] < St[A[r]]) A[r] = i
        if (!(r in Z) || St[i] > St[Z[r]]) Z[r] = i
      }
      for (r in A) {
        a = A[r]; z = Z[r]; cost = spent("", r - 18000, St[z])
        d7 = (SR7[a] > 0 && SR7[a] == SR7[z]) ? S7[z] - S7[a] : -1
        printf "%d|%s|%.0f|%s|%s\n", r, S5[z], cost, S5[z] - S5[a], d7 > newc
        nc++; Cu[nc] = S5[z]; Cc[nc] = cost; Cd5[nc] = S5[z] - S5[a]; Cd7[nc] = d7
      }
      k5 = 0; s5 = 0; s7 = 0; used = 0
      for (i = 1; i <= nc; i++) {
        if (Cu[i] + 0 >= calmin && Cc[i] + 0 >= 100000) { q = Cu[i] / Cc[i]; used++; if (k5 == 0 || q < k5) k5 = q }
        if (Cd5[i] + 0 >= 10 && Cd7[i] + 0 >= 0) { s5 += Cd5[i]; s7 += Cd7[i] }
      }
      k7 = (k5 > 0 && s5 > 0 && s7 > 0) ? k5 * s7 / s5 : 0
      # 3.0.10: k5 is the smallest %-per-$ of the calibrated windows, so k5 × spent is this Mac'"'"'s Flarmony use only; the
      # rest of a window (the owner'"'"'s own chats and sessions) is typically their median: o5 points (the estimate was 18 low)
      no = 0
      for (i = 1; i <= nc; i++) if (k5 > 0 && Cu[i] + 0 >= calmin && Cc[i] + 0 >= 100000) { x = Cu[i] - k5 * Cc[i]; if (x < 0) x = 0; OT[++no] = x }
      for (i = 1; i <= no; i++) for (j = i + 1; j <= no; j++) if (OT[j] < OT[i]) { x = OT[i]; OT[i] = OT[j]; OT[j] = x }
      o5 = no ? (no % 2 ? OT[(no + 1) / 2] : (OT[no / 2] + OT[no / 2 + 1]) / 2) : 0
      printf "K|%s|%s|%d\n", (k5 > 0 ? sprintf("%.2f", 1e-4 / k5) : "-"), (k7 > 0 ? sprintf("%.2f", 1e-4 / k7) : "-"), used
      split("five_hour seven_day", ws, " ")
      # the same P and O lines also go to quota.shares (the tick reads the weekly share of a project there)
      for (j = 1; j <= 2; j++) {
        w = ws[j]; if (!(w in R) || R[w] + 0 <= n) continue
        k = (w == "five_hour") ? k5 : k7; from = R[w] - (w == "five_hour" ? 18000 : 604800)
        tot = 0; m = 0
        for (p in P) { c = spent(p, from, n); if (c < 1) continue; m++; pp[m] = p; pc[m] = c; tot += k * c }
        f = (k > 0 && tot > U[w] && tot > 0) ? U[w] / tot : 1
        for (i = 1; i <= m; i++) {
          line = sprintf("P|%s|%s|%.2f|%s", w, pp[i], pc[i] / 1e6, (k > 0 ? sprintf("%.1f", k * pc[i] * f) : "-"))
          print line; print line > shares }
        line = sprintf("O|%s|%s", w, (k > 0 ? sprintf("%.1f", U[w] - tot * f) : "-")); print line; print line > shares
      }
      # 2.6.0: no reading for 30 minutes (the usage service failed or changed): an estimate from this Mac'"'"'s own
      # sessions and the calibration. Within a known window: its last % plus what was spent since; else the last 5 h
      # or 7 days. E|window|%|basis — the pilot and the app use it only while the reading is stale.
      if (OK == 0 || n - OK > 1800) {
        for (j = 1; j <= 2; j++) {
          w = ws[j]; k = (w == "five_hour") ? k5 : k7; if (k <= 0) continue
          if ((w in R) && R[w] + 0 > n && OK > 0) { e = U[w] + k * spent("", OK, n); basis = "since-reading" }
          else { e = k * spent("", n - (w == "five_hour" ? 18000 : 604800), n) + (w == "five_hour" ? o5 : 0); basis = "rolling" }
          if (e > 100) e = 100
          line = sprintf("E|%s|%.1f|%s|%d", w, e, basis, n); print line; print line > estf
        }
      }
      # 3.0.9 (quota --estimate): what the estimate would say for the current window from this Mac'"'"'s sessions alone,
      # next to the reading: X|window|estimate or -|reading or -. Proof the fallback works, without using it.
      if (probe == 1) {
        for (j = 1; j <= 2; j++) {
          w = ws[j]; k = (w == "five_hour") ? k5 : k7; win = (w == "five_hour") ? 18000 : 604800
          from = ((w in R) && R[w] + 0 > n) ? R[w] - win : n - win
          if (k <= 0) { printf "X|%s|-|%s\n", w, ((w in U) ? U[w] : "-"); continue }
          e = k * spent("", from, n) + (w == "five_hour" ? o5 : 0); if (e > 100) e = 100
          printf "X|%s|%.1f|%s\n", w, e, ((w in U) ? U[w] : "-")
        }
      }
    }' "$qf" "$(quota_log)" "$(quota_calib)" "$b"
  # quota --estimate only shows (3.0.146: it wrote the estimate the pilot goes by)
  if [ "${QUOTA_PROBE:-0}" = 1 ]; then rm -f "$STATE/quota.est.tmp.$$" "$STATE/quota.shares.tmp.$$" "$b" "$c"; return 0; fi
  replace_if_changed "$STATE/quota.est.tmp.$$" "$STATE/quota.est"
  if [ -s "$c" ]; then
    cat "$c" >> "$(quota_calib)"
    if [ $(( $(wc -l < "$(quota_calib)") )) -gt 300 ]; then
      tail -n 200 "$(quota_calib)" > "$(quota_calib).tmp.$$" && mv "$(quota_calib).tmp.$$" "$(quota_calib)"
    fi
  fi
  replace_if_changed "$STATE/quota.shares.tmp.$$" "$STATE/quota.shares"
  rm -f "$b" "$c"
  return 0
}

quota_health() {  # quota_health <now>: the hourly check's H|quota line (cmd_health): a fail when the limits were not read
  # for 2 hours in which this machine was awake (3.0.128; before, the hours it slept counted too)
  local n="$1" a e z=0
  a="$(sed -n 's/^Q|\([0-9]*\)|.*/\1/p' "$(quota_now)" 2>/dev/null | head -n 1)"
  e="$(sed -n 's/^Q|[0-9]*|[0-9]*|\([^|]*\)|.*/\1/p' "$(quota_now)" 2>/dev/null | head -n 1)"
  is_num "$a" || a=0
  [ "$a" -gt 0 ] && asleep_since_v z "$a" "$n"
  if [ $(( n - a - z )) -lt 7200 ]; then echo "H|quota|ok|$(( (n - a) / 60 )) min"
  elif [ "$e" = login-expired ] && quota_token_rests "$n"; then echo "H|quota|ok|token-rests"
  else echo "H|quota|fail|${e:-never}"; fi
}
quota_token_rests() {  # quota_token_rests <now>: the token that reads the limits (it lives about 8 hours, Claude Code renews
  # it when it runs) is old only because Claude Code has not run since: nothing for the owner to do, and nothing here
  # spends the limits meanwhile (3.0.128; the owner, 28 Dec: "the session is open", under an alert that said the login had
  # expired). 1 when a Claude Code session started after it was found old and 30 minutes awake did not renew it
  local s z
  s="$(awk '$3 == "QUOTA-FAILED" { f = ($4 == "reason=login-expired"); s = ""; next }
    f && s == "" && ($3 == "RUN-START" || $3 == "REVIEWER-LOCAL-START" || $3 == "SESSION-START") && !/ (agent|motor)=(codex|agy)( |$)/ { s = $2; sub(/^t=/, "", s) }
    END { print s }' "$LOG" 2> /dev/null)"
  is_num "$s" || return 0
  asleep_since_v z "$s" "$1"
  [ $(( $1 - s - z )) -lt 1800 ]
}

quota_err_text() {
  case "$1" in
    no-login) echo "Claude Code's login was not found (Keychain item \"$QUOTA_KEYCHAIN\"): log in with claude once" ;;
    login-expired) echo "the short-lived token that reads them is old; as long as you are logged in, Claude Code renews it the next time it runs" ;;
    keychain-denied) echo "the Keychain prompt was denied; run flarmony quota --refresh in Terminal and choose Always Allow" ;;
    keychain-waits) echo "the Mac's question for the Keychain was not answered in a minute; it is asked again in an hour (or now: flarmony quota --refresh, Always Allow)" ;;
    keychain-locked) echo "the Keychain is locked (the Mac is locked); the next read is in 10 minutes" ;;
    http-401|http-403) echo "the login was refused ($1); it renews the next time Claude Code runs" ;;
    http-429) echo "too many reads ($1); the next one in 15 minutes" ;;
    network) echo "no answer from api.anthropic.com" ;;
    format) echo "the usage endpoint answered in a format Flarmony does not know" ;;
    never) echo "not read yet" ;;
    off) echo "QUOTA=off in policy.conf" ;;
    *) echo "$1" ;;
  esac
}

quota_codex() {  # quota_codex <1: records>: Codex's limits where it is used (3.0.144). Records: T|the tool the pilot watches|Codex's part
  # here (main, side, no), then Codex's reading as CQ| and CW| (Q| and W| are Claude's)
  local here f n okt err w u r
  here="$(codex_here)"; f="$(codex_seen)"
  if [ "$1" = 1 ]; then
    echo "T|$(pilot_tool)|$here"
    [ "$here" = no ] || if [ -f "$f" ]; then sed 's/^/C/' "$f"; else echo "CQ|0|0|never|-"; fi
    return 0
  fi
  [ "$here" != no ] || return 0
  n="$(now)"
  IFS='|' read -r _ okt _ err _ <<EOF_QC
$(head -n 1 "$f" 2> /dev/null)
EOF_QC
  if is_num "${okt:-}" && [ "$okt" -gt 0 ]; then echo "CODEX LIMITS — read $(fmt_dur $(( n - okt ))) ago"; else echo "CODEX LIMITS — not read yet"; fi
  [ "${err:--}" = - ] || echo "  the last time Codex did not say"
  grep '^W|' "$f" 2> /dev/null | while IFS='|' read -r _ w u r; do
    printf '  %-16s %5s%%  resets %s %s (in %s)\n' "$(if [ "$w" = five_hour ]; then echo 5-hour; else echo weekly; fi)" "$u" "$(fmt_local "$r")" "$TZ_LABEL" "$(fmt_dur $(( r > n ? r - n : 0 )))"
  done
}

cmd_quota() {  # quota [--refresh] [--records] [--estimate]: Claude's 5-hour and weekly limits and each project's share; Codex's
  # quota on|off: whether Flarmony reads Claude's (the app's button; 3.0.144)
  local rec=0 force="" out n okt err plan w u r line lbl k5 k7 kn est=0 e
  case "${1:-}" in on|off) quota_switch "$1"; return 0 ;; esac
  while [ $# -gt 0 ]; do
    case "$1" in
      --records) rec=1; shift ;;
      --estimate) [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "quota --estimate is run on the Mac (not from a mounted view)"; est=1; shift ;;
      --refresh) [ -z "${FLARMONY_MOUNT_ROOT:-}" ] || die "quota --refresh is run on the Mac (not from a mounted view)"; force=--force; shift ;;
      *) die "usage: flarmony quota [--refresh] [--records] [--estimate] | on | off" ;;
    esac
  done
  if [ "$est" = 0 ]; then codex_limit_tend $force > /dev/null 2>&1 || true; quota_codex "$rec"; fi
  if [ "$QUOTA" != on ]; then
    if [ "$rec" = 1 ]; then echo "Q|0|0|off|-"
    elif [ "$(codex_here)" != main ] || motor_in_use claude; then echo "Claude's limits are not read (QUOTA=off): flarmony quota on"; fi
    return 0
  fi
  quota_tend $force
  if [ "$est" = 1 ]; then
    # the estimate the pilot falls back on when the limit service is down, next to today's reading (3.0.9)
    out="$(QUOTA_PROBE=1 quota_report | grep '^X|')"
    if [ "$rec" = 1 ]; then printf '%s\n' "$out"; return 0; fi
    echo "IF THE LIMIT SERVICE WERE DOWN — this Mac's own estimate for the current windows, next to the reading"
    printf '%s\n' "$out" | while IFS='|' read -r _ w e u; do
      case "$w" in five_hour) lbl="5-hour" ;; *) lbl="weekly" ;; esac
      if [ "$e" = - ]; then printf '  %-8s no estimate yet (no calibrated window), reading %s%%\n' "$lbl" "$u"
      else printf '  %-8s ≈ %s%%  (reading %s%%)\n' "$lbl" "$e" "$u"; fi
    done
    return 0
  fi
  out="$(quota_report)"
  if [ "$rec" = 1 ]; then printf '%s\n' "$out"; return 0; fi
  n="$(now)"
  IFS='|' read -r _ okt _ err plan <<EOF
$(printf '%s\n' "$out" | grep '^Q|' | head -n 1)
EOF
  if is_num "$okt" && [ "$okt" -gt 0 ]; then
    echo "CLAUDE LIMITS — read $(fmt_dur $(( n - okt ))) ago, plan $plan"
  else
    echo "CLAUDE LIMITS — $(quota_err_text "${err:-never}")"
  fi
  [ -n "$err" ] && [ "$err" != - ] && is_num "$okt" && [ "$okt" -gt 0 ] && echo "  last read failed: $(quota_err_text "$err")"
  printf '%s\n' "$out" | grep '^W|' | while IFS='|' read -r _ w u r; do
    case "$w" in five_hour) lbl="5-hour" ;; seven_day) lbl="weekly" ;; *) lbl="$w" ;; esac
    if is_num "$r" && [ "$r" -gt "$n" ]; then
      printf '  %-16s %5s%%  resets %s %s (in %s)\n' "$lbl" "$u" "$(fmt_local "$r")" "$TZ_LABEL" "$(fmt_dur $(( r - n )))"
    else
      printf '  %-16s %5s%%  (no open window)\n' "$lbl" "$u"
    fi
    line="$(printf '%s\n' "$out" | awk -F'|' -v w="$w" '
      $1 == "P" && $2 == w { n++; c[n] = $4 + 0; t[n] = ($3 == "_mac" ? "other Mac sessions" : $3) ($5 == "-" ? "" : " ≈" $5 "%") " ($" $4 ")" }
      $1 == "O" && $2 == w && $3 != "-" { o = "other (claude.ai, cloud reviewers) ≈" $3 "%" }
      END {
        for (i = 1; i <= n; i++) for (j = i + 1; j <= n; j++) if (c[j] > c[i]) { x = c[i]; c[i] = c[j]; c[j] = x; x = t[i]; t[i] = t[j]; t[j] = x }
        for (i = 1; i <= n; i++) s = s (i > 1 ? " · " : "") t[i]
        if (o != "") s = s (s != "" ? " · " : "") o
        print s }')"
    [ -n "$line" ] && echo "                   $line"
  done
  IFS='|' read -r _ k5 k7 kn <<EOF
$(printf '%s\n' "$out" | grep '^K|' | head -n 1)
EOF
  if [ -n "${k5:-}" ] && [ "$k5" != - ]; then
    echo "  estimate from $kn closed 5-hour window(s): a 5-hour window ≈ \$$k5 of Claude Code use at API prices$([ "${k7:-}" != - ] && [ -n "${k7:-}" ] && echo ", a week ≈ \$$k7"); shares are estimates"
  elif printf '%s\n' "$out" | grep -q '^P|'; then
    echo "  \$ = Claude Code use at API list prices; % per project after the first closed 5-hour window of $QUOTA_CAL_MIN% or more"
  fi
  return 0
}

day_start() {  # epoch of local 00:00 of the day holding $1
  local e=$(( $1 + TZ_OFFSET_SEC ))
  echo $(( e / 86400 * 86400 - TZ_OFFSET_SEC ))
}
