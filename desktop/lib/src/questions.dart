// The questions (macapp/Sources/Asks.swift `AsksTab`, `HeldAskRow`, `AskCard`). The owner's rules (the Mac app's
// UIDEC list) hold here too —
// - the title and the project tabs stay in place; only the questions under them scroll (3.0.67, 3 Dec 10:17);
// - an option fills the answer box and sends nothing; what the owner wrote after it stays; a long option is read whole
//   (the box grows to ten lines); only Send sends (29 Nov 14:08, 30 Nov);
// - a question that comes in never changes the page (3.0.63, 2 Dec; model.dart);
// - the question the overview opened is scrolled to and outlined; a held one opens its section first (3.0.35, 3.0.36).
import 'package:flutter/material.dart';

import 'icons.dart';
import 'look.dart';
import 'model.dart';
import 'records.dart';
import 'words.dart';

/// A project on the filter bar: its name and its open (now shown) questions.
typedef AskProject = ({String name, int open});

class QuestionsPage extends StatefulWidget {
  const QuestionsPage({super.key, required this.model});

  final Model model;

  @override
  State<QuestionsPage> createState() => _QuestionsPageState();
}

class _QuestionsPageState extends State<QuestionsPage> {
  bool showReplied = false;
  bool showHeld = false;
  final ScrollController scroll = ScrollController();

  /// Each open or held card's place, to scroll the focused one into view.
  final Map<String, GlobalKey> _cards = {};
  String? _focusSeen;
  String? _filterSeen;

  Model get model => widget.model;

  /// The project whose questions are shown ("*": all of them, by project); kept on this machine (3.0.31).
  String get filter => model.prefs.asksFilter;

  /// The question the overview opened (3.0.35): its card is scrolled to and outlined.
  String get focus => model.prefs.asksFocus;

  @override
  void dispose() {
    model.prefs.asksFocus = ''; // as the Mac app's onDisappear
    scroll.dispose();
    super.dispose();
  }

  static String get flowInfo => L(
      "Geldi: Flarmony'nin ilk gördüğü sorular. Senin cevabın: uygulamadan ya da sohbetten verdiklerin; bekleme, sorunun gelmesinden cevabına kadar geçen süre. Policy.conf'ta otomatik varsayılanı (ASK_DEFAULT_HOURS) kendin açmadıkça hiçbir soru senin yerine cevaplanmaz (27 Kasım): soru sen cevaplayana kadar açık kalır, reviewer o arada ona bağlı olmayan işlere devam eder. Düşük ve orta riskli sorular sana soru saatlerinde gelir (değiştirmediysen 09:00 ve 18:00), yüksek riskliler ve Flarmony'nin kendi soruları hemen. Haftalık bir sınır koymadıysan soru sayısına sınır yok.",
      "Came: the questions Flarmony first saw. Your answer: the ones you gave in the app or in a chat; waiting is the time from the question's arrival to your answer. Unless you turned on the automatic default in policy.conf (ASK_DEFAULT_HOURS), no question is answered for you (27 November): it stays open until you answer, and the reviewer goes on with the work that does not depend on it. Low and medium risk questions come to you at the question hours (09:00 and 18:00 if you did not change them), high-risk ones and Flarmony's own questions at once. There is no limit on the number of questions unless you set a weekly one.");

  /// The projects that have a question, in the sidebar's order, with their open (now shown) questions.
  List<AskProject> get askProjects {
    final names = model.asks.map((a) => a.project).toSet();
    final known = model.projects.map((p) => p.name).toList();
    final order = [...known.where(names.contains), ...(names.difference(known.toSet()).toList()..sort())];
    return [for (final n in order) (name: n, open: model.asks.where((a) => a.project == n && a.state == 'open' && !a.held).length)];
  }

  /// The filter in use: a project that has no question any more falls back to all.
  String get current => filter == '*' || model.asks.any((a) => a.project == filter) ? filter : '*';
  bool shown(AskItem a) => current == '*' || a.project == current;

  List<AskItem> get openAsks => model.asks.where((a) => a.state == 'open' && !a.held && shown(a)).toList();
  List<AskItem> get heldAsks => model.asks.where((a) => a.held && shown(a)).toList();
  List<AskItem> get repliedAsks => model.asks.where((a) => a.state == 'replied' && shown(a)).toList();

