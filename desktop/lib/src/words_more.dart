// The app's words, continued (macapp/Sources/Data.swift, Roles.swift, Audit.swift, OverviewProjects.swift): the
// window's own records, the AI tools and their roles, the audit, the project cards; split from words.dart (no source
// file over 700 lines), which exports them.
import 'clock.dart';
import 'data.dart';
import 'records.dart';
import 'words.dart';

// ---- Data.swift's words

extension PilotWords on PilotInfo {
  String get line {
    if (!on) return L('Pilot kapalı: limite yaklaşınca yeni işler kendiliğinden yavaşlamaz.', 'Pilot off: new work does not slow down by itself near the limit.');
    switch (why) {
      case 'reserve':
        return L("Pilot yeni görevleri durdurdu: 5 saatlik limitin son %$reserve'i senin için ayrılmış. Pencere sıfırlanınca kendiliğinden devam eder.",
            'Pilot stopped new tasks: the last $reserve% of the 5-hour limit is kept for you. It goes on by itself when the window resets.');
      case 'near-reserve':
        return L('Pilot yavaşlattı: 5 saatlik limit senin payına yaklaştı, aynı anda tek görev çalışıyor.', 'Pilot slowed down: the 5-hour limit is near your share, one task runs at a time.');
      case 'week-ahead':
        return mode == 'tight'
            ? L('Pilot yavaşlattı: haftalık limit planın çok önünde; yalnız öncelikli görevler, tek tek.', 'Pilot slowed down: the weekly limit is far ahead of the plan; priority tasks only, one at a time.')
            : L('Pilot yavaşlattı: haftalık limit planın biraz önünde; aynı anda tek görev.', 'Pilot slowed down: the weekly limit is a little ahead of the plan; one task at a time.');
      case 'week-behind':
        return L('Pilot hızlandırdı: haftalık limit planın gerisinde, aynı anda $slots görev çalışabilir.', 'Pilot sped up: the weekly limit is behind the plan, $slots tasks can run at a time.');
      case 'week-full':
        return L('Pilot durdurdu: haftalık limit doldu.', 'Pilot stopped: the weekly limit is used up.');
      case 'no-data':
        return L('Pilot açık; limit okunamadığı için şimdilik karışmıyor.', 'Pilot on; it stays out for now because the limit could not be read.');
      default:
        return L("Pilot açık: limitler rahat, yeni görevler normal başlıyor. Gündüz limitin son %$reserve'i, gece son %$reserveNight'i senin.",
            'Pilot on: the limits are fine, new tasks start as usual. The last $reserve% of the limit is yours by day, the last $reserveNight% at night.');
    }
  }
}

/// "5 geldi · 4 senin cevabın (ortalama bekleme 3 sa 10 dk) · 1 otomatik · 1 açık"
String askFlowText(AskFlow a) {
  final parts = [L('${a.new7} geldi', '${a.new7} came')];
  final mine = a.byOwner + a.byChat;
  if (mine > 0) {
    final w = a.waitMin;
    parts.add(L('$mine senin cevabın', '$mine answered by you') +
        (w == null ? '' : L(' (ortalama bekleme ${fmtDur(w * 60)})', ' (average wait ${fmtDur(w * 60)})')));
  }
  if (a.byDefault > 0) parts.add(L('${a.byDefault} otomatik', '${a.byDefault} automatic'));
  if (a.open > 0) {
    final o = a.oldestMin;
    parts.add(L('${a.open} açık', '${a.open} open') + (o == null ? '' : L(', en eskisi ${fmtDur(o * 60)} önce', ', the oldest ${fmtDur(o * 60)} ago')));
  }
  return parts.join(' · ');
}

extension MessageWords on MessageItem {
  String get stateText => switch (state) {
        'open' => L('gönderildi', 'sent'),
        'read' => L('reviewer okudu, cevap yazıyor', 'the reviewer read it and is writing an answer'),
        // 3.0.66: answered with no reply under it (a field case of 3 Dec 2026): the run ends and sets it back to read
        'answered' => reply.isEmpty
            ? L('cevaplandı denildi ama cevap yok; reviewer yeniden yazacak', 'marked answered but no answer is there; the reviewer writes it again')
            : L('cevaplandı', 'answered'),
        'noreply' => L('reviewer cevap yazamadı (iki kez); yeniden yazabilirsin', 'the reviewer could not write an answer (twice); you can write again'),
        _ => state,
      };
}

