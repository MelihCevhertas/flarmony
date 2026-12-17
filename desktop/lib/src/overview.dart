// Genel bakış as 3.0.112 drew it, on 3.0.115's model (PLAN-FLUTTER D1a): what waits on the owner first (one line per
// project, the owner 30 Nov; what belongs to no project written out), the week in numbers, then each project as a card
// with its state, how it runs, its newest report, "Cevapla" when it has questions (it opens that project's questions,
// 29 Nov) and "Reviewer'a yaz". D1b (3.0.116) draws it as the Mac app does.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'icons.dart';
import 'look.dart';
import 'model.dart';
import 'records.dart';
import 'words.dart';

String agoText(int? seconds) => seconds == null ? '' : L('${fmtDur(seconds)} önce', '${fmtDur(seconds)} ago');

/// "Reviewer'a yaz": a message the project's reviewer reads (`flarmony msg add`); with its API trigger set up the
/// reviewer starts at once.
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
  if (send == true && t.isNotEmpty) {
    final (added, msg) = await model.sendMessage(project, t);
    model.notify(msg, error: !added);
  }
}

class OverviewPage extends StatelessWidget {
  const OverviewPage({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) {
    final b = model.snap;
    return ListView(padding: const EdgeInsets.fromLTRB(22, 22, 22, 90), children: [
      PageHeader(
        L('Genel bakış', 'Overview'),
        subtitle: model.headerLine,
        trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(L('Yeni görevler', 'New tasks'), style: TextStyle(fontSize: Fonts.subheadline, color: Look.secondary(context))),
          const SizedBox(height: 4),
          Seg<String>(
            keyPrefix: 'budget',
            value: b.budget,
            items: [('normal', budgetName('normal')), ('tight', budgetName('tight')), ('stop', budgetName('stop'))],
            onPick: model.setBudget,
          ),
        ]),
      ),
      AttentionCard(model: model),
      WeekCard(model: model),
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 10),
        child: Text(L('Projeler', 'Projects'), style: TextStyle(fontSize: Fonts.title3, fontWeight: FontWeight.w600, color: Look.text(context))),
      ),
      if (model.projects.isEmpty)
        FlCard(
          child: Text(
            L('Henüz proje yok. Soldaki "Ekle" ile bir projenin klasörünü seç; reviewer\'ı kurulumu kendisi tamamlar ve sana uygulamada sorar.',
                'No project yet. Pick a project\'s folder with "Add" on the left; its reviewer finishes the setup by itself and asks you in the app.'),
            style: TextStyle(color: Look.secondary(context)),
          ),
        ),
      LayoutBuilder(builder: (context, size) {
        final cols = math.max(1, math.min(4, ((size.maxWidth + 12) / (300 + 12)).floor()));
        final w = (size.maxWidth - 12 * (cols - 1)) / cols;
        return Wrap(spacing: 12, runSpacing: 12, children: [
          for (final p in model.projects) SizedBox(width: w, child: ProjectCard(model: model, project: p)),
        ]);
      }),
    ]);
  }
}

