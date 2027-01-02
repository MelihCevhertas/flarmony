// 3.0.144, what a friend's Mac with Codex alone showed (1 Jan 2027): the limits of the tool that does the work, the first
// steps, the prompt for a chat, the questions' language, a project macOS keeps from the background job.
import 'package:flarmony_desktop/src/app.dart';
import 'package:flarmony_desktop/src/cli.dart';
import 'package:flarmony_desktop/src/clock.dart';
import 'package:flarmony_desktop/src/data.dart';
import 'package:flarmony_desktop/src/model.dart';
import 'package:flarmony_desktop/src/model_owner.dart';
import 'package:flarmony_desktop/src/prefs.dart';
import 'package:flarmony_desktop/src/records.dart';
import 'package:flarmony_desktop/src/words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const now = 1796083200 + 8 * 3600; // 2026-12-01 08:00 UTC

/// No project yet: what flarmony prints on a new machine.
const empty = '@@flarmony 0\nroot|/x/flarmony\nhome|/x\n@@brief 0\nv|1\nowner|Owner|ASK_OWNER.md|English\n@@projects\n@@events\n@@asks\n@@motors\n'
    'M|claude|Claude Code|-|missing|-|yes|executor reviewer|no|executor:0\nM|codex|Codex|/x/codex|in|-|no|executor reviewer|yes|executor:0\n@@end\n';

