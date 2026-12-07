// How the app reaches flarmony: directly on Linux and macOS, through WSL on Windows (the core runs in WSL 2, W1).
import 'dart:convert';
import 'dart:io';

class CliResult {
  const CliResult(this.code, this.out);
  final int code;
  final String out;
}

abstract class Cli {
  Future<CliResult> run(List<String> args);
}

class ProcessCli implements Cli {
  ProcessCli({this.distro, this.home});

  /// The WSL distribution flarmony lives in (Windows); null or empty: WSL's default one.
  final String? distro;

  /// The home folder on Linux and macOS; null: $HOME.
  final String? home;

  @override
  Future<CliResult> run(List<String> args) async {
    final ProcessResult r;
    try {
      if (Platform.isWindows) {
        // -e: no shell of WSL's own; bash runs ~/flarmony/bin/flarmony with the arguments as they are
        r = await Process.run(
          'wsl.exe',
          [
            if (distro != null && distro!.isNotEmpty) ...['-d', distro!],
            '-e', '/bin/bash', '-c', r'exec "$HOME/flarmony/bin/flarmony" "$@"', 'flarmony', ...args,
          ],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        );
      } else {
        final h = home ?? Platform.environment['HOME'] ?? '';
        r = await Process.run('/bin/bash', ['$h/flarmony/bin/flarmony', ...args],
            stdoutEncoding: utf8, stderrEncoding: utf8);
      }
    } on ProcessException catch (e) {
      return CliResult(-1, 'cannot run flarmony: ${e.message}');
    }
    return CliResult(r.exitCode, '${r.stdout}${r.stderr}');
  }
}
