// Genel bakış, as on the Mac (3.0.112): what waits on the owner first (one line per project, the owner 30 Nov; what
// belongs to no project written out), the week in numbers, then each project as a card with its state, how it runs,
// its newest report, "Cevapla" when it has questions (it opens that project's questions, 29 Nov) and "Reviewer'a yaz".
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'attention.dart';
import 'look.dart';
import 'model.dart';
import 'records.dart';
import 'words.dart';

String agoText(int? seconds) => seconds == null ? '' : L('${fmtDur(seconds)} önce', '${fmtDur(seconds)} ago');

String modeName(String mode) => switch (mode) {
      'headless' => L('Arka planda', 'In the background'),
      'off' => L('Kapalı', 'Off'),
      _ => L("Terminal'de", 'In a terminal'),
    };

/// "Reviewer'a yaz": a message the project's reviewer reads in its next run (`flarmony msg add`).
Future<void> writeToReviewer(BuildContext context, Model model, String project) async {
  final text = TextEditingController();
  final send = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(L("$project · Reviewer'a yaz", '$project · Write to the reviewer')),
      content: SizedBox(
        width: 480,
        child: TextField(
          key: const Key('reviewer-message'),
          controller: text,
          autofocus: true,
          minLines: 4,
          maxLines: 10,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            hintText: L('Ne yapmasını, neye bakmasını istiyorsun?', 'What should it do or look at?'),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(L('Vazgeç', 'Cancel'))),
        FilledButton(key: const Key('reviewer-send'), onPressed: () => Navigator.pop(c, true), child: Text(L('Gönder', 'Send'))),
      ],
    ),
  );
  final t = text.text.trim();
  text.dispose();
  if (send == true && t.isNotEmpty) await model.writeReviewer(project, t);
}

class OverviewPage extends StatelessWidget {
  const OverviewPage({super.key, required this.model, required this.onAnswer, required this.onOpen});

  final Model model;

  /// Opens the questions page filtered to a project (the owner's click, the only way the page changes).
  final void Function(String project) onAnswer;

  /// Opens a project's page.
  final void Function(String project, {int tab}) onOpen;

  /// What needs the owner per project (and "" for the whole machine), the most urgent first.
  static Map<String, List<Attention>> perProject(List<Attention> att) {
    final m = <String, List<Attention>>{};
    for (final a in att.where((a) => a.severity != 'info')) {
      (m[a.project] ??= []).add(a);
    }
    return m;
  }

  String _headerLine() {
    final b = model.brief;
    final parts = <String>[
      if (b.now.isNotEmpty) b.now,
      L('${b.working} görev çalışıyor (aynı anda en fazla ${b.maxActive})', '${b.working} tasks running (at most ${b.maxActive} at a time)'),
      if (!b.dispInstalled) L('zamanlayıcı kurulu değil', 'the scheduler is not installed'),
      if (b.dispInstalled && b.dispAge != null) L('kontrol ${agoText(b.dispAge)} baktı', 'checked ${agoText(b.dispAge)}'),
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final b = model.brief;
    return ListView(padding: const EdgeInsets.fromLTRB(22, 22, 22, 90), children: [
      PageHeader(
        L('Genel bakış', 'Overview'),
        subtitle: _headerLine(),
        trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(L('Yeni görevler', 'New tasks'), style: TextStyle(fontSize: 11, color: Look.dim(context))),
          const SizedBox(height: 4),
          Seg<String>(
            keyPrefix: 'budget',
            value: b.budget,
            items: [('normal', L('Başlasın', 'Start')), ('tight', L('Yalnız öncelikli', 'Priority only')), ('stop', L('Beklesin', 'Hold'))],
            onPick: model.setBudget,
          ),
        ]),
      ),
      AttentionCard(model: model, onOpen: onOpen),
      WeekCard(model: model),
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 10),
        child: Text(L('Projeler', 'Projects'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Look.text(context))),
      ),
      if (model.projects.isEmpty)
        FlCard(
          child: Text(
            L('Henüz proje yok. Soldaki "Ekle" ile bir projenin klasörünü seç; reviewer\'ı kurulumu kendisi tamamlar ve sana uygulamada sorar.',
                'No project yet. Pick a project\'s folder with "Add" on the left; its reviewer finishes the setup by itself and asks you in the app.'),
            style: TextStyle(fontSize: 13, color: Look.dim(context)),
          ),
        ),
      LayoutBuilder(builder: (context, size) {
        final cols = math.max(1, math.min(4, ((size.maxWidth + 12) / (300 + 12)).floor()));
        final w = (size.maxWidth - 12 * (cols - 1)) / cols;
        final names = model.projects.map((p) => p.name).toList();
        return Wrap(spacing: 12, runSpacing: 12, children: [
          for (final p in model.projects)
            SizedBox(width: w, child: ProjectCard(model: model, project: p, names: names, onAnswer: onAnswer, onOpen: onOpen)),
        ]);
      }),
    ]);
  }
}

