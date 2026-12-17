// The model (macapp/Sources/Model.swift): how often it reads (3.0.108, the owner 12 Dec 2026: the Mac app kept its Mac
// hot all night, reading every 15 seconds whoever could see it), the old way of reading, what it sends, and the
// settings it keeps on this machine.
import 'dart:io';

import 'package:flarmony_desktop/src/clock.dart';
import 'package:flarmony_desktop/src/cli.dart';
import 'package:flarmony_desktop/src/model.dart';
import 'package:flarmony_desktop/src/presence.dart';
import 'package:flarmony_desktop/src/prefs.dart';
import 'package:flarmony_desktop/src/words.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const events = '/s/events.log';
const askFile = '/x/gamma/.flarmony-reports/ASK_DENIZ.md';

void main() {
  test('the 15-second look: stat on the watched paths, the reads by who can see the app (3.0.108)', () async {
    final cli = FakeCli(snap().replaceFirst('@@end', '@@watch\nw|$events\na|$askFile\n@@end'));
    final host = FakeHost();
    final m = fakeModel(cli, host);
    var base = 0;
    int reads() => cli.count('snapshot') - base;
    // the first read brings the watch list; the second stamps its paths (as the Mac app: its first look reads again)
    await m.refresh();
    await m.refresh();
    base = cli.count('snapshot') - 1;
    final t0 = DateTime.now();
    await m.look(t0.add(const Duration(seconds: 15)));
    await pumpEventQueue();
    expect(reads(), 1, reason: 'the window: nothing changed, under a minute');
    host.marks[events] = '2';
    await m.look(t0.add(const Duration(seconds: 30)));
    await pumpEventQueue();
    expect(reads(), 2, reason: '… a watched path changed: read at once');
    await m.look(t0.add(const Duration(seconds: 80)));
    await pumpEventQueue();
    expect(reads(), 3, reason: '… and every minute by the clock');
    m.setPresence(Presence.menuBar);
    await pumpEventQueue();
    expect(reads(), 3, reason: 'hidden: nothing read for it');
    host.marks[events] = '3';
    await m.look(DateTime.now().add(const Duration(seconds: 20)));
    await pumpEventQueue();
    expect(reads(), 3, reason: 'only the tray: a change at most once a minute');
    await m.look(DateTime.now().add(const Duration(seconds: 70)));
    await pumpEventQueue();
    expect(reads(), 4);
    m.setPresence(Presence.away);
    host.marks[events] = '4';
    await m.look(DateTime.now().add(const Duration(days: 1)));
    await pumpEventQueue();
    expect(reads(), 4, reason: 'away: nothing, however long');
    host.marks[askFile] = '2';
    await m.look(DateTime.now().add(const Duration(seconds: 20)));
    await pumpEventQueue();
    expect(reads(), 5, reason: '… but a changed questions file is read at once');
    m.setPresence(Presence.window);
    await pumpEventQueue();
    expect(reads(), 6, reason: 'what comes into view is read at once');
  });

  test('a flarmony without snapshot, or one that failed, is read the old way, one command at a time', () async {
    final cli = FakeCli('')..snapshotCode = 2;
    cli.answers['brief'] = const CliResult(0, 'v|1\nbudget|tight\n');
    cli.answers['project list'] = const CliResult(0, 'P|gamma|2|/x/gamma|.flarmony-reports|-|-|-|-|-\n');
    cli.answers['asks'] = CliResult(0, '${askLine('Q1')}\n');
    final m = fakeModel(cli);
    await m.refresh();
    expect(m.snap.ok, isTrue);
    expect(m.snap.budget, 'tight');
    expect(m.projects.single.name, 'gamma');
    expect(cli.calls.where((c) => c.first == 'progress').single, ['progress', 'gamma', '10']);
    expect(m.asks.single.qid, 'Q1');
  });

  test('the core\'s folders from the snapshot, for the README and the setup files', () async {
    final m = fakeModel(FakeCli(snap().replaceFirst('home|/x', 'home|/x\nwsl|Ubuntu-26')));
    await m.refresh();
    expect([m.host.root, m.host.conf, m.host.home, m.host.distro], ['/x/flarmony', '/x/flarmony', '/x', 'Ubuntu-26']);
    expect(m.filesDir('gamma'), '/x/flarmony/rollout/gamma');
    expect(m.version, '0');
  });

  test('the API trigger\'s token goes to flarmony on stdin, never on its command line', () async {
    final cli = FakeCli(snap());
    final m = fakeModel(cli);
    final (ok, msg) = await m.setupFire('gamma', ' https://api.example/trigger ', ' tok-123 ');
    expect(ok, isTrue);
    final i = cli.calls.indexWhere((c) => c.first == 'reviewer');
    expect(cli.calls[i], ['reviewer', 'fire-setup', 'gamma', 'https://api.example/trigger']);
    expect(cli.inputs[i], 'tok-123\n');
    expect(cli.calls.expand((c) => c).any((a) => a.contains('tok-123')), isFalse);
    expect(msg, contains('the reviewer starts at once'));
  });

  test('a message to the reviewer says what happened to it (msg add)', () async {
    final cli = FakeCli(snap());
    cli.answers['msg'] = const CliResult(0, 'ADDED|M1\nFIRED\n');
    final m = fakeModel(cli);
    final (added, msg) = await m.sendMessage('gamma', 'look at the login');
    expect(added, isTrue);
    expect(msg, 'Sent. The reviewer started now; it answers here within a few minutes.');
    cli.answers['msg'] = const CliResult(0, 'ADDED|M2\nNOT-SET\n');
    expect((await m.sendMessage('gamma', 'x')).$2, contains("in the reviewer's next run"));
  });

  test('a button that fails says flarmony\'s words, without "flarmony: "; a success goes by itself', () async {
    final cli = FakeCli(snap());
    cli.answers['budget'] = const CliResult(2, 'flarmony: budget: tight, normal or stop');
    final m = fakeModel(cli);
    await m.setBudget('x');
    expect([m.message, m.messageError], ['budget: tight, normal or stop', true]);
    cli.answers['budget'] = const CliResult(0, '');
    await m.setBudget('tight');
    expect([m.message, m.messageError], ['New tasks: Priority only', false]);
  });

  test('the add-project window\'s commands: a new one in the home folder, an existing one by its folder (3.0.42)', () async {
    final cli = FakeCli(snap());
    final m = fakeModel(cli);
    await m.addProject(name: 'p1', parent: '');
    await m.addProject(name: 'p2', path: '/x/p2', prio: 1, note: 'n');
    final p = cli.calls.where((c) => c.first == 'project').toList();
    expect(p[0], ['project', 'new', 'p1', '--prio', '2', '--reports', '.flarmony-reports']);
    expect(p[1], ['project', 'add', 'p2', '--path', '/x/p2', '--prio', '1', '--reports', '.flarmony-reports', '--note', 'n']);
  });

  test('a terminal window: Claude Code in its loop, the live status (session open, term; 3.0.115)', () async {
    final cli = FakeCli(snap());
    final m = fakeModel(cli);
    await m.startExecutor('gamma');
    await m.openLiveStatus();
    await m.openLiveEvents();
    await m.openLog('/x/log');
    expect(cli.calls.where((c) => c.first == 'session' || c.first == 'term').toList(), [
      ['session', 'gamma', 'open'],
      ['term', 'status'],
      ['term', 'events'],
      ['term', 'log', '/x/log'],
    ]);
  });

  test('the settings kept on this machine, and a file of 3.0.80–3.0.114 read the new way', () {
    final dir = Directory.systemTemp.createTempSync('fl-prefs');
    final f = File('${dir.path}/x/desktop.json');
    final p = Prefs.load(f);
    expect([p.lang, p.appearance, p.asksFilter, p.notify], [null, 'system', '*', true]);
    p.lang = 'tr';
    p.projectOrder = ['b', 'a'];
    p.distro = 'Ubuntu-24.04';
    final q = Prefs.load(f);
    expect([q.lang, q.projectOrder, q.distro], ['tr', ['b', 'a'], 'Ubuntu-24.04']);
    f.writeAsStringSync('{"lang":"owner","distro":"","startAtLogin":true,"notify":false,"look":"auto"}');
    final old = Prefs.load(f);
    expect([old.lang, old.appearance, old.startAtLogin, old.notify], [null, 'system', true, false]);
    f.writeAsStringSync('{"lang":"en","look":"dark"}');
    expect([Prefs.load(f).lang, Prefs.load(f).appearance], ['en', 'dark']);
    dir.deleteSync(recursive: true);
  });

  test("flarmony's output that is not UTF-8 is read as Swift reads it, not lost (3.0.116)", () async {
    final home = Directory.systemTemp.createTempSync('fl116');
    final bin = Directory('${home.path}/flarmony/bin')..createSync(recursive: true);
    // a title cut inside "ş" (0xC5 0x9F) by a byte count
    File('${bin.path}/flarmony').writeAsStringSync("#!/bin/bash\nprintf 'Q|G1|Yeni i\\xc5\\n'\n");
    final r = await ProcessCli(home: home.path).run(['work', 'x']);
    home.deleteSync(recursive: true);
    expect(r.code, 0);
    expect(r.out, 'Q|G1|Yeni i\uFFFD\n');
  }, skip: Platform.isWindows);

  test('off macOS "Mac" is "bilgisayar" / "computer" (PLAN-FLUTTER karar 4)', () {
    addTearDown(() {
      Lang.mac = true;
      Lang.pick = null;
    });
    Lang.mac = false;
    Lang.pick = 'tr';
    expect(L("Bu Mac'te kurulu değil.", ''), 'Bu bilgisayarda kurulu değil.');
    expect(L("Mac kontrolü 2 dk önce baktı", ''), 'Bilgisayar kontrolü 2 dk önce baktı');
    expect(L("reviewer'ı bu Mac'te başlatır", ''), "reviewer'ı bu bilgisayarda başlatır");
    expect(L("Mac'in uykusu", ''), 'Bilgisayarın uykusu');
    expect(L('Mac mini', ''), 'Mac mini', reason: 'a product name stays');
    Lang.pick = 'en';
    expect(L('', 'Not installed on this Mac.'), 'Not installed on this computer.');
    expect(L('', "the Mac's sleep"), "the computer's sleep");
    Lang.mac = true;
    expect(L('', 'Not installed on this Mac.'), 'Not installed on this Mac.');
  });

  test('the zone Flarmony counts in (cfg|tz_offset) sets the day and the hour', () {
    addTearDown(() => Clock.tzOffset = null);
    Clock.tzOffset = 10800;
    expect([localHour(1796083200), localDay(1796083200)], [3, '2026-12-01']);
    Clock.tzOffset = -18000;
    expect([localHour(1796083200), localDay(1796083200)], [19, '2026-11-30']);
  });
}
