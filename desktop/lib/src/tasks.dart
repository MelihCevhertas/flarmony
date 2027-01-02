// A project's work as the Mac app draws it (macapp/Sources/Tasks.swift and ProjectScreen.swift's workRows; PLAN-FLUTTER
// D1c): the queued tasks (each with its place, its id that shows its short name, why it waits, a menu and a drag to move
// it), the finished ones (how each ended, the reviewer's word, its share of the limit, its diff, "Geri al…"), 80 at a
// time, and the older ones on request; the diff sheet with the whole patch in pieces of 800 lines.
import 'package:flutter/material.dart';

import 'data.dart';
import 'icons.dart';
import 'look.dart';
import 'model.dart';
import 'records.dart';
import 'words.dart';

/// What the work tab keeps while the page is open (Swift's @State on ProjectDetail): which list, how many finished
/// tasks show, and the ones over 30 days old once asked for.
class WorkView {
  int tab = -1;
  int doneLimit = 80; // 3.0.43 (every task within two clicks): 80 at a time, then more
  List<TaskCost> older = []; // tasks that ended over 30 days ago, loaded on request (tasks --older)
  bool olderLoaded = false;
  Map<String, String> olderReasons = {};
}

String get workInfo => L(
    'Sıradaki: sırada bekleyen görevler, en üstteki önce çalışır. Biten: son 30 günde bitenler (8 günden eskilerin maliyeti yazılmaz).\n\nGörevin numarasına (ör. FU20) tıkla: ne olduğu tek cümleyle görünür; dışına tıklayınca kapanır. Ayrıntı için "Raporu aç". Özeti olmayan eski görevlerde İngilizce başlık görünür.\n\nGeri al: o görevin commit\'lerini git revert ile geri alan bir görev yazdırır; geçmiş silinmez.',
    'Next: the tasks waiting in the queue; the top one runs first. Done: the ones done in the last 30 days (no cost for those over 8 days old).\n\nClick a task\'s number (e.g. FU20): what it is shows in one sentence; click outside to close it. For details, "Open the report". Older tasks without a summary show their English title.\n\nRevert: has a task written that reverts that task\'s commits with git revert; history is not deleted.');

/// The work panel's rows: which list, then the list.
class WorkRows extends StatelessWidget {
  const WorkRows({super.key, required this.model, required this.project, required this.view, required this.changed, required this.onRevert});

  final Model model;
  final ProjectItem project;
  final WorkView view;
  final VoidCallback changed;
  final void Function(TaskCost t) onRevert;

