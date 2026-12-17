// The other pages, in the Mac's look (3.0.112): Olaylar, Denetim (its own page, the owner 30 Nov), Ayarlar. A project's
// own things (its state, its runs, its roles) are on its own page (project_page.dart), as on the Mac.
import 'dart:io';

import 'package:flutter/material.dart';

import 'cli.dart';
import 'look.dart';
import 'model.dart';
import 'records.dart';
import 'settings.dart';
import 'words.dart';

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
                    SizedBox(width: 92, child: Text(e.time, style: TextStyle(fontSize: 11.5, fontFamily: 'monospace', color: Look.dim(context)))),
                    SizedBox(
                      width: 110,
                      child: project == null
                          ? const SizedBox.shrink()
                          : Text(project, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: projectColor(names, project))),
                    ),
                    Expanded(child: Text(e.text, style: TextStyle(fontSize: 12, color: Look.text(context)))),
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
        'ok' => L('İdare eder', 'OK'),
        'bad' => L('Kötü', 'Bad'),
        _ => L('Puanlanmadı', 'Not rated'),
      };

  @override
  Widget build(BuildContext context) {
    final picks = model.brief.ratePicks;
    final names = model.projects.map((p) => p.name).toList();
    final on = model.roles.values.where((r) => r.auditor.isNotEmpty && r.auditor != 'off').length;
    return ListView(padding: const EdgeInsets.fromLTRB(22, 22, 22, 90), children: [
      PageHeader(L('Denetim', 'Audit'), subtitle: L('$on projede denetim açık', 'Audit on in $on projects')),
      FlCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle(L('Son 7 günde seçilenler', 'Picked in the last 7 days'),
              info: L("Her projenin denetçisi ve oranı projenin sayfasında, Ayarlar sekmesinde. Senin notun her zaman öne geçer.",
                  "Each project's auditor and share are on its page, in the Settings tab. Your rating always wins."),
              trailing: Text(L('${picks.length} görev', '${picks.length} tasks'), style: TextStyle(fontSize: 11.5, color: Look.dim(context)))),
          if (picks.isEmpty)
            Text(L('Son 7 günde denetime seçilmiş görev yok.', 'No task picked for the audit in the last 7 days.'),
                style: TextStyle(fontSize: 13, color: Look.dim(context))),
          for (final p in picks) ...[
            Divider(height: 18, color: Look.line(context)),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(p.project, style: TextStyle(fontSize: 13, color: projectColor(names, p.project))),
                    Text(p.task, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Look.blue)),
                    Pill('${p.by.isEmpty ? '' : '${p.by == 'owner' ? L('Sen', 'You') : motorName(p.by)}: '}${_label(p.rating)}',
                        color: p.rating == 'bad' ? Look.red : (p.rating.isEmpty ? Look.dim(context) : Look.amber),
                        background: p.rating == 'bad' ? Look.redSoft : Look.amberSoft),
                    if (p.auditor.isNotEmpty) Text(L('Denetçi: ${motorName(p.auditor)}', 'Auditor: ${motorName(p.auditor)}'), style: TextStyle(fontSize: 11.5, color: Look.dim(context))),
                  ]),
                  if (p.question.isNotEmpty)
                    Padding(padding: const EdgeInsets.only(top: 4), child: Text(p.question, style: TextStyle(fontSize: 12.5, color: Look.dim(context)))),
                ]),
              ),
              for (final r in const ['good', 'ok', 'bad'])
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: SmallButton(_label(r), key: Key('rate-${p.project}-${p.task}-$r'), onPressed: () => model.rate(p, r)),
                ),
            ]),
          ],
        ]),
      ),
    ]);
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.model, required this.settings, required this.onChanged});

  final Model model;
  final AppSettings settings;
  final void Function(AppSettings s) onChanged;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController distro = TextEditingController(text: widget.settings.distro);

  @override
  void dispose() {
    distro.dispose();
    super.dispose();
  }

  void _set(void Function(AppSettings s) f) {
    setState(() => f(widget.settings));
    widget.onChanged(widget.settings);
  }

  Widget _row(BuildContext context, String label, Widget control) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 13, color: Look.text(context)))),
          control,
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final m = widget.model;
    return ListView(padding: const EdgeInsets.fromLTRB(22, 22, 22, 90), children: [
      PageHeader(L('Ayarlar', 'Settings'),
          subtitle: L("Bütün Flarmony için geçerli olanlar. Her projenin kendi ayarları o projenin sayfasında, Ayarlar sekmesinde.",
              "What holds for all of Flarmony. Each project's own settings are on its page, in the Settings tab.")),
      FlCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle(L('Uygulama', 'App')),
          _row(
              context,
              L('Dil', 'Language'),
              Seg<String>(
                keyPrefix: 'lang',
                value: s.lang,
                items: [('owner', L('Sahibin dili', "The owner's")), ('tr', 'Türkçe'), ('en', 'English')],
                onPick: (v) => _set((x) => x.lang = v),
              )),
          _row(
              context,
              L('Görünüm', 'Look'),
              Seg<String>(
                keyPrefix: 'look',
                value: s.look,
                items: [('auto', L('Otomatik', 'Automatic')), ('light', L('Açık', 'Light')), ('dark', L('Koyu', 'Dark'))],
                onPick: (v) => _set((x) => x.look = v),
              )),
          _row(context, L('Yeni soru gelince bildirim', 'A notification when a question comes in'),
              Switch(value: s.notify, onChanged: (v) => _set((x) => x.notify = v))),
          _row(context, L('Bilgisayar açılınca başlat', 'Start when I log in'),
              Switch(value: s.startAtLogin, onChanged: (v) => _set((x) => x.startAtLogin = v))),
          if (Platform.isWindows)
            _row(
                context,
                L('WSL dağıtımı', 'WSL distribution'),
                SizedBox(
                  width: 200,
                  child: TextField(
                    controller: distro,
                    decoration: InputDecoration(isDense: true, hintText: L('boş: varsayılan', 'empty: the default')),
                    onSubmitted: (v) => _set((x) => x.distro = v.trim()),
                  ),
                )),
        ]),
      ),
      if (m.motors.isNotEmpty) ...[
        const SizedBox(height: 14),
        FlCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CardTitle(L('Yapay zekâ araçları', 'AI tools')),
            for (final mo in m.motors)
              Padding(
                key: Key('motor-${mo.name}'),
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(motorIcon(mo), size: 18, color: motorTone(mo)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text(mo.label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Look.text(context))),
                        const Spacer(),
                        Text(motorState(mo), style: TextStyle(fontSize: 12.5, color: Look.dim(context))),
                      ]),
                      Text(motorUseText(mo), style: TextStyle(fontSize: 11.5, color: Look.dim(context))),
                      Text(motorCanText(mo), style: TextStyle(fontSize: 11.5, color: Look.dim(context))),
                    ]),
                  ),
                ]),
              ),
            Text(
                L("Hangi projede görevleri, reviewer'ı, ikinci görüşü ve denetimi hangi aracın yapacağı projenin sayfasında, Ayarlar sekmesinde seçilir.",
                    "Which tool does a project's tasks, reviewer, second opinion and audit is chosen on its page, in the Settings tab."),
                style: TextStyle(fontSize: 11.5, color: Look.dim(context))),
          ]),
        ),
      ],
      const SizedBox(height: 14),
      FlCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const CardTitle('Flarmony'),
          _row(context, L('Sürüm', 'Version'), Text(m.version.isEmpty ? '–' : m.version, style: TextStyle(fontSize: 12.5, color: Look.dim(context)))),
        ]),
      ),
    ]);
  }
}

