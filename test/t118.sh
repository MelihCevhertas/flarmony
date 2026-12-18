# shellcheck shell=bash
# shellcheck disable=SC2016  # ok() evals single-quoted conditions (as in run_tests.sh)
# Part of test/run_tests.sh, sourced by it (its check, ok, absent, $T, $CS, $ROOT): 3.0.118, the desktop app's
# timeline and questions as the Mac app draws them (claude/PLAN-FLUTTER.md D2a). The Dart itself is built and tested
# on the Mac (selftest); here, what the Mac app's rules ask of its sources.
echo "== 3.0.118: the timeline and the questions as on the Mac"
D18="$ROOT/desktop/lib/src"
check "desktop: the timeline has its own file, the old placeholder is gone" 0 "^class TimelinePage extends StatefulWidget" cat "$D18/timeline.dart"
ok "… no other file has a timeline page any more"           '[ "$(grep -l "^class TimelinePage" "$D18"/*.dart | wc -l | tr -d " ")" = 1 ]'
check "… its range: 6 hours to 3 days, read again at once"  0 "\(72, L\('3 gün', '3 days'\)\)" cat "$D18/timeline.dart"
check "… read every minute only while the window is seen (3.0.108)" 0 "if \(model\.presence == Presence\.window\) model\.loadTimeline\(\);" cat "$D18/timeline.dart"
ok "… drawn by the app itself, no chart package (3.0.103)"   '! grep -qE "^ *(fl_chart|charts_flutter|syncfusion|graphic):" "$ROOT/desktop/pubspec.yaml"'
check "… the lanes: 46 points a project and the axis"       0 "height: lanes\.length \* 46 \+ 36," cat "$D18/timeline.dart"
check "… a legend click hides or shows; the last project stays with a beep (6 Dec 04:15)" 0 "model\.host\.beep\(\);" cat "$D18/timeline.dart"
check "… ⌥-click (Alt off macOS) leaves only that one"      0 "if \(altDown\(\)\) \{" cat "$D18/timeline.dart"
check "… the ⌥ of its words is Alt off macOS"               0 "replaceAll\('⌥', 'Alt'\)" cat "$D18/words.dart"
check "… the limits: two stepped lines, 0-100, 150 high"    0 "height: 150," cat "$D18/timeline.dart"
# the questions: the fixed part above the scrolling one (3.0.67), the overview's focus (3.0.35), the sections
# shellcheck disable=SC2034  # read by ok, in the condition it evals
QT="$(sed -n '/Widget build(BuildContext context) {/,/static List<Widget> _spaced/p' "$D18/questions.dart" | grep -nE "_top\(context\)|SingleChildScrollView\(" | cut -d: -f2 | tr -d ' ' | head -n 1)"
ok "questions: the title and tabs come before the scrolling list (3.0.67)" '[ "$QT" = "_top(context)," ]'
absent "… the fixed part holds no question"                  "_card\(|AskCard\(" sed -n '/Widget _top(BuildContext context) {/,/Widget _chip(/p' "$D18/questions.dart"
check "… a project's tab and Hepsi, its open questions counted" 0 "key: Key\(key == '\*' \? 'asks-all' : 'asks-\\\$key'\)" cat "$D18/questions.dart"
check "… the focused question is scrolled to, a held one's section opened first (3.0.36)" 0 "setState\(\(\) => showHeld = true\); // 3\.0\.36" cat "$D18/questions.dart"
check "… the week's flow over them"                         0 "L\('Son 7 gün: ', 'Last 7 days: '\) \+ askFlowText\(flow\)" cat "$D18/questions.dart"
check "… held and answered ones in their own sections"      0 "key: const Key\('asks-replied'\)" cat "$D18/questions.dart"
ok "… only Send sends (29 Nov 14:08): _send is named twice, by its button and itself" '[ "$(grep -c "_send" "$D18/questions.dart")" = 2 ] && grep -q "onPressed: sending || text.text.trim().isEmpty ? null : _send)" "$D18/questions.dart"'
check "… a picked option is read whole: the box grows to ten lines (30 Nov)" 0 "maxLines: 10, // a long option is read whole" cat "$D18/questions.dart"
check "… the answer box has a border on a white card (the light look's invisible box, 3.0.112's drawing)" 0 "child: MacField\(" cat "$D18/questions.dart"
