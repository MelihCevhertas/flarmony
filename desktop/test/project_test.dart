// A project's page as the Mac app draws it (ProjectScreen.swift, Tasks.swift, Roles.swift, Audit.swift's project rows;
// PLAN-FLUTTER D1c), through the window, and the diff's pieces (macapp/Tests/main.swift).
import 'package:flarmony_desktop/src/app.dart';
import 'package:flarmony_desktop/src/cli.dart';
import 'package:flarmony_desktop/src/clock.dart';
import 'package:flarmony_desktop/src/model.dart';
import 'package:flarmony_desktop/src/tasks.dart';
import 'package:flarmony_desktop/src/words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const now = 1796083200 + 8 * 3600; // 2026-12-01 08:00 UTC

/// `flarmony models claude` on a machine whose Claude Code is older than the newest models.
const claudeMenu = 'M|opus|alias|-\nM|sonnet|alias|-\nM|claude-opus-5-6|old|2.1.354\nM|claude-opus-5-5|ok|-\nV|2.1.326\n';

Future<Model> page(WidgetTester tester, FakeCli cli, {String section = 'general'}) async {
  final m = fakeModel(cli);
  m.prefs.projectSection = section;
  await tester.pumpWidget(FlarmonyApp(model: m, autoStart: false));
  await m.refresh();
  await m.refreshUsage();
  await tester.pumpAndSettle();
  m.openProject('gamma');
  await tester.pumpAndSettle();
  return m;
}

