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
                MacSwitch(value: prefs.notify, onChanged: (v) => _desktop(() => prefs.notify = v))),
            _row(context, L('Bilgisayar açılınca başlat', 'Start when I log in'),
                MacSwitch(value: prefs.startAtLogin, onChanged: (v) => _desktop(() => prefs.startAtLogin = v))),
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
