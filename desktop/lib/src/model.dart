// The app's data and actions (macapp/Sources/Model.swift, ModelActions.swift, Audit.swift's Model extension): one
// `flarmony snapshot` when PollPlan says so (3.0.108), the window's own reads beside it, and every button's command
// with its words. The page changes only when the owner picks one (`tab`): a question that comes in shows `askNotice`
// over the page (the owner, 2 Dec 22:05: "Let a question come; the page must not change").
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;

import 'cli.dart';
import 'clock.dart';
import 'data.dart';
import 'host.dart';
import 'look.dart';
import 'model_owner.dart';
import 'presence.dart';
import 'prefs.dart';
import 'records.dart';
import 'timeline_data.dart';
import 'words.dart';

part 'model_actions.dart';
part 'model_read.dart';

/// A question that wants the owner, shown over the open page (3.0.63). With a qid: one urgent question; urgent
/// without a qid: `count` new urgent ones; not urgent: the morning reminder of the open questions.
class AskNotice {
  const AskNotice({this.project = '', this.qid = '', this.urgent = false, this.count = 0});
  final String project;
  final String qid;
  final bool urgent;
  final int count;

  /// The open urgent questions (high risk, or Flarmony's own), which the app has now seen, and the notice for those it had not; null when none
  /// is new. The drill's questions are its own: it answers them itself within minutes.
  static (List<String>, AskNotice?) newUrgent(List<AskItem> asks, Set<String> seen) {
    final open = asks.where((a) => a.state == 'open' && !a.held && a.urgent && a.project != 'drill').toList();
    final fresh = open.where((a) => !seen.contains(a.id)).toList();
    final ids = open.map((a) => a.id).toList();
    if (fresh.isEmpty) return (ids, null);
    final first = fresh.first;
    return (
      ids,
      fresh.length == 1
          ? AskNotice(project: first.project, qid: first.qid, urgent: true, count: 1)
          : AskNotice(urgent: true, count: fresh.length),
    );
  }

  /// Still worth showing: its question is open (answered elsewhere: it goes), or for the others any such question is.
  bool stillOpen(List<AskItem> asks) {
    if (qid.isNotEmpty) return asks.any((a) => a.project == project && a.qid == qid && a.state == 'open');
    if (urgent) return asks.any((a) => a.state == 'open' && !a.held && a.urgent);
    return asks.any((a) => a.state == 'open' && !a.held);
  }

  @override
  bool operator ==(Object other) =>
      other is AskNotice && other.project == project && other.qid == qid && other.urgent == urgent && other.count == count;

  @override
  int get hashCode => Object.hash(project, qid, urgent, count);
}

class Model extends ChangeNotifier {
  Model(this.cli, {Host? host, Prefs? prefs})
      : host = host ?? Host(),
        prefs = prefs ?? Prefs.memory() {
    Lang.pick = this.prefs.lang;
    final cached = this.prefs.ownerLang;
    if (cached != null && cached.isNotEmpty) Lang.owner = cached; // the owner's language from the last start (3.0.71)
    order = this.prefs.projectOrder;
    _timelineFilter = TimelineFilter(this.prefs.timelineHidden.toSet());
  }

  Cli cli; // replaced when the WSL distribution is changed in the settings
  final Host host;
  final Prefs prefs;

  Snapshot snap = Snapshot();
  List<ProjectItem> projects = [];
  Map<String, ProgressInfo> progress = {};
  List<EventItem> events = [];
  List<AskItem> asks = [];

  /// The projects whose questions file is there and could not be read: their questions stay as last read (3.0.143).
  List<String> asksUnread = [];

  /// Answers written and not sent, by question (`AskItem.id`): a card that leaves the page keeps its words (3.0.143).
  final Map<String, String> drafts = {};
  Map<String, UsageInfo> usage = {};
  QuotaInfo quota = QuotaInfo();
  Map<String, List<TaskCost>> tasks = {};
  List<Lesson> lessons = [];
  StatsInfo stats = StatsInfo();
  ScoreInfo score = ScoreInfo();

  /// The last read of the week's numbers failed: `score` is what was read before it (3.0.139).
  bool scoreFailed = false;
  final Map<String, WorkInfo> work = {};

  /// The release of the core (the snapshot's @@flarmony).
  String version = '';

