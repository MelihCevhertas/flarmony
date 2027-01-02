// The model's actions and the words of the window's parts (macapp/Sources/ModelActions.swift, Model.swift's
// attention and limit lines, Audit.swift's Model extension): every button's flarmony command with what the toast says.
// Part of model.dart (no source file over 700 lines).
part of 'model.dart';

/// What the command prints, parsed; `old` when it failed (`failed` is told which of the two).
Future<T> _readOr<T>(Cli cli, List<String> args, T Function(String) parse, T old, {void Function(bool)? failed}) async {
  final r = await cli.run(args);
  failed?.call(r.code != 0);
  return r.code == 0 ? parse(r.out) : old;
}

/// The projects whose run `halt` could not stop at that moment ("…; not stopped yet, the next dispatch stops it (2
/// minutes at most): a b (flarmony resume goes on)", 3.0.140); empty when all stopped.
String haltLeft(String out) => RegExp(r'not stopped yet, [^:]*: (.*) \(flarmony resume').firstMatch(out)?.group(1) ?? '';

/// `reviewer fire`'s answer in words: the toast, and whether it is an error (a pure function, as runNowText).
(String, bool) reviewerFireText(String name, String out) {
  final hits = [for (final f in records(out)) if (const ['FIRED', 'PENDING', 'NOT-SET', 'FIRE-FAILED'].contains(at(f, 0))) f];
  if (hits.isEmpty) {
    final t = out.trim().replaceAll('flarmony: ', '');
    return (t.isEmpty ? L('${shownName(name)}: reviewer başlatılamadı.', '${shownName(name)}: the reviewer could not be started.') : t, true);
  }
  final v = at(hits.first, 1);
  switch (at(hits.first, 0)) {
    case 'FIRED':
      return v == 'local-next'
          ? (
              L('${shownName(name)}: reviewer şu an başlatılamadı (limit, ağ ya da durdurma); engel kalkınca ilk kontrolde başlar.',
                  '${shownName(name)}: the reviewer could not start now (a limit, the network or a halt); it starts at the first check after that clears.'),
              false
            )
          : (L('${shownName(name)}: reviewer şimdi başladı.', '${shownName(name)}: the reviewer started now.'), false);
    case 'PENDING':
      return (
        v == 'busy' ? L('${shownName(name)}: reviewer şu an çalışıyor.', '${shownName(name)}: the reviewer is running now.') : L('${shownName(name)}: reviewer az önce başlatıldı.', '${shownName(name)}: the reviewer was just started.'),
        false
      );
    case 'NOT-SET':
      return (
        L("${shownName(name)}: reviewer'ı Claude'un bulutunda ve anında başlatma kurulu değil; sıradaki saatinde çalışır.",
            "${shownName(name)}: its reviewer runs in Claude's cloud and instant start is not set up; it runs at its next hour."),
        false
      );
    default:
      return (L('${shownName(name)}: reviewer başlatılamadı (HTTP $v).', '${shownName(name)}: the reviewer could not be started (HTTP $v).'), true);
  }
}

extension ModelActions on Model {
  /// What needs the owner: bin/flarmony's list, then the limit warnings, most urgent first (a stable order).
  List<AttentionItem> get allAttention {
    final items = [...snap.attention];
    final q = quota.main; // the limits of the tool that does the work (3.0.144)
    // with the pilot on, Flarmony acts on the limits itself: no "the limit is filling" warning for the owner
    if (q.hasNumbers && !snap.pilot.on) {
      for (final (key, code) in const [('five_hour', 'quota5'), ('seven_day', 'quota7')]) {
        final w = q.windows[key];
        final r = w?.reset;
        if (w == null || !w.isOpen || w.used < 80 || r == null) continue;
        // the owner, 30 Nov ("it resets in 10 minutes, no need to ask"): only when the pace so far fills it before the
        // reset, and not in its last 15 minutes
        if (!quotaWorthAsking(used: w.used, reset: r, span: key == 'five_hour' ? 18000 : 604800, now: nowEpoch())) continue;
        items.add(AttentionItem(w.used >= 90 ? 'orange' : 'amber', code, '', pctText(w.used), clockText(r)));
      }
    }
    if (quota.tool == 'claude' && !q.off && q.failed && const ['no-login', 'keychain-denied', 'format'].contains(q.error)) {
      items.add(AttentionItem('orange', 'quotaerr', '', q.error, ''));
    }
    final idx = [for (var i = 0; i < items.length; i++) i];
    idx.sort((a, b) => items[a].rank != items[b].rank ? items[a].rank.compareTo(items[b].rank) : a.compareTo(b));
    return [for (final i in idx) items[i]];
  }