Future<Model> open(WidgetTester tester, FakeCli cli, {FakeHost? host}) async {
  tester.view.physicalSize = const Size(1400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final m = fakeModel(cli, host);
  await tester.pumpWidget(FlarmonyApp(model: m, autoStart: false));
  await m.refresh();
  await m.refreshUsage();
  await tester.pumpAndSettle();
  return m;
}

String codexQuota({int ok = now - 100, String error = '-'}) => [
      'T|codex|main',
      'CQ|$ok|${now - 100}|$error|-',
      if (ok > 0) 'CW|five_hour|42|${now + 3600}',
      if (ok > 0) 'CW|seven_day|17|${now + 86400}',
      'Q|0|0|off|-',
    ].join('\n');

void main() {
  setUp(() => Clock.fixedNow = now);
  tearDown(() => Clock.fixedNow = null);

  uiTest("Codex does the work: the card, the pilot and the menu speak of Codex's limits", (tester) async {
    final cli = FakeCli(snap(brief: ['pilot|normal|2|-|normal|on|20|5|off|codex']));
    cli.answers['quota'] = CliResult(0, codexQuota());
    final m = await open(tester, cli);
    expect(find.text('Codex limits'), findsOneWidget);
    expect(find.text('Claude limits'), findsNothing);
    expect(find.descendant(of: find.byKey(const Key('limit-five_hour')), matching: find.text('42%')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('limit-seven_day')), matching: find.text('17%')), findsOneWidget);
    expect(find.textContaining('QUOTA=off'), findsNothing);
    expect(find.byKey(const Key('quota-on')), findsNothing);
    expect(quotaMenuText(m.quota), 'Codex limit: 5 hours 42% · week 17%');
    await tester.tap(find.byKey(const Key('pilot-settings')));
    await tester.pumpAndSettle();
    expect(find.textContaining('stays for your own Codex use'), findsOneWidget);
  });

  uiTest('… before Codex said anything: what it waits for, in words', (tester) async {
    final cli = FakeCli(snap(brief: ['pilot|normal|2|no-data|normal|on|20|5|off|codex']));
    cli.answers['quota'] = CliResult(0, codexQuota(ok: 0, error: 'no-answer'));
    await open(tester, cli);
    expect(find.textContaining('Codex did not say its limits'), findsOneWidget);
  });

  uiTest("Claude does the work and Codex helps: Claude's card with a line of Codex's", (tester) async {
    final cli = FakeCli(snap());
    cli.answers['quota'] = CliResult(0, [
      'T|claude|side',
      'CQ|${now - 60}|${now - 60}|-|-',
      'CW|five_hour|12|${now + 3600}',
      'CW|seven_day|80|${now + 86400}',
      'Q|${now - 100}|${now - 100}|-|max',
      'W|five_hour|42|${now + 3600}',
      'W|seven_day|50|${now + 86400}',
    ].join('\n'));
    await open(tester, cli);
    expect(find.text('Claude limits'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('limit-five_hour')), matching: find.text('42%')), findsOneWidget);
    expect(find.text('Codex: 5-hour 12% · weekly 80% · read 1 min ago'), findsOneWidget);
  });

  uiTest("Claude's limits are not read: a button turns it on, no policy.conf", (tester) async {
    final cli = FakeCli(snap());
    cli.answers['quota'] = const CliResult(0, 'T|claude|no\nQ|0|0|off|-');
    await open(tester, cli);
    expect(find.textContaining('policy.conf'), findsNothing);
    await tester.tap(find.byKey(const Key('quota-on')));
    await tester.pumpAndSettle();
    expect(cli.calls.any((c) => c.join(' ') == 'quota on'), isTrue);
  });

  uiTest('no project yet: the first steps, not "All is well"; the prompt for a chat goes to the clipboard', (tester) async {
    final host = FakeHost();
    final cli = FakeCli(empty)..answers['project prompt'] = const CliResult(0, 'You are helping Owner\n');
    final m = await open(tester, cli, host: host);
    expect(find.byKey(const Key('first-steps')), findsOneWidget);
    expect(find.textContaining('All is well'), findsNothing);
    expect(find.textContaining('in Codex, in the ChatGPT app'), findsOneWidget, reason: 'the one tool found here');
    await tester.tap(find.byKey(const Key('chat-prompt-new')));
    await tester.pumpAndSettle();
    expect(cli.calls.any((c) => c.join(' ') == 'project prompt'), isTrue);
    expect(host.copied, ['You are helping Owner']);
    expect(m.message, startsWith('Copied.'));
    await tester.tap(find.byKey(const Key('first-add')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-confirm')), findsOneWidget);
    // a name as a person writes it: Flarmony makes its own of it
    await tester.enterText(find.byKey(const Key('project-name')), 'Top Çizimi');
    await tester.pumpAndSettle();
    expect(find.textContaining('~/top_cizimi'), findsOneWidget);
    await tester.tap(find.byKey(const Key('add-confirm')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.length > 2 && c[1] == 'new').single.sublist(0, 3), ['project', 'new', 'top_cizimi']);
    expect(cli.calls.where((c) => c.length > 2 && c[1] == 'new').single.sublist(7), ['--title', 'Top Çizimi'], reason: '3.0.145: shown as it was written');
    expect(m.message, startsWith('Top Çizimi added.'));
    expect(cli.calls.any((c) => c.join(' ') == 'reviewer fire top_cizimi'), isTrue, reason: 'its reviewer at once');
  });

  uiTest('a project being set up: its page says what happens and what comes next; its state is not "Idle"', (tester) async {
    final cli = FakeCli(snap(brief: [
      'st|gamma|idle||',
      'm|gamma|headless',
      'setup|gamma|0',
      'rv|gamma|G Reviewer - 1|${now - 120}||',
      'fire|gamma|1|0|${now - 120}|1|local',
      'ps|gamma|0||0|codex|off|local|owner|-|codex|5',
    ]))
      ..answers['project prompt'] = const CliResult(0, 'x');
    final m = await open(tester, cli);
    expect(m.snap.state('gamma').title, 'Being set up');
    expect(m.snap.state('gamma').detail, contains('setting the project up · 2 min'));
    expect(m.calmLine, startsWith('gamma is being set up; its questions come'));
    m.openProject('gamma');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('setup-gamma')), findsOneWidget);
    expect(find.textContaining('it usually takes 3 to 5 minutes'), findsOneWidget);
    expect(find.byKey(const Key('flags')), findsNothing, reason: "Claude Code's flags, in a project on Codex");
    await tester.ensureVisible(find.byKey(const Key('chat-prompt-gamma')));
    await tester.tap(find.byKey(const Key('chat-prompt-gamma')));
    await tester.pumpAndSettle();
    expect(cli.calls.any((c) => c.join(' ') == 'project prompt gamma'), isTrue);
  });

  test('an idle project: what its reviewer does, or a message that waits, is said', () {
    Snapshot of(List<String> l) => Snapshot.parse(['v|1', 'st|p|idle||', ...l].join('\n'));
    Lang.pick = 'en';
    addTearDown(() => Lang.pick = null);
    expect(of(const []).state('p').title, 'Idle');
    expect(of(const ['setup|p|1']).state('p').title, 'Idle');
    expect(of(const ['setup|p|0']).state('p').code, 'settingup');
    final waiting = of(const ['msg|p|M1|12:00|open|hello|']).state('p');
    expect([waiting.code, waiting.title], ['unread', 'Your message waits']);
    final busy = of(const ['msg|p|M1|12:00|open|hello|', 'rv|p|x|${now - 180}||', 'fire|p|1|1|1|1|local']).state('p');
    expect([busy.code, busy.title], ['reviewing', 'Reviewer at work']);
    expect(busy.detail, 'The reviewer is planning the work · 3 min. It reads your message in this run or right after it.');
    expect(Snapshot.parse('v|1\nst|p|working|T1|60|\nfire|p|1|0|1|1|local').state('p').code, 'working');
  });

  test("the app's language is the questions' too: sent when picked, and once when it was picked before", () async {
    addTearDown(() => Lang.pick = null);
    final cli = FakeCli(snap()); // its questions are in English
    final m = fakeModel(cli);
    m.setLanguage('tr');
    await Future<void>.delayed(Duration.zero);
    expect(cli.calls.where((c) => c.first == 'language').single, ['language', 'tr']);
    final later = FakeCli(snap());
    final prefs = Prefs.memory()..lang = 'tr';
    final n = Model(later, host: FakeHost(), prefs: prefs);
    await n.refresh();
    await Future<void>.delayed(Duration.zero);
    expect(later.calls.where((c) => c.first == 'language').single, ['language', 'tr']);
    await n.refresh();
    expect(later.count('language'), 1, reason: 'once');
    final same = FakeCli(snap());
    await Model(same, host: FakeHost(), prefs: Prefs.memory()..lang = 'en').refresh();
    expect(same.count('language'), 0);
    final none = FakeCli(snap());
    await Model(none, host: FakeHost(), prefs: Prefs.memory()).refresh();
    expect(none.count('language'), 0, reason: 'nobody picked one');
  });

  test('a project macOS keeps from the background job: the app runs its dispatch every two minutes', () async {
    final cli = FakeCli(snap(brief: const ['access|gamma|1796083200']));
    final m = fakeModel(cli);
    final t = DateTime(2026, 12, 1, 12);
    await m.helpRefused(t);
    expect(cli.count('dispatch'), 0, reason: 'nothing read yet');
    await m.refresh();
    await m.helpRefused(t);
    await m.helpRefused(t.add(const Duration(seconds: 60)));
    expect(cli.calls.where((c) => c.first == 'dispatch').single, ['dispatch', '--app']);
    await m.helpRefused(t.add(const Duration(seconds: 121)));
    expect(cli.count('dispatch'), 2);
    final free = FakeCli(snap());
    final f = fakeModel(free);
    await f.refresh();
    await f.helpRefused(t);
    expect(free.count('dispatch'), 0);
  });

  uiTest('… and its page says why', (tester) async {
    final m = await open(tester, FakeCli(snap(brief: ['st|gamma|idle||', 'm|gamma|headless', 'access|gamma|$now'])));
    m.openProject('gamma');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('refused-note')), findsOneWidget);
  });

  test('the folders macOS keeps from background jobs', () {
    expect(macGuardedFolder('/Users/a/Documents', '/Users/a'), isTrue);
    expect(macGuardedFolder('/Users/a/Documents/x', '/Users/a'), isTrue);
    expect(macGuardedFolder('~/Desktop/x', '/Users/a'), isTrue);
    expect(macGuardedFolder('/Volumes/disk/x', '/Users/a'), isTrue);
    expect(macGuardedFolder('/Users/a/DocumentsOld', '/Users/a'), isFalse);
    expect(macGuardedFolder('/Users/a/code', '/Users/a'), isFalse);
    expect(macGuardedFolder('', '/Users/a'), isFalse);
  });

  uiTest('an open question: the field alone; no made-up option, no "Suggested: A"', (tester) async {
    final m = await open(tester, FakeCli(snap(asks: [askLine('Q1', options: 'A) Write it in your own words'), askLine('Q2', options: '-'), askLine('Q3')])));
    m.openAsks('gamma');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('option-gamma/Q1-A')), findsNothing);
    expect(find.textContaining('Options: -'), findsNothing);
    expect(find.text('Write it in your own words'), findsNWidgets(2), reason: "the two open questions' hint");
    expect(find.byKey(const Key('option-gamma/Q3-A')), findsOneWidget);
    expect(find.textContaining('Suggested: '), findsNWidgets(2), reason: "Q1's only option is no suggestion");
  });

  test('an answer signed by nobody in particular is yours', () {
    Lang.pick = 'tr';
    addTearDown(() => Lang.pick = null);
    expect(answerShown('evet (Owner, 01.01 20:57 Istanbul)'), 'evet (sen, 01.01 20:57 Istanbul)');
    expect(answerShown('evet (Deniz, 01.01 20:57 Istanbul)'), 'evet (Deniz, 01.01 20:57 Istanbul)');
  });

  test('quota --records: whose limits, and Codex apart from Claude', () {
    final q = QuotaInfo.parse(codexQuota());
    expect([q.tool, q.codexHere, q.off, q.main.hasNumbers], ['codex', 'main', true, true]);
    expect([q.codex.openUsed('five_hour'), q.openUsed('five_hour')], [42, 0]);
    final old = QuotaInfo.parse('Q|1|1|-|max\nW|five_hour|3|${now + 60}');
    expect([old.tool, old.main.openUsed('five_hour')], ['claude', 3], reason: 'a flarmony before 3.0.144');
  });
}