  /// The toast at the bottom: a success goes away by itself after 5 seconds, an error stays until closed.
  String message = '';
  bool messageError = false;
  Timer? _messageTimer;

  int _tab = 0;

  /// 0 Genel bakış, 4 Zaman çizgisi, 1 a project, 2 Sorular, 3 Olaylar, 5 Ayarlar, 6 Denetim. Only the owner changes it
  /// (3.0.63): a question that comes in never turns the page, it shows `askNotice` over the page.
  int get tab => _tab;
  set tab(int v) {
    _tab = v;
    if (v == 2) askNotice = null;
    notifyListeners();
  }

  /// A question waiting for the owner, shown over whatever page is open until the owner goes to it or closes it.
  AskNotice? _askNotice;
  AskNotice? get askNotice => _askNotice;
  set askNotice(AskNotice? n) {
    _askNotice = n;
    notifyListeners();
  }

  String? selectedProject;

  String lessonDraft = ''; // being written on the events page, which goes when another page opens (3.0.146)

  TimelineData timeline = TimelineData();
  int timelineHours = 12;

  /// The last read of the timeline failed: `timeline` is what was read before it (3.0.143).
  bool timelineFailed = false;
  TimelineFilter _timelineFilter = TimelineFilter(<String>{});
  TimelineFilter get timelineFilter => _timelineFilter.within(projects.map((p) => p.name).toList());

  /// The owner's order of the projects (the sidebar, the cards); kept on this machine.
  List<String> order = [];

  /// Set by the window: show it for a question (the morning one, a high-risk one) without moving its page or taking
  /// the keyboard (3.0.63).
  VoidCallback? onMorning;

  /// The add-project sheet and the setup guide, shown over the window.
  bool _showAddProject = false;
  bool get showAddProject => _showAddProject;
  set showAddProject(bool v) {
    _showAddProject = v;
    notifyListeners();
  }

  bool _showGuide = false;
  bool get showGuide => _showGuide;
  set showGuide(bool v) {
    _showGuide = v;
    notifyListeners();
  }

  /// system | light | dark (this machine only)
  String get appearance => prefs.appearance;

  Timer? _timer;
  Presence presence = Presence.window;
  Watch _watch = const Watch();
  String _lastStamp = '';
  String _lastAskStamp = '';
  DateTime _lastSnapshot = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastUsage = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastQuota = DateTime.fromMillisecondsSinceEpoch(0);
  bool _busy = false;
  bool _pending = false;
  bool _usageBusy = false;
  bool _quotaBusy = false;
  bool _timelineBusy = false;

  /// What the last refresh read, part by part: a part that did not change is not published again.
  Map<String, String> _lastRaw = {};

  /// The 15-second look (3.0.108): stat on the watched paths, the reads only when PollPlan says.
  void start({Duration every = const Duration(seconds: 15)}) {
    refresh();
    refreshUsage();
    _timer = Timer.periodic(every, (_) => look());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _messageTimer?.cancel();
    super.dispose();
  }

  Future<void> look([DateTime? at]) async {
    final now = at ?? DateTime.now();
    final changed = await host.stamp(_watch.all) != _lastStamp;
    final askChanged = await host.stamp(_watch.asks) != _lastAskStamp;
    final plan = PollPlan.decide(presence,
        watched: _watch.all.isNotEmpty,
        changed: changed,
        askChanged: askChanged,
        sinceSnapshot: now.difference(_lastSnapshot),
        sinceUsage: now.difference(_lastUsage),
        sinceQuota: now.difference(_lastQuota));
    if (plan.snapshot) refresh();
    if (plan.usage) refreshUsage();
    if (plan.quota) readQuota();
    helpRefused(now);
  }

  /// Its own dispatch for the folders macOS keeps from the background job (model_owner.dart): one at a time.
  bool helping = false;
  DateTime lastHelp = DateTime.fromMillisecondsSinceEpoch(0);

  /// The window was seen or hidden, the screens slept or woke (3.0.108). What comes into view is read at once.
  void setPresence(Presence p) {
    if (p == presence) return;
    final was = presence;
    presence = p;
    if (p == Presence.window) {
      refresh();
      refreshUsage();
    } else if (was == Presence.away) {
      refresh();
    }
  }

  /// The open questions that have reached the owner (3.0.143: held ones brought a reminder that led to "No open question").
  int get openAskCount => asks.where((a) => a.state == 'open' && !a.held).length;

