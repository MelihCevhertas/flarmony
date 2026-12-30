// The settings page (macapp/Sources/Settings.swift `SettingsTab`, Roles.swift `MotorsPanelRows`): what is set for the
// whole of Flarmony (3.0.31): the app's language and look, the AI tools found here, the pilot, the machine's check and
// the questions' hours, the app itself. Each project's own settings stay on its page (Ayarlar tab), its AI tools and
// its auditor too (3.0.99). The desktop's own settings (a notification, a start at login, the WSL distribution) only on
// Windows and Linux (PLAN-FLUTTER karar 5).
import 'dart:io';

import 'package:flutter/material.dart';

import 'look.dart';
import 'model.dart';
import 'overview.dart';
import 'records.dart';
import 'words.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.model, this.onDesktopPrefs});

  final Model model;
  final VoidCallback? onDesktopPrefs;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController distro = TextEditingController(text: widget.model.prefs.distro);

  Model get model => widget.model;

  @override
  void dispose() {
    distro.dispose();
    super.dispose();
  }

  void _desktop(void Function() f) {
    setState(f);
    widget.onDesktopPrefs?.call();
  }

  TextStyle _caption(BuildContext context) => TextStyle(fontSize: Fonts.caption, color: Look.secondary(context));

  @override
  Widget build(BuildContext context) {
    final m = model;
    final prefs = m.prefs;
    final root = m.host.root;
    final app = Panel(L('Uygulama', 'App'), children: [
      LabeledRow(
        label: L('Dil', 'Language'),
        valueWidget: Seg<String>(keyPrefix: 'lang', value: Lang.english ? 'en' : 'tr', items: const [('tr', 'Türkçe'), ('en', 'English')], onPick: m.setLanguage),
      ),
      LabeledRow(
        label: L('Görünüm', 'Appearance'),
        valueWidget: Seg<String>(
          keyPrefix: 'look',
          value: m.appearance,
          items: [('system', L('Otomatik', 'Automatic')), ('light', L('Açık', 'Light')), ('dark', L('Koyu', 'Dark'))],
          onPick: m.setAppearance,
        ),
      ),
      Text(
          L("Dil yalnız uygulamanın kendi yazılarını değiştirir. Reviewer'ların soruları ve raporlar yazıldıkları dilde kalır.",
              "The language changes only the app's own words. The reviewers' questions and the reports stay in the language they were written in."),
          style: _caption(context)),
      if (!Platform.isMacOS) ...[
        ToggleRow(
            label: L('Yeni soru gelince bildirim', 'A notification when a question comes in'),
            value: prefs.notify,
            switchKey: const Key('desktop-notify'),
            onChanged: (v) => _desktop(() => prefs.notify = v)),
        ToggleRow(
            label: L('Bilgisayar açılınca başlat', 'Start when I log in'),
            value: prefs.startAtLogin,
            switchKey: const Key('desktop-login'),
            onChanged: (v) => _desktop(() => prefs.startAtLogin = v)),
      ],
      if (Platform.isWindows)
        LabeledRow(
          label: L('WSL dağıtımı', 'WSL distribution'),
          valueWidget: SizedBox(
            width: 200,
            child: MacField(
              fieldKey: const Key('desktop-distro'),
              controller: distro,
              hint: L('boş: varsayılan', 'empty: the default'),
              onSubmitted: (v) => _desktop(() => prefs.distro = v.trim()),
            ),
          ),
        ),
    ]);
    // the AI tools here, their logins and what each does now (M5; 3.0.99: what it does, and that the choice is on each
    // project's page). No weekly auditor here (3.0.99, the owner 6 Dec 16:54): each project chooses its own
    // each project's priority, set here (3.0.131, the owner 30 Dec 2026: "her projenin önceliği ayrı ayrı
    // ayarlanabilsin", on this page): until then it was a column of projects.conf nobody could change from the app
    final prios = Panel(L('Proje öncelikleri', 'Project priorities'), info: prioInfo, children: [
      for (final p in m.projects)
        LabeledRow(
          key: Key('prio-row-${p.name}'),
          labelWidget: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Dot(m.quotaColor(p.name), size: 9),
              const SizedBox(width: 8),
              Flexible(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.body, color: Look.text(context)))),
            ]),
          ),
          valueWidget: Seg<String>(
            keyPrefix: 'prio-${p.name}',
            value: const {'1', '3'}.contains(p.prio) ? p.prio : '2',
            items: [('1', L('Öncelikli', 'Priority')), ('2', L('Normal', 'Normal')), ('3', L('Düşük', 'Low'))],
            onPick: (v) => m.setPrio(p.name, v),
          ),
        ),
      Text(
          L('Öncelikli proje ağır adım sırasında öne geçer ve "Yalnız öncelikli" ayarında da başlar; düşük olan sırada en sona kalır.',
              'A priority project goes ahead in the heavy step line and starts under "Priority only" too; a low one stays at the end of the line.'),
          style: _caption(context)),
    ]);
    final left = <Widget>[
      app,
      if (m.projects.isNotEmpty) prios,
      if (m.snap.motors.isNotEmpty) Panel(L('Yapay zekâ araçları', 'AI tools'), info: motorsInfo, children: motorsPanelRows(context, m)),
    ];
    final right = <Widget>[
      Panel('Pilot', info: pilotInfo, children: [PilotControls(model: m, switches: true)]),
      Panel(L('Mac kontrolü ve sorular', 'Mac check and questions'), children: [
        _dispatchRow(context),
        LabeledRow(label: L('Soru saatleri', 'Question times'), value: L('09:00 ve 18:00; yüksek riskliler hemen', '09:00 and 18:00; high-risk ones at once')),
        LabeledRow(
          label: L('Sabah hatırlatması', 'Morning reminder'),
          value: L("${m.snap.askHour.toString().padLeft(2, '0')}:00'dan sonra açık soru varsa", "after ${m.snap.askHour.toString().padLeft(2, '0')}:00 if a question is open"),
        ),
      ]),
      Panel('Flarmony', children: [
        LabeledRow(label: L('Sürüm', 'Version'), value: appVersionText()),
        if (!Platform.isMacOS && appBehindText(appBuildVersion, m.version, windows: Platform.isWindows) != null)
          Text(appBehindText(appBuildVersion, m.version, windows: Platform.isWindows)!,
              key: const Key('settings-app-behind'), style: TextStyle(fontSize: Fonts.callout, color: Look.orange(context))),
        LabeledRow(label: L('Klasör', 'Folder'), value: root.isEmpty ? '–' : root),
        Wrap(spacing: 8, runSpacing: 8, children: [
          MacButton(L('Kurulum rehberi', 'Setup guide'), key: const Key('settings-guide'), onPressed: () => m.showGuide = true),
          MacButton(L("README'yi aç", 'Open the README'), key: const Key('settings-readme'), onPressed: root.isEmpty ? null : () => m.reveal('$root/README.md')),
          MacButton(L('Klasörü göster', 'Show the folder'), key: const Key('settings-folder'), onPressed: root.isEmpty ? null : () => m.reveal(root)),
        ]),
      ]),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        key: const Key('settings-header'),
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
        child: PageHeader(L('Ayarlar', 'Settings'),
            subtitle: L('Bütün Flarmony için geçerli olanlar. Her projenin kendi ayarları o projenin sayfasında, Ayarlar sekmesinde.',
                "What holds for the whole of Flarmony. Each project's own settings are on its page, under Settings.")),
      ),
      Expanded(child: ColumnsPage(key: const Key('settings'), left: left, right: right)),
    ]);
  }

  /// "Mac kontrolü": not installed (Kur), an old install (Yeniden kur), or when it last looked.
  Widget _dispatchRow(BuildContext context) {
    final s = model.snap;
    final orange = TextStyle(fontSize: Fonts.body, color: Look.orange(context));
    final Widget value;
    if (!s.dispatchInstalled) {
      value = Row(mainAxisSize: MainAxisSize.min, children: [
        Text(L('Kurulu değil', 'Not installed'), style: orange),
        const SizedBox(width: 8),
        MacButton(L('Kur', 'Install'), key: const Key('dispatch-install'), onPressed: model.installDispatcher),
      ]);
    } else if (!s.dispatchCurrent) {
      value = Row(mainAxisSize: MainAxisSize.min, children: [
        Text(L('Eski kurulum', 'Old install'), style: orange),
        const SizedBox(width: 8),
        MacButton(L('Yeniden kur', 'Reinstall'), key: const Key('dispatch-install'), onPressed: model.installDispatcher),
      ]);
    } else {
      final a = s.dispatchAge;
      value = Text(a == null ? L('Kurulu', 'Installed') : L('${fmtDur(a)} önce baktı', 'looked ${fmtDur(a)} ago'),
          style: TextStyle(fontSize: Fonts.body, color: Look.secondary(context)));
    }
    return LabeledRow(key: const Key('dispatch-row'), label: L('Mac kontrolü', 'Mac check'), valueWidget: value);
  }
}

