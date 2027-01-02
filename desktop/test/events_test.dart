// The events page as the Mac app draws it (Events.swift `HumanEvent`, `EventsTab`, `LessonsBox`; PLAN-FLUTTER D2b):
// every line in words, the filter by project, the checks hidden unless asked for, the lessons box with its ceiling
// (3.0.110).
import 'package:flarmony_desktop/src/app.dart';
import 'package:flarmony_desktop/src/cli.dart';
import 'package:flarmony_desktop/src/clock.dart';
import 'package:flarmony_desktop/src/event_words.dart';
import 'package:flarmony_desktop/src/events.dart';
import 'package:flarmony_desktop/src/model.dart';
import 'package:flarmony_desktop/src/records.dart';
import 'package:flarmony_desktop/src/words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const now = 1796083200 + 8 * 3600;

HumanEvent word(String line) => HumanEvent.from(EventItem(0, '', line));

/// gamma and delta, and these events (oldest first, as events.log has them).
String withEvents(List<String> lines) => snap()
    .replaceFirst('@@progress gamma', 'P|delta|1|/x/delta|.flarmony-reports|-|-|-|-|-\n@@progress gamma')
    .replaceFirst('@@events', ['@@events', for (final l in lines) 'e|12-01 10:00|$l'].join('\n'));

Future<Model> events(WidgetTester tester, FakeCli cli) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final m = fakeModel(cli);
  await tester.pumpWidget(FlarmonyApp(model: m, autoStart: false));
  await m.refresh();
  await m.refreshUsage();
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('page-3')));
  await tester.pumpAndSettle();
  return m;
}

