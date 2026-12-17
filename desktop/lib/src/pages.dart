// The other pages as 3.0.112 drew them, on 3.0.115's model (PLAN-FLUTTER: D2a the timeline, D2b events, audit and
// settings as the Mac app draws them): Zaman çizgisi (its place, until D2a), Olaylar, Denetim (its own page, the owner
// 30 Nov), Ayarlar. A project's own things (its state, its runs, its roles) are on its own page (project_page.dart).
import 'dart:io';

import 'package:flutter/material.dart';

import 'icons.dart';
import 'look.dart';
import 'model.dart';
import 'records.dart';
import 'words.dart';

/// The timeline's place in the sidebar; the chart comes in D2a (3.0.118).
class TimelinePage extends StatelessWidget {
  const TimelinePage({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(22, 22, 22, 90), children: [
        PageHeader(L('Zaman çizgisi', 'Timeline')),
        FlCard(
          key: const Key('timeline-later'),
          child: Text(L('Zaman çizgisinin çizimi bu uygulamaya sıradaki sürümlerde gelir; o zamana kadar Olaylar sayfası ne olduğunu sırasıyla gösterir.',
              'The timeline chart comes to this app in the next releases; until then the Events page shows what happened, in order.')),
        ),
      ]);
}

class EventsPage extends StatelessWidget {
  const EventsPage({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) {
    final names = model.projects.map((p) => p.name).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 4),
        child: PageHeader(L('Olaylar', 'Events'), subtitle: L("Flarmony'nin kaydı, en yenisi üstte.", "Flarmony's log, the newest on top.")),
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
          child: Container(
            decoration: BoxDecoration(color: Look.card(context), borderRadius: kRadius, border: Border.all(color: Look.line(context))),
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 6),
              itemCount: model.events.length,
              itemBuilder: (c, i) {
                final e = model.events[i];
                String? project;
                for (final n in names) {
                  if (e.text.contains('project=$n') || e.text.startsWith('$n:') || e.text.contains(' $n ')) project = n;
                }
                return Container(
                  color: i.isEven ? null : Look.field(context),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(
                        width: 92,
                        child: Text(e.time,
                            style: TextStyle(fontSize: Fonts.subheadline, fontFamily: 'monospace', color: Look.secondary(context)))),
                    SizedBox(
                      width: 110,
                      child: project == null
                          ? const SizedBox.shrink()
                          : Text(project,
                              overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.subheadline, color: model.quotaColor(project))),
                    ),
                    Expanded(child: Text(e.text, style: TextStyle(fontSize: Fonts.callout, color: Look.text(context)))),
                  ]),
                );
              },
            ),
          ),
        ),
      ),
    ]);
  }
}

/// The audit: tasks picked in the last 7 days, rated good, ok or bad; the owner's rating always wins.
class AuditPage extends StatelessWidget {
  const AuditPage({super.key, required this.model});

  final Model model;

  String _label(String r) => switch (r) {
        'good' => L('İyi', 'Good'),
        'ok' => L('İdare eder', 'Okay'),
        'bad' => L('Kötü', 'Bad'),
        _ => L('Puanlanmadı', 'Not rated'),
      };