  /// Under the overview's title.
  String get headerLine {
    final s = snap;
    final parts = [s.now.isEmpty ? '–' : s.now];
    parts.add(L('${s.working} görev çalışıyor (aynı anda en fazla ${s.maxActive})', '${s.working} tasks running (at most ${s.maxActive} at a time)'));
    if (s.dispatchInstalled) {
      parts.add(L('Mac kontrolü ${fmtDur(s.dispatchAge)} önce baktı', 'the Mac check looked ${fmtDur(s.dispatchAge)} ago'));
    }
    return parts.join(' · ');
  }

  /// The calm line when nothing needs the owner.
  String get calmLine {
    final codes = projects.map((p) => snap.state(p.name).code).toList();
    final working = codes.where((c) => c == 'working' || c == 'starting').length;
    final queued = codes.where((c) => c == 'queued').length;
    if (working == 0 && queued == 0) {
      final fresh = projects.map((p) => p.name).where((n) => snap.unready.contains(n) && const {'settingup', 'reviewing'}.contains(snap.state(n).code)).toList();
      if (fresh.isNotEmpty) {
        return L("${fresh.map(shownName).join(', ')} kuruluyor; soruları birkaç dakika içinde Sorular sayfasına gelir.",
            '${fresh.map(shownName).join(', ')} is being set up; its questions come to the Questions page in a few minutes.');
      }
      return L("Şu an çalışan görev yok; reviewer'lar yeni iş verince başlar.", 'No task running now; tasks start when the reviewers give new work.');
    }
    var t = L('Şu an $working proje çalışıyor', '$working projects running now');
    if (queued > 0) t += L(', $queued projede görev sırada', ', tasks queued in $queued projects');
    return '$t.';
  }

  /// The ⓘ of the limits: where the numbers come from and how the per-project parts are estimated.
  String get quotaInfoText {
    final q = quota;
    var t = L(
        "Yüzdeler, claude.ai'nin ve Claude Code'un /usage ekranının gösterdiği sayılardır. Flarmony bunları Claude Code'un girişiyle 5 dakikada bir okur; giriş bilgisi hiçbir yere yazılmaz.",
        "The percentages are the numbers claude.ai and Claude Code's /usage screen show. Flarmony reads them every 5 minutes with Claude Code's login; the login is not written anywhere.");
    t += L(
        "\n\nProje payları tahmindir: Anthropic limiti proje başına vermez. Flarmony her projenin Mac'teki Claude Code kullanımını önce \"API karşılığı\"na çevirir: aynı iş Claude API'siyle yapılsaydı tutacak para. Sen bu parayı ödemiyorsun; kullanım planının limitinden düşüyor, dolar yalnız ölçü birimi. Sonra kapanan 5 saatlik pencerelerden \"API karşılığı \$1, limitin yüzde kaçı\" oranını çıkarır. İlk pencere kapanana kadar paylar API karşılığı olarak görünür.",
        "\n\nThe projects' shares are estimates: Anthropic does not give the limit per project. Flarmony first turns each project's Claude Code use on the Mac into its \"API equivalent\": what the same work would cost with the Claude API. You do not pay this; it comes out of your plan's limit, and the dollar is only a unit. Then it works out from the closed 5-hour windows what share of the limit \$1 of API equivalent is. Until the first window closes the shares show as API equivalents.");
    final w = q.windowUSD;
    if (w != null) {
      t += L('\n\nŞu anki tahmin (${q.calibrated} kapanan pencere): 5 saatlik limitin tamamı ≈ ${usdText(w)}',
          '\n\nThe current estimate (${q.calibrated} closed windows): the whole 5-hour limit ≈ ${usdText(w)}');
      final k = q.weekUSD;
      if (k != null) t += L(', haftalık limitin tamamı ≈ ${usdText(k)}', ', the whole weekly limit ≈ ${usdText(k)}');
      t += L(' API karşılığı kullanıma denk geliyor.', ' of API-equivalent use.');
    }
    t += L(
        "\n\n\"Mac'te diğer\": kayıtlı proje olmayan klasörlerdeki Claude Code oturumları. \"Diğer\": claude.ai sohbetlerin ve Mac dışındaki her şey. Bu Mac'te çalışan reviewer'ın harcadığı kendi projesinde sayılır; Claude'un bulutunda çalışanınki bu Mac'in kayıtlarında yoktur, \"Diğer\"in içindedir. Tur sayıları ve süreleri her projenin sayfasında.",
        "\n\n\"Other on the Mac\": Claude Code sessions in folders that are not registered projects. \"Other\": your claude.ai chats and everything off the Mac. What a reviewer on this Mac spends counts to its own project; what one in Claude's cloud spends is not in this Mac's records and is a part of \"Other\". Their run counts and times are on each project's page.");
    return t;
  }

