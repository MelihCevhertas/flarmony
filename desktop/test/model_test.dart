// How often the app reads (3.0.108, the owner 12 Dec 2026: the Mac app kept its Mac hot all night, reading every 15
// seconds whoever could see it): the window seen, every turn of the timer; hidden in the tray, every two minutes.
import 'package:flarmony_desktop/src/cli.dart';
import 'package:flarmony_desktop/src/model.dart';
import 'package:flutter_test/flutter_test.dart';

class CountingCli implements Cli {
  final List<List<String>> calls = [];

  @override
  Future<CliResult> run(List<String> args) async {
    calls.add(args);
    return const CliResult(0, '@@flarmony 0\n@@brief 0\nv|1\n@@end\n');
  }
}

void main() {
  test('hidden, a read every two minutes; seen again, at once and every turn', () async {
    final cli = CountingCli();
    final m = Model(cli);
    int reads() => cli.calls.where((c) => c.first == 'snapshot').length;
    await m.refresh();
    final t0 = DateTime.now();
    m.setSeen(false);
    m.tick(t0.add(const Duration(seconds: 30)));
    await Future<void>.delayed(Duration.zero);
    expect(reads(), 1);
    m.tick(t0.add(const Duration(minutes: 3)));
    await Future<void>.delayed(Duration.zero);
    expect(reads(), 2);
    m.setSeen(true);
    await Future<void>.delayed(Duration.zero);
    expect(reads(), 3);
    m.tick();
    await Future<void>.delayed(Duration.zero);
    expect(reads(), 4);
  });
}
