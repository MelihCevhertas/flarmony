// The setup guide (macapp/Sources/Asks.swift `SetupGuide`). 3.0.42 (the owner, 29 Nov: "the setup must be as simple
// and easy as it can be"): adding a project is the only step; Flarmony sets it up itself and the reviewer's first run
// asks the owner what is theirs to decide.
import 'package:flutter/material.dart';

import 'first_steps.dart';
import 'look.dart';
import 'model.dart';
import 'records.dart';
import 'words.dart';

class SetupGuide extends StatefulWidget {
  const SetupGuide({super.key, required this.model, required this.project});

  final Model model;
  final String project;

  @override
  State<SetupGuide> createState() => _SetupGuideState();
}

class _SetupGuideState extends State<SetupGuide> {
  late String project = widget.project;
  bool? setUp;

  Model get model => widget.model;

  ProjectItem? get item {
    for (final p in model.projects) {
      if (p.name == project) return p;
    }
    return null;
  }

  bool get runsHere => model.snap.projSet[project]?.runner == 'local';

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final p = item;
    if (p == null) {
      setState(() => setUp = false);
      return;
    }
    final done = await model.host.exists('${p.path}/${p.reports}/HANDOFF_reviewer.md') ||
        await model.host.exists('${p.path}/.cc-reports/HANDOFF_reviewer.md');
    if (mounted) setState(() => setUp = done);
  }

  Widget _step(BuildContext context, int n, String title, List<Widget> content) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: tint(Look.amberRgb, 0.2), shape: BoxShape.circle),
          child: Text('$n', style: const TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            ...content,
          ]),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final callout = TextStyle(fontSize: Fonts.callout, color: Look.text(context));
    return Dialog(
      backgroundColor: Look.card(context),
      child: SizedBox(
        width: 600,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(L('Bir projeyi döngüye katmak', 'Adding a project to the loop'),
                    style: const TextStyle(fontSize: Fonts.title2, fontWeight: FontWeight.w700)),
              ),
              if (model.projects.isNotEmpty)
                SizedBox(
                  width: 220,
                  child: PopUp<String>(
                    value: model.projects.any((p) => p.name == project) ? project : model.projects.first.name,
                    items: [for (final p in model.projects) (p.name, shownName(p.name))],
                    onChanged: (v) {
                      setState(() {
                        project = v;
                        setUp = null;
                      });
                      _check();
                    },
                  ),
                ),
            ]),
            const SizedBox(height: 14),
            _step(context, 1, L('Projeyi ekle', 'Add the project'), [
              Text(
                  L("Kenar çubuğunda Projeler → Ekle, klasörü seç. Başka adım yok: Flarmony projeyi arka planda çalıştırır, reviewer'ı bu Mac'te başlatır.",
                      'In the sidebar Projects → Add, pick the folder. There is no other step: Flarmony runs the project in the background and starts its reviewer on this Mac.'),
                  style: callout),
            ]),
            const SizedBox(height: 14),
            _step(context, 2, L('Soruları cevapla', 'Answer the questions'), [
              Text(
                  L("Reviewer birkaç dakika içinde projeyi okur ve sana Sorular'da sorar: proje ne, her görevin geçmesi gereken test, dokunulmayacak veriler, ilk işler. Sen cevaplayana kadar hiçbir görev başlamaz.",
                      'Within minutes the reviewer reads the project and asks you in Questions: what the project is, the test every task must pass, the data never to touch, the first work. No task starts before you answer.'),
                  style: callout),
              if (item != null && setUp != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: setUp!
                      ? Text(L('${shownName(project)} kurulu ✓', '${shownName(project)} is set up ✓'), style: TextStyle(color: Look.green(context)))
                      : runsHere
                          ? Text(L("${shownName(project)} kuruluyor: reviewer'ın ilk turu bekleniyor.", "${shownName(project)} is being set up: waiting for the reviewer's first run."),
                              style: TextStyle(color: Look.secondary(context)))
                          : MacButton(
                              L('${shownName(project)} projesini kur', 'Set ${shownName(project)} up'),
                              key: const Key('guide-setup'),
                              help: L("Eskiden elle eklenmiş, kurulmamış bir proje için: arka planda, reviewer bu Mac'te ve hemen başlar.",
                                  'For a project added by hand before and not set up: in the background, its reviewer on this Mac, started at once.'),
                              onPressed: () => model.setupProject(project),
                            ),
                ),
            ]),
            const SizedBox(height: 14),
            _step(context, 3, L('İstersen konuşarak kur', 'Or set it up by talking'), [
              // 3.0.144: the prompt earlier versions gave; for the project picked above while it is being set up, else a new one
              ChatSetup(model: model, project: item != null && setUp == false ? project : ''),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              MacButton(L("README'yi aç", 'Open the README'),
                  key: const Key('guide-readme'), onPressed: () => model.reveal('${model.host.root}/README.md')),
              const Spacer(),
              MacButton(L('Kapat', 'Close'),
                  key: const Key('guide-close'), style: MacStyle.prominent, onPressed: () => Navigator.of(context).pop()),
            ]),
          ]),
        ),
      ),
    );
  }
}