  /// Projects in the owner's order; a project the owner has not placed yet keeps its place from projects.conf, after
  /// the placed ones.
  static List<ProjectItem> ordered(List<ProjectItem> items, List<String> order) {
    final rank = <String, int>{};
    for (var i = 0; i < order.length; i++) {
      rank.putIfAbsent(order[i], () => i);
    }
    final idx = [for (var i = 0; i < items.length; i++) i];
    idx.sort((a, b) {
      final ra = rank[items[a].name] ?? (order.length + a);
      final rb = rank[items[b].name] ?? (order.length + b);
      return ra != rb ? ra.compareTo(rb) : a.compareTo(b);
    });
    return [for (final i in idx) items[i]];
  }

  /// Drag and drop: the dragged card takes the target's place (after it when it came from above).
  void moveProjectOnto(String name, String target) {
    final names = projects.map((p) => p.name).toList();
    final from = names.indexOf(name), to = names.indexOf(target);
    if (name == target || from < 0 || to < 0) return;
    names.removeAt(from);
    final t = names.indexOf(target);
    names.insert(from < to ? t + 1 : t, name);
    _applyOrder(names);
  }

  /// Menu: up (-1), down (+1), to the top (-1000), to the bottom (+1000).
  void moveProject(String name, int delta) {
    final names = projects.map((p) => p.name).toList();
    final i = names.indexOf(name);
    if (i < 0) return;
    final j = (i + delta).clamp(0, names.length - 1);
    if (i == j) return;
    names.removeAt(i);
    names.insert(j, name);
    _applyOrder(names);
  }

  /// The sidebar's project list: a project dragged from one place to another (Flutter's reorder indices).
  void moveProjects(int from, int to) {
    final names = projects.map((p) => p.name).toList();
    if (from < 0 || from >= names.length) return;
    final n = names.removeAt(from);
    names.insert(to > from ? to - 1 : to, n);
    _applyOrder(names);
  }

  void _applyOrder(List<String> names) {
    order = names;
    prefs.projectOrder = names;
    projects = ordered(projects, names);
    notifyListeners();
  }

  void setAppearance(String a) {
    prefs.appearance = a;
    notifyListeners();
  }

  void setLanguage(String lang) {
    prefs.lang = lang;
    Lang.pick = lang;
    notifyListeners();
    sendLanguage(lang); // the questions' too (3.0.144)
  }

  void setTimelineFilter(TimelineFilter f) {
    _timelineFilter = f;
    prefs.timelineHidden = f.hidden.toList()..sort();
    notifyListeners();
  }

  int get tokensToday => usage.values.fold(0, (a, u) => a + (u.today?.total ?? 0));

  /// Tokens per day and Claude's limits, the tasks, lessons, stats, score and the open project's work.
  Future<void> refreshUsage() async {
    if (_usageBusy) return;
    _usageBusy = true;
    _lastUsage = DateTime.now();
    _lastQuota = _lastUsage;
    final sel = selectedProject;
    try {
      // a command that failed says nothing: the numbers read last stay (3.0.139: the week's card went away, as if
      // nothing had been done)
      final u = await _readOr(cli, ['usage', '--records'], UsageInfo.parse, usage);
      final q = await _readOr(cli, ['quota', '--records'], QuotaInfo.parse, quota);
      final t = await _readOr(cli, ['tasks'], TaskCost.parse, tasks);
      final l = await _readOr(cli, ['lessons', 'list', '40'], Lesson.parse, lessons);
      final st = await _readOr(cli, ['stats', '--records'], StatsInfo.parse, stats);
      final sc = await _readOr(cli, ['score', '--records'], ScoreInfo.parse, score, failed: (f) => scoreFailed = f);
      final w = sel == null ? null : await _readOr<WorkInfo?>(cli, ['work', sel], WorkInfo.parse, work[sel]);
      if (sel != null && w != null) work[sel] = w;
      usage = u;
      quota = q;
      tasks = t;
      lessons = l;
      stats = st;
      score = sc;
      notifyListeners();
    } finally {
      _usageBusy = false;
    }
  }