/// The settings page's list of the AI tools (Roles.swift `MotorsPanelRows`, 3.0.99): each with its login (orange when it
/// stops some work here), what it does now, what it can do.
List<Widget> motorsPanelRows(BuildContext context, Model model) => [
      for (final mo in model.snap.motors)
        LabeledRow(
          key: Key('motor-${mo.name}'),
          label: mo.label,
          valueWidget: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
            Text(mo.stateText, style: TextStyle(fontSize: Fonts.body, color: motorWarns(mo) ? Look.orange(context) : Look.secondary(context))),
            const SizedBox(height: 2),
            Text(motorUseText(mo), textAlign: TextAlign.right, style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
            const SizedBox(height: 2),
            Text(motorCanText(mo), textAlign: TextAlign.right, style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
          ]),
        ),
      Text(
          L("Hangi projede görevleri, reviewer'ı, ikinci görüşü ve denetimi hangi aracın yapacağı o projenin sayfasında, Ayarlar sekmesinde seçilir.",
              "Which tool does a project's tasks, reviewer, second opinion and audit is chosen on that project's page, under Settings."),
          style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
    ];

/// The tool's login is a warning where something here needs it and it is missing or logged out; a tool nothing here
/// needs is not (3.0.112: a tool that was not installed and not needed showed as ready; one not needed as a problem).
bool motorWarns(MotorInfo m) => !m.ok;

/// The release and the commit this app was built from (Settings.swift's appVersion, 3.0.35's stamp): given at build
/// time by desktop/build-macos.sh and by the CI's tag builds (--dart-define, 3.0.120); "?" in a build without them.
const appBuildVersion = String.fromEnvironment('FLARMONY_VERSION');
const appBuildCommit = String.fromEnvironment('FLARMONY_COMMIT');

String appVersionText([String version = appBuildVersion, String commit = appBuildCommit]) {
  final v = version.isEmpty ? '?' : version;
  return commit.isEmpty ? v : '$v ($commit)';
}

/// a < b as releases ("3.0.9" < "3.0.10"); a text that is not one is never older.
bool versionOlder(String a, String b) {
  final x = a.split('.').map(int.tryParse).toList(), y = b.split('.').map(int.tryParse).toList();
  if (x.contains(null) || y.contains(null)) return false;
  for (var i = 0; i < x.length || i < y.length; i++) {
    final p = i < x.length ? x[i]! : 0, q = i < y.length ? y[i]! : 0;
    if (p != q) return p < q;
  }
  return false;
}

/// Windows and Linux (3.0.124): this app is older than the Flarmony it shows (the core is updated in WSL, the app is
/// not: on macOS the dispatch rebuilds it). On Windows a new Flarmony-Setup.exe brings both; null when it is not older.
String? appBehindText(String app, String core, {required bool windows}) {
  if (app.isEmpty || core.isEmpty || !versionOlder(app, core)) return null;
  return windows
      ? L("Bu uygulama $app, Flarmony $core. Yeni uygulama Flarmony-Setup.exe ile gelir: GitHub'daki sürümlerden (Releases; bağlantısı README'de) indir ve çalıştır; Flarmony'yi de günceller, girişler ve projeler yerinde kalır. Windows sorarsa: Ek bilgi → Yine de çalıştır.",
          "This app is $app, Flarmony $core. The new app comes with Flarmony-Setup.exe: download it from the repository's GitHub Releases (the link is in the README) and run it; it updates Flarmony too, your logins and projects stay. If Windows asks: More info → Run anyway.")
      : L("Bu uygulama $app, Flarmony $core: uygulamayı desktop/'tan yeniden derle (desktop/README.md).",
          'This app is $app, Flarmony $core: build the app again from desktop/ (desktop/README.md).');
}
