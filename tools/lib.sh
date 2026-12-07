# shellcheck shell=bash
# Shared by tools/*.sh. They run in this repo, on the Mac's terminal or from a chat's Linux VM (the Mac's folders
# under ~/mnt): fl calls flarmony the right way for each.
R="$(cd "$(dirname "$0")/.." && pwd)"
fl() {
  if [ -d "$HOME/mnt/.flarmony-state" ] && [ "${R#"$HOME/mnt/"}" != "$R" ]; then bash "$R/bin/flarmony-mnt" "$@"
  else "$R/bin/flarmony" "$@"; fi
}
die() { echo "$(basename "$0"): $*" >&2; exit 1; }
clean_tree() { [ -z "$(git -C "$R" status --porcelain --untracked-files=no)" ]; }
# promote only (2.7.0): the files the Mac rewrites itself (projects.conf when a project or a drill is added, the
# generated rollout/<p>/ files) do not hold a release back. Its fast-forward keeps them; one the release changes too
# is settled before it (3.0.9, see promote.sh). rollback.sh (3.0.5) copies them across its git reset --hard.
clean_for_release() {
  ! git -C "$R" status --porcelain --untracked-files=no | grep -q -v -E '^ M (projects\.conf|rollout/[^/]+/[^/]+)$'
}