/// A tool's icon in the list: a tick where it is ready, a dash where nothing here needs it, a warning where something
/// here needs it and it is missing or logged out (3.0.112: a tool that was not installed and not needed had a tick).
IconData motorIcon(Motor m) => !m.installed && !m.inUse ? Icons.remove_circle_outline : (m.ok ? Icons.check_circle_outline : Icons.warning_amber_rounded);
Color motorTone(Motor m) => !m.installed && !m.inUse ? Look.grey : (m.ok ? Look.green : Look.orange);

String motorName(String m) => switch (m) {
      'claude' => 'Claude Code',
      'codex' => 'Codex',
      'agy' => 'Antigravity CLI',
      'owner' => L('Sen', 'You'),
      'off' => L('Kapalı', 'Off'),
      _ => m,
    };

String motorState(Motor m) => switch (m.login) {
      'in' => L('giriş yapılmış', 'logged in'),
      'out' => L('giriş yapılmamış', 'not logged in'),
      'missing' => L('kurulu değil', 'not installed'),
      _ => m.command.isEmpty ? L('kurulu değil', 'not installed') : L('girişi okunamadı', 'its login could not be read'),
    };

String roleWord(String r) => switch (r) {
      'executor' => L('görevler', 'tasks'),
      'reviewer' => 'reviewer',
      'second' || 'second-opinion' => L('ikinci görüş', 'second opinion'),
      'auditor' => L('denetim', 'audit'),
      'appraisal' => L('puanlama', 'appraisal'),
      _ => r,
    };

