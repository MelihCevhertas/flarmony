// The timeline's data (macapp/Sources/TimelineData.swift): `flarmony timeline --hours N` and what the legend hides.
import 'clock.dart';
import 'records.dart';

class TLItem {
  TLItem({
    required this.id,
    required this.kind,
    required this.project,
    required this.label,
    required this.start,
    required this.end,
    required this.open,
    required this.status,
  });
  final int id;
  final String kind; // T task, L heavy lock held, W waited for it, V reviewer run, M marker
  final String project;
  final String label; // task, task · step, or the marker's detail
  final int start; // epoch seconds
  final int end;
  final bool open; // still going
  final String status; // a task's status; a marker's kind (held, limit, incomplete)
}

class TLLimit {
  const TLLimit(this.id, this.time, this.five, this.week);
  final int id;
  final int time;
  final double? five; // null: not in that reading
  final double? week;
}

class TimelineData {
  TimelineData({int? from, int? to, List<TLItem>? items, List<TLLimit>? limits, this.loaded = false})
      : from = from ?? nowEpoch() - 12 * 3600,
        to = to ?? nowEpoch(),
        items = items ?? [],
        limits = limits ?? [];
  int from;
  int to;
  List<TLItem> items;
  List<TLLimit> limits;
  bool loaded;

  TimelineData copyWith({List<TLItem>? items}) =>
      TimelineData(from: from, to: to, items: items ?? this.items, limits: limits, loaded: loaded);

  List<TLItem> of(String kind) => items.where((i) => i.kind == kind).toList();

  int get tasksDone => of('T').where((i) => i.status == 'done').length;
  int get tasksOther => of('T').where((i) => !i.open && i.status != 'done' && i.status != 'requeued').length; // 3.0.59
  int get heavySeconds => of('L').fold(0, (a, i) => a + (i.end - i.start));
  int get waitSeconds => of('W').fold(0, (a, i) => a + (i.end - i.start));
  int get reviewerRuns => of('V').length;

  /// `loaded` only with its first line ("tl|from|to"): an error is not an empty timeline (3.0.143). Every project's
  /// records stay; the filter takes the ones that have a lane.
  static TimelineData parse(String out) {
    final d = TimelineData();
    var n = 0;
    int? date(String s) => int.tryParse(s);
    int later(int a, int b) => a > b ? a : b;
    int end(int? e, int s) => later(e ?? d.to, later(s, d.from)); // never before its start (the clock was set back)
    for (final f in records(out)) {
      n += 1;
      final kind = at(f, 0);
      if (kind == 'tl') {
        final a = date(at(f, 1)), b = date(at(f, 2));
        if (a != null) d.from = a;
        if (b != null) d.to = b;
        d.loaded = a != null && b != null;
        continue;
      }
      if (kind == 'U') {
        final t = date(at(f, 1));
        final u5 = numOf(at(f, 2)), u7 = numOf(at(f, 3));
        if (t != null && (u5 != null || u7 != null)) d.limits.add(TLLimit(n, t, u5, u7));
        continue;
      }
      final project = at(f, 1);
      switch (kind) {
        case 'T':
          final s = date(at(f, 3));
          if (s == null) continue;
          final e = date(at(f, 4));
          d.items.add(TLItem(
              id: n, kind: 'T', project: project, label: at(f, 2), start: later(s, d.from), end: end(e, s), open: e == null, status: at(f, 5)));
        case 'L' || 'W':
          final s = date(at(f, 4));
          if (s == null) continue;
          final e = date(at(f, 5));
          d.items.add(TLItem(
              id: n,
              kind: kind,
              project: project,
              label: '${at(f, 2)} · ${at(f, 3)}',
              start: later(s, d.from),
              end: end(e, s),
              open: e == null,
              status: ''));
        case 'V':
          final s = date(at(f, 2));
          if (s == null) continue;
          final e = date(at(f, 3));
          d.items.add(TLItem(
              id: n, kind: 'V', project: project, label: 'reviewer', start: later(s, d.from), end: end(e, s), open: e == null, status: ''));
        case 'M':
          final t = date(at(f, 2));
          if (t == null) continue;
          d.items.add(TLItem(id: n, kind: 'M', project: project, label: at(f, 4), start: t, end: t, open: false, status: at(f, 3)));
      }
    }
    return d;
  }
}