/// The first card: what needs the owner, or that nothing does.
class AttentionCard extends StatelessWidget {
  const AttentionCard({super.key, required this.model, required this.onOpen});

  final Model model;
  final void Function(String project, {int tab}) onOpen;

  @override
  Widget build(BuildContext context) {
    final items = model.brief.attention.where((a) => a.severity != 'info').toList();
    final open = model.asks.where((a) => a.state == 'open' && !a.held).toList();
    final per = <String, (int, int)>{}; // project: (open questions, alerts)
    for (final a in open) {
      final v = per[a.project] ?? (0, 0);
      per[a.project] = (v.$1 + 1, v.$2);
    }
    for (final a in items.where((a) => a.project.isNotEmpty && a.code != 'asks' && a.code != 'asksheld')) {
      final v = per[a.project] ?? (0, 0);
      per[a.project] = (v.$1, v.$2 + 1);
    }
    final system = items.where((a) => a.project.isEmpty && a.code != 'asks' && a.code != 'asksheld').toList();
    final needed = per.length + system.where((a) => a.rank <= 2).length;
    if (per.isEmpty && system.isEmpty) {
      return FlCard(
        tint: Look.greenSoft,
        child: Row(children: [
          const Icon(Icons.check_circle, color: Look.green, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Text(L('Her şey yolunda, senden bir şey beklenmiyor.', 'All is well, nothing is waiting on you.'),
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Look.text(context))),
          ),
        ]),
      );
    }
    final names = model.projects.map((p) => p.name).toList();
    final ps = per.keys.toList()..sort((x, y) => (per[y]!.$1 * 100 + per[y]!.$2).compareTo(per[x]!.$1 * 100 + per[x]!.$2));
    return FlCard(
      tint: needed > 0 ? Look.amberLine : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle(
          needed == 0
              ? L('Bilgi', 'Info')
              : needed == 1
                  ? L('Senden beklenen 1 şey var', '1 thing is waiting on you')
                  : L('Senden beklenen $needed şey var', '$needed things are waiting on you'),
          info: L('Bir projeye ait olanlar o projenin sayfasında; burada bir satır nerede olduğunu söyler. Hiçbir projeye ait olmayanlar (zamanlayıcı, limitler, bir durdurma) burada yazılı.',
              "What belongs to a project is on that project's page; here one line says where. What belongs to no project (the scheduler, the limits, a stop) is written out here."),
        ),
        if (ps.isNotEmpty)
          Wrap(key: const Key('wait-lines'), spacing: 8, runSpacing: 8, children: [
            for (final p in ps)
              InkWell(
                key: Key('wait-$p'),
                borderRadius: kPillRadius,
                onTap: () => onOpen(p),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: Look.field(context), borderRadius: kPillRadius),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Dot(projectColor(names, p), size: 7),
                    const SizedBox(width: 6),
                    Text(p, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Look.text(context))),
                    const SizedBox(width: 6),
                    Text(
                      [
                        if (per[p]!.$1 > 0) L('${per[p]!.$1} soru', '${per[p]!.$1} questions'),
                        if (per[p]!.$2 > 0) L('${per[p]!.$2} uyarı', '${per[p]!.$2} alerts'),
                      ].join(', '),
                      style: const TextStyle(fontSize: 12.5, color: Look.amber),
                    ),
                  ]),
                ),
              ),
          ]),
        for (final a in system) ...[
          if (a != system.first || ps.isNotEmpty) Divider(height: 22, color: Look.line(context)),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(a.icon, size: 18, color: toneColor(a.tone)),
            const SizedBox(width: 10),
            Expanded(child: Text(a.text, style: TextStyle(fontSize: 13, color: Look.text(context)))),
          ]),
        ],
      ]),
    );
  }
}

