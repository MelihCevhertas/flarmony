// What waits on the owner in one project, written out at the top of its page (3.0.127; the owner, 28 Dec 2026: the
// overview's line said "1 uyarı" and no page said what it was): each alert in words, with its buttons under it. It is
// above the page's tabs, outside what scrolls, so its height has a ceiling whatever the data (3.0.58, 3.0.110): at
// most three alerts of at most two lines each (the whole text on hover), the rest counted in one line. An answer that
// did not come from the owner (3.0.131) adds two lines of one row each: the question and the answer as written.
import 'package:flutter/material.dart';

import 'look.dart';
import 'messages.dart';
import 'model.dart';
import 'records.dart';
import 'words.dart';

/// The project's alerts its page writes out: not its questions (their own tab), and not what the header's state and
/// buttons already say (runs that fall over, a Terminal session that is closed or does not answer).
List<AttentionItem> projectAlerts(Model model, String project) {
  final state = model.snap.state(project).code;
  return [
    for (final i in model.allAttention)
      if (i.project == project &&
          !const {'asks', 'asksheld'}.contains(i.code) &&
          !(const {'failing', 'nosession', 'notick'}.contains(i.code) && i.code == state))
        i,
  ];
}

class ProjectAlerts extends StatelessWidget {
  const ProjectAlerts({super.key, required this.model, required this.project, required this.onSection});

  final Model model;
  final String project;

  /// Opens one of the page's tabs (the tests, the work).
  final void Function(String section) onSection;

  static const maxRows = 3;

  @override
  Widget build(BuildContext context) {
    final all = projectAlerts(model, project);
    if (all.isEmpty) return const SizedBox.shrink();
    final shown = all.take(maxRows).toList();
    final rest = all.skip(maxRows).toList();
    return Container(
      key: const Key('project-alerts'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: toneAt(context, all.first.tone, 0.06),
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        border: Border.all(color: toneAt(context, all.first.tone, 0.45)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < shown.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _row(context, shown[i], _tag(shown[i], shown)),
        ],
        if (rest.isNotEmpty) ...[
          const SizedBox(height: 8),
          Tooltip(
            message: [for (final a in rest) '• ${a.text}'].join('\n'),
            child: Text(L('ve ${rest.length} uyarı daha (üstüne gel)', 'and ${rest.length} more (hover)'),
                key: const Key('project-alerts-more'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
          ),
        ],
      ]),
    );
  }

  /// What an alert's keys are made of: its code, and what it is about when the page has two of its kind (3.0.131: three
  /// answers that did not come from the owner had the same key; a debug build stopped drawing there).
  static String _tag(AttentionItem item, List<AttentionItem> shown) =>
      shown.where((o) => o.code == item.code).length > 1 ? '${item.code}-${item.a}' : item.code;

  Widget _row(BuildContext context, AttentionItem item, String tag) {
    final buttons = _buttons(context, item, tag);
    return Row(key: Key('alert-$tag'), crossAxisAlignment: CrossAxisAlignment.start, children: [
      ToneIcon(icon: item.icon, tone: item.tone, size: 24),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Tooltip(
            message: item.text,
            child: Text(item.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.body, color: Look.text(context))),
          ),
          if (item.code == 'untracked' && (item.c.isNotEmpty || item.d.isNotEmpty)) ...[
            const SizedBox(height: 3),
            _detail(context, '$tag-question', L('Soru: ', 'Question: ') + item.c),
            _detail(context, '$tag-answer',
                L('Yazılan cevap: ', 'Answer as written: ') + (item.d.isEmpty ? L('(boş; soru kapatılmış)', '(empty; the question was closed)') : item.d)),
          ],
          if (buttons.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 6, children: buttons),
          ],
        ]),
      ),
    ]);
  }

  /// One row under an alert's words: cut where the page ends, whole on hover.
  Widget _detail(BuildContext context, String id, String text) => Tooltip(
        message: text,
        child: Text(text,
            key: Key('alert-detail-$id'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
      );

  /// The alert's buttons on the project's own page (the overview's AttentionActions open this page instead).
  List<Widget> _buttons(BuildContext context, AttentionItem item, String tag) {
    final p = project;
    MacButton b(String id, String label, VoidCallback onPressed, {bool prominent = false}) =>
        MacButton(label, key: Key('alert-$tag-$id'), onPressed: onPressed, style: prominent ? MacStyle.prominent : MacStyle.bordered);
    switch (item.code) {
      case 'gate':
        return [
          b('output', L('Çıktıyı aç', 'Open the output'), () => model.openGateReport(p)),
          b('write', L("Reviewer'a yaz", 'Write to the reviewer'), () => showMessagesSheet(context, model, p)),
        ];
      case 'gatebroken':
        return [b('tests', L('Testlere git', 'Go to the tests'), () => onSection('reviewer'))];
      case 'secret':
        return [b('ask', L('Soruya git', 'Go to the question'), () => model.openAsks(p), prominent: true)];
      case 'untracked':
        // 3.0.131 (the owner, 30 Dec 2026): "Soruya git" led nowhere, the question is not open; the owner says who
        // decided: they (the answer is theirs, the reviewer applies it) or the tool (the question opens again)
        return [
          b('mine', decidedByMe(), () => model.confirmAnswer(p, item.a)),
          b('tool', decidedByTool(item.b), () => model.reopenAsk(p, item.a)),
        ];
      case 'idle':
        return [
          b('write', L("Reviewer'a yaz", 'Write to the reviewer'), () => showMessagesSheet(context, model, p)),
          b('off', L('Projeyi kapat', 'Turn the project off'), () => model.setMode(p, 'off')),
        ];
      case 'offreviewer':
        return [b('claude', L("Claude'u aç", 'Open Claude'), model.openClaude)];
      case 'reviewersilent':
        // one on this machine is Flarmony's own to start; one in Claude's cloud is a scheduled task in the Claude app
        return item.b == 'local'
            ? [
                b('fire', L("Reviewer'ı başlat", 'Start the reviewer'), () => model.fireReviewer(p), prominent: true),
                b('events', L('Olaylara git', 'Go to Events'), () => model.tab = 3),
              ]
            : [b('claude', L("Claude'u aç", 'Open Claude'), model.openClaude)];
      case 'tasksfail':
        return [b('work', L('İşlere git', 'Go to the work'), () => onSection('work'))];
      case 'stuck':
      case 'heldstuck':
        return [b('now', L('Şimdi başlat', 'Start now'), () => model.runNow(p), prominent: true)];
      case 'dryrun':
        return [b('dryrun', L('Deneme modunu kapat', 'Turn trial mode off'), () => model.setDryRun(p, false))];
      default:
        return const [];
    }
  }
}