  /// The parts of a limit bar: each project, "Mac'te diğer" and "Diğer" once calibrated, else the total.
  List<(String, Color, double, String)> quotaSegments(String key) {
    final q = quota;
    final used = q.openUsed(key);
    final shares = q.shares[key] ?? const <QuotaShare>[];
    if (!shares.any((s) => s.pct != null)) {
      return used > 0 ? [('_total', Look.amber, used, L('Toplam', 'Total'))] : [];
    }
    final out = <(String, Color, double, String)>[];
    for (final sh in shares) {
      final v = sh.pct;
      if (v != null && v >= 0.3) {
        out.add((sh.project, quotaColor(sh.project), v, sh.project == '_mac' ? L("Mac'te diğer", 'Other on the Mac') : shownName(sh.project)));
      }
    }
    final o = q.other[key];
    if (o != null && o >= 0.3) out.add(('_other', quotaColor('_other'), o, L('Diğer', 'Other')));
    return out;
  }

  /// The owner's message to the project's reviewer; with the API trigger set up the reviewer starts at once.
  Future<(bool, String)> sendMessage(String project, String text) async {
    final r = await cli.run(['msg', 'add', project, text]);
    final recs = records(r.out);
    var msg = r.out.trim();
    final added = recs.any((f) => at(f, 0) == 'ADDED');
    for (final f in recs) {
      final k = at(f, 0);
      if (!const ['FIRED', 'PENDING', 'NOT-SET', 'FIRE-FAILED'].contains(k)) continue;
      switch (k) {
        case 'FIRED':
          // 3.0.125: a local reviewer starts at once; "local-next" when a limit, the network or a halt holds it
          msg = at(f, 1) == 'local-next'
              ? L('Gönderildi. Reviewer şu an başlatılamadı (limit, ağ ya da durdurma); engel kalkınca ilk kontrolde başlar ve burada cevaplar.',
                  'Sent. The reviewer could not start now (a limit, the network or a halt); it starts at the first check after that clears and answers here.')
              : L('Gönderildi. Reviewer şimdi başladı; birkaç dakika içinde burada cevaplar.', 'Sent. The reviewer started now; it answers here within a few minutes.');
        case 'PENDING':
          msg = at(f, 1) == 'busy'
              ? L('Gönderildi. Reviewer şu an çalışıyor; bitince mesajın için yeniden başlar.', 'Sent. The reviewer is running now; it starts again for your message when it ends.')
              : L('Gönderildi. Reviewer az önce başlatıldı; bu mesajı o ya da hemen arkasından başlayan görür.',
                  'Sent. The reviewer was just started; it or the one starting right after it sees this message.');
        case 'NOT-SET':
          msg = L("Gönderildi. Reviewer'ın sıradaki turunda cevaplanır (gündüz en geç 1 saat, gece 2 saat).",
              "Sent. It is answered in the reviewer's next run (within 1 hour by day, 2 hours at night).");
        default:
          msg = L('Gönderildi ama reviewer başlatılamadı (HTTP ${at(f, 1)}): sıradaki çalışmada cevaplanır. Token\'ı kontrol et.',
              'Sent, but the reviewer could not be started (HTTP ${at(f, 1)}): it is answered in the next run. Check the token.');
      }
      break;
    }
    await refresh();
    return (added, msg);
  }

  /// "Reviewer'ı başlat" on a reviewer that is silent (3.0.127): `flarmony reviewer fire <project>`, its answer in words.
  Future<void> fireReviewer(String project) async {
    final r = await cli.run(['reviewer', 'fire', project]);
    final (msg, failed) = reviewerFireText(project, r.out);
    notify(msg, error: failed);
    await refresh();
  }

  Future<void> removeFire(String project) =>
      act(['reviewer', 'fire-setup', project, '--remove'], success: L('Anında başlatma kaldırıldı.', 'Instant start removed.'));

  ProjectItem? project(String name) {
    for (final p in projects) {
      if (p.name == name) return p;
    }
    return null;
  }

  void openGateReport(String project) {
    final p = this.project(project);
    if (p != null) reveal('${p.path}/${p.reports}/GATE_FAILED.md');
  }

  Future<String> loadGate(String name) async => (await cli.run(['project', 'gate', name])).out.trim();