  void _pick(String key) => setState(() => model.prefs.asksFilter = key);

  /// A new tab starts its questions from the top; a focused question is scrolled to (after its section opened).
  void _follow() {
    final cur = current;
    if (_filterSeen != null && _filterSeen != cur) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.jumpTo(0);
      });
    }
    _filterSeen = cur;
    if (focus == _focusSeen) return;
    _focusSeen = focus;
    final key = focus;
    if (key.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!showHeld && model.asks.any((a) => a.id == key && a.held)) setState(() => showHeld = true); // 3.0.36: a held one too
      Future.delayed(const Duration(milliseconds: 200), () {
        final c = _cards[key]?.currentContext;
        if (!mounted || c == null) return;
        Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 250), curve: Curves.easeInOut);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    _follow();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _top(context),
      Divider(height: 1, thickness: 1, color: Look.line(context)),
      Expanded(
        child: SingleChildScrollView(
          key: const Key('questions-list'),
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _spaced(16, [
            ..._flowLine(context),
            if (model.asksUnread.isNotEmpty)
              FlCard(
                key: const Key('asks-unread'),
                tint: Look.orange(context),
                child: Text(
                    L('Soru dosyası okunamadı: ${model.asksUnread.join(', ')}. Bu projenin son okunan soruları gösteriliyor.',
                        'The questions file could not be read: ${model.asksUnread.join(', ')}. The questions read before are shown.'),
                    style: TextStyle(fontSize: Fonts.body, color: Look.text(context))),
              ),
            ..._openSection(context),
            ..._heldSection(context),
            ..._repliedSection(context),
          ])),
        ),
      ),
    ]);
  }

  static List<Widget> _spaced(double gap, List<Widget> l) => [
        for (var i = 0; i < l.length; i++) ...[if (i > 0) SizedBox(height: gap), l[i]],
      ];

  /// The fixed part: the page's title and the project tabs. Nothing in it grows with the data beyond the tabs' rows.
  Widget _top(BuildContext context) {
    final list = askProjects;
    return Padding(
      key: const Key('questions-header'),
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PageHeader(L('Sorular', 'Questions'),
            subtitle: L("Reviewer'ların ve executor'ların sana soruları. Cevapladığın soru reviewer'ın bir sonraki turunda işlenir.",
                "The reviewers' and executors' questions to you. A question you answer is handled in the reviewer's next run."),
            subtitleLines: 2),
        if (list.length > 1) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _chip(context, '*', L('Hepsi', 'All'), list.fold(0, (s, p) => s + p.open), null),
            for (final p in list) _chip(context, p.name, shownName(p.name), p.open, model.quotaColor(p.name)),
          ]),
        ],
      ]),
    );
  }

  Widget _chip(BuildContext context, String key, String title, int count, Color? color) {
    final on = current == key;
    return Tooltip(
      message: key == '*' ? L('Bütün projelerin soruları, proje proje', "Every project's questions, project by project") : L('Yalnız $key projesinin soruları', 'Only the questions of $key'),
      child: InkWell(
        key: Key(key == '*' ? 'asks-all' : 'asks-$key'),
        borderRadius: kPillRadius,
        onTap: () => _pick(key),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: on ? tint(Look.amberRgb, 0.18) : Look.primaryAt(context, 0.05),
            borderRadius: kPillRadius,
            border: Border.all(color: on ? Look.amber : Look.line(context)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (color != null) ...[Dot(color, size: 8), const SizedBox(width: 6)],
            Text(title, style: TextStyle(fontSize: Fonts.callout, fontWeight: on ? FontWeight.w600 : FontWeight.w400, color: Look.text(context))),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: count > 0 ? tint(Look.amberRgb, 0.3) : Look.primaryAt(context, 0.08), borderRadius: kPillRadius),
              child: Text('$count', style: TextStyle(fontSize: Fonts.caption, fontWeight: FontWeight.w600, color: Look.text(context))),
            ),
          ]),
        ),
      ),
    );
  }

  /// "Son 7 gün: …": the week's question flow, all projects together.
  List<Widget> _flowLine(BuildContext context) {
    final flow = model.stats.allAsks;
    if (flow.new7 + flow.byOwner + flow.byChat + flow.byDefault == 0) return const [];
    final style = TextStyle(fontSize: Fonts.callout, color: Look.secondary(context));
    return [
      Row(key: const Key('asks-flow'), children: [
        Icon(sf('chart.bar.xaxis'), size: 13, color: Look.secondary(context)),
        const SizedBox(width: 6),
        Flexible(child: Text(L('Son 7 gün: ', 'Last 7 days: ') + askFlowText(flow), style: style)),
        const SizedBox(width: 6),
        InfoButton(title: L('Soru akışı', 'Question flow'), text: flowInfo),
      ]),
    ];
  }

  Widget _placed(AskItem a, Widget card) => KeyedSubtree(key: _cards.putIfAbsent(a.id, GlobalKey.new), child: card);

  Widget _card(AskItem a) => _placed(a, AskCard(key: ValueKey('ask-${a.id}'), model: model, ask: a, focused: focus == a.id));

  List<Widget> _openSection(BuildContext context) {
    final open = openAsks;
    final cur = current;
    if (open.isEmpty) {
      if (model.asksUnread.any((p) => cur == '*' || cur == p)) return const []; // not known: no green card
      return [
        FlCard(
          key: const Key('asks-none'),
          tint: tint(Look.greenRgb(context), 0.35),
          child: Row(children: [
            const ToneIcon(icon: 'checkmark', tone: Tone.good, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                cur == '*'
                    ? L('Açık soru yok. Sorular sana soru saatlerinde gelir; yeni projenin ilk soruları ve yüksek riskliler hemen.',
                        "No open question. Questions come to you at the question hours; a new project's first ones and high-risk ones at once.")
                    : L('$cur projesinde açık soru yok.', 'No open question in $cur.'),
                style: TextStyle(fontSize: Fonts.body, color: Look.text(context)),
              ),
            ),
          ]),
        ),
      ];
    }
    if (cur != '*') return [for (final a in open) _card(a)];
    // all projects: one group per project, so a project's questions stay together
    return [
      for (final p in askProjects.where((p) => p.open > 0)) ...[
        Padding(
          key: Key('asks-group-${p.name}'),
          padding: const EdgeInsets.only(top: 6),
          child: Row(children: [
            Dot(model.quotaColor(p.name), size: 9),
            const SizedBox(width: 8),
            // the name and its count take the room left, so the button sits at the right edge (a Flexible beside a
            // Spacer would share that room with it)
            Expanded(
              child: Row(children: [
                Flexible(child: Text(shownName(p.name), style: TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w700, color: Look.text(context)))),
                const SizedBox(width: 8),
                Text(L('${p.open} soru', '${p.open} questions'), style: TextStyle(fontSize: Fonts.body, color: Look.secondary(context))),
              ]),
            ),
            MacButton(L('Yalnız bunu göster', 'Show only this one'), key: Key('asks-only-${p.name}'), style: MacStyle.borderless, onPressed: () => _pick(p.name)),
          ]),
        ),
        for (final a in open.where((a) => a.project == p.name)) _card(a),
      ],
    ];
  }

  List<Widget> _heldSection(BuildContext context) {
    final held = heldAsks;
    if (held.isEmpty) return const [];
    return [
      Disclosure(
        key: const Key('asks-held'),
        open: showHeld,
        onToggle: (v) => setState(() => showHeld = v),
        label: Text(
            L('Sonra gelecek sorular (${held.length}): soru saatini bekliyor; istersen şimdi cevaplayabilirsin',
                'Coming later (${held.length}): waiting for the question time; you can answer them now if you like'),
            style: TextStyle(fontSize: Fonts.body, color: Look.secondary(context))),
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _spaced(12, [
            for (final a in held) _placed(a, HeldAskRow(model: model, ask: a, focused: focus == a.id)),
          ])),
        ),
      ),
    ];
  }

  List<Widget> _repliedSection(BuildContext context) {
    final replied = repliedAsks;
    if (replied.isEmpty) return const [];
    return [
      Disclosure(
        key: const Key('asks-replied'),
        open: showReplied,
        onToggle: (v) => setState(() => showReplied = v),
        label: Text(L('Cevaplanan sorular, işlenmeyi bekliyor (${replied.length})', 'Answered, waiting to be handled (${replied.length})'),
            style: TextStyle(fontSize: Fonts.body, color: Look.secondary(context))),
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _spaced(12, [
            for (final a in replied) AskCard(key: ValueKey('ask-${a.id}'), model: model, ask: a),
          ])),
        ),
      ),
    ];
  }
}

