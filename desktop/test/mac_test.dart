// The macOS app's parts that Dart decides (PLAN-FLUTTER D3, 3.0.120): the menu bar's menu as MenuBar.swift draws it
// (the tray's on Windows and Linux too), the native side's presence words, the Swift app's settings taken once, the
// app's own build stamp on the settings page.
import 'dart:io';

import 'package:flarmony_desktop/src/clock.dart';
import 'package:flarmony_desktop/src/mac.dart';
import 'package:flarmony_desktop/src/menu.dart';
import 'package:flarmony_desktop/src/prefs.dart';
import 'package:flarmony_desktop/src/presence.dart';
import 'package:flarmony_desktop/src/records.dart';
import 'package:flarmony_desktop/src/settings_page.dart';
import 'package:flarmony_desktop/src/words.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  setUp(() => Clock.fixedNow = 1796083200 + 8 * 3600);
  tearDown(() => Clock.fixedNow = null);

  test("the menu: what needs the owner, each project's line, Open, Settings, questions, new tasks, Refresh, Quit", () async {
    final m = fakeModel(FakeCli(snap(brief: ['budget|tight', 'att|orange|asks|gamma|1', 'asks|gamma|1'], asks: [askLine('Q1')])));
    await m.refresh();
    final lines = menuLines(m);
    final said = lines.map((l) => l.toString()).toList();
    expect(said.first, 'Waiting on you: 1');
    expect(said[1], startsWith('• '));
    expect(said, contains(startsWith('gamma: ')));
    expect(said.sublist(said.indexOf('[Open Flarmony]')), [
      '[Open Flarmony]',
      '[Settings]',
      '[Open the questions]',
      '[New tasks: ${budgetName('tight')}]',
      '[Refresh]',
      '—',
      '[Quit]',
    ]);
    final budget = lines.firstWhere((l) => l.key == 'budget');
    expect(budget.children.map((c) => c.key), ['budget:normal', 'budget:tight', 'budget:stop']);
    expect(budget.children.where((c) => c.label.startsWith('✓ ')).single.key, 'budget:tight', reason: 'the one in use is ticked');
    expect(lines.where((l) => l.key.isEmpty && !l.separator).every((l) => l.children.isEmpty), isTrue, reason: 'text lines are not clicked');
  });

  test('the menu before anything was read: "Could not read Flarmony" first, all is well; no questions line', () {
    final m = fakeModel(FakeCli());
    final said = menuLines(m).map((l) => l.toString()).toList();
    expect(said.take(2), ['Could not read Flarmony', 'All is well']);
    expect(said, isNot(contains('[Open the questions]')));
    expect(m.snap.menuTitle, '!', reason: "beside the icon: '!' when it was not read");
  });

  test("a project's line: its state, and the state's few words when it has them", () {
    final m = fakeModel(FakeCli());
    expect(menuProjectLine('gamma', m.snap.state('gamma')), startsWith('gamma: '));
    expect(menuProjectLine('gamma', m.snap.state('gamma')), isNot(contains(' · ')));
  });

  test("the native side's words for who sees the app", () {
    expect(Mac.presenceOf('window'), Presence.window);
    expect(Mac.presenceOf('menuBar'), Presence.menuBar);
    expect(Mac.presenceOf('away'), Presence.away);
    expect(Mac.presenceOf('x'), isNull);
    expect(Mac.presenceOf(null), isNull);
  });

  test("the Swift app's settings: taken once, each only where this file has none, only texts and lists of texts", () {
    final dir = Directory.systemTemp.createTempSync('flarmony-prefs');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = File('${dir.path}/desktop.json');
    final p = Prefs.load(f)..appearance = 'dark';
    final n = p.adopt({
      'lang': 'tr',
      'appearance': 'light',
      'projectOrder': ['beta', 'gamma', 3],
      'timelineHidden': <Object?>[],
      'lastQuestionsDay': '2026-12-18',
      'NSWindow Frame FlarmonyMain': '0 0 1180 780',
      'tzOffset': 10800,
    });
    expect(n, 4, reason: 'lang, projectOrder, timelineHidden, lastQuestionsDay; appearance was set here');
    expect(p.appearance, 'dark');
    expect(p.lang, 'tr');
    expect(p.projectOrder, ['beta', 'gamma']);
    expect(p.lastQuestionsDay, '2026-12-18');
    expect(p.movedFrom, 'com.letsworktr.flarmony');
    final again = Prefs.load(f);
    expect(again.lang, 'tr', reason: 'kept in the file');
    expect(again.adopt({'asksFilter': 'gamma'}), 0, reason: 'only once');
    expect(again.asksFilter, '*');
  });

  test("the app's own build stamp (Settings.swift's appVersion); '?' in a build without one", () {
    expect(appVersionText('3.0.120', 'abc1234567'), '3.0.120 (abc1234567)');
    expect(appVersionText('3.0.120', ''), '3.0.120');
    expect(appVersionText('', ''), '?');
  });

  test('Windows and Linux: an app older than its Flarmony says how the new one comes (3.0.124)', () {
    Lang.pick = 'en';
    addTearDown(() => Lang.pick = null);
    expect([versionOlder('3.0.9', '3.0.10'), versionOlder('3.0.124', '3.0.124'), versionOlder('3.1.0', '3.0.200')], [true, false, false]);
    expect(versionOlder('?', '3.0.1'), isFalse, reason: 'a build without its stamp says nothing');
    expect(appBehindText('3.0.124', '3.0.124', windows: true), isNull);
    expect(appBehindText('', '3.0.124', windows: true), isNull);
    expect(appBehindText('3.0.125', '3.0.124', windows: true), isNull, reason: 'a newer app is not behind');
    expect(appBehindText('3.0.113', '3.0.124', windows: true), startsWith('This app is 3.0.113, Flarmony 3.0.124. The new app comes with Flarmony-Setup.exe'));
    expect(appBehindText('3.0.113', '3.0.124', windows: false), contains('build the app again from desktop/'));
  });
}
