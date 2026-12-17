// The window, as on the Mac (3.0.112; the owner, 17 Dec 2026: "I want the same UI as on the Mac"): a sidebar on the
// left (the logo, the pages, then the projects with their colour and state, "Ekle" above them, "Hepsini durdur" at the
// foot), the page on the right, notes at the bottom. The page changes only when the owner picks one (the sidebar, a
// project's "Cevapla", the note's "Soruya git"); a question that comes in shows a note over the page the owner is on
// (the owner, 2 Dec).
import 'package:flutter/material.dart';

import 'add_project.dart';
import 'cli.dart';
import 'look.dart';
import 'model.dart';
import 'overview.dart';
import 'pages.dart';
import 'project_page.dart';
import 'questions.dart';
import 'settings.dart';
import 'words.dart';

class FlarmonyApp extends StatefulWidget {
  const FlarmonyApp({super.key, this.cli, this.model, this.settings, this.onSettings, this.autoStart = true, this.pickFolder});

  final Cli? cli;

  /// The model, when main.dart made it (the tray reads it too); else the app makes its own.
  final Model? model;

  /// The app's settings (main.dart loads them; the tests leave them out: defaults, nothing saved).
  final AppSettings? settings;
  final void Function(AppSettings s)? onSettings;
  final bool autoStart;

  /// The folder picker of "Ekle" (the tests give their own; else the system's).
  final FolderPicker? pickFolder;

  @override
  State<FlarmonyApp> createState() => _FlarmonyAppState();
}

class _FlarmonyAppState extends State<FlarmonyApp> {
  late final Model model = widget.model ?? Model(widget.cli ?? ProcessCli());
  late final AppSettings settings = widget.settings ?? AppSettings();

  @override
  void initState() {
    super.initState();
    Words.usePick(settings.lang);
    if (widget.autoStart) model.start();
  }

  @override
  void dispose() {
    if (widget.model == null) model.dispose();
    super.dispose();
  }

  void _settings(AppSettings s) {
    Words.usePick(s.lang);
    widget.onSettings?.call(s);
    setState(() {});
  }

  static ThemeData _theme(Brightness b) => ThemeData(
        useMaterial3: true,
        brightness: b,
        colorScheme: ColorScheme.fromSeed(seedColor: Look.amber, brightness: b),
        scaffoldBackgroundColor: b == Brightness.dark ? const Color(0xFF2B2B2B) : const Color(0xFFF4F4F4),
        dividerColor: b == Brightness.dark ? const Color(0x1FFFFFFF) : const Color(0x1A000000),
      );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flarmony',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: switch (settings.look) { 'light' => ThemeMode.light, 'auto' => ThemeMode.system, _ => ThemeMode.dark },
      home: Home(model: model, settings: settings, onSettings: _settings, pickFolder: widget.pickFolder),
    );
  }
}

class Home extends StatefulWidget {
  const Home({super.key, required this.model, required this.settings, required this.onSettings, this.pickFolder});

  final Model model;
  final AppSettings settings;
  final void Function(AppSettings s) onSettings;
  final FolderPicker? pickFolder;

  @override
  State<Home> createState() => HomeState();
}

class HomeState extends State<Home> {
  /// The page the owner is on: set only by the owner's own clicks. 0 Genel bakış, 1 Sorular, 2 Olaylar, 3 Denetim,
  /// 4 Ayarlar, 5 a project's page ([project]).
  int page = 0;

  /// The questions page's project tab: kept while the app runs; "Cevapla" on a project sets it (29 Nov).
  String asksFilter = '';

  /// The project whose page is open (page 5), and its tab.
  String project = '';
  int projectTab = 0;

  void openAsks(String p) => setState(() {
        asksFilter = p;
        page = 1;
      });

  void openProject(String p, {int tab = 0}) => setState(() {
        project = p;
        projectTab = tab;
        page = 5;
      });

