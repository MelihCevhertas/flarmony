// The timeline as the Mac app draws it (TimelineView.swift; PLAN-FLUTTER D2a): its range, its numbers, the lanes and
// the limits drawn, the legends that hide what they name (3.0.94), the time axis's marks.
import 'package:flarmony_desktop/src/app.dart';
import 'package:flarmony_desktop/src/cli.dart';
import 'package:flarmony_desktop/src/clock.dart';
import 'package:flarmony_desktop/src/model.dart';
import 'package:flarmony_desktop/src/timeline.dart';
import 'package:flarmony_desktop/src/timeline_data.dart';
import 'package:flarmony_desktop/src/words.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const now = 1796083200 + 8 * 3600; // 2026-12-01 08:00 UTC
const from = now - 12 * 3600;

String two() => snap().replaceFirst('@@progress gamma', 'P|delta|1|/x/delta|.flarmony-reports|-|-|-|-|-\n@@progress gamma');

/// G1 done with its heavy step (10 min), G2 still going, delta's D1 failed after waiting 5 min, a reviewer run, the
/// queue held once, two readings of the limits.
const out = '''tl|$from|$now
T|gamma|G1|${from + 3600}|${from + 7200}|done
T|gamma|G2|${from + 9000}|-|working
T|delta|D1|${from + 3600}|${from + 5400}|failed
L|gamma|G1|build|${from + 4000}|${from + 4600}
W|delta|D1|build|${from + 4000}|${from + 4300}
V|gamma|${from + 8000}|${from + 8400}
M|delta|${from + 5400}|held|D1
U|${from + 600}|30|10
U|${from + 7200}|55|12
''';

Future<Model> timeline(WidgetTester tester, FakeCli cli, {FakeHost? host}) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  cli.answers['timeline'] = const CliResult(0, out);
  final m = fakeModel(cli, host);
  await tester.pumpWidget(FlarmonyApp(model: m, autoStart: false));
  await m.refresh();
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('page-4')));
  await tester.pumpAndSettle();
  return m;
}

Finder stat(String text) => find.descendant(of: find.byKey(const Key('timeline-stats')), matching: find.text(text));

