// The other pages: Projects, Events, the audit (its own page, the owner 30 Nov), Settings.
import 'dart:io';

import 'package:flutter/material.dart';

import 'cli.dart';
import 'model.dart';
import 'overview.dart';
import 'records.dart';
import 'settings.dart';
import 'words.dart';

Widget pageTitle(BuildContext c, String t) =>
    Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(t, style: Theme.of(c).textTheme.headlineSmall));

/// Each project: its state, its newest task report, whether it takes work (headless) or not (off).
class ProjectsPage extends StatelessWidget {
  const ProjectsPage({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) {
    final b = model.brief;
    return ListView(padding: const EdgeInsets.all(16), children: [
      pageTitle(context, L('Projeler', 'Projects')),
      for (final p in model.projects)
        Builder(builder: (context) {
          final st = b.states[p.name] ?? const ProjectState('', '', '');
          final pr = model.progress[p.name];
          final on = b.mode(p.name) != 'off';
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.circle, size: 12, color: OverviewPage.tone(context, st.code)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(p.name, style: Theme.of(context).textTheme.titleMedium)),
                  Text(on ? L('Çalışıyor', 'On') : L('Kapalı', 'Off')),
                  Switch(
                    key: Key('mode-${p.name}'),
                    value: on,
                    onChanged: (v) => model.setMode(p.name, v),
                  ),
                ]),
                Text('${st.title} — ${st.detail}'),
                if (p.path.isNotEmpty) Text(p.path, style: Theme.of(context).textTheme.bodySmall),
                if (model.roles[p.name] != null) RolesRow(model: model, project: p.name, roles: model.roles[p.name]!),
                if (pr != null && pr.title.isNotEmpty) ...[
                  const Divider(),
                  Text('${pr.title}${pr.status.isEmpty ? '' : ' · ${pr.status}'}'),
                  for (final l in pr.lines) Text('· $l', style: Theme.of(context).textTheme.bodySmall),
                ],
              ]),
            ),
          );
        }),
    ]);
  }
}

class EventsPage extends StatelessWidget {
  const EventsPage({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), child: pageTitle(context, L('Olaylar', 'Events'))),
      const Divider(height: 1),
      Expanded(
        child: ListView.builder(
          itemCount: model.events.length,
          itemBuilder: (c, i) {
            final e = model.events[i];
            return ListTile(dense: true, leading: Text(e.time), title: Text(e.text));
          },
        ),
      ),
    ]);
  }
}

/// The weekly audit: three accepted tasks a week, rated good, ok or bad; the owner's rating always wins.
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
    return ListView(padding: const EdgeInsets.all(16), children: [
      pageTitle(context, L('Denetim', 'Audit')),
      Text(L('Son 7 günde denetime seçilen görevler. Her projenin denetçisi ve oranı Projeler sayfasında, projenin kartında.',
          "The tasks picked for the audit in the last 7 days. Each project's auditor and share are on its card on the Projects page.")),
      const SizedBox(height: 8),
      if (picks.isEmpty) Text(L('Son 7 günde denetime seçilmiş görev yok.', 'No task picked for the audit in the last 7 days.')),
      for (final p in picks)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${p.project} · ${p.task}', style: Theme.of(context).textTheme.titleMedium),
              Text('${_label(p.rating)}${p.by.isEmpty ? '' : ' (${p.by == 'owner' ? L('sen', 'you') : motorName(p.by)})'} · ${p.state}'),
              if (p.question.isNotEmpty) Text(p.question),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final r in ['good', 'ok', 'bad'])
                  OutlinedButton(
                    key: Key('rate-${p.project}-${p.task}-$r'),
                    onPressed: () => model.rate(p, r),
                    child: Text(_label(r)),
                  ),
              ]),
            ]),
          ),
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

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    return ListView(padding: const EdgeInsets.all(16), children: [
      pageTitle(context, L('Ayarlar', 'Settings')),
      ListTile(
        title: Text(L('Dil', 'Language')),
        trailing: DropdownButton<String>(
          value: s.lang,
          items: [
            DropdownMenuItem(value: 'owner', child: Text(L('Sahibin dili', "The owner's language"))),
            const DropdownMenuItem(value: 'tr', child: Text('Türkçe')),
            const DropdownMenuItem(value: 'en', child: Text('English')),
          ],
          onChanged: (v) => _set((x) => x.lang = v ?? 'owner'),
        ),
      ),
      SwitchListTile(
        title: Text(L('Yeni soru gelince bildirim', 'A notification when a question comes in')),
        value: s.notify,
        onChanged: (v) => _set((x) => x.notify = v),
      ),
      SwitchListTile(
        title: Text(L('Bilgisayar açılınca başlat', 'Start when I log in')),
        value: s.startAtLogin,
        onChanged: (v) => _set((x) => x.startAtLogin = v),
      ),
      if (Platform.isWindows)
        ListTile(
          title: Text(L('WSL dağıtımı', 'WSL distribution')),
          subtitle: TextField(
            controller: distro,
            decoration: InputDecoration(hintText: L('boş: varsayılan (Ubuntu)', 'empty: the default (Ubuntu)')),
            onSubmitted: (v) => _set((x) => x.distro = v.trim()),
          ),
        ),
      if (widget.model.motors.isNotEmpty) ...[
        const Divider(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(L('Yapay zekâ araçları', 'AI tools'), style: Theme.of(context).textTheme.titleMedium),
        ),
        for (final m in widget.model.motors)
          ListTile(
            key: Key('motor-${m.name}'),
            title: Text(m.label),
            subtitle: Text('${motorState(m)}\n${motorUseText(m)}\n${motorCanText(m)}'),
            isThreeLine: true,
            trailing: Icon(m.ok ? Icons.check_circle_outline : Icons.warning_amber, color: m.ok ? null : Colors.orange),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
              L('Hangi projede görevleri, reviewer\'ı, ikinci görüşü ve denetimi hangi aracın yapacağı Projeler sayfasında, projenin kartında seçilir.',
                  "Which tool does a project's tasks, reviewer, second opinion and audit is chosen on its card on the Projects page."),
              style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
      const Divider(),
      ListTile(
        title: const Text('Flarmony'),
        subtitle: Text(widget.model.version.isEmpty ? '–' : widget.model.version),
      ),
    ]);
  }
}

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
