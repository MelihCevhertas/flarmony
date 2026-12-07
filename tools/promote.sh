#!/bin/bash
# tools/promote.sh <selftest id>: make .next live — only when that self-test ran on .next, at this sha, and passed.
set -eu
# shellcheck source=tools/lib.sh
. "$(dirname "$0")/lib.sh"
id="${1:?selftest id}"
res="$(fl selftest status "$id")" || die "no result for $id"
kv() { printf '%s\n' "$res" | sed -n "s/^$1=//p" | head -n 1; }
[ "$(kv target)" = .next ] || die "$id did not test .next"
sha="$(git -C "$R" rev-parse --short=10 next)"
[ "$(kv sha)" = "$sha" ] || die "$id tested $(kv sha), next is $sha"
[ "$(kv rc)" = 0 ] || die "$id failed (rc=$(kv rc)): $(printf '%s\n' "$res" | grep '^RESULT|' | grep -v '|0|' | head -n 3 | tr '\n' ' ')"
# the shell it ran on, with the sha, in the release record (3.0.50): on the Mac only macOS's bash 3.2
bsh="$(printf '%s\n' "$res" | sed -n 's/^RESULT|bash|0|//p' | head -n 1)"
if [ "$(uname)" = Darwin ]; then   # required, not only checked when present (3.0.52)
  case "$bsh" in *"bash 3.2"*) : ;; "") die "$id names no shell (RESULT|bash): no proof it ran on macOS's /bin/bash 3.2" ;; *) die "$id ran on $bsh, not macOS's /bin/bash 3.2" ;; esac
fi
bv="$(printf '%s' "$bsh" | sed -n 's/.*bash \([0-9][0-9.]*\).*/\1/p')"
clean_for_release || die "the live tree has uncommitted changes: commit or stash them first"
old="$(git -C "$R" rev-parse --short=10 HEAD)"
# A file the Mac rewrote itself that the release changes too made git refuse the fast-forward (3.0.9; 27 Nov: 3.0.8
# and rollout/drill/reviewer_prompt.md, after a drill). projects.conf and the files of a drill that is going stay as
# the Mac wrote them; the other generated rollout files take the release's copy (made from the same projects.conf).
going=0
fl drill status 2>/dev/null | grep -q -- '— going' && going=1
keep="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-promote.XXXXXX")" || die "no temp folder"
kept=""; taken=""
for f in $(git -C "$R" diff --name-only HEAD next); do
  git -C "$R" status --porcelain --untracked-files=no -- "$f" | grep -q '^ M ' || continue
  case "$f" in projects.conf) mine=1 ;; rollout/drill/*) mine="$going" ;; *) mine=0 ;; esac
  if [ "$mine" = 1 ]; then
    { mkdir -p "$keep/$(dirname "$f")" && cp -p "$R/$f" "$keep/$f"; } || die "could not keep $f"
    kept="$kept $f"
  else
    taken="$taken $f"
  fi
  git -C "$R" checkout -q -- "$f"
done
restore() { for f in $kept; do cp -p "$keep/$f" "$R/$f"; done; }
if ! git -C "$R" merge -q --ff-only next; then restore; rm -rf "$keep"; die "git refused the fast-forward; nothing changed"; fi
restore; rm -rf "$keep"
v="$(sed -n 's/^VERSION=//p' "$R/bin/flarmony")"
fl _log-release DEPLOY "sha=$sha from=$old version=$v selftest=$id bash=${bv:--}" > /dev/null
rm -rf "$R/.next"
# a backup push, where the origin is the owner's own backup, not the public repository it was installed from (W1;
# flarmony skips that one too, backup_remote)
git -C "$R" remote get-url origin > /dev/null 2>&1 && fl backup request > /dev/null
echo "DEPLOYED $v ($sha, was $old)"
[ -z "$kept" ] || echo "kept as this machine wrote them (the release changes them too):$kept"
[ -z "$taken" ] || echo "the release's copy, this machine's was generated from the same projects.conf:$taken"
