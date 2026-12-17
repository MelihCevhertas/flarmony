// The window (macapp/Sources/Window.swift): the sidebar on the left (the logo, the six pages, the projects with their
// colour and state, "Ekle" above them, "Hepsini durdur", the guide and the settings at the foot), the page on the right,
// a question's notice and the toast at the bottom. The page changes only when the owner picks one (`Model.tab`); a
// question that comes in shows a notice over the page (the owner, 2 Dec 22:05).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'add_project.dart';
import 'cli.dart';
import 'guide.dart';
import 'icons.dart';
import 'look.dart';
import 'model.dart';
import 'overview.dart';
import 'pages.dart';
import 'project_page.dart';
import 'questions.dart';
import 'records.dart';
import 'words.dart';

class FlarmonyApp extends StatefulWidget {
  const FlarmonyApp({super.key, this.cli, this.model, this.autoStart = true, this.pickFolder, this.fontFamily, this.onDesktopPrefs});

  final Cli? cli;

  /// The model, when main.dart made it (the tray reads it too); else the app makes its own.
  final Model? model;
  final bool autoStart;

  /// The folder picker of "Ekle" (the tests give their own; else the system's).
  final FolderPicker? pickFolder;

  /// The tests' font (the drawings of test/shots_test.dart); null: the system's.
  final String? fontFamily;

  /// The settings page changed a setting of this machine's desktop (the WSL distribution, the start at login, the
  /// notification): main.dart's Desktop applies it.
  final VoidCallback? onDesktopPrefs;

  @override
  State<FlarmonyApp> createState() => _FlarmonyAppState();
}

class _FlarmonyAppState extends State<FlarmonyApp> {
  late final Model model = widget.model ?? Model(widget.cli ?? ProcessCli());

  @override
  void initState() {
    super.initState();
    if (widget.autoStart) model.start();
  }

  @override
  void dispose() {
    if (widget.model == null) model.dispose();
    super.dispose();
  }

  ThemeData _theme(Brightness b) {
    final dark = b == Brightness.dark;
    final text = dark ? const Color(0xD9FFFFFF) : const Color(0xD9000000);
    TextStyle s(double size, [FontWeight? w]) => TextStyle(fontSize: size, fontWeight: w, color: text, fontFamily: widget.fontFamily);
    return ThemeData(
      useMaterial3: true,
      brightness: b,
      fontFamily: widget.fontFamily,
      colorScheme: ColorScheme.fromSeed(seedColor: Look.amber, brightness: b, primary: Look.amber),
      scaffoldBackgroundColor: dark ? const Color(0xFF2B2B2B) : const Color(0xFFF4F4F4),
      canvasColor: dark ? const Color(0xFF2B2B2B) : const Color(0xFFF4F4F4),
      dividerColor: dark ? const Color(0x17FFFFFF) : const Color(0x17000000),
      visualDensity: VisualDensity.compact,
      // macOS's sizes: body 13, callout 12, headline 13 semibold
      textTheme: TextTheme(
        bodyLarge: s(Fonts.body),
        bodyMedium: s(Fonts.body),
        bodySmall: s(Fonts.caption),
        labelLarge: s(Fonts.body),
        labelMedium: s(Fonts.callout),
        labelSmall: s(Fonts.caption),
        titleMedium: s(Fonts.headline, FontWeight.w600),
        titleLarge: s(Fonts.title2, FontWeight.w700),
      ),
      tooltipTheme: const TooltipThemeData(waitDuration: Duration(milliseconds: 600)),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: model,
        builder: (context, _) => MaterialApp(
          title: 'Flarmony',
          debugShowCheckedModeBanner: false,
          theme: _theme(Brightness.light),
          darkTheme: _theme(Brightness.dark),
          themeMode: switch (model.appearance) { 'light' => ThemeMode.light, 'dark' => ThemeMode.dark, _ => ThemeMode.system },
          // the app's language (3.0.31): a change draws the whole window again, so every L() is read in the new one
          home: MainView(
              key: ValueKey('lang-${Lang.english}'), model: model, pickFolder: widget.pickFolder, onDesktopPrefs: widget.onDesktopPrefs),
        ),
      );
}

class MainView extends StatefulWidget {
  const MainView({super.key, required this.model, this.pickFolder, this.onDesktopPrefs});

