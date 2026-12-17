// The owner's rules for the questions page (the Mac app's UIDEC list), on the Flutter app.
import 'package:flarmony_desktop/src/app.dart';
import 'package:flarmony_desktop/src/cli.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeCli implements Cli {
  FakeCli(this.snapshot);

  String snapshot;
  final List<List<String>> calls = [];

  @override
  Future<CliResult> run(List<String> args) async {
    calls.add(args);
    if (args.first == 'snapshot') return CliResult(0, snapshot);
    return const CliResult(0, 'ANSWERED');
  }
}

String snap(List<String> asks) => [
      '@@flarmony 0',
      '@@brief 0',
      'v|1',
      'owner|Deniz|ASK_DENIZ.md|English',
      'st|gamma|asks|1|',
      '@@projects',
      'P|gamma|2|/x/gamma|.flarmony-reports|-|-|-|-|-',
      '@@progress gamma',
      '@@events',
      '@@asks',
      ...asks,
      '@@end',
      '',
    ].join('\n');

const q1 = 'A|gamma|Q1|2026-12-05|G1|open|Which price?|for the plan|A) 49 TL B) 59 TL|A|||||1796000000|';
const q2 = 'A|gamma|Q2|2026-12-05|G2|open|Ship it?|it is done|A) yes B) not yet|B|||||1796000100|';

