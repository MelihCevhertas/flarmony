// "Ekle": a project from a folder the owner picks, as the Mac app's folder panel (3.0.112; the owner, 17 Dec 2026:
// "I added a project and nothing appeared"). The old box wanted a "~/…" path typed in: flarmony got the "~" as it was
// and said "not a folder", in a note that went away after four seconds. Now the folder is picked (on Windows starting
// in Linux's home, \\wsl.localhost\<distro>\home\<user>, where a project is best kept) or typed, flarmony turns it into
// the folder it names (~, C:\…, \\wsl.localhost\…), and what goes wrong stays in the window until the owner changes it.
// 3.0.114 (the owner, 17 Dec 2026, on the ASUS: "picking a folder at all is silly"): a new project first, as on the Mac
// (3.0.42): only its name; `flarmony project new` makes its folder in Linux's home and starts git there. An existing
// folder is the second choice.
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'look.dart';
import 'model.dart';
import 'settings.dart';
import 'words.dart';

/// Picks a folder, starting in [initialDirectory] when there is one; null when the owner closed it.
typedef FolderPicker = Future<String?> Function(String? initialDirectory);

Future<String?> systemFolderPicker(String? initialDirectory) =>
    getDirectoryPath(initialDirectory: initialDirectory, confirmButtonText: L('Bu klasörü seç', 'Choose this folder'));

/// A project name from its folder: lower case, Turkish letters plain, anything else a "-" (flarmony takes a-z 0-9 _ -).
String projectNameFrom(String folder) {
  final parts = folder.split(RegExp(r'[\\/]')).where((p) => p.isNotEmpty).toList();
  var n = parts.isEmpty ? '' : parts.last;
  const plain = {'ç': 'c', 'Ç': 'c', 'ğ': 'g', 'Ğ': 'g', 'ı': 'i', 'İ': 'i', 'ö': 'o', 'Ö': 'o', 'ş': 's', 'Ş': 's', 'ü': 'u', 'Ü': 'u'};
  plain.forEach((k, v) => n = n.replaceAll(k, v));
  n = n.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]+'), '-').replaceAll(RegExp(r'-+'), '-');
  return n.replaceAll(RegExp(r'^-|-$'), '');
}

/// A folder on a Windows drive (C:\…): Flarmony works there, slowly.
bool onWindowsDrive(String folder) => RegExp(r'^[A-Za-z]:[\\/]').hasMatch(folder) || folder.startsWith('/mnt/');

class AddProjectDialog extends StatefulWidget {
  const AddProjectDialog({super.key, required this.model, required this.settings, this.pickFolder});

  final Model model;
  final AppSettings settings;
  final FolderPicker? pickFolder;

  @override
  State<AddProjectDialog> createState() => _AddProjectDialogState();
}

class _AddProjectDialogState extends State<AddProjectDialog> {
  final TextEditingController name = TextEditingController();
  final TextEditingController folder = TextEditingController();
  bool busy = false;
  String error = '';
  bool nameTouched = false;

  /// 'new': only a name, flarmony makes the folder (the Mac's first choice); 'existing': a folder that is there.
  String kind = 'new';

  /// Linux's home as Windows sees it (\\wsl.localhost\Ubuntu\home\…), where the picker starts; null elsewhere.
  String? home;

  @override
  void initState() {
    super.initState();
    if (Platform.isWindows) _readHome();
  }

  @override
  void dispose() {
    name.dispose();
    folder.dispose();
    super.dispose();
  }

