// "Proje ekle" as the Mac app draws it (macapp/Sources/Asks.swift AddProjectSheet; PLAN-FLUTTER D1c): a new project
// (3.0.42: only its name, its place changeable) or an existing one (its folder picked or typed), "Gelişmiş" with the
// rest, what flarmony says in the window, and what happens next. Windows keeps what 3.0.112–3.0.115 added there: the
// picker starts in Linux's home (\\wsl.localhost\<distro>\home\<user>, where a project is best kept), a folder on the
// Windows disk is said to be slow, and a new project's folder found there already is offered as it is (3.0.115).
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'look.dart';
import 'model.dart';
import 'words.dart';

/// Picks a folder, starting in [initialDirectory] when there is one; null when the owner closed it.
typedef FolderPicker = Future<String?> Function(String? initialDirectory);

/// A project name from its folder (Swift's suggestedName): lower case, spaces "_", only a-z 0-9 _ -. Turkish letters
/// become plain ones first (on the Mac they are dropped: "Çalışma" would be "alma").
String projectNameFrom(String folder) {
  final parts = folder.split(RegExp(r'[\\/]')).where((p) => p.isNotEmpty).toList();
  var n = parts.isEmpty ? '' : parts.last;
  const plain = {'ç': 'c', 'Ç': 'c', 'ğ': 'g', 'Ğ': 'g', 'ı': 'i', 'İ': 'i', 'ö': 'o', 'Ö': 'o', 'ş': 's', 'Ş': 's', 'ü': 'u', 'Ü': 'u'};
  plain.forEach((k, v) => n = n.replaceAll(k, v));
  return n.toLowerCase().replaceAll(' ', '_').replaceAll(RegExp(r'[^a-z0-9_-]'), '');
}

/// The folder in `flarmony project new`'s "<dir> already exists: add it as an existing project …" (lib/22), or null.
String? existsIn(String out) {
  final m = RegExp(r'^(?:flarmony: )?(.*\S) already exists: add it as an existing project', multiLine: true).firstMatch(out);
  return m?.group(1);
}

/// A folder on a Windows drive (C:\…): Flarmony works there, slowly.
bool onWindowsDrive(String folder) => RegExp(r'^[A-Za-z]:[\\/]').hasMatch(folder) || folder.startsWith('/mnt/');

class AddProjectDialog extends StatefulWidget {
  const AddProjectDialog({super.key, required this.model, this.pickFolder});

  final Model model;
  final FolderPicker? pickFolder;

  @override
  State<AddProjectDialog> createState() => _AddProjectDialogState();
}

class _AddProjectDialogState extends State<AddProjectDialog> {
  final path = TextEditingController();
  final name = TextEditingController();
  final reports = TextEditingController(text: '.flarmony-reports');
  final emulator = TextEditingController();
  final simulator = TextEditingController();
  final ports = TextEditingController();
  final note = TextEditingController();
  int prio = 2;
  String error = '';
  bool working = false;
  bool advanced = false;

  /// 3.0.42 (the owner): a new project (Flarmony makes its folder) or an existing one
  String kind = 'new';

  /// where a new one is made; empty: the home folder
  String parent = '';

  /// 3.0.115: the folder `project new` found already there, offered to be added as it is
  String existing = '';

  /// Linux's home as Windows sees it (\\wsl.localhost\Ubuntu\home\…), where the pickers start; null elsewhere.
  String? home;

  @override
  void initState() {
    super.initState();
    if (Platform.isWindows) _readHome();
  }

