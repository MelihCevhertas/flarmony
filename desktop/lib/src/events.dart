// The events page (macapp/Sources/Events.swift `EventsTab`, `LessonsBox`): Flarmony's log in words, newest first, by
// project or all, the checks hidden unless asked for; the lessons across projects above it (the owner, 12 Dec 19:06:
// "onar yerinde bırak").
import 'package:flutter/material.dart';

import 'event_words.dart';
import 'icons.dart';
import 'items.dart';
import 'look.dart';
import 'model.dart';
import 'words.dart';

class EventsPage extends StatefulWidget {
  const EventsPage({super.key, required this.model});

  final Model model;

  @override
  State<EventsPage> createState() => _EventsPageState();
}

class _EventsPageState extends State<EventsPage> {
  String filter = '*';
  bool showTicks = false;

  Model get model => widget.model;

  List<HumanEvent> get shown => [
        for (final e in model.events.map(HumanEvent.from))
          if ((filter == '*' || e.project == filter) && (showTicks || !e.raw.startsWith('TICK '))) e,
      ];

  @override
  Widget build(BuildContext context) {
    final current = filter == '*' || model.projects.any((p) => p.name == filter) ? filter : '*';
    if (current != filter) filter = current;
    final events = shown;
    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PageHeader(
          L('Olaylar', 'Events'),
          subtitle: L("Flarmony'nin kaydı, en yenisi üstte.", "Flarmony's log, newest first."),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            MacCheckbox(
              label: L('Kontrolleri göster', 'Show the checks'),
              value: showTicks,
              expand: false,
              boxKey: const Key('events-ticks'),
              onChanged: (v) => setState(() => showTicks = v),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 180,
              child: PopUp<String>(
                key: const Key('events-project'),
                value: current,
                items: [('*', L('Tüm projeler', 'All projects')), for (final p in model.projects) (p.name, shownName(p.name))],
                onChanged: (v) => setState(() => filter = v),
              ),
            ),
            const SizedBox(width: 8),
            PopupMenuButton<String>(
              key: const Key('events-term'),
              tooltip: '',
              onSelected: (s) => s == 'status' ? model.openLiveStatus() : model.openLiveEvents(),
              itemBuilder: (c) => [
                PopupMenuItem<String>(value: 'status', height: 28, child: Text(L('Canlı durum', 'Live status'), style: const TextStyle(fontSize: Fonts.body))),
                PopupMenuItem<String>(value: 'events', height: 28, child: Text(L('Olay kaydı', 'Event log'), style: const TextStyle(fontSize: Fonts.body))),
              ],
              child: IgnorePointer(child: MacButton(L("Terminal'de izle", 'Watch in Terminal'), icon: 'chevron.down', onPressed: () {})),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        LessonsBox(model: model),
        const SizedBox(height: 12),
        Expanded(
          child: Container(
            key: const Key('events-list'),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: Look.card(context), borderRadius: const BorderRadius.all(Radius.circular(10)), border: Border.all(color: Look.line(context))),
            child: SelectionArea(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: events.length,
                itemBuilder: (c, i) => EventRow(model: model, event: events[i], odd: i.isOdd),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// One line of the log: its time, an icon in its tone, the project in its colour, the words; the raw line on hover.
class EventRow extends StatelessWidget {
  const EventRow({super.key, required this.model, required this.event, this.odd = false});

  final Model model;
  final HumanEvent event;
  final bool odd; // the list's alternating rows

  @override
  Widget build(BuildContext context) {
    final e = event;
    return Tooltip(
      message: e.raw,
      waitDuration: const Duration(milliseconds: 700),
      child: Container(
        key: Key('event-${e.id}'),
        color: odd ? Look.primaryAt(context, 0.035) : null,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(children: [
          SizedBox(
            width: 84,
            child: Text(e.time, maxLines: 1, style: TextStyle(fontSize: Fonts.caption, fontFamily: 'monospace', color: Look.secondary(context))),
          ),
          const SizedBox(width: 10),
          SizedBox(width: 18, child: Icon(sf(e.icon), size: 13, color: toneColor(context, e.tone))),
          const SizedBox(width: 10),
          SizedBox(
            width: 110,
            // Flarmony's own events (a release, its tests, the backup, the apps, sleep, the limits) belong to no
            // project: the column says so (3.0.121, the owner 18 Dec 19:49: rows with no project name)
            child: e.project.isEmpty
                ? Text('Flarmony', maxLines: 1, style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context)))
                : Text(shownName(e.project),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.caption, fontWeight: FontWeight.w600, color: model.quotaColor(e.project))),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(e.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.body, color: Look.text(context)))),
        ]),
      ),
    );
  }
}

/// Lessons one project learned that the others may use; reviewers read them every run.
/// The box sits above the event list, outside any scrolling, so its height becomes part of the page's fixed part
/// (3.0.110, the owner 12 Dec 19:05: opening it made the window taller than the screen, its top and the sidebar went
/// off screen and only the list's empty rows showed). Its height has a ceiling whatever the lessons are: past
/// [unscrolled] lessons they scroll in [listHeight], a lesson shows at most three lines (the whole text on hover).
class LessonsBox extends StatefulWidget {
  const LessonsBox({super.key, required this.model});

  final Model model;

  /// Up to this many lessons show without scrolling (3.0.110).
  static const unscrolled = 4;

  /// The height the lessons scroll in when there are more (3.0.110).
  static const listHeight = 220.0;

  @override
  State<LessonsBox> createState() => _LessonsBoxState();
}

class _LessonsBoxState extends State<LessonsBox> {
  bool open = false;
  String project = '';
  late final TextEditingController text = TextEditingController(text: model.lessonDraft)..addListener(() => model.lessonDraft = text.text);

  Model get model => widget.model;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final sent = text.text;
    final ok = await model.addLesson(project, sent.trim());
    // only what was saved goes (3.0.146: a lesson that could not be saved was gone too)
    if (ok && mounted && text.text == sent) setState(() => text.text = '');
    if (ok && !mounted && model.lessonDraft == sent) model.lessonDraft = '';
  }

  @override
  Widget build(BuildContext context) {
    final lessons = model.lessons;
    if (project.isEmpty && model.projects.isNotEmpty) project = model.projects.first.name;
    final ready = project.isNotEmpty && text.text.trim().isNotEmpty;
    return Disclosure(
      key: const Key('lessons'),
      open: open,
      onToggle: (v) => setState(() => open = v),
      label: Text(L('Projeler arası dersler (${lessons.length})', 'Lessons across projects (${lessons.length})'),
          style: TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(context))),
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (lessons.isEmpty)
            Text(
                L("Henüz ders yok. Reviewer'lar bir projede öğrendiklerini buraya yazar; diğer projelerin reviewer'ları okur.",
                    "No lesson yet. The reviewers write here what they learned in one project; the other projects' reviewers read it."),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context)))
          else if (lessons.length <= LessonsBox.unscrolled)
            _rows(context)
          else
            SizedBox(
              key: const Key('lessons-scroll'),
              height: LessonsBox.listHeight,
              child: SingleChildScrollView(padding: const EdgeInsets.only(right: 14), child: _rows(context)),
            ),
          const SizedBox(height: 8),
          Row(children: [
            SizedBox(
              width: 150,
              child: PopUp<String>(
                key: const Key('lesson-project'),
                value: project,
                items: [for (final p in model.projects) (p.name, shownName(p.name))],
                onChanged: (v) => setState(() => project = v),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: MacField(
                fieldKey: const Key('lesson-text'),
                controller: text,
                hint: L('Yeni ders (ör. pubspec düşürülünce önce flutter clean)', 'New lesson (e.g. after lowering pubspec, flutter clean first)'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            MacButton(L('Ekle', 'Add'), key: const Key('lesson-add'), onPressed: ready ? _add : null),
          ]),
        ]),
      ),
    );
  }

  /// One row per lesson, newest first; a lesson's text at most three lines, the whole of it in the tooltip (3.0.110).
  Widget _rows(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < model.lessons.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          Row(key: Key('lesson-${model.lessons[i].id}'), crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 110,
              child: Text(shownName(model.lessons[i].project),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: Fonts.caption, fontWeight: FontWeight.w600, color: model.quotaColor(model.lessons[i].project))),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Tooltip(
                message: model.lessons[i].text,
                child: Text(model.lessons[i].text, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.callout, color: Look.text(context))),
              ),
            ),
            const SizedBox(width: 8),
            Text(localTime(model.lessons[i].time), maxLines: 1, style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
          ]),
        ],
      ]);
}