/// The week in numbers (flarmony score), across the projects.
class WeekCard extends StatelessWidget {
  const WeekCard({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) {
    final t = ScoreRow.total(model.score);
    if (t.tasks + t.asks == 0) return const SizedBox.shrink();
    final rate = t.acceptRate;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: FlCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle(L('Bu hafta', 'This week'),
              info: L('Son 7 gün, bütün projeler. Biten: raporu "done" diyen görevler / bütün görevler. Kabul: reviewer\'ın kabul ettiği görevlerin oranı. Geri dönen: kabul edilmeyen ya da geri aldırdığın işler. Çıkan iş: kabul edilen ve ürünün kodunu değiştiren görevler.',
                  'The last 7 days, all projects. Done: tasks whose report says "done" / all tasks. Accepted: the share the reviewer accepted. Came back: work not accepted or that you had reverted. Shipped: accepted tasks that changed the product\'s code.')),
          Row(children: [
            StatTile(value: '${t.done}/${t.tasks}', title: L('Biten', 'Done'), icon: Icons.check_circle_outline),
            const SizedBox(width: 10),
            StatTile(value: rate == null ? '–' : L('%$rate', '$rate%'), title: L('Kabul', 'Accepted'), icon: Icons.verified_outlined),
            const SizedBox(width: 10),
            StatTile(value: '${t.cameBack}', title: L('Geri dönen', 'Came back'), icon: Icons.undo),
            const SizedBox(width: 10),
            StatTile(value: '${t.shipped}', title: L('Çıkan iş', 'Shipped'), icon: Icons.inventory_2_outlined),
            const SizedBox(width: 10),
            StatTile(value: '${t.asks}', title: L('Soru', 'Questions'), icon: Icons.question_answer_outlined),
          ]),
        ]),
      ),
    );
  }
}

/// A project on the overview: its state, how it runs, its newest report, and what the owner can do from here.
class ProjectCard extends StatelessWidget {
  const ProjectCard({super.key, required this.model, required this.project, required this.names, required this.onAnswer, required this.onOpen});

  final Model model;
  final Project project;
  final List<String> names;
  final void Function(String project) onAnswer;
  final void Function(String project, {int tab}) onOpen;

  @override
  Widget build(BuildContext context) {
    final p = project.name;
    final b = model.brief;
    final st = b.states[p] ?? const ProjectState('', '', '');
    final asks = model.asks.where((a) => a.project == p && a.state == 'open' && !a.held).length;
    final pr = model.progress[p];
    return InkWell(
      key: Key('card-$p'),
      borderRadius: kRadius,
      onTap: () => onOpen(p),
      child: FlCard(
        tint: asks > 0 ? Look.amberLine : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Dot(projectColor(names, p)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(p,
                  overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Look.text(context))),
            ),
            StatePill(code: st.code, title: st.title),
          ]),
          const SizedBox(height: 10),
          Text(st.detail, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: Look.text(context))),
          const SizedBox(height: 10),
          Pill(modeName(b.mode(p)), icon: Icons.memory),
          if (pr != null && pr.title.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${L('Son rapor: ', 'Last report: ')}${pr.title}${pr.status.isEmpty ? '' : ' · ${pr.status}'}${pr.age == null ? '' : ' · ${agoText(pr.age)}'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: Look.dim(context)),
              ),
            ),
          const SizedBox(height: 12),
          Row(children: [
            if (asks > 0) SmallButton(L('Cevapla', 'Answer'), key: Key('answer-$p'), accent: true, onPressed: () => onAnswer(p)),
            const Spacer(),
            SmallButton(L("Reviewer'a yaz", 'Write to the reviewer'),
                key: Key('write-$p'), icon: Icons.chat_bubble_outline, onPressed: () => writeToReviewer(context, model, p)),
          ]),
        ]),
      ),
    );
  }
}