void main() {
  testWidgets('an option fills the box and sends nothing; Send sends', (tester) async {
    final cli = FakeCli(snap([q1]));
    await tester.pumpWidget(FlarmonyApp(cli: cli, autoStart: false));
    final home = tester.state<HomeState>(find.byType(Home));
    await home.widget.model.refresh();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Questions'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('option-gamma/Q1-B')));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byKey(const Key('answer-gamma/Q1')));
    expect(field.controller!.text, 'B) 59 TL');
    expect(cli.calls.where((c) => c.first == 'asks'), isEmpty);
    await tester.tap(find.byKey(const Key('send-gamma/Q1')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'asks').single, ['asks', 'answer', 'gamma', 'Q1', 'B) 59 TL']);
  });

  testWidgets('a question that comes in does not change the page', (tester) async {
    final cli = FakeCli(snap([q1]));
    await tester.pumpWidget(FlarmonyApp(cli: cli, autoStart: false));
    final home = tester.state<HomeState>(find.byType(Home));
    await home.widget.model.refresh();
    await tester.pumpAndSettle();
    expect(home.page, 0);
    cli.snapshot = snap([q1, q2]);
    await home.widget.model.refresh();
    await tester.pumpAndSettle();
    expect(home.page, 0);
    expect(find.byKey(const Key('notice')), findsOneWidget);
  });

  testWidgets('Cevapla on a project opens that project\'s questions (the owner, 29 Nov)', (tester) async {
    final cli = FakeCli(snap([q1]));
    await tester.pumpWidget(FlarmonyApp(cli: cli, autoStart: false));
    final home = tester.state<HomeState>(find.byType(Home));
    await home.widget.model.refresh();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('answer-gamma')));
    await tester.pumpAndSettle();
    expect(home.page, 1);
    expect(home.asksFilter, 'gamma');
    expect(find.byKey(const Key('answer-gamma/Q1')), findsOneWidget);
  });

  testWidgets('the sidebar: "Ekle" as a word, the weekly audit its own page (26 and 30 Nov)', (tester) async {
    final cli = FakeCli(snap([]));
    await tester.pumpWidget(FlarmonyApp(cli: cli, autoStart: false));
    expect(find.descendant(of: find.byKey(const Key('add-project')), matching: find.text('Add')), findsOneWidget);
    expect(find.text('Audit'), findsOneWidget, reason: 'its own page, "Audit" since 3.0.99 (no weekly auditor)');
  });

  testWidgets('what waits on the owner: one line per project (30 Nov)', (tester) async {
    final cli = FakeCli(snap([q1]).replaceFirst('st|gamma|asks|1|', 'st|gamma|asks|1|\natt|red|gate|gamma|G9\natt|orange|asks|gamma|1'));
    await tester.pumpWidget(FlarmonyApp(cli: cli, autoStart: false));
    final home = tester.state<HomeState>(find.byType(Home));
    await home.widget.model.refresh();
    await tester.pumpAndSettle();
    // one pill for gamma, its question and its alert together (3.0.112: as on the Mac)
    final lines = find.descendant(of: find.byKey(const Key('wait-lines')), matching: find.byKey(const Key('wait-gamma')));
    expect(lines, findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('wait-gamma')), matching: find.text('1 questions, 1 alerts')), findsOneWidget);
  });

  testWidgets('the questions header stays above the list', (tester) async {
    final cli = FakeCli(snap([q1, q2]));
    await tester.pumpWidget(FlarmonyApp(cli: cli, autoStart: false));
    final home = tester.state<HomeState>(find.byType(Home));
    await home.widget.model.refresh();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Questions'));
    await tester.pumpAndSettle();
    final header = find.byKey(const Key('questions-header'));
    final list = find.byKey(const Key('questions-list'));
    expect(header, findsOneWidget);
    expect(find.descendant(of: list, matching: header), findsNothing);
  });

  testWidgets('a project\'s roles: every tool found here is offered; Codex asks first, then runs project set (3.0.99)', (tester) async {
    final motors = [
      '@@motors',
      'M|claude|Claude Code|/x/claude|in|-|yes|executor reviewer second-opinion auditor|yes|executor:1 reviewer:1 second:0 auditor:0 appraisal:0',
      'M|codex|Codex|/x/codex|out|-|no|executor reviewer second-opinion auditor appraisal|no|executor:0 reviewer:0 second:0 auditor:1 appraisal:0',
      'R|gamma|claude|claude|codex|codex|cloud|off|5',
    ].join('\n');
    final cli = FakeCli(snap([]).replaceFirst('@@end', '$motors\n@@end'));
    await tester.pumpWidget(FlarmonyApp(cli: cli, autoStart: false));
    final home = tester.state<HomeState>(find.byType(Home));
    await home.widget.model.refresh();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('side-gamma'))); // a project's roles are on its page, Settings tab (3.0.112)
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-3')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('executor-gamma')), findsOneWidget, reason: 'Codex is found: no switch of its own any more');
    expect(find.byKey(const Key('reviewer-gamma')), findsNothing, reason: 'its reviewer is in the cloud: Claude only');
    expect(find.text('Reviewer: Claude Code'), findsOneWidget);
    expect(find.byKey(const Key('second-gamma')), findsOneWidget);
    expect(find.byKey(const Key('auditor-gamma')), findsOneWidget);
    expect(find.byKey(const Key('audit-gamma')), findsOneWidget, reason: 'an auditor: its share');
    await tester.tap(find.byKey(const Key('executor-gamma')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Codex').last);
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'project'), isEmpty, reason: 'Codex asks first');
    await tester.tap(find.byKey(const Key('role-confirm')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'project').single, ['project', 'set', 'gamma', 'executor', 'codex']);
  });

  testWidgets('Claude Code as the second opinion and the auditor of a project on Codex; the AI tools in Settings (3.0.99)', (tester) async {
    final motors = [
      '@@motors',
      'M|claude|Claude Code|/x/claude|in|-|yes|executor reviewer second-opinion auditor|yes|executor:0 reviewer:1 second:0 auditor:0 appraisal:0',
      'M|codex|Codex|/x/codex|out|-|no|executor reviewer second-opinion auditor appraisal|yes|executor:1 reviewer:0 second:0 auditor:0 appraisal:0',
      'R|gamma|codex|claude|off|-|local|off|5',
    ].join('\n');
    final cli = FakeCli(snap([]).replaceFirst('@@end', '$motors\n@@end'));
    await tester.pumpWidget(FlarmonyApp(cli: cli, autoStart: false));
    final home = tester.state<HomeState>(find.byType(Home));
    await home.widget.model.refresh();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('side-gamma'))); // a project's roles are on its page, Settings tab (3.0.112)
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-3')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reviewer-gamma')), findsOneWidget, reason: 'its reviewer is on this machine');
    expect(find.text("Flarmony cannot check Codex's steps before they run"), findsOneWidget);
    expect(find.byKey(const Key('audit-gamma')), findsNothing, reason: 'no auditor: no share');
    await tester.tap(find.byKey(const Key('second-gamma')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Claude Code').last);
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'project').single, ['project', 'set', 'gamma', 'second', 'claude']);
    await tester.tap(find.byKey(const Key('auditor-gamma')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Claude Code').last);
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'project').last, ['project', 'set', 'gamma', 'auditor', 'claude']);
    await tester.tap(find.byKey(const Key('page-4')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('motor-claude')), findsOneWidget);
    expect(find.byKey(const Key('motor-codex')), findsOneWidget);
    expect(find.textContaining('not logged in'), findsOneWidget);
    expect(find.textContaining('tasks in 1 projects'), findsOneWidget, reason: 'what each tool does now');
  });

  testWidgets('the Antigravity CLI is offered once its guard is proven here; a pick runs project set (M3)', (tester) async {
    final motors = [
      '@@motors',
      'M|claude|Claude Code|/x/claude|in|-|yes|executor reviewer auditor|yes',
      'M|agy|Antigravity CLI|/x/agy|in|-|yes|executor second-opinion auditor|no',
      'R|gamma|claude|claude|owner|owner|cloud',
    ].join('\n');
    final cli = FakeCli(snap([]).replaceFirst('st|gamma|asks|1|', 'st|gamma|asks|1|\ncfg|agy|ready')
        .replaceFirst('@@end', '$motors\n@@end'));
    await tester.pumpWidget(FlarmonyApp(cli: cli, autoStart: false));
    final home = tester.state<HomeState>(find.byType(Home));
    await home.widget.model.refresh();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('side-gamma'))); // a project's roles are on its page, Settings tab (3.0.112)
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('executor-gamma')));
    await tester.pumpAndSettle();
    expect(find.text('Codex'), findsNothing, reason: 'Codex is not found here');
    await tester.tap(find.text('Antigravity CLI').last);
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'project').single, ['project', 'set', 'gamma', 'executor', 'agy']);
  });

  testWidgets('a project on the Antigravity CLI whose guard is not proven: said, and Claude Code can be picked back', (tester) async {
    final motors = [
      '@@motors',
      'M|claude|Claude Code|/x/claude|in|-|yes|executor reviewer auditor|yes',
      'M|agy|Antigravity CLI|/x/agy|unknown|-|no|executor|yes',
      'R|gamma|agy|claude|codex|-|cloud',
    ].join('\n');
    final cli = FakeCli(snap([]).replaceFirst('st|gamma|asks|1|', 'st|gamma|asks|1|\ncfg|agy|unproven')
        .replaceFirst('@@end', '$motors\n@@end'));
    await tester.pumpWidget(FlarmonyApp(cli: cli, autoStart: false));
    final home = tester.state<HomeState>(find.byType(Home));
    await home.widget.model.refresh();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('side-gamma'))); // a project's roles are on its page, Settings tab (3.0.112)
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-3')));
    await tester.pumpAndSettle();
    expect(find.text("Flarmony's check of Antigravity is not proven here: no work starts on it"), findsOneWidget);
    expect(find.byKey(const Key('executor-gamma')), findsOneWidget);
  });
}