void main() {
  setUp(() {
    Clock.fixedNow = now;
    Lang.pick = 'en';
  });
  tearDown(() {
    Clock.fixedNow = null;
    Lang.pick = null;
  });

  test("Codex's limits are the owner's: what waits says how much is used (3.0.142)", () {
    final audit = word('AUDIT-WAIT project=gamma task=L1 auditor=codex reason=room five=10 week=86 until=1796100000');
    expect(audit.text, 'The Codex audit waits: what is left of its limit is yours (10% of the 5 hours used, 86% of the week used)');
    expect(audit.tone, Tone.calm);
    final read = word('APPRAISE-WAIT id=x project=gamma reason=room five=- week=- until=1796100000');
    expect(read.text, 'The Codex reading waits: what is left of its limit is yours (it does not say how much)');
    Lang.pick = 'tr';
    expect(word('APPRAISE-WAIT id=x reason=room five=100 week=- until=1').text, 'Codex okuması bekliyor: limitinin kalanı sana ayrıldı (5 saatliğin %100 dolu)');
  });

  test("the app's own update: installed for the first time, not to be had yet, failed (3.0.137)", () {
    expect(word('APP-UPDATE-START id=x version=3.0.137 sha=a from=- from_sha=-').text, 'the app is being installed: 3.0.137');
    expect(word('APP-UPDATE-START id=x version=3.0.137 sha=a from=3.0.136 from_sha=b').text, 'the app is being updated to 3.0.137 (it was 3.0.136)');
    final later = word('APP-UPDATE-FAILED id=x rc=3 reason=not-on-the-release-yet version=3.0.137');
    expect(later.text, 'the app at 3.0.137 could not be downloaded yet; tried again in half an hour');
    expect(later.tone, Tone.calm);
    final failed = word('APP-UPDATE-FAILED id=x rc=1 reason=error:');
    expect(failed.text.contains('flarmony app') && failed.tone == Tone.warn, isTrue);
  });

  test('a line in words, its project, its icon and its tone', () {
    final r = word('RUN-END project=qrdump run=x rc=0 took=749');
    expect(r.text, 'run ended fine (12 min)');
    expect(r.project, 'qrdump');
    expect(r.icon, 'stop.fill');
    expect(word('RUN-END project=q rc=1 took=5').tone, Tone.warn);
    final s = word('QUEUE-HELD project=p after=T1 reason=secret q=Q4');
    expect(s.text.contains('a secret') && s.text.contains('Q4') && s.tone == Tone.bad, isTrue);
    final a = word('ATTENTION level=red project=p kind=secret value=Q4');
    expect(a.text.startsWith('attention: ') && a.tone == Tone.bad, isTrue);
    expect(word('WAITING project=p step=build').text, 'waiting for a heavy step: build', reason: 'one case, two events');
    expect(word('APPRAISE-END project=p score=81 high=7').text, 'Codex gave p 81/100, 7/9 criteria at 85+');
    expect(word('SECOND-END project=p task=T2 verdict=ok motor=claude').text, 'Claude Code saw no problem in T2');
    final raw = word('SOMETHING-NEW project=p x=1');
    expect((raw.text, raw.icon, raw.tone), ('SOMETHING-NEW project=p x=1', 'circle', Tone.off), reason: 'no words: as it is');
  });

  uiTest('the newest on top; the checks hidden until asked for; one project only', (tester) async {
    final cli = FakeCli(withEvents(['RUN-START project=gamma', 'TICK project=gamma', 'TASK-DONE project=delta task=D1 status=done took=60']));
    await events(tester, cli);
    expect(find.text('D1 done (1 min)'), findsOneWidget);
    expect(find.text('background run started'), findsOneWidget);
    expect(find.text('check'), findsNothing, reason: 'TICK hidden');
    expect(tester.getTopLeft(find.text('D1 done (1 min)')).dy, lessThan(tester.getTopLeft(find.text('background run started')).dy));
    await tester.tap(find.byKey(const Key('events-ticks')));
    await tester.pumpAndSettle();
    expect(find.text('check'), findsOneWidget);
    await tester.tap(find.byKey(const Key('events-project')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('delta').last);
    await tester.pumpAndSettle();
    expect(find.text('D1 done (1 min)'), findsOneWidget);
    expect(find.text('background run started'), findsNothing);
  });

  uiTest("Flarmony's own events: the project column says Flarmony (3.0.121)", (tester) async {
    await events(tester, FakeCli(withEvents(['DEPLOY sha=abc from=def version=3.0.121 selftest=x', 'RUN-START project=gamma'])));
    final own = find.ancestor(of: find.text('Flarmony 3.0.121 went live'), matching: find.byType(EventRow));
    expect(find.descendant(of: own, matching: find.text('Flarmony')), findsOneWidget);
    final run = find.ancestor(of: find.text('background run started'), matching: find.byType(EventRow));
    expect(find.descendant(of: run, matching: find.text('gamma')), findsOneWidget);
    expect(find.descendant(of: run, matching: find.text('Flarmony')), findsNothing);
  });

  uiTest('Watch in Terminal: the live status or the event log', (tester) async {
    final cli = FakeCli(withEvents(const []));
    await events(tester, cli);
    await tester.tap(find.byKey(const Key('events-term')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Event log'));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'term').single, ['term', 'events']);
  });

  uiTest('the lessons box: closed, up to four without scrolling, more in 220 points; Add writes one (3.0.110)', (tester) async {
    final cli = FakeCli(withEvents(const []));
    cli.answers['lessons'] = CliResult(0, [for (var i = 1; i <= 3; i++) 'L|gamma|${now - i * 3600}|lesson $i'].join('\n'));
    final m = await events(tester, cli);
    expect(find.text('Lessons across projects (3)'), findsOneWidget);
    expect(find.text('lesson 1'), findsNothing, reason: 'closed');
    await tester.tap(find.text('Lessons across projects (3)'));
    await tester.pumpAndSettle();
    expect(find.text('lesson 1'), findsOneWidget);
    expect(find.byKey(const Key('lessons-scroll')), findsNothing);
    cli.answers['lessons'] = CliResult(0, [for (var i = 1; i <= 9; i++) 'L|gamma|${now - i * 3600}|lesson $i'].join('\n'));
    await m.refreshUsage();
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const Key('lessons-scroll'))).height, 220);
    expect(find.byKey(const Key('lesson-add')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('lesson-text')), 'run flutter clean first');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lesson-add')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'lessons' && c[1] == 'add').single, ['lessons', 'add', 'gamma', 'run flutter clean first']);
    String box() => tester.widget<TextField>(find.byKey(const Key('lesson-text'))).controller!.text;
    expect(box(), '');
    // one that could not be saved stays, and so does one being written while another page is open (3.0.146)
    await tester.pump(const Duration(seconds: 6)); // the note of the saved one goes by itself
    await tester.pumpAndSettle();
    cli.answers['lessons add'] = const CliResult(2, 'flarmony: the lesson could not be written');
    await tester.enterText(find.byKey(const Key('lesson-text')), 'never push on a Friday');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lesson-add')));
    await tester.pumpAndSettle();
    expect(box(), 'never push on a Friday');
    m.notify(''); // an error stays until it is closed
    await tester.tap(find.byKey(const Key('page-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('page-3')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lessons across projects (9)'));
    await tester.pumpAndSettle();
    expect(box(), 'never push on a Friday');
  });
}
