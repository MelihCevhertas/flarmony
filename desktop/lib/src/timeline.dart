// The timeline (macapp/Sources/TimelineView.swift): who ran when, who held the heavy steps, who waited, and how the
// Claude limits went. Swift Charts draws it on the Mac; here a CustomPainter draws the same marks (no chart package:
// 3.0.103's package version broke a build). The legend hides what it names (3.0.94; the owner, 6 Dec 04:15): a click
// hides or shows, ⌥-click (Alt off macOS) leaves only that one; one project and one limit line always stay (a beep).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'items.dart';
import 'look.dart';
import 'model.dart';
import 'presence.dart';
import 'timeline_data.dart';
import 'words.dart';

class TimelinePage extends StatefulWidget {
  const TimelinePage({super.key, required this.model});

  final Model model;

  @override
  State<TimelinePage> createState() => _TimelinePageState();
}

class _TimelinePageState extends State<TimelinePage> {
  Timer? _ticker;

  Model get model => widget.model;

  @override
  void initState() {
    super.initState();
    model.loadTimeline();
    // every minute while it is seen; a closed window reads nothing (3.0.108)
    _ticker = Timer.periodic(const Duration(seconds: 60), (_) {
      if (model.presence == Presence.window) model.loadTimeline();
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = model.timeline;
    final lanes = model.projects.map((p) => p.name).toList();
    final f = model.timelineFilter; // 3.0.94: what the legend hides
    final head = TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(context));
    return SingleChildScrollView(
      key: const Key('timeline'),
      padding: const EdgeInsets.all(22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PageHeader(
          L('Zaman çizgisi', 'Timeline'),
          subtitle: L('Kim ne zaman çalıştı, ağır adımları kim tuttu, kim bekledi.', 'Who ran when, who held the heavy steps, who waited.'),
          trailing: Seg<int>(
            keyPrefix: 'tl-hours',
            width: 370,
            value: model.timelineHours,
            // 1 hafta: the owner, 18 Dec 19:49 (3.0.121; `flarmony timeline` takes up to 168 hours)
            items: [(6, L('6 saat', '6 hours')), (12, L('12 saat', '12 hours')), (24, L('24 saat', '24 hours')), (72, L('3 gün', '3 days')), (168, L('1 hafta', '1 week'))],
            onPick: model.setTimelineHours,
          ),
        ),
        const SizedBox(height: 18),
        TimelineStats(data: f.counted(d, lanes)),
        const SizedBox(height: 18),
        FlCard(
          key: const Key('timeline-lanes'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text(L('Projeler', 'Projects'), style: head),
              const SizedBox(width: 6),
              InfoButton(title: L('Zaman çizgisi nasıl okunur', 'How to read the timeline'), text: timelineInfo),
            ]),
            const SizedBox(height: 12),
            if (lanes.isEmpty)
              Text(L('Kayıtlı proje yok.', 'No project registered.'), style: TextStyle(fontSize: Fonts.body, color: Look.secondary(context)))
            else if (!d.loaded && model.timelineFailed)
              Text(L('Zaman çizgisi okunamadı; bir dakika içinde yeniden denenir.', 'The timeline could not be read; it is tried again within a minute.'),
                  key: const Key('timeline-failed'), style: TextStyle(fontSize: Fonts.body, color: Look.secondary(context)))
            else if (!d.loaded)
              const Align(alignment: Alignment.centerLeft, child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
            else ...[
              if (model.timelineFailed)
                Padding(
                  key: const Key('timeline-failed'),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(L('Son okuma başarısız oldu; bundan önce okunan gösteriliyor.', 'The last read failed; what was read before it is shown.'),
                      style: TextStyle(fontSize: Fonts.callout, color: Look.orange(context))),
                ),
              LanesChart(model: model, data: f.chart(d, lanes), lanes: f.lanes(lanes)),
              const SizedBox(height: 12),
              TimelineLegend(model: model),
            ],
          ]),
        ),
        if (d.limits.isNotEmpty) ...[
          const SizedBox(height: 18),
          FlCard(
            key: const Key('timeline-limits'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(L('Claude limitleri', 'Claude limits'), style: head),
              const SizedBox(height: 12),
              LimitsChart(data: d, five: !f.isHidden(TimelineFilter.five), week: !f.isHidden(TimelineFilter.week)),
              const SizedBox(height: 12),
              Wrap(spacing: 16, runSpacing: 6, children: [
                LegendToggle(
                    model: model, entry: TimelineFilter.five, group: TimelineFilter.limitLines, keepOne: true, color: Look.amber, text: L('5 saatlik', '5-hour')),
                LegendToggle(
                    model: model,
                    entry: TimelineFilter.week,
                    group: TimelineFilter.limitLines,
                    keepOne: true,
                    color: Look.blue(context),
                    text: L('Haftalık', 'Weekly')),
              ]),
            ]),
          ),
        ],
      ]),
    );
  }
}