  @override
  Widget build(BuildContext context) {
    final picks = model.snap.ratePicks;
    final on = model.snap.projSet.values.where((r) => r.auditor.isNotEmpty && r.auditor != 'off').length;
    return ListView(padding: const EdgeInsets.fromLTRB(22, 22, 22, 90), children: [
      PageHeader(L('Denetim', 'Audit'), subtitle: L('$on projede denetim açık', 'Audit on in $on projects')),
      FlCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle(L('Son 7 günde seçilenler', 'Picked in the last 7 days'),
              info: spotCheckInfo,
              trailing: Text(L('${picks.length} görev', '${picks.length} tasks'),
                  style: TextStyle(fontSize: Fonts.subheadline, color: Look.secondary(context)))),
          if (picks.isEmpty)
            Text(
                L("Son 7 günde denetime seçilmiş görev yok. Reviewer'ın kabul ettiği görevler, denetçisi olan projelerde oranına göre seçilir.",
                    "No task picked for the audit in the last 7 days. In projects with an auditor, accepted tasks are picked at that project's share."),
                style: TextStyle(color: Look.secondary(context))),
          for (final p in picks) ...[
            Divider(height: 18, color: Look.line(context)),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(p.project, style: TextStyle(color: model.quotaColor(p.project))),
                    Text(p.task, style: TextStyle(fontWeight: FontWeight.w600, color: Look.blue(context))),
                    Pill('${p.by.isEmpty ? '' : '${isOwner(p.by) ? L('Sen', 'You') : motorLabel(p.by)}: '}${_label(p.rating)}',
                        color: p.rating == 'bad' ? Look.red(context) : (p.rating.isEmpty ? Look.secondary(context) : Look.amber),
                        background: p.rating == 'bad' ? toneAt(context, Tone.bad, 0.14) : Look.amberSoft),
                    if (p.auditor.isNotEmpty)
                      Text(L('Denetçi: ${auditorName(p.auditor)}', 'Auditor: ${auditorName(p.auditor)}'),
                          style: TextStyle(fontSize: Fonts.subheadline, color: Look.secondary(context))),
                  ]),
                  if (p.question.isNotEmpty)
                    Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(p.question, style: TextStyle(fontSize: Fonts.callout, color: Look.secondary(context)))),
                ]),
              ),
              for (final r in const ['good', 'ok', 'bad'])
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: SmallButton(_label(r), key: Key('rate-${p.project}-${p.task}-$r'), onPressed: () => model.rate(p.project, p.task, r)),
                ),
            ]),
          ],
        ]),
      ),
    ]);
  }
}

/// The settings page. Language and appearance as on the Mac (PLAN-FLUTTER karar 5: Türkçe or English, the owner's
/// language until one is picked); the desktop's own settings (a notification, a start at login, the WSL distribution)
/// only on Windows and Linux.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.model, this.onDesktopPrefs});

  final Model model;
  final VoidCallback? onDesktopPrefs;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController distro = TextEditingController(text: widget.model.prefs.distro);

  @override
  void dispose() {
    distro.dispose();
    super.dispose();
  }

  void _desktop(void Function() f) {
    setState(f);
    widget.onDesktopPrefs?.call();
  }

  Widget _row(BuildContext context, String label, Widget control) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: Look.text(context)))),
          control,
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final m = widget.model;
    final prefs = m.prefs;
    return ListView(padding: const EdgeInsets.fromLTRB(22, 22, 22, 90), children: [
      PageHeader(L('Ayarlar', 'Settings'),
          subtitle: L('Bütün Flarmony için geçerli olanlar. Her projenin kendi ayarları o projenin sayfasında, Ayarlar sekmesinde.',
              "What holds for the whole of Flarmony. Each project's own settings are on its page, under Settings.")),
      FlCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle(L('Uygulama', 'App')),
          _row(
              context,
              L('Dil', 'Language'),
              Seg<String>(
                keyPrefix: 'lang',
                value: Lang.english ? 'en' : 'tr',
                items: const [('tr', 'Türkçe'), ('en', 'English')],
                onPick: m.setLanguage,
              )),
          _row(
              context,
              L('Görünüm', 'Appearance'),
              Seg<String>(
                keyPrefix: 'look',
                value: m.appearance,
                items: [('system', L('Otomatik', 'Automatic')), ('light', L('Açık', 'Light')), ('dark', L('Koyu', 'Dark'))],
                onPick: m.setAppearance,
              )),
          Text(
              L("Dil yalnız uygulamanın kendi yazılarını değiştirir. Reviewer'ların soruları ve raporlar yazıldıkları dilde kalır.",
                  "The language changes only the app's own words. The reviewers' questions and the reports stay in the language they were written in."),
              style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
          if (!Platform.isMacOS) ...[
            _row(context, L('Yeni soru gelince bildirim', 'A notification when a question comes in'),
                Switch(value: prefs.notify, onChanged: (v) => _desktop(() => prefs.notify = v))),
            _row(context, L('Bilgisayar açılınca başlat', 'Start when I log in'),
                Switch(value: prefs.startAtLogin, onChanged: (v) => _desktop(() => prefs.startAtLogin = v))),
          ],
          if (Platform.isWindows)
            _row(
                context,
                L('WSL dağıtımı', 'WSL distribution'),
                SizedBox(
                  width: 200,
                  child: TextField(
                    controller: distro,
                    decoration: InputDecoration(isDense: true, hintText: L('boş: varsayılan', 'empty: the default')),
                    onSubmitted: (v) => _desktop(() => prefs.distro = v.trim()),
                  ),
                )),
        ]),
      ),
      if (m.snap.motors.isNotEmpty) ...[
        const SizedBox(height: 14),
        FlCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CardTitle(L('Yapay zekâ araçları', 'AI tools'), info: motorsInfo),
            for (final mo in m.snap.motors)
              Padding(
                key: Key('motor-${mo.name}'),
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(sf(motorIcon(mo)), size: 18, color: motorTone(context, mo)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text(mo.label, style: TextStyle(fontWeight: FontWeight.w600, color: Look.text(context))),
                        const Spacer(),
                        Text(mo.stateText, style: TextStyle(fontSize: Fonts.callout, color: Look.secondary(context))),
                      ]),
                      Text(motorUseText(mo), style: TextStyle(fontSize: Fonts.subheadline, color: Look.secondary(context))),
                      Text(motorCanText(mo), style: TextStyle(fontSize: Fonts.subheadline, color: Look.secondary(context))),
                    ]),
                  ),
                ]),
              ),
          ]),
        ),
      ],
      const SizedBox(height: 14),
      FlCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const CardTitle('Flarmony'),
          _row(context, L('Sürüm', 'Version'),
              Text(m.version.isEmpty ? '–' : m.version, style: TextStyle(fontSize: Fonts.callout, color: Look.secondary(context)))),
        ]),
      ),
    ]);
  }
}