  Future<void> _add() async {
    final added = await showDialog<String>(
      context: context,
      builder: (c) => AddProjectDialog(model: widget.model, settings: widget.settings, pickFolder: widget.pickFolder),
    );
    if (added != null && added.isNotEmpty && mounted) openProject(added);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.model,
      builder: (context, _) {
        final m = widget.model;
        final open = m.asks.where((a) => a.state == 'open' && !a.held).length;
        final audit = m.brief.ratePicks.where((p) => p.rating.isEmpty || p.state == 'wait').length;
        final Widget body = switch (page) {
          1 => QuestionsPage(model: m, filter: asksFilter, onFilter: (p) => asksFilter = p),
          2 => EventsPage(model: m),
          3 => AuditPage(model: m),
          4 => SettingsPage(model: m, settings: widget.settings, onChanged: widget.onSettings),
          5 => ProjectPage(
              key: ValueKey('project-$project'),
              model: m,
              project: project,
              tab: projectTab,
              onTab: (t) => projectTab = t,
              onAnswer: openAsks,
            ),
          _ => OverviewPage(model: m, onAnswer: openAsks, onOpen: openProject),
        };
        return Scaffold(
          body: Row(children: [
            Sidebar(
              model: m,
              page: page,
              project: project,
              open: open,
              audit: audit,
              onAdd: _add,
              onPage: (i) => setState(() => page = i),
              onProject: openProject,
            ),
            Expanded(
              child: Stack(children: [
                Positioned.fill(
                  child: Column(children: [
                    if (m.error.isNotEmpty) ErrorBar(text: m.error, onRetry: m.refresh),
                    Expanded(child: body),
                  ]),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 16,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (m.message.isNotEmpty)
                      BottomNote(
                        key: const Key('message'),
                        icon: m.messageError ? Icons.error_outline : Icons.check_circle_outline,
                        color: m.messageError ? Look.red : Look.green,
                        text: m.message,
                        onClose: m.clearMessage,
                      ),
                    if (m.notice != null)
                      BottomNote(
                        key: const Key('notice'),
                        icon: Icons.question_answer_outlined,
                        color: Look.amber,
                        text: m.notice!,
                        action: L('Soruya git', 'Go to the question'),
                        onAction: () {
                          m.clearNotice();
                          setState(() => page = 1);
                        },
                        onClose: m.clearNotice,
                      ),
                  ]),
                ),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

/// The left column: the logo, the pages, the projects (each with its colour, its state and its questions), "Ekle", and
/// "Hepsini durdur" at the foot.
class Sidebar extends StatelessWidget {
  const Sidebar({
    super.key,
    required this.model,
    required this.page,
    required this.project,
    required this.open,
    required this.audit,
    required this.onAdd,
    required this.onPage,
    required this.onProject,
  });

  final Model model;
  final int page;
  final String project;
  final int open;
  final int audit;
  final VoidCallback onAdd;
  final void Function(int page) onPage;
  final void Function(String project) onProject;

  Widget _item(BuildContext context, int page, IconData icon, String label, {int count = 0}) {
    final on = this.page == page;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Material(
        color: on ? Look.selected(context) : Colors.transparent,
        borderRadius: kSmallRadius,
        child: InkWell(
          key: Key('page-$page'),
          borderRadius: kSmallRadius,
          onTap: () => onPage(page),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(children: [
              Icon(icon, size: 16, color: on ? Look.amber : Look.dim(context)),
              const SizedBox(width: 8),
              Expanded(child: Text(label, style: TextStyle(fontSize: 13, color: Look.text(context)))),
              if (count > 0) Pill('$count', color: Look.text(context)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _project(BuildContext context, String p, List<String> names) {
    final st = model.brief.states[p];
    final on = page == 5 && project == p;
    final asks = model.asks.where((a) => a.project == p && a.state == 'open' && !a.held).length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Material(
        color: on ? Look.selected(context) : Colors.transparent,
        borderRadius: kSmallRadius,
        child: InkWell(
          key: Key('side-$p'),
          borderRadius: kSmallRadius,
          onTap: () => onProject(p),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Row(children: [
              Dot(projectColor(names, p)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: Look.text(context))),
                  if (st != null)
                    Text(st.title, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: Look.dim(context))),
                ]),
              ),
              if (asks > 0) const Icon(Icons.question_answer, size: 13, color: Look.amber),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final names = model.projects.map((p) => p.name).toList();
    final halted = model.brief.halted;
    return Container(
      key: const Key('sidebar'),
      width: 220,
      decoration: BoxDecoration(color: Look.sidebar(context), border: Border(right: BorderSide(color: Look.line(context)))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
          child: Row(children: [
            const LogoMark(size: 22),
            const SizedBox(width: 8),
            Text('Flarmony', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Look.text(context))),
          ]),
        ),
        _item(context, 0, Icons.dashboard_outlined, L('Genel bakış', 'Overview')),
        _item(context, 1, Icons.question_answer_outlined, L('Sorular', 'Questions'), count: open),
        _item(context, 2, Icons.list_alt, L('Olaylar', 'Events')),
        _item(context, 3, Icons.fact_check_outlined, L('Denetim', 'Audit'), count: audit),
        _item(context, 4, Icons.settings_outlined, L('Ayarlar', 'Settings')),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 10, 6),
          child: Row(children: [
            Expanded(child: Text(L('Projeler', 'Projects'), style: TextStyle(fontSize: 11.5, color: Look.dim(context)))),
            InkWell(
              key: const Key('add-project'),
              borderRadius: kSmallRadius,
              onTap: onAdd,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.add_circle, size: 16, color: Look.amber),
                  const SizedBox(width: 4),
                  // the word, not only the icon (the owner, 26 Nov)
                  Text(L('Ekle', 'Add'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Look.amber)),
                ]),
              ),
            ),
          ]),
        ),
        Expanded(
          child: names.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Text(L('Henüz proje yok: "Ekle" ile bir klasör seç.', 'No project yet: pick a folder with "Add".'),
                      style: TextStyle(fontSize: 12, color: Look.dim(context))),
                )
              : ListView(padding: EdgeInsets.zero, children: [for (final p in names) _project(context, p, names)]),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 10, 12),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: Look.line(context)))),
          child: Row(children: [
            InkWell(
              key: const Key('halt'),
              borderRadius: kSmallRadius,
              onTap: () => halted ? model.resume() : _confirmHalt(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(halted ? Icons.play_circle_outline : Icons.stop_circle_outlined, size: 15, color: halted ? Look.green : Look.red),
                  const SizedBox(width: 5),
                  Text(halted ? L('Devam et', 'Resume') : L('Hepsini durdur', 'Stop all'),
                      style: TextStyle(fontSize: 12, color: halted ? Look.green : Look.red)),
                ]),
              ),
            ),
            const Spacer(),
            Text(model.version.isEmpty ? '' : model.version, style: TextStyle(fontSize: 11, color: Look.faint(context))),
          ]),
        ),
      ]),
    );
  }

  Future<void> _confirmHalt(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(L('Hepsini durdur?', 'Stop everything?')),
        content: Text(L('Hiçbir projede yeni görev başlamaz; çalışanlar durdurulur. "Devam et" ile geri açılır.',
            'No new task starts in any project; the running ones are stopped. "Resume" opens it again.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(L('Vazgeç', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(L('Durdur', 'Stop'))),
        ],
      ),
    );
    if (ok == true) await model.halt();
  }
}

