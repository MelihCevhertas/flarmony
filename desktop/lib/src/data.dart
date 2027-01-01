// The window's own reads, beside the snapshot (macapp/Sources/Data.swift): finished tasks and their cost (`tasks`), the
// lessons (`lessons list 40`), a project's queue (`work <p>`), reviewer runs and question flow (`stats --records`), the
// week in numbers (`score --records`), tokens (`usage --records`) and Claude's limits (`quota --records`).
import 'clock.dart';
import 'records.dart';

/// A finished task (flarmony tasks): its time, its cost at API list prices and its commits.
class TaskCost {
  const TaskCost({required this.project, required this.task, this.start = 0, this.end = 0, this.status = '', this.usd = 0,
      this.from = '-', this.to = '-', this.method = 'bucket', this.outcome = '-'});
  final String project;
  final String task;
  final int start;
  final int end;
  final String status;
  final double usd;
  final String from;
  final String to;
  final String method; // session: the task's own headless session; bucket: the folder's 10-minute buckets; old
  final String outcome; // the reviewer's word: accepted, rejected, - (not yet, or not reported)

  String get id => '$project/$task/$end';
  bool get hasCommits => from != '-' && to != '-' && from != to;

  /// Its commits were not recorded (3.0.43: told apart from a task that made none); `flarmony diff` then finds the
  /// commits made in the task's time, so the diff is still offered.
  bool get noRecord => from == '-' || to == '-';

  /// "C|p|task|start|end|status|usd|from|to|method|outcome", by project, in the CLI's order.
  static Map<String, List<TaskCost>> parse(String out) {
    final all = <String, List<TaskCost>>{};
    for (final f in records(out)) {
      if (at(f, 0) != 'C') continue;
      final t = TaskCost(
        project: at(f, 1),
        task: at(f, 2),
        start: intAt(f, 3) ?? 0,
        end: intAt(f, 4) ?? 0,
        status: at(f, 5),
        usd: numOf(at(f, 6)) ?? 0,
        from: at(f, 7),
        to: at(f, 8),
        method: at(f, 9).isEmpty ? 'bucket' : at(f, 9),
        outcome: at(f, 10).isEmpty ? '-' : at(f, 10),
      );
      (all[t.project] ??= []).add(t);
    }
    return all;
  }
}

/// A lesson one project learned that the others may use (flarmony lessons), newest first.
class Lesson {
  const Lesson(this.id, this.project, this.time, this.text);
  final int id;
  final String project;
  final int time; // when it was written (epoch)
  final String text;

  static List<Lesson> parse(String out) {
    final all = <Lesson>[];
    var i = 0;
    for (final f in records(out)) {
      if (at(f, 0) == 'L') all.add(Lesson(i, at(f, 1), intAt(f, 2) ?? 0, at(f, 3)));
      i++;
    }
    return all.reversed.toList();
  }
}

/// flarmony work <project>: a queued task (W).
class WorkItem {
  const WorkItem({required this.id, this.state = '', this.order = 0, this.title = '', this.brief = '', this.prio = '',
      this.model = '', this.when = '', this.depends = '', this.goal = ''});
  final String id;
  final String state; // running | next | queued | night | depends | writing
  final int order;
  final String title; // the prompt's "# Task <id> — <title>"
  final String brief; // its "Brief:" line: one sentence in Turkish for the owner
  final String prio;
  final String model;
  final String when;
  final String depends;
  final String goal;
  String get name => taskName(brief: brief, title: title, id: id);
}

/// What a finished task was about (F).
class TaskText {
  const TaskText({this.title = '', this.brief = '', this.goal = '', this.result = '', this.reason = ''});
  final String title;
  final String brief;
  final String goal;
  final String result;
  final String reason; // the reviewer's word on it (reviewer end --reasons), 2.5.2
}

class WorkInfo {
  WorkInfo();
  final List<WorkItem> queued = [];
  final Map<String, TaskText> done = {};

  static WorkInfo parse(String out) {
    final w = WorkInfo();
    for (final f in records(out)) {
      switch (at(f, 0)) {
        case 'W':
          w.queued.add(WorkItem(
            id: at(f, 2),
            state: at(f, 3),
            order: intAt(f, 4) ?? 0,
            title: at(f, 5),
            brief: at(f, 6),
            prio: at(f, 7),
            model: at(f, 8),
            when: at(f, 9),
            depends: at(f, 10),
            goal: at(f, 11),
          ));
        case 'F':
          w.done[at(f, 2)] = TaskText(title: at(f, 3), brief: at(f, 4), goal: at(f, 5), result: at(f, 6), reason: at(f, 7));
      }
    }
    return w;
  }
}

