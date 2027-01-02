// The audit's own page (macapp/Sources/Audit.swift `AuditTab`, `SpotCheckCard`, `SpotCheckRow`, `TextLines`; the owner,
// 30 Nov 2026: "make a new sidebar page with the details there"; 3.0.99: each project its own auditor and share): the
// picks of the last 7 days with their ratings, each project's auditor (set on its Settings tab), the last 30 days'
// ratings, and how it works. The owner's rating always wins.
import 'package:flutter/material.dart';

import 'look.dart';
import 'model.dart';
import 'records.dart';
import 'tasks.dart';
import 'words.dart';

class AuditPage extends StatelessWidget {
  const AuditPage({super.key, required this.model});

  final Model model;

  /// "Codex · gpt-6.2-astra · %5", "Sen · %5", "Kapalı".
  String auditorLine(String p) {
    final ps = model.snap.projSet[p];
    if (ps == null || ps.auditor.isEmpty || ps.auditor == 'off') return L('Kapalı', 'Off');
    return '${motorLabel(ps.auditor)}${ps.auditorModel.isEmpty ? '' : ' · ${ps.auditorModel}'} · %${ps.auditPct ?? 5}';
  }

  /// The project's page, its Settings tab.
  void openSettings(String p) {
    model.prefs.projectSection = 'settings';
    model.openProject(p);
  }

  String get subtitle {
    final on = model.projects.where((p) {
      final a = model.snap.projSet[p.name]?.auditor ?? '';
      return p.name != 'drill' && a.isNotEmpty && a != 'off';
    }).length;
    final w = model.auditWaitingCount;
    return L('$on projede denetim açık', 'Audit on in $on projects') + (w > 0 ? L(' · $w görev senin notunu bekliyor', ' · $w tasks wait for your rating') : '');
  }

  @override
  Widget build(BuildContext context) {
    final t = model.score.total;
    final head = TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(context));
    final secondary = TextStyle(fontSize: Fonts.body, color: Look.secondary(context));
    final cards = <Widget>[
      PageHeader(L('Denetim', 'Audit'), subtitle: subtitle),
      if (model.snap.ratePicks.isEmpty)
        FlCard(
          key: const Key('audit-none'),
          child: Text(
              L("Son 7 günde denetime seçilmiş görev yok. Reviewer'ın kabul ettiği görevler, denetçisi olan projelerde oranına göre seçilir.",
                  "No task picked for the audit in the last 7 days. In projects with an auditor, accepted tasks are picked at that project's share."),
              style: secondary),
        )
      else
        SpotCheckCard(model: model),
      FlCard(
        key: const Key('audit-auditors'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(L('Projelerin denetçileri', "The projects' auditors"), style: head),
          for (final p in model.projects.map((p) => p.name).where((n) => n != 'drill')) ...[
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text(shownName(p), style: TextStyle(fontSize: Fonts.body, color: Look.text(context)))),
              Text(auditorLine(p), style: secondary),
              const SizedBox(width: 8),
              MacButton(L('Ayarlar', 'Settings'), key: Key('audit-settings-$p'), onPressed: () => openSettings(p)),
            ]),
          ],
          const SizedBox(height: 8),
          Text(L('Denetçi ve oran her projenin sayfasında, Ayarlar sekmesinde seçilir.', "The auditor and the share are chosen on each project's page, under Settings."),
              style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
        ]),
      ),
      FlCard(
        key: const Key('audit-month'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(L('Son 30 gün', 'The last 30 days'), style: head),
          const SizedBox(height: 8),
          Text(L('İyi ${t.good} · İdare eder ${t.okay} · Kötü ${t.bad}', 'Good ${t.good} · Okay ${t.okay} · Bad ${t.bad}'),
              style: TextStyle(fontSize: Fonts.body, color: Look.text(context))),
          const SizedBox(height: 8),
          Text(
              L('Bunların ${t.aiGood + t.aiOkay} tanesi denetçilerin notu; ${t.aiWaiting} tanesi senin notunu bekliyor.',
                  "${t.aiGood + t.aiOkay} of them are the auditors'; ${t.aiWaiting} wait for your rating."),
              style: secondary),
        ]),
      ),
      FlCard(
        key: const Key('audit-how'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(L('Nasıl işler', 'How it works'), style: head),
          const SizedBox(height: 6),
          Text(spotCheckInfo, style: secondary),
        ]),
      ),
    ];
    return SingleChildScrollView(
      key: const Key('audit'),
      padding: const EdgeInsets.all(22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < cards.length; i++) ...[if (i > 0) const SizedBox(height: 18), cards[i]],
      ]),
    );
  }
}

