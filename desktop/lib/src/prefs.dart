// What the app keeps on this machine (the Mac app's UserDefaults), in a small JSON file: Windows
// %APPDATA%\Flarmony\desktop.json, macOS ~/Library/Application Support/Flarmony/desktop.json, else
// ~/.config/flarmony/desktop.json. The tests keep it in memory.
import 'dart:convert';
import 'dart:io';

class Prefs {
  Prefs._(this.file, this._m);

  /// In memory only (the tests).
  Prefs.memory() : this._(null, {});

  final File? file;
  final Map<String, Object?> _m;

  static File defaultFile() {
    final env = Platform.environment;
    if (Platform.isWindows) return File('${env['APPDATA'] ?? '.'}\\Flarmony\\desktop.json');
    if (Platform.isMacOS) return File('${env['HOME'] ?? '.'}/Library/Application Support/Flarmony/desktop.json');
    final base = env['XDG_CONFIG_HOME'] ?? '${env['HOME'] ?? '.'}/.config';
    return File('$base/flarmony/desktop.json');
  }

  /// The file's settings; a file of 3.0.80–3.0.114 (lang owner|tr|en, look dark|light|auto) read the new way.
  static Prefs load([File? f]) {
    final file = f ?? defaultFile();
    Map<String, Object?> m = {};
    try {
      final d = jsonDecode(file.readAsStringSync());
      if (d is Map<String, Object?>) m = d;
    } catch (_) {
      // no file yet, or not ours: the defaults
    }
    if (m['lang'] == 'owner') m.remove('lang');
    final look = m.remove('look');
    if (look is String && !m.containsKey('appearance')) m['appearance'] = look == 'auto' ? 'system' : look;
    return Prefs._(file, m);
  }

  /// The Swift app's settings (macOS: its UserDefaults, com.letsworktr.flarmony; mac.dart), taken once on the first
  /// start (PLAN-FLUTTER D3, 3.0.120; the Swift app's own Identity.moveSettings did the same when its bundle id
  /// changed): each only where this file has none; "movedFrom" says it was done. The number taken.
  static const swiftKeys = ['lang', 'ownerLang', 'appearance', 'projectOrder', 'asksFilter', 'asksFocus', 'projectSection',
      'timelineHidden', 'urgentAsksSeen', 'lastQuestionsDay'];
  int adopt(Map<String, Object?> src, {String from = 'com.letsworktr.flarmony'}) {
    if (_m.containsKey('movedFrom')) return 0;
    var n = 0;
    for (final k in swiftKeys) {
      final v = src[k];
      if (_m.containsKey(k)) continue;
      if (v is String) {
        _m[k] = v;
        n++;
      } else if (v is List) {
        _m[k] = v.whereType<String>().toList();
        n++;
      }
    }
    _m['movedFrom'] = from;
    save();
    return n;
  }

  /// Where the settings were taken from once (adopt); null before.
  String? get movedFrom => _str('movedFrom');

  void save() {
    final f = file;
    if (f == null) return;
    try {
      f.parent.createSync(recursive: true);
      // whole or not at all (3.0.143): a write cut off left half a file, and the next start knew no setting any more
      final t = File('${f.path}.tmp');
      t.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(_m), flush: true);
      t.renameSync(f.path);
    } catch (_) {
      // a settings file that cannot be written: the app goes on with what it has in memory
    }
  }

  void _set(String key, Object? v) {
    if (v == null) {
      _m.remove(key);
    } else {
      _m[key] = v;
    }
    save();
  }

  String? _str(String key) {
    final v = _m[key];
    return v is String ? v : null;
  }

  List<String> _list(String key) {
    final v = _m[key];
    return v is List ? v.whereType<String>().toList() : <String>[];
  }

  bool _bool(String key, bool d) {
    final v = _m[key];
    return v is bool ? v : d;
  }

  /// The language picked on the settings page: tr | en; null: the owner's.
  String? get lang => _str('lang');
  set lang(String? v) => _set('lang', v);

  /// The language last sent to flarmony for the questions (3.0.144).
  String? get langSent => _str('langSent');
  set langSent(String? v) => _set('langSent', v);

  /// The owner's language from the last brief (the first frame of the next start).
  String? get ownerLang => _str('ownerLang');
  set ownerLang(String? v) => _set('ownerLang', v);

  /// system | light | dark
  String get appearance => _str('appearance') ?? 'system';
  set appearance(String v) => _set('appearance', v);

  /// The owner's order of the projects (the sidebar, the cards).
  List<String> get projectOrder => _list('projectOrder');
  set projectOrder(List<String> v) => _set('projectOrder', v);

  /// The questions page's project ("*": all of them).
  String get asksFilter => _str('asksFilter') ?? '*';
  set asksFilter(String v) => _set('asksFilter', v);

  /// The question the overview opened: its card is scrolled to and outlined.
  String get asksFocus => _str('asksFocus') ?? '';
  set asksFocus(String v) => _set('asksFocus', v);

  /// The project page's tab, kept when another project is opened.
  String get projectSection => _str('projectSection') ?? 'general';
  set projectSection(String v) => _set('projectSection', v);

  /// What the timeline's legend hides.
  List<String> get timelineHidden => _list('timelineHidden');
  set timelineHidden(List<String> v) => _set('timelineHidden', v);

  /// The open high-risk questions the app has already shown.
  List<String> get urgentAsksSeen => _list('urgentAsksSeen');
  set urgentAsksSeen(List<String> v) => _set('urgentAsksSeen', v);

  /// The day the morning reminder last came.
  String? get lastQuestionsDay => _str('lastQuestionsDay');
  set lastQuestionsDay(String? v) => _set('lastQuestionsDay', v);

  // Windows and Linux only (PLAN-FLUTTER karar 5): the WSL distribution, a start at login, a notification
  String get distro => _str('distro') ?? '';
  set distro(String v) => _set('distro', v);
  bool get startAtLogin => _bool('startAtLogin', false);
  set startAtLogin(bool v) => _set('startAtLogin', v);
  bool get notify => _bool('notify', true);
  set notify(bool v) => _set('notify', v);
}
