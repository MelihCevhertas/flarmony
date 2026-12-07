#!/bin/bash
# tools/checks.sh <version>: what the container verified for a release, written to docs/checks/<version>.md before its
# commit (3.0.33: the lint, the Linux run and the coverage of the exact release were nowhere to be
# seen; the Mac has no shellcheck and its bash 3.2 cannot trace coverage). The file describes the tree as committed,
# itself aside. The Mac's own run of the same tree is its selftest result (`flarmony selftest status`).
set -u
R="$(cd "$(dirname "$0")/.." && pwd)"
v="${1:?usage: tools/checks.sh <version>}"
out="$R/docs/checks/$v.md"; mkdir -p "$R/docs/checks"
lint="$(bash "$R/tools/lint.sh" 2>&1)"; lrc=$?
cov="$(bash "$R/tools/coverage.sh" 2>&1)"; crc=$?
{
  echo "# Checks of $v (container: $(uname -sr), $(bash --version | head -n 1))"
  echo
  echo "Written by tools/checks.sh on $(date -u +%Y-%m-%dT%H:%M:%SZ) for the tree committed as $v (this file aside)."
  echo
  echo "## Lint (tools/lint.sh, $(shellcheck --version 2>/dev/null | sed -n 's/^version: //p'))"
  echo
  echo "exit $lrc; findings: $(printf '%s' "$lint" | grep -c '^In ')"
  echo
  echo "## Tests on Linux, with line coverage (tools/coverage.sh)"
  echo
  echo '```'
  printf '%s\n' "$cov" | grep -E '^== |^FAIL|^C\|' | head -n 60
  echo '```'
  echo "exit $crc"
  echo
  echo "The Linux run includes \"… systemd-analyze verify: no error\" (the dispatch's systemd units) when the container"
  echo "has systemd-analyze ($(command -v systemd-analyze > /dev/null 2>&1 && echo "it has: $(systemd-analyze --version | head -n 1)" || echo "it has not: skipped"))."
} > "$out"
echo "wrote $out"
[ "$lrc" = 0 ] && [ "$crc" = 0 ]
