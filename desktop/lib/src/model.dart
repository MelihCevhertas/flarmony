// The app's data: one `flarmony snapshot` every 15 seconds while the window is seen, every two minutes while it is
// hidden in the tray or minimized (3.0.108: the Mac app kept its Mac hot all night reading every 15 seconds whoever
// could see it). Nothing here changes the page the owner is on (the owner, 2 Dec: "Let a question come; the page must
// not change").
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'cli.dart';
import 'records.dart';
import 'words.dart';

class Model extends ChangeNotifier {
  Model(this.cli);

  Cli cli; // replaced when the WSL distribution is changed in the settings
  Brief brief = Brief();
  List<Project> projects = [];
  List<Ask> asks = [];
  List<EventItem> events = [];
  Map<String, Progress> progress = {};
  List<Motor> motors = []; // the AI tools here (M5)
  Map<String, Roles> roles = {}; // each project's executor, reviewer, auditor (M5)
  String version = '';
  String error = '';
  String _last = '';
  bool _busy = false;
  Timer? _timer;

  /// A new question since the last read: a note on the page the owner is on, never a page change.
  String? notice;
  final Set<String> _seen = {};

  /// Whether the window is on screen (3.0.108): set by Desktop. Hidden, the snapshot is read every [hiddenEvery]
  /// (a question still comes as a notification, at most that late).
  bool seen = true;
  static const hiddenEvery = Duration(minutes: 2);
  DateTime _read = DateTime.fromMillisecondsSinceEpoch(0);

  void start({Duration every = const Duration(seconds: 15)}) {
    refresh();
    _timer = Timer.periodic(every, (_) => tick());
  }

  /// The timer's turn: the window seen, a read every time; hidden, one every [hiddenEvery].
  void tick([DateTime? now]) {
    if (seen || (now ?? DateTime.now()).difference(_read) >= hiddenEvery) refresh();
  }

  /// The window was shown or hidden: what comes into view is read at once.
  void setSeen(bool v) {
    if (seen == v) return;
    seen = v;
    if (v) refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    if (_busy) return;
    _busy = true;
    _read = DateTime.now();
    try {
      final r = await cli.run(['snapshot']);
      if (r.out == _last) return;
      _last = r.out;
      apply(r.code, r.out);
    } finally {
      _busy = false;
    }
  }

  /// What one snapshot says (also the tests' way in).
  void apply(int code, String out) {
    final secs = code == 0 ? sections(out) : null;
    if (secs == null) {
      error = out.trim().isEmpty ? 'flarmony snapshot: exit $code' : out.trim();
      notifyListeners();
      return;
    }
    error = '';
    String body(String name) => secs.where((s) => s.name == name).map((s) => s.body).join();
    final b = secs.where((s) => s.name == 'brief').toList();
    brief = b.isNotEmpty && b.first.arg == '0' ? Brief.parse(b.first.body) : (Brief()..error = body('brief'));
    if (brief.ownerLang.isNotEmpty) Words.useOwner(brief.ownerLang);
    projects = Project.parse(body('projects'));
    progress = {for (final s in secs.where((s) => s.name == 'progress')) s.arg: Progress.parse(s.body)};
    events = EventItem.parse(body('events')).reversed.toList();
    motors = Motor.parse(body('motors'));
    roles = Roles.parse(body('motors'));
    final v = secs.where((s) => s.name == 'flarmony').toList();
    if (v.isNotEmpty) version = v.first.arg;
    final fresh = Ask.parse(body('asks'));
    final first = _seen.isEmpty && asks.isEmpty;
    final open = fresh.where((a) => a.state == 'open' && !a.held).toList();
    final come = open.where((a) => !_seen.contains(a.id)).toList();
    if (!first && come.isNotEmpty) {
      notice = L('Yeni soru · ${come.first.project} ${come.first.qid}', 'New question · ${come.first.project} ${come.first.qid}');
    }
    _seen.addAll(open.map((a) => a.id));
    asks = fresh;
    notifyListeners();
  }

  void clearNotice() {
    notice = null;
    notifyListeners();
  }

  /// A flarmony command the owner asked for (a button), then everything read again.
  Future<CliResult> act(List<String> args) async {
    final r = await cli.run(args);
    _last = '';
    await refresh();
    return r;
  }

  Future<CliResult> setMode(String project, bool on) => act(['mode', project, on ? 'headless' : 'off']);
  Future<CliResult> rate(RatePick p, String rating) => act(['rate', p.project, p.task, rating]);
  Future<CliResult> addProject(String name, String path) => act(['project', 'add', name, '--path', path]);

  /// A project's roles (M5; 3.0.99: any tool found here for any role it can take, no weekly auditor):
  /// `flarmony project set <p> executor|reviewer|second <motor>`, `… auditor <who>`, `… audit <percent>`.
  Future<CliResult> setExecutor(String p, String motor) => act(['project', 'set', p, 'executor', motor]);
  Future<CliResult> setReviewer(String p, String motor) => act(['project', 'set', p, 'reviewer', motor]);
  Future<CliResult> setSecond(String p, String motor) => act(['project', 'set', p, 'second', motor]);
  Future<CliResult> setAuditor(String p, String who) => act(['project', 'set', p, 'auditor', who.isEmpty ? 'off' : who]);
  Future<CliResult> setAuditPct(String p, int pct) => act(['project', 'set', p, 'audit', '$pct']);

  /// The owner's answer, sent only by Send: `flarmony asks answer <project> <Qn> <text>`.
  Future<CliResult> answer(Ask a, String text) async {
    final r = await cli.run(['asks', 'answer', a.project, a.qid, text]);
    await refresh();
    return r;
  }
}