/// The audit's picks of the last 7 days, each rated by its project's auditor; the owner can rate any of them at any time.
class SpotCheckCard extends StatelessWidget {
  const SpotCheckCard({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) {
    final picks = model.snap.ratePicks;
    return FlCard(
      key: const Key('audit-picks'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text(L('Son 7 günde seçilenler', 'Picked in the last 7 days'), style: TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(context))),
          const SizedBox(width: 4),
          InfoButton(title: L('Denetim', 'Audit'), text: spotCheckInfo),
          const Spacer(),
          Text(L('${picks.length} görev', '${picks.length} tasks'), style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
        ]),
        for (var i = 0; i < picks.length; i++) ...[
          const SizedBox(height: 10),
          SpotCheckRow(key: ValueKey('pick-${picks[i].project}-${picks[i].task}'), model: model, pick: picks[i]),
          if (i < picks.length - 1) ...[const SizedBox(height: 10), const Hairline()],
        ],
      ]),
    );
  }
}

class SpotCheckRow extends StatefulWidget {
  const SpotCheckRow({super.key, required this.model, required this.pick});

  final Model model;
  final RatePick pick;

  @override
  State<SpotCheckRow> createState() => _SpotCheckRowState();
}

class _SpotCheckRowState extends State<SpotCheckRow> {
  bool openSummary = false;
  bool openAudit = false;
  String? summary;
  String? audit;
  String _loaded = '';

  Model get model => widget.model;
  RatePick get pick => widget.pick;

  String? get folder {
    for (final p in model.projects) {
      if (p.name == pick.project) return '${p.path}/${p.reports}';
    }
    return null;
  }

  /// The reviewer's summary for the owner (3.0.20) and the auditor's answer (3.0.29), read when the pick changes, not
  /// at every drawing (3.0.31).
  Future<void> load() async {
    final key = '${pick.project}/${pick.task}/${pick.state}/${pick.rating}/${pick.by}';
    if (key == _loaded) return;
    _loaded = key;
    final f = folder;
    final s = f == null ? null : await model.host.read('$f/ozet/${pick.task}.md');
    final a = f == null ? null : await model.host.read('$f/denetim/${pick.task}.md');
    if (!mounted) return;
    setState(() {
      summary = s;
      audit = a;
    });
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(SpotCheckRow old) {
    super.didUpdateWidget(old);
    load();
  }

  /// "Denetçi: Codex · model", "Denetçi: sen", "Denetim kapalı" for the pick's project (3.0.73).
  String get pickAuditor => switch (pick.auditor) {
        'off' => L('Denetim kapalı', 'Audit off'),
        'owner' => L('Denetçi: sen', 'Auditor: you'),
        _ => L('Denetçi: ${auditorName(pick.auditor)}', 'Auditor: ${auditorName(pick.auditor)}') + (pick.model.isEmpty ? '' : ' · ${pick.model}'),
      };

  String get statusLine {
    final who = auditorName(pick.by);
    final ai = auditorName(pick.auditor.isEmpty ? 'codex' : pick.auditor); // a brief before 3.0.73 had only Codex
    switch (pick.state) {
      case 'done':
        return isOwner(pick.by)
            ? L('Senin notun: ${ratingName(pick.rating)}.', 'Your rating: ${ratingName(pick.rating)}.')
            : L('$who notu: ${ratingName(pick.rating)}. İstersen değiştir; senin notun öne geçer.', "$who's rating: ${ratingName(pick.rating)}. Change it if you like; your rating comes first.");
      case 'wait':
        return L('$who "kötü" dedi; senin cevabını bekliyor', '$who said "bad"; waiting for your answer') +
            (pick.question.isEmpty ? '' : L(" (${pick.question}, Sorular'da)", ' (${pick.question}, in Questions)')) +
            L('. Buradan da puanlayabilirsin; senin notun son not olur.', '. You can rate it here too; your rating is the final one.');
      case 'running':
        return L('$ai şu an puanlıyor.', '$ai is rating it now.');
      case 'queued':
        return L("$ai puanlayacak (reviewer'ın özeti gelince ya da en geç iki saat sonra).", "$ai will rate it (when the reviewer's summary comes, or two hours later at the latest).");
      case 'failed':
        return L('$ai bu görevi puanlayamadı; sen puanla.', '$ai could not rate this task; rate it yourself.');
      case 'off':
        return L('Bu projede denetim kapalı (seçim kapatılmadan önce yapıldı). İstersen sen puanla.', 'The audit is off for this project (it was picked before). Rate it yourself if you like.');
      default:
        return L('Senin puanını bekliyor.', 'Waiting for your rating.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = folder;
    final caption = TextStyle(fontSize: Fonts.caption, color: Look.secondary(context));
    final reasons = (audit ?? '').split('\n').where((l) => l.trim().isNotEmpty && !l.startsWith('RATING:')).toList();
    final sum = summary ?? '';
    final chipColor = pick.rating == 'bad' ? Look.red(context) : (pick.rating == 'good' ? Look.green(context) : Look.orange(context));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        // the name, the task and who rated it take the room left; the buttons stay at the right edge
        Expanded(
          child: Row(children: [
            Flexible(child: Text(shownName(pick.project), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.body, color: Look.secondary(context)))),
            const SizedBox(width: 10),
            TaskIdButton(id: pick.task, name: pick.task, openReport: f == null ? null : () => model.reveal('$f/task_${pick.task}.md')),
            if (pick.rating.isNotEmpty) ...[
              const SizedBox(width: 10),
              FlChip('${auditorName(pick.by)}: ${ratingName(pick.rating)}', icon: isOwner(pick.by) ? 'person.fill' : 'sparkles', color: chipColor),
            ],
            if (pick.auditor.isNotEmpty) ...[
              // who rates it: its project's auditor (3.0.73)
              const SizedBox(width: 10),
              Flexible(child: Text(pickAuditor, maxLines: 1, overflow: TextOverflow.ellipsis, style: caption)),
            ],
          ]),
        ),
        for (final r in const ['good', 'ok', 'bad']) ...[
          const SizedBox(width: 6),
          MacButton(
            switch (r) { 'good' => L('İyi', 'Good'), 'ok' => L('İdare eder', 'Okay'), _ => L('Kötü', 'Bad') },
            key: Key('rate-${pick.project}-${pick.task}-$r'),
            style: isOwner(pick.by) && pick.rating == r ? MacStyle.prominent : MacStyle.bordered,
            onPressed: () => model.rate(pick.project, pick.task, r),
          ),
        ],
      ]),
      const SizedBox(height: 6),
      Text(statusLine,
          key: Key('pick-status-${pick.project}-${pick.task}'),
          style: TextStyle(fontSize: Fonts.caption, color: pick.state == 'wait' || pick.state == 'failed' ? Look.orange(context) : Look.secondary(context))),
      if (reasons.isNotEmpty) ...[
        // the AI auditor's answer, also once the owner rated the task themselves
        const SizedBox(height: 6),
        Disclosure(
          key: Key('pick-reasons-${pick.project}-${pick.task}'),
          open: openAudit,
          onToggle: (v) => setState(() => openAudit = v),
          label: Text(L('Denetçinin gerekçesi', "The auditor's reasons"), style: TextStyle(fontSize: Fonts.caption, color: Look.text(context))),
          child: TextLines(lines: reasons),
        ),
      ],
      const SizedBox(height: 6),
      if (sum.trim().isNotEmpty)
        Disclosure(
          key: Key('pick-summary-${pick.project}-${pick.task}'),
          open: openSummary,
          onToggle: (v) => setState(() => openSummary = v),
          label: Text(L('Özet', 'Summary'), style: TextStyle(fontSize: Fonts.caption, color: Look.text(context))),
          child: TextLines(lines: sum.split('\n').where((l) => l.trim().isNotEmpty).toList()),
        )
      else
        Text(
            L('Özeti henüz yok: reviewer bir sonraki turda yazar. O zamana kadar görev numarasından raporu açabilirsin.',
                'No summary yet: the reviewer writes it in its next run. Until then you can open the report from the task number.'),
            style: caption),
    ]);
  }
}

