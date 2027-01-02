// The projects, their newest reports and the questions as flarmony prints them (macapp/Sources/TimelineData.swift
// `ProjectItem`, `ProgressInfo`, Data.swift `AskItem`), and small readers of the window's outputs; split from
// records.dart (no source file over 700 lines), which exports them.
import 'records.dart';

/// A registered project (`flarmony project list`: "P|name|prio|path|reports|emulator|simulator|ports|note|session|title").
class ProjectItem {
  const ProjectItem({required this.name, this.prio = '2', this.path = '', this.reports = '.flarmony-reports', this.emulator = '',
      this.simulator = '', this.ports = '', this.note = '', this.session = '', this.title = ''});
  final String name;
  final String prio;
  final String path;
  final String reports;
  final String emulator;
  final String simulator;
  final String ports;
  final String note;
  final String session;

  /// Its name as its owner wrote it (3.0.145), empty when that is [name] itself.
  final String title;

  bool get sessionRunning => session.startsWith('running');

  static List<ProjectItem> parse(String out) => [
        for (final f in records(out))
          if (at(f, 0) == 'P')
            ProjectItem(
              name: at(f, 1),
              prio: at(f, 2),
              path: at(f, 3),
              reports: at(f, 4),
              emulator: at(f, 5),
              simulator: at(f, 6),
              ports: at(f, 7),
              note: at(f, 8),
              session: at(f, 9),
              title: at(f, 10),
            ),
      ];
}

/// What a project is called on the screen (3.0.145, the owner 2 Jan 2027: "show its name as it was written"): "Top Çizimi",
/// kept by flarmony beside its id "top_cizimi". Commands, files, logs and the widgets' keys go by the id.
class ProjectNames {
  static Map<String, String> titles = const {};

  /// The projects as just read: their names are the screen's from now on.
  static List<ProjectItem> keep(List<ProjectItem> list) {
    titles = {for (final p in list) if (p.title.isNotEmpty) p.name: p.title};
    return list;
  }
}

String shownName(String id) => ProjectNames.titles[id] ?? id;

/// A project's newest task report (`flarmony progress <p> <n>`: "T|file|title|status|age", "L|line").
class ProgressInfo {
  const ProgressInfo({this.file = '', this.title = '', this.status = '', this.age, this.lines = const []});
  final String file;
  final String title;
  final String status;
  final int? age;
  final List<String> lines;

  static ProgressInfo parse(String out) {
    var file = '', title = '', status = '';
    int? age;
    final lines = <String>[];
    for (final f in records(out)) {
      if (at(f, 0) == 'T') {
        file = at(f, 1);
        title = at(f, 2);
        status = at(f, 3);
        age = intAt(f, 4);
      } else if (at(f, 0) == 'L') {
        lines.add(at(f, 1));
      }
    }
    return ProgressInfo(file: file, title: title, status: status, age: age, lines: lines);
  }
}

class AskOption {
  const AskOption(this.letter, this.text);
  final String letter;
  final String text;
  String get id => letter;
}

/// "A) 49 TL B) 59 TL" -> [A: 49 TL, B: 59 TL]
List<AskOption> parseOptions(String s) {
  final ms = RegExp(r'(?:^|\s)([A-Z])\)\s*').allMatches(s).toList();
  final out = <AskOption>[];
  for (var i = 0; i < ms.length; i++) {
    final letter = ms[i].group(1)!;
    final end = i + 1 < ms.length ? ms[i + 1].start : s.length;
    final text = s.substring(ms[i].end, end < ms[i].end ? ms[i].end : end).trim();
    if (!out.any((o) => o.letter == letter)) out.add(AskOption(letter, text));
  }
  return out;
}

/// The answer box after a click on an option (3.0.47, the owner 29 Nov 14:08: nothing is saved before Send): the option
/// goes first and what the owner wrote after it stays; another option takes its place; the picked one clicked again comes out.
String pickOption(String text, AskOption o, List<AskOption> opts) {
  var rest = text;
  AskOption? was;
  for (final p in opts) {
    final label = '${p.letter}) ${p.text}';
    if (rest.startsWith(label)) {
      was = p;
      rest = rest.substring(label.length);
      break;
    }
  }
  rest = rest.trim();
  if (was?.letter == o.letter) return rest;
  return '${o.letter}) ${o.text}${rest.isEmpty ? '' : ' $rest'}';
}

