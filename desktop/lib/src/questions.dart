// Questions: the owner's rules (the Mac app's UIDEC list) hold here too —
// - the header and the project tabs stay in place; only the list under them scrolls (3 Dec);
// - choosing an option fills the answer box and sends nothing; what the owner wrote after it stays; a long option is
//   read whole (the box grows); only Send sends (29 Nov);
// - a question that comes in never changes the page (2 Dec; model.dart).
import 'package:flutter/material.dart';

import 'look.dart';
import 'model.dart';
import 'records.dart';
import 'words.dart';

class QuestionsPage extends StatefulWidget {
  const QuestionsPage({super.key, required this.model, this.filter = '', this.onFilter});

  final Model model;

  /// The project tab it opens on ("" for all), and where a tab the owner picks is kept.
  final String filter;
  final void Function(String project)? onFilter;

  @override
  State<QuestionsPage> createState() => _QuestionsPageState();
}

class _QuestionsPageState extends State<QuestionsPage> {
  late String filter = widget.filter; // a project, or "" for all
  final ScrollController scroll = ScrollController();

  @override
  void didUpdateWidget(QuestionsPage old) {
    super.didUpdateWidget(old);
    if (widget.filter != old.filter) filter = widget.filter; // "Cevapla" on a project
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.model;
    final open = m.asks.where((a) => a.state == 'open' && !a.held).toList();
    final names = <String>{for (final a in open) a.project}.toList()..sort();
    final shown = open.where((a) => filter.isEmpty || a.project == filter).toList();
    final all = m.projects.map((p) => p.name).toList();
    Widget tabPill(String key, String label, int n, bool on, Color? dot, VoidCallback tap) => InkWell(
          key: Key(key),
          borderRadius: kPillRadius,
          onTap: tap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: on ? Look.amberSoft : Look.field(context),
              borderRadius: kPillRadius,
              border: Border.all(color: on ? Look.amber : Look.line(context)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (dot != null) ...[Dot(dot, size: 7), const SizedBox(width: 6)],
              Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Look.text(context))),
              const SizedBox(width: 6),
              Pill('$n', color: Look.text(context)),
            ]),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // the header: in place, above the scrolling list
      Padding(
        key: const Key('questions-header'),
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PageHeader(L('Sorular', 'Questions'),
              subtitle: L("Reviewer'ların ve executor'ların sana soruları. Cevapladığın soru reviewer'ın bir sonraki turunda işlenir.",
                  "The questions your reviewers and executors ask you. An answer is taken up in the reviewer's next run.")),
          Wrap(spacing: 8, runSpacing: 8, children: [
            tabPill('asks-all', L('Hepsi', 'All'), open.length, filter.isEmpty, null, () => _pick('')),
            for (final n in names)
              tabPill('asks-$n', n, open.where((a) => a.project == n).length, filter == n, projectColor(all, n), () => _pick(n)),
          ]),
        ]),
      ),
      Divider(height: 1, color: Look.line(context)),
      Expanded(
        child: shown.isEmpty
            ? Center(child: Text(L('Açık soru yok.', 'No open question.'), style: TextStyle(color: Look.dim(context))))
            : ListView(
                key: const Key('questions-list'),
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 90),
                children: [
                  for (final a in shown) Padding(padding: const EdgeInsets.only(bottom: 12), child: AskCard(key: ValueKey(a.id), ask: a, model: m)),
                ],
              ),
      ),
    ]);
  }

  void _pick(String p) {
    setState(() => filter = p);
    widget.onFilter?.call(p);
    if (scroll.hasClients) scroll.jumpTo(0); // a new tab starts at the top
  }
}

class AskCard extends StatefulWidget {
  const AskCard({super.key, required this.ask, required this.model});

  final Ask ask;
  final Model model;

  @override
  State<AskCard> createState() => _AskCardState();
}

class _AskCardState extends State<AskCard> {
  final TextEditingController text = TextEditingController();
  bool sending = false;
  String result = '';

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.ask;
    final opts = parseOptions(a.options);
    final names = widget.model.projects.map((p) => p.name).toList();
    return FlCard(
      tint: Look.amberLine,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Dot(projectColor(names, a.project), size: 7),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              [a.project, a.qid, a.date, if (a.task.isNotEmpty && a.task != '-') a.task, if (a.risk == 'high') L('yüksek risk', 'high risk')].join(' · '),
              style: TextStyle(fontSize: 11.5, color: a.risk == 'high' ? Look.red : Look.dim(context)),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Text(a.question, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Look.text(context))),
        if (a.why.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(a.why, style: TextStyle(fontSize: 13, color: Look.dim(context)))),
        if (a.recommendation.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.lightbulb_outline, size: 15, color: Look.amber),
              const SizedBox(width: 6),
              Expanded(child: Text(L('Önerilen: ', 'Suggested: ') + a.recommendation, style: const TextStyle(fontSize: 13, color: Look.amber))),
            ]),
          ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final o in opts)
            Material(
              color: Look.field(context),
              borderRadius: kSmallRadius,
              child: InkWell(
                key: Key('option-${a.id}-${o.letter}'),
                borderRadius: kSmallRadius,
                // fills the box, sends nothing
                onTap: () => setState(() => text.text = pickOption(text.text, o, opts)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Text('${o.letter} · ${o.text}', softWrap: true, style: TextStyle(fontSize: 12.5, color: Look.text(context))),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: TextField(
              key: Key('answer-${a.id}'),
              controller: text,
              minLines: 1,
              maxLines: null, // grows with a long option
              onChanged: (_) => setState(() {}), // Send follows what is in the box
              style: TextStyle(fontSize: 13, color: Look.text(context)),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Look.field(context),
                border: const OutlineInputBorder(borderRadius: kSmallRadius, borderSide: BorderSide.none),
                hintText: L('Cevabın', 'Your answer'),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SmallButton(
            L('Gönder', 'Send'),
            key: Key('send-${a.id}'),
            accent: true,
            onPressed: sending || text.text.trim().isEmpty ? null : _send,
          ),
        ]),
        if (result.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(result, style: TextStyle(fontSize: 12.5, color: Look.dim(context)))),
      ]),
    );
  }

  Future<void> _send() async {
    setState(() => sending = true);
    final r = await widget.model.answer(widget.ask, text.text.trim());
    if (!mounted) return;
    setState(() {
      sending = false;
      result = r.code == 0 ? L('Gönderildi.', 'Sent.') : r.out.trim();
    });
  }
}
