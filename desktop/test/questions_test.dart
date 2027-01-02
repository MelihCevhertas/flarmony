// The questions page as the Mac app draws it (Asks.swift `AsksTab`, `HeldAskRow`, `AskCard`; PLAN-FLUTTER D2a): the
// project tabs, the groups under "Hepsi", the week's flow, the sections of the held and the answered questions, the
// question the overview opened, an answer in one line.
import 'package:flarmony_desktop/src/app.dart';
import 'package:flarmony_desktop/src/cli.dart';
import 'package:flarmony_desktop/src/clock.dart';
import 'package:flarmony_desktop/src/look.dart';
import 'package:flarmony_desktop/src/model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const now = 1796083200 + 8 * 3600; // 2026-12-01 08:00 UTC

/// gamma's snapshot with a second project, delta.
String two({List<String> asks = const []}) =>
    snap(asks: asks).replaceFirst('@@progress gamma', 'P|delta|1|/x/delta|.flarmony-reports|-|-|-|-|-\n@@progress gamma');

const held = 'A|gamma|Q3|2026-12-05|G1|open|Later?|why|A) yes B) no|A||||||${now + 3600}';
const replied = 'A|gamma|Q4|2026-12-05|G1|replied|Done?|why|A) x B) y|A|B) y||||1796000000|';

Future<Model> asks(WidgetTester tester, FakeCli cli, {String filter = '*', String focus = ''}) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final m = fakeModel(cli);
  await tester.pumpWidget(FlarmonyApp(model: m, autoStart: false));
  await m.refresh();
  await m.refreshUsage();
  await tester.pumpAndSettle();
  m.openAsks(filter, focus);
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 300)); // the focus waits 200 ms, then scrolls
  await tester.pumpAndSettle();
  return m;
}