/// A note at the bottom (the Mac's toast): what happened, or a question that came in, with its button and a close.
class BottomNote extends StatelessWidget {
  const BottomNote({super.key, required this.icon, required this.color, required this.text, required this.onClose, this.action, this.onAction});

  final IconData icon;
  final Color color;
  final String text;
  final VoidCallback onClose;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          margin: const EdgeInsets.only(top: 8),
          constraints: const BoxConstraints(maxWidth: 640),
          padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
          decoration: BoxDecoration(
            color: Look.card(context),
            borderRadius: kRadius,
            border: Border.all(color: Look.line(context)),
            boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 16, offset: Offset(0, 4))],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 10),
            Flexible(child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Look.text(context)))),
            if (action != null) ...[const SizedBox(width: 12), SmallButton(action!, onPressed: onAction)],
            IconButton(onPressed: onClose, icon: Icon(Icons.close, size: 16, color: Look.dim(context))),
          ]),
        ),
      );
}

/// Flarmony could not be read: what it said, and a button to read it again.
class ErrorBar extends StatelessWidget {
  const ErrorBar({super.key, required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(22, 16, 22, 0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Look.redSoft, borderRadius: kRadius, border: Border.all(color: Look.red)),
        child: Row(children: [
          const Icon(Icons.error_outline, color: Look.red, size: 18),
          const SizedBox(width: 10),
          Expanded(child: SelectableText(problemText(text), style: TextStyle(fontSize: 13, color: Look.text(context)))),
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
