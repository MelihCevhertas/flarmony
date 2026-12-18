# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, $T, $ROOT, $CS): 3.0.121, what the owner found in the
# Flutter app on 18 Dec 19:49 (claude/PLAN-FLUTTER.md D3): rows of Flarmony's own events with no project, the finished
# tasks' costs mid-row, a week on the timeline. The Dart is tested on the Mac (selftest); here, what the sources hold.
echo "== 3.0.121: Flarmony's own events, the finished tasks' columns, a week on the timeline"
D21="$ROOT/desktop/lib/src"; S21="$ROOT/macapp/Sources"
check "events: a row with no project says Flarmony (Flutter)" 0 "\? Text\('Flarmony', maxLines: 1, style: TextStyle\(fontSize: Fonts\.caption, color: Look\.secondary\(context\)\)\)" cat "$D21/events.dart"
ok "… and in the Mac app"                                   'grep -A1 "Text(\"Flarmony\")" "$S21/Events.swift" | grep -q "\.font(\.caption)"'
check "a time within six days before or after is a weekday (Flutter)" 0 'if \(\(epoch - nowEpoch\(\)\)\.abs\(\) < 6 \* 86400\) return' cat "$D21/words.dart"
check "… and in the Mac app"                                0 '\} else if abs\(epoch - nowEpoch\(\)\) < 6 \* 86400 \{' cat "$S21/Words.swift"
check "the timeline: a week too (Flutter)"                  0 "\(72, L\('3 gün', '3 days'\)\), \(168, L\('1 hafta', '1 week'\)\)\]," cat "$D21/timeline.dart"
check "… and in the Mac app"                                0 'Text\(L\("1 hafta", "1 week"\)\)\.tag\(168\)' cat "$S21/TimelineView.swift"
check "… over a day the axis names the days"                0 'tickText\(t, days: to - from > 86400\)' cat "$D21/timeline.dart"
check "… flarmony timeline takes a week"                    0 '^' "$CS" timeline --hours 168
check "… and no more"                                       2 'bad --hours \(1 to 168\)' "$CS" timeline --hours 169
# the finished tasks (Tasks.swift's DoneTaskRow: Spacer(minLength: 6) pushes the cost right): no Flexible beside a Spacer
# shellcheck disable=SC2034  # read by ok, in the condition it evals
DR21="$(sed -n '/^class DoneTaskRow/,/^}/p' "$D21/tasks.dart")"
ok "the finished tasks: the left part takes the free space, no Spacer" 'printf "%s\n" "$DR21" | grep -q "Expanded(" && ! printf "%s\n" "$DR21" | grep -q "Spacer()"'
ok "… Geri al…'s place kept in every row, so the costs line up" 'printf "%s\n" "$DR21" | grep -q "maintainSize: true" && printf "%s\n" "$DR21" | grep -q "key: t.hasCommits ? Key("'
