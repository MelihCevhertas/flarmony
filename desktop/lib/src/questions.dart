// Questions: the owner's rules (the Mac app's UIDEC list) hold here too —
// - the header and the project tabs stay in place; only the list under them scrolls (3 Dec);
// - choosing an option fills the answer box and sends nothing; what the owner wrote after it stays; a long option is
//   read whole (the box grows); only Send sends (29 Nov);
// - a question that comes in never changes the page (2 Dec; model.dart).
import 'package:flutter/material.dart';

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
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // the header: in place, above the scrolling list
      Padding(
        key: const Key('questions-header'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(L('Sorular', 'Questions'), maxLines: 2, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            ChoiceChip(
                label: Text(L('Hepsi (${open.length})', 'All (${open.length})')),
                selected: filter.isEmpty,
                onSelected: (_) => _pick('')),
            for (final n in names)
              ChoiceChip(
                  label: Text('$n (${open.where((a) => a.project == n).length})'),
                  selected: filter == n,
                  onSelected: (_) => _pick(n)),
          ]),
        ]),
      ),
      const Divider(height: 1),
      Expanded(
        child: shown.isEmpty
            ? Center(child: Text(L('Açık soru yok.', 'No open question.')))
            : ListView(
                key: const Key('questions-list'),
                controller: scroll,
                padding: const EdgeInsets.all(16),
                children: [for (final a in shown) AskCard(key: ValueKey(a.id), ask: a, model: m)],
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${a.project} · ${a.qid}${a.risk == 'high' ? L(' · yüksek risk', ' · high risk') : ''}',
              style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 4),
          Text(a.question, style: Theme.of(context).textTheme.titleMedium),
          if (a.why.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(a.why)),
          if (a.recommendation.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 4), child: Text(L('Öneri: ', 'Suggested: ') + a.recommendation)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final o in opts)
              OutlinedButton(
                key: Key('option-${a.id}-${o.letter}'),
                // fills the box, sends nothing
                onPressed: () => setState(() => text.text = pickOption(text.text, o, opts)),
                child: Text(o.label, softWrap: true),
              ),
          ]),
          const SizedBox(height: 8),
          TextField(
            key: Key('answer-${a.id}'),
            controller: text,
            minLines: 1,
            maxLines: null, // grows with a long option
            onChanged: (_) => setState(() {}), // Send follows what is in the box
            decoration: InputDecoration(border: const OutlineInputBorder(), hintText: L('Cevabın', 'Your answer')),
          ),
          const SizedBox(height: 8),
          Row(children: [
            FilledButton(
              key: Key('send-${a.id}'),
              onPressed: sending || text.text.trim().isEmpty ? null : _send,
              child: Text(L('Gönder', 'Send')),
            ),
            const SizedBox(width: 12),
            if (result.isNotEmpty) Expanded(child: Text(result)),
          ]),
        ]),
      ),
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
