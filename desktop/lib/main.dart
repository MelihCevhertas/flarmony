import 'dart:io';

import 'package:flutter/widgets.dart';

import 'src/app.dart';
import 'src/cli.dart';
import 'src/desktop.dart';
import 'src/model.dart';
import 'src/prefs.dart';
import 'src/words.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Lang.mac = Platform.isMacOS; // off macOS "Mac" is "bilgisayar" / "computer" (PLAN-FLUTTER karar 4)
  final prefs = Prefs.load();
  final model = Model(ProcessCli(distro: prefs.distro), prefs: prefs);
  final desktop = await Desktop.start(model); // the tray, the window that hides, notifications, login start
  runApp(FlarmonyApp(model: model, onDesktopPrefs: desktop.prefsChanged));
}
