#!/bin/bash
# tools/update.sh [--check] [--remote NAME]: the newest release of the repository this one came from (origin), staged
#   in .next and its self-test requested; tools/promote.sh <id> makes it live once that passed (the public install's way
#   to update; the maintainer's releases come as bundles through tools/next.sh). A release tag is never moved: a tag that
#   changed on the remote is refused. Nothing goes live here.
#   --check   only says whether there is a newer release
set -eu
# shellcheck source=tools/lib.sh
. "$(dirname "$0")/lib.sh"
remote=origin; chk=""
while [ $# -gt 0 ]; do
  case "$1" in
    --check) chk=1; shift ;;
    --remote) remote="${2:?--remote NAME}"; shift 2 ;;
    *) die "usage: tools/update.sh [--check] [--remote NAME]" ;;
  esac
done
[ "$(git -C "$R" rev-parse --show-toplevel 2>/dev/null)" = "$(cd "$R" && pwd -P)" ] || die "$R is not a git repository of its own"
git -C "$R" remote get-url "$remote" > /dev/null 2>&1 || die "no remote $remote"
# fetch without --force: a release tag that moved on the remote is refused here (3.0.16: a tag is never moved)
git -C "$R" fetch -q "$remote" 'refs/tags/v*:refs/tags/v*' || die "could not fetch the release tags from $remote (a moved tag is refused)"
cur="v$(sed -n 's/^VERSION=//p' "$R/bin/flarmony" | head -n 1)"
new="$(git -C "$R" tag -l 'v[0-9]*' --sort=-v:refname | head -n 1)"
[ -n "$new" ] || die "$remote has no release tag"
if [ "$new" = "$cur" ] || git -C "$R" merge-base --is-ancestor "$new^{commit}" HEAD 2>/dev/null; then echo "UP TO DATE $cur"; exit 0; fi
if [ -n "$chk" ]; then echo "UPDATE $cur -> $new"; exit 0; fi
git -C "$R" merge-base --is-ancestor HEAD "$new^{commit}" || die "$new does not build on the live HEAD: not a fast-forward"
git -C "$R" branch -f next "$new^{commit}" > /dev/null
sha="$(git -C "$R" rev-parse --short=10 next)"
rm -rf "$R/.next"; mkdir "$R/.next"
git -C "$R" archive next | tar -x -C "$R/.next"
echo "$sha" > "$R/.next/.sha"
fl _log-release NEXT "sha=$sha version=$(sed -n 's/^VERSION=//p' "$R/.next/bin/flarmony")" > /dev/null
id="$(fl selftest request --target .next | sed -n 's/^REQUESTED \([^ ]*\).*/\1/p')"
[ -n "$id" ] || die "the self-test could not be requested (flarmony selftest request --target .next)"
echo "NEXT $new ($sha) in $R/.next; self-test $id requested: the dispatch starts it within minutes and it takes about"
echo "20. Then: flarmony selftest status $id, and when it passed: $R/tools/promote.sh $id"