/// What the tool does here now (3.0.99): "6 projede görevler, 6 projede reviewer".
String motorUseText(Motor m) {
  if (!m.installed) return L('Bu makinede kurulu değil.', 'Not installed on this machine.');
  final parts = [
    for (final r in ['executor', 'reviewer', 'second', 'auditor', 'appraisal'])
      if ((m.uses[r] ?? 0) > 0) L('${m.uses[r]} projede ${roleWord(r)}', '${roleWord(r)} in ${m.uses[r]} projects'),
  ];
  return parts.isEmpty ? L('Şu an hiçbir işte kullanılmıyor.', 'Not used for anything now.') : '${L('Şu an: ', 'Now: ')}${parts.join(', ')}.';
}

/// What the tool can do, and whether Flarmony checks its steps before they run.
String motorCanText(Motor m) {
  final can = [for (final r in ['executor', 'reviewer', 'second-opinion', 'auditor', 'appraisal']) if (m.can(r)) roleWord(r)];
  final check = m.guarded
      ? L('Flarmony her adımını önceden kontrol eder.', 'Flarmony checks each of its steps before it runs.')
      : m.name == 'agy'
          ? L('Flarmony\'nin kontrolü bu sürümde doğrulanmadı.', "Flarmony's check is not proven on this version.")
          : L('Flarmony adımlarını önceden kontrol edemez; yalnız kendi sandbox\'ı var.', 'Flarmony cannot check its steps before they run; it has only its own sandbox.');
  return '${L('Yapabildikleri: ', 'Can do: ')}${can.join(', ')}${m.can('reviewer') ? '' : L(' (reviewer olamaz)', ' (cannot review)')}. $check';
}

/// A project's roles (M5; 3.0.99, the owner 6 Dec 16:54: "why must Codex be the auditor … maybe a user wants to develop
/// with Codex and audit with Claude Code"): who does its tasks, who reviews them (a tool other than Claude only with its
/// reviewer on this machine), who gives a second opinion on its risky tasks, who audits it and at what share. Every
/// role offers every tool found here that can take it; one whose steps Flarmony cannot check asks first.
class RolesRow extends StatelessWidget {
  const RolesRow({super.key, required this.model, required this.project, required this.roles});

  final Model model;
  final String project;
  final Roles roles;

  List<String> _offered(String role, String current) {
    final l = [for (final m in model.motors) if (m.can(role) && (m.installed || m.name == current)) m.name];
    if (l.isEmpty && role != 'second-opinion' && role != 'auditor') l.add('claude');
    if (current.isNotEmpty && current != 'off' && current != 'owner' && !l.contains(current)) l.add(current);
    return l;
  }