/// Scrolled to the middle (a toast at the bottom, a popover under it), then tapped.
Future<void> tapShown(WidgetTester tester, Finder f) async {
  await Scrollable.ensureVisible(tester.element(f), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Iterable<List<String>> calls(FakeCli cli, String first, [String? second]) =>
    cli.calls.where((c) => c.first == first && (second == null || (c.length > 1 && c[1] == second)));

void main() {
  setUp(() => Clock.fixedNow = now);
  tearDown(() => Clock.fixedNow = null);

  uiTest('the header: its state, what to do, the five tabs; the tab is kept across projects (3.0.31)', (tester) async {
    final cli = FakeCli(snap(brief: ['st|gamma|failing|3||', 'run|gamma|ended|rc=1|60|/x/run.log', 'm|gamma|headless']));
    final m = await page(tester, cli);
    expect(find.byKey(const Key('page-of-gamma')), findsOneWidget);
    expect(find.byKey(const Key('do-gamma-retry')), findsOneWidget, reason: "the card's buttons on the page too");
    for (final s in ['general', 'work', 'asks', 'reviewer', 'settings']) {
      expect(find.byKey(Key('section-$s')), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('section-reviewer')));
    await tester.pumpAndSettle();
    expect(m.prefs.projectSection, 'reviewer');
    expect(find.text('Last 24 hours'), findsOneWidget);
  });

  uiTest("the project's alerts are written out on its page, each with its buttons (3.0.127; the owner, 28 Dec)", (tester) async {
    // as wide as the events page's own tests: "Olaylara git" opens it
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final cli = FakeCli(snap(brief: ['st|gamma|idle||', 'm|gamma|headless', 'att|amber|reviewersilent|gamma|5|local']));
    cli.answers['reviewer'] = const CliResult(0, 'FIRED|local\n');
    final m = await page(tester, cli);
    expect(find.byKey(const Key('project-alerts')), findsOneWidget);
    expect(find.textContaining('has not run for 5 hours although'), findsOneWidget, reason: 'what the alert is, in words');
    expect(find.byKey(const Key('alert-reviewersilent-claude')), findsNothing, reason: 'on this machine: Flarmony starts it, not the Claude app');
    await tester.tap(find.byKey(const Key('alert-reviewersilent-fire')));
    await tester.pumpAndSettle();
    expect(calls(cli, 'reviewer', 'fire').single, ['reviewer', 'fire', 'gamma']);
    expect(m.message, 'gamma: the reviewer started now.');
    await tester.tap(find.byKey(const Key('alert-reviewersilent-events')));
    await tester.pumpAndSettle();
    expect(m.tab, 3);
  });

  uiTest("a silent reviewer in Claude's cloud: its scheduled task is in the Claude app", (tester) async {
    await page(tester, FakeCli(snap(brief: ['st|gamma|idle||', 'm|gamma|headless', 'att|amber|reviewersilent|gamma|4|cloud'])));
    expect(find.textContaining('look at its scheduled task in the Claude app'), findsOneWidget);
    expect(find.byKey(const Key('alert-reviewersilent-claude')), findsOneWidget);
    expect(find.byKey(const Key('alert-reviewersilent-fire')), findsNothing);
  });

  uiTest('an answer that did not come from the owner: who decided, they or the tool the project uses (3.0.131; the owner, 30 Dec)', (tester) async {
    final cli = FakeCli(snap(brief: ['st|gamma|idle||', 'm|gamma|headless', 'att|orange|untracked|gamma|Q7|codex|Which price?|B) 59 TL']));
    final m = await page(tester, cli);
    expect(find.text('Q7 has an answer, but it did not come from you. Who decided?'), findsOneWidget);
    expect(find.text('Question: Which price?'), findsOneWidget);
    expect(find.text('Answer as written: B) 59 TL'), findsOneWidget);
    expect(find.byKey(const Key('alert-untracked-ask')), findsNothing, reason: '"Go to the question" led nowhere: the question is not open');
    expect(find.text('I decided'), findsOneWidget);
    expect(find.text('Codex decided'), findsOneWidget, reason: "the tool's name is the one the project uses");
    await tester.tap(find.byKey(const Key('alert-untracked-mine')));
    await tester.pumpAndSettle();
    expect(calls(cli, 'asks', 'confirm').single, ['asks', 'confirm', 'gamma', 'Q7']);
    expect(m.message, 'Q7: recorded as your decision.');
    await tester.tap(find.byKey(const Key('alert-untracked-tool')));
    await tester.pumpAndSettle();
    expect(calls(cli, 'asks', 'reopen').single, ['asks', 'reopen', 'gamma', 'Q7']);
    expect(m.message, 'Q7 is open again: it waits for your answer on the questions page.');
  });

  uiTest('… two of them on one page: each its own row and buttons (3.0.131: the same key twice stopped the drawing)', (tester) async {
    final cli = FakeCli(snap(brief: [
      'st|gamma|idle||',
      'm|gamma|headless',
      'att|orange|untracked|gamma|Q7|claude|Which price?|B) 59 TL',
      'att|orange|untracked|gamma|Q8|claude|Which colour?|',
    ]));
    await page(tester, cli);
    expect(find.byKey(const Key('alert-untracked-Q7')), findsOneWidget);
    expect(find.byKey(const Key('alert-untracked-Q8')), findsOneWidget);
    expect(find.text('Claude Code decided'), findsNWidgets(2));
    await tester.tap(find.byKey(const Key('alert-untracked-Q8-mine')));
    await tester.pumpAndSettle();
    expect(calls(cli, 'asks', 'confirm').single, ['asks', 'confirm', 'gamma', 'Q8']);
    await tester.tap(find.byKey(const Key('alert-untracked-Q7-tool')));
    await tester.pumpAndSettle();
    expect(calls(cli, 'asks', 'reopen').single, ['asks', 'reopen', 'gamma', 'Q7']);
  });

  uiTest('… a question closed with no answer, by a tool Flarmony could not tell: said so', (tester) async {
    await page(tester, FakeCli(snap(brief: ['st|gamma|idle||', 'm|gamma|headless', 'att|orange|untracked|gamma|Q8|-|Go on?|'])));
    expect(find.text('Answer as written: (empty; the question was closed)'), findsOneWidget);
    expect(find.text('An AI decided'), findsOneWidget);
    expect(find.text('Claude Code decided'), findsNothing);
  });

  uiTest('the alerts on the page: not what its header says, not its questions, at most three written out (3.0.110)', (tester) async {
    final cli = FakeCli(snap(brief: [
      'st|gamma|failing|3||',
      'run|gamma|ended|rc=1|60|/x/run.log',
      'm|gamma|headless',
      'att|red|failing|gamma|3',
      'att|orange|asks|gamma|1',
      'att|orange|tasksfail|gamma|3|0',
      'att|amber|reviewersilent|gamma|4|cloud',
      'att|info|idle|gamma|9',
      'att|info|dryrun|gamma',
    ]));
    final m = await page(tester, cli);
    expect(find.byKey(const Key('alert-failing')), findsNothing, reason: 'the header says it, with its buttons');
    expect(find.byKey(const Key('do-gamma-retry')), findsOneWidget);
    expect(find.byKey(const Key('alert-asks')), findsNothing, reason: 'the questions have their own tab');
    expect(find.byKey(const Key('alert-tasksfail')), findsOneWidget);
    expect(find.byKey(const Key('alert-reviewersilent')), findsOneWidget);
    expect(find.byKey(const Key('alert-idle')), findsOneWidget);
    expect(find.byKey(const Key('alert-dryrun')), findsNothing, reason: 'the fourth is counted, not written out');
    expect(find.text('and 1 more (hover)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('alert-tasksfail-work')));
    await tester.pumpAndSettle();
    expect(m.prefs.projectSection, 'work');
  });

  uiTest('no alert: nothing above the tabs', (tester) async {
    await page(tester, FakeCli(snap(brief: ['st|gamma|idle||', 'm|gamma|headless', 'att|orange|health|-|login|x'])));
    expect(find.byKey(const Key('project-alerts')), findsNothing, reason: "what belongs to no project is the overview's");
  });

  uiTest('no project picked: the Mac\'s empty page with "Proje ekle"', (tester) async {
    final m = fakeModel(FakeCli(snap()));
    await tester.pumpWidget(FlarmonyApp(model: m, autoStart: false));
    await m.refresh();
    m.tab = 1;
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('no-project')), findsOneWidget);
    await tester.tap(find.byKey(const Key('no-project-add')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-confirm')), findsOneWidget);
  });

  uiTest('Genel: the last run, a change of mode that ends something asks first, the Claude options kept', (tester) async {
    final cli = FakeCli(snap(brief: ['st|gamma|working|G3||', 'run|gamma|running|123|60|/x/run.log', 'm|gamma|headless']));
    cli.answers['project args'] = const CliResult(0, '--permission-mode auto');
    await page(tester, cli);
    expect(find.text('running · 1 min'), findsOneWidget);
    await tapShown(tester, find.byKey(const Key('mode-gamma-off')));
    expect(find.byKey(const Key('mode-confirm')), findsOneWidget, reason: 'a task is running');
    expect(find.text('No new task starts. The running task ends; it is not cut off.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('mode-confirm-yes')));
    await tester.pumpAndSettle();
    expect(calls(cli, 'mode').single, ['mode', 'gamma', 'off']);
    await tapShown(tester, find.byKey(const Key('flags')));
    final field = find.descendant(of: find.byKey(const Key('flags-field')), matching: find.byType(TextField));
    expect(tester.widget<TextField>(field).controller!.text, '--permission-mode auto');
    await tester.enterText(field, '--model opus');
    await tapShown(tester, find.byKey(const Key('flags-save')));
    expect(calls(cli, 'project', 'args').last, ['project', 'args', 'gamma', '--set', '--model opus']);
  });

  uiTest('Genel: in Terminal, the session and its two buttons; the usage and the weekly share', (tester) async {
    final cli = FakeCli(snap(brief: ['st|gamma|idle||', 'm|gamma|interactive', 'sess|gamma|running|99|600|1|']));
    await page(tester, cli);
    expect(find.text('open · 10 min'), findsOneWidget);
    await tapShown(tester, find.byKey(const Key('session-restart-gamma')));
    expect(calls(cli, 'session').single, ['session', 'gamma', 'restart']);
    await tapShown(tester, find.byKey(const Key('share-gamma')));
    await tester.tap(find.text('At most 20%').last);
    await tester.pumpAndSettle();
    expect(calls(cli, 'pilot').single, ['pilot', 'share', 'gamma', '20']);
  });

  uiTest('Genel: what the project took in all, with its parts (3.0.135; the owner, 30 Dec)', (tester) async {
    const since = now - 5 * 86400; // 26 Nov
    final cli = FakeCli(snap(brief: ['st|gamma|idle||', 'm|gamma|headless', 'total|gamma|$since|10200|1800|300|100000|700000|11200000|400000|2']));
    final m = await page(tester, cli);
    final t = m.snap.totals['gamma']!;
    expect((t.seconds, t.tokens), (12300, 12400000));
    expect(find.text('3 h 25 min'), findsOneWidget);
    expect(find.text('tasks 2 h 50 min · reviewer 30 min · tests 5 min'), findsOneWidget);
    expect(find.text('12.4M'), findsOneWidget);
    expect(find.text('new input 800k · from the cache 11.2M · output 400k · the tokens of 2 runs could not be read'), findsOneWidget);
    expect(totalsInfo(since), contains('The count began on 26.11.2026'));
    // on the overview its card says both at a glance
    m.tab = 0;
    await tester.pumpAndSettle();
    expect(find.text('In all 3 h 25 min · 12.4M tokens'), findsOneWidget);
  });

  uiTest('Genel: a count that has just begun says so; none without the record (an older core)', (tester) async {
    final cli = FakeCli(snap(brief: ['st|gamma|idle||', 'm|gamma|headless', 'total|gamma|$now|0|0|0|0|0|0|0|0']));
    final m = await page(tester, cli);
    expect(find.text('nothing finished yet'), findsNWidgets(2));
    m.tab = 0;
    await tester.pumpAndSettle();
    expect(find.textContaining('In all'), findsNothing);
    cli.snapshot = snap(brief: ['st|gamma|idle||', 'm|gamma|headless']);
    await m.refresh();
    m.openProject('gamma');
    await tester.pumpAndSettle();
    expect(find.text('Time worked in all'), findsNothing);
  });

  test('a big count in words', () {
    expect(fmtTok(1746000000), '1.7B');
    expect(fmtTok(999400000), '999.4M');
  });

  uiTest('İşler: the queue with its badges and menu, the finished tasks, a revert asked first, the diff', (tester) async {
    final cli = FakeCli(snap(brief: ['m|gamma|headless']));
    cli.answers['work'] = const CliResult(0, 'W|gamma|G4|running|1|Build it|Yapıyı kur|P2|-|-|-|-\n'
        'W|gamma|G5|queued|2|Test it|Testleri yaz|P1|-|-|-|-\n'
        'W|gamma|G6|depends|3|Ship it|Yayınla|P2|-|-|G5|-\n'
        'F|gamma|G2|Fix the bug|Hatayı düzelt|-|-|Tests pass now');
    cli.answers['tasks'] = const CliResult(0, 'C|gamma|G2|${now - 7200}|${now - 3600}|done|1.20|aaa111|bbb222|session|accepted');
    cli.answers['diff'] = const CliResult(0, '# gamma G2\ndiff --git a/x b/x\n+added\n-removed');
    await page(tester, cli, section: 'work');
    expect(find.byKey(const Key('section-work')), findsOneWidget);
    expect(find.text('Work (3)'), findsOneWidget);
    expect(find.text('after G5'), findsOneWidget);
    expect(find.text('acil'), findsOneWidget, reason: 'a P1 task');
    expect(find.byKey(const Key('move-G4')), findsNothing, reason: 'the running one does not move');
    await tapShown(tester, find.byKey(const Key('move-G6')));
    await tester.tap(find.text('Move to the top').last);
    await tester.pumpAndSettle();
    expect(calls(cli, 'queue').single, ['queue', 'move', 'gamma', 'G6', '1'], reason: 'its place after the running one');
    await tapShown(tester, find.byKey(const Key('work-1')));
    expect(find.byKey(const Key('done-G2')), findsOneWidget);
    expect(find.text('kabul'), findsOneWidget);
    await tapShown(tester, find.byKey(const Key('task-G2')));
    expect(find.text('Hatayı düzelt'), findsOneWidget);
    expect(find.text('Reviewer: Tests pass now'), findsOneWidget);
    await tester.tap(find.byKey(const Key('brief-diff-G2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('diff')), findsOneWidget);
    expect(find.text('4 lines'), findsOneWidget);
    await tester.tap(find.byKey(const Key('diff-close')));
    await tester.pumpAndSettle();
    await tapShown(tester, find.byKey(const Key('revert-G2')));
    expect(find.byKey(const Key('revert-confirm')), findsOneWidget);
    await tester.tap(find.byKey(const Key('revert-confirm-yes')));
    await tester.pumpAndSettle();
    expect(calls(cli, 'revert').single, ['revert', 'gamma', 'G2', 'aaa111..bbb222']);
    await tapShown(tester, find.byKey(const Key('done-older')));
    expect(calls(cli, 'tasks').last, ['tasks', 'gamma', '--older']);
  });

  uiTest("İşler: the finished rows line up, the cost and Geri al… at the right edge; an old task's date (3.0.121)", (tester) async {
    final cli = FakeCli(snap(brief: ['m|gamma|headless']));
    cli.answers['tasks'] = const CliResult(0, 'C|gamma|G1|${now - 10 * 86400 - 600}|${now - 10 * 86400}|done|0.00|aaa111|bbb222|old|accepted\n'
        'C|gamma|G2|${now - 9 * 86400 - 600}|${now - 9 * 86400}|done|0.00|-|-|old|rejected');
    await page(tester, cli, section: 'work');
    await tapShown(tester, find.byKey(const Key('work-1')));
    final olds = find.text('over 8 days old');
    expect(olds, findsNWidgets(2));
    expect(tester.getTopRight(olds.at(0)).dx, tester.getTopRight(olds.at(1)).dx, reason: 'one under the other, with or without Geri al…');
    final row = tester.getRect(find.byKey(const Key('done-G1')));
    expect(tester.getTopRight(find.byKey(const Key('revert-G1'))).dx, closeTo(row.right, 1), reason: 'Geri al… at the right edge');
    expect(find.byKey(const Key('revert-G2')), findsNothing, reason: 'nothing to revert: its place only');
    expect(find.textContaining(RegExp(r' · \d\d\.\d\d \d\d:\d\d$')), findsNWidgets(2), reason: 'ten days ago is a date, not a weekday');
  });

  uiTest('Reviewer ve testler: the runs, the reviewer\'s word, the test command and its last result', (tester) async {
    final cli = FakeCli(snap(brief: ['gate|gamma|fail|G3|flutter test']));
    cli.answers['stats'] = const CliResult(0, 'R|gamma|5|2|30|20|8|120\nO|gamma|6|2|3');
    cli.answers['project gate'] = const CliResult(0, 'flutter test');
    await page(tester, cli, section: 'reviewer');
    expect(find.text('5 runs · 2 empty · 30 min'), findsOneWidget);
    expect(find.text('6 done · 2 accepted · 3 back (40% accepted)'), findsOneWidget);
    expect(find.text('G3: failed, the queue waits for the reviewer'), findsOneWidget);
    final field = find.descendant(of: find.byKey(const Key('gate-field')), matching: find.byType(TextField));
    expect(tester.widget<TextField>(field).controller!.text, 'flutter test');
    await tester.enterText(field, 'make test');
    await tapShown(tester, find.byKey(const Key('gate-save')));
    expect(calls(cli, 'project', 'gate').last, ['project', 'gate', 'gamma', '--set', 'make test']);
  });

  uiTest('Ayarlar: the limits, the Codex score, the record, taking it out asked first', (tester) async {
    final cli = FakeCli(snap(brief: ['ps|gamma|-|9-18|0|claude|off|cloud|off|-|claude|5', 'pa|gamma|-|idle|-|81|6|${now - 86400}|/x/r.md|-|-']));
    final m = await page(tester, cli, section: 'settings');
    expect(find.text('81/100'), findsOneWidget);
    expect(find.text('at 85+: 6/9'), findsOneWidget);
    expect(find.byKey(const Key('hours-from-gamma')), findsOneWidget, reason: 'its hours are set');
    await tapShown(tester, find.byKey(const Key('cap-gamma')));
    await tester.tap(find.text('5 a day').last);
    await tester.pumpAndSettle();
    expect(calls(cli, 'project', 'set').last, ['project', 'set', 'gamma', 'cap', '5']);
    await tapShown(tester, find.byKey(const Key('appraise-gamma')));
    expect(calls(cli, 'appraise').single, ['appraise', 'request', '--project', 'gamma']);
    await tester.pump(const Duration(seconds: 6)); // the success note at the bottom goes by itself, over the button
    await tester.pumpAndSettle();
    // refused (it is running): its page stays (3.0.146)
    cli.answers['project rm'] = const CliResult(2, 'flarmony: gamma is running now');
    await tapShown(tester, find.byKey(const Key('remove-gamma')));
    expect(find.byKey(const Key('remove-confirm')), findsOneWidget);
    await tester.tap(find.byKey(const Key('remove-confirm-yes')));
    await tester.pumpAndSettle();
    expect(calls(cli, 'project', 'rm').single, ['project', 'rm', 'gamma']);
    expect(m.selectedProject, 'gamma');
  });

  uiTest('Ayarlar: the model of who does the tasks, chosen as the auditor\'s is (3.0.133; the owner, 30 Dec)', (tester) async {
    final cli = FakeCli(snap(
      brief: ['m|gamma|headless', 'ps|gamma|-|-|0|claude|off|cloud|off|-|claude|5|-'],
      motors: ['M|claude|Claude Code|/x/claude|in|-|yes|executor reviewer second-opinion auditor|yes'],
    ));
    cli.answers['models'] = const CliResult(0, claudeMenu);
    final m = await page(tester, cli, section: 'settings');
    expect(find.byKey(const Key('executor-model-gamma')), findsOneWidget);
    expect(find.byKey(const Key('auditor-model-gamma')), findsNothing, reason: 'no auditor: no model of its own');
    expect(find.text('Model: the default (the reviewer picks by the job)'), findsOneWidget, reason: 'the default is what is chosen, and says what it does');
    expect(find.textContaining('the reviewer picks the model by the job'), findsOneWidget);
    expect(find.textContaining('Only for tasks run in the background'), findsNothing);
    await tapShown(tester, find.byKey(const Key('executor-save-gamma')));
    expect(calls(cli, 'project', 'set'), isEmpty, reason: 'nothing typed: nothing to save');
    await tapShown(tester, find.byKey(const Key('executor-models-gamma')));
    await tester.tap(find.text('opus · the newest this Claude Code has').last);
    await tester.pumpAndSettle();
    expect(calls(cli, 'project', 'set'), isEmpty, reason: 'a pick fills the box; Save saves it');
    await tapShown(tester, find.byKey(const Key('executor-save-gamma')));
    expect(calls(cli, 'project', 'set').single, ['project', 'set', 'gamma', 'model', 'opus']);
    expect(m.message, 'gamma: its tasks run on opus from now on.');
  });

  uiTest("Claude's versions to choose from, as Codex's are; one this Claude Code is too old for says so (3.0.136; the owner, 30 Dec)", (tester) async {
    final cli = FakeCli(snap(
      brief: ['m|gamma|headless', 'ps|gamma|-|-|0|claude|off|cloud|off|-|claude|5|-'],
      motors: ['M|claude|Claude Code|/x/claude|in|-|yes|executor reviewer second-opinion auditor|yes'],
    ));
    cli.answers['models'] = const CliResult(0, claudeMenu);
    await page(tester, cli, section: 'settings');
    expect(calls(cli, 'models').first, ['models', 'claude']);
    await tapShown(tester, find.byKey(const Key('executor-models-gamma')));
    await tester.tap(find.text('claude-opus-5-6 · needs Claude Code 2.1.354, here 2.1.326'));
    await tester.pumpAndSettle();
    expect(find.text('claude-opus-5-5'), findsOneWidget, reason: 'one that cannot run here is not picked: the menu stays');
    await tester.tap(find.text('claude-opus-5-5'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('executor-model-warn-gamma')), findsNothing);
    await tapShown(tester, find.byKey(const Key('executor-save-gamma')));
    expect(calls(cli, 'project', 'set').single, ['project', 'set', 'gamma', 'model', 'claude-opus-5-5']);
    // written by hand: said under the box
    final box = find.descendant(of: find.byKey(const Key('executor-model-gamma')), matching: find.byType(EditableText));
    await tester.enterText(box, 'claude-opus-5-6');
    await tester.pumpAndSettle();
    expect(find.text('claude-opus-5-6 needs Claude Code 2.1.354; here it is 2.1.326. In a terminal: claude update'), findsOneWidget);
    await tester.enterText(box, 'claude-fable-5-2');
    await tester.pumpAndSettle();
    expect(find.textContaining('Fable may be billed to usage credits'), findsOneWidget);
  });

  uiTest("… one chosen: said; emptied: the default again; Codex's own list; the Antigravity CLI has none", (tester) async {
    final cli = FakeCli(snap(brief: ['m|gamma|interactive', 'ps|gamma|-|-|0|codex|off|cloud|off|-|claude|5|gpt-6.2-astra']));
    cli.answers['models'] = const CliResult(0, 'M|gpt-6.2-astra|ok|-\nM|gpt-6.2-mini|ok|-\n');
    final m = await page(tester, cli, section: 'settings');
    expect(find.textContaining('Every task runs on gpt-6.2-astra'), findsOneWidget);
    expect(find.textContaining('Only for tasks run in the background'), findsOneWidget, reason: "a Terminal session's model is its own");
    await tapShown(tester, find.byKey(const Key('executor-models-gamma')));
    expect(find.text('gpt-6.2-mini'), findsOneWidget);
    await tester.tap(find.text('The default').last);
    await tester.pumpAndSettle();
    await tapShown(tester, find.byKey(const Key('executor-save-gamma')));
    expect(calls(cli, 'project', 'set').single, ['project', 'set', 'gamma', 'model', 'default']);
    cli.snapshot = snap(brief: ['m|gamma|headless', 'ps|gamma|-|-|0|agy|off|cloud|off|-|claude|5|-']);
    await m.refresh();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('executor-model-gamma')), findsNothing);
  });

  uiTest('Ayarlar: an auditor with its model, the share, the same tool doing the tasks said', (tester) async {
    final cli = FakeCli(snap(
      brief: ['ps|gamma|-|-|0|codex|off|cloud|codex|-|claude|10'],
      motors: ['M|codex|Codex|/x/codex|in|-|no|executor reviewer second-opinion auditor appraisal|yes'],
    ));
    cli.answers['models'] = const CliResult(0, 'M|gpt-6.2-astra|ok|-\nM|gpt-6.2-mini|ok|-\n');
    await page(tester, cli, section: 'settings');
    expect(find.text("Codex also does this project's tasks: this is no outside look."), findsOneWidget);
    expect(find.byKey(const Key('audit-gamma')), findsOneWidget);
    await tapShown(tester, find.byKey(const Key('auditor-models-gamma')));
    await tester.tap(find.text('gpt-6.2-astra').last);
    await tester.pumpAndSettle();
    await tapShown(tester, find.byKey(const Key('auditor-save-gamma')));
    expect(calls(cli, 'project', 'set').last, ['project', 'set', 'gamma', 'auditor', 'codex', '--model', 'gpt-6.2-astra']);
  });

  uiTest('Sorular: the open ones, the ones that come later with their hour', (tester) async {
    final held = 'A|gamma|Q7|2026-12-05|G1|open|Later?|w|A) x|A|||||-|${now + 3600}';
    await page(tester, FakeCli(snap(asks: [askLine('Q1'), held])), section: 'asks');
    expect(find.text('Questions (1)'), findsOneWidget);
    expect(find.byKey(const Key('held-gamma/Q7')), findsOneWidget);
    expect(find.textContaining('Coming later (1)'), findsOneWidget);
  });

  test('diff: added, removed, hunk and file lines apart; a long one in pieces of 800, no line lost (3.0.43)', () {
    final one = diffChunks('diff --git a/x b/x\n+added\n-removed\n@@ -1 +1 @@\n context').single;
    expect(one.map((r) => r.text).join(), 'diff --git a/x b/x\n+added\n-removed\n@@ -1 +1 @@\n context');
    expect(one.map((r) => r.kind), [DiffKind.bold, DiffKind.added, DiffKind.removed, DiffKind.hunk, DiffKind.plain]);
    final long = [for (var i = 1; i <= 2001; i++) '+l$i'].join('\n');
    final pieces = diffChunks('diff --git a/x b/x\n$long');
    expect(pieces.length, 3);
    expect(pieces.map((p) => p.map((r) => r.text).join()).join('\n').split('\n').length, 2002);
    final head = diffChunks('- abc123 a commit subject\n- def456 another').single;
    expect(head.every((r) => r.kind == DiffKind.plain), isTrue, reason: 'the commit list above the first file is not removals');
  });
}