/// A short Markdown text, one line under another ("# " lines as the title; **bold** and `code` inside a line, as the
/// Mac app's LocalizedStringKey draws them).
class TextLines extends StatelessWidget {
  const TextLines({super.key, required this.lines});

  final List<String> lines;

  /// "a **b** `c`" as spans: bold between double stars, monospace between backticks.
  static List<TextSpan> spans(String line, TextStyle base) {
    final out = <TextSpan>[];
    var bold = false, code = false;
    final buf = StringBuffer();
    void flush() {
      if (buf.isEmpty) return;
      out.add(TextSpan(
          text: buf.toString(), style: base.copyWith(fontWeight: bold ? FontWeight.w600 : base.fontWeight, fontFamily: code ? 'monospace' : base.fontFamily)));
      buf.clear();
    }

    for (var i = 0; i < line.length; i++) {
      if (!code && line.startsWith('**', i)) {
        flush();
        bold = !bold;
        i++;
      } else if (line[i] == '`') {
        flush();
        code = !code;
      } else {
        buf.write(line[i]);
      }
    }
    flush();
    return out;
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: SelectionArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < lines.length; i++) ...[
              if (i > 0) const SizedBox(height: 4),
              Text.rich(TextSpan(
                  children: spans(
                      lines[i].startsWith('# ') ? lines[i].substring(2) : lines[i],
                      TextStyle(fontSize: Fonts.callout, fontWeight: lines[i].startsWith('# ') ? FontWeight.w600 : FontWeight.w400, color: Look.text(context))))),
            ],
          ]),
        ),
      );
}
