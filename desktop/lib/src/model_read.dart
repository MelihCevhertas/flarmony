// One `flarmony snapshot`, taken apart. Part of model.dart (no source file over 700 lines).
part of 'model.dart';

/// One read of everything the snapshot holds.
class _Read {
  _Read({required this.briefCode, required this.briefOut, this.rawProjects = ''});

  factory _Read.of(List<Section> secs) {
    Section? one(String name) {
      for (final s in secs) {
        if (s.name == name) return s;
      }
      return null;
    }

    final b = one('brief');
    final r = _Read(
        briefCode: b == null ? 1 : (int.tryParse(b.arg) ?? 1), briefOut: b?.body ?? '', rawProjects: one('projects')?.body ?? '')
      ..head = one('flarmony')
      ..rawMotors = one('motors')?.body ?? ''
      ..rawEvents = one('events')?.body ?? ''
      ..rawAsks = one('asks')?.body ?? '';
    final w = one('watch');
    r.watch = w == null ? const Watch() : Watch.parse(w.body); // 3.0.108: none before it
    for (final s in secs) {
      if (s.name == 'progress') r.progress[s.arg] = s.body;
    }
    return r;
  }

  final int briefCode;
  final String briefOut;
  final String rawProjects;
  Section? head;
  String rawMotors = '';
  String rawEvents = '';
  String rawAsks = '';
  Watch? watch;
  final Map<String, String> progress = {};
}
