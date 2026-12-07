import 'package:flutter/widgets.dart';

import 'src/app.dart';
import 'src/cli.dart';
import 'src/desktop.dart';
import 'src/model.dart';
import 'src/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = AppSettings.load();
  final model = Model(ProcessCli(distro: settings.distro));
  final desktop = await Desktop.start(model, settings); // the tray, the window that hides, notifications, login start
  runApp(FlarmonyApp(model: model, settings: settings, onSettings: desktop.settingsChanged));
}
