// The overview's projects and heavy steps as the Mac app draws them (macapp/Sources/OverviewProjects.swift;
// PLAN-FLUTTER D1b): the grid of project cards (each with its state in words, its chips, its newest report, the one or
// two things to do, "Reviewer'a yaz" and the ⋯ menu; a right click moves it in the order), and who has the heavy lock
// and who waits for it.
import 'package:flutter/material.dart';

import 'icons.dart';
import 'look.dart';
import 'messages.dart';
import 'model.dart';
import 'records.dart';
import 'words.dart';

class ProjectsGrid extends StatelessWidget {
  const ProjectsGrid({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text(L('Projeler', 'Projects'), style: TextStyle(fontSize: Fonts.title3, fontWeight: FontWeight.w600, color: Look.text(context))),
          const SizedBox(width: 8),
          Expanded(
            child: Text(L('Sırayı soldaki listeden sürükleyerek değiştirirsin.', 'Change the order by dragging in the list on the left.'),
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
          ),
          const SizedBox(width: 8),
          MacButton(L('Proje ekle', 'Add a project'),
              key: const Key('grid-add'), icon: 'plus', style: MacStyle.borderless, onPressed: () => model.showAddProject = true),
        ]),
        const SizedBox(height: 10),
        if (model.projects.isEmpty) ...[
          FlCard(
            child: Text(L('Kayıtlı proje yok. "Proje ekle" ile ilk projeni ekle.', 'No project registered. Add your first one with "Add a project".'),
                style: TextStyle(color: Look.secondary(context))),
          ),
          const SizedBox(height: 10),
        ],
        LayoutBuilder(builder: (context, size) {
          // LazyVGrid(.adaptive(minimum: 340), spacing: 14)
          final cols = ((size.maxWidth + 14) / (340 + 14)).floor().clamp(1, 1000);
          final w = (size.maxWidth - 14 * (cols - 1)) / cols;
          return Wrap(spacing: 14, runSpacing: 14, children: [
            for (final p in model.projects)
              SizedBox(
                width: w,
                child: GestureDetector(
                  onSecondaryTapUp: (d) => _orderMenu(context, p.name, d.globalPosition),
                  child: ProjectCard(model: model, project: p),
                ),
              ),
          ]);
        }),
      ]);

  /// The card's right-click menu: its page, and where it goes in the order.
  Future<void> _orderMenu(BuildContext context, String name, Offset at) async {
    final picked = await showMenu<int>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      items: [
        _item(0, L('Ayrıntılar ve ayarlar', 'Details and settings')),
        const PopupMenuDivider(),
        _item(-1000, L('En üste taşı', 'Move to the top')),
        _item(-1, L('Yukarı taşı', 'Move up')),
        _item(1, L('Aşağı taşı', 'Move down')),
        _item(1000, L('En alta taşı', 'Move to the bottom')),
      ],
    );
    if (picked == null) return;
    if (picked == 0) {
      model.openProject(name);
    } else {
      model.moveProject(name, picked);
    }
  }
}

PopupMenuItem<T> _item<T>(T value, String label, {bool enabled = true}) => PopupMenuItem<T>(
      value: value,
      enabled: enabled,
      height: 28,
      child: Text(label, style: const TextStyle(fontSize: Fonts.body)),
    );

/// "Stop the run of …?": the running task is left unfinished (a card's Durdur…, the ⋯ menu, the project's page).
Future<void> confirmStopRun(BuildContext context, Model model, String name) async {
  final stop = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(L('${shownName(name)} çalışması durdurulsun mu?', 'Stop the run of ${shownName(name)}?'), style: const TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600)),
      content: Text(L('Süren görev yarım kalır; reviewer bir sonraki turunda yeniden planlar.', 'The running task is left unfinished; the reviewer plans it again in its next run.'),
          style: const TextStyle(fontSize: Fonts.body)),
      actions: [
        MacButton(L('Vazgeç', 'Cancel'), key: const Key('stop-cancel'), onPressed: () => Navigator.pop(c, false)),
        MacButton(L('Durdur', 'Stop'), key: const Key('stop-yes'), destructive: true, onPressed: () => Navigator.pop(c, true)),
      ],
    ),
  );
  if (stop == true) await model.stopRun(name);
}

