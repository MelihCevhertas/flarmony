// Overview: what waits on the owner, one line per project (the owner, 30 Nov), then each project with its state and,
// when it has open questions, "Cevapla" that opens that project's questions (29 Nov).
import 'package:flutter/material.dart';

import 'model.dart';
import 'records.dart';
import 'words.dart';

class OverviewPage extends StatelessWidget {
  const OverviewPage({super.key, required this.model, required this.onAnswer});

  final Model model;

  /// Opens the questions page filtered to a project (the owner's click, the only way the page changes).
  final void Function(String project) onAnswer;

  static Color tone(BuildContext c, String code) {
    final s = Theme.of(c).colorScheme;
    return switch (code) {
      'working' || 'starting' || 'gate' => Colors.green,
      'asks' => s.primary,
      'failing' || 'gatefail' => s.error,
      'limit' || 'nosession' || 'notick' => Colors.orange,
      _ => s.outline,
    };
  }

  /// One line per project (and one for the whole machine) of what needs the owner.
  static Map<String, List<Attention>> perProject(List<Attention> att) {
    final m = <String, List<Attention>>{};
    for (final a in att.where((a) => a.severity != 'info')) {
      (m[a.project] ??= []).add(a);
    }
    return m;
  }

  @override
  Widget build(BuildContext context) {
    final b = model.brief;
    final per = perProject(b.attention);
    final open = model.asks.where((a) => a.state == 'open' && !a.held).toList();
    final theme = Theme.of(context);
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(L('Genel bakış', 'Overview'), style: theme.textTheme.headlineSmall),
      if (b.now.isNotEmpty) Text(b.now, style: theme.textTheme.bodySmall),
      const SizedBox(height: 12),
      if (per.isNotEmpty || open.isNotEmpty) ...[
        Text(L('Senden beklenenler', 'Waiting on you'), style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Card(
          key: const Key('wait-lines'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final e in per.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    '${e.key.isEmpty ? L('Makine', 'Machine') : e.key}: '
                    '${e.value.map((a) => [a.code, if (a.a.isNotEmpty && a.a != '-') a.a].join(' ')).join(' · ')}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (open.isNotEmpty)
                Text(L('${open.length} açık soru', '${open.length} open questions'), style: theme.textTheme.bodyMedium),
            ]),
          ),
        ),
        const SizedBox(height: 12),
      ],
      Text(L('Projeler', 'Projects'), style: theme.textTheme.titleMedium),
      for (final p in model.projects)
        Builder(builder: (context) {
          final st = b.states[p.name] ?? const ProjectState('', '', '');
          final n = open.where((a) => a.project == p.name).length;
          return Card(
            child: ListTile(
              leading: Icon(Icons.circle, size: 14, color: tone(context, st.code)),
              title: Text(p.name),
              subtitle: Text('${st.title} — ${st.detail}'),
              trailing: n > 0
                  ? FilledButton.tonal(
                      key: Key('answer-${p.name}'), onPressed: () => onAnswer(p.name), child: Text(L('Cevapla', 'Answer')))
                  : Text('P${p.prio}'),
            ),
          );
        }),
    ]);
  }
}
