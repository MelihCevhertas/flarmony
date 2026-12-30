// The settings page as the Mac app draws it (Settings.swift `SettingsTab`, Roles.swift `MotorsPanelRows`;
// PLAN-FLUTTER D2b): the app's language and look, the AI tools, the pilot, the machine's check and the questions'
// hours, Flarmony itself; the owner's own panel only on the owner's install.
import 'package:flarmony_desktop/src/app.dart';
import 'package:flarmony_desktop/src/clock.dart';
import 'package:flarmony_desktop/src/model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const now = 1796083200 + 8 * 3600;

Future<Model> settings(WidgetTester tester, FakeCli cli, {FakeHost? host}) async {
  tester.view.physicalSize = const Size(1400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final m = fakeModel(cli, host);
  await tester.pumpWidget(FlarmonyApp(model: m, autoStart: false));
  await m.refresh();
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('page-5')));
  await tester.pumpAndSettle();
  return m;
}

void main() {
  setUp(() => Clock.fixedNow = now);
  tearDown(() => Clock.fixedNow = null);

  uiTest('the machine check not installed: Install; the question hours and the morning reminder from the brief', (tester) async {
    final cli = FakeCli(snap(brief: ['disp|0|-|1', 'cfg|ask_hour|9']));
    await settings(tester, cli);
    expect(find.descendant(of: find.byKey(const Key('dispatch-row')), matching: find.text('Not installed')), findsOneWidget);
    expect(find.text('09:00 and 18:00; high-risk ones at once'), findsOneWidget);
    expect(find.text('after 09:00 if a question is open'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dispatch-install')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'scheduler').single, ['scheduler', 'install']);
  });

  uiTest("each project's priority is set here (3.0.131; the owner, 30 Dec: it was a column of a file)", (tester) async {
    final cli = FakeCli(snap());
    final m = await settings(tester, cli);
    expect(find.text('Project priorities'), findsOneWidget);
    expect(find.byKey(const Key('prio-row-gamma')), findsOneWidget);
    await tester.tap(find.byKey(const Key('prio-gamma-1')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'project' && c.contains('prio')).single, ['project', 'set', 'gamma', 'prio', '1']);
    expect(m.message, 'gamma now has priority.');
    await tester.tap(find.byKey(const Key('prio-gamma-3')));
    await tester.pumpAndSettle();
    expect(cli.calls.where((c) => c.first == 'project' && c.contains('prio')).last, ['project', 'set', 'gamma', 'prio', '3']);
    expect(m.message, 'gamma is now low priority.');
  });

  uiTest('an old install: Reinstall; a current one: when it looked', (tester) async {
    await settings(tester, FakeCli(snap(brief: ['disp|1|120|0'])));
    expect(find.text('Old install'), findsOneWidget);
    expect(find.text('Reinstall'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  uiTest('the pilot is here with switches; Flarmony: its version, its folder, the guide and the README', (tester) async {
    final host = FakeHost();
    final m = await settings(tester, FakeCli(snap(brief: ['disp|1|90|1'])), host: host);
    expect(find.text('looked 1 min ago'), findsOneWidget);
    expect(find.byKey(const Key('pilot-on')), findsOneWidget);
    expect(find.text('/x/flarmony'), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-readme')));
    await tester.pumpAndSettle();
    expect(host.opened.last, '/x/flarmony/README.md');
    expect(m.showGuide, isFalse);
  });

}
