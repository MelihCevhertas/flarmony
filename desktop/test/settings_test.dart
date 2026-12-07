import 'dart:io';

import 'package:flarmony_desktop/src/settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the settings are kept in their file', () {
    final dir = Directory.systemTemp.createTempSync('fl-settings');
    final f = File('${dir.path}/x/desktop.json');
    expect(AppSettings.load(f).lang, 'owner'); // no file yet: the defaults
    AppSettings(lang: 'tr', distro: 'Ubuntu-24.04', startAtLogin: true, notify: false).save(f);
    final s = AppSettings.load(f);
    expect([s.lang, s.distro, s.startAtLogin, s.notify], ['tr', 'Ubuntu-24.04', true, false]);
    dir.deleteSync(recursive: true);
  });
}