String quotaErrorText(String e) => switch (e) {
      'no-login' => L('Claude Code\'un girişi bulunamadı (Anahtar Zinciri: "Claude Code-credentials"). Terminal\'de bir kez claude ile giriş yap.',
          'Claude Code\'s login was not found (Keychain: "Claude Code-credentials"). Log in once with claude in Terminal.'),
      // 3.0.128 (the owner, 28 Dec: "the session is open"): not the login; the token Claude Code renews by itself
      'login-expired' => L('Limiti okuyan kısa süreli anahtar eskimiş. Girişin açık olduğu sürece Claude Code bir sonraki çalışmasında kendisi yeniler.',
          'The short-lived token that reads the limits is old. As long as you are logged in, Claude Code renews it by itself on its next run.'),
      'keychain-denied' => L('Anahtar Zinciri izni reddedildi. Terminal\'de ~/flarmony/bin/flarmony quota --refresh çalıştır, "Her Zaman İzin Ver"i seç.',
          'Keychain access was denied. Run ~/flarmony/bin/flarmony quota --refresh in Terminal and choose "Always Allow".'),
      'keychain-waits' => L("Mac'in Anahtar Zinciri sorusu cevapsız kaldı; bir saat sonra yeniden sorulur. Sorunca “Her Zaman İzin Ver”i seç.",
          "The Mac's Keychain question was not answered; it is asked again in an hour. Choose “Always Allow” when it comes."),
      'keychain-locked' => L('Anahtar Zinciri kilitli (Mac kilitli); 10 dakika sonra yeniden denenir.', 'The Keychain is locked (the Mac is locked); tried again in 10 minutes.'),
      'http-401' || 'http-403' => L('Giriş reddedildi ($e); Claude Code bir sonraki çalışmasında yeniler.', 'The login was refused ($e); Claude Code renews it on its next run.'),
      'http-429' => L('Çok sık okundu (429); 15 dakika sonra yeniden denenir.', 'Read too often (429); tried again in 15 minutes.'),
      'network' => L('api.anthropic.com cevap vermedi.', 'api.anthropic.com did not answer.'),
      'format' => L('Kullanım servisi tanımadığım bir biçimde cevap verdi (Anthropic değiştirmiş olabilir).', 'The usage service answered in a form the app does not know (Anthropic may have changed it).'),
      'never' => L('Henüz okunmadı.', 'Not read yet.'),
      'off' => L('Limitler şu an okunmuyor.', 'The limits are not read now.'),
      _ => e,
    };

// ---- Roles.swift: which AI tool does what

/// The tool's name as the app shows it.
String motorLabel(String m) => switch (m) {
      'claude' => 'Claude Code',
      'codex' => 'Codex',
      'agy' => 'Antigravity CLI',
      'owner' => L('Sen', 'You'),
      'off' || '' => L('Kapalı', 'Off'),
      _ => m,
    };

/// A role in words, for the lists below.
String roleWord(String r) => switch (r) {
      'executor' => L('görevler', 'tasks'),
      'reviewer' => 'reviewer',
      'second-opinion' || 'second' => L('ikinci görüş', 'second opinion'),
      'auditor' => L('denetim', 'audit'),
      'appraisal' => L('puanlama', 'appraisal'),
      _ => r,
    };

extension MotorWords on MotorInfo {
  String get stateText {
    switch (login) {
      case 'in':
        final e = ends;
        if (e != null) return L('giriş yapılmış (${localDay(e)} tarihine kadar)', 'logged in (until ${localDay(e)})');
        return L('giriş yapılmış', 'logged in');
      case 'out':
        return L('giriş yapılmamış', 'not logged in');
      case 'missing':
        return L('kurulu değil', 'not installed');
      default:
        return command.isEmpty ? L('kurulu değil', 'not installed') : L('girişi okunamadı', 'its login could not be read');
    }
  }
}

/// What the tool does on this machine now, from the M| record's uses: "6 projede görevler, 6 projede reviewer".
String motorUseText(MotorInfo m) {
  if (!m.installed) return L("Bu Mac'te kurulu değil.", 'Not installed on this Mac.');
  final parts = [
    for (final r in const ['executor', 'reviewer', 'second', 'auditor', 'appraisal'])
      if ((m.uses[r] ?? 0) > 0) L('${m.uses[r]} projede ${roleWord(r)}', '${roleWord(r)} in ${m.uses[r]} projects'),
  ];
  return parts.isEmpty ? L('Şu an hiçbir işte kullanılmıyor.', 'Not used for anything now.') : L('Şu an: ', 'Now: ') + parts.join(', ') + '.';
}

