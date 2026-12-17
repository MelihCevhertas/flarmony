// What flarmony prints, read: the sections of `flarmony snapshot` and the "|"-separated records inside them. The Mac
// app's parsers (macapp/Sources) read the same records; test/contract_test.dart reads what the CLI printed in its own
// test run.

/// One section of `flarmony snapshot`: "@@<name>[ <arg>]" opens it.
class Section {
  const Section(this.name, this.arg, this.body);
  final String name;
  final String arg;
  final String body;
}

/// The sections in order, or null when the output was cut off before "@@end" (then nothing of it is used).
List<Section>? sections(String out) {
  final res = <Section>[];
  String? name;
  var arg = '';
  var body = <String>[];
  void close() {
    if (name != null) res.add(Section(name, arg, body.isEmpty ? '' : '${body.join('\n')}\n'));
  }

  for (final line in out.split('\n')) {
    if (line.startsWith('@@')) {
      close();
      final head = line.substring(2).trimRight();
      if (head == 'end') return res;
      final sp = head.indexOf(' ');
      name = sp < 0 ? head : head.substring(0, sp);
      arg = sp < 0 ? '' : head.substring(sp + 1);
      body = <String>[];
    } else if (name != null) {
      body.add(line);
    }
  }
  return null;
}

List<List<String>> records(String out) =>
    out.split('\n').where((l) => l.trim().isNotEmpty).map((l) => l.replaceAll('\r', '').split('|')).toList();

String at(List<String> f, int i) => i < f.length ? f[i] : '';
int? intAt(List<String> f, int i) => int.tryParse(at(f, i));

/// A project's state (brief "st|project|code|a|b").
class ProjectState {
  const ProjectState(this.code, this.a, this.b, [this.c = '']);
  final String code;
  final String a;
  final String b;
  final String c; // 3.0.107: "queued|<n>|deps|<tasks>" (or stuck), "queued|<n>|cap|<cap>"
}

/// Something that needs the owner (brief "att|severity|code|project|a|b").
class Attention {
  const Attention(this.severity, this.code, this.project, this.a, this.b);
  final String severity; // red | orange | amber | info
  final String code;
  final String project; // "" when it is about the whole machine
  final String a;
  final String b;

  int get rank => switch (severity) { 'red' => 0, 'orange' => 1, 'amber' => 2, _ => 3 };
}

/// What `flarmony brief` says that this app shows.
class Brief {
  bool ok = false;
  String error = '';
  int format = 0;
  String now = '';
  String owner = 'Owner';
  String askFile = 'ASK_OWNER.md';
  String ownerLang = '';
  int? tzOffset;
  final Map<String, ProjectState> states = {};
  final Map<String, String> modes = {};
  final List<Attention> attention = [];
  final List<RatePick> ratePicks = [];
  String agy = 'none'; // the Antigravity CLI: ready (Flarmony's check proven here) | unproven | none (cfg|agy, M3)

  // 3.0.112, the Mac app's overview and project pages on Windows: what brief says that they show
  String budget = 'normal'; // new tasks: normal | tight (priority only) | stop
  int working = 0; // tasks running now (slots|n|max)
  int maxActive = 2;
  bool dispInstalled = true; // the dispatch job (disp|installed|age|current)
  int? dispAge;
  final Map<String, RunInfo> runs = {}; // each project's background run (run|p|state|detail|age|log)
  final Map<String, ProjSet> projSet = {}; // each project's own settings (ps|…)
  final Map<String, QueueInfo> queues = {}; // each project's queue (qd|p|queued|held|today|cap)

  String mode(String project) => modes[project] ?? 'interactive';

  /// "Hepsini durdur" is on (flarmony halt): nothing new starts anywhere.
  bool get halted => attention.any((a) => a.code == 'halt');