/// A question Flarmony holds back for now (a question hour, the weekly cap): when it comes, and the card itself.
class HeldAskRow extends StatelessWidget {
  const HeldAskRow({super.key, required this.model, required this.ask, this.focused = false});

  final Model model;
  final AskItem ask;
  final bool focused;

  @override
  Widget build(BuildContext context) {
    final h = ask.heldUntil;
    final when = h == null ? '' : L(" · ${clockText(h)}'de gelecek", ' · comes at ${clockText(h)}');
    return Column(key: Key('held-${ask.id}'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${shownName(ask.project)} · ${ask.qid}$when', style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
      const SizedBox(height: 4),
      AskCard(model: model, ask: ask, focused: focused),
    ]);
  }
}

class AskCard extends StatefulWidget {
  const AskCard({super.key, required this.ask, required this.model, this.focused = false});

  final AskItem ask;
  final Model model;

  /// Opened from the overview's list (3.0.35): outlined so it stands out among the project's questions.
  final bool focused;

  @override
  State<AskCard> createState() => _AskCardState();
}

class _AskCardState extends State<AskCard> {
  late final TextEditingController text = TextEditingController(text: widget.model.drafts[widget.ask.id] ?? '');
  final FocusNode box = FocusNode();
  bool sending = false;

  @override
  void initState() {
    super.initState();
    text.addListener(_keep);
  }