void main() {
  setUp(() => Clock.fixedNow = now);
  tearDown(() => Clock.fixedNow = null);

  uiTest('opened: 12 hours read, the five numbers, the lanes and the limits drawn; a range reads again', (tester) async {
    final cli = FakeCli(two());
    await timeline(tester, cli);
    expect(cli.calls.where((c) => c.first == 'timeline').last, ['timeline', '--hours', '12']);
    expect(stat('10 min'), findsOneWidget, reason: "G1's heavy step");
    expect(stat('5 min'), findsOneWidget, reason: "D1's wait");
    expect(find.byKey(const Key('timeline-chart')), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('timeline-chart'))).height, 2 * 46 + 36);
    expect(find.byKey(const Key('timeline-limits-chart')), findsOneWidget);
    await tester.tap(find.byKey(const Key('tl-hours-72')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'timeline').last, ['timeline', '--hours', '72']);
    await tester.tap(find.byKey(const Key('tl-hours-168')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'timeline').last, ['timeline', '--hours', '168'], reason: 'a week (3.0.121)');
  });

  uiTest('no limit readings: no limits card', (tester) async {
    final cli = FakeCli(two());
    await timeline(tester, cli);
    cli.answers['timeline'] = CliResult(0, out.split('\n').where((l) => !l.startsWith('U|')).join('\n'));
    await tester.tap(find.byKey(const Key('tl-hours-6')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('timeline-limits')), findsNothing);
  });

  uiTest('the legend: a click hides a project (and its numbers), the last one stays with a beep, Hepsini göster', (tester) async {
    final host = FakeHost();
    final m = await timeline(tester, FakeCli(two()), host: host);
    await tester.tap(find.byKey(const Key('legend-p:delta')));
    await tester.pumpAndSettle();
    expect(m.prefs.timelineHidden, ['p:delta']);
    expect(stat('0 s'), findsOneWidget, reason: "delta's wait is not counted any more");
    expect(tester.getSize(find.byKey(const Key('timeline-chart'))).height, 46 + 36, reason: 'one lane left');
    await tester.tap(find.byKey(const Key('legend-p:gamma')));
    await tester.pumpAndSettle();
    expect(host.beeps, 1);
    expect(m.prefs.timelineHidden, ['p:delta'], reason: 'one project always stays');
    expect(find.text('1 hidden · Show all'), findsOneWidget);
    await tester.tap(find.byKey(const Key('legend-show-all')));
    await tester.pumpAndSettle();
    expect(m.prefs.timelineHidden, isEmpty);
  });

  uiTest('the legend: Alt-click leaves only that kind; the limit lines keep one', (tester) async {
    final host = FakeHost();
    final m = await timeline(tester, FakeCli(two()), host: host);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.tap(find.byKey(const Key('legend-k:heavy')));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(m.prefs.timelineHidden, ['k:faded', 'k:limit', 'k:review', 'k:stop', 'k:wait']);
    expect(find.text('5 hidden · Show all'), findsOneWidget);
    await tester.tap(find.byKey(const Key('legend-u:five')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('legend-u:week')));
    await tester.pumpAndSettle();
    expect(host.beeps, 1);
    expect(m.timelineFilter.isHidden('u:five') && !m.timelineFilter.isHidden('u:week'), isTrue);
  });

  uiTest('3.0.143: a read that failed keeps the last chart; a range picked meanwhile is the one shown', (tester) async {
    final cli = FakeCli(two());
    final m = await timeline(tester, cli);
    cli.answers['timeline'] = const CliResult(1, 'wsl: cannot start');
    await m.loadTimeline();
    await tester.pumpAndSettle();
    expect(m.timelineFailed, isTrue);
    expect(find.byKey(const Key('timeline-failed')), findsOneWidget);
    expect(stat('10 min'), findsOneWidget);
    cli.answers['timeline'] = const CliResult(0, out);
    final before = cli.count('timeline');
    final first = m.loadTimeline();
    m.setTimelineHours(24);
    await first;
    await tester.pumpAndSettle();
    expect(m.timelineFailed, isFalse);
    expect(cli.calls.where((c) => c.first == 'timeline').skip(before).map((c) => c.last), ['12', '24']);
  });

  test('3.0.143: no projects yet, a clock set back, a reading with a hole, the only lane left is hidden', () {
    final d = TimelineData.parse('tl|100|1000\nT|gamma|G1|200|300|done\nL|gamma|G1|build|900|400\nU|500||12\nU|600|x|\n');
    expect(d.of('T').single.project, 'gamma');
    expect(d.heavySeconds, 0);
    expect(d.limits.map((l) => (l.five, l.week)), [(null, 12.0)]);
    expect(TimelineData.parse('error').loaded, isFalse);
    final f = TimelineFilter({'p:delta', 'k:heavy'});
    expect(f.within(['gamma', 'delta']).hidden, {'p:delta', 'k:heavy'});
    expect(f.within(['delta']).hidden, {'k:heavy'});
    expect(f.within(['delta']).hiddenCount(['delta']), 1);
  });

  test('the time axis: at most eight round marks on the clock, inside the range', () {
    for (final (hours, step) in [(6, 3600), (12, 7200), (24, 10800), (72, 43200), (168, 86400)]) {
      final to = now + 1234;
      final ticks = timeTicks(to - hours * 3600, to);
      expect(ticks.length, lessThanOrEqualTo(8), reason: '$hours h');
      expect(ticks.length, greaterThanOrEqualTo(4), reason: '$hours h');
      expect(ticks.every((t) => t >= to - hours * 3600 && t <= to), isTrue);
      for (var i = 1; i < ticks.length; i++) {
        expect(ticks[i] - ticks[i - 1], step, reason: '$hours h');
      }
      final d = DateTime.fromMillisecondsSinceEpoch(ticks.first * 1000);
      expect((d.hour * 60 + d.minute) % (step ~/ 60), 0, reason: 'on the clock');
    }
    expect(tickText(DateTime(2026, 12, 1, 9, 5).millisecondsSinceEpoch ~/ 1000), '09:05');
    expect(tickText(DateTime(2026, 12, 18).millisecondsSinceEpoch ~/ 1000, days: true), '18.12', reason: 'over a day: midnight is the day');
    expect(tickText(DateTime(2026, 12, 18, 12).millisecondsSinceEpoch ~/ 1000, days: true), '12:00');
    expect(tickText(DateTime(2026, 12, 18).millisecondsSinceEpoch ~/ 1000), '00:00');
  });

  test('a time: the hour today, the weekday within six days before or after, else the date (3.0.121)', () {
    final weekday = RegExp(r'^\S{3} \d\d:\d\d$'), date = RegExp(r'^\d\d\.\d\d \d\d:\d\d$');
    expect(clockText(now - 3 * 86400), matches(weekday));
    expect(clockText(now + 3 * 86400), matches(weekday), reason: 'a reset later this week');
    expect(clockText(now - 10 * 86400), matches(date), reason: 'ten days ago was a weekday before 3.0.121');
    expect(clockText(now + 10 * 86400), matches(date));
  });
}