/// The five numbers over the chart (the lanes left, every kind of mark).
class TimelineStats extends StatelessWidget {
  const TimelineStats({super.key, required this.data});

  final TimelineData data;

  @override
  Widget build(BuildContext context) => Row(key: const Key('timeline-stats'), children: [
        StatTile(value: '${data.tasksDone}', title: L('Biten görev', 'Tasks done'), icon: 'checkmark.circle'),
        const SizedBox(width: 12),
        StatTile(value: '${data.tasksOther}', title: L('Yarım kalan', 'Left unfinished'), icon: 'exclamationmark.circle'),
        const SizedBox(width: 12),
        StatTile(value: fmtDur(data.heavySeconds), title: L('Ağır adım süresi', 'Heavy step time'), icon: 'lock'),
        const SizedBox(width: 12),
        StatTile(value: fmtDur(data.waitSeconds), title: L('Ağır adım beklemesi', 'Heavy step waiting'), icon: 'hourglass'),
        const SizedBox(width: 12),
        StatTile(value: '${data.reviewerRuns}', title: L('Reviewer turu', 'Reviewer runs'), icon: 'sparkles'),
      ]);
}

// ---- the time axis (Swift Charts' AxisMarks(values: .automatic(desiredCount: 8)) with hour:minute labels)

/// The marks of the time axis: the smallest round step on the clock (this machine's) that gives at most eight.
List<int> timeTicks(int from, int to) {
  const steps = [5, 10, 15, 30, 60, 120, 180, 360, 720, 1440]; // minutes
  final span = to - from;
  if (span <= 0) return const [];
  var step = steps.last;
  for (final s in steps) {
    if (span / (s * 60) <= 8) {
      step = s;
      break;
    }
  }
  final start = DateTime.fromMillisecondsSinceEpoch(from * 1000);
  final m = start.hour * 60 + start.minute;
  var t = DateTime(start.year, start.month, start.day, 0, m - m % step);
  final out = <int>[];
  while (true) {
    final e = t.millisecondsSinceEpoch ~/ 1000;
    if (e > to) break;
    if (e >= from) out.add(e);
    // by the clock, not by hours passed (3.0.143: after the day a clock change makes 23 hours, midnight was "01:00")
    final next = DateTime(t.year, t.month, t.day, t.hour, t.minute + step);
    t = next.isAfter(t) ? next : t.add(Duration(minutes: step));
  }
  return out;
}

/// A mark's label: "14:00" on this machine's clock; with `days` (a range over a day) midnight is the day: "18.12".
String tickText(int t, {bool days = false}) {
  final d = DateTime.fromMillisecondsSinceEpoch(t * 1000);
  String two(int n) => n.toString().padLeft(2, '0');
  if (days && d.hour == 0 && d.minute == 0) return '${two(d.day)}.${two(d.month)}';
  return '${two(d.hour)}:${two(d.minute)}';
}

/// What the painters need from the screen: its colours and the labels' type.
class ChartLook {
  ChartLook(BuildContext c)
      : label = DefaultTextStyle.of(c).style.copyWith(fontSize: Fonts.caption, color: Look.secondary(c), decoration: TextDecoration.none),
        grid = Look.primaryAt(c, 0.1),
        now = Look.secondary(c),
        wait = tint(Look.grayRgb, 0.6),
        review = Look.primaryAt(c, 0.7),
        stop = Look.orange(c),
        limit = Look.red(c),
        week = Look.blue(c),
        limitRule = tint(Look.redRgb(c), 0.5);
  final TextStyle label;
  final Color grid, now, wait, review, stop, limit, week, limitRule;
}

TextPainter _text(String s, TextStyle style, {double max = double.infinity}) =>
    TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr, maxLines: 1, ellipsis: '…')..layout(maxWidth: max);

void _dashed(Canvas canvas, Offset a, Offset b, Paint p) {
  final len = (b - a).distance;
  if (len <= 0) return;
  final dir = (b - a) / len;
  for (var d = 0.0; d < len; d += 7) {
    canvas.drawLine(a + dir * d, a + dir * math.min(d + 4, len), p);
  }
}

