import 'dart:io';

import 'package:flutter/widgets.dart';

import 'src/app.dart';
import 'src/cli.dart';
import 'src/desktop.dart';
import 'src/mac.dart';
import 'src/model.dart';
import 'src/prefs.dart';
import 'src/words.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Lang.mac = Platform.isMacOS; // off macOS "Mac" is "bilgisayar" / "computer" (PLAN-FLUTTER karar 4)
  final prefs = Prefs.load();
  if (Platform.isMacOS && prefs.movedFrom == null) {
    // the Swift app's settings, once (PLAN-FLUTTER D3): language, look, the cards' order, the questions page…
    final old = await Mac.oldSettings();
    if (old != null) prefs.adopt(old);
  }
  final model = Model(ProcessCli(distro: prefs.distro), prefs: prefs);
  final desktop = await Desktop.start(model); // the menu bar or tray, the window that hides, the Dock, notifications
  runApp(FlarmonyApp(model: model, onDesktopPrefs: desktop.prefsChanged));
}
