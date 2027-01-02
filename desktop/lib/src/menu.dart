// The menu of the menu bar icon (macOS) and the tray icon (Windows, Linux): macapp/Sources/MenuBar.swift's, line for
// line (PLAN-FLUTTER D3, 3.0.120). Plain data, so a test reads it; desktop.dart hands it to tray_manager.
import 'model.dart';
import 'records.dart';
import 'words.dart';

class MenuLine {
  const MenuLine(this.label, {this.key = '', this.children = const []});
  const MenuLine.separator()
      : label = '',
        key = '-',
        children = const [];

  final String label;

  /// What a click does (desktop.dart); empty: a line of text that cannot be clicked.
  final String key;
  final List<MenuLine> children;

  bool get separator => key == '-';

  @override
  String toString() => separator ? '—' : (key.isEmpty ? label : '[$label]');
}

/// The project's line: "ad: durum · kısa".
String menuProjectLine(String name, ProjectState st) => st.short.isEmpty ? '$name: ${st.title}' : '$name: ${st.title} · ${st.short}';

List<MenuLine> menuLines(Model m) {
  final s = m.snap;
  final att = m.allAttention.where((a) => a.rank <= 2).toList();
  return [
    if (!s.ok) MenuLine(L('Flarmony okunamadı', 'Could not read Flarmony')),
    if (att.isEmpty)
      MenuLine(L('Her şey yolunda', 'All is well'))
    else ...[
      MenuLine(L('Senden beklenen: ${att.length}', 'Waiting on you: ${att.length}')),
      for (final item in att.take(5)) MenuLine('• ${item.short}'),
    ],
    const MenuLine.separator(),
    for (final p in m.projects) MenuLine(menuProjectLine(shownName(p.name), s.state(p.name))),
    if (m.quota.main.hasNumbers) ...[const MenuLine.separator(), MenuLine(quotaMenuText(m.quota))],
    const MenuLine.separator(),
    MenuLine(L("Flarmony'yi aç", 'Open Flarmony'), key: 'show'),
    MenuLine(L('Ayarlar', 'Settings'), key: 'settings'),
    if (s.openAsks > 0) MenuLine(L('Soruları aç', 'Open the questions'), key: 'asks'),
    MenuLine(L('Yeni görevler: ${budgetName(s.budget)}', 'New tasks: ${budgetName(s.budget)}'), key: 'budget', children: [
      for (final mode in const ['normal', 'tight', 'stop']) MenuLine((mode == s.budget ? '✓ ' : '') + budgetName(mode), key: 'budget:$mode'),
    ]),
    MenuLine(L('Yenile', 'Refresh'), key: 'refresh'),
    const MenuLine.separator(),
    MenuLine(L('Çık', 'Quit'), key: 'quit'),
  ];
}