/// The vertical grid lines, the ticks and the hour labels under a plot.
void _timeAxis(Canvas canvas, Rect plot, double right, int from, int to, ChartLook look) {
  final grid = Paint()
    ..color = look.grid
    ..strokeWidth = 1;
  final span = (to - from).toDouble();
  for (final t in timeTicks(from, to)) {
    final x = plot.left + (t - from) / span * plot.width;
    canvas.drawLine(Offset(x, plot.top), Offset(x, plot.bottom), grid);
    canvas.drawLine(Offset(x, plot.bottom), Offset(x, plot.bottom + 4), grid);
    final tp = _text(tickText(t, days: to - from > 86400), look.label);
    final left = (x - tp.width / 2).clamp(plot.left, math.max(plot.left, right - tp.width)).toDouble();
    tp.paint(canvas, Offset(left, plot.bottom + 6));
  }
}

/// The projects' lanes (TimelineView.swift `LanesChart`): tasks as bars (0.62 of the lane, rounded), the heavy lock and
/// the wait for it as thin bars (0.2), reviewer runs as diamonds, markers as triangles, "now" as a dashed line.
class LanesChart extends StatelessWidget {
  const LanesChart({super.key, required this.model, required this.data, required this.lanes});

  final Model model;
  final TimelineData data;
  final List<String> lanes;

  @override
  Widget build(BuildContext context) => SizedBox(
        key: const Key('timeline-chart'),
        width: double.infinity,
        height: lanes.length * 46 + 36,
        child: CustomPaint(painter: LanesPainter(data, lanes, {for (final l in lanes) l: model.quotaColor(l)}, ChartLook(context))),
      );
}

class LanesPainter extends CustomPainter {
  LanesPainter(this.data, this.lanes, this.colors, this.look);

  final TimelineData data;
  final List<String> lanes;
  final Map<String, Color> colors;
  final ChartLook look;

  @override
  void paint(Canvas canvas, Size size) {
    if (lanes.isEmpty) return;
    final nameMax = size.width / 4; // a very long name is cut, the chart keeps its room
    var labelW = 0.0;
    for (final l in lanes) {
      labelW = math.max(labelW, _text(shownName(l), look.label, max: nameMax).width);
    }
    labelW += 8;
    final plot = Rect.fromLTRB(labelW, 0, size.width, size.height - 22);
    final band = plot.height / lanes.length;
    final span = math.max(1, data.to - data.from).toDouble();
    double x(int t) => plot.left + ((t - data.from) / span).clamp(0.0, 1.0) * plot.width;
    double cy(String p) => plot.top + band * (lanes.indexOf(p) + 0.5);
    _timeAxis(canvas, plot, size.width, data.from, data.to, look);
    for (var i = 0; i < lanes.length; i++) {
      final tp = _text(shownName(lanes[i]), look.label, max: nameMax);
      tp.paint(canvas, Offset(labelW - 6 - tp.width, plot.top + band * (i + 0.5) - tp.height / 2));
    }
    Rect bar(TLItem i, double ratio) {
      final a = x(i.start);
      final h = band * ratio / 2;
      return Rect.fromLTRB(a, cy(i.project) - h, math.max(x(i.end), a + 1), cy(i.project) + h);
    }

    for (final t in data.of('T')) {
      if (!lanes.contains(t.project)) continue;
      final r = bar(t, 0.62);
      final radius = math.min(5.0, math.min(r.width, r.height) / 2);
      final faded = !(t.open || t.status == 'done');
      if (faded) canvas.saveLayer(r.inflate(1), Paint()..color = const Color(0x66000000)); // the project's colour at 0.4
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)), Paint()..color = colors[t.project] ?? Look.gray);
      if (faded) canvas.restore();
    }
    for (final (kind, color) in [('W', look.wait), ('L', Look.amber)]) {
      for (final w in data.of(kind)) {
        if (lanes.contains(w.project)) canvas.drawRect(bar(w, 0.2), Paint()..color = color);
      }
    }
    for (final v in data.of('V')) {
      if (lanes.contains(v.project)) paintSymbol(canvas, 'diamond', Offset(x(v.start), cy(v.project)), 4.7, look.review);
    }
    for (final m in data.of('M')) {
      if (lanes.contains(m.project)) paintSymbol(canvas, 'triangle', Offset(x(m.start), cy(m.project)), 5.5, m.status == 'limit' ? look.limit : look.stop);
    }
    _dashed(
        canvas,
        Offset(x(data.to), plot.top),
        Offset(x(data.to), plot.bottom),
        Paint()
          ..color = look.now
          ..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(covariant LanesPainter old) => true;
}