/// A question (`flarmony asks full`: "A|project|Qn|date|task|state|question|why|options|recommendation|answer|
/// fallback|risk|fallbackAt|shownAt|heldUntil").
class AskItem {
  const AskItem({
    required this.project,
    required this.qid,
    this.date = '',
    this.task = '',
    this.state = 'open',
    this.question = '',
    this.why = '',
    this.options = '',
    this.recommendation = '',
    this.answer = '',
    this.fallback = '',
    this.risk = '',
    this.fallbackAt,
    this.shownAt,
    this.heldUntil,
    this.own = false,
    this.nth = 1,
  });
  final String project;
  final String qid;
  final String date;
  final String task;
  final String state; // open | replied (answered here, the reviewer has not processed it yet)
  final String question;
  final String why;
  final String options;
  final String recommendation;
  final String answer;
  final String fallback;
  final String risk; // low | medium | high | ""
  final int? fallbackAt;
  final int? shownAt; // when it reached the owner; null while it is held
  final int? heldUntil;
  final bool own; // it came at once though its risk is not high: one of Flarmony's own (3.0.143)
  final int nth; // 2 for the second question with the same number in the file: a card of its own

  String get id => nth < 2 ? '$project/$qid' : '$project/$qid#$nth';

  /// Wants the owner at once.
  bool get urgent => risk == 'high' || own;

  /// Held: Flarmony keeps it back until the next question hour or next week.
  bool get held => state == 'open' && shownAt == null && heldUntil != null;

  /// The projects whose questions file could not be read ("E|<project>|unreadable").
  static List<String> unread(String out) => [
        for (final f in records(out))
          if (at(f, 0) == 'E') at(f, 1),
      ];

  static List<AskItem> parse(String out) {
    final seen = <String, int>{};
    // a pipe in the options comes as a broken bar (a record's fields are parted by pipes)
    String whole(String s) => s.replaceAll('¦', '|');
    return [
      for (final f in records(out))
        if (at(f, 0) == 'A')
          AskItem(
            project: at(f, 1),
            qid: at(f, 2),
            date: at(f, 3),
            task: at(f, 4),
            state: at(f, 5),
            question: at(f, 6),
            why: at(f, 7),
            options: whole(at(f, 8)),
            recommendation: whole(at(f, 9)),
            answer: at(f, 10),
            fallback: at(f, 11),
            risk: at(f, 12),
            fallbackAt: intAt(f, 13),
            shownAt: intAt(f, 14),
            heldUntil: intAt(f, 15),
            own: at(f, 16) == '1',
            nth: seen.update('${at(f, 1)}/${at(f, 2)}', (n) => n + 1, ifAbsent: () => 1),
          ),
    ];
  }
}

/// A filling limit is worth the owner's attention only when the pace of the window so far fills it before it resets,
/// and never in its last 15 minutes (the owner, 30 Nov: 97% with 10 minutes left was asked).
bool quotaWorthAsking({required double used, required int reset, required int span, required int now}) {
  final left = reset - now;
  if (left <= 15 * 60) return false;
  final elapsed = span - left > 60 ? span - left : 60;
  final projected = used + used / elapsed * left;
  return projected >= 100;
}

/// Each older task's reason from the R|project|task|reason records of `tasks <p> --older` (3.0.47).
Map<String, String> olderReasons(String out, String project) => {
      for (final f in records(out))
        if (at(f, 0) == 'R' && at(f, 1) == project) at(f, 2): at(f, 3),
    };

/// What a task is called in the app: the reviewer's Turkish brief, else the prompt's title, else its id.
String taskName({required String brief, required String title, required String id}) {
  if (brief.isNotEmpty) return brief;
  if (title.isNotEmpty) return title;
  return id;
}