  @override
  Widget build(BuildContext context) {
    final name = project.name;
    final w = model.work[name] ?? WorkInfo();
    final all = [...view.older, ...?model.tasks[name]].reversed.toList(); // newest first
    final done = all.take(view.doneLimit).toList();
    final tab = view.tab >= 0 ? view.tab : (w.queued.isEmpty ? 1 : 0);
    final rows = <Widget>[
      Seg<int>(
        keyPrefix: 'work',
        width: double.infinity,
        value: tab,
        items: [(0, L('Sıradaki (${w.queued.length})', 'Next (${w.queued.length})')), (1, L('Biten (${all.length})', 'Done (${all.length})'))],
        onPick: (v) {
          view.tab = v;
          changed();
        },
      ),
    ];
    if (tab == 0) {
      if (w.queued.isEmpty) {
        rows.add(Text(
            model.snap.mode(name) == 'off'
                ? L('Proje kapalı; sırada görev yok.', 'The project is off; no task queued.')
                : L('Sırada görev yok. Reviewer bir sonraki turunda backlog\'dan yazar.', 'No task queued. The reviewer writes one from the backlog in its next run.'),
            style: TextStyle(color: Look.secondary(context))));
      } else {
        // rows before the queue proper (the running task, next_prompt.md) are not in the queue's files: positions start after them
        final offset = w.queued.where((q) => q.state == 'running' || q.state == 'next').length;
        for (final item in w.queued) {
          rows.add(_queued(context, item, w.queued.length, offset));
        }
      }
    } else {
      final texts = <String, TaskText>{
        ...{for (final e in view.olderReasons.entries) e.key: TaskText(reason: e.value)},
        ...w.done,
      };
      rows.addAll(_doneRows(context, done, texts));
      if (all.length > view.doneLimit) {
        final more = (all.length - view.doneLimit).clamp(0, 80);
        rows.add(Align(
          alignment: Alignment.centerLeft,
          child: MacButton(L('Daha eski $more görevi göster', 'Show $more older tasks'), key: const Key('done-more'), style: MacStyle.borderless, onPressed: () {
            view.doneLimit += 80;
            changed();
          }),
        ));
      } else if (!view.olderLoaded) {
        rows.add(Align(
          alignment: Alignment.centerLeft,
          child: MacButton(L('30 günden eski görevleri de göster', 'Show tasks older than 30 days too'),
              key: const Key('done-older'), style: MacStyle.borderless, onPressed: () async {
            final (t, r) = await model.loadOlderTasks(name);
            view.older = t;
            view.olderReasons = r;
            view.olderLoaded = true;
            view.doneLimit = (view.doneLimit > all.length ? view.doneLimit : all.length) + 80;
            changed();
          }),
        ));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 12), rows[i]],
    ]);
  }

  /// A queued task: its menu moves it; it can also be dragged onto another queued task to take that place.
  Widget _queued(BuildContext context, WorkItem item, int count, int offset) {
    final movable = item.state != 'running' && item.state != 'next';
    final name = project.name;
    final row = QueuedTaskRow(item: item, canMove: movable, count: count, move: (pos) => model.moveTask(name, item.id, pos - offset));
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => movable && d.data != item.id,
      onAcceptWithDetails: (d) => model.moveTask(name, d.data, item.order - offset),
      builder: (context, candidates, rejected) => Draggable<String>(
        data: item.id,
        feedback: Material(
          color: Look.card(context),
          elevation: 4,
          borderRadius: const BorderRadius.all(Radius.circular(6)),
          child: Padding(padding: const EdgeInsets.all(6), child: Text(item.id, style: TextStyle(fontSize: Fonts.body, color: Look.text(context)))),
        ),
        child: Container(
          decoration: candidates.isEmpty ? null : const BoxDecoration(border: Border(top: BorderSide(color: Look.amber, width: 2))),
          child: row,
        ),
      ),
    );
  }

  List<Widget> _doneRows(BuildContext context, List<TaskCost> list, Map<String, TaskText> texts) {
    if (list.isEmpty) {
      return [Text(L('Son 30 günde biten görev yok.', 'No task done in the last 30 days.'), style: TextStyle(color: Look.secondary(context)))];
    }
    final costedList = list.where((t) => t.method != 'old');
    final total = costedList.fold(0.0, (a, t) => a + t.usd);
    final costed = costedList.length;
    final parts = [weekShareText(total, model.quota), apiText(total)].whereType<String>().join(' · ');
    return [
      for (final t in list) DoneTaskRow(model: model, project: project, task: t, text: texts[t.task], onRevert: () => onRevert(t)),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Flexible(
          child: Text(
              L('Son $costed görev: ', 'Last $costed tasks: ') + parts + L('. Para ödenmedi; limitinden düştü.', '. No money was paid; it came out of your limit.'),
              key: const Key('done-total'),
              style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
        ),
        const SizedBox(width: 4),
        InfoButton(title: L('API karşılığı', 'API equivalent'), text: apiValueInfo),
      ]),
    ];
  }
}

/// The task's short name (the reviewer's Turkish brief), in a popover that closes when you click outside it.
class TaskBriefView extends StatelessWidget {
  const TaskBriefView({super.key, required this.id, required this.name, this.openReport, this.reason = '', this.showDiff, this.finished = false});