/// A diamond (a reviewer run) or a triangle (a marker), `r` from its centre to a corner.
void paintSymbol(Canvas canvas, String symbol, Offset c, double r, Color color) {
  final p = Path();
  if (symbol == 'diamond') {
    p
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r, c.dy)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - r, c.dy)
      ..close();
  } else {
    p
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r * 1.1, c.dy + r * 0.8)
      ..lineTo(c.dx - r * 1.1, c.dy + r * 0.8)
      ..close();
  }
  canvas.drawPath(p, Paint()..color = color);
}

/// How the Claude limits went (TimelineView.swift `LimitsChart`): two stepped lines, the 5-hour one amber, the weekly
/// one blue, 0–100 with its labels on the right, the 100% line dashed red. 150 points high.
class LimitsChart extends StatelessWidget {
  const LimitsChart({super.key, required this.data, this.five = true, this.week = true});

  final TimelineData data;
  final bool five;
  final bool week;

  @override
  Widget build(BuildContext context) => SizedBox(
        key: const Key('timeline-limits-chart'),
        width: double.infinity,
        height: 150,
        child: CustomPaint(painter: LimitsPainter(data, five, week, ChartLook(context))),
      );
}

class LimitsPainter extends CustomPainter {
  LimitsPainter(this.data, this.five, this.week, this.look);

  final TimelineData data;
  final bool five;
  final bool week;
  final ChartLook look;

  @override
  void paint(Canvas canvas, Size size) {
    final labelW = _text('100', look.label).width + 6;
    final plot = Rect.fromLTRB(0, 6, size.width - labelW, size.height - 22);
    final span = math.max(1, data.to - data.from).toDouble();
    double x(int t) => plot.left + ((t - data.from) / span).clamp(0.0, 1.0) * plot.width;
    double y(double v) => plot.bottom - v.clamp(0.0, 100.0) / 100 * plot.height;
    final grid = Paint()
      ..color = look.grid
      ..strokeWidth = 1;
    for (final v in const [0.0, 25.0, 50.0, 75.0, 100.0]) {
      canvas.drawLine(Offset(plot.left, y(v)), Offset(plot.right, y(v)), grid);
      final tp = _text(v.toStringAsFixed(0), look.label);
      tp.paint(canvas, Offset(plot.right + 6, y(v) - tp.height / 2));
    }
    _timeAxis(canvas, plot, plot.right, data.from, data.to, look);
    void line(double? Function(TLLimit u) value, Color color) {
      final l = [
        for (final u in data.limits)
          if (value(u) != null) (u.time, value(u)!),
      ];
      if (l.isEmpty) return;
      if (l.length == 1) {
        canvas.drawCircle(Offset(x(l.first.$1), y(l.first.$2)), 3, Paint()..color = color); // the first reading (3.0.143)
        return;
      }
      final p = Path()..moveTo(x(l.first.$1), y(l.first.$2));
      for (var i = 1; i < l.length; i++) {
        p
          ..lineTo(x(l[i].$1), y(l[i - 1].$2)) // stepEnd: the value holds until the next reading
          ..lineTo(x(l[i].$1), y(l[i].$2));
      }
      canvas.drawPath(
          p,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeJoin = StrokeJoin.round);
    }

    if (five) line((u) => u.five, Look.amber);
    if (week) line((u) => u.week, look.week);
    _dashed(
        canvas,
        Offset(plot.left, y(100)),
        Offset(plot.right, y(100)),
        Paint()
          ..color = look.limitRule
          ..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(covariant LimitsPainter old) => true;
}

// ---- the legends

/// A legend entry's swatch and words; hidden in its chart (3.0.94): faded and struck through.
class LegendSwatch extends StatelessWidget {
  const LegendSwatch({super.key, required this.color, required this.text, this.symbol, this.thin = false, this.off = false});

  final Color color;
  final String text;
  final String? symbol; // diamond | triangle
  final bool thin;
  final bool off;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: off ? 0.35 : 1,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (symbol != null)
            CustomPaint(size: const Size(10, 10), painter: _SymbolPainter(symbol!, color))
          else
            Container(
              width: 14,
              height: thin ? 4 : 10,
              decoration: BoxDecoration(color: color, borderRadius: const BorderRadius.all(Radius.circular(2))),
            ),
          const SizedBox(width: 5),
          Text(text,
              style: TextStyle(
                  fontSize: Fonts.caption, color: Look.secondary(context), decoration: off ? TextDecoration.lineThrough : TextDecoration.none)),
        ]),
      );
}

