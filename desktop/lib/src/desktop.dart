// The app on the desktop (W3–W4; macOS since 3.0.120, PLAN-FLUTTER D3): an icon in the menu bar (macOS) or the tray
// (Windows, Linux) that stays while the window is closed, so the questions keep coming in; its menu is the Swift app's
// (menu.dart, macapp/Sources/MenuBar.swift), and on macOS the number of things that need the owner stands beside it.
// Who can see the app (3.0.108's Presence) sets how often it reads: on macOS AppKit says it (mac.dart: the screens
// asleep or locked, another session in front, the window covered or away), elsewhere the window's own state. A
// question that wants the owner (Model.onMorning): on macOS the window comes up without taking the keyboard and the
// Dock icon bounces (App.swift's showForQuestion); elsewhere the window is shown without the keyboard and, when the
// settings say so, a notification; a start at login when they say so (Windows and Linux: PLAN-FLUTTER karar 5).
// Started by main.dart only: the tests build the app without it.
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'cli.dart';
import 'items.dart';
import 'mac.dart';
import 'menu.dart';
import 'model.dart';
import 'presence.dart';
import 'words.dart';

class Desktop with TrayListener, WindowListener {
  Desktop._(this.model);

  final Model model;
  int _open = -1;
  AskNotice? _noticed;
  String _menuSaid = '';
  String _title = '';

  static bool get mac => Platform.isMacOS;

  static Future<Desktop> start(Model model) async {
    final d = Desktop._(model);
    await windowManager.ensureInitialized();
    // its own name in the title bar (3.0.112: the runner's "flarmony_desktop" showed), and the Mac app's least size
    await windowManager.setTitle('Flarmony');
    await windowManager.setMinimumSize(const Size(1000, 640));
    await windowManager.setPreventClose(true); // closing the window hides it; Quit in the menu ends the app
    windowManager.addListener(d);
    trayManager.addListener(d);
    if (mac) {
      // the Swift app's one-colour logo (Look.swift's MenuIcon), a template: macOS tints it for light and dark bars
      await trayManager.setIcon('assets/menu_icon.png', isTemplate: true);
      Mac.listen(model.setPresence);
      final p = await Mac.presence();
      if (p != null) model.setPresence(p);
    } else {
      await trayManager.setIcon(Platform.isWindows ? 'assets/tray.ico' : 'assets/tray.png');
      await localNotifier.setup(appName: 'Flarmony');
      launchAtStartup.setup(appName: 'Flarmony', appPath: Platform.resolvedExecutable);
      await d._login();
    }
    await d._menu();
    model.onMorning = d._wantsOwner;
    model.addListener(d._changed);
    return d;
  }

  /// The menu again when one of its lines changed (the brief, the language, the budget).
  Future<void> _menu() async {
    final lines = menuLines(model);
    final said = _said(lines);
    if (said == _menuSaid) return;
    _menuSaid = said;
    await trayManager.setContextMenu(Menu(items: [for (final l in lines) _item(l)]));
  }

  static String _said(List<MenuLine> lines) => lines.map((l) => '${l.key}|${l.label}|${_said(l.children)}').join(';');

  static MenuItem _item(MenuLine l) {
    if (l.separator) return MenuItem.separator();
    if (l.children.isNotEmpty) {
      return MenuItem.submenu(key: l.key, label: l.label, submenu: Menu(items: [for (final c in l.children) _item(c)]));
    }
    return MenuItem(key: l.key.isEmpty ? null : l.key, label: l.label, disabled: l.key.isEmpty);
  }

  Future<void> _login() async {
    if (mac) return; // the Swift app had no start at login (karar 5)
    try {
      if (model.prefs.startAtLogin) {
        await launchAtStartup.enable();
      } else {
        await launchAtStartup.disable();
      }
    } catch (e) {
      debugPrint('launch at startup: $e');
    }
  }

  /// The settings page changed a setting of this machine (they are saved as they change): what it means done at once.
  void prefsChanged() {
    final cli = model.cli;
    final distro = model.prefs.distro;
    if (cli is ProcessCli && (cli.distro ?? '') != distro) {
      model.cli = ProcessCli(distro: distro);
      model.refresh();
    }
    _login();
  }

  /// A question that wants the owner (the morning reminder, a high-risk one): the window is shown without taking the
  /// keyboard and without moving its page (3.0.63); on macOS the Dock icon bounces, elsewhere a notification when the
  /// settings say so (_changed).
  Future<void> _wantsOwner() async {
    if (mac) {
      await Mac.forQuestion();
      return;
    }
    if (!await windowManager.isVisible() || await windowManager.isMinimized()) {
      await windowManager.show(inactive: true);
      model.setPresence(Presence.window);
    }
  }

  void _changed() {
    final open = model.openAskCount;
    if (open != _open) {
      _open = open;
      final tip = open == 0 ? 'Flarmony' : L('Flarmony · $open soru', 'Flarmony · $open questions');
      if (!Platform.isLinux) trayManager.setToolTip(tip); // Linux trays show no tooltip
    }
    if (mac) {
      final t = model.snap.menuTitle; // MenuBar.swift's MenuTitle: how many things need the owner, "!" unread
      if (t != _title) {
        _title = t;
        trayManager.setTitle(t);
      }
    }
    _menu();
    final n = model.askNotice;
    if (!mac && n != null && n != _noticed && model.prefs.notify) {
      final note = LocalNotification(title: 'Flarmony', body: _noticeText(n));
      note.onClick = show;
      note.show();
    }
    _noticed = n;
  }

  String _noticeText(AskNotice n) {
    if (n.qid.isNotEmpty) return L('Acil soru · ${shownName(n.project)} ${n.qid}', 'Urgent question · ${shownName(n.project)} ${n.qid}');
    if (n.urgent) return L('${n.count} yeni acil soru', '${n.count} new urgent questions');
    final c = model.openAskCount;
    return c == 1 ? L('1 açık soru seni bekliyor', '1 open question is waiting for you') : L('$c açık soru seni bekliyor', '$c open questions are waiting for you');
  }

  Future<void> show() async {
    if (mac) {
      await Mac.showMain(); // AppKit says who sees it then
      return;
    }
    await windowManager.show();
    await windowManager.focus();
    model.setPresence(Presence.window); // read at once (3.0.108)
  }

  /// The window's state changed: on macOS AppKit is asked (it knows the screens and the covered window too).
  Future<void> _seen(Presence p) async {
    if (!mac) {
      model.setPresence(p);
      return;
    }
    final q = await Mac.presence();
    if (q != null) model.setPresence(q);
  }

  @override
  void onTrayIconMouseDown() {
    if (mac) {
      trayManager.popUpContextMenu(); // a menu bar icon opens its menu (MenuBarExtra)
    } else {
      show();
    }
  }

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    final k = menuItem.key ?? '';
    switch (k) {
      case 'show':
        show();
      case 'settings':
        model.tab = 5;
        show();
      case 'asks':
        model.openAsks();
        show();
      case 'refresh':
        model.refresh();
      case 'quit':
        windowManager.setPreventClose(false).then((_) => windowManager.destroy());
      default:
        if (k.startsWith('budget:')) model.setBudget(k.substring(7));
    }
  }

  @override
  void onWindowClose() async {
    if (await windowManager.isPreventClose()) {
      await windowManager.hide();
      await _seen(Presence.menuBar); // only the menu bar or the tray is seen (3.0.108)
    }
  }

  @override
  void onWindowMinimize() => _seen(Presence.menuBar);

  @override
  void onWindowRestore() => _seen(Presence.window);

  @override
  void onWindowFocus() => _seen(Presence.window);
}