  final String id;
  final String name;
  final VoidCallback? openReport;
  final String reason;
  final VoidCallback? showDiff;

  /// A finished task's card (3.0.38): it says when there is no reason or no commit
  final bool finished;

  @override
  Widget build(BuildContext context) {
    final caption = TextStyle(fontSize: Fonts.caption, color: Look.secondary(context));
    return Padding(
      key: Key('brief-$id'),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(id, style: TextStyle(fontSize: Fonts.caption, fontWeight: FontWeight.w600, fontFamily: 'monospace', color: Look.secondary(context))),
        const SizedBox(height: 8),
        SelectableText(name, style: TextStyle(fontSize: Fonts.body, color: Look.text(context))),
        // the reason and the commits, or a line saying there are none (3.0.38: a missing reason or diff was just not
        // shown, so the card did not tell "none" from "not loaded")
        if (finished || reason.isNotEmpty) ...[
          const SizedBox(height: 8),
          SelectableText(
              reason.isEmpty
                  ? L("Reviewer'ın gerekçesi yok (henüz bakmadı ya da yazmadı; Flarmony ona sorar).", 'No reason from the reviewer (not reviewed yet, or none written; Flarmony asks it).')
                  : 'Reviewer: $reason',
              style: TextStyle(fontSize: Fonts.callout, color: Look.secondary(context))),
        ],
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (openReport != null) MacButton(L('Raporu aç', 'Open the report'), key: Key('brief-report-$id'), onPressed: openReport),
          if (showDiff != null)
            MacButton(L('Farkı göster', 'Show the diff'), key: Key('brief-diff-$id'), onPressed: showDiff)
          else if (finished)
            Text(L('Commit yok: görev kod değiştirmedi (başında ve sonunda aynı commit).', 'No commits: the task changed no code (the same commit at its start and end).'),
                style: caption),
        ]),
      ]),
    );
  }
}

/// The task's id as a button: a click shows its short name.
class TaskIdButton extends StatelessWidget {
  const TaskIdButton({super.key, required this.id, required this.name, this.openReport, this.reason = '', this.showDiff, this.finished = false});

  final String id;
  final String name;
  final VoidCallback? openReport;
  final String reason;
  final VoidCallback? showDiff;
  final bool finished;

  @override
  Widget build(BuildContext context) => Popover(
        anchor: (c, open) => Tooltip(
          message: L('Ne olduğunu görmek için tıkla', 'Click to see what it is'),
          child: InkWell(
            key: Key('task-$id'),
            onTap: open,
            child: Text(id, style: const TextStyle(fontSize: Fonts.body, fontWeight: FontWeight.w600, color: Look.amber)),
          ),
        ),
        content: (c, close) => TaskBriefView(
          id: id,
          name: name,
          openReport: openReport,
          reason: reason,
          showDiff: showDiff == null
              ? null
              : () {
                  close();
                  showDiff!();
                },
          finished: finished,
        ),
      );
}

/// A task waiting in the queue (or running): its place, its id, why it waits.
class QueuedTaskRow extends StatelessWidget {
  const QueuedTaskRow({super.key, required this.item, this.canMove = false, this.move, this.count = 0});

  final WorkItem item;
  final bool canMove;
  final void Function(int position)? move; // to this place in the list (1 = top)
  final int count;

