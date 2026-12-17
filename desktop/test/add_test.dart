// 3.0.112 (the owner, 17 Dec 2026, on the first Windows install: "I added a project and nothing appeared"; "this UI is
// nothing like the Mac's"): "Ekle" picks a folder and keeps flarmony's answer in its window; the words the Mac app says.
import 'package:flarmony_desktop/src/add_project.dart';
import 'package:flarmony_desktop/src/app.dart';
import 'package:flarmony_desktop/src/attention.dart';
import 'package:flarmony_desktop/src/cli.dart';
import 'package:flarmony_desktop/src/pages.dart';
import 'package:flarmony_desktop/src/records.dart';
import 'package:flarmony_desktop/src/words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class AddCli implements Cli {
  final List<List<String>> calls = [];
  CliResult addResult = const CliResult(2, "flarmony: --path: '/x/Proje Bir' is not a folder");

  @override
  Future<CliResult> run(List<String> args) async {
    calls.add(args);
    if (args.first == 'snapshot') return const CliResult(0, '@@flarmony 0\n@@brief 0\nv|1\nowner|Deniz|ASK_DENIZ.md|English\n@@end\n');
    if (args.first == 'project') return addResult;
    return const CliResult(0, '');
  }
}

void main() {
  testWidgets('Ekle: the picked folder names the project; what flarmony says stays in the window; added, its page opens', (tester) async {
    final cli = AddCli();
    await tester.pumpWidget(FlarmonyApp(cli: cli, autoStart: false, pickFolder: (start) async => '/x/Proje Bir'));
    final home = tester.state<HomeState>(find.byType(Home));
    await home.widget.model.refresh();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-project')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pick-folder')), findsNothing, reason: '3.0.114: a new project first, by its name alone');
    await tester.tap(find.byKey(const Key('add-kind-existing')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick-folder')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const Key('project-name'))).controller!.text, 'proje-bir');
    expect(tester.widget<TextField>(find.byKey(const Key('project-folder'))).controller!.text, '/x/Proje Bir');
    await tester.tap(find.byKey(const Key('add-confirm')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'project').single, ['project', 'add', 'proje-bir', '--path', '/x/Proje Bir']);
    expect(find.byKey(const Key('add-error')), findsOneWidget, reason: 'the answer stays until the owner changes something');
    expect(find.textContaining('is not a folder'), findsOneWidget);
    expect(find.text('Add a project'), findsOneWidget, reason: 'the window stays open');
    cli.addResult = const CliResult(0, 'ADDED proje-bir');
    await tester.tap(find.byKey(const Key('add-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Add a project'), findsNothing);
    expect(home.page, 5);
    expect(home.project, 'proje-bir');
  });

  testWidgets('Ekle, a new project (3.0.114, as on the Mac): only a name; flarmony project new makes its folder', (tester) async {
    final cli = AddCli()..addResult = const CliResult(0, 'ADDED proje-iki');
    await tester.pumpWidget(FlarmonyApp(cli: cli, autoStart: false, pickFolder: (start) async => fail('no folder is picked')));
    final home = tester.state<HomeState>(find.byType(Home));
    await home.widget.model.refresh();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-project')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('project-folder')), findsNothing);
    expect(tester.widget<FilledButton>(find.byKey(const Key('add-confirm'))).onPressed, isNull, reason: 'no name yet');
    await tester.enterText(find.byKey(const Key('project-name')), 'proje-iki');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-folder')), findsOneWidget);
    expect(find.textContaining('proje-iki', findRichText: true), findsWidgets);
    await tester.tap(find.byKey(const Key('add-confirm')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'project').single, ['project', 'new', 'proje-iki']);
    expect(find.text('Add a project'), findsNothing);
    expect(home.page, 5);
    expect(home.project, 'proje-iki');
  });

  test('a project name from its folder: Turkish letters plain, the rest a dash', () {
    expect(projectNameFrom(r'C:\Users\S\Çalışma Alanı'), 'calisma-alani');
    expect(projectNameFrom(r'\\wsl.localhost\Ubuntu\home\s\qr_dump\'), 'qr_dump');
    expect(projectNameFrom('/home/s/Lets Work/'), 'lets-work');
    expect(onWindowsDrive(r'C:\work\x'), isTrue);
    expect(onWindowsDrive(r'\\wsl.localhost\Ubuntu\home\s\p'), isFalse);
  });

  test('brief\'s codes in words, as the Mac app says them (not "Makine: health claude")', () {
    Words.turkish = false;
    expect(const Attention('orange', 'health', '', 'claude', '').text, 'Claude Code was not found; background tasks do not start.');
    expect(const Attention('orange', 'gate', 'p', 'T5', '').text, contains('T5 is done but its tests failed'));
    expect(problemText('flarmony: line 1: /home/x/flarmony/bin/flarmony: No such file or directory'),
        contains('Flarmony is not installed on this computer'));
  });

  test('a tool not installed and not needed here: a dash, not a tick; one needed and missing: a warning', () {
    const idle = Motor('agy', 'Antigravity CLI', '', 'missing', null, false, ['executor'], false);
    const needed = Motor('claude', 'Claude Code', '', 'missing', null, true, ['executor'], true);
    const ready = Motor('codex', 'Codex', '/x/codex', 'in', null, false, ['executor'], true);
    expect(motorIcon(idle), Icons.remove_circle_outline);
    expect(motorIcon(needed), Icons.warning_amber_rounded);
    expect(motorIcon(ready), Icons.check_circle_outline);
  });

  test('brief: the budget, the running tasks, a project\'s run and settings', () {
    final b = Brief.parse('v|1\nbudget|tight\nslots|1|2\ndisp|1|40|1\nrun|p|ended|rc=0|300|-\nps|p|5|9-18|0|codex|off|local|owner|-|codex|5\nqd|p|2|-|1|8\n');
    expect(b.budget, 'tight');
    expect([b.working, b.maxActive, b.dispAge], [1, 2, 40]);
    expect(b.runs['p']!.detail, 'rc=0');
    expect([b.projSet['p']!.agent, b.projSet['p']!.reviewer, b.projSet['p']!.runner, b.projSet['p']!.hours], ['codex', 'codex', 'local', '9-18']);
    expect(b.queues['p']!.queued, 2);
  });
}
