# shellcheck shell=bash
# shellcheck disable=SC2016,SC2034  # ok() evals single-quoted conditions (as in run_tests.sh): the names they read look unused
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, $ROOT, $T): 3.0.130 (the owner, 29 Dec: "people should
# understand what the app does"; the note at the bottom of the app was a big empty box).
echo "== 3.0.130: the README's picture, the app's note"
RM131="$ROOT/docs/public/README.md"; PIC131="$ROOT/docs/public/flarmony.webp"
[ -f "$RM131" ] || { RM131="$ROOT/README.md"; PIC131="$ROOT/docs/flarmony.webp"; }
ok "README: the picture near its top, with its words"      'head -n 12 "$RM131" | grep -qE "^!\[Flarmony in 40 seconds, with sample data: .{80,}\]\(docs/flarmony\.webp\)$"'
ok "… an animated WebP"                                    '[ "$(head -c 4 "$PIC131")" = RIFF ] && [ "$(head -c 12 "$PIC131" | tail -c 4)" = WEBP ] && [ "$(head -c 64 "$PIC131" | LC_ALL=C grep -a -c ANIM)" -ge 1 ]'
ok "… under 4 MB (every clone takes it)"                   '[ "$(wc -c < "$PIC131")" -lt 4194304 ]'
ok "app: a text to select with a ceiling has a floor too"  '! grep -rnE "SelectableText\(.*maxLines: [0-9]" "$ROOT/desktop/lib" | grep -v "minLines: "'