/// The first card: what needs the owner, or that nothing does.
class AttentionCard extends StatelessWidget {
  const AttentionCard({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) {
    final items = model.allAttention.where((a) => a.severity != 'info').toList();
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
        tint: toneAt(context, Tone.good, 0.4),
        child: Row(children: [
          Icon(sf('checkmark.circle.fill'), color: Look.green(context), size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Text(L('Her şey yolunda, senden bir şey beklenmiyor.', 'All is well, nothing is waiting on you.'),
                style: TextStyle(fontSize: Fonts.title3, fontWeight: FontWeight.w600, color: Look.text(context))),
          ),
        ]),
      );
    }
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
          info: attentionInfo,
        ),
        if (ps.isNotEmpty)
          Wrap(key: const Key('wait-lines'), spacing: 8, runSpacing: 8, children: [
            for (final p in ps)
              InkWell(
                key: Key('wait-$p'),
                borderRadius: kPillRadius,
                onTap: () => model.openProject(p),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: Look.field(context), borderRadius: kPillRadius),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Dot(model.quotaColor(p), size: 7),
                    const SizedBox(width: 6),
                    Text(p, style: TextStyle(fontSize: Fonts.callout, fontWeight: FontWeight.w600, color: Look.text(context))),
                    const SizedBox(width: 6),
                    Text(
                      [
                        if (per[p]!.$1 > 0) L('${per[p]!.$1} soru', '${per[p]!.$1} questions'),
                        if (per[p]!.$2 > 0) L('${per[p]!.$2} uyarı', '${per[p]!.$2} alerts'),
                      ].join(', '),
                      style: const TextStyle(fontSize: Fonts.callout, color: Look.amber),
                    ),
                  ]),
                ),
              ),
          ]),
        for (final a in system) ...[
          if (a != system.first || ps.isNotEmpty) Divider(height: 22, color: Look.line(context)),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(sf(a.icon), size: 18, color: toneColor(context, a.tone)),
            const SizedBox(width: 10),
            Expanded(child: Text(a.text, style: TextStyle(color: Look.text(context)))),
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
    final t = model.score.total;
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
            StatTile(value: '${t.done}/${t.tasks}', title: L('Biten', 'Done'), icon: 'checkmark.circle'),
            const SizedBox(width: 10),
            StatTile(value: rate == null ? '–' : L('%$rate', '$rate%'), title: L('Kabul', 'Accepted'), icon: 'checkmark.seal'),
            const SizedBox(width: 10),
            StatTile(value: '${t.cameBack}', title: L('Geri dönen', 'Came back'), icon: 'arrow.uturn.backward'),
            const SizedBox(width: 10),
            StatTile(value: '${t.shipped}', title: L('Çıkan iş', 'Shipped'), icon: 'shippingbox'),
            const SizedBox(width: 10),
            StatTile(value: '${t.asks}', title: L('Soru', 'Questions'), icon: 'questionmark.bubble'),
          ]),
        ]),
      ),
    );
  }
}

/// A project on the overview: its state, how it runs, its newest report, and what the owner can do from here.
class ProjectCard extends StatelessWidget {
  const ProjectCard({super.key, required this.model, required this.project});

  final Model model;
  final ProjectItem project;

  @override
  Widget build(BuildContext context) {
    final p = project.name;
    final st = model.snap.state(p);
    final asks = model.asks.where((a) => a.project == p && a.state == 'open' && !a.held).length;
    final pr = model.progress[p];
    return InkWell(
      key: Key('card-$p'),
      borderRadius: kRadius,
      onTap: () => model.openProject(p),
      child: FlCard(
        tint: asks > 0 ? Look.amberLine : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Dot(model.quotaColor(p)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(p,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: Fonts.title3, fontWeight: FontWeight.w700, color: Look.text(context))),
            ),
            StatusBadge(title: st.title, icon: st.icon, tone: st.tone),
          ]),
          const SizedBox(height: 10),
          Text(st.detail, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: Look.text(context))),
          const SizedBox(height: 10),
          FlChip(modeName(model.snap.mode(p)), icon: modeIcon(model.snap.mode(p))),
          if (pr != null && pr.title.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${L('Son rapor: ', 'Last report: ')}${pr.title}${pr.status.isEmpty ? '' : ' · ${pr.status}'}${pr.age == null ? '' : ' · ${agoText(pr.age)}'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: Fonts.subheadline, color: Look.secondary(context)),
              ),
            ),
          const SizedBox(height: 12),
          Row(children: [
            if (asks > 0) SmallButton(L('Cevapla', 'Answer'), key: Key('answer-$p'), accent: true, onPressed: () => model.openAsks(p)),
            const Spacer(),
            SmallButton(L("Reviewer'a yaz", 'Write to the reviewer'),
                key: Key('write-$p'), icon: sf('bubble.left'), onPressed: () => writeToReviewer(context, model, p)),
          ]),
        ]),
      ),
    );
  }
}