/// One project: its state in words, what happens now, a few facts, and the one thing to do.
class ProjectCard extends StatelessWidget {
  const ProjectCard({super.key, required this.model, required this.project});

  final Model model;
  final ProjectItem project;

  Color? _tint(BuildContext context, ProjectState st) => switch (st.tone) {
        Tone.mine => Look.amber,
        Tone.bad => tint(Look.redRgb(context), 0.6),
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final name = project.name;
    final st = model.snap.state(name);
    final report = _lastReport(context, st);
    return FlCard(
      key: Key('card-$name'),
      tint: _tint(context, st),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _header(context, st),
        const SizedBox(height: 10),
        Text(st.detail, style: TextStyle(color: Look.text(context))),
        const SizedBox(height: 10),
        _chips(context, st),
        if (report != null) ...[const SizedBox(height: 10), report],
        const SizedBox(height: 10),
        const Hairline(),
        const SizedBox(height: 10),
        _footer(context, st),
      ]),
    );
  }

  Widget _header(BuildContext context, ProjectState st) => Row(children: [
        Dot(model.quotaColor(project.name), size: 10),
        const SizedBox(width: 8),
        Expanded(
          child: Row(children: [
            Flexible(
              child: Text(shownName(project.name),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(context))),
            ),
            if (project.prio == '1') ...[const SizedBox(width: 8), FlChip(L('Öncelikli', 'Priority'), icon: 'arrow.up', color: Look.amber)],
          ]),
        ),
        const SizedBox(width: 6),
        Tooltip(message: st.detail, child: StatusBadge(title: st.title, icon: st.icon, tone: st.tone)),
      ]);

  Widget _chips(BuildContext context, ProjectState st) {
    final s = model.snap;
    final name = project.name;
    final mode = s.mode(name);
    final q = s.queues[name] ?? const QueueInfo();
    final asks = s.asksCount[name] ?? 0;
    final reviewerBusy = s.fire[name]?.busy ?? false;
    final total = s.totals[name] ?? const ProjectTotals();
    return Wrap(key: Key('chips-$name'), spacing: 6, runSpacing: 6, children: [
      if (mode != 'off') Tooltip(message: modeExplanation(mode), child: FlChip(modeName(mode), icon: modeIcon(mode))),
      if (q.queued > 0 && st.code != 'queued') FlChip(L('${q.queued} görev sırada', '${q.queued} tasks queued'), icon: 'list.number'),
      if (asks > 0 && st.code != 'asks') FlChip(L('$asks soru', '$asks questions'), icon: 'questionmark.bubble', color: Look.amber),
      if (reviewerBusy && st.code != 'reviewing')
        Tooltip(
          message: L('Reviewer şu an bu projenin işini planlıyor.', "The reviewer is planning this project's work now."),
          child: FlChip(L('Reviewer çalışıyor', 'Reviewer running'), icon: 'sparkles'),
        ),
      // 3.0.135 (the owner, 30 Dec): what the project took in all; its parts are on its page
      if (total.seconds > 0)
        Tooltip(
          message: L("Flarmony'nin bu projede çalıştığı toplam süre ve harcanan token (${dayText(total.since)} tarihinden beri).",
              'The time Flarmony worked on this project in all, and the tokens spent (since ${dayText(total.since)}).'),
          child: FlChip(L('Toplam ${fmtDur(total.seconds)} · ${fmtTok(total.tokens)} token', 'In all ${fmtDur(total.seconds)} · ${fmtTok(total.tokens)} tokens'),
              icon: 'clock'),
        ),
    ]);
  }

  Widget? _lastReport(BuildContext context, ProjectState st) {
    final p = model.progress[project.name];
    if (p == null || p.file.isEmpty || p.file == '-') return null;
    final style = TextStyle(fontSize: Fonts.caption, color: Look.text(context));
    final rest = L('· ${reportStatusOf(p, st)} · ${fmtDur(p.age)} önce', '· ${reportStatusOf(p, st)} · ${fmtDur(p.age)} ago');
    return LayoutBuilder(
      builder: (context, size) => Row(key: Key('report-${project.name}'), children: [
        Icon(sf('doc.text'), size: 11, color: Look.secondary(context)),
        const SizedBox(width: 5),
        Flexible(child: Text(L('Son rapor: ${p.title}', 'Last report: ${p.title}'), maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
        const SizedBox(width: 5),
        // its status and age come first: the title is what gets cut (layoutPriority(1))
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: (size.maxWidth - 40).clamp(0.0, double.infinity)),
          child: Text(rest, maxLines: 1, overflow: TextOverflow.ellipsis, style: style.copyWith(color: Look.secondary(context))),
        ),
      ]),
    );
  }

  Widget _footer(BuildContext context, ProjectState st) => Row(children: [
        PrimaryActions(model: model, project: project, state: st),
        const SizedBox(width: 4),
        // ViewThatFits: "Reviewer'a yaz (n)" when it fits, else its icon alone
        Expanded(
          child: LayoutBuilder(builder: (context, size) {
            final label = _unansweredLabel();
            final full = _labelWidth(context, label) + 13 + 4 + 18 + 2;
            return Align(
              alignment: Alignment.centerRight,
              child: MacButton(size.maxWidth >= full ? label : '',
                  key: Key('write-${project.name}'),
                  icon: 'bubble.left',
                  onPressed: () => showMessagesSheet(context, model, project.name),
                  help: L('Reviewer\'a yaz: "Ne durumdayız?" gibi bir mesaj; reviewer cevabını burada yazar.',
                      'Write to the reviewer: a message like "Where are we?"; the reviewer writes its answer here.')),
            );
          }),
        ),
        const SizedBox(width: 8),
        _moreMenu(context),
      ]);

  static double _labelWidth(BuildContext context, String label) {
    final tp = TextPainter(
      text: TextSpan(text: label, style: DefaultTextStyle.of(context).style.merge(const TextStyle(fontSize: Fonts.body))),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return tp.width;
  }

  String _unansweredLabel() {
    final n = (model.snap.messages[project.name] ?? const <MessageItem>[]).where((m) => m.state != 'answered').length;
    return n > 0 ? L("Reviewer'a yaz ($n)", 'Write to the reviewer ($n)') : L("Reviewer'a yaz", 'Write to the reviewer');
  }

  Widget _moreMenu(BuildContext context) {
    final s = model.snap;
    final name = project.name;
    final mode = s.mode(name);
    final run = s.runs[name] ?? const RunInfo();
    final sess = s.sessions[name] ?? const SessionInfo();
    final file = model.progress[name]?.file ?? '-';
    final hasReport = file != '-' && file.isNotEmpty;
    return PopupMenuButton<String>(
      key: Key('more-$name'),
      tooltip: L('Diğer işlemler', 'More actions'),
      padding: EdgeInsets.zero,
      onSelected: (v) {
        switch (v) {
          case 'details':
            model.openProject(name);
          case 'report':
            model.openReport(name);
          case 'log':
            model.openLog(run.log);
          case 'folder':
            model.reveal(project.path);
          case 'now':
            model.runNow(name);
          case 'restart':
            model.restartSession(name);
          case 'stop':
            confirmStopRun(context, model, name);
        }
      },
      itemBuilder: (c) => [
        _item('details', L('Ayrıntılar ve ayarlar', 'Details and settings')),
        _item('report', L('Son raporu aç', 'Open the last report'), enabled: hasReport),
        _item('log', L('Son çalışma kaydını aç', 'Open the last run log'), enabled: run.log.isNotEmpty),
        _item('folder', L('Klasörü aç', 'Open the folder')),
        const PopupMenuDivider(),
        if (mode == 'headless' && run.state != 'running') _item('now', L('Şimdi başlat', 'Start now')),
        if (mode == 'interactive' && sess.running) _item('restart', L('Oturumu yenile', 'Restart the session')),
        if (run.state == 'running') _item('stop', L('Çalışmayı durdur…', 'Stop the run…')),
      ],
      child: Padding(padding: const EdgeInsets.all(2), child: Icon(sf('ellipsis.circle'), size: 16, color: Look.secondary(context))),
    );
  }
}

