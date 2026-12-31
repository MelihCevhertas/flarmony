// The owner's rules (the Mac app's UIDEC list) on the Flutter app, through its window.
import 'dart:io';

import 'package:flarmony_desktop/src/app.dart';
import 'package:flarmony_desktop/src/cli.dart';
import 'package:flarmony_desktop/src/clock.dart';
import 'package:flarmony_desktop/src/model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

final q1 = askLine('Q1');
final q2 = askLine('Q2', risk: 'high', question: 'Ship it?', options: 'A) yes B) not yet');

Future<Model> open(WidgetTester tester, FakeCli cli, {FakeHost? host}) async {
  final m = fakeModel(cli, host);
  await tester.pumpWidget(FlarmonyApp(model: m, autoStart: false));
  await m.refresh();
  await tester.pumpAndSettle();
  return m;
}

void main() {
  // 08:00 in Flarmony's zone (UTC here): before the question hour, so no morning reminder unless a test wants one
  setUp(() => Clock.fixedNow = 1796083200 + 8 * 3600); // 2026-12-01 08:00 UTC
  tearDown(() => Clock.fixedNow = null);

  uiTest('an option fills the box and sends nothing; Send sends', (tester) async {
    final cli = FakeCli(snap(asks: [q1]));
    await open(tester, cli);
    await tester.tap(find.byKey(const Key('page-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('option-gamma/Q1-B')));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byKey(const Key('answer-gamma/Q1')));
    expect(field.controller!.text, 'B) 59 TL');
    expect(cli.count('asks'), 0);
    await tester.tap(find.byKey(const Key('send-gamma/Q1')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'asks').single, ['asks', 'answer', 'gamma', 'Q1', 'B) 59 TL']);
  });

  uiTest('a question that comes in does not change the page; a high-risk one shows a notice and a beep (3.0.63)', (tester) async {
    final cli = FakeCli(snap(asks: [q1]));
    final host = FakeHost();
    final m = await open(tester, cli, host: host);
    expect(m.tab, 0);
    expect(find.byKey(const Key('notice')), findsNothing, reason: 'before the question hour: no morning reminder');
    cli.snapshot = snap(asks: [q1, q2]);
    await m.refresh();
    await tester.pumpAndSettle();
    expect(m.tab, 0);
    expect(find.byKey(const Key('notice')), findsOneWidget);
    expect(find.text('Urgent question · gamma Q2'), findsOneWidget);
    expect(host.beeps, 1);
    await tester.tap(find.byKey(const Key('notice-go')));
    await tester.pumpAndSettle();
    expect(m.tab, 2, reason: 'the owner went to it');
    expect(find.byKey(const Key('notice')), findsNothing);
  });

  uiTest('the morning reminder: once a day from the question hour, over the page (3.0.63)', (tester) async {
    Clock.fixedNow = 1796083200 + 11 * 3600;
    final cli = FakeCli(snap(asks: [q1]));
    final m = await open(tester, cli);
    expect(m.tab, 0);
    expect(find.text('1 open question is waiting for you'), findsOneWidget);
    await tester.tap(find.byKey(const Key('notice-close')));
    await tester.pumpAndSettle();
    await m.refresh();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('notice')), findsNothing, reason: 'once a day');
  });

  uiTest("Cevapla on a project opens that project's questions (the owner, 29 Nov)", (tester) async {
    final cli = FakeCli(snap(asks: [q1]));
    final m = await open(tester, cli);
    await tester.ensureVisible(find.byKey(const Key('answer-gamma')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('answer-gamma')));
    await tester.pumpAndSettle();
    expect(m.tab, 2);
    expect(m.prefs.asksFilter, 'gamma');
    expect(find.byKey(const Key('answer-gamma/Q1')), findsOneWidget);
  });

  uiTest('the sidebar: "Ekle" as a word, the weekly audit its own page (26 and 30 Nov)', (tester) async {
    await open(tester, FakeCli(snap()));
    expect(find.descendant(of: find.byKey(const Key('add-project')), matching: find.text('Add')), findsOneWidget);
    expect(find.text('Audit'), findsOneWidget, reason: 'its own page, "Audit" since 3.0.99 (no weekly auditor)');
    for (final t in [0, 4, 2, 3, 6, 5]) {
      expect(find.byKey(Key('page-$t')), findsOneWidget, reason: 'the six pages of the Mac app, in its order');
    }
  });

  uiTest('the shortcuts: ⌘/Ctrl 1–4 and comma switch the page (Window.swift ShortcutKeys)', (tester) async {
    final m = await open(tester, FakeCli(snap()));
    final mod = Platform.isMacOS ? LogicalKeyboardKey.meta : LogicalKeyboardKey.control;
    for (final (key, tab) in [(LogicalKeyboardKey.digit3, 2), (LogicalKeyboardKey.digit2, 4), (LogicalKeyboardKey.comma, 5), (LogicalKeyboardKey.digit1, 0)]) {
      await tester.sendKeyDownEvent(mod);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(mod);
      await tester.pumpAndSettle();
      expect(m.tab, tab);
    }
  });

  uiTest('Hepsini durdur asks first, with its three choices (Window.swift SidebarFooter)', (tester) async {
    final cli = FakeCli(snap());
    final m = await open(tester, cli);
    await tester.tap(find.byKey(const Key('halt')));
    await tester.pumpAndSettle();
    expect(cli.count('halt'), 0, reason: 'asked first');
    await tester.tap(find.byKey(const Key('halt-new')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'halt').single, ['halt', '--keep-running']);
    cli.snapshot = snap(brief: ['att|red|halt|-|-|']);
    await m.refresh();
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('halt')), matching: find.text('Resume')), findsOneWidget);
    await tester.tap(find.byKey(const Key('halt')));
    await tester.pumpAndSettle();
    expect(cli.count('resume'), 1, reason: 'stopped: the same place resumes, without a question');
  });

  uiTest('Hepsini durdur: a run that could not be stopped at that moment is named, not "all stopped" (3.0.140)', (tester) async {
    const out = 'HALTED: no new task starts; 1 running run(s) stopped; not stopped yet, the next dispatch stops it (2 minutes at most): gamma (flarmony resume goes on)\n';
    expect(haltLeft(out), 'gamma');
    expect(haltLeft('HALTED: no new task starts; 2 running run(s) stopped (flarmony resume goes on)'), '');
    final cli = FakeCli(snap())..answers['halt'] = const CliResult(0, out);
    final m = await open(tester, cli);
    await tester.tap(find.byKey(const Key('halt')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('halt-all')));
    await tester.pumpAndSettle();
    expect(m.message, 'No new task starts. Not stopped yet: gamma; stopped within 2 minutes.');
    expect(m.messageError, isTrue);
  });

  uiTest('what waits on the owner: one line per project (30 Nov)', (tester) async {
    await open(tester, FakeCli(snap(brief: ['att|red|gate|gamma|G9', 'att|orange|asks|gamma|1'], asks: [q1])));
    // one pill for gamma, its question and its alert together (3.0.112: as on the Mac)
    final lines = find.descendant(of: find.byKey(const Key('wait-lines')), matching: find.byKey(const Key('wait-gamma')));
    expect(lines, findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('wait-gamma')), matching: find.text('1 question, 1 alert')), findsOneWidget);
  });

  uiTest('the questions header stays above the list', (tester) async {
    await open(tester, FakeCli(snap(asks: [q1, q2])));
    await tester.tap(find.byKey(const Key('page-2')));
    await tester.pumpAndSettle();
    final header = find.byKey(const Key('questions-header'));
    final list = find.byKey(const Key('questions-list'));
    expect(header, findsOneWidget);
    expect(find.descendant(of: list, matching: header), findsNothing);
  });

  const motorsA = [
    'M|claude|Claude Code|/x/claude|in|-|yes|executor reviewer second-opinion auditor|yes|executor:1 reviewer:1 second:0 auditor:0 appraisal:0',
    'M|codex|Codex|/x/codex|out|-|no|executor reviewer second-opinion auditor appraisal|no|executor:0 reviewer:0 second:0 auditor:1 appraisal:0',
  ];

  Future<void> settingsTab(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('side-gamma'))); // a project's roles are on its page, Settings tab (3.0.112)
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('section-settings')));
    await tester.pumpAndSettle();
  }

  /// The settings flarmony was told to change (the page itself reads `project args` and `project gate`).
  Iterable<List<String>> sets(FakeCli cli) => cli.calls.where((c) => c.length > 1 && c[0] == 'project' && c[1] == 'set');

  Future<void> tapShown(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  uiTest("a project's roles: every tool found here is offered; Codex asks first, then runs project set (3.0.99)", (tester) async {
    final cli = FakeCli(snap(brief: ['ps|gamma|-|-|0|claude|codex|cloud|codex|-|claude|5'], motors: motorsA));
    await open(tester, cli);
    await settingsTab(tester);
    expect(find.byKey(const Key('executor-gamma')), findsOneWidget, reason: 'Codex is found: no switch of its own any more');
    expect(find.byKey(const Key('reviewer-gamma')), findsNothing, reason: 'its reviewer is in the cloud: Claude only');
    expect(find.text('While the reviewer runs in the cloud, Claude does it. To choose another tool, the reviewer has to run on this Mac.'), findsOneWidget);
    expect(find.byKey(const Key('second-gamma')), findsOneWidget);
    expect(find.byKey(const Key('auditor-gamma')), findsOneWidget);
    expect(find.byKey(const Key('audit-gamma')), findsOneWidget, reason: 'an auditor: its share');
    await tapShown(tester, find.byKey(const Key('executor-gamma')));
    await tester.tap(find.text('Codex').last);
    await tester.pumpAndSettle();
    expect(sets(cli), isEmpty, reason: 'Codex asks first');
    await tester.tap(find.byKey(const Key('role-confirm')));
    await tester.pumpAndSettle();
    expect(sets(cli).single, ['project', 'set', 'gamma', 'executor', 'codex']);
  });

  uiTest('Claude Code as the second opinion and the auditor of a project on Codex; the AI tools in Settings (3.0.99)', (tester) async {
    final cli = FakeCli(snap(brief: ['ps|gamma|-|-|0|codex|off|local|off|-|claude|5'], motors: [
      'M|claude|Claude Code|/x/claude|in|-|yes|executor reviewer second-opinion auditor|yes|executor:0 reviewer:1 second:0 auditor:0 appraisal:0',
      'M|codex|Codex|/x/codex|out|-|no|executor reviewer second-opinion auditor appraisal|yes|executor:1 reviewer:0 second:0 auditor:0 appraisal:0',
    ]));
    await open(tester, cli);
    await settingsTab(tester);
    expect(find.byKey(const Key('reviewer-gamma')), findsOneWidget, reason: 'its reviewer is on this machine');
    expect(find.text('Codex is not logged in: this work does not start.'), findsOneWidget);
    expect(find.byKey(const Key('audit-gamma')), findsNothing, reason: 'no auditor: no share');
    await tapShown(tester, find.byKey(const Key('second-gamma')));
    await tester.tap(find.text('Claude Code').last);
    await tester.pumpAndSettle();
    expect(sets(cli).single, ['project', 'set', 'gamma', 'second', 'claude']);
    await tapShown(tester, find.byKey(const Key('auditor-gamma')));
    await tester.tap(find.text('Claude Code').last);
    await tester.pumpAndSettle();
    expect(sets(cli).last, ['project', 'set', 'gamma', 'auditor', 'claude', '--model', 'default']);
    await tester.tap(find.byKey(const Key('page-5')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('motor-claude')), findsOneWidget);
    expect(find.byKey(const Key('motor-codex')), findsOneWidget);
    expect(find.textContaining('not logged in'), findsOneWidget);
    expect(find.textContaining('tasks in 1 projects'), findsOneWidget, reason: 'what each tool does now');
  });

  uiTest('the Antigravity CLI is offered once its guard is proven here; a pick runs project set (M3)', (tester) async {
    final cli = FakeCli(snap(brief: ['cfg|agy|ready', 'ps|gamma|-|-|0|claude|owner|cloud|owner|-|claude|5'], motors: [
      'M|claude|Claude Code|/x/claude|in|-|yes|executor reviewer auditor|yes',
      'M|agy|Antigravity CLI|/x/agy|in|-|yes|executor second-opinion auditor|no',
    ]));
    await open(tester, cli);
    await settingsTab(tester);
    await tapShown(tester, find.byKey(const Key('executor-gamma')));
    expect(find.text('Codex'), findsNothing, reason: 'Codex is not found here');
    await tester.tap(find.text('Antigravity CLI').last);
    await tester.pumpAndSettle();
    expect(sets(cli).single, ['project', 'set', 'gamma', 'executor', 'agy']);
  });

  uiTest('a project on the Antigravity CLI whose guard is not proven: said, and Claude Code can be picked back', (tester) async {
    final cli = FakeCli(snap(brief: ['cfg|agy|unproven', 'ps|gamma|-|-|0|agy|codex|cloud|-|-|claude'], motors: [
      'M|claude|Claude Code|/x/claude|in|-|yes|executor reviewer auditor|yes',
      'M|agy|Antigravity CLI|/x/agy|unknown|-|no|executor|yes',
    ]));
    await open(tester, cli);
    await settingsTab(tester);
    expect(find.text("Flarmony's check of the Antigravity CLI is not proven on this version: no task starts (flarmony _agy-probe --again)."), findsOneWidget);
    expect(find.byKey(const Key('executor-gamma')), findsOneWidget);
  });

  uiTest('the sidebar order is the owner\'s: a project dragged keeps its place (Model.moveProjects)', (tester) async {
    final cli = FakeCli(snap().replaceFirst('@@progress gamma', 'P|delta|2|/x/delta|.flarmony-reports|-|-|-|-|-\n@@progress gamma'));
    final m = await open(tester, cli);
    expect(m.projects.map((p) => p.name), ['gamma', 'delta']);
    m.moveProjects(1, 0);
    await tester.pumpAndSettle();
    expect(m.projects.map((p) => p.name), ['delta', 'gamma']);
    expect(m.prefs.projectOrder, ['delta', 'gamma']);
    await m.refresh();
    expect(m.projects.map((p) => p.name), ['delta', 'gamma'], reason: 'the order stays after a read');
  });
}
