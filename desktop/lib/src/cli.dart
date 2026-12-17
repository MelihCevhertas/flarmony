// How the app reaches flarmony: directly on Linux and macOS, through WSL on Windows (the core runs in WSL 2, W1).
import 'dart:convert';
import 'dart:io';

class CliResult {
  const CliResult(this.code, this.out);
  final int code;
  final String out;
}

abstract class Cli {
  /// `input`: what flarmony reads on stdin (a token is never put on the command line).
  Future<CliResult> run(List<String> args, {String? input});
}

class ProcessCli implements Cli {
  ProcessCli({this.distro, this.home});

  /// The WSL distribution flarmony lives in (Windows); null or empty: WSL's default one.
  final String? distro;

  /// The home folder on Linux and macOS; null: $HOME.
  final String? home;

  @override
  Future<CliResult> run(List<String> args, {String? input}) async {
    final String exe;
    final List<String> all;
    if (Platform.isWindows) {
      // -e: no shell of WSL's own; bash runs ~/flarmony/bin/flarmony with the arguments as they are
      exe = 'wsl.exe';
      all = [
        if (distro != null && distro!.isNotEmpty) ...['-d', distro!],
        '-e', '/bin/bash', '-c', r'exec "$HOME/flarmony/bin/flarmony" "$@"', 'flarmony', ...args,
      ];
    } else {
      final h = home ?? Platform.environment['HOME'] ?? '';
      exe = '/bin/bash';
      all = ['$h/flarmony/bin/flarmony', ...args];
    }
    try {
      final p = await Process.start(exe, all);
      // as Swift's String(decoding:as: UTF8.self): a byte that is not UTF-8 (a line cut inside a letter) becomes �
      // instead of failing the whole read (3.0.116: a work list did)
      final out = p.stdout.transform(const Utf8Decoder(allowMalformed: true)).join();
      final err = p.stderr.transform(const Utf8Decoder(allowMalformed: true)).join();
      if (input != null) p.stdin.write(input);
      await p.stdin.close();
      final code = await p.exitCode;
      return CliResult(code, '${await out}${await err}');
    } on ProcessException catch (e) {
      return CliResult(-1, 'cannot run flarmony: ${e.message}');
    }
  }
}