  /// The owner's answer, sent only by Send: `flarmony asks answer <project> <Qn> <text>`, on one line. `was`: the
  /// question's state on the card; answered elsewhere meanwhile, it is not written over (a Flarmony before 3.0.143 does
  /// not know the word). `over`: the answer the card shows, when one is changed (3.0.146): another one that came
  /// meanwhile, from a chat, stays.
  Future<bool> answer(String project, String qid, String text, {String was = '', String over = ''}) async {
    final oneLine = text.replaceAll('\n', ' ').trim();
    final told = was.isNotEmpty && version.isNotEmpty && !versionOlder(version, '3.0.143');
    final based = told && over.isNotEmpty && !versionOlder(version, '3.0.146');
    final r = await act(['asks', 'answer', if (told) ...['--was', was], if (based) ...['--over', over], project, qid, oneLine],
        success: L('$qid cevaplandı; reviewer bir sonraki turunda işler.', "$qid answered; the reviewer handles it in its next run."));
    return r.code == 0;
  }

  /// "Who decided?" on an answer that did not come through Flarmony (3.0.131): the owner did.
  Future<void> confirmAnswer(String project, String qid) => act(['asks', 'confirm', project, qid],
      success: L('$qid: karar senin olarak kaydedildi.', '$qid: recorded as your decision.'));

  /// … or the tool did: the question is open again, on the questions page.
  Future<void> reopenAsk(String project, String qid) => act(['asks', 'reopen', project, qid],
      success: L('$qid yeniden açıldı: Sorular sayfasında cevabını bekliyor.', '$qid is open again: it waits for your answer on the questions page.'));

  /// A project's priority (3.0.131, the owner: set on the settings page): 1 first, 2 normal, 3 last.
  Future<void> setPrio(String project, String prio) => act(['project', 'set', project, 'prio', prio],
      success: switch (prio) {
        '1' => L('${shownName(project)} artık öncelikli.', '${shownName(project)} now has priority.'),
        '3' => L('${shownName(project)} artık düşük öncelikli.', '${shownName(project)} is now low priority.'),
        _ => L('${shownName(project)} artık normal öncelikte.', '${shownName(project)} is now normal priority.'),
      });

  void openReport(String project) {
    final p = this.project(project);
    final file = progress[project]?.file ?? '';
    if (p == null || file.isEmpty || file == '-') return;
    reveal('${p.path}/${p.reports}/$file');
  }

  Future<void> stopRun(String name) => act(['stop', name], success: L('${shownName(name)}: çalışma durduruluyor; birazdan biter.', '${shownName(name)}: the run is being stopped; it ends in a moment.')); // told, not ended yet (3.0.146)

  /// The dispatch job: launchd on macOS, the Windows task or a systemd timer elsewhere (`scheduler install`).
  Future<void> installDispatcher() => act(['scheduler', 'install'], success: L('Mac kontrolü kuruldu.', 'The Mac check is installed.'));

  Future<void> saveArgs(String name, String flags) =>
      act(['project', 'args', name, '--set', flags], success: L('${shownName(name)}: Claude komut seçenekleri kaydedildi.', '${shownName(name)}: Claude command options saved.'));

  Future<String> loadArgs(String name) async => (await cli.run(['project', 'args', name])).out.trim();

  /// A run's log, followed in a terminal window (`flarmony term log`).
  Future<void> openLog(String path) async {
    final r = await cli.run(['term', 'log', path]);
    if (r.code != 0) _terminalFailed(r.out);
  }

  /// The questions file of a project, opened as the system opens it.
  Future<void> openAskFile(String project) async {
    final p = this.project(project);
    if (p == null) return;
    final f = '${p.path}/${p.reports}/${snap.askFile}';
    if (!await host.open(f)) notify(L('Açılamadı: $f', 'Could not be opened: $f'), error: true);
  }

  /// The alert of an answer that did not come through Flarmony, while nobody has said whose it is (3.0.131); null: it
  /// is the owner's.
  AttentionItem? unsaid(AskItem a) {
    for (final i in snap.attention) {
      if (i.code == 'untracked' && i.project == a.project && i.a == a.qid) return i;
    }
    return null;
  }

  /// Claude Code in a terminal window, in the loop Flarmony can restart with an empty context (`session <p> open`).
  Future<void> startExecutor(String name) async {
    final r = await cli.run(['session', name, 'open']);
    if (r.code == 0) {
      notify(L("${shownName(name)}: Claude Code Terminal'de açıldı.", '${shownName(name)}: Claude Code opened in Terminal.'));
    } else {
      notify(L('Başlatılamadı: ', 'Could not start: ') + r.out.trim().replaceAll('flarmony: ', ''), error: true);
    }
    await refresh();
  }

  void _terminalFailed(String out) {
    final e = out.trim().replaceAll('flarmony: ', '');
    notify(L('Terminal açılamadı: $e', 'Could not open Terminal: $e'), error: true);
  }