  /// The menu's limit line while only the menu bar is seen (3.0.108): `quota --records` alone, every five minutes.
  Future<void> readQuota() async {
    if (_quotaBusy) return;
    _quotaBusy = true;
    _lastQuota = DateTime.now();
    try {
      quota = await _readOr(cli, ['quota', '--records'], QuotaInfo.parse, quota);
      notifyListeners();
    } finally {
      _quotaBusy = false;
    }
  }

  /// The refresh button: reads Claude's limits now (flarmony allows it at most every 30 seconds).
  Future<void> refreshQuota() async {
    if (_quotaBusy) return;
    _quotaBusy = true;
    try {
      quota = QuotaInfo.parse((await cli.run(['quota', '--refresh', '--records'])).out);
      notifyListeners();
    } finally {
      _quotaBusy = false;
    }
  }

  /// One colour per project on every screen (by name, not by the cards' order). The timeline's marks take theirs from
  /// their kind where they are drawn (Swift's Model.loadTimeline: the colours of light and dark need the screen).
  Color quotaColor(String project) => projectColor(projects.map((p) => p.name).toList(), project);

  /// Once a day from ASK_HOUR (Flarmony's hour) on, while there are open questions: the window is shown with a notice
  /// that leads to Sorular. The page itself does not change (3.0.63).
  void checkMorning() {
    if (localHour() < snap.askHour || openAskCount == 0) return;
    final today = localDay();
    if (prefs.lastQuestionsDay == today) return;
    prefs.lastQuestionsDay = today;
    if (askNotice?.urgent != true) askNotice = const AskNotice();
    onMorning?.call();
  }

  /// A high-risk question (Flarmony's own ones too) reaches the owner the first time the app sees it, day or night:
  /// a beep, the window shown and a notice over the page. Never a page change (3.0.63).
  void checkUrgent() {
    final (open, notice) = AskNotice.newUrgent(asks, prefs.urgentAsksSeen.toSet());
    prefs.urgentAsksSeen = open; // only the open ones: the list stays short
    if (notice == null) return;
    askNotice = notice;
    onMorning?.call();
    host.beep();
  }

  Future<void> refresh() async {
    if (_busy) {
      _pending = true;
      return;
    }
    _busy = true;
    // how the watched paths stand as this read starts: a change while it runs is seen by the next look
    _lastSnapshot = DateTime.now();
    _lastStamp = await host.stamp(_watch.all);
    _lastAskStamp = await host.stamp(_watch.asks);
    try {
      // one call (W2, `flarmony snapshot`): brief, the projects, their progress, the events and the questions; a
      // flarmony without it, or a read cut off, is read the old way, one command at a time
      final all = await cli.run(['snapshot']);
      final secs = all.code == 0 ? sections(all.out) : null;
      _apply(secs != null ? _Read.of(secs) : await _readOld());
    } finally {
      _busy = false;
    }
    if (_pending) {
      _pending = false;
      await refresh();
    }
  }

  Future<_Read> _readOld() async {
    final b = await cli.run(['brief']);
    final r = _Read(briefCode: b.code, briefOut: b.out, rawProjects: (await cli.run(['project', 'list'])).out);
    for (final p in ProjectItem.parse(r.rawProjects)) {
      r.progress[p.name] = (await cli.run(['progress', p.name, '10'])).out;
    }
    r.rawEvents = (await cli.run(['events', '200'])).out;
    r.rawAsks = (await cli.run(['asks', 'full'])).out;
    return r;
  }

  /// What one `flarmony snapshot` says (the tests' and the drawings' way in); one cut off before @@end changes nothing.
  void applySnapshot(String out) {
    final secs = sections(out);
    if (secs != null) _apply(_Read.of(secs));
  }