  List<(String, Color)> badges(BuildContext context) {
    final out = <(String, Color)>[];
    switch (item.state) {
      case 'running':
        out.add((L('çalışıyor', 'running'), Look.green(context)));
      case 'next':
        out.add((L('sıradaki', 'next'), Look.blue(context)));
      case 'night':
        out.add((L('gece başlar', 'starts at night'), Look.purple(context)));
      case 'depends':
        out.add((L('önce ${item.depends}', 'after ${item.depends}'), Look.orange(context)));
      case 'writing':
        out.add((L('yazılıyor', 'being written'), Look.secondary(context)));
      default:
        out.add((L('sırada', 'queued'), Look.secondary(context)));
    }
    if (item.prio.toUpperCase().startsWith('P1')) out.add(('acil', Look.red(context)));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final m = move;
    return Row(key: Key('queued-${item.id}'), children: [
      SizedBox(
        width: 18,
        child: Text('${item.order}',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: Fonts.caption, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()], color: Look.secondary(context))),
      ),
      const SizedBox(width: 10),
      TaskIdButton(id: item.id, name: item.name),
      const Spacer(),
      const SizedBox(width: 6),
      for (final (text, color) in badges(context)) ...[FlChip(text, color: color), const SizedBox(width: 10)],
      if (canMove && m != null)
        PopupMenuButton<int>(
          key: Key('move-${item.id}'),
          tooltip: L('Sırasını değiştir (satırı sürükleyip başka bir satırın üstüne de bırakabilirsin)', 'Change its place (you can also drag the row onto another row)'),
          padding: EdgeInsets.zero,
          onSelected: m,
          itemBuilder: (c) => [
            _item(1, L('En başa al', 'Move to the top')),
            _item(item.order - 1, L('Bir yukarı', 'One up')),
            _item(item.order + 1, L('Bir aşağı', 'One down')),
            _item(count, L('En sona al', 'Move to the bottom')),
          ],
          child: Icon(sf('arrow.up.arrow.down'), size: 14, color: Look.secondary(context)),
        ),
    ]);
  }
}

PopupMenuItem<int> _item(int value, String label) =>
    PopupMenuItem<int>(value: value, height: 28, child: Text(label, style: const TextStyle(fontSize: Fonts.body)));

/// A finished task: its id, how it ended, what the reviewer said, its share of the limit.
class DoneTaskRow extends StatelessWidget {
  const DoneTaskRow({super.key, required this.model, required this.project, required this.task, required this.text, required this.onRevert});

  final Model model;
  final ProjectItem project;
  final TaskCost task;
  final TaskText? text;
  final VoidCallback onRevert;

  String get name => taskName(brief: text?.brief ?? '', title: text?.title ?? '', id: task.task);

