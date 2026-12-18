// The audit page as the Mac app draws it (Audit.swift `AuditTab`, `SpotCheckCard`, `SpotCheckRow`; PLAN-FLUTTER D2b):
// the picks with who rated them and what waits, the owner's rating raised, the auditor's reasons and the summary from
// their files, each project's auditor with a way to its Settings tab, the last 30 days.
import 'package:flarmony_desktop/src/app.dart';
import 'package:flarmony_desktop/src/cli.dart';
import 'package:flarmony_desktop/src/clock.dart';
import 'package:flarmony_desktop/src/controls.dart';
import 'package:flarmony_desktop/src/model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const now = 1796083200 + 8 * 3600;

const picks = [
  'ps|gamma|-|-|0|claude|off|cloud|codex|gpt-6.2-astra|claude|5',
  'rate|gamma|G1|bad|codex|wait|Q9|codex|gpt-6.2-astra',
  'rate|gamma|G2|good|owner|done|-|codex|gpt-6.2-astra',
  'rate|gamma|G3|-|-|queued|-|codex|-',
];

Future<Model> audit(WidgetTester tester, FakeCli cli, {FakeHost? host}) async {
  tester.view.physicalSize = const Size(1400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final m = fakeModel(cli, host);
  await tester.pumpWidget(FlarmonyApp(model: m, autoStart: false));
  await m.refresh();
  await m.refreshUsage();
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('page-6')));
  await tester.pumpAndSettle();
  return m;
}

Finder status(String task) => find.byKey(Key('pick-status-gamma-$task'));

void main() {
  setUp(() => Clock.fixedNow = now);
  tearDown(() => Clock.fixedNow = null);

  uiTest('the picks: who rated them, what waits for you, your rating raised; a rating runs flarmony rate', (tester) async {
    final cli = FakeCli(snap(brief: picks));
    await audit(tester, cli);
    expect(find.text('Audit on in 1 projects · 1 tasks wait for your rating'), findsOneWidget);
    expect(find.text('3 tasks'), findsOneWidget);
    expect(tester.widget<Text>(status('G1')).data, 'Codex said "bad"; waiting for your answer (Q9, in Questions). You can rate it here too; your rating is the final one.');
    expect(tester.widget<Text>(status('G2')).data, 'Your rating: iyi.');
    expect(tester.widget<Text>(status('G3')).data, "Codex will rate it (when the reviewer's summary comes, or two hours later at the latest).");
    expect(find.text('Codex: bad'), findsOneWidget);
    expect(find.text('Auditor: Codex · gpt-6.2-astra'), findsNWidgets(2));
    expect(tester.widget<MacButton>(find.byKey(const Key('rate-gamma-G2-good'))).style, MacStyle.prominent, reason: 'your own rating');
    expect(tester.widget<MacButton>(find.byKey(const Key('rate-gamma-G1-bad'))).style, MacStyle.bordered, reason: "the auditor's is not raised");
    await tester.tap(find.byKey(const Key('rate-gamma-G1-ok')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'rate').single, ['rate', 'gamma', 'G1', 'ok']);
  });

  uiTest("the auditor's reasons and the summary come from their files; no summary yet says so", (tester) async {
    final host = FakeHost();
    host.texts['/x/gamma/.flarmony-reports/denetim/G1.md'] = 'RATING: bad\n# Why\nThe **tests** were `skipped`.';
    host.texts['/x/gamma/.flarmony-reports/ozet/G1.md'] = 'It adds the price table.';
    await audit(tester, FakeCli(snap(brief: picks)), host: host);
    expect(find.byKey(const Key('pick-reasons-gamma-G1')), findsOneWidget);
    expect(find.byKey(const Key('pick-reasons-gamma-G2')), findsNothing);
    await tester.tap(find.text("The auditor's reasons"));
    await tester.pumpAndSettle();
    expect(find.text('The tests were skipped.', findRichText: true), findsOneWidget);
    expect(find.textContaining('RATING'), findsNothing);
    await tester.tap(find.text('Summary'));
    await tester.pumpAndSettle();
    expect(find.text('It adds the price table.', findRichText: true), findsOneWidget);
    expect(find.textContaining('No summary yet'), findsNWidgets(2), reason: 'G2 and G3');
  });

  uiTest("each project's auditor, its Settings tab one click away; the last 30 days", (tester) async {
    final cli = FakeCli(snap(brief: picks));
    cli.answers['score'] = const CliResult(0, 'S|gamma|5|6|83|4|1|80|0|1|2.5|3|0|0|9|1|4|2|1|3|1|1|0|0\n');
    final m = await audit(tester, cli);
    expect(find.text('Codex · gpt-6.2-astra · %5'), findsOneWidget);
    expect(find.text('Good 4 · Okay 2 · Bad 1'), findsOneWidget);
    expect(find.text("4 of them are the auditors'; 1 wait for your rating."), findsOneWidget);
    await tester.tap(find.byKey(const Key('audit-settings-gamma')));
    await tester.pumpAndSettle();
    expect(m.tab, 1);
    expect(m.selectedProject, 'gamma');
    expect(m.prefs.projectSection, 'settings');
  });

  uiTest('no picks: the card says how tasks get picked', (tester) async {
    await audit(tester, FakeCli(snap()));
    expect(find.byKey(const Key('audit-none')), findsOneWidget);
    expect(find.text('Audit on in 0 projects'), findsOneWidget);
  });
}
