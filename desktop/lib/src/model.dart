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

  /// The week in numbers (`flarmony score --records`, read at most once a minute while the window is seen; 3.0.112).
  Map<String, ScoreRow> score = {};
  DateTime _scoreRead = DateTime.fromMillisecondsSinceEpoch(0);

  /// The note at the bottom after a button (the Mac app's toast): a success goes by itself, an error stays until closed.
  String message = '';
  bool messageError = false;
  Timer? _messageTimer;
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
    _messageTimer?.cancel();
    super.dispose();
  }

  void notify(String text, {bool error = false}) {
    message = text;
    messageError = error;
    _messageTimer?.cancel();
    if (!error && text.isNotEmpty) {
      _messageTimer = Timer(const Duration(seconds: 5), () {
        if (message == text) {
          message = '';
          notifyListeners();
        }
      });
    }
    notifyListeners();
  }

  void clearMessage() => notify('');

  /// The slow numbers: once a minute at most, and only while the window is seen; true when they were read.
  Future<bool> _readSlow() async {
    if (!seen || DateTime.now().difference(_scoreRead) < const Duration(minutes: 1)) return false;
    _scoreRead = DateTime.now();
    final r = await cli.run(['score', '--records']);
    if (r.code != 0) return false;
    score = ScoreRow.parse(r.out);
    return true;
  }

  Future<void> refresh() async {
    if (_busy) return;
    _busy = true;
    _read = DateTime.now();
    try {
      final r = await cli.run(['snapshot']);
      final slow = await _readSlow();
      if (r.out == _last) {
        if (slow) notifyListeners();
        return;
      }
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

  /// A flarmony command the owner asked for (a button), then everything read again; [success] goes in the note at the
  /// bottom when it worked, the command's own words when it did not.
  Future<CliResult> act(List<String> args, {String? success}) async {
    final r = await cli.run(args);
    if (success != null || r.code != 0) {
      final out = r.out.trim().replaceAll('flarmony: ', '');
      if (r.code == 0) {
        notify(success!);
      } else {
        notify(out.isEmpty ? L('Komut başarısız oldu.', 'The command failed.') : out, error: true);
      }
    }
    _last = '';
    await refresh();
    return r;
  }

  Future<CliResult> setBudget(String mode) => act(['budget', mode], success: L('Yeni görevler: ${_budget(mode)}', 'New tasks: ${_budget(mode)}'));
  Future<CliResult> halt() => act(['halt'], success: L('Hepsi durdu: yeni görev başlamıyor.', 'All stopped: no new task starts.'));
  Future<CliResult> resume() => act(['resume'], success: L('Devam: görevler yeniden başlayabilir.', 'Resumed: tasks can start again.'));
  Future<CliResult> startNow(String p) => act(['dispatch', '--now', p], success: L('$p: sıradaki iş başlatıldı.', '$p: the next work was started.'));
  Future<CliResult> writeReviewer(String p, String text) =>
      act(['msg', 'add', p, text], success: L("Mesaj gönderildi; reviewer bir sonraki turunda okur.", 'Sent; the reviewer reads it in its next run.'));
  Future<CliResult> removeProject(String p) =>
      act(['project', 'rm', p], success: L("$p Flarmony'den çıkarıldı (klasörü yerinde).", '$p was taken out of Flarmony (its folder stays).'));

  /// A project's queue and its finished tasks, read when its "İşler" tab is open (`flarmony work`, `flarmony tasks`).
  Future<(WorkInfo, List<TaskDone>)> loadWork(String p) async {
    final w = await cli.run(['work', p]);
    final t = await cli.run(['tasks']);
    final done = TaskDone.parse(t.out).where((x) => x.project == p).toList()..sort((a, b) => b.end.compareTo(a.end));
    return (WorkInfo.parse(w.out), done);
  }

  String _budget(String b) => switch (b) { 'tight' => L('Yalnız öncelikli', 'Priority only'), 'stop' => L('Beklesin', 'Hold'), _ => L('Başlasın', 'Start') };

  Future<CliResult> setMode(String project, bool on) => act(['mode', project, on ? 'headless' : 'off'],
      success: on ? L('$project arka planda çalışıyor.', '$project runs in the background.') : L('$project yeni görev almıyor.', '$project takes no new task.'));
  Future<CliResult> rate(RatePick p, String rating) => act(['rate', p.project, p.task, rating]);
  /// "Ekle": its answer goes back to the dialog, which shows what went wrong until the owner changes it (3.0.112).
  /// A new project (3.0.114, the Mac's first choice since 3.0.42): `flarmony project new <name>` makes its folder in the
  /// home folder (NEW_PROJECT_DIR), starts git there and adds it.
  Future<CliResult> newProject(String name) async {
    final r = await cli.run(['project', 'new', name]);
    _last = '';
    await refresh();
    return r;
  }

  Future<CliResult> addProject(String name, String path) async {
    final r = await cli.run(['project', 'add', name, '--path', path]);
    _last = '';
    await refresh();
    return r;
  }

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