  final Model model;
  final FolderPicker? pickFolder;
  final VoidCallback? onDesktopPrefs;

  @override
  State<MainView> createState() => MainViewState();
}

class MainViewState extends State<MainView> {
  Model get model => widget.model;
  bool _addOpen = false;
  bool _guideOpen = false;

  @override
  void initState() {
    super.initState();
    model.addListener(_sheets);
  }

  @override
  void dispose() {
    model.removeListener(_sheets);
    super.dispose();
  }

  /// The sheets (Swift's .sheet(isPresented:)): the add-project window and the setup guide.
  void _sheets() {
    if (model.showAddProject && !_addOpen) {
      _addOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final added = await showDialog<String>(
          context: context,
          builder: (c) => AddProjectDialog(model: model, pickFolder: widget.pickFolder),
        );
        _addOpen = false;
        model.showAddProject = false;
        if (added != null && added.isNotEmpty) model.openProject(added); // 3.0.42: no guide after adding
      });
    }
    if (model.showGuide && !_guideOpen) {
      _guideOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (c) => SetupGuide(model: model, project: model.selectedProject ?? (model.projects.isEmpty ? '' : model.projects.last.name)),
        );
        _guideOpen = false;
        model.showGuide = false;
      });
    }
  }

  void _refresh() {
    model.refresh();
    model.refreshUsage();
    if (model.tab == 4) model.loadTimeline();
  }

  /// ⌘1–⌘4 switch screens, ⌘, opens the settings, ⌘R reads everything again (Ctrl off macOS).
  Map<ShortcutActivator, VoidCallback> get _keys {
    final mac = Platform.isMacOS;
    SingleActivator k(LogicalKeyboardKey key) => SingleActivator(key, meta: mac, control: !mac);
    return {
      k(LogicalKeyboardKey.digit1): () => model.tab = 0,
      k(LogicalKeyboardKey.digit2): () => model.tab = 4,
      k(LogicalKeyboardKey.digit3): () => model.tab = 2,
      k(LogicalKeyboardKey.digit4): () => model.tab = 3,
      k(LogicalKeyboardKey.comma): () => model.tab = 5,
      k(LogicalKeyboardKey.keyR): _refresh,
    };
  }

  Widget _page() => switch (model.tab) {
        1 => ProjectPage(key: ValueKey('project-${model.selectedProject}'), model: model, project: model.selectedProject ?? ''),
        2 => QuestionsPage(model: model),
        3 => EventsPage(model: model),
        4 => TimelinePage(model: model),
        5 => SettingsPage(model: model, onDesktopPrefs: widget.onDesktopPrefs),
        6 => AuditPage(model: model),
        _ => OverviewPage(model: model),
      };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: model,
        builder: (context, _) => CallbackShortcuts(
          bindings: _keys,
          child: Focus(
            autofocus: true,
            child: Scaffold(
              backgroundColor: Look.page(context),
              body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Sidebar(model: model),
                Expanded(
                  child: Stack(children: [
                    Positioned.fill(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (!model.snap.ok && model.snap.error.isNotEmpty) ErrorBar(text: model.snap.error, onRetry: _refresh),
                        Expanded(child: _page()),
                      ]),
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 0,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        AskNoticeView(model: model),
                        if (model.askNotice != null && model.message.isNotEmpty) const SizedBox(height: 10),
                        ToastView(model: model),
                      ]),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// The floating box of the notice and the toast (SwiftUI's .regularMaterial with a soft shadow).
BoxDecoration _floating(BuildContext context, Color border) => BoxDecoration(
      color: Look.card(context),
      borderRadius: const BorderRadius.all(Radius.circular(12)),
      border: Border.all(color: border),
      boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 12, offset: Offset(0, 4))],
    );

/// A question waiting for the owner, over the open page (3.0.63, the owner 2 Dec 22:05: "Let a question come; the page
/// must not change"). It stays until the owner goes to the question, closes it, or the question is answered elsewhere.
class AskNoticeView extends StatelessWidget {
  const AskNoticeView({super.key, required this.model});

  final Model model;

  String title(AskNotice n) {
    if (n.qid.isNotEmpty) return L('Acil soru · ${n.project} ${n.qid}', 'Urgent question · ${n.project} ${n.qid}');
    if (n.urgent) return L('${n.count} yeni acil soru', '${n.count} new urgent questions');
    final c = model.openAskCount;
    return c == 1 ? L('1 açık soru seni bekliyor', '1 open question is waiting for you') : L('$c açık soru seni bekliyor', '$c open questions are waiting for you');
  }

  @override
  Widget build(BuildContext context) {
    final n = model.askNotice;
    if (n == null) return const SizedBox.shrink();
    AskItem? ask;
    for (final a in model.asks) {
      if (a.project == n.project && a.qid == n.qid) ask = a;
    }
    final q = ask?.question ?? '';
    return Center(
      child: Container(
        key: const Key('notice'),
        constraints: const BoxConstraints(maxWidth: 620),
        margin: EdgeInsets.only(bottom: model.message.isEmpty ? 18 : 0),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: _floating(context, n.urgent ? toneAt(context, Tone.bad, 0.5) : Look.line(context)),
        child: Row(children: [
          Icon(sf(n.urgent ? 'exclamationmark.bubble.fill' : 'questionmark.bubble.fill'),
              size: 20, color: n.urgent ? Look.red(context) : Look.amber),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title(n), style: TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(context))),
              if (q.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(q, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Look.secondary(context))),
                ),
            ]),
          ),
          const SizedBox(width: 8),
          MacButton(
            n.qid.isEmpty ? L('Sorulara git', 'Go to the questions') : L('Soruya git', 'Go to the question'),
            key: const Key('notice-go'),
            style: MacStyle.prominent,
            onPressed: () => n.qid.isEmpty ? model.openAsks() : model.openAsks(n.project, '${n.project}/${n.qid}'),
          ),
          const SizedBox(width: 4),
          Tooltip(
            message: L("Kapat (soru Sorular'da bekler)", 'Close (the question waits in Questions)'),
            child: IconButton(
              key: const Key('notice-close'),
              iconSize: 14,
              onPressed: () => model.askNotice = null,
              icon: Icon(sf('xmark'), color: Look.secondary(context)),
            ),
          ),
        ]),
      ),
    );
  }
}

