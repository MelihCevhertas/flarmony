// 3.0.112 (the owner, 17 Dec 2026, on the first Windows install: "I added a project and nothing appeared"; "this UI is
// nothing like the Mac's"): "Ekle" picks a folder and keeps flarmony's answer in its window; the words the Mac app says.
import 'package:flarmony_desktop/src/add_project.dart';
import 'package:flarmony_desktop/src/app.dart';
import 'package:flarmony_desktop/src/cli.dart';
import 'package:flarmony_desktop/src/look.dart';
import 'package:flarmony_desktop/src/model.dart';
import 'package:flarmony_desktop/src/overview.dart';
import 'package:flarmony_desktop/src/settings_page.dart';
import 'package:flarmony_desktop/src/records.dart';
import 'package:flarmony_desktop/src/words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

class AddCli extends FakeCli {
  AddCli() : super('@@flarmony 0\n@@brief 0\nv|1\nowner|Deniz|ASK_DENIZ.md|English\n@@end\n');

  CliResult addResult = const CliResult(2, "flarmony: --path: '/x/Proje Bir' is not a folder");
  CliResult? newResult;

  @override
  Future<CliResult> run(List<String> args, {String? input}) async {
    if (args.first == 'project') {
      calls.add(args);
      inputs.add(input);
      return args[1] == 'new' ? (newResult ?? addResult) : addResult;
    }
    return super.run(args, input: input);
  }
}

/// The adds flarmony was asked for (the project's page, once open, reads `project args` and `project gate`).
Iterable<List<String>> adds(FakeCli cli) => cli.calls.where((c) => c.length > 1 && c[0] == 'project' && (c[1] == 'new' || c[1] == 'add'));

/// What a MacField (its TextField inside) holds.
String field(WidgetTester tester, String key) =>
    tester.widget<TextField>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField))).controller!.text;

Future<Model> openApp(WidgetTester tester, AddCli cli, FolderPicker pick) async {
  final m = fakeModel(cli);
  await tester.pumpWidget(FlarmonyApp(model: m, autoStart: false, pickFolder: pick));
  await m.refresh();
  await tester.pumpAndSettle();
  return m;
}

