#!/bin/bash
# tools/coverage.sh [--min N]: the test suite with bin/flarmony tracing itself (bash 4.1+: run it on Linux or with a
# newer bash, not the Mac's 3.2), then line coverage per file (tools/coverage.py). The traces go to a temporary
# folder; test/.coverage-missed lists the statements no test ran. Exit 1 when the total is under --min.
set -u
R="$(cd "$(dirname "$0")/.." && pwd)"
d="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-cov.XXXXXX")"
# from the repo, by a relative path: a test treats a process whose command names "claude" as Claude Code
cd "$R" && FLARMONY_COVERAGE_DIR="$d" bash test/run_tests.sh > "$d/tests.log" 2>&1; rc=$?
tail -n 1 "$d/tests.log"; grep -A3 '^FAIL' "$d/tests.log" | head -n 40
python3 "$R/tools/coverage.py" "$d" --list "$R/test/.coverage-missed" "$@"; c=$?
rm -rf "$d"
[ "$rc" = 0 ] || exit "$rc"
exit "$c"
