// Flarmony counts hours and days in its own zone (3.0.71): the brief's cfg|tz_offset (policy.conf TZ_OFFSET_SEC, else
// the core's machine), set by the model when a brief is read; before the first brief, the machine's own
// (macapp/Sources/Tools.swift `localZone`, `localDay`, `localHour`, `lastDays`, `nowEpoch`).

class Clock {
  /// Seconds east of UTC (brief cfg|tz_offset); null: the machine's zone.
  static int? tzOffset;

  /// A fixed "now" for the tests (epoch seconds); null: the real time.
  static int? fixedNow;
}

int nowEpoch() => Clock.fixedNow ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;

/// An epoch as a date whose fields are Flarmony's zone (in UTC terms, so the machine's own zone does not enter).
DateTime zoned(int epoch) {
  final o = Clock.tzOffset;
  if (o == null) return DateTime.fromMillisecondsSinceEpoch(epoch * 1000);
  return DateTime.fromMillisecondsSinceEpoch((epoch + o) * 1000, isUtc: true);
}

String two(int n) => n.toString().padLeft(2, '0');

/// "2026-12-17" in Flarmony's zone.
String localDay([int? epoch]) {
  final d = zoned(epoch ?? nowEpoch());
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

int localHour([int? epoch]) => zoned(epoch ?? nowEpoch()).hour;

/// The last n days in Flarmony's zone, oldest first, today last.
List<String> lastDays(int n) {
  final now = nowEpoch();
  return [for (var i = n - 1; i >= 0; i--) localDay(now - i * 86400)];
}
