# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, $ROOT, $T): 3.0.129 (the owner, 28 Dec: "the runs keep
# failing on GitHub"): no release run waits for a macOS machine of GitHub's.
echo "== 3.0.129: a release's CI needs no macOS machine"
W130="$ROOT/.github/workflows"
ok "desktop.yml: the macOS job only by hand"               'awk "/^  macos:/ { m = 1; next } /^  [a-z]+:/ { m = 0 } m && /^    if:/ { print }" "$W130/desktop.yml" | grep -q "github.event_name == .workflow_dispatch."'
ok "… nothing in a tag's run needs it"                     '! grep -E "^    needs:" "$W130/desktop.yml" | grep -q macos'
absent "… no runs-on: macos elsewhere"                     'runs-on: macos' sh -c "awk '/^  macos:/ { m = 1 } /^  [a-z]+:/ && !/macos/ { m = 0 } !m' '$W130/desktop.yml' '$W130/tests.yml'"
absent "no action on Node 20 (GitHub warns of each)"        '(upload|download)-artifact@v[45]$' cat "$W130/desktop.yml" "$W130/tests.yml"