  static Brief parse(String out) {
    final b = Brief()..ok = true;
    for (final f in records(out)) {
      switch (at(f, 0)) {
        case 'v':
          b.format = intAt(f, 1) ?? 0;
        case 'now':
          b.now = at(f, 2);
        case 'owner':
          if (at(f, 1).isNotEmpty) b.owner = at(f, 1);
          if (at(f, 2).isNotEmpty) b.askFile = at(f, 2);
          b.ownerLang = at(f, 3);
        case 'cfg':
          if (at(f, 1) == 'tz_offset') b.tzOffset = intAt(f, 2);
          if (at(f, 1) == 'agy') b.agy = at(f, 2);
        case 'st':
          b.states[at(f, 1)] = ProjectState(at(f, 2), at(f, 3), at(f, 4), at(f, 5));
        case 'm':
          b.modes[at(f, 1)] = at(f, 2);
        case 'rate':
          b.ratePicks.add(RatePick(at(f, 1), at(f, 2), at(f, 3) == '-' ? '' : at(f, 3), at(f, 4) == '-' ? '' : at(f, 4),
              at(f, 5), at(f, 6) == '-' ? '' : at(f, 6), at(f, 7)));
        case 'att':
          b.attention.add(Attention(at(f, 1), at(f, 2), at(f, 3) == '-' ? '' : at(f, 3), at(f, 4), at(f, 5)));
        case 'budget':
          if (at(f, 1).isNotEmpty) b.budget = at(f, 1);
        case 'slots':
          b.working = intAt(f, 1) ?? 0;
          b.maxActive = intAt(f, 2) ?? 2;
        case 'disp':
          b.dispInstalled = at(f, 1) == '1';
          b.dispAge = intAt(f, 2);
        case 'run':
          b.runs[at(f, 1)] = RunInfo(at(f, 2), at(f, 3), intAt(f, 4), at(f, 5) == '-' ? '' : at(f, 5));
        case 'ps':
          b.projSet[at(f, 1)] = ProjSet.parse(f);
        case 'qd':
          b.queues[at(f, 1)] = QueueInfo(intAt(f, 2) ?? 0, at(f, 3) == '-' ? '' : at(f, 3), intAt(f, 4) ?? 0, intAt(f, 5) ?? 8);
      }
    }
    b.attention.sort((x, y) => x.rank.compareTo(y.rank));
    return b;
  }
}

/// A project (`flarmony project list`: "P|name|prio|path|reports|emulator|simulator|ports|note|session").
class Project {
  const Project(this.name, this.prio, this.path, this.note);
  final String name;
  final String prio;
  final String path;
  final String note;

  static List<Project> parse(String out) => records(out)
      .where((f) => at(f, 0) == 'P')
      .map((f) => Project(at(f, 1), at(f, 2), at(f, 3), at(f, 8)))
      .toList();
}

/// A question (`flarmony asks full`: "A|project|Qn|date|task|state|question|why|options|recommendation|answer|
/// fallback|risk|fallbackAt|shownAt|heldUntil").
class Ask {
  const Ask({
    required this.project,
    required this.qid,
    required this.date,
    required this.task,
    required this.state,
    required this.question,
    required this.why,
    required this.options,
    required this.recommendation,
    required this.answer,
    required this.risk,
    this.shownAt,
    this.heldUntil,
  });
  final String project;
  final String qid;
  final String date;
  final String task;
  final String state; // open | replied
  final String question;
  final String why;
  final String options;
  final String recommendation;
  final String answer;
  final String risk; // low | medium | high | ""
  final int? shownAt;
  final int? heldUntil;

  String get id => '$project/$qid';

  /// Held: Flarmony keeps it back until the next question hour.
  bool get held => state == 'open' && shownAt == null && heldUntil != null;

  static List<Ask> parse(String out) => records(out)
      .where((f) => at(f, 0) == 'A')
      .map((f) => Ask(
            project: at(f, 1),
            qid: at(f, 2),
            date: at(f, 3),
            task: at(f, 4),
            state: at(f, 5),
            question: at(f, 6),
            why: at(f, 7),
            options: at(f, 8),
            recommendation: at(f, 9),
            answer: at(f, 10),
            risk: at(f, 12),
            shownAt: intAt(f, 14),
            heldUntil: intAt(f, 15),
          ))
      .toList();
}

/// An option of a question: "A) 49 TL B) 59 TL" holds A and B.
class AskOption {
  const AskOption(this.letter, this.text);
  final String letter;
  final String text;
  String get label => '$letter) $text';
}

List<AskOption> parseOptions(String s) {
  final re = RegExp(r'(?:^|\s)([A-Z])\)\s*');
  final ms = re.allMatches(s).toList();
  final out = <AskOption>[];
  for (var i = 0; i < ms.length; i++) {
    final letter = ms[i].group(1)!;
    final end = i + 1 < ms.length ? ms[i + 1].start : s.length;
    final text = s.substring(ms[i].end, end).trim();
    if (!out.any((o) => o.letter == letter)) out.add(AskOption(letter, text));
  }
  return out;
}

/// The answer box after a click on an option (the owner, 29 Nov: nothing is sent before Send): the option goes first
/// and what the owner wrote after it stays; another option takes its place; the picked one clicked again comes out.
String pickOption(String text, AskOption o, List<AskOption> opts) {
  var rest = text;
  AskOption? was;
  for (final p in opts) {
    if (rest.startsWith(p.label)) {
      was = p;
      rest = rest.substring(p.label.length);
      break;
    }
  }
  rest = rest.trim();
  if (was?.letter == o.letter) return rest;
  return rest.isEmpty ? o.label : '${o.label} $rest';
}

