// A project's own page as 3.0.112 drew it, on 3.0.115's model (D1c draws it as the Mac app does): its name, state and
// what waits, then tabs: Genel (how it runs, "Şimdi başlat", its newest report, where it is), İşler (its queue and its
// finished tasks), Sorular (its open questions, the same cards and rules as the questions page) and Ayarlar (which AI
// tool does what, taking it out).
import 'dart:io';

import 'package:flutter/material.dart';

import 'data.dart';
import 'icons.dart';
import 'look.dart';
import 'messages.dart';
import 'model.dart';
import 'pages.dart';
import 'questions.dart';
import 'records.dart';
import 'words.dart';

String taskStatusWord(String s) => switch (s) {
      'done' => L('bitti', 'done'),
      'blocked' => L('takıldı', 'blocked'),
      'partial' => L('yarım kaldı', 'unfinished'),
      'failed' => L('düştü', 'failed'),
      _ => s,
    };

String queueStateWord(String s) => switch (s) {
      'running' => L('çalışıyor', 'running'),
      'next' => L('sıradaki', 'next'),
      'night' => L('gece', 'at night'),
      'depends' => L('bekliyor', 'waiting'),
      'writing' => L('yazılıyor', 'being written'),
      _ => L('sırada', 'queued'),
    };

class ProjectPage extends StatefulWidget {
  const ProjectPage({super.key, required this.model, required this.project});

  final Model model;
  final String project;

  @override
  State<ProjectPage> createState() => _ProjectPageState();
}

/// The tabs, as the prefs keep them ("projectSection": kept when another project is opened).
const _sections = ['general', 'work', 'asks', 'settings'];

class _ProjectPageState extends State<ProjectPage> {
  late int tab = _sections.indexOf(widget.model.prefs.projectSection).clamp(0, 3);
  bool loading = false;
  bool showDone = false;

  WorkInfo? get work => widget.model.work[widget.project];
  List<TaskCost> get done => [...?widget.model.tasks[widget.project]]..sort((a, b) => b.end.compareTo(a.end));

  @override
  void initState() {
    super.initState();
    if (tab == 1) _loadWork();
  }

  Future<void> _loadWork() async {
    setState(() => loading = true);
    await widget.model.loadWork(widget.project);
    if (!mounted) return;
    setState(() => loading = false);
  }