void main() {
  uiTest('Ekle: the picked folder names the project; what flarmony says stays in the window; added, its page opens', (tester) async {
    final cli = AddCli();
    final m = await openApp(tester, cli, (start) async => '/x/Proje Bir');
    await tester.tap(find.byKey(const Key('add-project')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pick-folder')), findsNothing, reason: '3.0.114: a new project first, by its name alone');
    await tester.tap(find.byKey(const Key('add-kind-existing')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick-folder')));
    await tester.pumpAndSettle();
    expect(field(tester, 'project-name'), 'Proje Bir', reason: "3.0.145: the folder's own name; its id is made of it");
    expect(find.text('Its name in commands: proje_bir'), findsOneWidget);
    expect(field(tester, 'project-folder'), '/x/Proje Bir');
    await tester.tap(find.byKey(const Key('add-confirm')));
    await tester.pumpAndSettle();
    expect(adds(cli).single,
        ['project', 'add', 'proje_bir', '--path', '/x/Proje Bir', '--prio', '2', '--reports', '.flarmony-reports', '--title', 'Proje Bir']);
    expect(find.byKey(const Key('add-error')), findsOneWidget, reason: 'the answer stays until the owner changes something');
    expect(find.descendant(of: find.byKey(const Key('add-error')), matching: find.textContaining('is not a folder')), findsOneWidget);
    expect(find.byKey(const Key('message')), findsNothing, reason: 'said in the window, not again in a note under it');
    expect(find.byKey(const Key('add-confirm')), findsOneWidget, reason: 'the window stays open');
    cli.addResult = const CliResult(0, 'ADDED proje_bir');
    await tester.tap(find.byKey(const Key('add-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-confirm')), findsNothing);
    expect(m.tab, 1);
    expect(m.selectedProject, 'proje_bir');
  });

  uiTest('Ekle, a new project (3.0.114, as on the Mac): only a name; flarmony project new makes its folder', (tester) async {
    final cli = AddCli()..addResult = const CliResult(0, 'ADDED proje-iki');
    final m = await openApp(tester, cli, (start) async => fail('no folder is picked'));
    await tester.tap(find.byKey(const Key('add-project')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('project-folder')), findsNothing);
    expect(tester.widget<MacButton>(find.byKey(const Key('add-confirm'))).onPressed, isNull, reason: 'no name yet');
    await tester.enterText(find.byKey(const Key('project-name')), 'proje-iki');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-folder')), findsOneWidget);
    expect(find.textContaining('proje-iki', findRichText: true), findsWidgets);
    await tester.tap(find.byKey(const Key('add-confirm')));
    await tester.pumpAndSettle();
    expect(adds(cli).single, ['project', 'new', 'proje-iki', '--prio', '2', '--reports', '.flarmony-reports']);
    expect(find.byKey(const Key('add-confirm')), findsNothing);
    expect(m.tab, 1);
    expect(m.selectedProject, 'proje-iki');
  });

  uiTest('Ekle, a new project whose folder is there already (3.0.115): said in Turkish, added as it is in one click', (tester) async {
    final cli = AddCli()
      ..newResult = const CliResult(2,
          'flarmony: /home/u/test already exists: add it as an existing project (flarmony project add test --path /home/u/test)')
      ..addResult = const CliResult(0, 'ADDED test');
    final m = await openApp(tester, cli, (start) async => fail('no folder is picked'));
    await tester.tap(find.byKey(const Key('add-project')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('project-name')), 'test');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-existing')), findsOneWidget);
    expect(find.textContaining('flarmony project add', findRichText: true), findsNothing, reason: 'no CLI line for the owner');
    expect(find.textContaining('/home/u/test', findRichText: true), findsWidgets);
    expect(find.byKey(const Key('add-confirm')), findsOneWidget, reason: 'the window stays');
    await tester.tap(find.byKey(const Key('add-existing')));
    await tester.pumpAndSettle();
    expect(adds(cli).last,
        ['project', 'add', 'test', '--path', '/home/u/test', '--prio', '2', '--reports', '.flarmony-reports']);
    expect(find.byKey(const Key('add-confirm')), findsNothing);
    expect(m.tab, 1);
    expect(m.selectedProject, 'test');
  });

  test('the folder in "already exists" (lib/22), and nothing in other lines', () {
    expect(existsIn('/home/u/my dir/test already exists: add it as an existing project (flarmony project add test --path x)'),
        '/home/u/my dir/test');
    expect(existsIn('flarmony: /home/u/t already exists: add it as an existing project (flarmony project add t --path x)'), '/home/u/t',
        reason: "flarmony's own words, as the Mac app shows them");
    expect(existsIn("--path: '/x' is not a folder"), isNull);
  });

  test("a project name from its folder (Swift's suggestedName): spaces _, Turkish letters plain, nothing else kept", () {
    expect(projectNameFrom(r'C:\Users\S\Çalışma Alanı'), 'calisma_alani');
    expect(projectNameFrom(r'\\wsl.localhost\Ubuntu\home\s\qr_dump\'), 'qr_dump');
    expect(projectNameFrom('/home/s/Lets Work/'), 'lets_work');
    expect(projectNameFrom('/home/s/my.app (2)'), 'myapp_2');
    expect(onWindowsDrive(r'C:\work\x'), isTrue);
    expect(onWindowsDrive(r'\\wsl.localhost\Ubuntu\home\s\p'), isFalse);
  });

  test('brief\'s codes in words, as the Mac app says them (not "Makine: health claude")', () {
    Lang.pick = 'en';
    addTearDown(() => Lang.pick = null);
    expect(const AttentionItem('orange', 'health', '', 'claude', '').text, isNot(contains('health')));
    expect(const AttentionItem('orange', 'gate', 'p', 'T5', '').text, contains('T5'));
    expect(problemText('flarmony: line 1: /home/x/flarmony/bin/flarmony: No such file or directory'),
        contains('Flarmony is not installed on this computer'));
  });

  test('a tool not installed and not needed here: no warning; one needed and missing: a warning (3.0.112, 3.0.119)', () {
    final m = MotorInfo.parse('M|agy|Antigravity CLI||missing|-|no|executor|no\n'
        'M|claude|Claude Code||missing|-|yes|executor|yes\n'
        'M|codex|Codex|/x/codex|in|-|no|executor|yes\n');
    expect(m.map(motorWarns), [false, true, false]);
  });

  test('brief: the budget, the running tasks, a project\'s run and settings', () {
    final b = Snapshot.parse('v|1\nbudget|tight\nslots|1|2\ndisp|1|40|1\nrun|p|ended|rc=0|300|-\nps|p|5|9-18|0|codex|off|local|owner|-|codex|5\nqd|p|2|-|1|8\n');
    expect(b.budget, 'tight');
    expect([b.working, b.maxActive, b.dispatchAge], [1, 2, 40]);
    expect(b.runs['p']!.detail, 'rc=0');
    expect([b.projSet['p']!.agent, b.projSet['p']!.reviewer, b.projSet['p']!.runner, b.projSet['p']!.hours], ['codex', 'codex', 'local', '9-18']);
    expect(b.queues['p']!.queued, 2);
  });
}
