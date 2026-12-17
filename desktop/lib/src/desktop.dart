// The app on the desktop (W3–W4): an icon in the tray (the notification area on Windows) that stays while the window is
// closed, so the questions keep coming in; its menu opens the window or quits. Who can see the app (3.0.108's Presence:
// the window, only the tray, nobody) sets how often it reads. A question that wants the owner shows the window without
// taking the keyboard (the Mac app's onMorning) and, when the settings say so, a notification; a start at login when
// they say so. Started by main.dart only: the tests build the app without it. macOS's menu bar, Dock and screen sleep
// come with D3 (PLAN-FLUTTER).
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'cli.dart';
import 'model.dart';
import 'presence.dart';
import 'words.dart';

class Desktop with TrayListener, WindowListener {
  Desktop._(this.model);

  final Model model;
  int _open = -1;
  AskNotice? _noticed;
  bool _english = Lang.english;

  static Future<Desktop> start(Model model) async {
    final d = Desktop._(model);
    await windowManager.ensureInitialized();
    // its own name in the title bar (3.0.112: the runner's "flarmony_desktop" showed), and the Mac app's least size
    await windowManager.setTitle('Flarmony');
    await windowManager.setMinimumSize(const Size(1000, 640));
    await windowManager.setPreventClose(true); // closing the window hides it; Quit in the tray menu ends the app
    windowManager.addListener(d);
    trayManager.addListener(d);
    await trayManager.setIcon(Platform.isWindows ? 'assets/tray.ico' : 'assets/tray.png');
    await d._menu();
    await localNotifier.setup(appName: 'Flarmony');
    launchAtStartup.setup(appName: 'Flarmony', appPath: Platform.resolvedExecutable);
    await d._login();
    model.onMorning = d._wantsOwner;
    model.addListener(d._changed);
    return d;
  }

  Future<void> _menu() async {
    await trayManager.setContextMenu(Menu(items: [
      MenuItem(key: 'show', label: L("Flarmony'yi aç", 'Open Flarmony')),
      MenuItem.separator(),
      MenuItem(key: 'quit', label: L('Çık', 'Quit')),
    ]));
  }

  Future<void> _login() async {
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
  /// keyboard and without moving its page (3.0.63), and a notification when the settings say so.
  Future<void> _wantsOwner() async {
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
    if (_english != Lang.english) {
      _english = Lang.english;
      _menu(); // the menu follows the language once the brief has said it
    }
    final n = model.askNotice;
    if (n != null && n != _noticed && model.prefs.notify) {
      final note = LocalNotification(title: 'Flarmony', body: _noticeText(n));
      note.onClick = show;
      note.show();
    }
    _noticed = n;
  }

  String _noticeText(AskNotice n) {
    if (n.qid.isNotEmpty) return L('Acil soru · ${n.project} ${n.qid}', 'Urgent question · ${n.project} ${n.qid}');
    if (n.urgent) return L('${n.count} yeni acil soru', '${n.count} new urgent questions');
    final c = model.openAskCount;
    return c == 1 ? L('1 açık soru seni bekliyor', '1 open question is waiting for you') : L('$c açık soru seni bekliyor', '$c open questions are waiting for you');
  }

  Future<void> show() async {
    await windowManager.show();
    await windowManager.focus();
    model.setPresence(Presence.window); // read at once (3.0.108)
  }

  @override
  void onTrayIconMouseDown() => show();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'show':
        show();
      case 'quit':
        windowManager.setPreventClose(false).then((_) => windowManager.destroy());
    }
  }

  @override
  void onWindowClose() async {
    if (await windowManager.isPreventClose()) {
      await windowManager.hide();
      model.setPresence(Presence.menuBar); // only the tray is seen (3.0.108)
    }
  }

  @override
  void onWindowMinimize() => model.setPresence(Presence.menuBar);

  @override
  void onWindowRestore() => model.setPresence(Presence.window);

  @override
  void onWindowFocus() => model.setPresence(Presence.window);
}
