#!/bin/bash
# tools/release.sh <version> [bundle out]: make a release where it is developed (Linux or the Mac).
#   1. VERSION in bin/flarmony becomes <version>; CHANGELOG.md must already have "## <version>"
#   2. tools/lint.sh and test/run_tests.sh must pass
#   3. commit (if anything changed) and tag v<version>
#   4. a git bundle of main and the tags, named for the version (a reused name was once read stale in transfer)
# Then on the Mac: tools/next.sh <bundle>, flarmony selftest request --target .next, tools/promote.sh <selftest id>.
set -eu
# shellcheck source=tools/lib.sh
. "$(dirname "$0")/lib.sh"
v="${1:?version, like 2.5.1}"
out="${2:-$R/.xfer/in-$v.bundle}"
case "$v" in [0-9]*.[0-9]*.[0-9]*) ;; *) die "version is N.N.N, not $v" ;; esac
git -C "$R" rev-parse -q --verify "refs/tags/v$v" > /dev/null && die "v$v exists already"
grep -q "^## $v " "$R/CHANGELOG.md" || die "CHANGELOG.md has no \"## $v — <date>\" section yet"
# every release names the plan items it serves (3.0.43: 3.0.41 and 3.0.42 had no Plan: line)
awk -v v="$v" '$0 ~ "^## " v " " { f = 1; next } /^## / { f = 0 } f && /^Plan:/ { ok = 1 } END { exit !ok }' "$R/CHANGELOG.md" \
  || die "CHANGELOG.md's $v section has no \"Plan: <items>\" line"
sed -i.bak "s/^VERSION=.*/VERSION=$v/" "$R/bin/flarmony" && rm -f "$R/bin/flarmony.bak"
"$R/tools/lint.sh" || die "lint failed"
log="$(mktemp "${TMPDIR:-/tmp}/flarmony-release.XXXXXX")"
if ! bash "$R/test/run_tests.sh" > "$log" 2>&1; then grep '^FAIL' -A4 "$log" | head -n 40; die "tests failed ($log)"; fi
tail -n 1 "$log"; rm -f "$log"
git -C "$R" add -A
git -C "$R" diff --cached --quiet || git -C "$R" commit -q -m "release $v"
git -C "$R" tag -a "v$v" -m "$v"
mkdir -p "$(dirname "$out")"
git -C "$R" bundle create "$out" main --tags 2> /dev/null
echo "RELEASED $v ($(git -C "$R" rev-parse --short=10 HEAD)) → $out"
