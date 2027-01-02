#!/bin/bash
# tools/lint.sh: shellcheck over flarmony as bash loads it (bin/flarmony with lib/*.sh in place of the loader, so a
# variable set in one file and used in another is not "unused"), then over the other scripts. Findings are reported
# with their own file and line. Exit 0 only when there is nothing to report.
set -u
R="$(cd "$(dirname "$0")/.." && pwd)"
command -v shellcheck > /dev/null 2>&1 || { echo "lint: shellcheck not installed (pip install shellcheck-py)" >&2; exit 2; }
T="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-lint.XXXXXX")"; trap 'rm -rf "$T"' EXIT
: > "$T/map"; : > "$T/all.sh"; n=0
add() {  # add <file> [from line] [to line]: append, remembering where each line came from
  local f="$1" a="${2:-1}" b="${3:-999999}" i=0 line
  while IFS= read -r line || [ -n "$line" ]; do
    i=$((i + 1)); [ "$i" -lt "$a" ] && continue; [ "$i" -gt "$b" ] && break
    printf '%s\n' "$line" >> "$T/all.sh"; n=$((n + 1)); printf '%s %s %s\n' "$n" "${f#"$R"/}" "$i" >> "$T/map"
  done < "$f"
}
B="$R/bin/flarmony"
# shellcheck disable=SC2016  # a literal $LIB to find
s="$(grep -n '^for _m in "\$LIB"/' "$B" | cut -d: -f1)"; e="$(awk -v s="$s" 'NR > s && /^done$/ { print NR; exit }' "$B")"
add "$B" 1 $((s - 1))
for m in "$R"/lib/[0-9][0-9]-*.sh; do add "$m"; done
add "$B" $((e + 1))
out=0
shellcheck -s bash -f gcc "$T/all.sh" > "$T/sc" 2>&1 || out=1
# shellcheck disable=SC2016  # an awk program
awk 'NR == FNR { f[$1] = $2; l[$1] = $3; next }
  { split($0, p, ":"); k = p[2]; if (k in f) { sub(/^[^:]*:[0-9]+:/, f[k] ":" l[k] ":"); print } else print }' "$T/map" "$T/sc"
for f in "$R"/bin/flarmony-mnt "$R"/bin/cc-sched "$R"/bin/cc-sched-mnt "$R"/tools/*.sh "$R"/test/selftest.sh "$R"/test/run_tests.sh "$R"/test/t108.sh "$R"/test/t110.sh "$R"/test/t112.sh "$R"/test/t113.sh "$R"/test/t114.sh "$R"/test/t115.sh "$R"/test/t117.sh "$R"/test/t118.sh "$R"/test/t119.sh "$R"/test/t120.sh "$R"/test/t121.sh "$R"/test/t122.sh "$R"/test/t123.sh "$R"/test/t124.sh "$R"/test/t125.sh "$R"/test/t126.sh "$R"/test/t127.sh "$R"/test/t128.sh "$R"/test/t129.sh "$R"/test/t130.sh "$R"/test/t131.sh "$R"/test/t132.sh "$R"/test/t133.sh "$R"/test/t134.sh "$R"/test/t135.sh "$R"/test/t136.sh "$R"/test/t137.sh "$R"/test/t138.sh "$R"/test/t139.sh "$R"/test/t140.sh "$R"/test/t141.sh "$R"/test/t142.sh "$R"/test/t143.sh "$R"/test/t144.sh "$R"/test/t145.sh "$R"/test/t146.sh "$R"/desktop/build-macos.sh "$R"/desktop/fetch-macos.sh "$R"/windows/build.sh "$R"/windows/setup/setup-root.sh "$R"/windows/setup/setup-user.sh "$R"/install.sh "$R"/macapp/build.sh "$R"/macapp/install-app.sh "$R"/macapp/tests.sh; do
  # run_tests.sh with all it sources: without shellcheck's dataflow, which took 6 GB (3.0.146: the kernel killed it), and
  # the one rule that guesses without it
  x=true; n=SC0000; case "$f" in */run_tests.sh) x=false; n=SC2086 ;; esac
  shellcheck -x -s bash -f gcc --extended-analysis="$x" -e "$n" "$f" 2>&1 | sed "s#^$R/##"
  [ "${PIPESTATUS[0]}" = 0 ] || out=1
done
exit "$out"
