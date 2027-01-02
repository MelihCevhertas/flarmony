// A project's own page as the Mac app draws it (macapp/Sources/ProjectScreen.swift; PLAN-FLUTTER D1c): its name, state
// and what to do, its alerts written out (3.0.127, project_alerts.dart), then five tabs kept across projects (3.0.31):
// Genel (how it runs, its usage, its newest report), İşler (tasks.dart), Sorular (its open, coming and answered
// questions), Reviewer ve testler (the reviewer's runs and word, the test gate) and Ayarlar (project_settings.dart). A
// change that ends something running, a stop, a revert and taking it out ask first.
import 'dart:io';

import 'package:flutter/material.dart';

import 'clock.dart';
import 'data.dart';
import 'first_steps.dart';
import 'look.dart';
import 'messages.dart';
import 'model.dart';
import 'overview_projects.dart';
import 'project_alerts.dart';
import 'project_settings.dart';
import 'questions.dart';
import 'records.dart';
import 'tasks.dart';
import 'words.dart';

String get reviewerInfo => L(
    'Reviewer her saat (gece iki saatte bir) bu projeye bakar. Boş tur: yapacak iş yokken hemen biten tur; neredeyse hiç limit harcamaz. Bu Mac\'te çalışan reviewer\'ın harcadığı bu projenin kullanımına sayılır; Claude\'un bulutunda çalışanınki bu Mac\'te görünmez, Claude limitleri kartındaki "Diğer"in içindedir.\n\nKabul: reviewer\'ın kabul ettiği ve geri çevirdiği görevler (geri çevrilen: eksik kaldı, testi geçmedi ya da düzeltme istendi). Oran ne kadar işin tuttuğunu gösterir.\n\nSorular: bu projeden gelen sorular, senin cevapların ve ortalama bekleme.',
    'The reviewer looks at this project every hour (every two hours at night). Empty run: a run that ends at once because there is nothing to do; it spends almost no limit. What a reviewer on this Mac spends counts to this project\'s use; what one in Claude\'s cloud spends does not show on this Mac and is a part of "Other" on the Claude limits card.\n\nAccepted: the tasks the reviewer accepted and turned back (turned back: incomplete, failed its tests or a fix was asked for). The rate shows how much of the work held.\n\nQuestions: the questions from this project, your answers and the average wait.');

class ProjectPage extends StatefulWidget {
  const ProjectPage({super.key, required this.model, required this.project});

  final Model model;
  final String project;

  @override
  State<ProjectPage> createState() => _ProjectPageState();
}

class _ProjectPageState extends State<ProjectPage> {
  final flags = TextEditingController();
  bool flagsLoaded = false;
  bool advanced = false;
  final gateCmd = TextEditingController();
  bool gateLoaded = false;
  final WorkView work = WorkView();

  Model get model => widget.model;
  String get name => widget.project;

  @override
  void initState() {
    super.initState();
    if (model.projects.any((p) => p.name == name)) {
      _loadFlags();
      _loadGate();
      model.loadWork(name);
    }
  }

  @override
  void dispose() {
    flags.dispose();
    gateCmd.dispose();
    super.dispose();
  }

  Future<void> _loadFlags() async {
    final t = await model.loadArgs(name);
    if (!mounted) return;
    setState(() {
      flags.text = t;
      flagsLoaded = true;
    });
  }

  Future<void> _loadGate() async {
    final t = await model.loadGate(name);
    if (!mounted) return;
    setState(() {
      gateCmd.text = t;
      gateLoaded = true;
    });
  }

  /// The page's tab (3.0.31, the owner: one long page read like a web page): kept when another project is opened.
  String get section => model.prefs.projectSection;

