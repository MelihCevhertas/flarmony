// The app on the desktop (W3–W4): an icon in the tray (the notification area on Windows) that stays while the window is
// closed, so the questions keep coming in; its menu opens the window or quits. A notification when a question comes in,
// and a start at login, when the settings say so. Started by main.dart only: the tests build the app without it.
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'cli.dart';
import 'model.dart';
import 'settings.dart';
import 'words.dart';

class Desktop with TrayListener, WindowListener {
  Desktop._(this.model, this.settings);

  final Model model;
  final AppSettings settings;
  int _open = -1;
  String? _noticed;

  static Future<Desktop> start(Model model, AppSettings settings) async {
    final d = Desktop._(model, settings);
    await windowManager.ensureInitialized();
    // its own name in the title bar (3.0.112: the runner's "flarmony_desktop" showed), and room for the Mac's layout
    await windowManager.setTitle('Flarmony');
    await windowManager.setMinimumSize(const Size(980, 620));
    await windowManager.setPreventClose(true); // closing the window hides it; Quit in the tray menu ends the app
    windowManager.addListener(d);
    trayManager.addListener(d);
    await trayManager.setIcon(Platform.isWindows ? 'assets/tray.ico' : 'assets/tray.png');
    await d._menu();
    await localNotifier.setup(appName: 'Flarmony');
    launchAtStartup.setup(appName: 'Flarmony', appPath: Platform.resolvedExecutable);
    await d._login();
    model.addListener(d._changed);
    return d;
  }

  Future<void> _menu() async {
    await trayManager.setContextMenu(Menu(items: [
      MenuItem(key: 'show', label: L('Flarmony\'yi aç', 'Open Flarmony')),
      MenuItem.separator(),
      MenuItem(key: 'quit', label: L('Çık', 'Quit')),
    ]));
  }

  Future<void> _login() async {
    try {
      if (settings.startAtLogin) {
        await launchAtStartup.enable();
      } else {
        await launchAtStartup.disable();
      }
    } catch (e) {
      debugPrint('launch at startup: $e');
    }
  }

  /// The settings page changed something: saved, and what it means here done at once.
  void settingsChanged(AppSettings s) {
    s.save();
    final cli = model.cli;
    if (cli is ProcessCli && cli.distro != s.distro) {
      model.cli = ProcessCli(distro: s.distro);
      model.refresh();
    }
    _login();
    _menu();
  }

  void _changed() {
    final open = model.asks.where((a) => a.state == 'open' && !a.held).length;
    if (open != _open) {
      _open = open;
      final tip = open == 0 ? 'Flarmony' : L('Flarmony · $open soru', 'Flarmony · $open questions');
      if (!Platform.isLinux) trayManager.setToolTip(tip); // Linux trays show no tooltip
      _menu(); // the menu follows the language once brief has said it
    }
    final n = model.notice;
    if (n != null && n != _noticed && settings.notify) {
      _noticed = n;
      final note = LocalNotification(title: 'Flarmony', body: n);
      note.onClick = show;
      note.show();
    }
  }

  Future<void> show() async {
    await windowManager.show();
    await windowManager.focus();
    model.setSeen(true); // read at once, then every 15 seconds (3.0.108)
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
      model.setSeen(false); // in the tray: a read every two minutes (3.0.108)
    }
  }

  @override
  void onWindowMinimize() => model.setSeen(false);

  @override
  void onWindowRestore() => model.setSeen(true);

  @override
  void onWindowFocus() => model.setSeen(true);
}
