// The app's own settings, in a small JSON file (no plugin): Windows %APPDATA%\Flarmony\desktop.json, elsewhere
// ~/.config/flarmony/desktop.json. The language: the owner's (brief, ASK_LANG) unless one is picked here.
import 'dart:convert';
import 'dart:io';

class AppSettings {
  AppSettings({this.lang = 'owner', this.distro = '', this.startAtLogin = false, this.notify = true, this.look = 'dark'});

  String lang; // owner | tr | en
  String look; // dark (the Mac app's look; 3.0.112) | light | auto (the system's)
  String distro; // the WSL distribution flarmony lives in (Windows); "" is WSL's default
  bool startAtLogin;
  bool notify; // a notification when a question comes in

  static File file() {
    final env = Platform.environment;
    if (Platform.isWindows) return File('${env['APPDATA'] ?? '.'}\\Flarmony\\desktop.json');
    final base = env['XDG_CONFIG_HOME'] ?? '${env['HOME'] ?? '.'}/.config';
    return File('$base/flarmony/desktop.json');
  }

  static AppSettings load([File? f]) {
    try {
      final m = jsonDecode((f ?? file()).readAsStringSync()) as Map<String, dynamic>;
      return AppSettings(
        lang: m['lang'] as String? ?? 'owner',
        distro: m['distro'] as String? ?? '',
        startAtLogin: m['startAtLogin'] as bool? ?? false,
        notify: m['notify'] as bool? ?? true,
        look: m['look'] as String? ?? 'dark',
      );
    } catch (_) {
      return AppSettings();
    }
  }

  void save([File? f]) {
    final out = f ?? file();
    out.parent.createSync(recursive: true);
    out.writeAsStringSync(jsonEncode({'lang': lang, 'distro': distro, 'startAtLogin': startAtLogin, 'notify': notify, 'look': look}));
  }
}
