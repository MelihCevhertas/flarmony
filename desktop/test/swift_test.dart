// The Mac app's tests (macapp/Tests/main.swift), on the Flutter app's parsers, words and model: what flarmony itself
// printed during test/run_tests.sh (FLARMONY_CONTRACT_OUT, one file per command; the tests that read them are skipped
// without it), then the logic. The events' words came with D2b (3.0.119); the settings' move from the old id comes
// with D3.
import 'dart:io';

import 'package:flarmony_desktop/src/clock.dart';
import 'package:flarmony_desktop/src/data.dart';
import 'package:flarmony_desktop/src/event_words.dart';
import 'package:flarmony_desktop/src/model.dart';
import 'package:flarmony_desktop/src/presence.dart';
import 'package:flarmony_desktop/src/records.dart';
import 'package:flarmony_desktop/src/timeline_data.dart';
import 'package:flarmony_desktop/src/words.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final dir = Platform.environment['FLARMONY_CONTRACT_OUT'] ?? '';
  final skip = dir.isEmpty || !Directory(dir).existsSync() ? 'no FLARMONY_CONTRACT_OUT' : null;
  String fixture(String name) {
    final f = File('$dir/$name.txt');
    expect(f.existsSync() && f.readAsStringSync().isNotEmpty, isTrue, reason: '$name: flarmony wrote the fixture');
    return f.readAsStringSync();
  }

  // the fixtures' owner writes in Turkish (the suite's policy.conf: ASK_LANG=Turkish); the words below are checked in it,
  // and counted in Istanbul time
  setUp(() {
    Lang.pick = 'tr';
    Clock.tzOffset = 10800;
  });
  tearDown(() {
    Lang.pick = null;
    Clock.tzOffset = null;
  });

  test('project list: newp with its prio, ports and note', () {
    final p = ProjectItem.parse(fixture('project-list'));
    expect(p.any((x) => x.name == 'newp' && x.prio == '3' && x.ports == '58000-58010' && x.note == 'new one'), isTrue);
  }, skip: skip);

  test('snapshot (W2): its sections, its brief, projects, progress, motors and watch list', () {
    final s = sections(fixture('snapshot'));
    expect(s, isNotNull, reason: 'read whole, to its @@end');
    final names = s!.map((x) => x.name).toList();
    expect(names.first, 'flarmony');
    expect(names, containsAll(['brief', 'projects', 'events', 'asks']));
    final b = s.firstWhere((x) => x.name == 'brief');
    expect(b.arg == '0' && Snapshot.parse(b.body).ok, isTrue, reason: 'its brief reads as brief, exit status 0');
    expect(ProjectItem.parse(s.firstWhere((x) => x.name == 'projects').body), isNotEmpty);
    expect(s.any((x) => x.name == 'progress' && x.arg.isNotEmpty), isTrue, reason: 'progress, by project');
    final ms = MotorInfo.parse(s.firstWhere((x) => x.name == 'motors').body);
    expect(ms.any((m) => m.name == 'claude' && m.guarded) && ms.any((m) => m.name == 'codex' && !m.guarded), isTrue,
        reason: 'the motors, Claude Code with its guard, Codex without');
    final ws = Watch.parse(s.firstWhere((x) => x.name == 'watch').body);
    expect(ws.all.any((p) => p.endsWith('/events.log')), isTrue, reason: 'the watch list holds the events log');
    expect(ws.asks.isNotEmpty && ws.asks.any((p) => p.endsWith('/ASK_DENIZ.md')) &&
            ws.asks.every((p) => (p.endsWith('/ASK_DENIZ.md') || p.contains('/asks_seen/')) && ws.all.contains(p)), isTrue,
        reason: "… and each project's questions file and what was shown of it (3.0.146), as a| (also among all)");
    // 3.0.115: where the core is, for the app's links
    final head = records(s.first.body);
    expect(head.map((f) => at(f, 0)), containsAll(['root', 'conf', 'home']));
  }, skip: skip);

  test('snapshot: an output cut before @@end is not used', () {
    expect(sections('@@brief 0\nv|1\n'), isNull);
    expect(sections('@@brief 0\nv|1\n@@end\n')!.single.body, 'v|1\n');
  });

  test('watch: w| and a| records, a path with | stays whole, others skipped (3.0.108)', () {
    final w = Watch.parse('w|/a\na|/b|c\nx|/y\nw\n');
    expect(w.all, ['/a', '/b|c']);
    expect(w.asks, ['/b|c']);
  });

  test('poll (3.0.108, the owner 12 Dec: the Mac ran hot all night with its screen off): what one look reads, by who sees it', () {
    PollPlan plan(Presence p, {bool changed = false, bool ask = false, required int snap, int usage = 0, int quota = 0, bool watched = true}) =>
        PollPlan.decide(p,
            watched: watched,
            changed: changed,
            askChanged: ask,
            sinceSnapshot: Duration(seconds: snap),
            sinceUsage: Duration(seconds: usage),
            sinceQuota: Duration(seconds: quota));
    expect(!plan(Presence.window, snap: 20).snapshot && plan(Presence.window, snap: 60).snapshot && plan(Presence.window, changed: true, snap: 15).snapshot,
        isTrue,
        reason: 'the window reads the snapshot on a change, else every minute');
    expect(
        plan(Presence.window, changed: true, snap: 20, usage: 60).usage &&
            !plan(Presence.window, changed: true, snap: 20, usage: 30).usage &&
            !plan(Presence.window, snap: 20, quota: 600).quota,
        isTrue,
        reason: '… and its own commands on a change, at most once a minute');
    expect(
        !plan(Presence.window, snap: 20, usage: 60).usage &&
            !plan(Presence.window, snap: 20, usage: 299).usage &&
            plan(Presence.window, snap: 20, usage: 300).usage,
        isTrue,
        reason: '… with nothing changed, its own commands every five minutes (3.0.109)');
    expect(
        !plan(Presence.menuBar, changed: true, snap: 30).snapshot &&
            plan(Presence.menuBar, changed: true, snap: 60).snapshot &&
            !plan(Presence.menuBar, snap: 299).snapshot &&
            plan(Presence.menuBar, snap: 300).snapshot,
        isTrue,
        reason: 'only the menu bar: a change at most once a minute, else every five minutes');
    expect(
        !plan(Presence.menuBar, snap: 20, usage: 3600).usage &&
            plan(Presence.menuBar, snap: 20, quota: 300).quota &&
            !plan(Presence.menuBar, snap: 20, quota: 200).quota,
        isTrue,
        reason: "… the window's commands not at all, the menu's limit line every five minutes");
    final away = plan(Presence.away, changed: true, snap: 86400, usage: 86400, quota: 86400);
    expect(!away.snapshot && !away.usage && !away.quota, isTrue, reason: 'away (screens asleep or locked): nothing, however long');
    expect(plan(Presence.away, changed: true, ask: true, snap: 20).snapshot, isTrue, reason: '… but a changed questions file is read at once');
    expect(plan(Presence.window, snap: 15, watched: false).snapshot && plan(Presence.menuBar, snap: 15, watched: false).snapshot, isTrue,
        reason: 'a flarmony with no watch list is read every look, as before');
  });

  test('progress: file, title, status; the last two Progress lines, | made /', () {
    final p = ProgressInfo.parse(fixture('progress'));
    expect([p.file, p.title, p.status], ['task_N1.md', 'Task N1 — a test', 'in progress']);
    expect(p.lines.length == 2 && p.lines.contains('10:05 UTC — two / half'), isTrue);
  }, skip: skip);

  test('asks: a Turkish question, replied; one without fields; every record has its project; none held', () {
    final a = AskItem.parse(fixture('asks'));
    expect(a.any((x) => x.qid == 'Q6' && x.question == 'Türkçe alanlar mı?' && x.state == 'replied'), isTrue);
    expect(a.any((x) => x.qid == 'Q7' && x.question.startsWith('Plain text only')), isTrue);
    expect(a.every((x) => x.project == 'qrdump'), isTrue);
    expect(a.every((x) => !x.held), isTrue);
  }, skip: skip);

  test('asks: a question held for its hour, with that hour; a high-risk one shown at once (3.0.38)', () {
    final a = AskItem.parse(fixture('asks-held'));
    final q1 = a.firstWhere((x) => x.qid == 'Q1'), q2 = a.firstWhere((x) => x.qid == 'Q2');
    expect(q1.held && q1.heldUntil != null && q1.shownAt == null && q1.risk == 'low', isTrue);
    expect(!q2.held && q2.shownAt != null && q2.risk == 'high', isTrue);
  }, skip: skip);


  test('appraise status: waiting', () {
    expect(AppraiseStatus.parse('WAITING 20261129T005907Z-7ba55f401d28 (for the next dispatch)\n').state, 'WAITING');
  });

  test('brief: fire, states, every project\'s limits and roles, the owner\'s language and zone', () {
    final s = Snapshot.parse(fixture('brief'));
    expect(s.ok, isTrue);
    expect(s.fire['gamma'], isNotNull);
    expect(s.states, isNotEmpty);
    expect(s.projSet.length, 3);
    expect(s.projSet.values.every((p) => p.agent == 'claude' && p.second == 'off' && p.runner == 'cloud'), isTrue);
    expect(s.projSet.values.every((p) => p.auditor == 'codex' && p.auditorModel.isEmpty && p.auditPct == 5), isTrue);
    expect(s.halted, isFalse);
    expect([s.ownerLang, s.tzOffset, s.tzLabel], ['Turkish', 10800, 'Istanbul']);
    expect(s.activity, isNotEmpty);
  }, skip: skip);

  test('brief: a running gate, its task and its command; gamma\'s weekly share (3.0.40)', () {
    final s = Snapshot.parse(fixture('brief-gate'));
    expect([s.gates['gamma']?.result, s.gates['gamma']?.task], ['running', 'G93']);
    expect(s.gates['gamma']!.command, contains('sleep 31'));
    expect(s.shares['gamma'], isNotNull);
  }, skip: skip);

  // 3.0.41 ("assert the remaining record formats"): every brief record the CLI printed reaches the snapshot, keyed where
  // it has a key, in each brief fixture; a kind the app does not read fails
  for (final name in ['brief', 'brief-gate', 'brief-audit', 'brief-audit-proj', 'brief-appraise']) {
    test('brief ($name): every record reaches the snapshot', () {
      final out = fixture(name);
      final s = Snapshot.parse(out);
      final kinds = <String>{};
      final missed = <String>[];
      for (final f in records(out)) {
        final k = at(f, 0), p = at(f, 1);
        final bool ok = switch (k) {
          'now' => s.now == at(f, 2),
          'budget' => s.budget == p,
          'slots' => s.working == (intAt(f, 1) ?? 0),
          'activity' || 'melih' => s.activity == p,
          'owner' => s.askFile == at(f, 2) && at(f, 2).isNotEmpty && s.ownerLang == at(f, 3),
          'q' => s.queue.any((x) => x.project == at(f, 2) && x.task == at(f, 3)),
          'x' => s.execs.any((x) => x.name == p),
          'r' => s.residents.any((x) => x.project == p),
          'w' => s.waitsThis == (intAt(f, 1) ?? 0),
          'm' => s.modes[p] == at(f, 2),
          'run' => s.runs[p] != null,
          'asks' => s.asksCount[p] == (intAt(f, 2) ?? 0),
          'disp' => s.dispatchInstalled == (p == '1'),
          'sess' => s.sessions[p] != null,
          'rf' => s.runFails[p] == (intAt(f, 2) ?? 0),
          'rate' => s.ratePicks.any((x) => x.project == p && x.task == at(f, 2)),
          'ps' => s.projSet[p] != null,
          'pa' => s.projAppraise[p]?.state == at(f, 3) &&
              s.projAppraise[p]?.every == intAt(f, 2) &&
              s.projAppraise[p]?.score == intAt(f, 5) &&
              s.projAppraise[p]?.failAt == intAt(f, 10),
          'qd' => s.queues[p]?.queued == (intAt(f, 2) ?? 0),
          'rv' => s.reviewers[p]?.id == at(f, 2) &&
              s.reviewers[p]?.started == intAt(f, 3) &&
              s.reviewers[p]?.ended == intAt(f, 4) &&
              s.reviewers[p]?.summary == at(f, 5),
          'hold' => s.holdUntil == intAt(f, 1),
          'msg' => s.messages[p]?.any((x) => x.id == at(f, 2)) == true,
          'fire' => s.fire[p] != null,
          'access' => s.refused.contains(p),
          'setup' => s.unready.contains(p) == (at(f, 2) == '0'),
          'bl' => s.backlog[p]?.open == (intAt(f, 2) ?? 0),
          'st' => s.states[p]?.code == at(f, 2),
          'att' => s.attention.any((x) => x.code == at(f, 2)),
          'pilot' => s.pilot.mode == p,
          'gate' => s.gates[p]?.result == at(f, 2),
          'share' => s.shares[p]?.target == intAt(f, 2) && s.shares[p]?.estimate == numOf(at(f, 3)),
          'total' => s.totals[p]?.since == intAt(f, 2) && f.length == 11 && s.totals[p]?.unread == intAt(f, 10),
          'cfg' => switch (p) {
              'ask_hour' => s.askHour == (intAt(f, 2) ?? 10),
              'session_hours' => s.sessionHours == (intAt(f, 2) ?? 2),
              'agy' => s.agyState == at(f, 2) && const ['ready', 'unproven', 'none'].contains(at(f, 2)),
              'tz_offset' => s.tzOffset == intAt(f, 2) && intAt(f, 2) != null,
              'tz_label' => s.tzLabel == at(f, 2) && at(f, 2).isNotEmpty,
              _ => false,
            },
          'lock' => s.lock.held == (p == 'HELD') && (p != 'HELD' || (s.lock.project == at(f, 2) && s.lock.task == at(f, 3))),
          'e' => s.recent.any((x) => x.time == at(f, 1) && x.text == at(f, 2)),
          'v' => s.formatVersion == (intAt(f, 1) ?? 0) && s.formatVersion == 1,
          _ => false,
        };
        if (!ok) missed.add('$k|$p');
        kinds.add(k);
      }
      expect(missed, isEmpty, reason: 'records that do not reach the snapshot (or that the app does not read at all)');
      expect(kinds.length, greaterThanOrEqualTo(10));
    }, skip: skip);
  }

  test('quota: the windows, the shares, the calibration; no record kind the app does not read (3.0.57)', () {
    final out = fixture('quota');
    final q = QuotaInfo.parse(out);
    expect(q.windows['five_hour']?.used, 37);
    expect(q.windows['seven_day']?.used, 58.5);
    expect(q.shares['seven_day']!.any((x) => x.project == 'letswork'), isTrue);
    expect(q.other['seven_day'], 33.7);
    expect([q.okAt, q.triedAt, q.error, q.plan, q.failed], [1794823200, 1794823200, '-', 'max', false]);
    expect([q.windows['five_hour']?.reset, q.windows['seven_day_opus']?.used], [1794830400, 12]);
    expect([q.windowUSD, q.weekUSD, q.calibrated], [4, 40, 1]);
    expect([q.share('letswork', 'five_hour')?.usd, q.share('letswork', 'five_hour')?.pct], [1, 25]);
    expect(q.shares['seven_day']!.first.project, 'qrdump', reason: 'the shares, the largest first');
    expect(records(out).map((f) => at(f, 0)).toSet().difference({'Q', 'W', 'K', 'P', 'O', 'E', 'T', 'CQ', 'CW'}), isEmpty);
  }, skip: skip);

  test('quota: the local estimates; a failed reading and a second calibration', () {
    final q = QuotaInfo.parse(fixture('quota-est'));
    expect(q.estimates['five_hour'] != null && q.estimates['seven_day'] != null, isTrue);
    expect(q.estimates['seven_day']!, inInclusiveRange(0, 100));
    expect([q.error, q.failed, q.calibrated, q.windowUSD], ['login-expired', true, 2, 6]);
  }, skip: skip);

  test('score: done, success, accepted, came back, queue hours, runs, the 7-day return; the total', () {
    final s = ScoreInfo.parse(fixture('score'));
    final g = s.rows['gamma']!;
    expect([g.done, g.tasks, g.success], [2, 3, 66]);
    expect([g.accepted, g.rejected, g.acceptRate, g.cameBack, g.shipped], [1, 1, 50, 2, 0]);
    expect([g.queueHours, g.runs, g.emptyRuns], [1.5, 3, 1]);
    expect([g.back7, g.seen7], [0, 0]);
    final more = ScoreInfo.parse('S|gamma|2|3|66|1|1|50|2|0|1.5|2|1|1|3|1|0|0|0|0|0|0|1|2\n');
    expect([more.rows['gamma']!.back7, more.rows['gamma']!.seen7], [1, 2]);
    expect(s.rows['qrdump']?.success, isNull);
    expect(s.total.done, 2);
  }, skip: skip);

  test('brief-audit (3.0.29): the picks, who rated them, the auditor and its share', () {
    final s = Snapshot.parse(fixture('brief-audit'));
    expect(s.ratePicks.length == 3 && s.ratePicks.every((p) => p.project == 'gamma'), isTrue);
    expect(s.ratePicks.any((p) => isOwner(p.by) && p.state == 'done' && p.rating.isNotEmpty), isTrue);
    expect(s.ratePicks.every((p) => p.question.isEmpty || p.question.startsWith('Q')), isTrue);
    expect([s.projSet['gamma']?.auditor, s.projSet['gamma']?.auditPct], ['codex', 100]);
    expect(s.ratePicks.every((p) => p.auditor == 'codex' && p.model.isEmpty), isTrue);
  }, skip: skip);

  test("brief-audit-proj (3.0.73): a project's own auditor and model", () {
    final s = Snapshot.parse(fixture('brief-audit-proj'));
    expect([s.projSet['gamma']?.auditor, s.projSet['gamma']?.auditorModel], ['codex', 'gpt-proj-1']);
    expect(s.projSet['qrdump']?.auditor, 'off');
    expect(s.ratePicks.any((p) => p.project == 'gamma' && p.auditor == 'codex' && p.model == 'gpt-proj-1'), isTrue);
  }, skip: skip);

  test("brief: every value of a pick's auditor (3.0.73); a brief before it still reads", () {
    final s = Snapshot.parse('v|1\nrate|gamma|A1|-|-|off|-|off|-\nrate|gamma|A2|-|-|todo|-|owner|-\nps|gamma|-|-|0|claude|off|cloud|off|-\n');
    expect([s.ratePicks.first.state, s.ratePicks.first.auditor], ['off', 'off']);
    expect(s.ratePicks.last.auditor, 'owner');
    expect(s.projSet['gamma']?.auditor, 'off');
    final old = Snapshot.parse('v|1\nrate|gamma|A1|-|-|queued|-\nps|gamma|-|-|0|claude|off|cloud\n');
    expect([old.ratePicks.first.auditor, old.projSet['gamma']?.auditor], ['', '']);
  });

  test("brief-appraise (3.0.74): a project's Codex appraisal", () {
    final s = Snapshot.parse(fixture('brief-appraise'));
    final g = s.projAppraise['gamma']!;
    expect([g.every, g.state, g.score, g.high], [7, 'idle', 71, 3]);
    expect(g.doneAt, isNotNull);
    expect(g.file.endsWith('.md') && g.file.contains('/appraise/gamma/') && g.failReason.isEmpty, isTrue);
    expect([s.projAppraise['qrdump']?.every, s.projAppraise['qrdump']?.failReason], [null, 'no-git']);
    final a = AppraiseStatus.parse(fixture('pappraise-status'));
    expect([a.state, a.score, a.high], ['DONE', '71', '3/9']);
    expect(a.file, contains('/appraise/gamma/'));
  }, skip: skip);

  test('brief: every value of a pa| record (3.0.74); why an appraisal failed, in words', () {
    final s = Snapshot.parse('v|1\npa|gamma|off|running|gpt-x|-|-|-|-|-|-\npa|qrdump|30|waiting|-|64|2|1796000000|/s/a.md|rc-3|1796100000\n');
    final g = s.projAppraise['gamma']!;
    expect([g.every, g.state, g.model, g.score], [null, 'running', 'gpt-x', null]);
    final q = s.projAppraise['qrdump']!;
    expect([q.every, q.state, q.model, q.score, q.high, q.file, q.failReason, q.failAt], [30, 'waiting', '', 64, 2, '/s/a.md', 'rc-3', 1796100000]);
    expect(appraiseReason('rc-3'), 'Codex hata verdi (3)');
    expect(appraiseReason('no-git'), "projede git commit'i yok");
  });

  test('quota (3.0.53, the owner 30 Nov): a limit that resets soon, or that the pace does not fill, is not asked about', () {
    expect(quotaWorthAsking(used: 97, reset: 10600, span: 18000, now: 10000), isFalse);
    expect(quotaWorthAsking(used: 90, reset: 13600, span: 18000, now: 10000), isTrue);
    expect(quotaWorthAsking(used: 82, reset: 11800, span: 18000, now: 10000), isFalse);
    expect(quotaWorthAsking(used: 85, reset: 2 * 86400, span: 604800, now: 0), isTrue);
  });

  test("M5, 3.0.99: every role's motor in ps|; what each tool does here, in words; M| read, R| left out", () {
    final r = Snapshot.parse('v|1\nps|gamma|-|-|0|codex|claude|local|agy|-|codex|20\nps|qd|-|-|0|claude|on|cloud|owner|-|claude\n');
    final g = r.projSet['gamma']!;
    expect([g.agent, g.second, g.auditor, g.reviewer, g.auditPct], ['codex', 'claude', 'agy', 'codex', 20]);
    expect([r.projSet['qd']?.second, r.projSet['qd']?.auditPct], ['codex', null]);
    final u = MotorInfo.parse(
        'M|codex|Codex|/x/codex|in|-|no|executor reviewer second-opinion auditor appraisal|yes|executor:2 reviewer:0 second:1 auditor:6 appraisal:1\n');
    expect([u.first.uses['executor'], u.first.uses['auditor'], u.first.can('second-opinion'), u.first.installed], [2, 6, true, true]);
    expect(motorUseText(u[0]), 'Şu an: 2 projede görevler, 1 projede ikinci görüş, 6 projede denetim, 1 projede puanlama.');
    expect(Snapshot.parse('v|1\nps|gamma|-|-|0|claude|off|local|-|-|codex\n').projSet['gamma']?.reviewer, 'codex');
    expect(Snapshot.parse('v|1\nps|gamma|-|-|0|claude|off|cloud|-|-\n').projSet['gamma']?.reviewer, 'claude');
    final m = MotorInfo.parse(
        'M|claude|Claude Code|/x/claude|in|1796000000|yes|executor reviewer auditor|yes\nM|codex|Codex|-|missing|-|no|executor reviewer|no\nR|gamma|claude|claude|codex|-|cloud\n');
    expect(m.length == 2 && m[0].ends == 1796000000 && m[0].ok && m[0].roles.contains('auditor') && m[1].command.isEmpty && m[1].ok && !m[1].inUse,
        isTrue);
    expect(MotorInfo.parse('M|codex|Codex|/x/codex|out|-|no|executor|yes\n')[0].ok, isFalse, reason: 'one in use and logged out is not ok');
  });

  test("M3: the Antigravity CLI's state reaches the snapshot; none when the brief has no line", () {
    expect(Snapshot.parse('v|1\ncfg|agy|ready\n').agyState, 'ready');
    expect(Snapshot.parse('v|1\ncfg|agy|unproven\n').agyState, 'unproven');
    expect(Snapshot.parse('v|1\n').agyState, 'none');
  });

  test('brief-audit-model (3.0.48), tasks --older, score-audit, auditor models', () {
    final s = Snapshot.parse(fixture('brief-audit-model'));
    expect([s.projSet['gamma']?.auditor, s.projSet['gamma']?.auditorModel], ['codex', 'gpt-5.1-codex']);
    final out = fixture('tasks-older');
    expect((TaskCost.parse(out)['gamma'] ?? const <TaskCost>[]).any((t) => t.task == 'G39'), isTrue);
    expect(olderReasons(out, 'gamma')['G39'], '(review_notes) it held because the test passed');
    final g = ScoreInfo.parse(fixture('score-audit')).rows['gamma']!;
    expect(g.good + g.okay + g.bad, greaterThanOrEqualTo(g.aiGood + g.aiOkay));
    expect(records(fixture('auditor-models')).where((f) => at(f, 0) == 'M').map((f) => at(f, 1)), contains('gpt-5.1-codex'));
    // 3.0.136: the models each tool can be given, Claude Code's with what an older one lacks
    final c = ModelMenu.parse(fixture('models-claude'));
    expect(c.version, '2.1.326');
    expect(c.models.where((m) => m.alias).map((m) => m.name), ['opus', 'sonnet', 'haiku', 'fable']);
    expect(c.models.firstWhere((m) => m.name == 'claude-opus-5-6').needs, '2.1.354');
    expect(c.models.firstWhere((m) => m.name == 'claude-opus-5-5').old, isFalse);
  }, skip: skip);

  test('usage: every value the CLI printed (3.0.64)', () {
    final u = UsageInfo.parse(fixture('usage'));
    final l = u['letswork']!;
    expect(l.days['2026-11-17'], isNotNull);
    expect(l.context, 7);
    final d16 = l.days['2026-11-16']!, d17 = l.days['2026-11-17']!;
    expect([d16.input, d16.cacheWrite, d16.cacheRead, d16.output], [10, 1000, 20000, 50]);
    expect([d17.input, d17.cacheWrite, d17.cacheRead, d17.output], [28, 2, 21003, 111]);
    expect(l.totalOn('2026-11-17'), 21144);
    expect(l.contextAt, 1794865200);
    expect(u['qrdump'], isNull);
  }, skip: skip);

  test('diff (3.0.64): a patch flarmony could not read is said at the top', () {
    final f = Model.diffFailed('# gamma G85: a..b\n\n# could not read the diff (git: fatal: unable to read 1234abcd)');
    expect(f.endsWith('could not read the diff (git: fatal: unable to read 1234abcd)') && f.startsWith('Fark okunamadı'), isTrue);
    expect(Model.diffFailed('0123456789 is not in /x any more').endsWith('0123456789 is not in /x any more'), isTrue);
  });

  test('timeline: every record kind the CLI printed, with its values (3.0.54)', () {
    final out = fixture('timeline');
    final t = TimelineData.parse(out);
    expect(t.of('T').any((x) => x.project == 'qrdump' && x.label.startsWith('K1') && x.status == 'done'), isTrue);
    expect(t.of('L').any((x) => x.project == 'qrdump'), isTrue);
    expect(t.of('W').any((x) => x.project == 'qrdump' && x.label == 'K1 · build' && !x.open), isTrue);
    expect(t.of('V').any((x) => x.project == 'qrdump' && !x.open && x.end - x.start == 600), isTrue);
    expect(t.of('M').any((x) => x.project == 'qrdump' && x.label == 'K1' && x.status == 'held'), isTrue);
    expect(t.of('T').any((x) => x.project == 'letswork' && x.open && x.status == 'working'), isTrue);
    expect(t.of('L').any((x) => x.project == 'letswork' && x.open), isTrue);
    expect(t.limits.any((x) => x.five == 30 && x.week == 10), isTrue);
    expect(t.limits.any((x) => x.five == 1), isFalse, reason: 'the old quota sample left out');
    expect(records(out).map((f) => at(f, 0)).toSet().difference({'tl', 'T', 'L', 'W', 'V', 'M', 'U'}), isEmpty);
  }, skip: skip);

  test('work: queued tasks with their Turkish brief, finished ones with title, brief, goal and results (3.0.56)', () {
    final out = fixture('work');
    final w = WorkInfo.parse(out);
    expect(w.queued.any((x) => x.id == 'G71' && x.brief == 'Giriş ekranındaki boşluk hatasını düzeltir.'), isTrue);
    expect(w.queued.firstWhere((x) => x.id == 'G71').name, 'Giriş ekranındaki boşluk hatasını düzeltir.');
    final g69 = w.done['G69']!;
    expect([g69.title, g69.brief, g69.goal, g69.result], ['Old work', 'Eski bir iş.', 'did a thing', '- Export works, 12 tests green. - commit abc']);
    final g68 = w.done['G68']!;
    expect([g68.title, g68.goal, g68.result], ['Report only', '', '- 09:10 two last']);
    expect(records(out).map((f) => at(f, 0)).toSet().difference({'W', 'F'}), isEmpty);
  }, skip: skip);

  test('lessons, stats, tasks', () {
    expect(Lesson.parse(fixture('lessons')).first.text, 'Run flutter clean after a pubspec downgrade / not before');
    final s = StatsInfo.parse(fixture('stats'));
    expect([s.reviewers['gamma']?.runs24, s.reviewers['gamma']?.empty24], [5, 2]);
    expect([s.outcomes['gamma']?.accepted, s.outcomes['gamma']?.rejected], [3, 1]);
    final f = s.asks['gamma']!;
    expect([f.new7, f.byOwner, f.byDefault, f.byChat], [3, 1, 1, 0]);
    expect([f.waitMin, f.open], [50, 1]);
    expect(f.oldestMin ?? 0, greaterThan(0));
    expect([s.other5h, s.other7d], [12.5, 4]);
    final t = TaskCost.parse(fixture('tasks'));
    expect(t['gamma']!.any((x) => x.task == 'G60' && x.method == 'session' && (x.usd - 1.20).abs() < 0.001), isTrue);
  }, skip: skip);

  test('msg add: ADDED with the message\'s id, and what happened to the reviewer', () {
    final r = records(fixture('msg-add'));
    expect(r.any((f) => at(f, 0) == 'ADDED' && at(f, 1) == 'M1'), isTrue);
    expect(r.any((f) => const ['FIRED', 'PENDING', 'NOT-SET', 'FIRE-FAILED'].contains(at(f, 0))), isTrue);
  }, skip: skip);

  test("dispatch --now: flarmony's own answers, in words (3.0.59, 3.0.107)", () {
    final (m, failed) = Model.runNowText('gamma', fixture('dispatch-now').trim());
    expect(m == 'gamma: arka planda başladı.' && !failed, isTrue);
    final (h, hf) = Model.runNowText('gamma', fixture('dispatch-now-held').trim());
    expect(h.contains('G72 yarım kaldı') && !h.contains('sırada iş yok') && !hf, isTrue);
    final (d, df) = Model.runNowText('gamma', fixture('dispatch-now-deps').trim());
    expect(d.contains('G5 görevini bekliyor') && d.contains('kendiliğinden bitmeyecek') && !d.contains('sırada iş yok') && !df, isTrue);
  }, skip: skip);

  test('dispatch --now in words (3.0.59, the owner 2 Dec: "Şimdi başlat" said "no work queued" while L84 held four tasks)', () {
    expect(Model.runNowText('p', 'p: HOLD reason=secret interval=30').$1, contains('gizli bilgi'));
    final h = Model.runNowText('letswork', 'letswork: IDLE reason=held after=L84 interval=60 reviewer=fired');
    expect(h.$1.contains('L84 yarım kaldı') && h.$1.contains("Reviewer'ı şimdi başlattım") && !h.$1.contains('sırada iş yok') && !h.$2, isTrue);
    expect(Model.runNowText('p', 'p: IDLE reason=held after=T1 interval=60 reviewer=busy').$1, contains('şu an çalışıyor'));
    expect(Model.runNowText('p', 'p: IDLE reason=held after=T1 interval=60 reviewer=none').$1, contains('bir sonraki turunda'));
    expect(Model.runNowText('p', 'p: IDLE reason=held after=T1 interval=60 reviewer=next').$1, contains('engel kalkınca başlar')); // 3.0.143
    expect(Model.runNowText('p', 'p: IDLE reason=depends on=T1 stuck=1 reviewer=next').$1, contains('engel kalkınca başlar'));
    expect(Model.runNowText('p', 'p: IDLE interval=60').$1, contains('sırada iş yok'));
    // 3.0.125: nothing queued, but the local reviewer had something to do
    expect(Model.runNowText('p', 'p: IDLE interval=60 reviewer=started msg=M4').$1, 'p: sırada görev yok; reviewer şimdi başladı (M4), görevleri o yazacak.');
    expect(Model.runNowText('p', 'p: IDLE interval=60 reviewer=busy').$1, 'p: sırada görev yok; reviewer çalışıyor, görevleri o yazacak.');
    expect(Model.runNowText('p', 'p: IDLE interval=60 reviewer=next msg=M4,M5').$1, contains('engel kalkınca başlar (M4,M5)'));
    const hs = AttentionItem('orange', 'heldstuck', 'letswork', 'L84', '1700');
    expect(hs.text.contains('L84 yarım kaldı') && hs.text.contains('Şimdi başlat') && hs.short.contains('L84'), isTrue);
    final d = Model.runNowText('p', 'p: IDLE reason=depends on=T5 file=50_T6.md stuck=1 interval=15 reviewer=fired');
    expect(d.$1.contains('T5 görevini bekliyor') && d.$1.contains("Reviewer'ı şimdi başlattım") && !d.$1.contains('sırada iş yok') && !d.$2, isTrue);
    expect(Model.runNowText('p', 'p: IDLE reason=depends on=T1,T2 file=20_T3.md interval=15').$1, contains('T1, T2 görevini bekliyor; o bitince başlar'));
    expect(Model.runNowText('p', 'p: IDLE reason=night interval=15').$1, contains('gece'));
    expect(Model.runNowText('p', 'p: IDLE reason=cap today=8 cap=8 interval=15').$1, contains('görev sınırı'));
    expect(Model.runNowText('p', 'p: IDLE reason=hours interval=15').$1, contains('çalışma saatleri'));
    expect(Model.runNowText('p', 'p: IDLE reason=writing file=10_T4.md interval=15').$1, contains('yazıyor'));
    const st = ProjectState('queued', '2', 'stuck', 'T5');
    expect(st.detail.contains('T5 bitmiş sayılmıyor') && !st.detail.contains('birkaç dakika') && st.short.contains('bekliyor'), isTrue);
    expect(const ProjectState('queued', '1', 'deps', 'T9').detail, contains('T9 bitmeden başlamaz'));
    expect(const ProjectState('queued', '1', 'cap', '8').detail, contains('(8)'));
    expect(const ProjectState('queued', '1', 'next').detail, contains('birkaç dakika'));
  });

  test('events: time and text in every record; the drill passed', () {
    final e = records(fixture('events')).where((f) => at(f, 0) == 'e').toList();
    expect(e.length > 20 && e.every((f) => at(f, 1).isNotEmpty && at(f, 2).isNotEmpty), isTrue);
    expect(e.any((f) => at(f, 2).startsWith('DRILL-PASSED ')), isTrue);
  }, skip: skip);

  test('events (3.0.3): every event flarmony writes has words in the app, never the raw line', () {
    final names = fixture('event-names').split('\n').where((n) => n.isNotEmpty).toList();
    final raw = names.where((n) {
      final e = HumanEvent.from(EventItem(0, '', '$n project=p task=T1 q=Q1'));
      return e.text == e.raw || e.text.isEmpty;
    }).toList();
    expect(names.length >= 100 && raw.isEmpty, isTrue, reason: 'raw: ${raw.join(', ')}');
    final s = HumanEvent.from(const EventItem(0, '', 'QUEUE-HELD project=p after=T1 reason=secret q=Q4'));
    expect(s.text.contains('gizli bilgi') && s.text.contains('Q4') && s.tone == Tone.bad, isTrue, reason: 'a queue held by a secret, in red');
    final a = HumanEvent.from(const EventItem(0, '', 'ATTENTION level=red project=p kind=secret value=Q4'));
    expect(a.text.startsWith('dikkat: ') && a.tone == Tone.bad, isTrue, reason: 'an attention alert in words');
  }, skip: skip);

  test("language (3.0.31, 3.0.71): Turkish unless English is picked; the owner's ASK_LANG; the zone; decimals", () {
    expect(L('Türkçe', 'English'), 'Türkçe');
    expect(['Turkish', 'Türkçe', 'tr', 'English', 'German'].map(Lang.code), ['tr', 'tr', 'tr', 'en', 'en']);
    const midnightUTC = 1796083200; // 2026-12-01 00:00 UTC
    expect([localHour(midnightUTC), localDay(midnightUTC)], [3, '2026-12-01']);
    Clock.tzOffset = -18000;
    expect([localHour(midnightUTC), localDay(midnightUTC)], [19, '2026-11-30']);
    Clock.tzOffset = 10800;
    expect(pctText(12.5), '12,5');
    Lang.pick = 'en';
    expect(L('Türkçe', 'English'), 'English');
    expect(pctText(12.5), '12.5');
    Lang.pick = null;
    Lang.owner = 'tr';
    expect(L('Türkçe', 'English'), 'Türkçe', reason: "none picked: the owner's language");
    Lang.owner = '';
  });

  test('options (3.0.47, the owner 29 Nov 14:08): an option fills the box; nothing is sent before Send', () {
    final po = parseOptions('A) evet B) hayır');
    expect(pickOption('', po[0], po), 'A) evet');
    expect(pickOption('A) evet ama yarın', po[1], po), 'B) hayır ama yarın');
    expect(pickOption('A) evet ama yarın', po[0], po), 'ama yarın');
    expect(pickOption('bence', po[0], po), 'A) evet bence');
  });

  test('notice (3.0.63, the owner 2 Dec 22:05: a high-risk question turned the page while the owner was writing)', () {
    AskItem ask(String p, String q, {String risk = 'high', String state = 'open', bool held = false}) => AskItem(
        project: p, qid: q, state: state, question: 'Soru $q?', risk: risk, shownAt: held ? null : 1, heldUntil: held ? 2 : null);
    final one = AskNotice.newUrgent([ask('delta', 'Q82'), ask('qrdump', 'Q5', risk: 'low')], <String>{});
    expect(one.$2, const AskNotice(project: 'delta', qid: 'Q82', urgent: true, count: 1));
    expect(one.$1, ['delta/Q82']);
    expect(AskNotice.newUrgent([ask('delta', 'Q82')], {'delta/Q82'}).$2, isNull, reason: '… not again once seen');
    expect(AskNotice.newUrgent([ask('delta', 'Q82'), ask('epsilon', 'Q83')], <String>{}).$2, const AskNotice(urgent: true, count: 2));
    expect(AskNotice.newUrgent([ask('drill', 'Q1'), ask('delta', 'Q9', held: true)], <String>{}).$2, isNull,
        reason: "none for the drill's own or a held one");
    const own = AskItem(project: 'delta', qid: 'Q90', risk: 'medium', shownAt: 1, own: true);
    expect(AskNotice.newUrgent([own], <String>{}).$2, const AskNotice(project: 'delta', qid: 'Q90', urgent: true, count: 1), reason: "Flarmony's own (3.0.143)");
    expect(const AskNotice().stillOpen([ask('delta', 'Q9', held: true)]), isFalse, reason: 'a held one is no reason for the reminder (3.0.143)');
    const n = AskNotice(project: 'delta', qid: 'Q82', urgent: true, count: 1);
    expect(n.stillOpen([ask('delta', 'Q82')]) && !n.stillOpen([ask('delta', 'Q82', state: 'replied')]), isTrue);
    expect(const AskNotice().stillOpen([ask('qrdump', 'Q5', risk: 'low')]) && !const AskNotice().stillOpen([]), isTrue);
  });

  test('timeline filter (3.0.94, the owner 6 Dec 04:15): a click on a legend entry hides it or shows it again', () {
    const t0 = 1796500000;
    TLItem item(int id, String kind, String p, {bool open = false, String status = ''}) =>
        TLItem(id: id, kind: kind, project: p, label: '', start: t0, end: t0 + 600, open: open, status: status);
    final d = TimelineData(items: [
      item(1, 'T', 'alpha', status: 'done'), item(2, 'T', 'alpha', status: 'failed'), item(3, 'T', 'beta', open: true),
      item(4, 'L', 'alpha'), item(5, 'W', 'beta'), item(6, 'V', 'beta'), item(7, 'M', 'alpha', status: 'limit'),
      item(8, 'M', 'beta', status: 'held'),
    ]);
    const lanes = ['alpha', 'beta', 'gamma'];
    expect(d.items.map((i) => TimelineFilter.kind(i) ?? '-'), ['-', 'k:faded', '-', 'k:heavy', 'k:wait', 'k:review', 'k:limit', 'k:stop']);
    var f = TimelineFilter();
    expect(f.lanes(lanes), lanes);
    expect(f.chart(d, lanes).items.length, 8);
    final ps = lanes.map(TimelineFilter.project).toList();
    f = f.toggle('p:beta', keepOneOf: ps)!;
    expect(f.lanes(lanes), ['alpha', 'gamma']);
    expect(f.chart(d, lanes).items.every((i) => i.project == 'alpha'), isTrue);
    expect([f.counted(d, lanes).tasksDone, f.counted(d, lanes).reviewerRuns], [1, 0]);
    f = f.toggle('p:beta', keepOneOf: ps)!;
    expect(f.lanes(lanes), lanes);
    f = f.toggle('k:heavy')!.toggle('k:faded')!;
    final c = f.chart(d, lanes);
    expect(!c.items.any((i) => i.kind == 'L') && !c.items.any((i) => i.id == 2) && c.items.any((i) => i.id == 1), isTrue);
    expect([f.counted(d, lanes).heavySeconds, f.counted(d, lanes).tasksOther], [600, 1]);
    expect(f.hiddenCount(lanes), 2);
    f = f.solo('p:gamma', ps);
    expect(f.lanes(lanes), ['gamma']);
    expect(f.toggle('p:gamma', keepOneOf: ps), isNull, reason: '… its last lane stays');
    f = f.solo('p:gamma', ps);
    expect(f.lanes(lanes), lanes);
    final l = TimelineFilter().toggle(TimelineFilter.five, keepOneOf: TimelineFilter.limitLines)!;
    expect(l.toggle(TimelineFilter.week, keepOneOf: TimelineFilter.limitLines), isNull, reason: 'one limit line always stays');
    f = TimelineFilter({...f.hidden, TimelineFilter.five}).showAll();
    expect(f.hidden, {TimelineFilter.five});
    expect(TimelineFilter({'p:alpha', 'p:beta', 'p:gamma'}).lanes(lanes), lanes, reason: 'never no lane');
  });

  test('3.0.127: reviewer fire in words; a silent reviewer by where it runs; a late turn says so', () {
    expect(reviewerFireText('p', 'FIRED|local'), ('p: reviewer şimdi başladı.', false));
    expect(reviewerFireText('p', 'FIRED|local-next').$1, contains('engel kalkınca'));
    expect(reviewerFireText('p', 'PENDING|busy').$1, contains('şu an çalışıyor'));
    expect(reviewerFireText('p', 'PENDING|just-fired').$1, contains('az önce'));
    expect(reviewerFireText('p', 'NOT-SET').$1, contains('kurulu değil'));
    expect(reviewerFireText('p', 'FIRE-FAILED|500|x'), ('p: reviewer başlatılamadı (HTTP 500).', true));
    expect(reviewerFireText('p', 'flarmony: no such project: p'), ('no such project: p', true));
    expect(reviewerFireText('p', ''), ('p: reviewer başlatılamadı.', true));
    const local = AttentionItem('amber', 'reviewersilent', 'p', '4', 'local');
    const cloud = AttentionItem('amber', 'reviewersilent', 'p', '4', 'cloud');
    expect(local.text, contains("\"Reviewer'ı başlat\""));
    expect(local.text, isNot(contains('zamanlanmış görev')), reason: 'no scheduled task in the Claude app for one on this machine');
    expect(cloud.text, contains('zamanlanmış görevine bak'));
    expect(cloud.text, isNot(contains('uyuduysa')), reason: 'the hours asleep are not counted any more');
    final missed = HumanEvent.from(const EventItem(0, '', 'REVIEWER-LOCAL-START project=p session=abc late=1'));
    expect(missed.text, contains('kaçırdığı saatin turu'));
    expect(HumanEvent.from(const EventItem(0, '', 'REVIEWER-LOCAL-START project=p session=abc')).text, isNot(contains('kaçırdığı')));
  });

  test('3.0.128: an old token is not an expired login; the limits\' alert says why', () {
    expect(quotaErrorText('login-expired'), contains('kısa süreli anahtar'));
    expect(quotaErrorText('login-expired'), isNot(contains('girişinin süresi')));
    const a = AttentionItem('orange', 'health', '', 'quota', 'network');
    expect(a.text, 'Claude limitleri 2 saattir okunamadı. api.anthropic.com cevap vermedi.');
  });

  test('Model.ordered: the owner\'s order first, a project not placed yet keeps its place after them', () {
    ProjectItem p(String n) => ProjectItem.parse('P|$n|2|/x/$n|r|-|-|-|-|-\n').single;
    final items = [p('a'), p('b'), p('c'), p('d')];
    expect(Model.ordered(items, ['c', 'a']).map((x) => x.name), ['c', 'a', 'b', 'd']);
    expect(Model.ordered(items, ['x', 'd']).map((x) => x.name), ['d', 'a', 'b', 'c']);
  });
}