  @override
  Widget build(BuildContext context) {
    final t = task;
    final caption = TextStyle(fontSize: Fonts.caption, color: Look.secondary(context));
    final ok = t.status == 'done';
    return Row(key: Key('done-${t.task}'), children: [
      Icon(sf(ok ? 'checkmark.circle.fill' : 'exclamationmark.circle'), size: 15, color: ok ? Look.green(context) : Look.orange(context)),
      const SizedBox(width: 10),
      TaskIdButton(
        id: t.task,
        name: name,
        openReport: () => model.reveal('${project.path}/${project.reports}/task_${t.task}.md'),
        reason: text?.reason ?? '',
        showDiff: t.hasCommits || t.noRecord ? () => showDiffSheet(context, model, project.name, t.task, name) : null,
        finished: true,
      ),
      const SizedBox(width: 10),
      // the left part takes the free space, so the cost and "Geri al…" stand at the right edge, one under the other
      // (3.0.121, the owner 18 Dec 19:49: they sat mid-row, each row elsewhere; a Flexible beside a Spacer halves it)
      Expanded(
          child: Row(children: [
        Flexible(
          child: Text('${reportStatus(t.status)} · ${fmtDur(t.end - t.start)} · ${clockText(t.end)}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: caption),
        ),
        if (t.outcome == 'accepted') ...[
          const SizedBox(width: 10),
          Tooltip(
            message: L('Reviewer bu görevi kabul etti.', 'The reviewer accepted this task.'),
            child: _label(sf('checkmark.seal'), 'kabul', Look.green(context)),
          ),
        ] else if (t.outcome == 'rejected') ...[
          const SizedBox(width: 10),
          Tooltip(
            message: L('Reviewer bu görevi kabul etmedi: eksik kaldı, testi geçmedi ya da düzeltme istendi.',
                'The reviewer did not accept this task: it was incomplete, failed its tests or a fix was asked for.'),
            child: _label(sf('arrow.uturn.backward.circle'), L('geri döndü', 'came back'), Look.orange(context)),
          ),
        ],
      ])),
      const SizedBox(width: 6),
      // older than 8 days (3.0.33): listed for its commits and reason; its cost is no longer read
      if (t.method == 'old')
        Text(L('8 günden eski', 'over 8 days old'), style: caption)
      else
        Tooltip(
          message: apiText(t.usd) +
              L(": aynı iş API'yle yapılsaydı tutacak para. Ödemiyorsun; limitinden düşüyor. ",
                  ': what the same work would cost with the API. You do not pay it; it comes out of your limit. ') +
              (t.method == 'session'
                  ? L('Bu görevin kendi oturumundan ölçüldü (açılış ve alt ajanlar dahil).', "Measured from this task's own session (start-up and subagents included).")
                  : L('Tahmin: projenin o 10 dakikalık dilimlerdeki kullanımı; aynı anda başka bir oturum çalıştıysa karışmış olabilir.',
                      "Estimate: the project's use in those 10-minute slices; another session running at the same time may be mixed in.")),
          child: Text((t.method == 'session' ? '' : '≈ ') + (weekShareText(t.usd, model.quota) ?? apiText(t.usd)),
              style: TextStyle(fontSize: Fonts.callout, color: Look.text(context))),
        ),
      const SizedBox(width: 10),
      // its place is kept in every row (hidden where there is nothing to revert), so the costs line up
      Visibility(
        visible: t.hasCommits,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: MacButton(L('Geri al…', 'Revert…'),
            key: t.hasCommits ? Key('revert-${t.task}') : null,
            style: MacStyle.borderless,
            onPressed: t.hasCommits ? onRevert : null,
            help: L('${t.task} görevinin commit\'lerini geri alır (${t.from}..${t.to})', 'Reverts the commits of ${t.task} (${t.from}..${t.to})')),
      ),
    ]);
  }

  Widget _label(IconData icon, String text, Color color) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 11, color: color),
        const SizedBox(width: 3),
        Text(text, style: TextStyle(fontSize: Fonts.caption, color: color)),
      ]);
}

/// How a diff line is drawn: added green, removed red, hunk headers blue, file headers (and, above the first
/// "diff --git", the "# " title) bold.
enum DiffKind { plain, added, removed, hunk, bold }

class DiffRun {
  const DiffRun(this.text, this.kind);
  final String text;
  final DiffKind kind;
}

/// One line of a diff. The commit list above the first file has "- <sha> <subject>" lines: not removals.
DiffKind diffKind(String l, {required bool inDiff}) {
  if (!inDiff) return l.startsWith('# ') ? DiffKind.bold : DiffKind.plain;
  if (l.startsWith('+') && !l.startsWith('+++')) return DiffKind.added;
  if (l.startsWith('-') && !l.startsWith('---')) return DiffKind.removed;
  if (l.startsWith('@@')) return DiffKind.hunk;
  if (l.startsWith('diff --git')) return DiffKind.bold;
  return DiffKind.plain;
}

/// A whole diff in pieces of [size] lines (3.0.43): no line is left out, each piece is drawn only when it scrolls in.
List<List<DiffRun>> diffChunks(String s, {int size = 800}) {
  final chunks = <List<DiffRun>>[];
  var cur = <DiffRun>[];
  var n = 0;
  var inDiff = false;
  final lines = s.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i];
    if (l.startsWith('diff --git')) inDiff = true;
    final endsPiece = n == size - 1 || i == lines.length - 1;
    cur.add(DiffRun(endsPiece ? l : '$l\n', diffKind(l, inDiff: inDiff)));
    n += 1;
    if (n == size) {
      chunks.add(cur);
      cur = [];
      n = 0;
    }
  }
  if (n > 0 || chunks.isEmpty) chunks.add(cur);
  return chunks;
}

