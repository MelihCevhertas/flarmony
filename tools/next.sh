#!/bin/bash
# tools/next.sh <bundle> [ref]: put a release into .next (git branch next + a plain copy with .sha), to be tested with
#   flarmony selftest request --target .next     and made live with     tools/promote.sh <selftest id>
set -eu
# shellcheck source=tools/lib.sh
. "$(dirname "$0")/lib.sh"
b="${1:?bundle file}"; ref="${2:-main}"
[ -f "$b" ] || die "no bundle: $b"
git -C "$R" bundle verify -q "$b" > /dev/null 2>&1 || die "not a valid bundle (or it needs commits this repo lacks): $b"
# 3.0.16: a tag is never moved. Once fetched it may be on GitHub (the backup pushes every tag): r7 found v3.0.15
# there on another commit than the live one, and every backup push failing after it. A changed release gets a new number.
m="$(git -C "$R" bundle list-heads "$b" 2>/dev/null | while read -r o n; do
  [ "${n#refs/tags/}" != "$n" ] || continue   # (no case here: bash 3.2 misreads its ")" inside $( ), 3.0.16)
  h="$(git -C "$R" rev-parse -q --verify "$n" 2>/dev/null)" || continue
  [ "$h" = "$o" ] || { echo "${n#refs/tags/}"; break; }
done)" || m=""
[ -z "$m" ] || die "tag $m already exists on another commit: a release is never moved, give the change a new version"
git -C "$R" fetch -q "$b" "+refs/heads/$ref:refs/heads/next" "refs/tags/*:refs/tags/*"
git -C "$R" merge-base --is-ancestor HEAD next || die "next does not build on the live HEAD: not a fast-forward"
sha="$(git -C "$R" rev-parse --short=10 next)"
rm -rf "$R/.next"; mkdir "$R/.next"
git -C "$R" archive next | tar -x -C "$R/.next"
echo "$sha" > "$R/.next/.sha"
fl _log-release NEXT "sha=$sha version=$(sed -n 's/^VERSION=//p' "$R/.next/bin/flarmony")" > /dev/null
echo "NEXT $sha in $R/.next"