  Future<void> openLiveStatus() async {
    final r = await cli.run(['term', 'status']);
    if (r.code != 0) _terminalFailed(r.out);
  }

  Future<void> openLiveEvents() async {
    final r = await cli.run(['term', 'events']);
    if (r.code != 0) _terminalFailed(r.out);
  }

  /// rollout/<project>/ of the core.
  String filesDir(String name) => '${host.conf.isEmpty ? host.root : host.conf}/rollout/$name';

  /// Copies rollout/<project>/<file> after making sure the generated files exist.
  Future<void> copyProjectFile(String project, String file) async {
    await cli.run(['project', 'files', project]);
    await copyFile('${filesDir(project)}/$file');
  }

  Future<void> copyFile(String path) async {
    final text = await host.read(path);
    final name = path.split('/').last;
    if (text != null) {
      await host.copy(text);
      notify(L('Panoya kopyalandı: $name', 'Copied to the clipboard: $name'));
    } else {
      notify(L('Okunamadı: $path', 'Could not read: $path'), error: true);
    }
  }

  /// The scheduled task's API trigger (url and token): a message starts the reviewer at once. The token goes on
  /// stdin, never on the command line.
  Future<(bool, String)> setupFire(String project, String url, String token) async {
    final r = await cli.run(['reviewer', 'fire-setup', project, url.trim()], input: '${token.trim()}\n');
    final ok = r.code == 0;
    await refresh();
    return (ok, ok ? L('Kaydedildi: mesaj gönderince reviewer hemen başlar.', 'Saved: the reviewer starts at once when you send a message.') : r.out.trim());
  }

  void reveal(String path) => host.open(path);

  // ---- ModelActions.swift

  /// The questions page on one project's tab (3.0.41, the owner: "Cevapla" on a project's card opened "Hepsi"); with
  /// no project, the one project that has open questions if there is only one, else all.
  void openAsks([String? project, String focus = '']) {
    var p = project ?? '';
    if (p.isEmpty) {
      final waiting = asks.where((a) => a.state == 'open').map((a) => a.project).toSet();
      p = waiting.length == 1 ? waiting.first : '*';
    }
    prefs.asksFilter = p;
    prefs.asksFocus = focus;
    tab = 2;
  }

  Future<void> setBudget(String mode) => act(['budget', mode], success: L('Yeni görevler: ${budgetName(mode)}', 'New tasks: ${budgetName(mode)}'));

  Future<void> halt({required bool stopRunning}) => act(['halt', if (!stopRunning) '--keep-running'],
      success: stopRunning
          ? L('Hepsi durdu: yeni görev başlamıyor, çalışanlar durduruldu.', 'All stopped: no new task starts, the running ones were stopped.')
          : L('Yeni görev başlamıyor; çalışanlar bitince durur.', 'No new task starts; it stops when the running ones end.'),
      then: (ok, out) {
        final left = haltLeft(out);
        if (ok && left.isNotEmpty) {
          notify(
              L('Yeni görev başlamıyor. Şu an durdurulamayan: $left; en geç 2 dakikada durdurulur.',
                  'No new task starts. Not stopped yet: $left; stopped within 2 minutes.'),
              error: true);
        }
      });

  Future<void> resume() => act(['resume'], success: L('Devam: görevler yeniden başlayabilir.', 'Resumed: tasks can start again.'));

  Future<void> rate(String project, String task, String r) =>
      act(['rate', project, task, r], success: L('$task: teşekkürler, puan kaydedildi.', '$task: thanks, the rating is saved.'));

  /// The name the app shows for the project (3.0.145); empty: its id again.
  Future<void> setTitle(String project, String title) => act(['project', 'set', project, 'title', title.isEmpty ? '-' : title],
      success: L('Artık "${title.isEmpty ? project : title}" diye görünüyor.', 'It is now shown as "${title.isEmpty ? project : title}".'));

  Future<void> setCap(String project, int? n) => act(['project', 'set', project, 'cap', n == null ? 'off' : '$n'],
      success: n == null ? L('${shownName(project)}: günlük sınır yok.', '${shownName(project)}: no daily limit.') : L('${shownName(project)}: günde en çok $n görev.', '${shownName(project)}: at most $n tasks a day.'));

  Future<void> setHours(String project, int? from, int? to) {
    if (from != null && to != null) {
      return act(['project', 'set', project, 'hours', '$from-$to'],
          success: L('${shownName(project)}: görevler yalnız $from:00–$to:00 arası başlar.', '${shownName(project)}: tasks start only between $from:00 and $to:00.'));
    }
    return act(['project', 'set', project, 'hours', 'off'], success: L('${shownName(project)}: saat sınırı yok.', '${shownName(project)}: no hour limit.'));
  }