  void _apply(_Read r) {
    final head = r.head;
    if (head != null) {
      version = head.arg;
      for (final f in records(head.body)) {
        switch (at(f, 0)) {
          case 'root':
            host.root = at(f, 1);
          case 'conf':
            host.conf = at(f, 1);
          case 'home':
            host.home = at(f, 1);
          case 'wsl':
            host.distro = at(f, 1);
        }
      }
    }
    final newProjects = ProjectItem.parse(r.rawProjects);
    final newProgress = <String, ProgressInfo>{};
    final rawProgress = StringBuffer();
    for (final p in newProjects) {
      final out = r.progress[p.name] ?? '';
      rawProgress.write(out);
      newProgress[p.name] = ProgressInfo.parse(out);
    }
    final raw = <String, String>{
      'brief': '${r.briefOut}${r.briefCode}${r.rawMotors}',
      'projects': r.rawProjects,
      'progress': rawProgress.toString(),
      'events': r.rawEvents,
      'asks': r.rawAsks,
    };
    bool changed(String k) => _lastRaw[k] != raw[k];
    if (changed('brief')) {
      final s = r.briefCode == 0 ? Snapshot.parse(r.briefOut) : (Snapshot()..error = r.briefOut);
      s.motors = MotorInfo.parse(r.rawMotors); // M5: a flarmony before it has none
      // the owner's language and Flarmony's zone become the app's defaults first (3.0.71): never written over a
      // language picked on the settings page
      if (s.ownerLang.isNotEmpty) {
        Lang.owner = Lang.code(s.ownerLang);
        if (prefs.ownerLang != Lang.owner) prefs.ownerLang = Lang.owner;
      }
      if (s.tzOffset != null) Clock.tzOffset = s.tzOffset;
      snap = s;
    }
    if (changed('projects')) projects = ordered(ProjectNames.keep(newProjects), order);
    if (changed('progress')) progress = newProgress;
    if (changed('events')) events = EventItem.parse(r.rawEvents).reversed.toList();
    if (changed('asks')) {
      final lost = AskItem.unread(r.rawAsks);
      asks = [...AskItem.parse(r.rawAsks), ...asks.where((a) => lost.contains(a.project))];
      asksUnread = lost;
    }
    final n = askNotice;
    if (n != null && !n.stillOpen(asks)) askNotice = null; // answered elsewhere
    final w = r.watch;
    if (w != null) _watch = w; // a cut-off read keeps the list it had
    _lastRaw = raw;
    if (snap.ok) {
      syncLanguage();
      checkMorning();
      checkUrgent();
    }
    notifyListeners();
  }

  /// Runs a flarmony command; the toast says `success` (or the command's error), then everything is read again.
  /// `quietError`: the window that asked shows the error itself (the add-project window, 3.0.115: the CLI's line came
  /// again in the note under it).
  Future<CliResult> act(List<String> args, {String? success, void Function(bool ok, String out)? then, bool quietError = false}) async {
    final r = await cli.run(args);
    final out = r.out.trim();
    final ok = r.code == 0;
    if (ok) {
      notify(success ?? out);
    } else if (!quietError) {
      final err = out.replaceAll('flarmony: ', '');
      notify(err.isEmpty ? L('Komut başarısız oldu.', 'The command failed.') : err, error: true);
    }
    then?.call(ok, r.out);
    await refresh();
    return r;
  }

  /// The toast at the bottom: a success goes away by itself after 5 seconds, an error stays until closed.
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

  /// The timeline's range (TimelineView.swift's picker): read again at once.
  void setTimelineHours(int hours) {
    timelineHours = hours;
    notifyListeners();
    loadTimeline();
  }

  /// A range picked while a read runs is read right after it, and only the picked one is shown (3.0.143); a read that
  /// failed changes nothing but `timelineFailed`.
  Future<void> loadTimeline() async {
    if (_timelineBusy) return;
    _timelineBusy = true;
    try {
      var hours = 0;
      while (hours != timelineHours) {
        hours = timelineHours;
        final r = await cli.run(['timeline', '--hours', '$hours']);
        if (hours != timelineHours) continue;
        final d = TimelineData.parse(r.out);
        timelineFailed = r.code != 0 || !d.loaded;
        if (!timelineFailed) timeline = d;
        notifyListeners();
      }
    } finally {
      _timelineBusy = false;
    }
  }

  /// The project's queued and finished tasks with their names and briefs (when its page opens, then every minute).
  Future<void> loadWork(String name) async {
    work[name] = WorkInfo.parse((await cli.run(['work', name])).out);
    notifyListeners();
  }