  @override
  Widget build(BuildContext context) {
    ProjectItem? project;
    for (final p in model.projects) {
      if (p.name == name) project = p;
    }
    if (project == null) return _none(context);
    final st = model.snap.state(name);
    final mode = model.snap.mode(name);
    final Widget body = switch (section) {
      'work' => _workPage(project),
      'asks' => _asksPage(context),
      'reviewer' => _reviewerPage(context),
      'settings' => ProjectSettingsPage(model: model, project: project, onRemove: () => _confirmRemove(context)),
      _ => _generalPage(context, st, mode),
    };
    return Column(key: Key('page-of-$name'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _header(context, project, st),
      _sectionPicker(),
      Divider(height: 1, thickness: 1, color: Look.line(context)),
      Expanded(child: body),
    ]);
  }

  /// No project picked (or the picked one taken out).
  Widget _none(BuildContext context) => Center(
        key: const Key('no-project'),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.folder_outlined, size: 34, color: Look.secondary(context)),
          const SizedBox(height: 10),
          Text(L('Soldaki listeden bir proje seç.', 'Pick a project from the list on the left.'), style: TextStyle(color: Look.secondary(context))),
          const SizedBox(height: 10),
          MacButton(L('Proje ekle', 'Add a project'), key: const Key('no-project-add'), icon: 'plus', onPressed: () => model.showAddProject = true),
        ]),
      );

  // ---- the page's header and tabs

  Widget _header(BuildContext context, ProjectItem project, ProjectState st) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Dot(model.quotaColor(name), size: 12),
            const SizedBox(width: 10),
            // the name and its badge take the room, the button stays at the right edge
            Expanded(
              child: Row(children: [
                Flexible(
                  child: Text(shownName(name),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.title2, fontWeight: FontWeight.w700, color: Look.text(context))),
                ),
                const SizedBox(width: 10),
                StatusBadge(title: st.title, icon: st.icon, tone: st.tone),
              ]),
            ),
            const SizedBox(width: 10),
            MacButton(L("Reviewer'a yaz", 'Write to the reviewer'),
                key: Key('write-page-$name'), icon: 'bubble.left', onPressed: () => showMessagesSheet(context, model, name)),
          ]),
          const SizedBox(height: 8),
          // never a fixed height here (3.0.58, the owner: letswork's page slid up): at most three lines, it wraps
          Text(st.detail, key: const Key('project-detail'), maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: Look.secondary(context))),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: PrimaryActions(model: model, project: project, state: st)),
          // 3.0.127 (the owner, 28 Dec: the overview counted "1 uyarı" and no page said what it was): what waits on the
          // owner here, in words and with its buttons; its height has a ceiling (project_alerts.dart)
          ProjectAlerts(model: model, project: name, onSection: (v) => setState(() => model.prefs.projectSection = v)),
          if (model.snap.refused.contains(name)) ...[
            const SizedBox(height: 8),
            Text(refusedText, key: const Key('refused-note'), maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.caption, color: Look.orange(context))),
          ],
        ]),
      );

  Widget _sectionPicker() {
    final asks = model.asks.where((a) => a.project == name);
    final open = asks.where((a) => a.state == 'open' && !a.held).length;
    final queued = (model.work[name] ?? WorkInfo()).queued.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Seg<String>(
          keyPrefix: 'section',
          value: const ['general', 'work', 'asks', 'reviewer', 'settings'].contains(section) ? section : 'general',
          items: [
            ('general', L('Genel', 'General')),
            ('work', queued > 0 ? L('İşler ($queued)', 'Work ($queued)') : L('İşler', 'Work')),
            ('asks', open > 0 ? L('Sorular ($open)', 'Questions ($open)') : L('Sorular', 'Questions')),
            ('reviewer', L('Reviewer ve testler', 'Reviewer and tests')),
            ('settings', L('Ayarlar', 'Settings')),
          ],
          onPick: (v) => setState(() => model.prefs.projectSection = v),
        ),
      ),
    );
  }

  // ---- Genel

  Widget _generalPage(BuildContext context, ProjectState st, String mode) {
    final modes = <(String, String)>[
      ('headless', L('Arka planda', 'In the background')),
      // a session in a terminal needs one the app can open: macOS's Terminal, Windows Terminal through WSL; on a plain
      // Linux desktop there is none (flarmony session open says "start it by hand"), so it is offered only if set
      if (!Platform.isLinux || mode == 'interactive') ('interactive', L("Terminal'de", 'In Terminal')),
      ('off', L('Kapalı', 'Off')),
    ];
    return ColumnsPage(
      left: [
        if (ProjectSetupCard.shows(model, name)) ProjectSetupCard(model: model, project: name),
        Panel(L('Çalışma biçimi', 'How it runs'), info: modeInfo, children: [
          LabeledRow(
            label: L('Nasıl çalışsın', 'How it runs'),
            valueWidget: Seg<String>(keyPrefix: 'mode-$name', value: mode, items: modes, onPick: (v) => _requestMode(context, v, mode, st)),
          ),
          Text(modeExplanation(mode, agent: agent),
              style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
          if (mode == 'headless') ..._headlessRows(context) else if (mode == 'interactive') ..._interactiveRows(context),
        ]),
        Panel(L('Kullanım', 'Usage'), children: _usageRows(context)),
      ],
      right: [
        Panel(L('Son görev raporu', 'Last task report'), children: _reportRows(context)),
      ],
    );
  }

  /// A change that ends something running asks first; the rest happens at once.
  Future<void> _requestMode(BuildContext context, String next, String old, ProjectState st) async {
    if (next == old) return;
    final busy = st.code == 'working' || st.code == 'starting' || (model.snap.sessions[name]?.running ?? false);
    if (!busy) {
      await model.setMode(name, next);
      return;
    }
    final ok = await _ask(
      context,
      key: 'mode-confirm',
      title: L('Çalışma biçimi "${modeName(next)}" olsun mu?', 'Set how it runs to "${modeName(next)}"?'),
      message: modeChangeWarning(old, next),
      yes: L('Değiştir', 'Change'),
    );
    if (ok) await model.setMode(name, next);
  }

  static String modeChangeWarning(String old, String next) {
    if (old == 'interactive') {
      return L("Terminal'deki oturum ilk boş anında kapanır. Süren görev biter, yarıda kesilmez.", 'The session in Terminal closes at its first idle moment. The running task ends; it is not cut off.');
    }
    if (next == 'off') return L('Yeni görev başlamaz. Süren görev biter, yarıda kesilmez.', 'No new task starts. The running task ends; it is not cut off.');
    return L('Süren görev biter, yarıda kesilmez; sonraki görevler yeni biçimle başlar.', 'The running task ends, it is not cut off; the next tasks start the new way.');
  }

  /// Who does its tasks: Claude Code's own flags and share are shown only where it does (3.0.144).
  String get agent => model.snap.projSet[name]?.agent ?? 'claude';

  List<Widget> _headlessRows(BuildContext context) {
    final run = model.snap.runs[name] ?? const RunInfo();
    return [
      LabeledRow(
        label: L('Son çalışma', 'Last run'),
        valueWidget: Text(runLine(run),
            key: const Key('run-line'),
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: Fonts.body, color: run.state == 'ended' && run.detail != 'rc=0' ? Look.orange(context) : Look.secondary(context))),
      ),
      Wrap(spacing: 8, runSpacing: 8, children: [
        MacButton(L('Şimdi başlat', 'Start now'), key: Key('start-$name'), onPressed: run.state == 'running' ? null : () => model.runNow(name)),
        MacButton(L('Durdur…', 'Stop…'), key: Key('stop-$name'), onPressed: run.state != 'running' ? null : () => confirmStopRun(context, model, name)),
        MacButton(L('Çalışma kaydını aç', 'Open the run log'), key: Key('runlog-$name'), onPressed: run.log.isEmpty ? null : () => model.openLog(run.log)),
      ]),
      if (agent == 'claude') Disclosure(
        key: const Key('flags'),
        open: advanced,
        onToggle: (v) => setState(() => advanced = v),
        label: Text(L('Gelişmiş: Claude komut seçenekleri', 'Advanced: Claude command options'), style: TextStyle(fontSize: Fonts.body, color: Look.text(context))),
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: MacField(key: const Key('flags-field'), controller: flags, mono: true, hint: L('Claude komut seçenekleri', 'Claude command options'))),
              const SizedBox(width: 8),
              MacButton(L('Kaydet', 'Save'), key: const Key('flags-save'), onPressed: flagsLoaded ? () => model.saveArgs(name, flags.text) : null),
            ]),
            const SizedBox(height: 6),
            Text(
                L('Her arka plan çalışmasında claude -p\'ye eklenir. Varsayılan: --permission-mode auto --permission-prompts none',
                    'Added to claude -p in every background run. Default: --permission-mode auto --permission-prompts none'),
                style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
          ]),
        ),
      ),
    ];
  }

  List<Widget> _interactiveRows(BuildContext context) {
    final sess = model.snap.sessions[name] ?? const SessionInfo();
    return [
      LabeledRow(label: L('Terminal oturumu', 'Terminal session'), value: sessionLine(sess)),
      Wrap(spacing: 8, runSpacing: 8, children: [
        MacButton(L('Oturumu başlat', 'Start the session'), key: Key('session-start-$name'), onPressed: () => model.startExecutor(name)),
        MacButton(L('Oturumu yenile', 'Restart the session'),
            key: Key('session-restart-$name'),
            onPressed: !sess.running || sess.pending.isNotEmpty ? null : () => model.restartSession(name),
            help: L('İlk boş anında oturumu kapatır; aynı pencerede boş bağlamla yenisi açılır.', 'Closes the session at its first idle moment; a new one with an empty context opens in the same window.')),
      ]),
    ];
  }

  /// The project's tokens and its part of Claude's limits: the one place per project.
  List<Widget> _usageRows(BuildContext context) {
    final u = model.usage[name] ?? UsageInfo();
    final sh = model.snap.shares[name] ?? const ShareInfo();
    final c = u.context, at = u.contextAt;
    return [
      LabeledRow(
          label: 'Token',
          value: L('bugün ${fmtTok(u.today?.total ?? 0)} · 7 gün ${fmtTok(u.weekTotal)}', 'today ${fmtTok(u.today?.total ?? 0)} · 7 days ${fmtTok(u.weekTotal)}')),
      ..._totalRows(context),
      if (agent == 'claude') LabeledRow(
        labelWidget: titled(context, L('Claude limitinden payı', 'Its share of the Claude limit'), info: model.quotaInfoText),
        value: quotaCardText(model.quota, name)?.replaceAll('Limit: ', '') ?? L('bu pencerede kullanım yok', 'no use in this window'),
      ),
      if (c != null && at != null)
        LabeledRow(
            label: L('Son oturumun bağlamı', "Last session's context"),
            value: L('${fmtTok(c)} · ${fmtDur(nowEpoch() - at)} önce', '${fmtTok(c)} · ${fmtDur(nowEpoch() - at)} ago')),
      if (agent == 'claude') LabeledRow(
        labelWidget: titled(context, L('Haftalık pay sınırı', 'Weekly share limit'), info: shareInfo),
        valueWidget: PopUp<int>(
          key: Key('share-$name'),
          value: sh.target ?? 0,
          items: [for (final n in const [0, 10, 20, 30, 40, 50]) (n, n == 0 ? L('Sınır yok', 'No limit') : L('En fazla %$n', 'At most $n%'))],
          onChanged: (v) => model.setShare(name, v == 0 ? null : v),
        ),
      ),
    ];
  }

  /// What the project took in all (3.0.135, the owner, 30 Dec): Flarmony's time on it and the tokens, each with its parts
  /// right under it.
  List<Widget> _totalRows(BuildContext context) {
    final t = model.snap.totals[name];
    if (t == null) return const [];
    final none = L('henüz biten iş yok', 'nothing finished yet');
    return [
      _withParts(
        context,
        LabeledRow(
            labelWidget: titled(context, L('Toplam çalışma süresi', 'Time worked in all'), info: totalsInfo(t.since)),
            value: t.seconds == 0 ? none : fmtDur(t.seconds)),
        [
          if (t.seconds > 0) ...[
            L('görevler ${fmtDur(t.task)}', 'tasks ${fmtDur(t.task)}'),
            L('reviewer ${fmtDur(t.review)}', 'reviewer ${fmtDur(t.review)}'),
            if (t.test > 0) L('testler ${fmtDur(t.test)}', 'tests ${fmtDur(t.test)}'),
          ],
        ],
      ),
      _withParts(
        context,
        LabeledRow(label: L('Toplam token', 'Tokens in all'), value: t.tokens == 0 ? none : fmtTok(t.tokens)),
        [
          if (t.tokens > 0) ...[
            L('yeni girdi ${fmtTok(t.input)}', 'new input ${fmtTok(t.input)}'),
            L('önbellekten ${fmtTok(t.cacheRead)}', 'from the cache ${fmtTok(t.cacheRead)}'),
            L('çıktı ${fmtTok(t.output)}', 'output ${fmtTok(t.output)}'),
          ],
          if (t.unread > 0) L("${t.unread} çalışmanın token'ı okunamadı", 'the tokens of ${t.unread} runs could not be read'),
        ],
      ),
    ];
  }

  Widget _withParts(BuildContext context, Widget row, List<String> parts) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        row,
        if (parts.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(parts.join(' · '), textAlign: TextAlign.right, style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
        ],
      ]);

  List<Widget> _reportRows(BuildContext context) {
    final p = model.progress[name];
    if (p == null || p.file.isEmpty || p.file == '-') {
      return [Text(L('Henüz görev raporu yok.', 'No task report yet.'), style: TextStyle(color: Look.secondary(context)))];
    }
    final status = reportStatusOf(p, model.snap.state(name));
    return [
      Column(key: const Key('report'), crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(p.title, style: TextStyle(fontSize: Fonts.body, fontWeight: FontWeight.w700, color: Look.text(context))),
        const SizedBox(height: 4),
        Text(L('$status · ${fmtDur(p.age)} önce · ${p.file}', '$status · ${fmtDur(p.age)} ago · ${p.file}'),
            style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
        for (final l in p.lines) ...[
          const SizedBox(height: 4),
          SelectableText(l, style: TextStyle(fontSize: Fonts.caption, fontFamily: 'monospace', color: Look.text(context))),
        ],
      ]),
      Align(alignment: Alignment.centerLeft, child: MacButton(L('Raporu aç', 'Open the report'), key: Key('report-open-$name'), onPressed: () => model.openReport(name))),
    ];
  }

  static String runLine(RunInfo r) => switch (r.state) {
        'running' => L('sürüyor · ${fmtDur(r.age)}', 'running · ${fmtDur(r.age)}'),
        'ended' => L('${fmtDur(r.age)} önce ${runResult(r.detail)}', '${runResult(r.detail)} ${fmtDur(r.age)} ago'),
        _ => L('henüz yok; hazır bir görev olunca 2 dakika içinde başlar', 'none yet; it starts within 2 minutes once a task is ready'),
      };

  static String sessionLine(SessionInfo s) {
    if (!s.running) return L('açık değil', 'not open');
    var t = L('açık · ${fmtDur(s.age)}', 'open · ${fmtDur(s.age)}');
    if (s.pending == 'restart') t += L(' · ilk boş anında yenilenecek', ' · restarts at its first idle moment');
    if (s.pending == 'stop') t += L(' · ilk boş anında kapanacak', ' · closes at its first idle moment');
    if (!s.ours) t += L(' · eski yolla açılmış: yenileyince yeni pencere açılır', ' · opened the old way: restarting opens a new window');
    return t;
  }

  // ---- İşler

  Widget _workPage(ProjectItem project) => SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Panel(L('İşler', 'Work'), info: workInfo, children: [
          WorkRows(model: model, project: project, view: work, changed: () => setState(() {}), onRevert: (t) => _confirmRevert(context, t)),
        ]),
      );

  Future<void> _confirmRevert(BuildContext context, TaskCost t) async {
    final txt = model.work[name]?.done[t.task];
    final n = taskName(brief: txt?.brief ?? '', title: txt?.title ?? '', id: t.task);
    final shown = n == t.task ? '' : (n.length > 90 ? '${n.substring(0, 89)}…' : n);
    final ok = await _ask(
      context,
      key: 'revert-confirm',
      title: L('${t.task} geri alınsın mı?\n$shown', 'Revert ${t.task}?\n$shown'),
      message: L(
          "Reviewer, bu görevin commit'lerini (${t.from}..${t.to}) git revert ile geri alan bir görev yazar; geçmiş silinmez. Sonra gelen bir iş bunlara dayanıyorsa önce sana sorar.",
          "The reviewer writes a task that reverts this task's commits (${t.from}..${t.to}) with git revert; history is not deleted. If later work depends on them, it asks you first."),
      yes: L("Reviewer'dan geri almasını iste", 'Ask the reviewer to revert it'),
    );
    if (ok) await model.revert(name, t.task, from: t.from, to: t.to);
  }

  // ---- Sorular

  /// This project's questions on its own page (3.0.31): the open ones, the ones that come later, the answered.
  Widget _asksPage(BuildContext context) {
    final list = model.asks.where((a) => a.project == name).toList();
    final open = list.where((a) => a.state == 'open' && !a.held).toList();
    final held = list.where((a) => a.held).toList();
    final replied = list.where((a) => a.state == 'replied').toList();
    final head = TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(context));
    final parts = <Widget>[
      if (open.isEmpty) Text(L('${shownName(name)} projesinde açık soru yok.', 'No open question in ${shownName(name)}.'), style: TextStyle(color: Look.secondary(context))),
      for (final a in open) AskCard(key: ValueKey('ask-${a.id}'), model: model, ask: a),
      if (held.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
              L('Sonra gelecek (${held.length}): soru saatini bekliyor; istersen şimdi cevaplayabilirsin',
                  'Coming later (${held.length}): waiting for the question time; you can answer them now if you like'),
              style: head),
        ),
        for (final a in held) HeldAskRow(model: model, ask: a),
      ],
      if (replied.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(L('Cevaplanan sorular, işlenmeyi bekliyor (${replied.length})', 'Answered, waiting to be handled (${replied.length})'), style: head),
        ),
        for (final a in replied) AskCard(key: ValueKey('ask-${a.id}'), model: model, ask: a),
      ],
    ];
    return SingleChildScrollView(
      key: const Key('project-asks'),
      padding: const EdgeInsets.all(22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < parts.length; i++) ...[if (i > 0) const SizedBox(height: 14), parts[i]],
      ]),
    );
  }

  // ---- Reviewer ve testler

  Widget _reviewerPage(BuildContext context) => ColumnsPage(
        left: [Panel('Reviewer', info: reviewerInfo, children: _reviewerRows(context))],
        right: [Panel(L('Testler', 'Tests'), info: gateInfo, children: _gateRows(context))],
      );

  List<Widget> _reviewerRows(BuildContext context) {
    final r = model.stats.reviewers[name] ?? const ReviewerStats();
    final o = model.stats.outcomes[name] ?? const OutcomeStats();
    final a = model.stats.asks[name] ?? AskFlow();
    final Widget accepted;
    if (o.accepted + o.rejected == 0) {
      accepted = Text(
          o.done7 > 0 ? L('${o.done7} görev bitti; reviewer henüz bir karar bildirmedi', '${o.done7} tasks done; the reviewer has not given a decision yet') : L('Henüz görev yok', 'No task yet'),
          textAlign: TextAlign.right,
          style: TextStyle(fontSize: Fonts.body, color: Look.secondary(context)));
    } else {
      final rate = o.rate;
      accepted = Text(
          L('${o.done7} bitti · ${o.accepted} kabul · ${o.rejected} geri', '${o.done7} done · ${o.accepted} accepted · ${o.rejected} back') +
              (rate == null ? '' : L(' (%$rate kabul)', ' ($rate% accepted)')),
          textAlign: TextAlign.right,
          style: TextStyle(fontSize: Fonts.body, color: o.rejected > o.accepted ? Look.orange(context) : Look.text(context)));
    }
    return [
      LabeledRow(
          label: L('Son 24 saat', 'Last 24 hours'),
          value: L('${r.runs24} tur · ${r.empty24} boş · ${fmtDur(r.min24 * 60)}', '${r.runs24} runs · ${r.empty24} empty · ${fmtDur(r.min24 * 60)}')),
      LabeledRow(
          label: L('Son 7 gün', 'Last 7 days'),
          value: L('${r.runs7} tur · ${r.empty7} boş · ${fmtDur(r.min7 * 60)}', '${r.runs7} runs · ${r.empty7} empty · ${fmtDur(r.min7 * 60)}')),
      LabeledRow(label: L('Kabul (7 gün)', 'Accepted (7 days)'), valueWidget: accepted),
      LabeledRow(label: L('Sorular (7 gün)', 'Questions (7 days)'), value: askFlowText(a)),
    ];
  }

  List<Widget> _gateRows(BuildContext context) {
    final g = model.snap.gates[name] ?? const GateInfo();
    return [
      Row(children: [
        Expanded(
          child: MacField(
              key: const Key('gate-field'),
              controller: gateCmd,
              mono: true,
              hint: L('Her görevden sonra çalışacak komut (ör. flutter test)', 'Command to run after every task (e.g. flutter test)')),
        ),
        const SizedBox(width: 8),
        MacButton(L('Kaydet', 'Save'), key: const Key('gate-save'), onPressed: gateLoaded ? () => model.setGate(name, gateCmd.text) : null),
      ]),
      if (g.command.isNotEmpty)
        LabeledRow(
          label: L('Son sonuç', 'Last result'),
          valueWidget: Text(gateLine(g),
              key: const Key('gate-line'),
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: Fonts.body, color: g.result == 'fail' ? Look.red(context) : Look.secondary(context))),
        ),
    ];
  }

  static String gateLine(GateInfo g) {
    final t = g.task.isEmpty ? '' : '${g.task}: ';
    return switch (g.result) {
      'pass' => t + L('geçti', 'passed'),
      'fail' => t + L("geçmedi, sıra reviewer'ı bekliyor", 'failed, the queue waits for the reviewer'),
      'running' => t + L('çalışıyor', 'running'),
      'due' => t + L('sırada', 'queued'),
      'broken' => t + L('komut çalıştırılamadı (bulunamadı), sıra beklemedi', 'the command could not run (not found), the queue did not wait'),
      'timeout' => t + L('20 dakikada bitmedi, durduruldu', 'did not end in 20 minutes, stopped'),
      _ => L('henüz çalışmadı', 'not run yet'),
    };
  }

  // ---- Ayarlar: taking it out

  Future<void> _confirmRemove(BuildContext context) async {
    final ok = await _ask(
      context,
      key: 'remove-confirm',
      title: L("${shownName(name)} Flarmony'den kaldırılsın mı?", 'Remove ${shownName(name)} from Flarmony?'),
      message: L("Yalnız Flarmony'nin proje listesinden çıkar; proje klasörüne ve kurulum dosyalarına dokunulmaz.",
          "It only leaves Flarmony's project list; the project folder and the setup files are not touched."),
      yes: L('Kaldır', 'Remove'),
      destructive: true,
    );
    if (ok) await model.removeProject(name);
  }

  /// The Mac's confirmation: a title, what it means, the action and "Vazgeç".
  Future<bool> _ask(BuildContext context, {required String key, required String title, required String message, required String yes, bool destructive = false}) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        key: Key(key),
        title: Text(title, style: const TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600)),
        content: Text(message, style: const TextStyle(fontSize: Fonts.body)),
        actions: [
          MacButton(L('Vazgeç', 'Cancel'), key: Key('$key-no'), onPressed: () => Navigator.pop(c, false)),
          MacButton(yes, key: Key('$key-yes'), destructive: destructive, onPressed: () => Navigator.pop(c, true)),
        ],
      ),
    );
    return r == true;
  }
}