class _SymbolPainter extends CustomPainter {
  _SymbolPainter(this.symbol, this.color);

  final String symbol;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => paintSymbol(canvas, symbol, size.center(Offset.zero), size.width / 2, color);

  @override
  bool shouldRepaint(covariant _SymbolPainter old) => old.symbol != symbol || old.color != color;
}

/// Alt (⌥) held down.
bool altDown() => HardwareKeyboard.instance.logicalKeysPressed.any((k) => k == LogicalKeyboardKey.altLeft || k == LogicalKeyboardKey.altRight);

/// A legend entry that hides or shows what it names (3.0.94; the owner, 6 Dec 04:15). A click toggles it; ⌥-click leaves
/// only it in its group. With `keepOne` the group's last shown entry stays (a beep).
class LegendToggle extends StatelessWidget {
  const LegendToggle({
    super.key,
    required this.model,
    required this.entry,
    required this.group,
    this.keepOne = false,
    required this.color,
    required this.text,
    this.symbol,
    this.thin = false,
  });

  final Model model;
  final String entry; // the filter's key ("p:<project>", "k:<kind>", "u:five")
  final List<String> group;
  final bool keepOne;
  final Color color;
  final String text;
  final String? symbol;
  final bool thin;

  void tap() {
    final f = model.timelineFilter;
    if (altDown()) {
      model.setTimelineFilter(f.solo(entry, group));
      return;
    }
    final t = f.toggle(entry, keepOneOf: keepOne ? group : const []);
    if (t == null) {
      model.host.beep();
      return;
    }
    model.setTimelineFilter(t);
  }

  @override
  Widget build(BuildContext context) {
    final off = model.timelineFilter.isHidden(entry);
    return Tooltip(
      message: off ? L('Göstermek için tıkla', 'Click to show') : L('Gizlemek için tıkla; ⌥ ile tıklayınca yalnız bu kalır', 'Click to hide; ⌥-click to show only this'),
      child: Semantics(
        value: off ? L('gizli', 'hidden') : L('görünüyor', 'shown'),
        child: InkWell(
          key: Key('legend-$entry'),
          onTap: tap,
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: LegendSwatch(color: color, text: text, symbol: symbol, thin: thin, off: off)),
        ),
      ),
    );
  }
}

/// The lanes' legend: every project (by its colour), then the kinds of mark; "n gizli · Hepsini göster" when any is hidden.
class TimelineLegend extends StatelessWidget {
  const TimelineLegend({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) {
    final names = model.projects.map((p) => p.name).toList();
    final projects = names.map(TimelineFilter.project).toList();
    const k = TimelineFilter.kinds;
    final n = model.timelineFilter.hiddenCount(names);
    return Wrap(key: const Key('timeline-legend'), spacing: 14, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
      for (final p in model.projects)
        LegendToggle(model: model, entry: TimelineFilter.project(p.name), group: projects, keepOne: true, color: model.quotaColor(p.name), text: shownName(p.name)),
      LegendToggle(model: model, entry: k[0], group: k, color: tint(Look.grayRgb, 0.5), text: L('soluk: yarım kalan ya da sıraya dönen görev', 'faded: task left unfinished or back in the queue')),
      LegendToggle(model: model, entry: k[1], group: k, color: Look.amber, text: L('ağır adım', 'heavy step'), thin: true),
      LegendToggle(model: model, entry: k[2], group: k, color: tint(Look.grayRgb, 0.6), text: L('ağır adım beklemesi', 'heavy step waiting'), thin: true),
      LegendToggle(model: model, entry: k[3], group: k, color: Look.primaryAt(context, 0.7), text: L('reviewer turu', 'reviewer run'), symbol: 'diamond'),
      LegendToggle(model: model, entry: k[4], group: k, color: Look.orange(context), text: L('yarım kaldı ya da sıra durdu', 'left unfinished or queue stopped'), symbol: 'triangle'),
      LegendToggle(model: model, entry: k[5], group: k, color: Look.red(context), text: L('limit doldu', 'limit reached'), symbol: 'triangle'),
      if (n > 0)
        InkWell(
          key: const Key('legend-show-all'),
          onTap: () => model.setTimelineFilter(model.timelineFilter.showAll()),
          child: Text(L('$n gizli · Hepsini göster', '$n hidden · Show all'), style: TextStyle(fontSize: Fonts.caption, color: Look.blue(context))),
        ),
    ]);
  }
}
