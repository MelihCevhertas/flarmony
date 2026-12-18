// The macOS app's own channel (PLAN-FLUTTER D3, 3.0.120; desktop/macos/Runner/MainFlutterWindow.swift): what the
// Swift app did with AppKit and Flutter has no API for. Who can see the app (the screens asleep or locked, another
// session in front, the window covered: Presence), the Dock bounce for a question, the beep, the Swift app's settings.
// Off macOS nothing here is called; a call that fails (no channel: the tests) changes nothing.
import 'dart:io';

import 'package:flutter/services.dart';

import 'presence.dart';

class Mac {
  static const channel = MethodChannel('flarmony/mac');

  static bool get on => Platform.isMacOS;

  /// The native side's word for a presence.
  static Presence? presenceOf(Object? word) => switch (word) {
        'window' => Presence.window,
        'menuBar' => Presence.menuBar,
        'away' => Presence.away,
        _ => null,
      };

  /// Each change AppKit sees (App.swift's updatePresence) is handed to `onPresence`.
  static void listen(void Function(Presence) onPresence) {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'presence') {
        final p = presenceOf(call.arguments);
        if (p != null) onPresence(p);
      }
      return null;
    });
  }

  /// Who can see the app now; null when the channel does not answer.
  static Future<Presence?> presence() async {
    try {
      return presenceOf(await channel.invokeMethod<String>('presence'));
    } catch (_) {
      return null;
    }
  }

  /// A question that wants the owner (3.0.63): a window on screen stays as it is, one not on screen comes up in front
  /// without taking the keyboard; the Dock icon bounces.
  static Future<void> forQuestion() => _call('forQuestion');

  /// The window in front and the app active.
  static Future<void> showMain() => _call('showMain');

  static Future<void> beep() => _call('beep');

  /// The Swift app's settings (its UserDefaults, com.letsworktr.flarmony): texts and lists of texts; null when the
  /// channel does not answer (then nothing is taken, and the next start asks again).
  static Future<Map<String, Object?>?> oldSettings() async {
    try {
      return await channel.invokeMapMethod<String, Object?>('oldSettings');
    } catch (_) {
      return null;
    }
  }

  static Future<void> _call(String method) async {
    try {
      await channel.invokeMethod<void>(method);
    } catch (_) {
      // no channel (a build without desktop/macos): nothing to do
    }
  }
}