  @override
  void dispose() {
    for (final c in [path, name, reports, emulator, simulator, ports, note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _readHome() async {
    try {
      final d = widget.model.prefs.distro;
      final r = await Process.run('wsl.exe', [
        if (d.isNotEmpty) ...['-d', d],
        '-e', 'sh', '-c', r'printf "%s|%s" "$WSL_DISTRO_NAME" "$HOME"',
      ]);
      final out = '${r.stdout}'.trim();
      final i = out.indexOf('|');
      if (r.exitCode == 0 && i > 0 && mounted) {
        setState(() => home = '\\\\wsl.localhost\\${out.substring(0, i)}${out.substring(i + 1).replaceAll('/', '\\')}');
      }
    } catch (_) {
      // no WSL: the picker starts where Windows wants
    }
  }

  /// The home folder as the window shows it: "~", or Linux's home as Windows sees it.
  String get homeShown => home ?? '~';

  /// Where a new project goes, as the window shows it (Swift's parentShown: under the home folder "~/…").
  String get parentShown {
    if (parent.isEmpty) return homeShown;
    final h = home ?? widget.model.host.home;
    return h.isNotEmpty && parent.startsWith(h) ? '~${parent.substring(h.length).replaceAll('\\', '/')}' : parent;
  }

  /// The name as Flarmony keeps it (3.0.144: "Test" was refused with the command line's own rule): small plain letters,
  /// digits, _ and -.
  String get slug => projectNameFrom(name.text.trim().replaceAll(RegExp(r'[\\/]'), ' ')).replaceFirst(RegExp('^-+'), '');

  /// The name as it was written, where that is not the id itself (3.0.145): what the app shows.
  String get title => name.text.trim() == slug ? '' : name.text.trim();

  bool get ready => slug.isNotEmpty && (kind == 'new' || path.text.isNotEmpty);

  /// Where the project will be, when macOS keeps that folder from the background job.
  bool get guarded => Platform.isMacOS && macGuardedFolder(kind == 'new' ? parent : path.text, widget.model.host.home);

  /// The system's folder panel with its button's word (NSOpenPanel's prompt), or the tests' picker.
  Future<String?> _pick(String prompt) {
    final p = widget.pickFolder;
    return p != null ? p(home) : getDirectoryPath(initialDirectory: home, confirmButtonText: prompt);
  }

  Future<void> _choose() async {
    final dir = await _pick(L('Seç', 'Choose'));
    if (dir == null || !mounted) return;
    setState(() {
      path.text = dir;
      if (name.text.isEmpty) name.text = dir.split(RegExp(r'[\\/]')).lastWhere((p) => p.isNotEmpty, orElse: () => '');
    });
  }

  Future<void> _chooseParent() async {
    final dir = await _pick(L('Burada oluştur', 'Make it here'));
    if (dir == null || !mounted) return;
    setState(() => parent = dir);
  }

  Future<void> _add() async {
    final chosen = slug;
    await _run(
        chosen,
        () => widget.model.addProject(
              name: chosen,
              path: kind == 'new' ? '' : path.text,
              parent: kind == 'new' ? parent : null,
              prio: prio,
              reports: reports.text,
              emulator: emulator.text,
              simulator: simulator.text,
              ports: ports.text,
              note: note.text,
              title: title,
            ));
  }

  /// The folder a new project's name already has, added as it is: its files are left alone.
  Future<void> _addExisting() async {
    final chosen = slug, there = existing;
    await _run(
        chosen,
        () => widget.model.addProject(
            name: chosen, path: there, prio: prio, reports: reports.text, emulator: emulator.text, simulator: simulator.text, ports: ports.text, note: note.text, title: title));
  }

  Future<void> _run(String chosen, Future<(bool, String)> Function() call) async {
    setState(() {
      working = true;
      error = '';
      existing = '';
    });
    final (ok, out) = await call();
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, chosen);
      return;
    }
    setState(() {
      working = false;
      final there = kind == 'new' ? existsIn(out) : null;
      if (there != null) {
        existing = there;
        error = L('Bu adla bir klasör zaten var: $there. Onu proje olarak ekleyebilirim; içindeki dosyalara dokunulmaz. Ya da başka bir ad yaz.',
            'A folder by this name is there already: $there. I can add it as the project, its files left as they are. Or write another name.');
      } else {
        error = out;
      }
    });
  }

  Widget _field(String key, TextEditingController c, String hint) => MacField(key: Key(key), controller: c, hint: hint, onChanged: (_) => setState(() {}));

  @override
  Widget build(BuildContext context) {
    final fresh = kind == 'new';
    final caption = TextStyle(fontSize: Fonts.caption, color: Look.secondary(context));
    final folder = slug.isEmpty ? L('<ad>', '<name>') : slug;
    final sep = home == null || parent.isNotEmpty ? '/' : '\\';
    final rows = <Widget>[
      Text(L('Proje ekle', 'Add a project'), style: TextStyle(fontSize: Fonts.title2, fontWeight: FontWeight.w700, color: Look.text(context))),
      Seg<String>(
        keyPrefix: 'add-kind',
        width: double.infinity,
        value: kind,
        items: [('new', L('Yeni proje', 'New project')), ('existing', L('Var olan proje', 'Existing project'))],
        onPick: (v) => setState(() {
          kind = v;
          error = '';
          existing = '';
        }),
      ),
      if (!fresh) ...[
        Row(children: [
          Expanded(child: _field('project-folder', path, L('Klasör', 'Folder'))),
          const SizedBox(width: 8),
          MacButton(L('Seç…', 'Choose…'), key: const Key('pick-folder'), onPressed: _choose),
        ]),
        if (Platform.isWindows || onWindowsDrive(path.text))
          Text(
              onWindowsDrive(path.text)
                  ? L("Bu klasör Windows diskinde: Flarmony orada çalışır ama git ve testler yavaşlar. Mümkünse projeyi Linux'taki ev klasörüne al.",
                      "This folder is on the Windows disk: Flarmony works there, but git and the tests are slow. If you can, keep the project in Linux's home folder.")
                  : L("Flarmony Windows'un içindeki Linux'ta (Ubuntu) çalışır; proje en iyi orada, Linux'taki ev klasöründe durur. Seçici oradan açılır.",
                      "Flarmony runs in the Linux inside Windows (Ubuntu); a project is best kept there, in Linux's home folder. The picker opens there."),
              key: const Key('windows-note'),
              style: TextStyle(fontSize: Fonts.caption, color: onWindowsDrive(path.text) ? Look.orange(context) : Look.secondary(context))),
      ],
      _field('project-name', name, L('Ad', 'Name')),
      if (!fresh && slug.isNotEmpty && slug != name.text) Text(L('Komutlarda adı: $slug', 'Its name in commands: $slug'), key: const Key('project-slug'), style: caption),
      if (fresh)
        Row(children: [
          Expanded(
            child: Text(L('Klasörü: $parentShown$sep$folder', 'Its folder: $parentShown$sep$folder'),
                key: const Key('new-folder'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: Fonts.body, color: Look.secondary(context))),
          ),
          const SizedBox(width: 8),
          MacButton(L('Konumu değiştir…', 'Change the place…'), key: const Key('pick-parent'), onPressed: _chooseParent),
        ]),
      if (guarded) Text(guardedFolderNote, key: const Key('guarded-note'), style: TextStyle(fontSize: Fonts.caption, color: Look.orange(context))),
      // 3.0.42: the folder and the name are enough; the rest has defaults and is rarely needed
      Disclosure(
        key: const Key('add-advanced'),
        open: advanced,
        onToggle: (v) => setState(() => advanced = v),
        label: Text(L('Gelişmiş (genelde gerekmez)', 'Advanced (rarely needed)'), style: TextStyle(fontSize: Fonts.body, color: Look.text(context))),
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PickerRow<int>(
              title: L('Öncelik', 'Priority'),
              popKey: const Key('add-prio'),
              value: prio,
              items: [(1, L('1 · öncelikli', '1 · priority')), (2, L('2 · normal', '2 · normal')), (3, L('3 · düşük', '3 · low'))],
              onChanged: (v) => setState(() => prio = v),
            ),
            const SizedBox(height: 8),
            _field('add-reports', reports, L('Rapor klasörü', 'Reports folder')),
            const SizedBox(height: 8),
            _field('add-emulator', emulator, L('Emülatör (AVD adı)', 'Emulator (AVD name)')),
            const SizedBox(height: 8),
            _field('add-simulator', simulator, L('Simülatör', 'Simulator')),
            const SizedBox(height: 8),
            _field('add-ports', ports, L('Portlar (ör. 58000-58010,8085)', 'Ports (e.g. 58000-58010,8085)')),
            const SizedBox(height: 8),
            _field('add-note', note, L('Not', 'Note')),
          ]),
        ),
      ),
      if (error.isNotEmpty)
        ConstrainedBox(
          key: const Key('add-error'),
          constraints: const BoxConstraints(maxHeight: 90),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SelectableText(error, style: TextStyle(fontSize: Fonts.caption, color: Look.red(context))),
              if (existing.isNotEmpty) ...[
                const SizedBox(height: 6),
                MacButton(L('Bu klasörü ekle', 'Add this folder'), key: const Key('add-existing'), onPressed: working ? null : _addExisting),
              ],
            ]),
          ),
        ),
      Text(
          fresh
              ? L("Flarmony klasörü açar. Birkaç dakika içinde Sorular'da sana ne yapmak istediğini, kimin için ve hangi platformda olacağını sorar. Sen cevaplayana kadar hiçbir görev başlamaz. Proje bu Mac'te durur; sen istemeden GitHub'a yüklenmez.",
                  'Flarmony makes the folder. Within minutes it asks you in Questions what you want to build, for whom and on which platform. No task starts before you answer. The project stays on this Mac; it is not put on GitHub unless you ask for it.')
              : L("Ekleyince başka bir şey yapman gerekmez. Flarmony kurallarını projenin CLAUDE.md dosyasının sonuna yazar; reviewer birkaç dakika içinde projeyi okur ve sorularını Sorular'a koyar. Sen cevaplayana kadar hiçbir görev başlamaz.",
                  "Once added there is nothing else to do. Flarmony writes its rules at the end of the project's CLAUDE.md; within minutes the reviewer reads the project and puts its questions in Questions. No task starts before you answer."),
          style: caption),
      Row(children: [
        const Spacer(),
        MacButton(L('Vazgeç', 'Cancel'), key: const Key('add-cancel'), onPressed: () => Navigator.pop(context)),
        const SizedBox(width: 8),
        MacButton(fresh ? L('Oluştur', 'Create') : L('Ekle', 'Add'),
            key: const Key('add-confirm'), style: MacStyle.prominent, onPressed: working || !ready ? null : _add),
      ]),
    ];
    return Dialog(
      backgroundColor: Look.card(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
      child: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 12), rows[i]],
          ]),
        ),
      ),
    );
  }
}