class ReviewerStats {
  const ReviewerStats({this.runs24 = 0, this.empty24 = 0, this.min24 = 0, this.runs7 = 0, this.empty7 = 0, this.min7 = 0});
  final int runs24;
  final int empty24;
  final int min24;
  final int runs7;
  final int empty7;
  final int min7;
}

class OutcomeStats {
  const OutcomeStats({this.done7 = 0, this.accepted = 0, this.rejected = 0});
  final int done7;
  final int accepted;
  final int rejected;
  int? get rate => accepted + rejected > 0 ? accepted * 100 ~/ (accepted + rejected) : null;
}

class AskFlow {
  AskFlow({this.new7 = 0, this.byOwner = 0, this.byDefault = 0, this.byChat = 0, this.open = 0, this.waitMin, this.oldestMin});
  int new7;
  int byOwner;
  int byDefault;
  int byChat;
  int open;
  int? waitMin;
  int? oldestMin;
}

/// flarmony stats --records: reviewer runs, the reviewers' word on tasks, the flow of questions.
class StatsInfo {
  final Map<String, ReviewerStats> reviewers = {};
  final Map<String, OutcomeStats> outcomes = {};
  final Map<String, AskFlow> asks = {};
  double? other5h;
  double? other7d;

  static StatsInfo parse(String out) {
    final s = StatsInfo();
    for (final f in records(out)) {
      switch (at(f, 0)) {
        case 'R':
          s.reviewers[at(f, 1)] = ReviewerStats(
              runs24: intAt(f, 2) ?? 0, empty24: intAt(f, 3) ?? 0, min24: intAt(f, 4) ?? 0,
              runs7: intAt(f, 5) ?? 0, empty7: intAt(f, 6) ?? 0, min7: intAt(f, 7) ?? 0);
        case 'O':
          s.outcomes[at(f, 1)] = OutcomeStats(done7: intAt(f, 2) ?? 0, accepted: intAt(f, 3) ?? 0, rejected: intAt(f, 4) ?? 0);
        case 'F':
          s.asks[at(f, 1)] = AskFlow(
              new7: intAt(f, 2) ?? 0, byOwner: intAt(f, 3) ?? 0, byDefault: intAt(f, 4) ?? 0, byChat: intAt(f, 5) ?? 0,
              open: intAt(f, 7) ?? 0, waitMin: intAt(f, 6), oldestMin: intAt(f, 8));
        case 'X':
          s.other5h = numOf(at(f, 1));
          s.other7d = numOf(at(f, 2));
      }
    }
    return s;
  }

  /// All projects together, for the questions page.
  AskFlow get allAsks {
    final t = AskFlow();
    var wsum = 0, wn = 0;
    for (final a in asks.values) {
      t.new7 += a.new7;
      t.byOwner += a.byOwner;
      t.byDefault += a.byDefault;
      t.byChat += a.byChat;
      t.open += a.open;
      final w = a.waitMin;
      if (w != null) {
        wsum += w * (a.byOwner + a.byChat);
        wn += a.byOwner + a.byChat;
      }
      final o = a.oldestMin;
      if (o != null) t.oldestMin = (t.oldestMin ?? 0) > o ? t.oldestMin : o;
    }
    if (wn > 0) t.waitMin = wsum ~/ wn;
    return t;
  }
}

/// One project's week in numbers (flarmony score --records, S| records). 2.6.0.
class ScoreRow {
  ScoreRow();
  int done = 0, tasks = 0;
  int? success; // % of the last 30 days' tasks that ended done
  int accepted = 0, rejected = 0;
  int? acceptRate;
  int cameBack = 0, shipped = 0;
  double? queueHours;
  int asks = 0, held = 0, byDefault = 0, runs = 0, emptyRuns = 0;
  int good = 0, okay = 0, bad = 0;
  int aiGood = 0, aiOkay = 0, aiWaiting = 0; // 3.0.29: of those, the AI auditor's; its bad waiting for the owner
  int back7 = 0, seen7 = 0; // 3.0.34: came back within 7 days, of the done tasks that ended 7 to 30 days ago
}

class ScoreInfo {
  final Map<String, ScoreRow> rows = {};

