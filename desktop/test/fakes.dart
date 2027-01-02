// What the tests give the app in place of flarmony and the machine (not a test file itself: no _test in its name).
import 'package:flarmony_desktop/src/cli.dart';
import 'package:flarmony_desktop/src/host.dart';
import 'package:flarmony_desktop/src/model.dart';
import 'package:flutter_test/flutter_test.dart';

/// flarmony: the snapshot the test sets, and an answer by the command's first word.
class FakeCli implements Cli {
  FakeCli([this.snapshot = '@@flarmony 0\n@@brief 0\nv|1\n@@end\n']);

  String snapshot;
  int snapshotCode = 0;
  final List<List<String>> calls = [];
  final List<String?> inputs = [];

  /// The answers by the command's first word (and "project new", "project add" by their second); else exit 0, empty.
  final Map<String, CliResult> answers = {};

  /// A command (its first word) that ends only when the test says so.
  final Map<String, Future<void>> waits = {};

  @override
  Future<CliResult> run(List<String> args, {String? input}) async {
    calls.add(args);
    inputs.add(input);
    if (args.first == 'snapshot') return CliResult(snapshotCode, snapshot);
    final w = waits[args.first];
    if (w != null) await w;
    if (args.length > 1 && answers.containsKey('${args[0]} ${args[1]}')) return answers['${args[0]} ${args[1]}']!;
    return answers[args.first] ?? const CliResult(0, '');
  }

  int count(String first) => calls.where((c) => c.first == first).length;
}

/// The machine: nothing watched changes unless the test marks it; no sound; files the test lists.
class FakeHost extends Host {
  final Map<String, String> marks = {};
  int beeps = 0;
  final Set<String> files = {};
  final List<String> opened = [];

  /// The files' text the app reads (an audit pick's summary and reasons); others read as missing.
  final Map<String, String> texts = {};

  @override
  Future<String?> read(String path) async => texts[path];

  @override
  Future<String> stamp(List<String> paths) async => [for (final p in paths) '$p|${marks[p] ?? '-'}'].join('\n');

  /// What was put on the clipboard.
  final List<String> copied = [];

  @override
  Future<void> copy(String text) async => copied.add(text);

  @override
  void beep() => beeps++;

  @override
  Future<bool> exists(String path) async => files.contains(path);

  @override
  Future<bool> open(String target) async {
    opened.add(target);
    return true;
  }
}

Model fakeModel(FakeCli cli, [FakeHost? host]) => Model(cli, host: host ?? FakeHost());

/// A snapshot with one project, gamma, and the brief lines and questions given.
String snap({List<String> brief = const [], List<String> asks = const [], List<String> motors = const []}) => [
      '@@flarmony 0',
      'root|/x/flarmony',
      'conf|/x/flarmony',
      'home|/x',
      '@@brief 0',
      'v|1',
      'owner|Deniz|ASK_DENIZ.md|English',
      'cfg|tz_offset|0',
      'st|gamma|asks|1|',
      ...brief,
      '@@projects',
      'P|gamma|2|/x/gamma|.flarmony-reports|-|-|-|-|-',
      '@@progress gamma',
      '@@events',
      '@@asks',
      ...asks,
      '@@motors',
      ...motors,
      '@@end',
      '',
    ].join('\n');

/// A question: "A|project|Qn|date|task|state|question|why|options|recommendation|answer|fallback|risk|fallbackAt|shownAt|heldUntil".
String askLine(String qid, {String project = 'gamma', String risk = '', String question = '', String options = 'A) 49 TL B) 59 TL'}) =>
    'A|$project|$qid|2026-12-05|G1|open|${question.isEmpty ? 'Which price for $qid?' : question}|for the plan|$options|A|||$risk||1796000000|';

/// A widget test that lets the toast's 5 seconds run out at its end (no timer may be left when the test ends).
void uiTest(String description, Future<void> Function(WidgetTester tester) body) => testWidgets(description, (tester) async {
      await body(tester);
      await tester.pump(const Duration(seconds: 6));
    });
