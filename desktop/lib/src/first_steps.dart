// The first steps (3.0.144; a friend's first minutes with Flarmony, 1 Jan 2027: "the user does not know what to do"): with
// no project yet, what to do and the two ways to do it (here, or in a chat with the prompt earlier versions gave); while a
// project is being set up, what happens now and what comes next.
import 'package:flutter/material.dart';

import 'icons.dart';
import 'look.dart';
import 'model.dart';
import 'model_owner.dart';
import 'words.dart';

TextStyle _head(BuildContext c) => TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(c));

/// A numbered step: its title, what it is, and what it offers.
class StepRow extends StatelessWidget {
  const StepRow({super.key, required this.n, required this.title, this.text = '', this.children = const [], this.done = false});

  final int n;
  final String title;
  final String text;
  final List<Widget> children;
  final bool done;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: done ? tint(Look.greenRgb(context), 0.25) : tint(Look.amberRgb, 0.2), shape: BoxShape.circle),
          child: done
              ? Icon(sf('checkmark'), size: 15, color: Look.green(context))
              : Text('$n', style: TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(context))),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: _head(context)),
            if (text.isNotEmpty) ...[const SizedBox(height: 4), Text(text, style: TextStyle(fontSize: Fonts.callout, color: Look.text(context)))],
            for (final c in children) ...[const SizedBox(height: 8), c],
          ]),
        ),
      ]);
}

/// The prompt for a chat: how, and its copy button.
class ChatSetup extends StatelessWidget {
  const ChatSetup({super.key, required this.model, this.project = ''});

  final Model model;

  /// Empty: a new project, from the start.
  final String project;

  String get folder {
    for (final p in model.projects) {
      if (p.name == project) return p.path;
    }
    return '';
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(chatHow(model.chatTool(project), folder: folder), style: TextStyle(fontSize: Fonts.callout, color: Look.text(context))),
        const SizedBox(height: 8),
        MacButton(L('Metni kopyala', 'Copy the text'), key: Key('chat-prompt-${project.isEmpty ? 'new' : project}'), icon: 'doc.on.doc', onPressed: () => model.copyChatPrompt(project)),
      ]);
}

/// The overview with no project yet.
class FirstSteps extends StatelessWidget {
  const FirstSteps({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) => FlCard(
        key: const Key('first-steps'),
        tint: tint(Look.amberRgb, 0.35),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          StepRow(
            n: 1,
            title: L('Projeni ekle', 'Add your project'),
            text: L('Aklındaki yeni bir fikir de olur, bilgisayarında duran bir klasör de. Yeni projede yalnız bir ad yazman yeter.',
                'A new idea or a folder you already have. For a new project a name is enough.'),
            children: [
              MacButton(L('Proje ekle', 'Add a project'), key: const Key('first-add'), icon: 'plus', style: MacStyle.prominent, onPressed: () => model.showAddProject = true),
            ],
          ),
          const SizedBox(height: 16),
          StepRow(
            n: 2,
            title: L('Soruları cevapla', 'Answer the questions'),
            text: L('Birkaç dakika içinde Sorular sayfasına ne yapmak istediğini soran birkaç soru gelir. Kendi sözlerinle yaz. Sen cevaplamadan hiçbir iş başlamaz.',
                'Within a few minutes a few questions about what you want come to the Questions page. Answer in your own words. No work starts before you do.'),
          ),
          const SizedBox(height: 16),
          StepRow(
            n: 3,
            title: L('Gerisini izle', 'Watch the rest'),
            text: L("İşler arka planda sırayla yapılır ve kontrol edilir. Bir isteğin olunca proje sayfasındaki \"Reviewer'a yaz\" düğmesini kullan.",
                'The work is done and checked in the background, one task at a time. When you want something, use "Write to the reviewer" on the project\'s page.'),
          ),
          const SizedBox(height: 16),
          const Hairline(),
          const SizedBox(height: 16),
          Text(L('Ya da konuşarak kur', 'Or set it up by talking'), style: _head(context)),
          const SizedBox(height: 6),
          ChatSetup(model: model),
        ]),
      );
}

/// A project that is being set up: on its page until its reviewer has done it and its first questions are answered.
class ProjectSetupCard extends StatelessWidget {
  const ProjectSetupCard({super.key, required this.model, required this.project});

  final Model model;
  final String project;

  /// Being set up, or set up with its first questions open and no task yet.
  static bool shows(Model model, String project) {
    if (model.snap.mode(project) == 'off') return false;
    if (model.snap.unready.contains(project)) return true;
    final p = model.progress[project];
    final noTask = p == null || p.file.isEmpty || p.file == '-';
    final done = model.snap.reviewers[project]?.started != null;
    return done && noTask && openAsks(model, project) > 0;
  }

  static int openAsks(Model model, String project) => model.asks.where((a) => a.project == project && a.state == 'open' && !a.held).length;

  @override
  Widget build(BuildContext context) {
    final ready = !model.snap.unready.contains(project);
    final busy = model.snap.fire[project]?.busy ?? false;
    final n = openAsks(model, project);
    return FlCard(
      key: Key('setup-$project'),
      tint: tint(Look.amberRgb, 0.35),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        StepRow(
          n: 1,
          done: ready,
          title: ready ? L('Proje kuruldu', 'The project is set up') : L('Proje kuruluyor', 'The project is being set up'),
          text: ready
              ? ''
              : busy
                  ? L('Reviewer şu an çalışıyor; genelde 3–5 dakika sürer. Beklemen gerekmez.', 'The reviewer is at work; it usually takes 3 to 5 minutes. You need not wait.')
                  : L('Reviewer birkaç dakika içinde başlar.', 'The reviewer starts within a few minutes.'),
          children: [
            if (!ready && !busy) MacButton(L('Şimdi başlat', 'Start now'), key: Key('setup-start-$project'), onPressed: () => model.fireReviewer(project)),
          ],
        ),
        const SizedBox(height: 12),
        StepRow(
          n: 2,
          title: n > 0 ? L('$n soru cevabını bekliyor', n == 1 ? '1 question waits for your answer' : '$n questions wait for your answer') : L('Sonra soruları cevapla', 'Then answer the questions'),
          text: n > 0
              ? L('Kendi sözlerinle yaz. Cevaplayınca ilk görev birkaç dakika içinde hazırlanır.', 'Answer in your own words. The first task is readied within minutes after that.')
              : L('Ne yapmak istediğini şimdiden reviewer\'a yazabilirsin; aynı şeyi bir daha sormaz.', 'You can already write to the reviewer what you want; it will not ask the same again.'),
          children: [
            if (n > 0) MacButton(L('Cevapla', 'Answer'), key: Key('setup-answer-$project'), style: MacStyle.prominent, onPressed: () => model.openAsks(project)),
          ],
        ),
        const SizedBox(height: 12),
        const Hairline(),
        const SizedBox(height: 12),
        Text(L('Ya da konuşarak ilerle', 'Or go on by talking'), style: _head(context)),
        const SizedBox(height: 6),
        ChatSetup(model: model, project: project),
      ]),
    );
  }
}