void main() {
  setUp(() => Clock.fixedNow = now);
  tearDown(() => Clock.fixedNow = null);

  uiTest('the tabs: Hepsi and each project with its open questions; under Hepsi one group a project', (tester) async {
    final m = await asks(tester, FakeCli(two(asks: [askLine('Q1'), askLine('Q2'), askLine('Q5', project: 'delta')])));
    for (final k in ['asks-all', 'asks-gamma', 'asks-delta', 'asks-group-gamma', 'asks-group-delta']) {
      expect(find.byKey(Key(k)), findsOneWidget, reason: k);
    }
    expect(find.descendant(of: find.byKey(const Key('asks-group-gamma')), matching: find.text('2 questions')), findsOneWidget);
    await tester.tap(find.byKey(const Key('asks-only-delta')));
    await tester.pumpAndSettle();
    expect(m.prefs.asksFilter, 'delta');
    expect(find.byKey(const Key('asks-group-gamma')), findsNothing, reason: 'one project: no groups');
    expect(find.byKey(const Key('ask-delta/Q5')), findsOneWidget);
    expect(find.byKey(const Key('ask-gamma/Q1')), findsNothing);
    await tester.tap(find.byKey(const Key('asks-all')));
    await tester.pumpAndSettle();
    expect(m.prefs.asksFilter, '*');
  });

  uiTest('one project with questions: no tabs; a filter on a project with none falls back to all', (tester) async {
    await asks(tester, FakeCli(two(asks: [askLine('Q1')])), filter: 'delta');
    expect(find.byKey(const Key('asks-all')), findsNothing);
    expect(find.byKey(const Key('ask-gamma/Q1')), findsOneWidget);
  });

  uiTest('no open question: the green card', (tester) async {
    await asks(tester, FakeCli(snap()));
    expect(find.byKey(const Key('asks-none')), findsOneWidget);
    expect(find.textContaining('No open question. Questions come to you at the question hours;'), findsOneWidget);
  });

  uiTest("the held and the answered ones are in their own sections, closed; the week's flow above", (tester) async {
    final cli = FakeCli(snap(asks: [askLine('Q1'), held, replied]));
    cli.answers['stats'] = const CliResult(0, 'F|gamma|5|4|1|0|190|1|60\n');
    await asks(tester, cli, filter: 'gamma');
    expect(find.textContaining('Last 7 days: 5 came · 4 answered by you'), findsOneWidget);
    expect(find.byKey(const Key('held-gamma/Q3')), findsNothing);
    expect(find.textContaining('Coming later (1)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('asks-held')).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('held-gamma/Q3')), findsOneWidget);
    expect(find.textContaining('comes at'), findsOneWidget);
    await tester.tap(find.textContaining('Answered, waiting to be handled (1)'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ask-gamma/Q4')), findsOneWidget);
    expect(find.text('Answered · to be handled'), findsOneWidget);
    expect(find.text('Your answer: B) y'), findsOneWidget);
  });

  uiTest('the question the overview opened: a held one opens its section and is outlined (3.0.35, 3.0.36)', (tester) async {
    final m = await asks(tester, FakeCli(snap(asks: [askLine('Q1'), held])), filter: 'gamma', focus: 'gamma/Q3');
    expect(find.byKey(const Key('held-gamma/Q3')), findsOneWidget, reason: 'its section opened');
    final card = tester.widget<FlCard>(find.descendant(of: find.byKey(const Key('held-gamma/Q3')), matching: find.byType(FlCard)));
    expect(card.tint, Look.amber);
    final other = tester.widget<FlCard>(find.descendant(of: find.byKey(const Key('ask-gamma/Q1')), matching: find.byType(FlCard)));
    expect(other.tint == Look.amber, isFalse);
    m.tab = 0;
    await tester.pumpAndSettle();
    expect(m.prefs.asksFocus, '', reason: 'leaving the page forgets it');
  });

  uiTest('an answer goes in one line; options with no letters are shown as they are', (tester) async {
    final cli = FakeCli(snap(asks: [askLine('Q1'), askLine('Q2', options: 'yes or no')]));
    await asks(tester, cli, filter: 'gamma');
    expect(find.text('Options: yes or no'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('answer-gamma/Q2')), 'yes\nbut later');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('send-gamma/Q2')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'asks').single, ['asks', 'answer', 'gamma', 'Q2', 'yes but later']);
  });

  uiTest('3.0.143: what is written stays while its card is away; the box waits while the answer is sent', (tester) async {
    final cli = FakeCli(two(asks: [askLine('Q1'), askLine('Q5', project: 'delta'), held]).replaceFirst('@@flarmony 0', '@@flarmony 3.0.143'));
    final m = await asks(tester, cli);
    TextEditingController box(String id) => tester.widget<TextField>(find.byKey(Key('answer-$id'))).controller!;
    await tester.enterText(find.byKey(const Key('answer-gamma/Q1')), 'half a sentence');
    await tester.tap(find.byKey(const Key('asks-delta')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('answer-gamma/Q1')), findsNothing);
    await tester.tap(find.byKey(const Key('asks-all')));
    await tester.pumpAndSettle();
    expect(box('gamma/Q1').text, 'half a sentence');
    // a held question comes while its answer is being written: another card, the same words
    await tester.tap(find.byKey(const Key('asks-held')).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('answer-gamma/Q3')));
    await tester.enterText(find.byKey(const Key('answer-gamma/Q3')), 'yes, but');
    cli.snapshot = two(asks: [askLine('Q1'), askLine('Q3')]).replaceFirst('@@flarmony 0', '@@flarmony 3.0.143');
    await m.refresh();
    await tester.pumpAndSettle();
    expect(box('gamma/Q3').text, 'yes, but');
    // answered elsewhere meanwhile: the command refuses, the words stay
    cli.answers['asks answer'] = const CliResult(2, 'flarmony: Q1 changed meanwhile');
    await tester.ensureVisible(find.byKey(const Key('send-gamma/Q1')));
    await tester.tap(find.byKey(const Key('send-gamma/Q1')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'asks').single, ['asks', 'answer', '--was', 'open', 'gamma', 'Q1', 'half a sentence']);
    expect(box('gamma/Q1').text, 'half a sentence');
    cli.answers.remove('asks answer');
    await tester.tap(find.byKey(const Key('send-gamma/Q1')));
    await tester.pumpAndSettle();
    expect(box('gamma/Q1').text, '');
    expect(m.drafts, {'gamma/Q3': 'yes, but'});
  });

  uiTest('3.0.143: two questions with one number have a card each; a pipe in an option stays one', (tester) async {
    final m = await asks(tester, FakeCli(snap(asks: [askLine('Q1', options: 'A) read¦write B) read'), askLine('Q1', question: 'Another one?')])), filter: 'gamma');
    expect(find.byKey(const Key('ask-gamma/Q1')), findsOneWidget);
    expect(find.byKey(const Key('ask-gamma/Q1#2')), findsOneWidget);
    await tester.tap(find.byKey(const Key('option-gamma/Q1-A')));
    await tester.pumpAndSettle();
    expect(m.drafts['gamma/Q1'], 'A) read|write');
  });

  uiTest('3.0.146: an answer that is changed names the one the card shows', (tester) async {
    final cli = FakeCli(snap(asks: [askLine('Q1'), replied]).replaceFirst('@@flarmony 0', '@@flarmony 3.0.146'));
    await asks(tester, cli, filter: 'gamma');
    await tester.tap(find.textContaining('Answered, waiting to be handled (1)'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('answer-gamma/Q4')));
    await tester.enterText(find.byKey(const Key('answer-gamma/Q4')), 'A) x');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('send-gamma/Q4')));
    await tester.tap(find.byKey(const Key('send-gamma/Q4')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'asks').single, ['asks', 'answer', '--was', 'replied', '--over', 'B) y', 'gamma', 'Q4', 'A) x']);
  });

  uiTest('3.0.143: an answer nobody owns asks who decided; a file that cannot be read keeps its questions', (tester) async {
    final cli = FakeCli(snap(brief: ['att|orange|untracked|gamma|Q4|codex|Done?|B) y'], asks: [askLine('Q1'), replied]));
    final m = await asks(tester, cli, filter: 'gamma');
    await tester.tap(find.textContaining('Answered, waiting to be handled (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Who decided?'), findsOneWidget);
    expect(find.text('Answer as written: B) y'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('mine-gamma/Q4')));
    await tester.tap(find.byKey(const Key('mine-gamma/Q4')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'asks').single, ['asks', 'confirm', 'gamma', 'Q4']);
    cli.snapshot = snap(asks: ['E|gamma|unreadable']);
    await m.refresh();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('asks-unread')), findsOneWidget);
    expect(find.byKey(const Key('ask-gamma/Q1')), findsOneWidget);
    expect(find.byKey(const Key('asks-none')), findsNothing);
  });

  uiTest('the light look: the options and the answer box stand out from the white card', (tester) async {
    final m = await asks(tester, FakeCli(snap(asks: [askLine('Q1')])), filter: 'gamma');
    m.setAppearance('light');
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byKey(const Key('answer-gamma/Q1')));
    final edge = field.decoration!.enabledBorder! as OutlineInputBorder;
    expect(edge.borderSide.style, BorderStyle.solid);
    expect(field.maxLines, 10);
    final option = tester.widget<Container>(
        find.ancestor(of: find.byKey(const Key('option-gamma/Q1-A')), matching: find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration)).first);
    expect((option.decoration! as BoxDecoration).border, isNotNull);
  });
}