/// What the tool can do, and whether Flarmony checks its steps before they run.
String motorCanText(MotorInfo m) {
  // one that is not here needs no list of what it could do and is not proven for (3.0.144)
  if (!m.installed) return L('Kurarsan Flarmony onu kendiliğinden bulur.', 'When you install it, Flarmony finds it by itself.');
  final can = [for (final r in const ['executor', 'reviewer', 'second-opinion', 'auditor', 'appraisal']) if (m.can(r)) roleWord(r)];
  var t = L('Yapabildikleri: ', 'Can do: ') + can.join(', ');
  if (!m.can('reviewer')) t += L(' (reviewer olamaz)', ' (cannot review)');
  t += '. ';
  if (m.guarded) {
    t += L('Flarmony her adımını önceden kontrol eder.', 'Flarmony checks each of its steps before it runs.');
  } else if (m.name == 'agy') {
    t += L("Flarmony'nin kontrolü bu sürümde doğrulanmadı: üzerinde iş başlamaz.", "Flarmony's check is not proven on this version: no work starts on it.");
  } else {
    t += L("Flarmony adımlarını önceden kontrol edemez; yalnız kendi sandbox'ı var.", 'Flarmony cannot check its steps before they run; it has only its own sandbox.');
  }
  return t;
}

/// Beside a model in the menu (3.0.136): what an alias is, or what keeps a version from running here.
String modelChoiceNote(ModelChoice c, String here) => c.alias
    ? L("bu Claude Code'un en yenisi", 'the newest this Claude Code has')
    : c.old
        ? L('Claude Code ${c.needs} ister${here.isEmpty ? '' : ', buradaki $here'}', 'needs Claude Code ${c.needs}${here.isEmpty ? '' : ', here $here'}')
        : '';

/// Under the box, for the model written in it: it cannot run here yet, or it may cost money of its own.
String modelTypedNote(String typed, ModelMenu menu) {
  for (final c in menu.models) {
    if (c.name == typed && c.old) {
      return L("$typed için Claude Code ${c.needs} gerekir${menu.version.isEmpty ? '' : '; buradaki ${menu.version}'}. Terminal'de: claude update",
          "$typed needs Claude Code ${c.needs}${menu.version.isEmpty ? '' : '; here it is ${menu.version}'}. In a terminal: claude update");
    }
  }
  if (typed == 'fable' || typed.startsWith('claude-fable')) {
    return L('Fable, planına göre limitinden değil ayrıca ödenen kullanım kredisinden düşebilir.', 'Depending on your plan, Fable may be billed to usage credits instead of your limits.');
  }
  return '';
}

/// Under the model of who does a project's tasks (3.0.133): what an empty or a filled box means.
String agentModelNote(ProjSet ps, {required bool interactive}) {
  final a = ps.agentModel.isNotEmpty
      ? L('Bütün görevler ${ps.agentModel} ile çalışır; reviewer işe göre model seçmez.', 'Every task runs on ${ps.agentModel}; the reviewer does not pick a model by the job.')
      : ps.agent == 'claude'
          // the owner, 30 Dec 2026 02:19: the default stays chosen, and the user is told that the reviewer picks by the job
          ? L("Varsayılan seçili: modeli reviewer işe göre seçer. Basit işlere sonnet ya da haiku, ötekilere Claude Code'un varsayılan modeli.",
              "The default is chosen: the reviewer picks the model by the job. Sonnet or haiku for simple ones, Claude Code's default model for the others.")
          : L('Varsayılan seçili: görevler ${motorLabel(ps.agent)} aracının kendi varsayılan modeliyle çalışır.', "The default is chosen: the tasks run on ${motorLabel(ps.agent)}'s own default model.");
  if (!interactive) return a;
  return '$a ${L("Yalnız arka planda çalışan görevler için: Terminal oturumunun modelini oturumda /model ile seçersin.", "Only for tasks run in the background: a Terminal session's model is chosen in it with /model.")}';
}