  void _tab(int t) {
    setState(() => tab = t);
    widget.model.prefs.projectSection = _sections[t];
    if (t == 1) _loadWork();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.model;
    final p = widget.project;
    if (!m.projects.any((x) => x.name == p)) {
      return Center(
        child: Text(L('$p artık Flarmony\'de yok.', '$p is no longer in Flarmony.'), style: TextStyle(color: Look.secondary(context))),
      );
    }
    final st = m.snap.state(p);
    final asks = m.asks.where((a) => a.project == p && a.state == 'open' && !a.held).toList();
    final Widget body = switch (tab) {
      1 => _work(context),
      2 => _questions(context, asks),
      3 => _settings(context),
      _ => _general(context),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PageHeader(
            p,
            leading: Dot(m.quotaColor(p), size: 12),
            subtitle: st.detail,
            trailing: SmallButton(L("Reviewer'a yaz", 'Write to the reviewer'),
                key: Key('write-page-$p'), icon: sf('bubble.left'), onPressed: () => showMessagesSheet(context, m, p)),
          ),
          Row(children: [
            StatusBadge(title: st.title, icon: st.icon, tone: st.tone),
            const SizedBox(width: 8),
            if (asks.isNotEmpty)
              SmallButton(L('Cevapla', 'Answer'), key: Key('page-answer-$p'), accent: true, onPressed: () => _tab(2)),
          ]),
          const SizedBox(height: 14),
          Seg<int>(
            keyPrefix: 'tab',
            value: tab,
            items: [
              (0, L('Genel', 'General')),
              (1, L('İşler', 'Work')),
              (2, asks.isEmpty ? L('Sorular', 'Questions') : L('Sorular (${asks.length})', 'Questions (${asks.length})')),
              (3, L('Ayarlar', 'Settings')),
            ],
            onPick: _tab,
          ),
          const SizedBox(height: 14),
        ]),
      ),
      Divider(height: 1, color: Look.line(context)),
      Expanded(child: body),
    ]);
  }

  Widget _general(BuildContext context) {
    final m = widget.model;
    final p = widget.project;
    final mode = m.snap.mode(p);
    final run = m.snap.runs[p];
    final pr = m.progress[p];
    final proj = m.projects.firstWhere((x) => x.name == p);
    final modes = <(String, String)>[
      ('headless', modeName('headless')),
      if (!Platform.isWindows || mode == 'interactive') ('interactive', modeName('interactive')),
      ('off', modeName('off')),
    ];
    return ListView(padding: const EdgeInsets.fromLTRB(22, 18, 22, 90), children: [
      FlCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle(L('Çalışma biçimi', 'How it runs'),
              info: modeInfo,
              trailing: Seg<String>(
                keyPrefix: 'mode-$p',
                value: mode,
                items: modes,
                onPick: (v) => m.setMode(p, v),
              )),
          Text(modeExplanation(mode, agent: m.snap.projSet[p]?.agent ?? 'claude'),
              style: TextStyle(fontSize: Fonts.callout, color: Look.secondary(context))),
          const SizedBox(height: 10),
          Row(children: [
            Text(L('Son çalışma', 'Last run'), style: TextStyle(fontSize: 13, color: Look.text(context))),
            const SizedBox(width: 12),
            Expanded(
              child: Text(_runText(run),
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: Look.secondary(context))),
            ),
          ]),
          const SizedBox(height: 10),
          SmallButton(L('Şimdi başlat', 'Start now'), key: Key('start-$p'), icon: sf('play.fill'), onPressed: () => m.runNow(p)),
        ]),
      ),
      const SizedBox(height: 14),
      FlCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle(L('Son görev raporu', 'Newest task report')),
          if (pr == null || pr.title.isEmpty)
            Text(L('Henüz rapor yok.', 'No report yet.'), style: TextStyle(fontSize: 13, color: Look.secondary(context)))
          else ...[
            Text(pr.title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Look.text(context))),
            Text([if (pr.status.isNotEmpty) pr.status, if (pr.age != null) agoText(pr.age), pr.file].where((x) => x.isNotEmpty).join(' · '),
                style: TextStyle(fontSize: 11.5, color: Look.secondary(context))),
            const SizedBox(height: 8),
            for (final l in pr.lines)
              Text(l, style: TextStyle(fontSize: 12, fontFamily: 'monospace', color: Look.text(context))),
          ],
        ]),
      ),
      const SizedBox(height: 14),
      FlCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle(L('Kayıt', 'Record')),
          _row(context, L('Klasör', 'Folder'), proj.path),
          _row(context, L('Öncelik', 'Priority'), proj.prio),
          if (proj.note.isNotEmpty && proj.note != '-') _row(context, L('Not', 'Note'), proj.note),
        ]),
      ),
    ]);
  }

  String _runText(RunInfo? r) {
    if (r == null || r.state == 'none') return L('henüz yok', 'none yet');
    if (r.state == 'running') return L('çalışıyor · ${fmtDur(r.age)}', 'running · ${fmtDur(r.age)}');
    final ok = r.detail == 'rc=0';
    return '${ok ? L('başarıyla bitti', 'ended well') : runResult(r.detail)}${r.age == null ? '' : ' · ${agoText(r.age)}'}';
  }

  Widget _row(BuildContext context, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 120, child: Text(k, style: TextStyle(fontSize: 13, color: Look.text(context)))),
          Expanded(child: SelectableText(v, textAlign: TextAlign.right, style: TextStyle(fontSize: 12.5, color: Look.secondary(context)))),
        ]),
      );

  Widget _work(BuildContext context) {
    final w = work;
    final queued = w?.queued ?? const <WorkItem>[];
    return ListView(padding: const EdgeInsets.fromLTRB(22, 18, 22, 90), children: [
      FlCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle(L('İşler', 'Work'),
              trailing: SmallButton(L('Yenile', 'Refresh'), icon: sf('arrow.clockwise'), onPressed: loading ? null : _loadWork)),
          Seg<bool>(
            keyPrefix: 'work',
            value: showDone,
            items: [(false, L('Sıradaki (${queued.length})', 'Queued (${queued.length})')), (true, L('Biten (${done.length})', 'Done (${done.length})'))],
            onPick: (v) => setState(() => showDone = v),
          ),
          const SizedBox(height: 10),
          if (loading && w == null) const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator()),
          if (!showDone && w != null && queued.isEmpty)
            Text(L('Sırada görev yok; reviewer yeni iş verince burada görünür.', 'No task queued; new work shows here when the reviewer gives it.'),
                style: TextStyle(fontSize: 13, color: Look.secondary(context))),
          if (!showDone)
            for (final q in queued)
              _line(context, sf(q.state == 'running' ? 'play.circle' : 'clock'),
                  q.state == 'running' ? Look.green(context) : Look.secondary(context), q.id, q.name, queueStateWord(q.state)),
          if (showDone)
            for (final t in done.take(100))
              _line(
                context,
                sf(t.status == 'done' ? 'checkmark.circle.fill' : 'exclamationmark.circle'),
                t.status == 'done' ? Look.green(context) : Look.orange(context),
                t.task,
                _doneName(w, t.task),
                [
                  taskStatusWord(t.status),
                  fmtDur(t.end - t.start),
                  clockText(t.end),
                  if (t.outcome == 'accepted') L('kabul', 'accepted'),
                  if (t.outcome == 'rejected') L('geri döndü', 'came back'),
                ].join(' · '),
              ),
        ]),
      ),
    ]);
  }

  String _doneName(WorkInfo? w, String task) {
    final d = w?.done[task];
    return d == null ? '' : taskName(brief: d.brief, title: d.title, id: task);
  }

  Widget _line(BuildContext context, IconData icon, Color color, String id, String name, String detail) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          SizedBox(width: 90, child: Text(id, style: TextStyle(fontSize: Fonts.callout, fontWeight: FontWeight.w600, color: Look.blue(context)))),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (name.isNotEmpty) Text(name, style: TextStyle(fontSize: 12.5, color: Look.text(context))),
              Text(detail, style: TextStyle(fontSize: 11.5, color: Look.secondary(context))),
            ]),
          ),
        ]),
      );

  Widget _questions(BuildContext context, List<AskItem> asks) {
    if (asks.isEmpty) {
      return Center(child: Text(L('Bu projenin açık sorusu yok.', 'This project has no open question.'), style: TextStyle(color: Look.secondary(context))));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 90),
      children: [for (final a in asks) Padding(padding: const EdgeInsets.only(bottom: 12), child: AskCard(key: ValueKey(a.id), ask: a, model: widget.model))],
    );
  }

  Widget _settings(BuildContext context) {
    final m = widget.model;
    final p = widget.project;
    final roles = m.snap.projSet[p];
    return ListView(padding: const EdgeInsets.fromLTRB(22, 18, 22, 90), children: [
      FlCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle(L('Yapay zekâ araçları', 'AI tools'),
              info: L("Görevleri hangi aracın yapacağı, reviewer'ı, riskli görevlerde ikinci görüşü ve denetimi kimin yapacağı. Flarmony'nin adımlarını önceden kontrol edemediği bir araç seçilince önce sorar.",
                  'Which tool does the tasks, who reviews them, who gives a second opinion on risky tasks and who audits them. A tool whose steps Flarmony cannot check asks first.')),
          if (roles == null)
            Text(L('Araçlar okunamadı.', 'The tools could not be read.'), style: TextStyle(fontSize: 13, color: Look.secondary(context)))
          else
            RolesRow(model: m, project: p, roles: roles),
        ]),
      ),
      const SizedBox(height: 14),
      FlCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle(L('Projeyi kaldır', 'Take the project out')),
          Text(L("Flarmony bu projeyle çalışmayı bırakır; klasörü ve dosyaları yerinde kalır.", 'Flarmony stops working on it; its folder and files stay where they are.'),
              style: TextStyle(fontSize: 12.5, color: Look.secondary(context))),
          const SizedBox(height: 10),
          SmallButton(L("Projeyi Flarmony'den kaldır…", 'Take it out of Flarmony…'), key: Key('remove-$p'), danger: true, onPressed: () => _remove(context)),
        ]),
      ),
    ]);
  }

  Future<void> _remove(BuildContext context) async {
    final p = widget.project;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(L("$p Flarmony'den kaldırılsın mı?", 'Take $p out of Flarmony?')),
        content: Text(L('Klasörü ve dosyaları silinmez.', 'Its folder and files are not deleted.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(L('Vazgeç', 'Cancel'))),
          FilledButton(key: const Key('remove-confirm'), onPressed: () => Navigator.pop(c, true), child: Text(L('Kaldır', 'Take it out'))),
        ],
      ),
    );
    if (ok == true) await widget.model.removeProject(p);
  }
}

String agoText(int? seconds) => seconds == null ? '' : L('${fmtDur(seconds)} önce', '${fmtDur(seconds)} ago');
