#!/bin/bash
# tools/rollback.sh <tag or sha>: put the live tree back to an earlier release (git reset --hard). A hand edit stops it;
# the files the Mac rewrites itself are kept.
set -eu
# shellcheck source=tools/lib.sh
. "$(dirname "$0")/lib.sh"
to="${1:?tag or sha, e.g. v2.4.6}"
git -C "$R" rev-parse -q --verify "$to^{commit}" > /dev/null || die "unknown release: $to"
# what the Mac rewrites itself (projects.conf when a project or a drill is added, generated rollout/<p>/ files) is
# its live data, not an edit: it is kept across the reset (3.0.5; before, a drill going made every rollback fail)
clean_for_release || die "the live tree has uncommitted changes"
keep="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-rollback.XXXXXX")" || die "no temp folder"
files="$(git -C "$R" status --porcelain --untracked-files=no | sed -n 's/^ M //p')"
for f in $files; do
  if ! { mkdir -p "$keep/$(dirname "$f")" && cp -p "$R/$f" "$keep/$f"; }; then die "could not keep $f"; fi
done
old="$(git -C "$R" rev-parse --short=10 HEAD)"
git -C "$R" reset -q --hard "$to"
for f in $files; do mkdir -p "$R/$(dirname "$f")" && cp -p "$keep/$f" "$R/$f"; done
rm -rf "$keep"
fl _log-release ROLLBACK "to=$(printf '%s' "$to" | tr -c 'A-Za-z0-9._-' '_') sha=$(git -C "$R" rev-parse --short=10 HEAD) from=$old" > /dev/null
kept=""; [ -n "$files" ] && kept="; kept as this machine wrote them: $(printf '%s' "$files" | tr '\n' ' ')"
echo "ROLLED BACK to $to (was $old)$kept"
