// Genel bakış as the Mac app draws it (Overview.swift, OverviewProjects.swift, Tasks.swift's MessagesSheet;
// PLAN-FLUTTER D1b), through the window.
import 'dart:async';

import 'package:flarmony_desktop/src/app.dart';
import 'package:flarmony_desktop/src/cli.dart';
import 'package:flarmony_desktop/src/clock.dart';
import 'package:flarmony_desktop/src/look.dart';
import 'package:flarmony_desktop/src/model.dart';
import 'package:flarmony_desktop/src/overview.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const now = 1796083200 + 8 * 3600; // 2026-12-01 08:00 UTC

Future<Model> open(WidgetTester tester, FakeCli cli, {FakeHost? host}) async {
  final m = fakeModel(cli, host);
  await tester.pumpWidget(FlarmonyApp(model: m, autoStart: false));
  await m.refresh();
  await tester.pumpAndSettle();
  return m;
}

/// gamma and delta (delta second).
String two({List<String> brief = const [], List<String> asks = const []}) =>
    snap(brief: brief, asks: asks).replaceFirst('@@progress gamma', 'P|delta|2|/x/delta|.flarmony-reports|-|-|-|-|-\n@@progress gamma');

Future<void> tapShown(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => Clock.fixedNow = now);
  tearDown(() => Clock.fixedNow = null);

  uiTest('nothing waits: the green card with the calm line', (tester) async {
    await open(tester, FakeCli(snap()));
    expect(find.text('All is well, nothing is waiting on you.'), findsOneWidget);
    expect(find.text('No task running now; tasks start when the reviewers give new work.'), findsOneWidget);
  });

  uiTest('what waits: the count of the urgent ones, one line per project, what belongs to no project with its buttons', (tester) async {
    final held = 'A|gamma|Q7|2026-12-05|G1|open|Later?|w|A) x|A|||||-|${now + 3600}';
    final cli = FakeCli(snap(
      brief: ['att|red|halt|-|-|', 'att|amber|budget|-|tight|', 'att|orange|failing|gamma|3|', 'att|info|selftest|-|-|'],
      asks: [askLine('Q1'), held],
    ));
    final m = await open(tester, cli);
    // halt, budget and failing are urgent (rank ≤ 2); the info is not counted
    expect(find.text('3 things are waiting on you'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('wait-gamma')), matching: find.text('1 question, 1 alert, 1 later')), findsOneWidget);
    // gamma's alert is on its page, not here
    expect(find.byKey(const Key('att-failing/gamma/3')), findsNothing);
    await tapShown(tester, find.byKey(const Key('act-budget-Let all start')));
    expect(cli.calls.where((c) => c.first == 'budget').single, ['budget', 'normal']);
    await tapShown(tester, find.byKey(const Key('act-halt-Resume')));
    expect(cli.count('resume'), 1);
    await tapShown(tester, find.byKey(const Key('wait-gamma')));
    expect(m.tab, 1, reason: 'an alert waits there: its page');
  });

  uiTest("a project's pill says its alerts on hover (3.0.127; the owner, 28 Dec: \"1 uyarı\" and no word of what)", (tester) async {
    await open(tester, FakeCli(snap(brief: ['att|amber|reviewersilent|gamma|5|local'])));
    expect(find.descendant(of: find.byKey(const Key('wait-gamma')), matching: find.text('1 alert')), findsOneWidget);
    final tip = tester.widget<Tooltip>(find.byKey(const Key('wait-tip-gamma')));
    expect(tip.message, startsWith("Open gamma's page\n• Its reviewer has not run for 5 hours although"));
  });

  uiTest('only questions wait in a project: its line opens its questions', (tester) async {
    final m = await open(tester, FakeCli(snap(brief: ['att|orange|asks|gamma|2'], asks: [askLine('Q1'), askLine('Q2')])));
    expect(find.descendant(of: find.byKey(const Key('wait-gamma')), matching: find.text('2 questions')), findsOneWidget);
    await tapShown(tester, find.byKey(const Key('wait-gamma')));
    expect(m.tab, 2);
    expect(m.prefs.asksFilter, 'gamma');
  });

  uiTest("a reviewer that is off: Claude'u aç opens Claude", (tester) async {
    final host = FakeHost();
    await open(tester, FakeCli(snap(brief: ['att|orange|offreviewer|-|-|'])), host: host);
    await tapShown(tester, find.byKey(const Key('act-offreviewer-Open Claude')));
    expect(host.opened.single, host.isMac ? '/Applications/Claude.app' : 'https://claude.ai');
  });

  uiTest('the limits: both windows, the shares, the pilot and its settings', (tester) async {
    final cli = FakeCli(snap(brief: ['pilot|normal|2|-|normal|on|20|5|on']));
    cli.answers['quota'] = CliResult(0, [
      'Q|${now - 100}|${now - 100}|-|max',
      'W|five_hour|42|${now + 3600}',
      'W|seven_day|80|${now + 86400}',
      'K|50|500|3',
      'P|five_hour|gamma|10|20',
      'P|seven_day|gamma|10|4',
      'O|five_hour|5',
    ].join('\n'));
    final m = await open(tester, cli);
    await m.refreshUsage();
    await tester.pumpAndSettle();
    expect(find.text('Max'), findsOneWidget, reason: 'the plan, capitalized');
    expect(find.descendant(of: find.byKey(const Key('limit-five_hour')), matching: find.text('42%')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('limit-seven_day')), matching: find.text('80%')), findsOneWidget);
    expect(find.text('gamma  5 h ≈20% · week ≈4%'), findsOneWidget);
    expect(find.text('Other  5 h ≈5%'), findsOneWidget);
    expect(find.textContaining('Pilot on: the limits are fine'), findsOneWidget);
    await tapShown(tester, find.byKey(const Key('quota-read')));
    expect(cli.calls.any((c) => c.join(' ') == 'quota --refresh --records'), isTrue);
    await tapShown(tester, find.byKey(const Key('pilot-settings')));
    expect(find.text('Slow new work down near the limit'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pilot-week')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'pilot').single, ['pilot', 'week', 'off']);
  });

  uiTest('the limits with an old token: an estimate, said calmly; another failure still in orange (3.0.128)', (tester) async {
    CliResult quota(String error) => CliResult(0, [
          'Q|${now - 30000}|${now - 100}|$error|max',
          'W|five_hour|0|${now - 3600}',
          'W|seven_day|1|${now + 86400}',
          'E|five_hour|15.9|rolling|$now',
          'E|seven_day|1.1|since-reading|$now',
        ].join('\n'));
    final cli = FakeCli(snap());
    cli.answers['quota'] = quota('login-expired');
    final m = await open(tester, cli);
    await m.refreshUsage();
    await tester.pumpAndSettle();
    final calm = find.text('local estimate · read at the next Claude Code run');
    expect(calm, findsNWidgets(2));
    expect(tester.widget<Text>(calm.first).style!.color, Look.secondary(tester.element(calm.first)));
    expect(find.text('local estimate · the limit cannot be read'), findsNothing);
    cli.answers['quota'] = quota('network');
    await m.refreshUsage();
    await tester.pumpAndSettle();
    final broken = find.text('local estimate · the limit cannot be read');
    expect(broken, findsNWidgets(2));
    expect(tester.widget<Text>(broken.first).style!.color, Look.orange(tester.element(broken.first)));
  });

  uiTest('the limits before a reading: what it says instead of numbers', (tester) async {
    await open(tester, FakeCli(snap()));
    expect(find.byKey(const Key('limit-five_hour')), findsNothing);
    expect(find.byKey(const Key('limits')), findsOneWidget);
  });

  uiTest("a project's card: its state's buttons, the ⋯ menu, a stop asked first", (tester) async {
    final cli = FakeCli(snap(brief: ['st|gamma|working|G3||', 'run|gamma|running|123|60|/x/run.log', 'm|gamma|headless']));
    await open(tester, cli);
    expect(find.descendant(of: find.byKey(const Key('chips-gamma')), matching: find.text('In the background')), findsOneWidget);
    await tapShown(tester, find.byKey(const Key('do-gamma-stop')));
    expect(find.text('Stop the run of gamma?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('stop-cancel')));
    await tester.pumpAndSettle();
    expect(cli.count('stop'), 0);
    await tapShown(tester, find.byKey(const Key('more-gamma')));
    expect(find.text('Start now'), findsNothing, reason: 'it is running');
    await tester.tap(find.text('Stop the run…'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('stop-yes')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'stop').single, ['stop', 'gamma']);
    expect(find.textContaining('the run is being stopped'), findsOneWidget, reason: 'told to stop, not ended yet (3.0.146)');
  });

  uiTest('a failing project: open the log, try again', (tester) async {
    final cli = FakeCli(snap(brief: ['st|gamma|failing|3||', 'run|gamma|ended|rc=1|60|/x/run.log']));
    await open(tester, cli);
    await tapShown(tester, find.byKey(const Key('do-gamma-log')));
    expect(cli.calls.where((c) => c.first == 'term').single, ['term', 'log', '/x/run.log']);
    await tapShown(tester, find.byKey(const Key('do-gamma-retry')));
    expect(cli.calls.where((c) => c.first == 'dispatch').single, ['dispatch', '--now', 'gamma']);
  });

  uiTest('a right click moves a card in the order', (tester) async {
    final m = await open(tester, FakeCli(two()));
    expect(m.projects.map((p) => p.name).toList(), ['gamma', 'delta']);
    await tester.ensureVisible(find.byKey(const Key('card-delta')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('card-delta')), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to the top'));
    await tester.pumpAndSettle();
    expect(m.projects.map((p) => p.name).toList(), ['delta', 'gamma']);
    expect(m.prefs.projectOrder, ['delta', 'gamma']);
  });

  uiTest("Reviewer'a yaz: the messages, a quick question, Send", (tester) async {
    final cli = FakeCli(snap(brief: [
      'msg|gamma|M1|12:00|answered|Where are we?|All good.',
      'msg|gamma|M2|13:00|open|And the tests?|',
      'fire|gamma|0|0||0',
    ]));
    cli.answers['msg'] = const CliResult(0, 'ADDED|M3\nNOT-SET|');
    await open(tester, cli);
    expect(find.text('Write to the reviewer (1)'), findsOneWidget, reason: 'one not answered yet');
    await tapShown(tester, find.byKey(const Key('write-gamma')));
    expect(find.text('All good.'), findsOneWidget);
    expect(find.text('M2 · 13:00 · sent'), findsOneWidget);
    expect(find.textContaining('is a task tied to this Mac'), findsOneWidget, reason: 'no instant start');
    await tester.tap(find.byKey(const Key('msg-status')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reviewer-send')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'msg').single, ['msg', 'add', 'gamma', 'Where are we?']);
    expect(find.text("Sent. It is answered in the reviewer's next run (within 1 hour by day, 2 hours at night)."), findsOneWidget);
    await tester.tap(find.byKey(const Key('messages-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('messages')), findsNothing);
  });

  uiTest('what is written while a message is being sent is the next one (3.0.146)', (tester) async {
    final cli = FakeCli(snap(brief: ['fire|gamma|1|0||0|local']));
    cli.answers['msg'] = const CliResult(0, 'ADDED|M1\nFIRED|local\n');
    final sent = Completer<void>();
    cli.waits['msg'] = sent.future;
    await open(tester, cli);
    await tapShown(tester, find.byKey(const Key('write-gamma')));
    await tester.enterText(find.byKey(const Key('reviewer-message')), 'the first one');
    await tester.pump();
    await tester.tap(find.byKey(const Key('reviewer-send')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('reviewer-message')), 'the next one');
    await tester.pump();
    sent.complete();
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'msg').single, ['msg', 'add', 'gamma', 'the first one']);
    expect(tester.widget<TextField>(find.byKey(const Key('reviewer-message'))).controller!.text, 'the next one');
  });

  uiTest("Reviewer'a yaz with a reviewer on this machine: it starts at once, no trigger to remove (3.0.125)", (tester) async {
    final cli = FakeCli(snap(brief: ['msg|gamma|M1|12:00|answered|Where are we?|All good.', 'fire|gamma|1|0||0|local']));
    cli.answers['msg'] = const CliResult(0, 'ADDED|M2\nFIRED|local\n');
    await open(tester, cli);
    await tapShown(tester, find.byKey(const Key('write-gamma')));
    expect(find.text('The reviewer runs on this computer: it starts at once when you send a message.'), findsNothing, reason: 'macOS words');
    expect(find.text('The reviewer runs on this Mac: it starts at once when you send a message.'), findsOneWidget);
    expect(find.byKey(const Key('fire-remove')), findsNothing, reason: 'nothing to remove on this machine');
    await tester.tap(find.byKey(const Key('msg-status')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reviewer-send')));
    await tester.pumpAndSettle();
    expect(find.text('Sent. The reviewer started now; it answers here within a few minutes.'), findsOneWidget);
    cli.answers['msg'] = const CliResult(0, 'ADDED|M3\nFIRED|local-next\n');
    await tester.tap(find.byKey(const Key('msg-status')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reviewer-send')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sent. The reviewer could not start now (a limit, the network or a halt)'), findsOneWidget);
  });

  uiTest('the heavy steps: who has the lock, who waits, what was left on, the waiting this week', (tester) async {
    await open(tester, FakeCli(two(brief: [
      'lock|HELD|gamma|G3|build|300|10|-',
      'q|1|delta|D2|test|2|waiting|120|1',
      'r|gamma|emulator|10:00|12:00|1|',
      'w|3600|7200|1',
    ])));
    expect(find.text('gamma · G3 · build'), findsOneWidget);
    expect(find.text('· 5 min'), findsOneWidget);
    expect(find.text('delta · D2 · test'), findsOneWidget);
    expect(find.text('· waiting 2 min · moved ahead after a long wait'), findsOneWidget);
    expect(find.text('Left on: gamma · emulator · until 12:00 · overdue'), findsOneWidget);
    expect(find.text('Waiting for heavy steps: this week 1 h 0 min · last week 2 h 0 min · the Mac mini criterion is met'), findsOneWidget);
  });

  uiTest('Flarmony cannot be read: the red card on the overview', (tester) async {
    final cli = FakeCli(snap())..snapshotCode = 1;
    cli.answers['brief'] = const CliResult(1, 'flarmony: broken');
    await open(tester, cli);
    expect(find.byKey(const Key('read-error')), findsOneWidget);
    expect(find.text('Could not read Flarmony: flarmony: broken'), findsOneWidget);
  });

  uiTest('the note at the bottom is as high as its words, at most five lines (3.0.130)', (tester) async {
    final m = await open(tester, FakeCli(snap()));
    Future<double> high(String text) async {
      m.notify(text, error: true); // an error stays until closed
      await tester.pumpAndSettle();
      return tester.getSize(find.byKey(const Key('message'))).height;
    }

    final one = await high('short');
    final two = await high('one\ntwo');
    final five = await high('1\n2\n3\n4\n5');
    final line = two - one;
    expect(line, greaterThan(10));
    expect(line, lessThan(30));
    expect(five, moreOrLessEquals(one + 4 * line, epsilon: 1));
    expect(await high('1\n2\n3\n4\n5\n6\n7\n8'), five);
    m.clearMessage();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('message')), findsNothing);
  });

  uiTest("the week's numbers: a read that failed keeps the ones before it and says so (3.0.139)", (tester) async {
    final cli = FakeCli(snap());
    final m = await open(tester, cli);
    cli.answers['score'] = const CliResult(1, 'flarmony: broken');
    await m.refreshUsage();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('week')), findsOneWidget, reason: 'nothing read yet: the card says that, it does not stay away');
    expect(find.textContaining('could not be read now'), findsOneWidget);
    cli.answers['score'] = const CliResult(0, 'S|gamma|5|6|83|4|1|80|0|1|2.5|3|0|0|9|1|4|2|1|3|1|1|0|0\n');
    await m.refreshUsage();
    await tester.pumpAndSettle();
    expect(find.text('5/6'), findsOneWidget);
    expect(find.byKey(const Key('week-failed')), findsNothing);
    cli.answers['score'] = const CliResult(1, 'flarmony: broken');
    await m.refreshUsage();
    await tester.pumpAndSettle();
    expect(find.text('5/6'), findsOneWidget);
    expect(find.text('The last read failed: the numbers are from the one before.'), findsOneWidget);
  });

  test("capitalized: Swift's", () {
    expect(capitalized('max'), 'Max');
    expect(capitalized('PRO plan'), 'Pro Plan');
    expect(capitalized(''), '');
  });
}
