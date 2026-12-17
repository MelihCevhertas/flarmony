// How often the app reads (3.0.108, ADR 0015; macapp/Sources/Tools.swift): the owner, 12 Dec 2026: Flarmony.app kept
// the Mac hot all night with its screen off. It read `flarmony snapshot` every 15 seconds whoever could see it. Now
// the 15-second look is stat alone, on the paths `flarmony watch` names (the snapshot's @@watch): the snapshot is read
// again when one of them changed, and by the clock only as often as someone can see the app.

/// Who can see the app now.
enum Presence {
  /// the main window is on an awake screen
  window,

  /// the screens are awake but the window is not seen: only the menu bar (the tray) is
  menuBar,

  /// the screens sleep or are locked, or another user's session is in front
  away,
}

/// The snapshot's @@watch section: "w|<path>" (any change there), "a|<path>" (a questions file).
class Watch {
  const Watch({this.all = const [], this.asks = const []});
  final List<String> all;
  final List<String> asks;

  static Watch parse(String body) {
    final all = <String>[], asks = <String>[];
    for (final line in body.split('\n')) {
      if (line.length <= 2 || line[1] != '|') continue;
      final path = line.substring(2); // a path may hold "|" itself: it is the rest of the line
      switch (line[0]) {
        case 'a':
          asks.add(path);
          all.add(path);
        case 'w':
          all.add(path);
      }
    }
    return Watch(all: all, asks: asks);
  }
}

/// What one 15-second look starts. The window: the snapshot when a watched path changed, else every minute, and the
/// window's own commands (tokens, limits, tasks, lessons, stats, score, the open project's work) when a watched path
/// changed (at most once a minute), else every five minutes. Only the menu bar: the snapshot when a watched path changed
/// (at most once a minute), else every five minutes, and the menu's limit line every five. Away: only a changed
/// questions file reads it (a high-risk question still reaches the owner at once). A flarmony without @@watch is read
/// every look.
class PollPlan {
  const PollPlan({this.snapshot = false, this.usage = false, this.quota = false});
  final bool snapshot;
  final bool usage;
  final bool quota;

  static const windowEvery = Duration(seconds: 60);
  static const menuEvery = Duration(seconds: 300);
  static const usageEvery = Duration(seconds: 60);
  static const usageIdleEvery = Duration(seconds: 300);
  static const quotaEvery = Duration(seconds: 300);

  static PollPlan decide(Presence p,
      {required bool watched,
      required bool changed,
      required bool askChanged,
      required Duration sinceSnapshot,
      required Duration sinceUsage,
      required Duration sinceQuota}) {
    switch (p) {
      case Presence.window:
        return PollPlan(
          snapshot: !watched || changed || sinceSnapshot >= windowEvery,
          usage: (changed && sinceUsage >= usageEvery) || sinceUsage >= usageIdleEvery,
        );
      case Presence.menuBar:
        return PollPlan(
          snapshot: !watched || (changed && sinceSnapshot >= windowEvery) || sinceSnapshot >= menuEvery,
          quota: sinceQuota >= quotaEvery,
        );
      case Presence.away:
        return PollPlan(snapshot: watched ? askChanged : sinceSnapshot >= menuEvery);
    }
  }

  @override
  bool operator ==(Object other) => other is PollPlan && other.snapshot == snapshot && other.usage == usage && other.quota == quota;

  @override
  int get hashCode => Object.hash(snapshot, usage, quota);

  @override
  String toString() => 'PollPlan(snapshot: $snapshot, usage: $usage, quota: $quota)';
}