  Future<void> setDryRun(String project, bool on) => act(['project', 'set', project, 'dryrun', on ? 'on' : 'off'],
      success: on
          ? L('${shownName(project)}: deneme modu: görevler başlamaz, yalnız kaydedilir.', '${shownName(project)}: trial mode: tasks do not start, they are only recorded.')
          : L('${shownName(project)}: deneme modu kapalı.', '${shownName(project)}: trial mode off.'));

  /// flarmony project set <p> executor claude|codex|agy: who does its tasks (3.0.99: any tool found here).
  Future<void> setAgent(String project, String agent) => act(['project', 'set', project, 'executor', agent],
      success: L('${shownName(project)}: görevleri ${motorLabel(agent)} yapar.', '${shownName(project)}: ${motorLabel(agent)} does the tasks.'));

  /// flarmony project set <p> model <model>|default (3.0.133): the model all its tasks run on.
  Future<void> setAgentModel(String project, String m) => act(['project', 'set', project, 'model', m.isEmpty ? 'default' : m],
      success: m.isEmpty
          ? L('${shownName(project)}: görevlerin modeli yine varsayılan.', "${shownName(project)}: the tasks' model is the default again.")
          : L('${shownName(project)}: bundan sonraki görevler $m ile çalışır.', '${shownName(project)}: its tasks run on $m from now on.'));

  /// flarmony project set <p> reviewer claude|codex (M5): which tool reviews it (on this machine).
  Future<void> setReviewerMotor(String project, String motor) => act(['project', 'set', project, 'reviewer', motor],
      success: L("${shownName(project)}: reviewer'ı ${motorLabel(motor)} yapar.", '${shownName(project)}: ${motorLabel(motor)} reviews it.'));

  /// flarmony project set <p> second off|claude|codex|agy (3.0.99): who gives a second opinion on its risky tasks.
  Future<void> setSecond(String project, String motor) => act(['project', 'set', project, 'second', motor],
      success: motor == 'off'
          ? L('${shownName(project)}: ikinci görüş kapalı.', '${shownName(project)}: second opinion off.')
          : L('${shownName(project)}: riskli görevlere ${motorLabel(motor)} ikinci görüş verir.', '${shownName(project)}: ${motorLabel(motor)} gives a second opinion on risky tasks.'));

  Future<void> setRunner(String project, String runner) => act(['reviewer', 'runner', project, runner],
      success: runner == 'local'
          ? L("${shownName(project)}: reviewer bu Mac'te çalışır.", '${shownName(project)}: the reviewer runs on this Mac.')
          : L("${shownName(project)}: reviewer Claude'un bulutunda çalışır.", "${shownName(project)}: the reviewer runs in Claude's cloud."));

  Future<void> moveTask(String project, String id, int position) {
    final pos = position < 1 ? 1 : position;
    return act(['queue', 'move', project, id, '$pos'],
        success: L('$id sırada $pos. oldu.', '$id is now number $pos in the queue.'), then: (_, __) => loadWork(project));
  }

  Future<String> loadDiff(String project, String task, {bool full = false}) async {
    final r = await cli.run(['diff', project, task, if (full) '--full']);
    // 3.0.64: a failed read says so at the top, not only in its last line under a partial patch
    return r.code == 0 ? r.out : '${Model.diffFailed(r.out)}\n\n${r.out}';
  }

  /// The tasks of a project that ended 30 to 365 days ago (`tasks <p> --older`) and each one's reason.
  Future<(List<TaskCost>, Map<String, String>)> loadOlderTasks(String project) async {
    final out = (await cli.run(['tasks', project, '--older'])).out;
    return (TaskCost.parse(out)[project] ?? <TaskCost>[], olderReasons(out, project));
  }

  /// The whole patch of a task in a file, opened in the default editor.
  Future<void> openFullDiff(String project, String task) async {
    final r = await cli.run(['diff', project, task, '--full']);
    if (r.code != 0) {
      notify(Model.diffFailed(r.out), error: true);
      return;
    }
    final f = File('${host.temp}${Platform.pathSeparator}flarmony-$project-$task.diff');
    try {
      await f.writeAsString(r.out);
      await host.openLocal(f.path);
    } catch (_) {
      notify(L('Okunamadı: ${f.path}', 'Could not read: ${f.path}'), error: true);
    }
  }

