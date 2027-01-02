// "Reviewer'a yaz": the messages to a project's reviewer and its answers (macapp/Sources/Tasks.swift MessagesSheet;
// PLAN-FLUTTER D1b). The overview's cards and the project's page open it.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'clock.dart';
import 'look.dart';
import 'model.dart';
import 'records.dart';
import 'words.dart';

Future<void> showMessagesSheet(BuildContext context, Model model, String project) => showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        backgroundColor: Look.card(c),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
        child: SizedBox(width: 660, height: 640, child: MessagesSheet(model: model, project: project)),
      ),
    );

class MessagesSheet extends StatefulWidget {
  const MessagesSheet({super.key, required this.model, required this.project});

  final Model model;
  final String project;

  @override
  State<MessagesSheet> createState() => _MessagesSheetState();
}

class _MessagesSheetState extends State<MessagesSheet> {
  final text = TextEditingController();
  final scroll = ScrollController();
  String result = '';
  bool sending = false;

  @override
  void initState() {
    super.initState();
    text.addListener(() => setState(() {}));
    // the newest message in sight when the sheet opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
    });
  }

  @override
  void dispose() {
    text.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (sending || text.text.trim().isEmpty) return;
    setState(() => sending = true);
    final sent = text.text;
    final (ok, msg) = await widget.model.sendMessage(widget.project, sent);
    if (!mounted) return;
    setState(() {
      sending = false;
      result = msg;
      if (ok && text.text == sent) text.clear(); // what was written meanwhile is the next message (3.0.146)
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.model,
        builder: (context, _) {
          final model = widget.model;
          final project = widget.project;
          final msgs = model.snap.messages[project] ?? const <MessageItem>[];
          final fire = model.snap.fire[project] ?? const FireInfo();
          final label = (model.snap.reviewers[project]?.id ?? '').split(' - ').first;
          final taskName = label.isEmpty ? '$project reviewer' : label;
          final caption = TextStyle(fontSize: Fonts.caption, color: Look.secondary(context));
          final canSend = !sending && text.text.trim().isNotEmpty;
          return Padding(
            key: const Key('messages'),
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(
                  child: Text(L("${shownName(project)} · reviewer'a mesaj", '${shownName(project)} · message to the reviewer'),
                      style: TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(context))),
                ),
                MacButton(L('Kapat', 'Close'), key: const Key('messages-close'), onPressed: () => Navigator.pop(context)),
              ]),
              const SizedBox(height: 10),
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 240),
                  child: SingleChildScrollView(
                    controller: scroll,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (msgs.isEmpty)
                        Text(L('Henüz mesaj yok. Reviewer okuduğunda cevabı burada görünür.', 'No message yet. When the reviewer reads it, its answer shows here.'),
                            style: TextStyle(color: Look.secondary(context))),
                      for (var i = 0; i < msgs.length; i++) ...[
                        if (i > 0) const SizedBox(height: 12),
                        _message(context, msgs[i], caption),
                      ],
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(children: [
                MacButton(L('Ne durumdayız?', 'Where are we?'), key: const Key('msg-status'), onPressed: () => text.text = L('Ne durumdayız?', 'Where are we?')),
                const SizedBox(width: 8),
                MacButton(L('Sıradaki işleri öner', 'Suggest the next work'),
                    key: const Key('msg-next'),
                    onPressed: () => text.text = L('Sıradaki işler için öneri yaz; ben onaylayayım.', 'Write a suggestion for the next work; I will approve it.')),
              ]),
              const SizedBox(height: 10),
              CallbackShortcuts(
                bindings: {
                  SingleActivator(LogicalKeyboardKey.enter, meta: Platform.isMacOS, control: !Platform.isMacOS): _send,
                },
                child: Container(
                  height: 70,
                  decoration: BoxDecoration(
                    color: Look.field(context),
                    borderRadius: const BorderRadius.all(Radius.circular(4)),
                    border: Border.all(color: tint(Look.grayRgb, 0.4)),
                  ),
                  child: TextField(
                    key: const Key('reviewer-message'),
                    controller: text,
                    autofocus: true,
                    expands: true,
                    maxLines: null,
                    style: TextStyle(fontSize: Fonts.body, color: Look.text(context)),
                    decoration: const InputDecoration(isCollapsed: true, border: InputBorder.none, contentPadding: EdgeInsets.all(5)),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                MacButton(sending ? L('Gönderiliyor…', 'Sending…') : L('Gönder', 'Send'), key: const Key('reviewer-send'), onPressed: canSend ? _send : null),
                const SizedBox(width: 8),
                Expanded(child: Text(result, key: const Key('messages-result'), maxLines: 3, overflow: TextOverflow.ellipsis, style: caption)),
              ]),
              const SizedBox(height: 10),
              Text(
                  fire.local
                      // 3.0.125: a reviewer on this machine has no trigger to set up or remove; a message starts it
                      ? (fire.busy
                          ? L("Reviewer bu Mac'te çalışıyor${_since(model, project)}; mesajın bu turda ya da hemen arkasından gelende işlenir. Bir tur genelde 2–5 dakika sürer.",
                              'The reviewer is running on this Mac${_since(model, project)}; your message is handled in this run or the one right after it. A run usually takes 2 to 5 minutes.')
                          : L("Reviewer bu Mac'te: mesaj gönderince hemen başlar.", 'The reviewer runs on this Mac: it starts at once when you send a message.'))
                      : fire.ready
                      ? (fire.busy
                          ? L('Anında başlatma kurulu · reviewer şu an çalışıyor.', 'Instant start set up · the reviewer is running now.')
                          : L('Anında başlatma kurulu: mesaj gönderince reviewer hemen çalışır.', 'Instant start set up: the reviewer runs at once when you send a message.'))
                      : L("Mesajın reviewer'ın sıradaki turunda işlenir (gündüz en geç 1 saat, gece 2 saat). \"$taskName\" bu Mac'e bağlı bir görev; bu tür görevlerde API tetikleyicisi olmadığı için anında başlatma kurulamıyor.",
                          "Your message is handled in the reviewer's next run (within 1 hour by day, 2 hours at night). \"$taskName\" is a task tied to this Mac; such tasks have no API trigger, so instant start cannot be set up."),
                  style: caption),
              if (fire.ready && !fire.local) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: MacButton(L('Anında başlatmayı kaldır', 'Remove instant start'), key: const Key('fire-remove'), onPressed: () => model.removeFire(project)),
                ),
              ],
            ]),
          );
        },
      );

  /// " · 3 dk": how long its run has been going.
  static String _since(Model model, String project) {
    final s = model.snap.reviewers[project]?.started;
    return s == null ? '' : ' · ${fmtDur(nowEpoch() - s)}';
  }

  Widget _message(BuildContext context, MessageItem m, TextStyle caption) {
    final body = TextStyle(fontSize: Fonts.body, color: Look.text(context));
    return Column(key: Key('msg-${m.id}'), crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${m.id} · ${m.time} · ${m.stateText}', style: caption),
      const SizedBox(height: 4),
      Container(
        padding: const EdgeInsets.all(6),
        decoration: const BoxDecoration(color: Color(0x1FF5A524), borderRadius: BorderRadius.all(Radius.circular(6))),
        child: SelectableText(m.text, style: body),
      ),
      if (m.reply.isNotEmpty) ...[
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.all(6),
          // NSColor.controlBackgroundColor
          decoration: BoxDecoration(
              color: isDark(context) ? const Color(0xFF1E1E1E) : const Color(0xFFFFFFFF), borderRadius: const BorderRadius.all(Radius.circular(6))),
          child: SelectableText(m.reply, style: body),
        ),
      ],
    ]);
  }
}