/// A task picked for the audit in the last 7 days (brief "rate|project|task|rating|by|state|question|auditor|model").
class RatePick {
  const RatePick(this.project, this.task, this.rating, this.by, this.state, this.question, this.auditor);
  final String project;
  final String task;
  final String rating; // good | ok | bad, "" while nobody rated it
  final String by; // owner | claude | codex | agy | ""
  final String state; // done | wait | running | queued | failed | todo | off
  final String question;
  final String auditor;
}

/// An event (`flarmony events`: "e|time|text").
class EventItem {
  const EventItem(this.time, this.text);
  final String time;
  final String text;

  static List<EventItem> parse(String out) =>
      records(out).where((f) => at(f, 0) == 'e').map((f) => EventItem(at(f, 1), at(f, 2))).toList();
}

/// A project's newest task report (`flarmony progress <p> <n>`: "T|file|title|status|age", "L|line").
class Progress {
  Progress(this.file, this.title, this.status, this.age, this.lines);
  final String file;
  final String title;
  final String status;
  final int? age;
  final List<String> lines;

  static Progress parse(String out) {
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
    return Progress(file, title, status, age, lines);
  }
}

/// An AI tool Flarmony can run (`flarmony motors --records`, the snapshot's @@motors, M5):
/// "M|motor|label|command or -|in|out|missing|unknown|login end or -|guard yes|no|roles|in use yes|no|uses" (uses,
/// 3.0.99: "executor:N reviewer:N second:N auditor:N appraisal:N", how many projects it does each role for).
class Motor {
  const Motor(this.name, this.label, this.command, this.login, this.ends, this.guarded, this.roles, this.inUse,
      [this.uses = const {}]);
  final String name;
  final String label;
  final String command; // "" when not found
  final String login; // in | out | missing | unknown
  final int? ends;
  final bool guarded;
  final List<String> roles;
  final bool inUse;
  final Map<String, int> uses;

  bool get installed => command.isNotEmpty;
  bool can(String role) => roles.contains(role);

  /// Orange in the list: one a role needs here that is missing or logged out.
  bool get ok => login == 'in' || (login == 'unknown' && command.isNotEmpty) || (!inUse && login != 'out');

  static List<Motor> parse(String out) => records(out)
      .where((f) => at(f, 0) == 'M')
      .map((f) => Motor(at(f, 1), at(f, 2), at(f, 3) == '-' ? '' : at(f, 3), at(f, 4), intAt(f, 5), at(f, 6) == 'yes',
          at(f, 7).split(' ').where((r) => r.isNotEmpty).toList(), at(f, 8) == 'yes', motorUses(at(f, 9))))
      .toList();
}

/// "executor:6 reviewer:6 second:0 auditor:6 appraisal:1" as numbers by role (3.0.99).
Map<String, int> motorUses(String s) => {
      for (final p in s.split(' '))
        if (p.contains(':') && int.tryParse(p.substring(p.indexOf(':') + 1)) != null)
          p.substring(0, p.indexOf(':')): int.parse(p.substring(p.indexOf(':') + 1)),
    };

/// A project's roles (`flarmony motors --records`: "R|project|executor|reviewer|auditor|its own auditor or -|runner
/// |second opinion|audit share"): the executor and the reviewer as they run, who rates its picked tasks, where its
/// reviewer runs, who gives a second opinion on its risky tasks (3.0.99), the share of its accepted tasks audited.
class Roles {
  const Roles(this.executor, this.reviewer, this.auditor, this.ownAuditor, this.runner,
      [this.second = 'off', this.pct]);
  final String executor; // claude | codex | agy
  final String reviewer; // claude | codex
  final String auditor; // owner | claude | codex | agy | off
  final String ownAuditor; // its own setting, "" none
  final String runner; // cloud | local
  final String second; // off | claude | codex | agy
  final int? pct; // percent

  static Map<String, Roles> parse(String out) => {
        for (final f in records(out).where((f) => at(f, 0) == 'R'))
          at(f, 1): Roles(at(f, 2), at(f, 3), at(f, 4), at(f, 5) == '-' ? '' : at(f, 5), at(f, 6),
              at(f, 7).isEmpty ? 'off' : at(f, 7), intAt(f, 8)),
      };
}

/// A project's background run (brief "run|p|state|detail|age|log"): running, ended (rc=N) or none.
class RunInfo {
  const RunInfo(this.state, this.detail, this.age, this.log);
  final String state; // running | ended | none
  final String detail;
  final int? age; // seconds since it started or ended
  final String log;
}

/// A project's own settings (brief "ps|p|cap|hours|dryrun|agent|second|runner|auditor|model|reviewer|share").
class ProjSet {
  const ProjSet({this.cap, this.hours = '', this.dryRun = false, this.agent = 'claude', this.second = 'off',
      this.runner = 'cloud', this.auditor = '', this.auditorModel = '', this.reviewer = 'claude', this.auditPct});
  final int? cap; // tasks a day; null: no cap of its own
  final String hours; // "9-18" or ""
  final bool dryRun;
  final String agent;
  final String second;
  final String runner; // cloud | local
  final String auditor;
  final String auditorModel;
  final String reviewer;
  final int? auditPct;

