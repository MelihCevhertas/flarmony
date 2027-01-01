// What flarmony prints, read: the sections of `flarmony snapshot` and the "|"-separated records inside them, as the Mac
// app reads them (macapp/Sources/TimelineData.swift `Snapshot`, Data.swift). The words for them are in words.dart; the
// window's own commands (usage, quota, tasks, stats, score, work, lessons) in data.dart; the projects and questions in
// items.dart. test/swift_test.dart reads what the CLI printed in its own test run.
import 'clock.dart';

export 'items.dart';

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

  for (final raw in out.split('\n')) {
    final line = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
    if (line.startsWith('@@')) {
      close();
      final head = line.substring(2);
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

/// Each line's fields ("|"-separated, empty fields kept); empty lines left out.
List<List<String>> records(String out) =>
    out.split('\n').where((l) => l.isNotEmpty && l != '\r').map((l) => l.replaceAll('\r', '').split('|')).toList();

String at(List<String> f, int i) => i < f.length ? f[i] : '';
int? intAt(List<String> f, int i) => int.tryParse(at(f, i));

/// "5.45" or "5,45" (an older flarmony under a Turkish locale) → 5.45
double? numOf(String s) => double.tryParse(s) ?? double.tryParse(s.replaceAll(',', '.'));

/// a < b as releases ("3.0.9" < "3.0.10"); a text that is not one is never older.
bool versionOlder(String a, String b) {
  final x = a.split('.').map(int.tryParse).toList(), y = b.split('.').map(int.tryParse).toList();
  if (x.contains(null) || y.contains(null)) return false;
  for (var i = 0; i < x.length || i < y.length; i++) {
    final p = i < x.length ? x[i]! : 0, q = i < y.length ? y[i]! : 0;
    if (p != q) return p < q;
  }
  return false;
}

String _dash(String s) => s == '-' ? '' : s;

class LockInfo {
  const LockInfo({this.held = false, this.project = '', this.task = '', this.step = '', this.age, this.refreshed, this.flags = const []});
  final bool held;
  final String project;
  final String task;
  final String step;
  final int? age;
  final int? refreshed;
  final List<String> flags;
}

class QueueItem {
  const QueueItem(this.pos, this.project, this.task, this.step, this.prio, this.state, this.waited, this.aged);
  final String pos;
  final String project;
  final String task;
  final String step;
  final String prio;
  final String state;
  final int? waited;
  final bool aged;
}

class ExecItem {
  const ExecItem(this.name, this.prio, this.state, this.task, this.workingFor, this.lastTick, this.interval, this.directive,
      this.prompt, this.noTick);
  final String name;
  final String prio;
  final String state;
  final String task;
  final int? workingFor;
  final int? lastTick;
  final String interval;
  final String directive;
  final String prompt;
  final bool noTick;
}

class ResidentItem {
  const ResidentItem(this.project, this.what, this.since, this.until, this.overdue, this.note);
  final String project;
  final String what;
  final String since;
  final String until;
  final bool overdue;
  final String note;
  String get id => '$project/$what';
}

class EventItem {
  const EventItem(this.id, this.time, this.text);
  final int id;
  final String time;
  final String text;

  /// `flarmony events`: "e|time|text", newest last.
  static List<EventItem> parse(String out) {
    final res = <EventItem>[];
    var i = 0;
    for (final f in records(out)) {
      if (at(f, 0) == 'e') res.add(EventItem(i, at(f, 1), at(f, 2)));
      i++;
    }
    return res;
  }
}

/// A project's background run (brief "run|p|state|detail|age|log"): running, ended (rc=N) or none.
class RunInfo {
  const RunInfo({this.state = 'none', this.detail = '', this.age, this.log = ''});
  final String state; // running | ended | none
  final String detail; // pid when running, rc=N when ended
  final int? age; // seconds since it started (running) or ended
  final String log;
}

class SessionInfo {
  const SessionInfo({this.running = false, this.pid = '', this.age, this.ours = false, this.pending = ''});
  final bool running;
  final String pid;
  final int? age;
  final bool ours; // inside start_session.command's loop: a restart reopens it in the same window
  final String pending; // restart | stop, waiting for the first idle moment
}

class ReviewerRun {
  const ReviewerRun({this.id = '', this.started, this.ended, this.summary = ''});
  final String id; // "LW Reviewer - 3 - 14.11.2026"
  final int? started;
  final int? ended;
  final String summary;
}

/// A message from the owner to a project's reviewer (<reports>/INBOX.md): open → read → answered.
class MessageItem {
  const MessageItem(this.id, this.time, this.state, this.text, this.reply);
  final String id;
  final String time;
  final String state;
  final String text;
  final String reply;
}

/// Lines inside a message arrive joined by a literal \n.
String multiline(String s) => s.replaceAll(r'\n', '\n');

class FireInfo {
  const FireInfo({this.ready = false, this.pending = false, this.fired, this.busy = false, this.local = false});
  final bool ready; // the scheduled task's API trigger is stored: a message starts the reviewer at once
  final bool pending; // a message came while the reviewer ran; dispatch starts it when that run ends
  final int? fired;
  final bool busy; // a reviewer run of this project is going
  final bool local; // its reviewer runs on this machine (3.0.125): started at once, no trigger to remove
}

class BacklogInfo {
  const BacklogInfo({this.open = 0, this.handed = 0});
  final int open;
  final int handed;
}

/// A project's state as bin/flarmony decides it (brief "st|project|code|a|b|c"); its words are in words.dart.
class ProjectState {
  const ProjectState([this.code = '', this.a = '', this.b = '', this.c = '']);
  final String code;
  final String a;
  final String b;
  final String c; // 3.0.107: "queued|<n>|deps|<tasks>" (or stuck), "queued|<n>|cap|<cap>"
}

/// Something that needs the owner (brief "att|severity|code|project|a|b[|c|d]", plus the limit warnings the app adds).
class AttentionItem {
  const AttentionItem(this.severity, this.code, this.project, this.a, this.b, {this.c = '', this.d = ''});
  final String severity; // red | orange | amber | info
  final String code;
  final String project; // "" when it is about the whole machine
  final String a;
  final String b;

  /// More of what it is about, where the brief gives it (3.0.131, "untracked": the question's words and the answer
  /// as the file has it).
  final String c;
  final String d;

  String get id => '$code/$project/$a';

  int get rank => switch (severity) { 'red' => 0, 'orange' => 1, 'amber' => 2, _ => 3 };
}

/// The pilot (brief "pilot|mode|slots|why|budget|on|reserve|reserve night|week|tool"): Flarmony slows new work down near
/// the limits of the tool that does the work, so the owner keeps a part of the 5-hour window for their own use.
class PilotInfo {
  const PilotInfo({this.mode = 'normal', this.slots = 2, this.why = 'off', this.effective = 'normal', this.on = true,
      this.reserve = 20, this.reserveNight = 5, this.week = false, this.tool = 'claude'});
  final String mode; // normal | tight | stop
  final int slots;
  final String why; // - | off | no-data | reserve | near-reserve | week-ahead | week-behind | week-full
  final String effective; // the budget that applies: the owner's or the pilot's, whichever is stricter
  final bool on;
  final int reserve;
  final int reserveNight;
  final bool week;
  final String tool; // whose limits it watches (3.0.144): claude | codex | none

  /// The pilot is changing something right now.
  bool get acting => const ['reserve', 'near-reserve', 'week-ahead', 'week-behind', 'week-full'].contains(why);
}

/// A project's test gate (brief "gate|p|result|task|command"): the command that runs after each finished task.
class GateInfo {
  const GateInfo({this.result = '', this.task = '', this.command = ''});
  final String result; // none | due | running | pass | fail | broken | timeout
  final String task;
  final String command;
}

/// A project's weekly share of Claude's limit (brief "share|p|target|estimate").
class ShareInfo {
  const ShareInfo({this.target, this.estimate});
  final int? target;
  final double? estimate;
}

/// What a project took since its count began (brief "total|p|since|task s|review s|test s|new input|cache write|cache
/// read|output|unread", 3.0.135): the time Flarmony worked on it, without the machine's sleep, and the tokens spent.
class ProjectTotals {
  const ProjectTotals({this.since = 0, this.task = 0, this.review = 0, this.test = 0, this.input = 0, this.cacheRead = 0, this.output = 0, this.unread = 0});

  final int since;
  final int task;
  final int review;
  final int test;

  /// New input, the part written to the cache with it.
  final int input;
  final int cacheRead;
  final int output;

  /// Works whose tokens could not be read (a reviewer in Claude's cloud, the Antigravity CLI).
  final int unread;

  int get seconds => task + review + test;
  int get tokens => input + cacheRead + output;

  static ProjectTotals parse(List<String> f) => ProjectTotals(
        since: intAt(f, 2) ?? 0,
        task: intAt(f, 3) ?? 0,
        review: intAt(f, 4) ?? 0,
        test: intAt(f, 5) ?? 0,
        input: (intAt(f, 6) ?? 0) + (intAt(f, 7) ?? 0),
        cacheRead: intAt(f, 8) ?? 0,
        output: intAt(f, 9) ?? 0,
        unread: intAt(f, 10) ?? 0,
      );
}

/// One model a tool can be given (`flarmony models claude|codex`: "M|model|alias|-", "M|model|ok|-", "M|model|old|needs").
class ModelChoice {
  const ModelChoice(this.name, {this.alias = false, this.needs = ''});
  final String name;
  final bool alias; // the newest of its family that this Claude Code knows (opus, sonnet, haiku, fable)
  final String needs; // the Claude Code version it needs, when this machine's is older ("": it runs here)
  bool get old => needs.isNotEmpty;
}

/// A tool's models on this machine, and its version there ("V|2.1.326"; "": not known).
class ModelMenu {
  const ModelMenu({this.models = const [], this.version = ''});
  final List<ModelChoice> models;
  final String version;

  static ModelMenu parse(String out) {
    final f = records(out);
    return ModelMenu(
      models: [
        for (final r in f)
          if (at(r, 0) == 'M' && at(r, 1).isNotEmpty) ModelChoice(at(r, 1), alias: at(r, 2) == 'alias', needs: at(r, 2) == 'old' ? at(r, 3) : ''),
      ],
      version: f.where((r) => at(r, 0) == 'V').map((r) => at(r, 1)).firstOrNull ?? '',
    );
  }
}

/// A project's own settings (brief "ps|p|cap|hours|dryrun|agent|second|runner|auditor|model|reviewer|share").
class ProjSet {
  const ProjSet({this.cap, this.hours = '', this.dryRun = false, this.agent = 'claude', this.second = 'off',
      this.runner = 'cloud', this.auditor = '', this.auditorModel = '', this.reviewer = 'claude', this.auditPct, this.agentModel = ''});
  final int? cap; // nil: no cap of its own
  final String hours; // "9-18" or ""
  final bool dryRun;
  final String agent; // claude | codex | agy
  final String second; // who reviews its risky tasks read-only (3.0.99): off | claude | codex | agy ("on" before: codex)
  final String runner; // cloud: a scheduled task in Claude's cloud | local: dispatch on this machine
  final String auditor; // owner | claude | codex | agy | off ("" in a brief before 3.0.73)
  final String auditorModel; // the AI's model ("": its own default)
  final String reviewer; // claude | codex
  final int? auditPct; // the share of its accepted tasks picked, percent (3.0.99)
  final String agentModel; // the model all its tasks run on (3.0.133; "": the reviewer's choice per task, else the tool's default)

  int? get hoursFrom => hours.isEmpty ? null : int.tryParse(hours.split('-').first);
  int? get hoursTo => hours.contains('-') ? int.tryParse(hours.split('-').last) : null;

  static ProjSet parse(List<String> f) => ProjSet(
        cap: intAt(f, 2),
        hours: _dash(at(f, 3)),
        dryRun: at(f, 4) == '1',
        agent: at(f, 5).isEmpty ? 'claude' : at(f, 5),
        // second: its motor since 3.0.99 (on/off before: on was Codex)
        second: at(f, 6) == 'on' ? 'codex' : (const ['claude', 'codex', 'agy'].contains(at(f, 6)) ? at(f, 6) : 'off'),
        runner: at(f, 7) == 'local' ? 'local' : 'cloud',
        auditor: _dash(at(f, 8)),
        auditorModel: _dash(at(f, 9)),
        reviewer: at(f, 10) == 'codex' ? 'codex' : 'claude',
        auditPct: intAt(f, 11),
        agentModel: _dash(at(f, 12)),
      );
}

class QueueInfo {
  const QueueInfo({this.queued = 0, this.held = '', this.today = 0, this.cap = 8});
  final int queued;
  final String held; // the task after which the queue waits for the reviewer
  final int today;
  final int cap;
}

/// A project's Codex appraisal (pa| record, 3.0.74): its interval, what happens now, the last score, the last failure.
class ProjAppraise {
  const ProjAppraise({this.every, this.state = 'idle', this.model = '', this.score, this.high, this.doneAt, this.file = '',
      this.failReason = '', this.failAt});
  final int? every; // days between appraisals, at night (null: off, only by the button)
  final String state; // idle | waiting | running
  final String model;
  final int? score;
  final int? high; // how many of the 9 criteria were at 85+
  final int? doneAt;
  final String file;
  final String failReason;
  final int? failAt;

  /// pa|project|every|state|model|score|high|done at|report|failed reason|its time ("-": none)
  static ProjAppraise parse(List<String> f) => ProjAppraise(
        every: intAt(f, 2),
        state: at(f, 3).isEmpty ? 'idle' : at(f, 3),
        model: _dash(at(f, 4)),
        score: intAt(f, 5),
        high: intAt(f, 6),
        doneAt: intAt(f, 7),
        file: _dash(at(f, 8)),
        failReason: _dash(at(f, 9)),
        failAt: intAt(f, 10),
      );
}

/// One of the audit's picks of the last 7 days (brief "rate|project|task|rating|by|state|q|auditor|model").
class RatePick {
  const RatePick({this.project = '', this.task = '', this.rating = '', this.by = '', this.state = '', this.question = '',
      this.auditor = '', this.model = ''});
  final String project;
  final String task;
  final String rating; // good | ok | bad, "" while nobody rated it
  final String by; // owner (melih before 3.0.71) | claude | codex | agy | ""
  final String state; // done | wait | running | queued | failed | todo | off
  final String question;
  final String auditor; // owner | claude | codex | agy | off ("": a brief before 3.0.73)
  final String model;
}

/// "executor:6 reviewer:6 second:0 auditor:6 appraisal:1" (the M| record's 10th field, 3.0.99) as numbers by role.
Map<String, int> motorUses(String s) {
  final d = <String, int>{};
  for (final part in s.split(' ')) {
    final i = part.indexOf(':');
    if (i <= 0) continue;
    final n = int.tryParse(part.substring(i + 1));
    if (n != null) d[part.substring(0, i)] = n;
  }
  return d;
}

/// An AI tool Flarmony can run (`flarmony motors --records`, the snapshot's @@motors, M5):
/// "M|motor|label|command or -|in|out|missing|unknown|login end or -|guard yes|no|roles|in use yes|no|uses".
class MotorInfo {
  const MotorInfo({this.name = '', this.label = '', this.command = '', this.login = '', this.ends, this.guarded = false,
      this.roles = const [], this.inUse = false, this.uses = const {}});
  final String name;
  final String label;
  final String command; // "" when not found
  final String login; // in | out | missing | unknown
  final int? ends; // the login's end (epoch), when known
  final bool guarded;
  final List<String> roles;
  final bool inUse;
  final Map<String, int> uses; // how many projects it does each role for here (3.0.99)

  bool get installed => command.isNotEmpty;
  bool can(String role) => roles.contains(role);
  bool get ok => login == 'in' || (login == 'unknown' && command.isNotEmpty) || (!inUse && login != 'out');

  static List<MotorInfo> parse(String out) => [
        for (final f in records(out))
          if (at(f, 0) == 'M')
            MotorInfo(
              name: at(f, 1),
              label: at(f, 2),
              command: _dash(at(f, 3)),
              login: at(f, 4),
              ends: int.tryParse(at(f, 5)),
              guarded: at(f, 6) == 'yes',
              roles: at(f, 7).split(' ').where((r) => r.isNotEmpty).toList(),
              inUse: at(f, 8) == 'yes',
              uses: motorUses(at(f, 9)),
            ),
      ];
}

/// What `flarmony brief` says (the Mac app's Snapshot): every record the CLI prints, keyed where it has a key.
class Snapshot {
  bool ok = false;
  String error = '';
  String now = '';
  String budget = 'normal';
  int working = 0;
  int maxActive = 2;
  String activity = ''; // the owner's last keyboard or mouse input (brief activity|, melih| before 3.0.71)
  String askFile = 'ASK_OWNER.md'; // the questions file in each reports folder (brief owner|, 3.0.68)
  String ownerLang = ''; // ASK_LANG (brief owner|, 3.0.71): the app's language until one is picked
  int? tzOffset; // seconds east of UTC Flarmony counts in (cfg|tz_offset, 3.0.71)
  String tzLabel = '';
  LockInfo lock = const LockInfo();
  final List<QueueItem> queue = [];
  final List<ExecItem> execs = [];
  final List<ResidentItem> residents = [];
  int waitsThis = 0;
  int waitsLast = 0;
  bool macMini = false;
  final List<EventItem> recent = [];
  int formatVersion = 0;
  final Map<String, String> modes = {};
  final Map<String, RunInfo> runs = {};
  final Map<String, int> asksCount = {};
  bool dispatchInstalled = false;
  int? dispatchAge;
  bool dispatchCurrent = true; // false: an older job (runs are killed); reinstall
  final Map<String, SessionInfo> sessions = {};
  final Map<String, int> runFails = {};
  int runFailsMax = 3;
  final Map<String, QueueInfo> queues = {};
  final Map<String, ReviewerRun> reviewers = {};
  int askHour = 10;
  String agyState = 'none'; // the Antigravity CLI: ready (its guard proven here) | unproven | none (cfg|agy, M3)
  List<MotorInfo> motors = []; // the AI tools here (snapshot @@motors, M5)
  int sessionHours = 2;
  final Map<String, List<MessageItem>> messages = {};
  int? holdUntil; // Claude's usage limit: nothing starts until then
  String holdMessage = '';
  final Map<String, FireInfo> fire = {};
  final Map<String, BacklogInfo> backlog = {};
  final Map<String, ProjectState> states = {};
  final List<AttentionItem> attention = [];
  PilotInfo pilot = const PilotInfo();
  final Map<String, GateInfo> gates = {};
  final Map<String, ShareInfo> shares = {};
  final Map<String, ProjectTotals> totals = {};
  final Map<String, ProjSet> projSet = {};
  final Map<String, ProjAppraise> projAppraise = {};
  final List<RatePick> ratePicks = [];

  /// The projects whose folder macOS keeps from the background job (access|, 3.0.144): the app starts their work.
  final Set<String> refused = {};

  /// The projects whose reviewer has not set them up yet (setup|p|0, 3.0.144).
  final Set<String> unready = {};

  /// Its messages no reviewer has read yet.
  int unreadMessages(String project) => (messages[project] ?? const <MessageItem>[]).where((m) => m.state == 'open').length;

  /// The project's state; an idle one says what its reviewer does or is about to do (3.0.144: "Nothing to do" stood there
  /// while the reviewer was setting the project up and a message waited).
  ProjectState state(String project) {
    final s = states[project] ?? const ProjectState();
    if (s.code != 'idle') return s;
    final waiting = unreadMessages(project);
    if (fire[project]?.busy ?? false) {
      final since = reviewers[project]?.started;
      return ProjectState('reviewing', since == null ? '' : '${nowEpoch() - since}', '$waiting', unready.contains(project) ? 'setup' : '');
    }
    if (unready.contains(project)) return const ProjectState('settingup');
    return waiting > 0 ? ProjectState('unread', '$waiting') : s;
  }

  /// "Hepsini durdur" is on (flarmony halt): nothing new starts anywhere.
  bool get halted => attention.any((a) => a.code == 'halt');

  int get activeQueue => queue.where((q) => q.state != 'expired').length;
  int get openAsks => asksCount.values.fold(0, (a, b) => a + b);
  String mode(String name) => modes[name] ?? 'interactive';

  bool get hasWarning {
    if (lock.flags.isNotEmpty) return true;
    if (residents.any((r) => r.overdue)) return true;
    if (runFails.values.any((n) => n >= runFailsMax)) return true;
    if (queues.values.any((q) => q.held.isNotEmpty)) return true;
    return execs.any((e) => e.noTick && mode(e.name) == 'interactive');
  }

  /// Beside the menu bar icon: how many things need the owner (nothing when none).
  String get menuTitle {
    if (!ok) return '!';
    final n = attention.where((a) => a.rank <= 2).length;
    return n > 0 ? '$n' : '';
  }

  static Snapshot parse(String out) {
    final s = Snapshot()..ok = true;
    for (final f in records(out)) {
      switch (at(f, 0)) {
        case 'v':
          s.formatVersion = intAt(f, 1) ?? 0;
        case 'now':
          s.now = at(f, 2);
        case 'budget':
          s.budget = at(f, 1);
        case 'slots':
          s.working = intAt(f, 1) ?? 0;
          s.maxActive = intAt(f, 2) ?? 2;
        case 'activity' || 'melih':
          s.activity = at(f, 1);
        case 'owner':
          if (at(f, 2).isNotEmpty) s.askFile = at(f, 2);
          s.ownerLang = at(f, 3);
        case 'lock':
          if (at(f, 1) == 'HELD') {
            s.lock = LockInfo(
              held: true,
              project: at(f, 2),
              task: at(f, 3),
              step: at(f, 4),
              age: intAt(f, 5),
              refreshed: intAt(f, 6),
              flags: at(f, 7) == '-' || at(f, 7).isEmpty ? const [] : at(f, 7).split(','),
            );
          }
        case 'q':
          s.queue.add(QueueItem(at(f, 1), at(f, 2), at(f, 3), at(f, 4), at(f, 5), at(f, 6), intAt(f, 7), at(f, 8) == '1'));
        case 'x':
          s.execs.add(ExecItem(at(f, 1), at(f, 2), at(f, 3), at(f, 4), intAt(f, 5), intAt(f, 6), at(f, 7), at(f, 8), at(f, 9),
              at(f, 10) == '1'));
        case 'r':
          s.residents.add(ResidentItem(at(f, 1), at(f, 2), at(f, 3), at(f, 4), at(f, 5) == '1', at(f, 6)));
        case 'w':
          s.waitsThis = intAt(f, 1) ?? 0;
          s.waitsLast = intAt(f, 2) ?? 0;
          s.macMini = at(f, 3) == '1';
        case 'e':
          s.recent.add(EventItem(s.recent.length, at(f, 1), at(f, 2)));
        case 'm':
          s.modes[at(f, 1)] = at(f, 2);
        case 'run':
          s.runs[at(f, 1)] = RunInfo(state: at(f, 2), detail: at(f, 3), age: intAt(f, 4), log: _dash(at(f, 5)));
        case 'asks':
          s.asksCount[at(f, 1)] = intAt(f, 2) ?? 0;
        case 'disp':
          s.dispatchInstalled = at(f, 1) == '1';
          s.dispatchAge = intAt(f, 2);
          s.dispatchCurrent = at(f, 3) != '0';
        case 'sess':
          s.sessions[at(f, 1)] = SessionInfo(
              running: at(f, 2) == 'running', pid: at(f, 3), age: intAt(f, 4), ours: at(f, 5) == '1', pending: at(f, 6));
        case 'rf':
          s.runFails[at(f, 1)] = intAt(f, 2) ?? 0;
          s.runFailsMax = intAt(f, 3) ?? 3;
        case 'rate':
          s.ratePicks.add(RatePick(
            project: at(f, 1),
            task: at(f, 2),
            rating: _dash(at(f, 3)),
            by: _dash(at(f, 4)),
            state: at(f, 5),
            question: _dash(at(f, 6)),
            auditor: at(f, 7),
            model: _dash(at(f, 8)),
          ));
        case 'pa':
          s.projAppraise[at(f, 1)] = ProjAppraise.parse(f);
        case 'ps':
          s.projSet[at(f, 1)] = ProjSet.parse(f);
        case 'qd':
          s.queues[at(f, 1)] = QueueInfo(queued: intAt(f, 2) ?? 0, held: _dash(at(f, 3)), today: intAt(f, 4) ?? 0, cap: intAt(f, 5) ?? 8);
        case 'rv':
          s.reviewers[at(f, 1)] = ReviewerRun(id: at(f, 2), started: intAt(f, 3), ended: intAt(f, 4), summary: at(f, 5));
        case 'cfg':
          switch (at(f, 1)) {
            case 'ask_hour':
              s.askHour = intAt(f, 2) ?? 10;
            case 'session_hours':
              s.sessionHours = intAt(f, 2) ?? 2;
            case 'agy':
              s.agyState = at(f, 2);
            case 'tz_offset':
              s.tzOffset = intAt(f, 2);
            case 'tz_label':
              s.tzLabel = at(f, 2);
          }
        case 'hold':
          s.holdUntil = intAt(f, 1);
          s.holdMessage = at(f, 2);
        case 'msg':
          (s.messages[at(f, 1)] ??= []).add(MessageItem(at(f, 2), at(f, 3), at(f, 4), multiline(at(f, 5)), multiline(at(f, 6))));
        case 'fire':
          s.fire[at(f, 1)] =
              FireInfo(ready: at(f, 2) == '1', pending: at(f, 3) == '1', fired: intAt(f, 4), busy: at(f, 5) == '1', local: at(f, 6) == 'local');
        case 'access':
          s.refused.add(at(f, 1));
        case 'setup':
          if (at(f, 2) == '0') s.unready.add(at(f, 1));
        case 'bl':
          s.backlog[at(f, 1)] = BacklogInfo(open: intAt(f, 2) ?? 0, handed: intAt(f, 3) ?? 0);
        case 'st':
          s.states[at(f, 1)] = ProjectState(at(f, 2), at(f, 3), at(f, 4), at(f, 5));
        case 'att':
          s.attention.add(AttentionItem(at(f, 1), at(f, 2), _dash(at(f, 3)), at(f, 4), at(f, 5), c: at(f, 6), d: at(f, 7)));
        case 'pilot':
          s.pilot = PilotInfo(
            mode: at(f, 1),
            slots: intAt(f, 2) ?? 2,
            why: at(f, 3),
            effective: at(f, 4),
            on: at(f, 5) != 'off',
            reserve: intAt(f, 6) ?? 20,
            reserveNight: intAt(f, 7) ?? 5,
            week: at(f, 8) == 'on',
            tool: at(f, 9).isEmpty ? 'claude' : at(f, 9),
          );
        case 'gate':
          s.gates[at(f, 1)] = GateInfo(result: at(f, 2), task: _dash(at(f, 3)), command: at(f, 4));
        case 'share':
          s.shares[at(f, 1)] = ShareInfo(target: intAt(f, 2), estimate: numOf(at(f, 3)));
        case 'total':
          s.totals[at(f, 1)] = ProjectTotals.parse(f);
      }
    }
    return s;
  }
}
