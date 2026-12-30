# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # ok() evals single-quoted conditions (as in run_tests.sh): the names they read look unused
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, reset, dump, $T, $CS, $ROOT): 3.0.136 (the owner, 30 Dec
# 2026: "for Codex it even says astra 6.2, for Claude only opus; does that make sense?"): the versions of Claude's models to
# choose from, as Codex's are, and one this machine's Claude Code is too old for says so.
echo "== 3.0.136: the models to choose from"
reset; W136="$T/w136"; mkdir -p "$W136"
cat > "$W136/claude" <<'EOF_CL'
#!/bin/sh
case "$1" in --version) echo asked >> "$W136_LOG"; echo "$(cat "$W136_V") (Claude Code)" ;; --help) echo "  --settings <file-or-json>" ;; esac
EOF_CL
chmod +x "$W136/claude"; echo 2.1.326 > "$W136/v"; : > "$W136/log"
CL136() { env FLARMONY_CLAUDE="$W136/claude" W136_V="$W136/v" W136_LOG="$W136/log" "$@"; }
check "models claude: the families, each its newest"           0 '^M\|opus\|alias\|-$' CL136 "$CS" models claude
check "… a version this Claude Code runs"                      0 '^M\|claude-opus-5-5\|ok\|-$' CL136 "$CS" models claude
check "… Sonnet, Haiku and Fable too"                          0 '^3$' CL136 sh -c "'$CS' models claude | grep -c -E '^M\|claude-(sonnet-5-5|haiku-5-5|fable-5-2)\|ok\|-$'"
check "… one it is too old for: with what it needs"            0 '^M\|claude-opus-5-6\|old\|2\.1\.354$' CL136 "$CS" models claude
check "… and the version here"                                 0 '^V\|2\.1\.326$' CL136 "$CS" models claude
ok "… Claude Code asked once for its version"                  '[ "$(grep -c asked "$W136/log")" = 1 ]' "$W136/log"
[ -z "${FLARMONY_CONTRACT_OUT:-}" ] || { mkdir -p "$FLARMONY_CONTRACT_OUT"; CL136 "$CS" models claude > "$FLARMONY_CONTRACT_OUT/models-claude.txt" 2> /dev/null; }
check "… a mounted view: from what this machine kept"          0 '^M\|claude-opus-5-6\|old\|2\.1\.354$' env FLARMONY_MOUNT_ROOT="$T/mnt136" FLARMONY_CLAUDE="$T/none" "$CS" models claude
echo 2.1.358 > "$W136/v"; touch -t 203001010000 "$W136/claude"   # claude update: another binary
check "after claude update: it can be chosen"                  0 '^M\|claude-opus-5-6\|ok\|-$' CL136 "$CS" models claude
absent "… nothing is too old any more"                         '\|old\|' CL136 "$CS" models claude
printf 'no version\n' > "$W136/v"; touch -t 203101010000 "$W136/claude"
check "a version that cannot be read: all are offered"         0 '^M\|claude-opus-5-6\|ok\|-$' CL136 "$CS" models claude
absent "… and none is claimed"                                 '^V\|' CL136 "$CS" models claude
sed -n -e "s|^ROOT=.*|ROOT='$ROOT'|" -e "s|^SELF=.*|SELF='$CS'|" -e '1,/^# -* main$/p' "$CS" > "$T/fl-lib136.sh"
V136() { bash -c ". '$T/fl-lib136.sh'; ver_ge \"\$1\" \"\$2\"" _ "$1" "$2"; }
ok "versions compared by number, not by letter"                'V136 2.1.354 2.1.354 && V136 2.1.1000 2.1.354 && V136 2.10.0 2.9.9 && V136 3 2.1.354 && ! V136 2.1.99 2.1.354 && ! V136 2.1 2.1.1'
mkdir -p "$HOME/.codex"; [ -f "$HOME/.codex/models_cache.json" ] && cp "$HOME/.codex/models_cache.json" "$T/mc136"
printf '{"models":[{"slug":"gpt-6.2-astra"},{"slug":"gpt-hidden","visibility":"hide"}]}\n' > "$HOME/.codex/models_cache.json"
check "models codex: its own list"                             0 '^M\|gpt-6\.2-astra\|ok\|-$' cs models codex
if [ -f "$T/mc136" ]; then cp "$T/mc136" "$HOME/.codex/models_cache.json"; else rm -f "$HOME/.codex/models_cache.json"; fi
check "models: whose?"                                         2 'usage: flarmony models claude\|codex' cs models gemini
check "a version can be set for the tasks"                     0 '^SET gamma model claude-opus-5-5$' cs project set gamma model claude-opus-5-5
D136="$ROOT/desktop/lib/src"
ok "app: both boxes take their models from the command"        'grep -q "cli.run(\[.models., tool\])" "$D136/model_actions.dart" && ! grep -q "claudeModelAliases" "$D136/project_settings.dart"'
ok "… Fable's cost is said"                                    'grep -q "Fable, planına göre limitinden değil" "$D136/words_more.dart"'
reset