  ScoreRow get total {
    final t = ScoreRow();
    for (final r in rows.values) {
      t.done += r.done;
      t.tasks += r.tasks;
      t.accepted += r.accepted;
      t.rejected += r.rejected;
      t.cameBack += r.cameBack;
      t.shipped += r.shipped;
      t.asks += r.asks;
      t.held += r.held;
      t.byDefault += r.byDefault;
      t.runs += r.runs;
      t.emptyRuns += r.emptyRuns;
      t.good += r.good;
      t.okay += r.okay;
      t.bad += r.bad;
      t.aiGood += r.aiGood;
      t.aiOkay += r.aiOkay;
      t.aiWaiting += r.aiWaiting;
      t.back7 += r.back7;
      t.seen7 += r.seen7;
    }
    t.acceptRate = t.accepted + t.rejected > 0 ? t.accepted * 100 ~/ (t.accepted + t.rejected) : null;
    return t;
  }

  static ScoreInfo parse(String out) {
    final s = ScoreInfo();
    for (final f in records(out)) {
      if (at(f, 0) != 'S') continue;
      s.rows[at(f, 1)] = ScoreRow()
        ..done = intAt(f, 2) ?? 0
        ..tasks = intAt(f, 3) ?? 0
        ..success = intAt(f, 4)
        ..accepted = intAt(f, 5) ?? 0
        ..rejected = intAt(f, 6) ?? 0
        ..acceptRate = intAt(f, 7)
        ..cameBack = intAt(f, 8) ?? 0
        ..shipped = intAt(f, 9) ?? 0
        ..queueHours = double.tryParse(at(f, 10))
        ..asks = intAt(f, 11) ?? 0
        ..held = intAt(f, 12) ?? 0
        ..byDefault = intAt(f, 13) ?? 0
        ..runs = intAt(f, 14) ?? 0
        ..emptyRuns = intAt(f, 15) ?? 0
        ..good = intAt(f, 16) ?? 0
        ..okay = intAt(f, 17) ?? 0
        ..bad = intAt(f, 18) ?? 0
        ..aiGood = intAt(f, 19) ?? 0
        ..aiOkay = intAt(f, 20) ?? 0
        ..aiWaiting = intAt(f, 21) ?? 0
        ..back7 = intAt(f, 22) ?? 0
        ..seen7 = intAt(f, 23) ?? 0;
    }
    return s;
  }
}

class DayUsage {
  const DayUsage(this.day, this.input, this.cacheWrite, this.cacheRead, this.output);
  final String day;
  final int input;
  final int cacheWrite;
  final int cacheRead;
  final int output;
  int get total => input + cacheWrite + cacheRead + output;
}

class UsageInfo {
  final Map<String, DayUsage> days = {};
  int? context;
  int? contextAt;

  int totalOn(String day) => days[day]?.total ?? 0;
  DayUsage? get today => days[localDay()];
  int get weekTotal => lastDays(7).fold(0, (a, d) => a + totalOn(d));

  static Map<String, UsageInfo> parse(String out) {
    final all = <String, UsageInfo>{};
    for (final f in records(out)) {
      final p = at(f, 1);
      if (at(f, 0) == 'U') {
        (all[p] ??= UsageInfo()).days[at(f, 2)] =
            DayUsage(at(f, 2), intAt(f, 3) ?? 0, intAt(f, 4) ?? 0, intAt(f, 5) ?? 0, intAt(f, 6) ?? 0);
      } else if (at(f, 0) == 'C') {
        final u = all[p] ??= UsageInfo();
        u.context = intAt(f, 2);
        u.contextAt = intAt(f, 3);
      }
    }
    return all;
  }
}

/// Claude's plan limits (`flarmony quota --records`): the 5-hour and weekly windows as claude.ai shows them, and each
/// project's estimated part. Anthropic does not split the limits per project; Flarmony estimates it.
class QuotaWindow {
  const QuotaWindow(this.key, this.used, this.reset);
  final String key;
  final double used;
  final int? reset; // null: no open window
  bool get isOpen => (reset ?? 0) > nowEpoch();
}

class QuotaShare {
  const QuotaShare(this.project, this.usd, this.pct);
  final String project; // "_mac": Claude Code sessions in folders that are no registered project
  final double usd; // its use in the window at API list prices
  final double? pct; // estimated % of the limit; null until a closed 5-hour window has calibrated it
}

class QuotaInfo {
  int? okAt;
  int? triedAt;
  String error = 'never';
  String plan = '';
  final Map<String, QuotaWindow> windows = {};
  final Map<String, List<QuotaShare>> shares = {};
  final Map<String, double> other = {};
  double? windowUSD; // a 5-hour window ≈ this much Claude Code use at API prices
  double? weekUSD;
  int calibrated = 0;

