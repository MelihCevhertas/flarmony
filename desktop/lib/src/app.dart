// The window: a rail on the left (the pages, and "Ekle" to add a project), the page on the right. The page changes only
// when the owner picks one (the rail, a project's "Cevapla", the note's "Soruya git"); a question that comes in shows a
// note over the page the owner is on (the owner, 2 Dec).
import 'package:flutter/material.dart';

import 'cli.dart';
import 'model.dart';
import 'overview.dart';
import 'pages.dart';
import 'questions.dart';
import 'settings.dart';
import 'words.dart';

class FlarmonyApp extends StatefulWidget {
  const FlarmonyApp({super.key, this.cli, this.model, this.settings, this.onSettings, this.autoStart = true});

  final Cli? cli;

  /// The model, when main.dart made it (the tray reads it too); else the app makes its own.
  final Model? model;

  /// The app's settings (main.dart loads them; the tests leave them out: defaults, nothing saved).
  final AppSettings? settings;
  final void Function(AppSettings s)? onSettings;
  final bool autoStart;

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

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF3B6FD8);
    return MaterialApp(
      title: 'Flarmony',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: seed), useMaterial3: true),
      darkTheme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark), useMaterial3: true),
      home: Home(model: model, settings: settings, onSettings: _settings),
    );
  }
}

class Home extends StatefulWidget {
  const Home({super.key, required this.model, required this.settings, required this.onSettings});

  final Model model;
  final AppSettings settings;
  final void Function(AppSettings s) onSettings;

  @override
  State<Home> createState() => HomeState();
}

class HomeState extends State<Home> {
  /// The page the owner is on: set only by the owner's own clicks.
  int page = 0;

  /// The questions page's project tab: kept while the app runs; "Cevapla" on a project sets it (29 Nov).
  String asksFilter = '';

  void openAsks(String project) => setState(() {
        asksFilter = project;
        page = 1;
      });

  Future<void> _add() async {
    final name = TextEditingController(), path = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(L('Proje ekle', 'Add a project')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: InputDecoration(labelText: L('Ad (a-z 0-9 _ -)', 'Name (a-z 0-9 _ -)'))),
          TextField(controller: path, decoration: InputDecoration(labelText: L('Klasör (~/…)', 'Folder (~/…)'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(L('Vazgeç', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(L('Ekle', 'Add'))),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty || path.text.trim().isEmpty) return;
    final r = await widget.model.addProject(name.text.trim(), path.text.trim());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.out.trim().isEmpty ? '${r.code}' : r.out.trim())));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.model,
      builder: (context, _) {
        final m = widget.model;
        final open = m.asks.where((a) => a.state == 'open' && !a.held).length;
        final audit = m.brief.ratePicks.where((p) => p.rating.isEmpty || p.state == 'wait').length;
        final pages = <Widget>[
          OverviewPage(model: m, onAnswer: openAsks),
          QuestionsPage(model: m, filter: asksFilter, onFilter: (p) => asksFilter = p),
          ProjectsPage(model: m),
          EventsPage(model: m),
          AuditPage(model: m),
          SettingsPage(model: m, settings: widget.settings, onChanged: widget.onSettings),
        ];
        return Scaffold(
          body: Row(children: [
            NavigationRail(
              selectedIndex: page,
              onDestinationSelected: (i) => setState(() => page = i),
              labelType: NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: FilledButton.tonalIcon(
                  key: const Key('add-project'),
                  onPressed: _add,
                  icon: const Icon(Icons.add),
                  label: Text(L('Ekle', 'Add')), // the word, not only the icon (the owner, 26 Nov)
                ),
              ),
              destinations: [
                NavigationRailDestination(
                    icon: const Icon(Icons.dashboard_outlined), label: Text(L('Genel bakış', 'Overview'))),
                NavigationRailDestination(
                    icon: Badge(isLabelVisible: open > 0, label: Text('$open'), child: const Icon(Icons.help_outline)),
                    label: Text(L('Sorular', 'Questions'))),
                NavigationRailDestination(icon: const Icon(Icons.folder_outlined), label: Text(L('Projeler', 'Projects'))),
                NavigationRailDestination(icon: const Icon(Icons.list_alt), label: Text(L('Olaylar', 'Events'))),
                NavigationRailDestination(
                    icon: Badge(isLabelVisible: audit > 0, label: Text('$audit'), child: const Icon(Icons.fact_check_outlined)),
                    label: Text(L('Denetim', 'Audit'))),
                NavigationRailDestination(icon: const Icon(Icons.settings_outlined), label: Text(L('Ayarlar', 'Settings'))),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: Column(children: [
                if (m.notice != null)
                  MaterialBanner(
                    key: const Key('notice'),
                    content: Text(m.notice!),
                    actions: [
                      TextButton(
                          onPressed: () {
                            m.clearNotice();
                            setState(() => page = 1);
                          },
                          child: Text(L('Soruya git', 'Go to the question'))),
                      IconButton(onPressed: m.clearNotice, icon: const Icon(Icons.close)),
                    ],
                  ),
                if (m.error.isNotEmpty)
                  MaterialBanner(content: Text(m.error), actions: [TextButton(onPressed: m.refresh, child: const Text('↻'))]),
                Expanded(child: pages[page]),
              ]),
            ),
          ]),
        );
      },
    );
  }
}