String get motorsInfo => L('''
Bu Mac'te bulunan yapay zekâ araçları ve şu an ne yaptıkları. Burada seçim yapılmaz: her projenin hangi işini hangi aracın yapacağı o projenin sayfasında, Ayarlar sekmesinde seçilir.

Görevler: projenin işini yapar (kod yazar, test çalıştırır).
Reviewer: görevleri planlar, raporları inceler, kabul ya da ret eder, sana soru sorar.
İkinci görüş: riskli bir görev bitince değişikliklere salt okunur bakar; görüşünü reviewer okur.
Denetim: kabul edilen görevlerden seçilenlere dışarıdan not verir; "kötü" derse sana sorulur.
Puanlama: projenin bütününe kriterli puan (şimdilik yalnız Codex).

Kontrol: Claude Code'da ve doğrulanmış Antigravity CLI'da Flarmony her adımı (komut, dosya yazma) çalışmadan önce kontrol eder: korunan dosyalar, başka projeler, gizli bilgiler durdurulur. Codex'te bu kontrol yok; yalnız kendi sandbox'ı onu projeye ve Flarmony'nin durum klasörüne sınırlar. İkinci görüş ve denetim hiçbir şey yazamaz: Claude Code ve Antigravity'ye girdi metin olarak verilir, hiçbir araç kullanamazlar; Codex salt okunur çalışır.''', '''
The AI tools found on this Mac and what they do now. Nothing is chosen here: which tool does which part of a project's work is chosen on that project's page, under Settings.

Tasks: does the project's work (writes code, runs tests).
Reviewer: plans the tasks, reviews the reports, accepts or rejects them, asks you questions.
Second opinion: when a risky task ends, looks at the changes read-only; the reviewer reads its opinion.
Audit: rates some of the accepted tasks from outside; if it says "bad", you are asked.
Appraisal: a scored look at the whole project (Codex only for now).

Check: in Claude Code and a proven Antigravity CLI, Flarmony checks each step (a command, a file write) before it runs: protected files, other projects and secrets are stopped. Codex has no such check; only its own sandbox keeps it to the project and Flarmony's state folder. A second opinion and an audit write nothing: Claude Code and Antigravity get their input as text and can use no tool; Codex runs read-only.''').trim();

// ---- Audit.swift's words

String ratingName(String r) => switch (r) { 'good' => 'iyi', 'ok' => L('idare eder', 'okay'), 'bad' => L('kötü', 'bad'), _ => r };

/// The owner rates it: "owner" since 3.0.71, "melih" in the log and settings before, "" in a rating before 3.0.29.
bool isOwner(String by) => by.isEmpty || by == 'owner' || by == 'melih';

String auditorName(String a) => switch (a) {
      'owner' || 'melih' || '' => L('Sen', 'You'),
      'codex' => 'Codex',
      'claude' => 'Claude',
      'agy' => 'Antigravity',
      _ => a,
    };

/// What of Codex's limits is used up, as Codex said it (3.0.142): "-" when it did not.
String codexUsed(String five, String week) => int.tryParse(five) == null && int.tryParse(week) == null
    ? L('ne kaldığını söylemiyor', 'it does not say how much')
    : [
        if (int.tryParse(five) != null) L('5 saatliğin %$five dolu', '$five% of the 5 hours used'),
        if (int.tryParse(week) != null) L('haftalığın %$week dolu', '$week% of the week used'),
      ].join(', ');

String get spotCheckInfo => L(
    'Reviewer\'ın kabul ettiği görevlerin bir kısmı denetime seçilir: her proje kendi oranını seçer (Ayarlar sekmesinde, Denetim). Her kabul edilen görev bu olasılıkla seçilir; seçim sonradan değişmez. Oran değişince yalnız bundan sonra kabul edilenlere uygulanır.\n\nSeçilenleri o projenin denetçisi puanlar: sen, Claude Code, Codex ya da Antigravity CLI. Bir yapay zekâ denetçi yalnız görevin metnini okur (prompt, rapor, reviewer\'ın özeti ve kararı, fark), hiçbir dosyaya yazamaz; notu ve gerekçesi Denetim sayfasında görünür. "Kötü" derse sana soru gelir ve senin cevabın son not olur. Sen istediğin görevi istediğin an puanlayabilirsin: senin notun her zaman denetçininkinin önüne geçer.\n\nGörevleri yapan araçla denetçi aynıysa bu dışarıdan bir bakış olmaz. Oran arttıkça denetçinin harcadığı limit ve sana gelebilecek "kötü" soruları da artar. Kapalı: bu projeden görev seçilmez.',
    'Part of the tasks the reviewer accepted is picked for the audit: each project chooses its own share (its Settings tab, Audit). Each accepted task is picked with that chance; a pick never changes. A new share holds for the tasks accepted from then on.\n\nThe picks are rated by that project\'s auditor: you, Claude Code, Codex or the Antigravity CLI. An AI auditor reads only the task\'s text (prompt, report, the reviewer\'s summary and decision, diff) and cannot write to any file; its rating and reasons show on the Audit page. If it says "bad", you get a question and your answer is the final rating. You can rate any task at any time: your rating always comes before the auditor\'s.\n\nWhen the tool that does the tasks also audits them, this is no outside look. A larger share means more of the auditor\'s limit and more possible "bad" questions for you. Off: none of this project\'s tasks is picked.');

