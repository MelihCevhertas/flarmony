// What the app does on its own machine (the Mac app did it with NSWorkspace, FileManager and stat): the core's paths as
// this machine reaches them (on Windows the core is in WSL: \\wsl.localhost\<distro>\…), a file read, the watched paths'
// stamps, a folder or file opened, a beep. The tests give their own.
import 'dart:io';

import 'package:flutter/services.dart';

import 'mac.dart';

class Host {
  Host();

  /// The WSL distribution the core runs in (the snapshot's "wsl|<name>"); empty elsewhere.
  String distro = '';

  /// The core's own folders (the snapshot's "root|", "conf|", "home|").
  String root = '';
  String conf = '';
  String home = '';

  bool get isMac => Platform.isMacOS;
  bool get isWindows => Platform.isWindows;

  /// A path of the core (Linux or macOS) as this machine reaches it.
  String local(String path) {
    if (!Platform.isWindows || path.isEmpty) return path;
    final m = RegExp(r'^/mnt/([a-zA-Z])(/.*)?$').firstMatch(path);
    if (m != null) return '${m.group(1)!.toUpperCase()}:${(m.group(2) ?? '/').replaceAll('/', '\\')}';
    if (!path.startsWith('/') || distro.isEmpty) return path;
    return '\\\\wsl.localhost\\$distro${path.replaceAll('/', '\\')}';
  }

  /// Each path's modification time and size, "-" when it is not there: two looks differ when something changed.
  Future<String> stamp(List<String> paths) async {
    final out = StringBuffer();
    for (final p in paths) {
      try {
        final st = await FileStat.stat(local(p));
        if (st.type == FileSystemEntityType.notFound) {
          out.write('$p|-\n');
        } else {
          out.write('$p|${st.modified.microsecondsSinceEpoch}|${st.size}\n');
        }
      } catch (_) {
        out.write('$p|-\n');
      }
    }
    return out.toString();
  }

  /// A text file of the core (a summary, an audit's reasons, a setup file); null when it cannot be read.
  Future<String?> read(String path) async {
    try {
      return await File(local(path)).readAsString();
    } catch (_) {
      return null;
    }
  }

  Future<bool> exists(String path) async {
    try {
      return await FileSystemEntity.type(local(path)) != FileSystemEntityType.notFound;
    } catch (_) {
      return false;
    }
  }

  /// A folder, file or address opened as the system opens it (NSWorkspace.open).
  Future<bool> open(String target) async {
    final t = target.startsWith('http') ? target : local(target);
    try {
      final ProcessResult r;
      if (Platform.isMacOS) {
        r = await Process.run('open', [t]);
      } else if (Platform.isWindows) {
        r = await Process.run('explorer.exe', [t]);
        return true; // explorer answers 1 even when it opened it
      } else {
        r = await Process.run('xdg-open', [t]);
      }
      return r.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// A file the app itself wrote here (a whole diff), opened in its editor.
  Future<bool> openLocal(String file) async {
    try {
      final ProcessResult r;
      if (Platform.isMacOS) {
        r = await Process.run('open', [file]);
      } else if (Platform.isWindows) {
        r = await Process.run('cmd', ['/c', 'start', '', file]);
      } else {
        r = await Process.run('xdg-open', [file]);
      }
      return r.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// Where the app writes a file of its own for a moment.
  String get temp => Directory.systemTemp.path;

  void beep() {
    if (Platform.isMacOS) {
      Mac.beep(); // NSSound.beep, as the Swift app (3.0.120)
      return;
    }
    SystemSound.play(SystemSoundType.alert);
  }

  Future<void> copy(String text) => Clipboard.setData(ClipboardData(text: text));
}
