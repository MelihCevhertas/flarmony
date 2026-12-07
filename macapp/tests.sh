#!/bin/bash
# macapp/tests.sh <contract dir>: builds the parser tests (Tests/*.swift) with the app's sources, all but App.swift
# (the entry point), and runs them on what flarmony printed during test/run_tests.sh (FLARMONY_CONTRACT_OUT).
set -u
H="$(cd "$(dirname "$0")" && pwd)"; C="${1:?contract dir}"
B="$(mktemp -d "${TMPDIR:-/tmp}/flarmony-swifttests.XXXXXX")"
srcs=""
for f in "$H"/Sources/*.swift; do [ "${f##*/}" = App.swift ] || srcs="$srcs $f"; done
# shellcheck disable=SC2086  # the source paths have no spaces (repo folder names)
if ! xcrun --sdk macosx swiftc -target "$(uname -m)-apple-macos13.0" -o "$B/tests" $srcs "$H"/Tests/*.swift; then
  echo "== swift tests: build failed"; rm -rf "$B"; exit 2
fi
"$B/tests" "$C"; rc=$?
rm -rf "$B"
exit "$rc"