/// What the timeline shows (3.0.94; the owner, 6 Dec 04:15: a click on a legend entry hides it or shows it again).
/// Kept on this machine (prefs "timelineHidden"). Keys: "p:<project>" a project's lane, "k:<kind>" a kind of mark
/// (`kinds`), "u:five" / "u:week" a line of the limits chart. One project and one limit line always stay shown.
class TimelineFilter {
  TimelineFilter([Set<String>? hidden]) : hidden = hidden ?? <String>{};
  final Set<String> hidden;

  static String project(String name) => 'p:$name';
  static const kinds = ['k:faded', 'k:heavy', 'k:wait', 'k:review', 'k:stop', 'k:limit'];
  static const five = 'u:five', week = 'u:week';
  static const limitLines = [five, week];

  /// The legend's kind of an item, as its colour shows it (Model.loadTimeline); null: a task bar, its project's colour.
  static String? kind(TLItem i) => switch (i.kind) {
        'T' => i.open || i.status == 'done' ? null : 'k:faded',
        'L' => 'k:heavy',
        'W' => 'k:wait',
        'V' => 'k:review',
        'M' => i.status == 'limit' ? 'k:limit' : 'k:stop',
        _ => null,
      };

  bool isHidden(String key) => hidden.contains(key);

  /// The same without its projects when they are all hidden (the one that was shown is gone, 3.0.143): the chart, its
  /// numbers and the legend then say the same.
  TimelineFilter within(List<String> all) => all.isEmpty || all.any((p) => !hidden.contains(project(p)))
      ? this
      : TimelineFilter(hidden.where((k) => !k.startsWith('p:')).toSet());

  /// The lanes left; all of them when none would be (a project hidden here may have been removed since).
  List<String> lanes(List<String> all) {
    final l = all.where((p) => !hidden.contains(project(p))).toList();
    return l.isEmpty ? all : l;
  }

  /// What the chart draws: the items of the lanes left, without the hidden kinds.
  TimelineData chart(TimelineData d, List<String> all) {
    final l = lanes(all);
    return d.copyWith(
        items: d.items.where((i) {
      final k = kind(i);
      return l.contains(i.project) && !(k != null && hidden.contains(k));
    }).toList());
  }

  /// What the numbers above it count: the lanes left, every kind (hiding a kind of mark only clears the chart).
  TimelineData counted(TimelineData d, List<String> all) {
    final l = lanes(all);
    return d.copyWith(items: d.items.where((i) => l.contains(i.project)).toList());
  }

  /// A click: hidden ↔ shown. With `keepOneOf` (the projects, the limit lines) the group's last shown entry stays:
  /// null, nothing changed.
  TimelineFilter? toggle(String key, {List<String> keepOneOf = const []}) {
    final h = {...hidden};
    if (h.contains(key)) {
      h.remove(key);
      return TimelineFilter(h);
    }
    final shown = keepOneOf.where((k) => !h.contains(k)).toList();
    if (keepOneOf.contains(key) && shown.length == 1 && shown.first == key) return null;
    h.add(key);
    return TimelineFilter(h);
  }

  /// ⌥-click (Alt on the others): only this entry of its group stays; on the only one shown, the whole group comes back.
  TimelineFilter solo(String key, List<String> group) {
    final h = {...hidden};
    final others = group.where((k) => k != key).toList();
    if (!h.contains(key) && others.every(h.contains)) {
      h.removeAll(group);
    } else {
      h.remove(key);
      h.addAll(others);
    }
    return TimelineFilter(h);
  }

  /// How many of the timeline's own entries are hidden (projects that still exist, kinds); the limit lines apart.
  int hiddenCount(List<String> projects) =>
      projects.where((p) => hidden.contains(project(p))).length + hidden.where((k) => k.startsWith('k:')).length;

  /// "Hepsini göster": every project and kind again (the limit lines keep their own choice).
  TimelineFilter showAll() => TimelineFilter(hidden.where((k) => k.startsWith('u:')).toSet());

  @override
  bool operator ==(Object other) =>
      other is TimelineFilter && other.hidden.length == hidden.length && other.hidden.containsAll(hidden);

  @override
  int get hashCode => Object.hashAllUnordered(hidden);
}