/// The one or two things to do for a project's state (the card and the project's page show the same).
class PrimaryActions extends StatelessWidget {
  const PrimaryActions({super.key, required this.model, required this.project, required this.state});

  final Model model;
  final ProjectItem project;
  final ProjectState state;

  List<Widget> _buttons(BuildContext context) {
    final p = project.name;
    final run = model.snap.runs[p] ?? const RunInfo();
    final mode = model.snap.mode(p);
    MacButton b(String label, VoidCallback? onPressed, {bool prominent = false, String? help, String id = ''}) => MacButton(label,
        key: Key('do-$p-$id'), onPressed: onPressed, style: prominent ? MacStyle.prominent : MacStyle.bordered, help: help);
    switch (state.code) {
      case 'asks':
        return [MacButton(L('Cevapla', 'Answer'), key: Key('answer-$p'), style: MacStyle.prominent, onPressed: () => model.openAsks(p))];
      case 'failing':
        return [
          b(L('Kaydı aç', 'Open the log'), run.log.isEmpty ? null : () => model.openLog(run.log), id: 'log'),
          b(L('Yeniden dene', 'Try again'), () => model.runNow(p), prominent: true, id: 'retry'),
        ];
      case 'nosession':
        return [b(L('Oturumu başlat', 'Start the session'), () => model.startExecutor(p), prominent: true, id: 'start')];
      case 'notick':
        return [b(L('Oturumu yenile', 'Restart the session'), () => model.restartSession(p), prominent: true, id: 'restart')];
      case 'queued':
        return [
          if (mode == 'headless' && state.b == 'next')
            b(L('Şimdi başlat', 'Start now'), () => model.runNow(p),
                prominent: true, id: 'now', help: L('2 dakikalık kontrolü beklemeden başlatır.', 'Starts it without waiting for the 2-minute check.')),
        ];
      case 'limit':
        return [b(L('Şimdi dene', 'Try now'), model.clearLimit, id: 'limit')];
      case 'working':
      case 'starting':
        return [if (run.state == 'running') b(L('Durdur…', 'Stop…'), () => confirmStopRun(context, model, p), id: 'stop')];
      case 'off':
        return [b(L('Arka planda çalıştır', 'Run in the background'), () => model.setMode(p, 'headless'), id: 'headless')];
      default:
        return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _buttons(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < list.length; i++) ...[if (i > 0) const SizedBox(width: 8), list[i]],
    ]);
  }
}