/// Why a project's appraisal did not end with a score, in the owner's words.
String appraiseReason(String r) {
  switch (r) {
    case 'codex-not-found':
      return L('Codex bulunamadı', 'Codex was not found');
    case 'no-git':
      return L("projede git commit'i yok", 'the project has no git commit');
    case 'copy-failed':
      return L('git projeyi kopyalayamadı', 'git could not copy the project');
    case 'no-ruler':
      return L('cetvel dosyası yok (rollout/project_ruler.md)', 'the ruler file is missing (rollout/project_ruler.md)');
    case 'no-temp-folder':
      return L('geçici klasör açılamadı', 'no temporary folder');
    case 'no-score':
      return L("Codex'in cevabında puan yok", "Codex's answer has no score");
    case 'rc-timeout':
      return L('60 dakikayı aştı, durduruldu', 'it ran over 60 minutes and was stopped');
    case 'rc-lost':
      return L('Mac uyurken yarım kaldı', 'it stopped while the Mac slept');
  }
  if (r.startsWith('rc-')) return L('Codex hata verdi (${r.substring(3)})', 'Codex failed (${r.substring(3)})');
  if (r.startsWith('read-scope')) return L("Codex'in okuma sınırı tutmadı (doctor'a bak)", "Codex's read limit did not hold (see doctor)");
  return r;
}

String get projAppraiseInfo => L(
    'Codex projenin bütününü 9 kriterle puanlar: görev başarısı, geri dönen iş, test kapısı, test derinliği, CI, güvenlik, kod sağlığı, belgeler, çıktı kalitesi (cetvel: rollout/project_ruler.md). Her kriter 0–100; puan dokuzunun ortalaması, yanında 85 ve üstü olanların sayısı. Kanıtsız puan yok.\n\nCodex projenin son commit\'inin salt okunur bir kopyasını, son 300 commit\'i ve Flarmony\'nin son 30 günlük kayıtlarını (görevler, test kapısı, CI, güvenlik bulguları, denetim notları, kararlar dosyası) okur; hiçbir dosyaya yazamaz. Gizli bilgi ya da veri taşıyabilecek dosyalar (.env, anahtarlar, dump ve export klasörleri, csv ve db dosyaları), üretilen klasörler ve 1 MB\'tan büyük dosyalar kopyaya girmez. Projenin git filtreleri (git-lfs gibi) çalıştırılmaz.\n\nPuanlat düğmesi bir puanlama ister; otomatik puanlama seçilen aralıkla gece başlar, sırayı en uzun süredir puanlanmamış proje alır. Aynı anda tek Codex puanlaması yapılır; biri 10–60 dakika sürer. Model: denetçisi Codex olan projede o modeli, değilse Flarmony\'nin puanlama modelini (eski genel denetçinin Codex modeli), o da yoksa Codex\'in varsayılanını kullanır.',
    'Codex scores the whole project with 9 criteria: task success, work that came back, test gate, test depth, CI, security, code health, documents, output quality (the ruler: rollout/project_ruler.md). Each criterion 0–100; the score is the mean of the nine, with how many are at 85 or more. No score without evidence.\n\nCodex reads a read-only copy of the project\'s last commit, its last 300 commits and Flarmony\'s records of the last 30 days (tasks, test gate, CI, security findings, audit ratings, the decisions file); it cannot write to any file. Files that may hold secrets or data (.env, keys, dump and export folders, csv and db files), generated folders and files over 1 MB are left out of the copy. The project\'s git filters (git-lfs and the like) are not run.\n\nAppraise asks for one appraisal; a scheduled one starts at night at the chosen interval, the project appraised longest ago first. One Codex appraisal runs at a time; one takes 10–60 minutes. Model: in a project whose auditor is Codex, its model; otherwise Flarmony\'s appraisal model (the former weekly auditor\'s Codex model), else Codex\'s default.');