  Future<void> setPilot(bool on) => act(['pilot', on ? 'on' : 'off'], success: on ? L('Pilot açık.', 'Pilot on.') : L('Pilot kapalı.', 'Pilot off.'));
  Future<void> setPilotWeek(bool on) =>
      act(['pilot', 'week', on ? 'on' : 'off'], success: on ? L('Haftalık plan açık.', 'Weekly plan on.') : L('Haftalık plan kapalı.', 'Weekly plan off.'));
  Future<void> setReserve(int n) =>
      act(['pilot', 'reserve', '$n'], success: L("Gündüz 5 saatlik limitin son %$n'i senin.", 'By day the last $n% of the 5-hour limit is yours.'));
  Future<void> setShare(String project, int? n) => act(['pilot', 'share', project, n == null ? 'off' : '$n'],
      success: n == null ? L('${shownName(project)}: pay sınırı yok.', '${shownName(project)}: no share limit.') : L('${shownName(project)}: haftalık pay sınırı %$n.', '${shownName(project)}: weekly share limit $n%.'));

  Future<void> setGate(String project, String command) {
    final c = command.trim();
    if (c.isEmpty) {
      return act(['project', 'gate', project, '--clear'], success: L('${shownName(project)}: test komutu kaldırıldı.', '${shownName(project)}: test command removed.'));
    }
    return act(['project', 'gate', project, '--set', c], success: L('${shownName(project)}: her görevden sonra testler çalışacak.', '${shownName(project)}: tests will run after every task.'));
  }

  /// The commits the owner was shown and said yes to (3.0.146: of a task that ended twice, the last ones went).
  Future<void> revert(String project, String task, {String from = '', String to = ''}) => act(['revert', project, task, if (from.isNotEmpty && to.isNotEmpty) '$from..$to'],
      success: L("${shownName(project)}: $task için geri alma isteği reviewer'a gönderildi.", '${shownName(project)}: the revert request for $task was sent to the reviewer.'));

  /// True when it is saved: only then does its box empty (3.0.146).
  Future<bool> addLesson(String project, String text) async {
    final r = await act(['lessons', 'add', project, text], success: L("Ders kaydedildi; reviewer'lar bir sonraki turda görür.", 'Lesson saved; the reviewers see it in their next run.'));
    return r.code == 0;
  }

  /// parent null: an existing project at path (project add); else a new one made in parent, "" the home folder
  /// (project new, 3.0.42).
  Future<(bool, String)> addProject(
      {required String name,
      String path = '',
      String? parent,
      int prio = 2,
      String reports = '.flarmony-reports',
      String emulator = '',
      String simulator = '',
      String ports = '',
      String note = '',
      String title = ''}) async {
    final List<String> args;
    if (parent != null) {
      args = ['project', 'new', name];
      if (parent.isNotEmpty) args.addAll(['--in', parent]);
    } else {
      args = ['project', 'add', name, '--path', path];
    }
    args.addAll(['--prio', '$prio', '--reports', reports.isEmpty ? '.flarmony-reports' : reports]);
    if (emulator.isNotEmpty) args.addAll(['--emulator', emulator]);
    if (simulator.isNotEmpty) args.addAll(['--simulator', simulator]);
    if (ports.isNotEmpty) args.addAll(['--ports', ports]);
    if (note.isNotEmpty) args.addAll(['--note', note]);
    if (title.isNotEmpty) args.addAll(['--title', title]); // its name as it was written; the id is lower case (3.0.145)
    final shown = title.isEmpty ? name : title;
    var ok = false, out = '';
    await act(args,
        success: L('$shown eklendi. Reviewer projeyi kuruyor; birkaç dakika içinde sorularını Sorular\'a koyar.',
            '$shown added. The reviewer is setting it up; within minutes it puts its questions in Questions.'),
        quietError: true,
        then: (o, s) {
      ok = o;
      out = s;
    });
    // its reviewer at once, by the app (3.0.144): the background job comes within two minutes, or never where macOS keeps
    // the project's folder from it
    if (ok) {
      await cli.run(['reviewer', 'fire', name]);
      await refresh();
    }
    return (ok, out);
  }

  /// A project added by hand before 3.0.42 and never set up: the same as adding it now (flarmony project setup).
  Future<void> setupProject(String name) => act(['project', 'setup', name],
      success: L('${shownName(name)} kuruluyor: reviewer birkaç dakika içinde sorularını sorar.', '${shownName(name)} is being set up: the reviewer asks its questions within minutes.'));

  Future<void> setMode(String name, String mode) =>
      act(['mode', name, mode], success: L('${shownName(name)}: ${modeName(mode).toLowerCase()} çalışacak.', '${shownName(name)}: it will run ${modeName(mode).toLowerCase()}.'));

