// 3.0.145 (the owner, 2 Jan 2027: "why does it not start the project with a capital … show its name as it was written"):
// the app shows a project by the name its owner wrote; commands and files go by its id.
import 'package:flarmony_desktop/src/app.dart';
import 'package:flarmony_desktop/src/menu.dart';
import 'package:flarmony_desktop/src/model.dart';
import 'package:flarmony_desktop/src/records.dart';
import 'package:flarmony_desktop/src/words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const bare = 'P|gamma|2|/x/gamma|.flarmony-reports|-|-|-|-|-';

String named(String title, {List<String> brief = const [], List<String> asks = const []}) =>
    snap(brief: brief, asks: asks).replaceFirst(bare, '$bare|$title');

Future<Model> open(WidgetTester tester, FakeCli cli) async {
  tester.view.physicalSize = const Size(1400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final m = fakeModel(cli);
  await tester.pumpWidget(FlarmonyApp(model: m, autoStart: false));
  await m.refresh();
  await tester.pumpAndSettle();
  return m;
}

void main() {
  tearDown(() => ProjectNames.titles = const {});

  test('the record: its last field, empty or not there in an older flarmony', () {
    expect(ProjectItem.parse('$bare|Top Çizimi').single.title, 'Top Çizimi');
    expect(ProjectItem.parse('$bare|').single.title, '');
    expect(ProjectItem.parse(bare).single.title, '');
  });

  uiTest('the name as it was written: on every page, in the menu and in what the app says', (tester) async {
    final cli = FakeCli(named('Top Çizimi', brief: ['att|amber|asks|-|1|1'], asks: [askLine('Q7')]));
    final m = await open(tester, cli);
    Finder on(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.text('Top Çizimi'));
    expect(on('side-gamma'), findsOneWidget);
    expect(on('wait-gamma'), findsOneWidget);
    expect(find.text('gamma'), findsNothing, reason: 'the overview');
    expect(menuLines(m).map((l) => '$l').join('\n'), contains('Top Çizimi: '));
    m.openAsks();
    await tester.pumpAndSettle();
    expect(find.textContaining('Top Çizimi · Q7'), findsOneWidget);
    for (final tab in [0, 2, 3, 4, 5, 6]) {
      m.tab = tab;
      m.notify('');
      await tester.pumpAndSettle();
      expect(find.text('gamma'), findsNothing, reason: 'page $tab');
    }
    m.openProject('gamma');
    await tester.pumpAndSettle();
    expect(find.text('Top Çizimi'), findsNWidgets(2), reason: 'the list on the left and the page');
    await m.setCap('gamma', 3);
    expect(m.message, 'Top Çizimi: at most 3 tasks a day.');
    expect(cli.calls.any((c) => c.join(' ') == 'project set gamma cap 3'), isTrue, reason: 'commands go by the id');
  });

  uiTest('Settings of a project: the shown name is changed there; emptied, the id comes back', (tester) async {
    final cli = FakeCli(named('Top'));
    final m = await open(tester, cli);
    m.prefs.projectSection = 'settings';
    m.openProject('gamma');
    await tester.pumpAndSettle();
    expect(find.text('Its name in folders and commands: gamma'), findsOneWidget);
    final box = find.byKey(const Key('title-gamma')), save = find.byKey(const Key('title-save-gamma'));
    await tester.enterText(box, 'Top Çizimi');
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    List<List<String>> sets() => cli.calls.where((c) => c.length > 3 && c[1] == 'set' && c[3] == 'title').toList();
    expect(sets().last, ['project', 'set', 'gamma', 'title', 'Top Çizimi']);
    expect(m.message, 'It is now shown as "Top Çizimi".');
    await tester.enterText(box, '');
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(sets().last, ['project', 'set', 'gamma', 'title', '-']);
  });

  test('a project without one is shown by its id', () {
    ProjectNames.keep(ProjectItem.parse('$bare\nP|delta|2|/x/d|r|-|-|-|-|-|Delta'));
    expect([shownName('gamma'), shownName('delta'), shownName('_mac')], ['gamma', 'Delta', '_mac']);
    expect(healthText('transcripts:delta', ''), startsWith('Delta '));
  });
}