  Motor? _motor(String name) {
    for (final m in model.motors) {
      if (m.name == name) return m;
    }
    return null;
  }

  Widget _pick(String key, String label, String value, List<String>? options, void Function(String) set,
      {String Function(String)? name}) {
    final n = name ?? motorName;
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
  Future<void> _choose(BuildContext context, String role, String m, Future<CliResult> Function(String) set) async {
    final info = _motor(m);
    if (info != null && !info.guarded && m != 'agy') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(role == 'executor'
              ? L('$project görevlerini ${motorName(m)} yapsın mı?', "Let ${motorName(m)} do $project's tasks?")
              : L('$project reviewer\'ını ${motorName(m)} yapsın mı?', 'Let ${motorName(m)} review $project?')),
          content: Text(L(
              'Flarmony ${motorName(m)} aracının adımlarını önceden kontrol edemez: korunan dosyalar bir adımdan önce durdurulmaz. Onu bu projeye ve Flarmony\'nin durum klasörüne yalnız kendi sandbox\'ı sınırlar. Bu projenin klasöründe production verisi varsa seçme.',
              "Flarmony cannot check ${motorName(m)}'s steps before they run: protected files are not stopped before a step. Only its own sandbox keeps it to this project and Flarmony's state folder. Do not choose it if this project's folder holds production data.")),
          actions: [
            TextButton(key: const Key('role-cancel'), onPressed: () => Navigator.pop(c, false), child: Text(L('Vazgeç', 'Cancel'))),
            FilledButton(key: const Key('role-confirm'), onPressed: () => Navigator.pop(c, true), child: Text(L('${motorName(m)} olsun', 'Use ${motorName(m)}'))),
          ],
        ),
      );
      if (ok != true) return;
    }
    await set(m);
  }

  @override
  Widget build(BuildContext context) {
    final b = model.brief;
    final orange = TextStyle(color: Colors.orange.shade800);
    final reviewerHere = roles.runner == 'local';
    final auditor = roles.auditor.isEmpty ? 'off' : roles.auditor;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(spacing: 16, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        _pick('executor-$project', L('Görevler', 'Tasks'), roles.executor, _offered('executor', roles.executor),
            (v) => _choose(context, 'executor', v, (m) => model.setExecutor(project, m))),
        _pick('reviewer-$project', L('Reviewer', 'Reviewer'), roles.reviewer,
            reviewerHere ? _offered('reviewer', roles.reviewer) : null,
            (v) => _choose(context, 'reviewer', v, (m) => model.setReviewer(project, m))),
        _pick('second-$project', L('İkinci görüş', 'Second opinion'), roles.second,
            ['off', ..._offered('second-opinion', roles.second)], (v) => model.setSecond(project, v)),
        _pick('auditor-$project', L('Denetçi', 'Auditor'), auditor, ['off', 'owner', ..._offered('auditor', auditor)],
            (v) => model.setAuditor(project, v)),
        if (auditor != 'off')
          _pick('audit-$project', L('Oran', 'Share'), '${roles.pct ?? 5}', const ['1', '2', '5', '10', '20', '50', '100'],
              (v) => model.setAuditPct(project, int.parse(v)), name: (v) => '%$v'),
        if (roles.executor == 'codex' || roles.reviewer == 'codex')
          Text(L('Flarmony Codex\'in adımlarını önceden kontrol edemez', "Flarmony cannot check Codex's steps before they run"), style: orange),
        if ((roles.executor == 'agy' || roles.second == 'agy' || auditor == 'agy') && b.agy != 'ready')
          Text(L('Flarmony\'nin Antigravity kontrolü burada doğrulanmadı: üzerinde iş başlamaz', "Flarmony's check of Antigravity is not proven here: no work starts on it"),
              style: orange),
        if (auditor == roles.executor)
          Text(L('Görevleri yapan araç kendi işini denetliyor: dışarıdan bir bakış değil', 'The tool that does the tasks audits them: no outside look'), style: orange),
      ]),
    );
  }
}