class ToastView extends StatelessWidget {
  const ToastView({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) {
    if (model.message.isEmpty) return const SizedBox.shrink();
    return Center(
      child: Container(
        key: const Key('message'),
        constraints: const BoxConstraints(maxWidth: 560),
        margin: const EdgeInsets.only(bottom: 18),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: _floating(context, Look.line(context)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(sf(model.messageError ? 'exclamationmark.triangle.fill' : 'checkmark.circle.fill'),
                size: 16, color: model.messageError ? Look.orange(context) : Look.green(context)),
          ),
          const SizedBox(width: 10),
          Flexible(child: SelectableText(model.message, maxLines: 5, style: TextStyle(color: Look.text(context)))),
          const SizedBox(width: 6),
          Tooltip(
            message: L('Kapat', 'Close'),
            child: InkWell(
              onTap: model.clearMessage,
              child: Padding(padding: const EdgeInsets.all(2), child: Icon(sf('xmark'), size: 13, color: Look.secondary(context))),
            ),
          ),
        ]),
      ),
    );
  }
}

class Sidebar extends StatelessWidget {
  const Sidebar({super.key, required this.model});

  final Model model;

  Widget _item(BuildContext context, int tab, String icon, String label, {int badge = 0}) {
    final on = model.tab == tab;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: Material(
        color: on ? Look.selected(context) : Colors.transparent,
        borderRadius: const BorderRadius.all(Radius.circular(6)),
        child: InkWell(
          key: Key('page-$tab'),
          borderRadius: const BorderRadius.all(Radius.circular(6)),
          onTap: () => model.tab = tab,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Row(children: [
              Icon(sf(icon), size: 15, color: Look.amber),
              const SizedBox(width: 8),
              Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
              if (badge > 0) Text('$badge', style: TextStyle(fontSize: Fonts.callout, color: Look.secondary(context))),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _section(BuildContext context, String title) =>
      Text(title, style: TextStyle(fontSize: Fonts.subheadline, fontWeight: FontWeight.w600, color: Look.tertiary(context)));

  @override
  Widget build(BuildContext context) {
    final projects = model.projects;
    return Container(
      key: const Key('sidebar'),
      width: 210,
      decoration: BoxDecoration(color: Look.sidebar(context), border: Border(right: BorderSide(color: Look.line(context)))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 14, 10),
          child: Row(children: [
            const LogoMark(size: 22),
            const SizedBox(width: 8),
            Text('Flarmony', style: TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(context))),
          ]),
        ),
        _item(context, 0, 'square.grid.2x2', L('Genel bakış', 'Overview')),
        _item(context, 4, 'chart.bar.xaxis', L('Zaman çizgisi', 'Timeline')),
        _item(context, 2, 'questionmark.bubble', L('Sorular', 'Questions'), badge: model.openAskCount),
        _item(context, 3, 'list.bullet.rectangle', L('Olaylar', 'Events')),
        // its own page, with its details (the owner, 30 Nov: the card took too much of the overview)
        _item(context, 6, 'checkmark.seal', L('Denetim', 'Audit'), badge: model.auditWaitingCount),
        _item(context, 5, 'gearshape', L('Ayarlar', 'Settings')),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 10, 4),
          child: Row(children: [
            Expanded(child: _section(context, L('Projeler', 'Projects'))),
            Tooltip(
              message: L('Proje ekle', 'Add a project'),
              child: InkWell(
                key: const Key('add-project'),
                borderRadius: const BorderRadius.all(Radius.circular(6)),
                onTap: () => model.showAddProject = true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  // the word, not only the sign: the owner's decision, 26 Nov (2.4.6); 3.0.31 lost it (3.0.41)
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(sf('plus.circle.fill'), size: 16, color: Look.amber),
                    const SizedBox(width: 4),
                    Text(L('Ekle', 'Add'),
                        style: const TextStyle(fontSize: Fonts.callout, fontWeight: FontWeight.w600, color: Look.amber)),
                  ]),
                ),
              ),
            ),
          ]),
        ),
        Expanded(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            padding: EdgeInsets.zero,
            itemCount: projects.length,
            onReorder: model.moveProjects,
            itemBuilder: (c, i) => ReorderableDragStartListener(
              key: ValueKey('row-${projects[i].name}'),
              index: i,
              child: SidebarProjectRow(model: model, project: projects[i]),
            ),
          ),
        ),
        SidebarFooter(model: model),
      ]),
    );
  }
}