  /// What the app says when `flarmony diff` could not read the patch.
  static String diffFailed(String out) {
    var why = '';
    for (final l in out.split('\n').reversed) {
      if (l.startsWith('# could not read') || l.contains(' is not in ')) {
        why = l;
        break;
      }
    }
    return L('Fark okunamadı', 'The diff could not be read') + (why.isEmpty ? '.' : ': ${why.replaceAll('# ', '')}');
  }

  Future<void> removeProject(String name) async {
    final r = await act(['project', 'rm', name], success: L("${shownName(name)} Flarmony'den kaldırıldı (klasörüne dokunulmadı).", '${shownName(name)} removed from Flarmony (its folder was not touched).'));
    if (r.code == 0 && selectedProject == name) { // refused (it is running): its page stays (3.0.146)
      selectedProject = null;
      notifyListeners();
    }
  }

  // ---- dispatch --now in words (ModelActions.swift runNowText; a pure function, the tests read flarmony's output)

  static (String, bool) runNowText(String name, String out) {
    if (out.contains('LAUNCHED')) return (L('${shownName(name)}: arka planda başladı.', '${shownName(name)}: started in the background.'), false);
    if (out.contains('reason=held')) return (heldText(name, out), false); // 3.0.59: before IDLE, which it also says
    // 3.0.107: an IDLE with a reason has work queued; only a bare IDLE has none
    if (out.contains('reason=depends')) return (dependsText(name, out), false);
    if (out.contains('reason=writing')) {
      return (L('${shownName(name)}: reviewer sıradaki görevi yazıyor; bitince başlar.', '${shownName(name)}: the reviewer is writing the next task; it starts when that is done.'), false);
    }
    if (out.contains('reason=cap')) {
      return (L('${shownName(name)}: bugünkü görev sınırı doldu; sıradaki görevler yarın başlar.', "${shownName(name)}: today's task cap is used up; the next tasks start tomorrow."), false);
    }
    if (out.contains('IDLE') && !out.contains('reason=')) {
      // 3.0.125: the local reviewer had something to do (a message, a finished task): started, running, or held
      final r = _field(out.trim(), 'reviewer'), m = _field(out.trim(), 'msg');
      final about = m.isEmpty ? '' : ' ($m)';
      if (r == 'started') {
        return (L('${shownName(name)}: sırada görev yok; reviewer şimdi başladı$about, görevleri o yazacak.', '${shownName(name)}: no task queued; the reviewer started now$about and will write the tasks.'), false);
      }
      if (r == 'busy') {
        return (L('${shownName(name)}: sırada görev yok; reviewer çalışıyor$about, görevleri o yazacak.', '${shownName(name)}: no task queued; the reviewer is running$about and will write the tasks.'), false);
      }
      if (r == 'next') {
        return (
          L('${shownName(name)}: sırada görev yok; reviewer şu an başlatılamadı (limit, ağ ya da durdurma), engel kalkınca başlar$about.',
              '${shownName(name)}: no task queued; the reviewer could not start now (a limit, the network or a halt) and starts when that clears$about.'),
          false
        );
      }
      return (L('${shownName(name)}: sırada iş yok; reviewer iş verince kendiliğinden başlar.', '${shownName(name)}: no work queued; it starts by itself when the reviewer gives work.'), false);
    }
    if (out.contains('already going')) return (L('${shownName(name)}: zaten bir çalışma sürüyor.', '${shownName(name)}: a run is already going.'), false);
    if (out.contains('not headless')) {
      return (L('${shownName(name)}: arka planda çalışmıyor (çalışma biçimi başka).', '${shownName(name)}: it does not run in the background (another way of running).'), true);
    }
    if (out.contains('budget')) {
      return (L('${shownName(name)}: Claude limiti için bekliyor (Yeni görevler ayarı ya da pilot).', '${shownName(name)}: waiting for the Claude limit (the New tasks setting or the pilot).'), false);
    }
    if (out.contains('reason=secret')) {
      return (
        L("${shownName(name)}: son görevin commit'inde gizli bilgi bulundu; soruyu cevaplayınca sıra devam eder.",
            "${shownName(name)}: a secret was found in the last task's commit; the queue goes on when you answer the question."),
        false
      );
    }
    if (out.contains('reason=share')) {
      return (L('${shownName(name)}: haftalık pay sınırına geldi; yalnız öncelikli görevler başlar.', '${shownName(name)}: it reached its weekly share; only priority tasks start.'), false);
    }
    if (out.contains('reason=night')) return (L('${shownName(name)}: görev gece çalışacak diye işaretli.', '${shownName(name)}: the task is marked to run at night.'), false);
    if (out.contains('reason=gate')) return (L('${shownName(name)}: önce son görevin testleri çalışıyor.', "${shownName(name)}: the last task's tests run first."), false);
    if (out.contains('reason=dryrun')) {
      return (L('${shownName(name)}: deneme modunda; görev başlamadı, yalnız kaydedildi.', '${shownName(name)}: in trial mode; the task did not start, it was only recorded.'), false);
    }
    if (out.contains('reason=hours')) return (L('${shownName(name)}: çalışma saatleri dışında.', '${shownName(name)}: outside its working hours.'), false);
    if (out.contains('reason=settings')) return (L('${shownName(name)}: ayar dosyası okunamıyor; okunana kadar görev başlamaz.', '${shownName(name)}: its settings cannot be read; no task starts until they can.'), true);
    if (out.contains('reason=halt')) return (L('${shownName(name)}: her şey durduruldu; önce devam et.', '${shownName(name)}: everything is stopped; resume first.'), false);
    if (out.contains('HOLD')) return (L('${shownName(name)}: görev yerleri dolu; sıra gelince başlar.', '${shownName(name)}: all task slots are taken; it starts when its turn comes.'), false);
    if (out.contains('flarmony:')) return (out.replaceAll('flarmony: ', ''), true);
    return (out, false);
  }

  static String _field(String out, String k) {
    for (final w in out.split(' ')) {
      if (w.startsWith('$k=')) return w.substring(k.length + 1);
    }
    return '';
  }

  /// "p: IDLE reason=held after=L84 interval=60 reviewer=fired": the queue waits for the reviewer to look at the last
  /// task, and "Şimdi başlat" started the reviewer (3.0.59).
  static String heldText(String name, String out) {
    final after = _field(out, 'after');
    final task = after.isEmpty ? L('son görev', 'the last task') : after;
    final head = L("${shownName(name)}: $task yarım kaldı; sıradaki görevler reviewer'ın ona bakmasını bekliyor.",
        '${shownName(name)}: $task was left unfinished; the next tasks wait for the reviewer to look at it.');
    switch (_field(out, 'reviewer')) {
      case 'fired':
        return head + L(" Reviewer'ı şimdi başlattım; bakınca sıra kendiliğinden devam eder.", ' I started the reviewer now; the queue goes on by itself once it has looked.');
      case 'busy':
        return head + L(' Reviewer şu an çalışıyor; bitince sıra devam eder.', ' The reviewer is running now; the queue goes on when it ends.');
      case 'next':
        return head +
            L(' Reviewer şu an başlatılamadı (limit, ağ ya da durdurma); engel kalkınca başlar.', ' The reviewer could not start now (a limit, the network or a halt); it starts when that clears.');
      default:
        return head + L(' Reviewer bir sonraki turunda bakar.', ' The reviewer looks in its next run.');
    }
  }

  /// "p: IDLE reason=depends on=G167 file=50_G169.md stuck=1 interval=15 reviewer=fired" (3.0.107).
  static String dependsText(String name, String out) {
    final o = _field(out, 'on');
    final on = o.isEmpty ? L('başka bir görev', 'another task') : o.replaceAll(',', ', ');
    if (_field(out, 'stuck') != '1') {
      return L('${shownName(name)}: sıradaki görevler $on görevini bekliyor; o bitince başlar.', '${shownName(name)}: the next tasks wait for $on; they start when it is done.');
    }
    final head = L('${shownName(name)}: sıradaki görevler $on görevini bekliyor; o görev bitmiş sayılmıyor ve kendiliğinden bitmeyecek.',
        '${shownName(name)}: the next tasks wait for $on; it does not count as done and will not get done by itself.');
    switch (_field(out, 'reviewer')) {
      case 'fired':
        return head + L(" Reviewer'ı şimdi başlattım; sırayı o düzeltir.", ' I started the reviewer now; it settles the queue.');
      case 'busy':
        return head + L(' Reviewer şu an çalışıyor; sırayı o düzeltir.', ' The reviewer is running now; it settles the queue.');
      case 'next':
        return head +
            L(' Reviewer şu an başlatılamadı (limit, ağ ya da durdurma); engel kalkınca başlar.', ' The reviewer could not start now (a limit, the network or a halt); it starts when that clears.');
      default:
        return head + L(' Reviewer bir sonraki turunda sırayı düzeltir.', ' The reviewer settles the queue in its next run.');
    }
  }
}
