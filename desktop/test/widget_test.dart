// The app builds and shows its overview (this file also keeps `flutter create` from writing its own sample test).
import 'package:flarmony_desktop/src/app.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  testWidgets('the app builds and shows its overview', (tester) async {
    await tester.pumpWidget(FlarmonyApp(cli: FakeCli(), autoStart: false));
    expect(find.text('Overview'), findsWidgets);
  });
}