Future<void> showDiffSheet(BuildContext context, Model model, String project, String task, String name) => showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        backgroundColor: Look.card(c),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
        child: SizedBox(width: 820, height: 620, child: DiffSheet(model: model, project: project, task: task, name: name)),
      ),
    );

/// What a task changed: its commits and the whole diff (flarmony diff --full), read-only. 3.0.43 (a long patch took a
/// third click): all of it here, drawn in pieces of 800 lines as it scrolls; "Dosyada aç" for an editor.
class DiffSheet extends StatefulWidget {
  const DiffSheet({super.key, required this.model, required this.project, required this.task, required this.name});

  final Model model;
  final String project;
  final String task;
  final String name;

  @override
  State<DiffSheet> createState() => _DiffSheetState();
}

class _DiffSheetState extends State<DiffSheet> {
  List<List<DiffRun>> chunks = [
    [DiffRun(L('Yükleniyor…', 'Loading…'), DiffKind.plain)]
  ];
  int lineCount = 0;
  int longest = 20;
  final vertical = ScrollController();
  final horizontal = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    vertical.dispose();
    horizontal.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final out = await widget.model.loadDiff(widget.project, widget.task, full: true);
    final t = out.isEmpty ? L('Fark yok.', 'No diff.') : out;
    final lines = t.split('\n');
    if (!mounted) return;
    setState(() {
      chunks = diffChunks(t);
      lineCount = lines.length;
      longest = lines.fold(20, (a, l) => l.length > a ? l.length : a);
    });
  }

  Color? _color(BuildContext c, DiffKind k) => switch (k) {
        DiffKind.added => Look.green(c),
        DiffKind.removed => Look.red(c),
        DiffKind.hunk => Look.blue(c),
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    const mono = TextStyle(fontSize: Fonts.callout, fontFamily: 'monospace', height: 1.25);
    // the widest line, so the whole patch scrolls sideways (SwiftUI's ScrollView([.vertical, .horizontal]))
    final width = longest * Fonts.callout * 0.62 + 16;
    return Padding(
      key: const Key('diff'),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${shownName(widget.project)} · ${widget.task}', style: TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(context))),
              const SizedBox(height: 2),
              Text(widget.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.callout, color: Look.secondary(context))),
            ]),
          ),
          if (lineCount > 0) ...[
            const SizedBox(width: 8),
            Text(L('$lineCount satır', '$lineCount lines'), key: const Key('diff-lines'), style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
          ],
          if (lineCount > 2000) ...[
            const SizedBox(width: 8),
            MacButton(L('Dosyada aç', 'Open in a file'),
                key: const Key('diff-file'),
                onPressed: () => widget.model.openFullDiff(widget.project, widget.task),
                help: L('Farkın tamamı bir dosyada, varsayılan düzenleyicide', 'The whole diff in a file, in the default editor')),
          ],
          const SizedBox(width: 8),
          MacButton(L('Kapat', 'Close'), key: const Key('diff-close'), onPressed: () => Navigator.pop(context)),
        ]),
        const SizedBox(height: 10),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              // NSColor.textBackgroundColor
              color: isDark(context) ? const Color(0xFF1E1E1E) : const Color(0xFFFFFFFF),
              borderRadius: const BorderRadius.all(Radius.circular(6)),
            ),
            // the desktop's scroll behaviour gives both their scroll bars
            child: SingleChildScrollView(
              controller: horizontal,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: width,
                child: ListView.builder(
                  controller: vertical,
                  padding: const EdgeInsets.all(8),
                  itemCount: chunks.length,
                  itemBuilder: (c, i) => SelectableText.rich(
                    TextSpan(style: mono.copyWith(color: Look.text(c)), children: [
                      for (final r in chunks[i])
                        TextSpan(text: r.text, style: TextStyle(color: _color(c, r.kind), fontWeight: r.kind == DiffKind.bold ? FontWeight.w700 : null)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