/// A project in the sidebar: its colour, name and state; drag it up or down to reorder (the cards follow).
class SidebarProjectRow extends StatelessWidget {
  const SidebarProjectRow({super.key, required this.model, required this.project});

  final Model model;
  final ProjectItem project;

  @override
  Widget build(BuildContext context) {
    final st = model.snap.state(project.name);
    final on = model.tab == 1 && model.selectedProject == project.name;
    final Widget mark = switch (st.tone) {
      Tone.mine || Tone.bad || Tone.warn => Icon(sf(st.icon), size: 11, color: toneColor(context, st.tone)),
      Tone.good => Dot(Look.green(context), size: 6),
      _ => const SizedBox.shrink(),
    };
    return Tooltip(
      message: L('${st.title}: ${st.detail}\nSıralamak için yukarı ya da aşağı sürükle.', '${st.title}: ${st.detail}\nDrag up or down to reorder.'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
        child: Material(
          color: on ? Look.selected(context) : Colors.transparent,
          borderRadius: const BorderRadius.all(Radius.circular(6)),
          child: InkWell(
            key: Key('side-${project.name}'),
            borderRadius: const BorderRadius.all(Radius.circular(6)),
            onTap: () => model.openProject(project.name),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(children: [
                Dot(model.quotaColor(project.name), size: 8),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(project.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(st.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
                  ]),
                ),
                const SizedBox(width: 4),
                mark,
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class SidebarFooter extends StatelessWidget {
  const SidebarFooter({super.key, required this.model});

  final Model model;

  Future<void> _askHalt(BuildContext context) async {
    final pick = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(L('Her şey durdurulsun mu?', 'Stop everything?')),
        content: Text(L('Hiçbir projede yeni görev başlamaz. "Devam et" ile geri alınır.', 'No new task starts in any project. "Resume" undoes it.')),
        actionsOverflowDirection: VerticalDirection.down,
        actions: [
          TextButton(
              key: const Key('halt-all'),
              onPressed: () => Navigator.pop(c, 'all'),
              child: Text(L('Hepsini durdur (çalışanlar da)', 'Stop everything (running ones too)'), style: TextStyle(color: Look.red(c)))),
          TextButton(
              key: const Key('halt-new'),
              onPressed: () => Navigator.pop(c, 'new'),
              child: Text(L('Yalnız yeni görevleri durdur', 'Stop new tasks only'))),
          TextButton(key: const Key('halt-cancel'), onPressed: () => Navigator.pop(c), child: Text(L('Vazgeç', 'Cancel'))),
        ],
      ),
    );
    if (pick == 'all') await model.halt(stopRunning: true);
    if (pick == 'new') await model.halt(stopRunning: false);
  }

  Widget _icon(BuildContext context, String key, String icon, String help, VoidCallback onTap) => Tooltip(
        message: help,
        child: Semantics(
          label: help,
          button: true,
          child: InkWell(
            key: Key(key),
            borderRadius: const BorderRadius.all(Radius.circular(6)),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(4), child: Icon(sf(icon), size: 15, color: Look.secondary(context))),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final halted = model.snap.halted;
    final color = halted ? Look.green(context) : Look.red(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: [
        Expanded(
            child: Align(
          alignment: Alignment.centerLeft,
          child: Tooltip(
          message: halted
              ? L('Her şey durduruldu. Görevler yeniden başlayabilsin.', 'Everything is stopped. Let tasks start again.')
              : L('Acil durdurma: hiçbir projede yeni görev başlamaz.', 'Emergency stop: no new task starts in any project.'),
          child: InkWell(
            key: const Key('halt'),
            borderRadius: const BorderRadius.all(Radius.circular(6)),
            onTap: () => halted ? model.resume() : _askHalt(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(sf(halted ? 'play.circle.fill' : 'stop.circle'), size: 15, color: color),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(halted ? L('Devam et', 'Resume') : L('Hepsini durdur', 'Stop everything'),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.callout, color: color)),
                ),
              ]),
            ),
          ),
        ),
        )),
        _icon(context, 'guide', 'book', L('Kurulum rehberi', 'Setup guide'), () => model.showGuide = true),
        const SizedBox(width: 6),
        _icon(context, 'settings', 'gearshape',
            L('Ayarlar (⌘,): dil, görünüm, yapay zekâ araçları, pilot', 'Settings (⌘,): language, appearance, AI tools, pilot'), () => model.tab = 5),
      ]),
    );
  }
}

/// Flarmony could not be read: what it said, and a button to read it again.
class ErrorBar extends StatelessWidget {
  const ErrorBar({super.key, required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('error-bar'),
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(22, 16, 22, 0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: toneAt(context, Tone.bad, 0.12), borderRadius: kRadius, border: Border.all(color: Look.red(context))),
        child: Row(children: [
          Icon(sf('exclamationmark.triangle.fill'), color: Look.red(context), size: 18),
          const SizedBox(width: 10),
          Expanded(child: SelectableText(problemText(text), style: TextStyle(color: Look.text(context)))),
          SmallButton(L('Yeniden oku', 'Read again'), onPressed: onRetry),
        ]),
      );
}

/// What a failed read means to the owner (3.0.112: the app showed bash's own error when Flarmony was not installed).
String problemText(String raw) {
  if (raw.contains('No such file or directory') && raw.contains('flarmony')) {
    return L("Flarmony bu bilgisayarda kurulu değil ya da yarım kalmış. Başlat menüsünden \"Flarmony kurulumu\"nu çalıştır.",
        'Flarmony is not installed on this computer, or only partly. Run "Flarmony setup" from the Start menu.');
  }
  if (raw.contains('cannot run flarmony') || raw.contains('wsl.exe')) {
    return L('Flarmony çalıştırılamadı (WSL). Ayarlar\'da WSL dağıtımına bak ya da kurulumu yeniden çalıştır.\n$raw',
        'Flarmony could not be run (WSL). Look at the WSL distribution in Settings, or run the setup again.\n$raw');
  }
  return L('Flarmony okunamadı: $raw', 'Could not read Flarmony: $raw');
}