/// A tool's icon in the list: a tick where it is ready, a dash where nothing here needs it, a warning where something
/// here needs it and it is missing or logged out (3.0.112: a tool that was not installed and not needed had a tick).
String motorIcon(MotorInfo m) =>
    !m.installed && !m.inUse ? 'minus.circle' : (m.ok ? 'checkmark.circle' : 'exclamationmark.triangle');
Color motorTone(BuildContext c, MotorInfo m) => !m.installed && !m.inUse ? Look.gray : (m.ok ? Look.green(c) : Look.orange(c));

/// A project's roles (M5; 3.0.99, the owner 6 Dec 16:54: "why must Codex be the auditor … maybe a user wants to develop
/// with Codex and audit with Claude Code"): who does its tasks, who reviews them (a tool other than Claude only with its
/// reviewer on this machine), who gives a second opinion on its risky tasks, who audits it and at what share. Every
/// role offers every tool found here that can take it; one whose steps Flarmony cannot check asks first.
class RolesRow extends StatelessWidget {
  const RolesRow({super.key, required this.model, required this.project, required this.roles});

  final Model model;
  final String project;
  final ProjSet roles;

  List<String> _offered(String role, String current) {
    final l = [for (final m in model.snap.motors) if (m.can(role) && (m.installed || m.name == current)) m.name];
    if (l.isEmpty && role != 'second-opinion' && role != 'auditor') l.add('claude');
    if (current.isNotEmpty && current != 'off' && current != 'owner' && !l.contains(current)) l.add(current);
    return l;
  }

  MotorInfo? _motor(String name) {
    for (final m in model.snap.motors) {
      if (m.name == name) return m;
    }
    return null;
  }