// ---- OverviewProjects.swift's words

/// "Limit: 5 sa ≈%12 · hafta ≈%4"; before calibration the API value: "Limit: 5 sa $1,20 API karşılığı · …"
String? quotaCardText(QuotaInfo q, String project) {
  final parts = <String>[];
  for (final (title, key) in [(L('5 sa', '5 h'), 'five_hour'), (L('hafta', 'week'), 'seven_day')]) {
    final w = q.windows[key];
    final sh = q.share(project, key);
    if (w == null || !w.isOpen || sh == null) continue;
    final p = sh.pct;
    parts.add(p != null ? L('$title ≈%${pctText(p)}', '$title ≈${pctText(p)}%') : '$title ${apiText(sh.usd)}');
  }
  return parts.isEmpty ? null : 'Limit: ${parts.join(' · ')}';
}

String get apiValueInfo => L('''
Claude'u planının limitleriyle kullanıyorsun: görevler için ayrıca para ödemiyorsun, kullandıkları 5 saatlik ve haftalık limitinden düşüyor.

"API karşılığı", aynı iş Claude API'siyle (kullandıkça öde) yapılsaydı tutacak paradır. Faturana yansımaz. Flarmony bunu yalnız ölçü olarak kullanır: görevleri birbiriyle kıyaslamak ve kullanımı limit yüzdesine çevirmek için.

Limit yüzdesi tahmindir: kapanan 5 saatlik pencerelerden "API karşılığı \$1, limitin yüzde kaçı" oranı çıkarılır. Aynı 10 dakikada iki görev çalıştıysa ikisinin kullanımı birlikte sayılabilir.''', '''
You use Claude with your plan's limits: you pay nothing extra for the tasks; what they use comes out of your 5-hour and weekly limits.

"API equivalent" is what the same work would cost with the Claude API (pay as you go). It is not on your bill. Flarmony uses it only as a measure: to compare tasks with each other and to turn use into a share of the limit.

The share of the limit is an estimate: from the closed 5-hour windows it works out what share of the limit \$1 of API equivalent is. If two tasks ran in the same 10 minutes, their use may be counted together.''').trim();

/// "30.12.2026": a day in Flarmony's zone.
String dayText(int epoch) {
  final d = zoned(epoch);
  return '${two(d.day)}.${two(d.month)}.${d.year}';
}

/// What a project's totals count (3.0.135).
String totalsInfo(int since) => L("""
Flarmony'nin bu projede gerçekten çalıştığı süre: görevler, reviewer turları ve görev sonrası testler. Bilgisayarın uyuduğu süre sayılmaz. Görev ve reviewer aynı anda çalıştıysa ikisi de sayılır.

Token: aynı görevlerin ve reviewer turlarının harcadığı. Büyük kısmı önbellekten okunandır; o, yeni girdiden çok daha ucuzdur.

Süren iş, bitince eklenir. Denetçinin kısa bakışları sayılmaz. Sayım ${dayText(since)} tarihinde başladı; öncesi yok.""", """
The time Flarmony really worked on this project: tasks, reviewer runs and the tests after a task. The time the computer slept is not counted. When a task and the reviewer ran at the same time, both count.

Tokens: what the same tasks and reviewer runs spent. Most of them are read from the cache, which costs far less than new input.

Work in progress is added when it ends. The auditor's short looks are not counted. The count began on ${dayText(since)}; nothing from before is in it.""").trim();

extension LockWords on Snapshot {
  String get lockSummary {
    if (!lock.held) return L('Ağır kilit boş', 'Heavy lock free');
    var t = L('Ağır kilit: ${shownName(lock.project)} ${lock.task} · ${lock.step} · ${fmtDur(lock.age)}',
        'Heavy lock: ${shownName(lock.project)} ${lock.task} · ${lock.step} · ${fmtDur(lock.age)}');
    if (lock.flags.isNotEmpty) t += ' · ${lock.flags.join(', ')}';
    return t;
  }
}

/// The menu's limit line.
String quotaMenuText(QuotaInfo of) {
  final q = of.main;
  return L('${toolName(of.tool)} limiti: 5 saat %${pctText(q.openUsed('five_hour'))} · hafta %${pctText(q.openUsed('seven_day'))}',
      '${toolName(of.tool)} limit: 5 hours ${pctText(q.openUsed('five_hour'))}% · week ${pctText(q.openUsed('seven_day'))}%');
}