  /// The tool the pilot watches here (T|, 3.0.144): claude, codex, or none (Antigravity alone). Before it: Claude's.
  String tool = 'claude';

  /// What Codex does here: main (a project works on it), side (it audits or gives a second opinion), no.
  String codexHere = 'no';

  /// Codex's own limits (CQ|, CW|): no plan, no projects' parts.
  QuotaInfo get codex => _codex ??= QuotaInfo();
  QuotaInfo? _codex;

  /// The limits of the tool that does the work here.
  QuotaInfo get main => tool == 'codex' ? codex : this;
  final Map<String, double> estimates = {}; // E lines (2.6.0): this machine's own estimate while the reading is stale

  /// The window's % while it is open, else 0 (it has reset).
  double openUsed(String key) {
    final w = windows[key];
    return w != null && w.isOpen ? w.used : 0;
  }

  bool get off => error == 'off';

  /// No reading for 30 minutes: the usage service failed or changed.
  bool get stale => okAt == null || nowEpoch() - okAt! > 1800;

  /// The estimate shown in place of a stale reading, if there is one.
  double? estimate(String key) => stale ? estimates[key] : null;
  bool get failed => error.isNotEmpty && error != '-';

  /// The last read failed only because the token that reads the limits is old: Claude Code renews it when it next runs
  /// (3.0.128).
  bool get tokenRests => error == 'login-expired';
  bool get hasNumbers => okAt != null && windows.isNotEmpty;
  QuotaShare? share(String project, String key) {
    for (final s in shares[key] ?? const <QuotaShare>[]) {
      if (s.project == project) return s;
    }
    return null;
  }

  static QuotaInfo parse(String out) {
    final q = QuotaInfo();
    for (final f in records(out)) {
      switch (at(f, 0)) {
        case 'T':
          q.tool = at(f, 1);
          q.codexHere = at(f, 2);
        case 'Q' || 'CQ':
          final to = at(f, 0) == 'Q' ? q : q.codex;
          final ok = intAt(f, 1), tried = intAt(f, 2);
          if (ok != null && ok > 0) to.okAt = ok;
          if (tried != null && tried > 0) to.triedAt = tried;
          to.error = at(f, 3);
          to.plan = at(f, 4) == '-' ? '' : at(f, 4);
        case 'W' || 'CW':
          final to = at(f, 0) == 'W' ? q : q.codex;
          final reset = intAt(f, 3) ?? 0;
          to.windows[at(f, 1)] = QuotaWindow(at(f, 1), numOf(at(f, 2)) ?? 0, reset > 0 ? reset : null);
        case 'K':
          q.windowUSD = numOf(at(f, 1));
          q.weekUSD = numOf(at(f, 2));
          q.calibrated = intAt(f, 3) ?? 0;
        case 'P':
          (q.shares[at(f, 1)] ??= []).add(QuotaShare(at(f, 2), numOf(at(f, 3)) ?? 0, numOf(at(f, 4))));
        case 'O':
          final v = numOf(at(f, 2));
          if (v != null) q.other[at(f, 1)] = v;
        case 'E':
          final v = numOf(at(f, 2));
          if (v != null) q.estimates[at(f, 1)] = v;
      }
    }
    for (final l in q.shares.values) {
      l.sort((a, b) => b.usd.compareTo(a.usd));
    }
    return q;
  }
}

/// `flarmony appraise status [--project <p>]`: "DONE <id> score=N[ high=K/9] (<file>)", "RUNNING <id> …", "WAITING
/// <id> …", "FAILED <id> …".
class AppraiseStatus {
  const AppraiseStatus({this.state = '', this.id = '', this.score = '', this.high = '', this.file = ''});
  final String state;
  final String id;
  final String score;
  final String high;
  final String file;

  static AppraiseStatus parse(String line) {
    final first = line.split('\n').first;
    final parts = first.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty || !const ['DONE', 'RUNNING', 'WAITING', 'FAILED', 'UNKNOWN'].contains(parts.first)) {
      return const AppraiseStatus();
    }
    String field(String k) {
      for (final p in parts) {
        if (p.startsWith('$k=')) return p.substring(k.length + 1);
      }
      return '';
    }

    var file = '';
    final o = first.indexOf('('), c = first.lastIndexOf(')');
    if (parts.first == 'DONE' && o >= 0 && c > o) file = first.substring(o + 1, c);
    return AppraiseStatus(state: parts.first, id: parts.length > 1 ? parts[1] : '', score: field('score'), high: field('high'), file: file);
  }
}
