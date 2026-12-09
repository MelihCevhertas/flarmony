// Contract tests: the parsers read what flarmony itself printed during test/run_tests.sh (FLARMONY_CONTRACT_OUT, one
// file per command), the fixtures the Mac app's Swift tests read too. Without that folder these tests are skipped.
import 'dart:io';

import 'package:flarmony_desktop/src/records.dart';
import 'package:flarmony_desktop/src/words.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final dir = Platform.environment['FLARMONY_CONTRACT_OUT'] ?? '';
  String? fixture(String name) {
    final f = File('$dir/$name.txt');
    return f.existsSync() ? f.readAsStringSync() : null;
  }

  final skip = dir.isEmpty || !Directory(dir).existsSync() ? 'no FLARMONY_CONTRACT_OUT' : null;

  test('snapshot: sections in order, to @@end', () {
    final out = fixture('snapshot');
    expect(out, isNotNull);
    final s = sections(out!);
    expect(s, isNotNull);
    final names = s!.map((x) => x.name).toList();
    expect(names.first, 'flarmony');
    expect(names, containsAll(['brief', 'projects', 'progress', 'events', 'asks']));
    final b = s.firstWhere((x) => x.name == 'brief');
    expect(b.arg, '0');
    final brief = Brief.parse(b.body);
    expect(brief.ok, isTrue);
    expect(brief.format, 1);
    expect(Project.parse(s.firstWhere((x) => x.name == 'projects').body), isNotEmpty);
  }, skip: skip);

  test('brief: states and attention', () {
    final b = Brief.parse(fixture('brief')!);
    expect(b.format, 1);
    expect(b.states, isNotEmpty);
    expect(b.askFile, startsWith('ASK_'));
  }, skip: skip);

  test('project list: newp with its prio and note', () {
    final p = Project.parse(fixture('project-list')!);
    expect(p.any((x) => x.name == 'newp' && x.prio == '3' && x.note == 'new one'), isTrue);
  }, skip: skip);

  test('asks: a Turkish question, replied; every record has its project', () {
    final a = Ask.parse(fixture('asks')!);
    expect(a.any((x) => x.qid == 'Q6' && x.question == 'Türkçe alanlar mı?' && x.state == 'replied'), isTrue);
    expect(a.every((x) => x.project == 'qrdump'), isTrue);
  }, skip: skip);

  test('asks: a question held for its hour', () {
    final a = Ask.parse(fixture('asks-held')!);
    final q1 = a.firstWhere((x) => x.qid == 'Q1');
    expect(q1.held, isTrue);
    expect(q1.risk, 'low');
  }, skip: skip);

  test('motors: each AI tool with its guard, and each project\'s roles (M5)', () {
    final out = fixture('motors')!;
    final m = Motor.parse(out);
    expect(m.any((x) => x.name == 'claude' && x.guarded), isTrue);
    expect(m.any((x) => x.name == 'codex' && !x.guarded), isTrue);
    final r = Roles.parse(out);
    expect(r, isNotEmpty);
    expect(r.values.every((x) => ['claude', 'codex'].contains(x.executor) && ['cloud', 'local'].contains(x.runner)), isTrue);
    final s = sections(fixture('snapshot')!)!;
    expect(s.map((x) => x.name), contains('motors'));
  }, skip: skip);

  test('a queue that waits for another task says so, not "ready" (3.0.107)', () {
    final b = Brief.parse('v|1\nst|p|queued|2|stuck|T5\nst|q|queued|1|deps|T9\nst|r|queued|1|next\n');
    expect(b.states['p']!.c, 'T5');
    Words.turkish = false;
    expect(b.states['p']!.detail, contains('T5 does not count as done'));
    expect(b.states['p']!.detail, isNot(contains('ready')));
    expect(b.states['q']!.detail, contains('before T9 is done'));
    expect(b.states['r']!.detail, '1 tasks ready.');
    Words.turkish = true;
    expect(b.states['p']!.detail, contains('T5 bitmiş sayılmıyor'));
    Words.turkish = false;
  });

  test('a snapshot cut before @@end is not used', () {
    expect(sections('@@brief 0\nv|1\n'), isNull);
    expect(sections('@@brief 0\nv|1\n@@end\n')!.single.body, 'v|1\n');
  });

  test('options: letters and texts; picking one keeps what the owner wrote', () {
    final o = parseOptions('A) 49 TL B) 59 TL, yıllık');
    expect(o.map((x) => x.letter), ['A', 'B']);
    expect(o[1].text, '59 TL, yıllık');
    var t = pickOption('', o[0], o);
    expect(t, 'A) 49 TL');
    t = pickOption('$t ama önce sor', o[1], o);
    expect(t, 'B) 59 TL, yıllık ama önce sor');
    expect(pickOption(t, o[1], o), 'ama önce sor');
  });
}
