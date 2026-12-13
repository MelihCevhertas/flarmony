# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its ok and $ROOT): 3.0.110, the events page's lessons box.
echo "== 3.0.110: opening the lessons box keeps the window on the screen (the owner, 12 Dec 2026)"
# The box sits above the event list, outside any scrolling, so its height is part of the window's smallest size. It
# showed twelve lessons at their full height (fixedSize): opening it made the window taller than the screen, the page's
# top and the sidebar went off screen and only the list's empty rows showed (3.0.58's fault, in another place).
LB="$(sed -n '/^struct LessonsBox/,/^}/p' "$ROOT/macapp/Sources/Events.swift")"
ok "the lessons box: found, every lesson listed"            'printf "%s\n" "$LB" | grep -q "ForEach(model.lessons) { l in"'
ok "… no text in it asks for its full height"               '! printf "%s\n" "$LB" | grep -q "fixedSize(horizontal: false, vertical: true)"'
ok "… a lesson shows at most three lines"                   'printf "%s\n" "$LB" | grep -qE "^ *\.lineLimit\(3\)$"'
ok "… and its whole text on hover"                          'printf "%s\n" "$LB" | grep -qE "^ *\.help\(l\.text\)$"'
ok "… past a few lessons they scroll in a fixed height"     'printf "%s\n" "$LB" | grep -qE "^ *ScrollView \{$" && printf "%s\n" "$LB" | grep -qE "^ *\.frame\(height: Self\.listHeight\)$"'
LBH="$(printf '%s\n' "$LB" | sed -n 's/^ *static let listHeight: CGFloat = \([0-9]*\)$/\1/p')"
LBU="$(printf '%s\n' "$LB" | sed -n 's/^ *static let unscrolled = \([0-9]*\)$/\1/p')"
ok "… that height is small (${LBH:-none} pt, at most 300)"  '[ -n "$LBH" ] && [ "$LBH" -le 300 ]'
ok "… few lessons unscrolled (${LBU:-none}, at most 5)"      '[ -n "$LBU" ] && [ "$LBU" -le 5 ]'