  static ProjSet parse(List<String> f) => ProjSet(
        cap: intAt(f, 2),
        hours: at(f, 3) == '-' ? '' : at(f, 3),
        dryRun: at(f, 4) == '1',
        agent: at(f, 5).isEmpty ? 'claude' : at(f, 5),
        second: at(f, 6) == 'on' ? 'codex' : (const ['claude', 'codex', 'agy'].contains(at(f, 6)) ? at(f, 6) : 'off'),
        runner: at(f, 7) == 'local' ? 'local' : 'cloud',
        auditor: at(f, 8) == '-' ? '' : at(f, 8),
        auditorModel: at(f, 9) == '-' ? '' : at(f, 9),
        reviewer: at(f, 10) == 'codex' ? 'codex' : 'claude',
        auditPct: intAt(f, 11),
      );
}

/// A project's queue (brief "qd|p|queued|held|today|cap").
class QueueInfo {
  const QueueInfo(this.queued, this.held, this.today, this.cap);
  final int queued;
  final String held; // the task after which the queue waits for the reviewer
  final int today;
  final int cap;
}

/// A task in a project's queue (`flarmony work <p>`: "W|p|id|state|order|title|brief|prio|model|when|depends|goal")
/// and what a finished one was about ("F|p|id|title|brief|goal|result|reason").
class WorkItem {
  const WorkItem(this.id, this.state, this.order, this.title, this.brief, this.prio);
  final String id;
  final String state; // running | next | queued | night | depends | writing
  final int order;
  final String title;
  final String brief;
  final String prio;
  String get name => brief.isNotEmpty ? brief : (title.isNotEmpty ? title : id);
}

class WorkInfo {
  final List<WorkItem> queued = [];
  final Map<String, String> doneNames = {}; // a finished task's id: its name (the brief, else the title)

  static WorkInfo parse(String out) {
    final w = WorkInfo();
    for (final f in records(out)) {
      if (at(f, 0) == 'W') {
        w.queued.add(WorkItem(at(f, 2), at(f, 3), intAt(f, 4) ?? 0, at(f, 5), at(f, 6), at(f, 7)));
      } else if (at(f, 0) == 'F') {
        final brief = at(f, 4), title = at(f, 3);
        w.doneNames[at(f, 2)] = brief.isNotEmpty ? brief : title;
      }
    }
    w.queued.sort((a, b) => a.order.compareTo(b.order));
    return w;
  }
}

/// A finished task (`flarmony tasks`: "C|p|task|start|end|status|usd|from|to|method|outcome").
class TaskDone {
  const TaskDone(this.project, this.task, this.start, this.end, this.status, this.outcome);
  final String project;
  final String task;
  final int start;
  final int end;
  final String status; // done | blocked | partial | failed | …
  final String outcome; // accepted | rejected | -

  static List<TaskDone> parse(String out) => records(out)
      .where((f) => at(f, 0) == 'C')
      .map((f) => TaskDone(at(f, 1), at(f, 2), intAt(f, 3) ?? 0, intAt(f, 4) ?? 0, at(f, 5),
          at(f, 10).isEmpty ? '-' : at(f, 10)))
      .toList();
}

/// One project's week in numbers (`flarmony score --records`: "S|p|done|tasks|success|accepted|rejected|rate|
/// cameBack|shipped|queueHours|asks|…").
class ScoreRow {
  ScoreRow([this.done = 0, this.tasks = 0, this.accepted = 0, this.rejected = 0, this.cameBack = 0, this.shipped = 0,
      this.asks = 0]);
  int done;
  int tasks;
  int accepted;
  int rejected;
  int cameBack;
  int shipped;
  int asks;

  int? get acceptRate => accepted + rejected > 0 ? accepted * 100 ~/ (accepted + rejected) : null;

  static Map<String, ScoreRow> parse(String out) => {
        for (final f in records(out).where((f) => at(f, 0) == 'S'))
          at(f, 1): ScoreRow(intAt(f, 2) ?? 0, intAt(f, 3) ?? 0, intAt(f, 5) ?? 0, intAt(f, 6) ?? 0, intAt(f, 8) ?? 0,
              intAt(f, 9) ?? 0, intAt(f, 11) ?? 0),
      };

  static ScoreRow total(Map<String, ScoreRow> rows) {
    final t = ScoreRow();
    for (final r in rows.values) {
      t.done += r.done;
      t.tasks += r.tasks;
      t.accepted += r.accepted;
      t.rejected += r.rejected;
      t.cameBack += r.cameBack;
      t.shipped += r.shipped;
      t.asks += r.asks;
    }
    return t;
  }
}