  Future<void> _readHome() async {
    try {
      final d = widget.settings.distro;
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

  Future<void> _pick() async {
    final pick = widget.pickFolder ?? systemFolderPicker;
    final dir = await pick(home);
    if (dir == null || !mounted) return;
    setState(() {
      folder.text = dir;
      error = '';
      if (!nameTouched || name.text.trim().isEmpty) name.text = projectNameFrom(dir);
    });
  }

  Future<void> _add() async {
    final n = name.text.trim(), f = folder.text.trim();
    setState(() {
      busy = true;
      error = '';
    });
    final r = kind == 'new' ? await widget.model.newProject(n) : await widget.model.addProject(n, f);
    if (!mounted) return;
    if (r.code == 0) {
      Navigator.pop(context, n);
      return;
    }
    setState(() {
      busy = false;
      final out = r.out.trim().replaceAll('flarmony: ', '');
      error = out.isEmpty ? L('Eklenemedi (çıkış ${r.code}).', 'Could not add it (exit ${r.code}).') : out;
    });
  }

  @override
  Widget build(BuildContext context) {
    final f = folder.text.trim();
    final fresh = kind == 'new';
    final n = name.text.trim();
    final ready = !busy && n.isNotEmpty && (fresh || f.isNotEmpty);
    final where = home ?? '~';
    final sep = home == null ? '/' : '\\';
    return AlertDialog(
      title: Text(L('Proje ekle', 'Add a project')),
      content: SizedBox(
        width: 520,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Seg<String>(
            keyPrefix: 'add-kind',
            value: kind,
            items: [('new', L('Yeni proje', 'A new project')), ('existing', L('Var olan klasör', 'An existing folder'))],
            onPick: (v) => setState(() {
              kind = v;
              error = '';
            }),
          ),
          const SizedBox(height: 14),
          if (fresh)
            Text(
              L("Yalnız adını yaz: Flarmony klasörünü ${Platform.isWindows ? "Linux'taki ev klasöründe" : 'ev klasöründe'} açar ve git'i başlatır. Reviewer birkaç dakika içinde kurulumu yapar, sorularını Sorular'a koyar.",
                  "Only its name: Flarmony makes its folder in ${Platform.isWindows ? "Linux's home folder" : 'the home folder'} and starts git there. Within minutes the reviewer sets it up and puts its questions in Questions."),
              style: TextStyle(fontSize: 13, color: Look.dim(context)),
            )
          else ...[
            Text(
              Platform.isWindows
                  ? L("Projenin klasörünü seç. Flarmony Windows'un içindeki Linux'ta (Ubuntu) çalışır; proje en iyi orada, Linux'taki ev klasöründe durur. Seçici oradan açılır.",
                      "Pick the project's folder. Flarmony runs in the Linux inside Windows (Ubuntu); a project is best kept there, in Linux's home folder. The picker opens there.")
                  : L('Projenin klasörünü seç ya da yolunu yaz.', "Pick the project's folder or type its path."),
              style: TextStyle(fontSize: 13, color: Look.dim(context)),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: TextField(
                  key: const Key('project-folder'),
                  controller: folder,
                  onChanged: (_) => setState(() => error = ''),
                  decoration: InputDecoration(
                    labelText: L('Klasör', 'Folder'),
                    hintText: home ?? '~/…',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SmallButton(L('Seç…', 'Choose…'), key: const Key('pick-folder'), icon: Icons.folder_open, onPressed: busy ? null : _pick),
            ]),
            if (onWindowsDrive(f))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  L("Bu klasör Windows diskinde: Flarmony orada çalışır ama git ve testler yavaşlar. Mümkünse projeyi Linux'taki ev klasörüne al.",
                      "This folder is on the Windows disk: Flarmony works there, but git and the tests are slow. If you can, keep the project in Linux's home folder."),
                  style: const TextStyle(fontSize: 12.5, color: Look.orange),
                ),
              ),
          ],
          const SizedBox(height: 12),
          TextField(
            key: const Key('project-name'),
            controller: name,
            onChanged: (_) => setState(() {
              nameTouched = true;
              error = '';
            }),
            decoration: InputDecoration(
              labelText: L('Ad (a-z 0-9 _ -)', 'Name (a-z 0-9 _ -)'),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
          if (fresh && n.isNotEmpty)
            Padding(
              key: const Key('new-folder'),
              padding: const EdgeInsets.only(top: 8),
              child: Text(L('Klasörü: $where$sep$n', 'Its folder: $where$sep$n'),
                  style: TextStyle(fontSize: 12.5, color: Look.dim(context))),
            ),
          if (error.isNotEmpty)
            Container(
              key: const Key('add-error'),
              width: double.infinity,
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Look.redSoft, borderRadius: kSmallRadius, border: Border.all(color: Look.red)),
              child: SelectableText(error, style: TextStyle(fontSize: 12.5, color: Look.text(context))),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: Text(L('Vazgeç', 'Cancel'))),
        FilledButton(
          key: const Key('add-confirm'),
          onPressed: ready ? _add : null,
          child: Text(busy ? L('Ekleniyor…', 'Adding…') : L('Ekle', 'Add')),
        ),
      ],
    );
  }
}