  Future<void> restartSession(String name) => act(['session', name, 'restart'],
      success: L('${shownName(name)}: oturum ilk boş anında boş bağlamla yenilenecek.', '${shownName(name)}: the session will restart with an empty context at its first idle moment.'));

  /// "Claude'u aç" (a reviewer that is off or silent): the Claude app on the Mac; elsewhere claude.ai, where the
  /// scheduled tasks are.
  void openClaude() => host.open(host.isMac ? '/Applications/Claude.app' : 'https://claude.ai');

  Future<void> clearLimit() => act(['limit', 'clear'],
      success: L('Limit beklemesi kaldırıldı; limit hâlâ doluysa bir sonraki çalışma yeniden kaydeder.',
          'The limit wait is cleared; if the limit is still used up, the next run records it again.'));

  void openProject(String name) {
    selectedProject = name;
    tab = 1;
    loadWork(name);
  }

  void openRunLog(String name) {
    final log = snap.runs[name]?.log ?? '';
    if (log.isEmpty) {
      notify(L('${shownName(name)}: henüz çalışma kaydı yok.', '${shownName(name)}: no run log yet.'), error: true);
    } else {
      openLog(log);
    }
  }

  Future<void> regenerateFiles(String name) =>
      act(['project', 'files', name], success: L('${shownName(name)}: kurulum dosyaları yeniden üretildi.', '${shownName(name)}: setup files made again.'));

  // ---- Audit.swift's Model extension

  /// flarmony project set <p> auditor owner|claude|codex|agy|off [--model M] (3.0.73; 3.0.99: no default).
  Future<void> setProjectAuditor(String project, String name, {String model = ''}) {
    final args = ['project', 'set', project, 'auditor', name, if (name == 'codex' || name == 'claude') ...['--model', model.isEmpty ? 'default' : model]];
    final String done;
    switch (name) {
      case 'off':
        done = L('${shownName(project)}: denetim kapalı; bu projeden görev seçilmez.', '${shownName(project)}: audit off; none of its tasks is picked.');
      case 'owner':
        done = L('${shownName(project)}: seçilen görevleri sen puanlarsın.', '${shownName(project)}: you rate its picked tasks.');
      default:
        done = L('${shownName(project)}: denetçi ${motorLabel(name)}', '${shownName(project)}: auditor ${motorLabel(name)}') + (model.isEmpty ? '.' : ' ($model).');
    }
    return act(args, success: done);
  }

  /// flarmony project set <p> audit N (3.0.99): the share of its accepted tasks picked, percent.
  Future<void> setProjectAuditPct(String project, int pct) => act(['project', 'set', project, 'audit', '$pct'],
      success: L('${shownName(project)}: kabul edilen görevlerin yüzde $pct kadarı denetlenecek (bundan sonra kabul edilenler).',
          '${shownName(project)}: $pct% of its accepted tasks will be audited (those accepted from now on).'));

  /// flarmony project set <p> appraise off|N (3.0.74): Codex scores the project every N days, at night.
  Future<void> setProjectAppraise(String project, int? days) => act(['project', 'set', project, 'appraise', days == null ? 'off' : '$days'],
      success: days == null
          ? L('${shownName(project)}: otomatik puanlama kapalı; yalnız Puanlat ile.', '${shownName(project)}: no scheduled appraisal; only with Appraise.')
          : L('${shownName(project)}: Codex $days günde bir, gece puanlayacak.', '${shownName(project)}: Codex scores it every $days days, at night.'));

  /// flarmony appraise request --project <p> (3.0.74): one appraisal, when no other runs.
  /// The models Codex offers here (`flarmony auditor models`, M|name records): the auditor's "Seç" menu.
  /// The models a tool can be given on this machine (3.0.136): `flarmony models claude|codex`.
  Future<ModelMenu> modelMenu(String tool) async => ModelMenu.parse((await cli.run(['models', tool])).out);

  Future<void> requestProjectAppraisal(String project) => act(['appraise', 'request', '--project', project],
      success: L('${shownName(project)}: Codex puanlaması istendi; başka puanlama yoksa sıradaki kontrolde başlar.',
          '${shownName(project)}: Codex appraisal requested; it starts at the next check when no other appraisal runs.'));

  /// The picks whose AI "bad" waits for the owner's rating (the sidebar badge of the audit page).
  int get auditWaitingCount => snap.ratePicks.where((p) => p.state == 'wait').length;

  Future<void> runNow(String name) async {
    final out = (await cli.run(['dispatch', '--now', name])).out.trim();
    final (msg, failed) = Model.runNowText(name, out);
    notify(msg, error: failed);
    await refresh();
  }
}
