// The app builds and shows its overview (this file also keeps `flutter create` from writing its own sample test).
import 'package:flarmony_desktop/src/app.dart';
import 'package:flarmony_desktop/src/cli.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoCli implements Cli {
  @override
  Future<CliResult> run(List<String> args) async => const CliResult(0, '@@brief 0\nv|1\n@@end\n');
}

void main() {
  testWidgets('the app builds and shows its overview', (tester) async {
    await tester.pumpWidget(FlarmonyApp(cli: _NoCli(), autoStart: false));
    expect(find.text('Overview'), findsWidgets);
  });
}