  Widget _pick(String key, String label, String value, List<String>? options, void Function(String) set, {String Function(String)? name}) {
    final n = name ?? motorLabel;
    if (options == null || options.length < 2 || !options.contains(value)) return Text('$label: ${n(value)}');
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text('$label: '),
      DropdownButton<String>(
        key: Key(key),
        value: value,
        items: [for (final o in options) DropdownMenuItem(value: o, child: Text(n(o)))],
        onChanged: (v) {
          if (v != null && v != value) set(v);
        },
      ),
    ]);
  }

  /// A tool with no check before a step (Codex) asks first, for the tasks and the reviewer.
  Future<void> _choose(BuildContext context, String role, String m, Future<void> Function(String) set) async {
    final info = _motor(m);
    if (info != null && !info.guarded && m != 'agy') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(role == 'executor'
              ? L('$project görevlerini ${motorLabel(m)} yapsın mı?', "Let ${motorLabel(m)} do $project's tasks?")
              : L('$project reviewer\'ını ${motorLabel(m)} yapsın mı?', 'Let ${motorLabel(m)} review $project?')),
          content: Text(L(
              'Flarmony ${motorLabel(m)} aracının adımlarını önceden kontrol edemez: korunan dosyalar bir adımdan önce durdurulmaz. Onu bu projeye ve Flarmony\'nin durum klasörüne yalnız kendi sandbox\'ı sınırlar. Bu projenin klasöründe production verisi varsa seçme.',
              "Flarmony cannot check ${motorLabel(m)}'s steps before they run: protected files are not stopped before a step. Only its own sandbox keeps it to this project and Flarmony's state folder. Do not choose it if this project's folder holds production data.")),
          actions: [
            TextButton(key: const Key('role-cancel'), onPressed: () => Navigator.pop(c, false), child: Text(L('Vazgeç', 'Cancel'))),
            FilledButton(
                key: const Key('role-confirm'), onPressed: () => Navigator.pop(c, true), child: Text(L('${motorLabel(m)} olsun', 'Use ${motorLabel(m)}'))),
          ],
        ),
      );
      if (ok != true) return;
    }
    await set(m);
  }

  @override
  Widget build(BuildContext context) {
    final orange = TextStyle(color: Look.orange(context));
    final reviewerHere = roles.runner == 'local';
    final auditor = roles.auditor.isEmpty ? 'off' : roles.auditor;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(spacing: 16, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        _pick('executor-$project', L('Görevler', 'Tasks'), roles.agent, _offered('executor', roles.agent),
            (v) => _choose(context, 'executor', v, (m) => model.setAgent(project, m))),
        _pick('reviewer-$project', L('Reviewer', 'Reviewer'), roles.reviewer, reviewerHere ? _offered('reviewer', roles.reviewer) : null,
            (v) => _choose(context, 'reviewer', v, (m) => model.setReviewerMotor(project, m))),
        _pick('second-$project', L('İkinci görüş', 'Second opinion'), roles.second, ['off', ..._offered('second-opinion', roles.second)],
            (v) => model.setSecond(project, v)),
        _pick('auditor-$project', L('Denetçi', 'Auditor'), auditor, ['off', 'owner', ..._offered('auditor', auditor)],
            (v) => model.setProjectAuditor(project, v)),
        if (auditor != 'off')
          _pick('audit-$project', L('Oran', 'Share'), '${roles.auditPct ?? 5}', const ['1', '2', '5', '10', '20', '50', '100'],
              (v) => model.setProjectAuditPct(project, int.parse(v)), name: (v) => '%$v'),
        if (roles.agent == 'codex' || roles.reviewer == 'codex')
          Text(L('Flarmony Codex\'in adımlarını önceden kontrol edemez', "Flarmony cannot check Codex's steps before they run"), style: orange),
        if ((roles.agent == 'agy' || roles.second == 'agy' || auditor == 'agy') && model.snap.agyState != 'ready')
          Text(L('Flarmony\'nin Antigravity kontrolü burada doğrulanmadı: üzerinde iş başlamaz', "Flarmony's check of Antigravity is not proven here: no work starts on it"),
              style: orange),
        if (auditor == roles.agent)
          Text(L('Görevleri yapan araç kendi işini denetliyor: dışarıdan bir bakış değil', 'The tool that does the tasks audits them: no outside look'),
              style: orange),
      ]),
    );
  }
}