/// The heavy steps (emulator, build, tests): one at a time on this Mac; who has it, who waits.
class HeavyStepsCard extends StatelessWidget {
  const HeavyStepsCard({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) {
    final s = model.snap;
    final waiting = s.queue.where((q) => q.state != 'expired').toList();
    final secondary = TextStyle(color: Look.secondary(context));
    final callout = TextStyle(fontSize: Fonts.callout, color: Look.text(context));
    final rows = <Widget>[
      Row(children: [
        Text(L('Ağır adımlar', 'Heavy steps'), style: TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(context))),
        const SizedBox(width: 8),
        InfoButton(title: L('Ağır adımlar', 'Heavy steps'), text: heavyInfo),
        const SizedBox(width: 8),
        Expanded(
          child: Text(L('emülatör, build, test: aynı anda bir tane', 'emulator, build, test: one at a time'),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
        ),
        const SizedBox(width: 8),
        MacButton(L('Zaman çizgisinde gör', 'See it on the timeline'), key: const Key('heavy-timeline'), style: MacStyle.borderless, onPressed: () => model.tab = 4),
      ]),
      if (s.lock.held) ...[
        Row(key: const Key('heavy-lock'), children: [
          Icon(sf('lock.fill'), size: 13, color: Look.amber),
          const SizedBox(width: 8),
          Dot(model.quotaColor(s.lock.project)),
          const SizedBox(width: 8),
          Flexible(
            child: Text('${shownName(s.lock.project)} · ${s.lock.task} · ${s.lock.step}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: Look.text(context))),
          ),
          const SizedBox(width: 8),
          Text('· ${fmtDur(s.lock.age)}', style: secondary),
        ]),
        if (s.lock.flags.isNotEmpty)
          Text(
              L('Bu adım bir süredir kendini yenilemiyor; sıradaki adım onu kendisi devralır. Senden bir şey gerekmiyor.',
                  'This step has not renewed itself for a while; the next step takes it over by itself. Nothing is needed from you.'),
              style: TextStyle(fontSize: Fonts.caption, color: Look.orange(context))),
      ] else
        Text(L('Şu an ağır adım yok.', 'No heavy step now.'), style: secondary),
      for (final q in waiting)
        Row(key: Key('heavy-wait-${q.pos}'), children: [
          Text('${q.pos}.', style: callout.copyWith(color: Look.secondary(context), fontFeatures: const [FontFeature.tabularFigures()])),
          const SizedBox(width: 8),
          Dot(model.quotaColor(q.project), size: 7),
          const SizedBox(width: 8),
          Flexible(child: Text('${shownName(q.project)} · ${q.task} · ${q.step}', maxLines: 1, overflow: TextOverflow.ellipsis, style: callout)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
                L('· ${fmtDur(q.waited)} bekliyor${q.aged ? ' · uzun beklediği için öne alındı' : ''}',
                    '· waiting ${fmtDur(q.waited)}${q.aged ? ' · moved ahead after a long wait' : ''}'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: callout.copyWith(color: Look.secondary(context))),
          ),
        ]),
      for (final r in s.residents)
        Row(key: Key('heavy-resident-${r.id}'), children: [
          Icon(sf(r.overdue ? 'clock.badge.exclamationmark' : 'clock'), size: 12, color: r.overdue ? Look.orange(context) : Look.secondary(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
                L("Açık bırakıldı: ${shownName(r.project)} · ${r.what} · ${r.until}'e kadar${r.overdue ? ' · süresi geçti' : ''}",
                    'Left on: ${shownName(r.project)} · ${r.what} · until ${r.until}${r.overdue ? ' · overdue' : ''}'),
                style: callout.copyWith(color: r.overdue ? Look.orange(context) : Look.text(context))),
          ),
        ]),
      Text(
          L('Ağır adım için bekleme: bu hafta ${fmtDur(s.waitsThis)} · geçen hafta ${fmtDur(s.waitsLast)}${s.macMini ? ' · Mac mini ölçütü karşılandı' : ''}',
              'Waiting for heavy steps: this week ${fmtDur(s.waitsThis)} · last week ${fmtDur(s.waitsLast)}${s.macMini ? ' · the Mac mini criterion is met' : ''}'),
          key: const Key('heavy-waits'),
          style: TextStyle(fontSize: Fonts.caption, color: s.macMini ? Look.orange(context) : Look.secondary(context))),
    ];
    return FlCard(
      key: const Key('heavy'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 9), rows[i]],
      ]),
    );
  }
}