  /// What is written stays while the card is away: another project's tab, a held question that comes (3.0.143).
  void _keep() {
    if (text.text.isEmpty) {
      widget.model.drafts.remove(widget.ask.id);
    } else {
      widget.model.drafts[widget.ask.id] = text.text;
    }
  }

  @override
  void dispose() {
    text.dispose();
    box.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.ask;
    final m = widget.model;
    final all = parseOptions(a.options);
    // one option is no choice ("A) Write it in your own words", with "Suggested: A"), and "-" says there is none: an open
    // question, the field alone (3.0.144)
    final open = all.length == 1 || (all.isEmpty && const ['', '-', '—'].contains(a.options.trim()));
    final opts = open ? const <AskOption>[] : all;
    final replied = a.state == 'replied';
    final unsaid = replied ? m.unsaid(a) : null; // whose decision it was is not known (3.0.131)
    final body = TextStyle(fontSize: Fonts.body, color: Look.text(context));
    return FlCard(
      tint: widget.focused ? Look.amber : (a.state == 'open' ? tint(Look.amberRgb, 0.6) : null),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _QuestionsPageState._spaced(10, [
        Row(children: [
          Dot(m.quotaColor(a.project), size: 8),
          const SizedBox(width: 8),
          Expanded(
            child: Text('${shownName(a.project)} · ${a.qid} · ${a.date}${a.task.isEmpty || a.task == '-' ? '' : ' · ${a.task}'}',
                style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
          ),
          if (replied) ...[
            const SizedBox(width: 8),
            unsaid == null
                ? StatusBadge(title: L('Cevaplandı · işlenecek', 'Answered · to be handled'), icon: 'checkmark', tone: Tone.good)
                : StatusBadge(title: L('Kararı kim verdi?', 'Who decided?'), icon: 'person.crop.circle.badge.questionmark', tone: Tone.warn),
          ],
          const SizedBox(width: 8),
          MacButton(L('Dosyada aç', 'Open in the file'), key: Key('ask-file-${a.id}'), style: MacStyle.borderless, onPressed: () => m.openAskFile(a.project)),
        ]),
        SelectableText(a.question, style: TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w700, color: Look.text(context))),
        if (a.why.isNotEmpty) SelectableText(a.why, style: TextStyle(fontSize: Fonts.body, color: Look.secondary(context))),
        if (a.recommendation.isNotEmpty && all.length != 1 && !const ['-', '—'].contains(a.recommendation))
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 1), child: Icon(sf('lightbulb'), size: 13, color: Look.amber)),
            const SizedBox(width: 6),
            Expanded(child: SelectableText(L('Önerilen: ', 'Suggested: ') + a.recommendation, style: const TextStyle(fontSize: Fonts.body, color: Look.amber))),
          ]),
        if (opts.isNotEmpty)
          Wrap(spacing: 8, runSpacing: 8, children: [for (final o in opts) _option(context, a, o, opts)])
        else if (!open)
          SelectableText(L('Seçenekler: ', 'Options: ') + a.options, style: body),
        if (replied && a.answer.isNotEmpty) SelectableText((unsaid == null ? L('Cevabın: ', 'Your answer: ') : L('Yazılan cevap: ', 'Answer as written: ')) + answerShown(a.answer),
              style: TextStyle(fontSize: Fonts.body, color: unsaid == null ? Look.green(context) : Look.text(context))),
        if (unsaid != null)
          Wrap(spacing: 8, runSpacing: 6, children: [
            MacButton(decidedByMe(), key: Key('mine-${a.id}'), onPressed: () => m.confirmAnswer(a.project, a.qid)),
            MacButton(decidedByTool(unsaid.b), key: Key('tool-${a.id}'), onPressed: () => m.reopenAsk(a.project, a.qid)),
          ]),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: MacField(
              fieldKey: Key('answer-${a.id}'),
              controller: text,
              focusNode: box,
              enabled: !sending, // what is written now would be lost when the answer is in (3.0.143)
              maxLines: 10, // a long option is read whole once picked (the owner, 30 Nov)
              hint: replied ? L('Cevabı değiştir', 'Change the answer') : (open ? L('Kendi sözlerinle yaz', 'Write it in your own words') : L('Cevabın', 'Your answer')),
              onChanged: (_) => setState(() {}), // Send follows what is in the box
            ),
          ),
          const SizedBox(width: 8),
          MacButton(L('Gönder', 'Send'), key: Key('send-${a.id}'), style: MacStyle.prominent, onPressed: sending || text.text.trim().isEmpty ? null : _send),
        ]),
      ])),
    );
  }

  /// 3.0.47 (the owner, 29 Nov 14:08: "no answer is saved until I press Send"): an option only fills the box; the owner
  /// can add to it or pick another, and Send saves it. Never send from here.
  Widget _option(BuildContext context, AskItem a, AskOption o, List<AskOption> opts) {
    final picked = text.text.startsWith('${o.letter}) ${o.text}');
    const r = BorderRadius.all(Radius.circular(6));
    return Tooltip(
      message: L("Seçeneği cevap kutusuna yazar; kaydetmez. İstersen arkasına ekle ya da başka seçenek seç, sonra Gönder'e bas.",
          'Puts the option in the answer box; nothing is saved. Add to it or pick another, then press Send.'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Container(
          decoration: BoxDecoration(
            color: picked ? tint(Look.amberRgb, 0.22) : Look.control(context),
            borderRadius: r,
            border: Border.all(color: picked ? Look.amber : Look.primaryAt(context, 0.15)),
            boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 1, offset: Offset(0, 1))],
          ),
          child: Material(
            color: const Color(0x00000000),
            child: InkWell(
              key: Key('option-${a.id}-${o.letter}'),
              borderRadius: r,
              onTap: sending
                  ? null
                  : () {
                      setState(() => text.text = pickOption(text.text, o, opts));
                      box.requestFocus();
                    },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                child: Text('${o.letter} · ${o.text}',
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.body, color: Look.text(context))),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _send() async {
    final m = widget.model, a = widget.ask;
    final sent = text.text;
    setState(() => sending = true);
    final ok = await m.answer(a.project, a.qid, sent, was: a.state, over: a.state == 'replied' ? a.answer : '');
    // its card may be gone by now; what was written since stays (3.0.146)
    if (ok && m.drafts[a.id] == sent) m.drafts.remove(a.id);
    if (!mounted) return;
    setState(() {
      sending = false;
      if (ok && text.text == sent) text.text = '';
    });
  }
}
