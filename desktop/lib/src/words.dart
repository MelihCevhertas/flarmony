// The app's words (macapp/Sources/Words.swift, Settings.swift `Lang`, Roles.swift, Audit.swift, Data.swift and
// OverviewProjects.swift's texts): one vocabulary for every screen, Turkish and English side by side, copied as the Mac
// app says them. Off macOS "Mac" becomes "bilgisayar" / "computer" (the owner, 17 Dec 2026, PLAN-FLUTTER karar 4).
import 'clock.dart';
import 'data.dart';
import 'records.dart';
import 'words_more.dart';

export 'words_limits.dart';
export 'words_more.dart';

/// The app's language: the one picked on the settings page ("tr" or "en"), else the owner's (ASK_LANG from the brief,
/// kept for the next start's first frame), else English.
class Lang {
  static String? pick;
  static String owner = '';

  /// The app runs on macOS: its words say "Mac" (set by main.dart from the platform; true in the tests).
  static bool mac = true;

  static bool get english => (pick ?? (owner.isEmpty ? 'en' : owner)) == 'en';

  /// ASK_LANG as the app's code: Turkish in any of the spellings flarmony takes (lib/10-core.sh ask_tr), else English.
  static String code(String askLang) =>
      const ['turkish', 'türkçe', 'turkce', 'tr'].contains(askLang.toLowerCase()) ? 'tr' : 'en';
}

// ignore: non_constant_identifier_names
String L(String tr, String en) => machineWords(Lang.english ? en : tr, Lang.english);

final _macWord = RegExp(r"\bMac(?! mini)('(?:teki|te|in|i|e|s))?");
final _sentenceStart = RegExp(r'(^|[.!?]\s+|\n\s*)$');

/// "Mac" off macOS: "bilgisayar" with its Turkish case, "computer" in English; at a sentence's start in capitals. The
/// Option key's ⌥ is Alt there (3.0.118: the timeline legend's ⌥-click).
String machineWords(String text, bool english) {
  if (Lang.mac) return text;
  final s = text.replaceAll('⌥', 'Alt');
  if (!s.contains('Mac')) return s;
  return s.replaceAllMapped(_macWord, (m) {
    final suffix = m.group(1) ?? '';
    final w = english
        ? 'computer${suffix == "'s" ? "'s" : ''}'
        : 'bilgisayar${switch (suffix) { "'teki" => 'daki', "'te" => 'da', "'in" => 'ın', "'i" => 'ı', "'e" => 'a', _ => '' }}';
    final start = _sentenceStart.hasMatch(s.substring(0, m.start));
    return start ? '${w[0].toUpperCase()}${w.substring(1)}' : w;
  });
}

// ---- numbers and times

String fmtDur(int? seconds) {
  final s = seconds;
  if (s == null || s < 0) return '–';
  if (s < 60) return L('$s sn', '$s s');
  if (s < 3600) return L('${s ~/ 60} dk', '${s ~/ 60} min');
  return L('${s ~/ 3600} sa ${s % 3600 ~/ 60} dk', '${s ~/ 3600} h ${s % 3600 ~/ 60} min');
}

/// Time left: "2 sa 10 dk", over two days "3 gün 4 sa".
String fmtLeft(int seconds) {
  if (seconds >= 2 * 86400) {
    return L('${seconds ~/ 86400} gün ${seconds % 86400 ~/ 3600} sa', '${seconds ~/ 86400} d ${seconds % 86400 ~/ 3600} h');
  }
  return fmtDur(seconds);
}

/// 1.2 mlr (1.2B), 1.2M, 21k, 9.5k, 812
String fmtTok(int n) {
  if (n >= 999500000) {
    final b = (n / 1000000000).toStringAsFixed(1);
    return L('$b mlr', '${b}B');
  }
  if (n >= 999500) return '${(n / 1000000).toStringAsFixed(1)}M';
  if (n >= 9950) return '${(n / 1000).toStringAsFixed(0)}k';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
  return '$n';
}

/// 37 → "37", 58.5 → "58,5"
String pctText(double v) {
  final r = (v * 10).roundToDouble() / 10;
  if (r == r.roundToDouble()) return '${r.round()}';
  final t = r.toStringAsFixed(1);
  return Lang.english ? t : t.replaceAll('.', ',');
}

/// 12.4 → "$12,40"
String usdText(double v) => '\$${v.toStringAsFixed(2).replaceAll('.', ',')}';

/// What the work would have cost through the paid Claude API (the owner pays nothing per task).
String apiText(double v) => usdText(v) + L(' API karşılığı', ' API equivalent');

/// The same use as a part of the weekly limit, once a closed 5-hour window has calibrated it.
String? weekShareText(double usd, QuotaInfo q) {
  final k = q.weekUSD;
  if (k == null || k <= 0) return null;
  final p = usd / k * 100;
  return p < 0.1
      ? L("haftalık limitten %0,1'den az", 'less than 0.1% of the weekly limit')
      : L('haftalık limitten ≈%${pctText(p)}', '≈${pctText(p)}% of the weekly limit');
}

const _trDays = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
const _enDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "13:40" today, "Per 04:00" within a week, else "03.12 04:00" (in Flarmony's zone).
String clockText(int epoch) {
  final d = zoned(epoch);
  final hm = '${two(d.hour)}:${two(d.minute)}';
  if (localDay(epoch) == localDay()) return hm;
  // within six days, before or after (3.0.121: a past day was always within, and a task of 10 days ago read "Pzt")
  if ((epoch - nowEpoch()).abs() < 6 * 86400) return '${(Lang.english ? _enDays : _trDays)[d.weekday - 1]} $hm';
  return '${two(d.day)}.${two(d.month)} $hm';
}

/// "17.12 22:40" (in Flarmony's zone); "–" for none.
String localTime(int? epoch) {
  if (epoch == null) return '–';
  final d = zoned(epoch);
  return '${two(d.day)}.${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
}

// ---- Words.swift

String modeName(String m) => switch (m) {
      'headless' => L('Arka planda', 'In the background'),
      'off' => L('Kapalı', 'Off'),
      _ => L("Terminal'de", 'In Terminal'),
    };

String modeIcon(String m) => switch (m) { 'headless' => 'gearshape.2', 'off' => 'power', _ => 'terminal' };

String modeExplanation(String m, {String agent = 'claude'}) {
  switch (m) {
    case 'headless':
      final a = agent == 'codex' ? 'Codex' : 'Claude Code';
      return L(
          '$a görünmeden çalışır. Reviewer bir görev hazırlayınca Flarmony en geç 2 dakika içinde başlatır, görev bitince kapatır. Terminal penceresi açılmaz, boşta token harcanmaz.',
          '$a runs out of sight. When the reviewer readies a task, Flarmony starts it within 2 minutes and closes it when the task ends. No Terminal window opens, no tokens are spent while idle.');
    case 'off':
      return L('Bu projeye yeni görev başlatılmaz. Süren bir görev varsa bitirilir.', 'No new task starts in this project. A running task is finished.');
    default:
      return L(
          'Claude Code bir Terminal penceresinde sürekli açık durur ve görevleri kendisi alır. Ne yaptığını canlı izleyebilirsin, ama boştayken de düzenli kontrol yaptığı için token harcar. Pencereyi kapatırsan iş durur.',
          'Claude Code stays open in a Terminal window and takes the tasks itself. You can watch it live, but it spends tokens while idle too because it checks regularly. Closing the window stops the work.');
  }
}

String get modeInfo => L('''
Arka planda (önerilen): Claude Code görünmeden çalışır. Reviewer bir görev hazırlayınca Flarmony en geç 2 dakika içinde başlatır, görev bitince kapatır. Terminal penceresi açılmaz, boşta token harcanmaz.

Terminal'de: Claude Code bir Terminal penceresinde sürekli açık durur ve görevleri kendisi alır. Ne yaptığını canlı izleyebilirsin; ama boştayken de düzenli kontrol yaptığı için token harcar. Flarmony oturumu birkaç saatte bir, boş bir anında temiz bağlamla yeniler. Pencereyi kapatırsan iş durur.

Kapalı: Bu projeye yeni görev başlatılmaz. Süren bir görev varsa bitirilir. Projeyi bir süre dinlendirmek için.''', '''
In the background (recommended): Claude Code runs out of sight. When the reviewer readies a task, Flarmony starts it within 2 minutes and closes it when the task ends. No Terminal window opens, no tokens are spent while idle.

In Terminal: Claude Code stays open in a Terminal window and takes the tasks itself. You can watch it live, but it spends tokens while idle too because it checks regularly. Flarmony restarts the session with a clean context every few hours, at an idle moment. Closing the window stops the work.

Off: no new task starts in this project. A running task is finished. To let a project rest for a while.''').trim();

String get newTasksInfo => L('''
Reviewer'ların hazırladığı görevlerin başlayıp başlamayacağını belirler. Bütün projeler için geçerlidir.

Başlasın: hazır olan her görev sırası gelince başlar.

Yalnız öncelikli: yalnız reviewer'ın acil diye işaretlediği (P1) görevler başlar, diğerleri bekler. Claude limiti dolmak üzereyken işe yarar.

Beklesin: hiçbir yeni görev başlamaz. Süren görevler yarıda kesilmez, bitirilir.

Tek bir projeyi durdurmak için o projenin çalışma biçimini Kapalı yap.''', '''
Decides whether the tasks the reviewers ready may start. It holds for all projects.

Start: every ready task starts when its turn comes.

Priority only: only the tasks the reviewer marked urgent (P1) start; the others wait. Useful when the Claude limit is about to run out.

Hold: no new task starts. Running tasks are not cut off; they finish.

To stop a single project, set its way of running to Off.''').trim();

String get heavyInfo => L('''
Emülatör açmak, uygulama derlemek, uçtan uca test çalıştırmak gibi Mac'i zorlayan adımlar.

Flarmony bunları aynı anda yalnız bir projeye verir; diğerleri sırada bekler ve her bekleme kayda geçer. Uzun bekleyen öne alınır. Bir adım kendini yenilemezse (çökme, takılma) 20 dakika sonra sıradaki devralır.

Senden bir şey gerekmez; bu kutu yalnız kimin beklediğini gösterir.''', '''
Steps that load the Mac: starting an emulator, building the app, running end-to-end tests.

Flarmony gives these to one project at a time; the others wait in line and every wait is recorded. One that has waited long is moved ahead. If a step stops renewing itself (a crash, a hang), the next in line takes over after 20 minutes.

Nothing is needed from you; this box only shows who is waiting.''').trim();

String get attentionInfo => L('''
Flarmony'nin senin bir şey yapmanı beklediği durumlar: cevap bekleyen sorular, sürekli düşen çalışmalar, kapanmış Terminal oturumları, kurulum eksikleri, dolmak üzere olan Claude limitleri.

Her satırdaki düğme o işi yapar. Liste boşsa senden bir şey gerekmiyor; projeler kendi başına ilerliyor.''', '''
What Flarmony waits for you to do: questions waiting for an answer, runs that keep falling over, closed Terminal sessions, missing setup, Claude limits about to run out.

The button on each line does that job. If the list is empty, nothing is needed from you; the projects go on by themselves.''').trim();

String get prioInfo => L('''
1 · öncelikli: ağır adım sırasında öne geçer ve "Yalnız öncelikli" ayarında da başlar.
2 · normal.
3 · düşük: sırada en sona kalır.

Tek bir acil görev için reviewer görevin başına "Priority: P1" yazar; projenin önceliğini değiştirmek gerekmez.

Öncelik, Ayarlar sayfasındaki "Proje öncelikleri" kutusundan değiştirilir.''', '''
1 · priority: goes ahead in the heavy step line and starts under "Priority only" too.
2 · normal.
3 · low: stays at the end of the line.

For a single urgent task the reviewer writes "Priority: P1" at the top of the task; the project's priority need not change.

The priority is changed in the "Project priorities" box on the Settings page.''').trim();

String get gateInfo => L('''
Her görev "bitti" dedikten sonra bu komut proje klasöründe, Terminal'deki ortamla çalışır. Analyze ve birim testleri içindir; emülatör ya da uçtan uca test buraya yazılmaz. 20 dakikayı geçerse durdurulur.

Geçerse sıradaki görev başlar. Geçmezse sıra durur, çıktının sonu reviewer'a GATE_FAILED.md olarak gider ve reviewer düzeltme görevi yazar.

Örnek: flutter test, npm test, ./scripts/check.sh

Ayrıca: bir görev migrations, .env, anahtar ya da secret dosyalarını değiştirirse Flarmony sana sorar (rollout/<proje>/protected.txt ile değiştirilebilir).''', '''
After every task says "done", this command runs in the project folder with Terminal's environment. It is for analyze and unit tests; no emulator or end-to-end tests here. It is stopped after 20 minutes.

If it passes, the next task starts. If it fails, the queue stops, the end of the output goes to the reviewer as GATE_FAILED.md and the reviewer writes a fix task.

Example: flutter test, npm test, ./scripts/check.sh

Also: if a task changes migrations, .env, key or secret files, Flarmony asks you (rollout/<project>/protected.txt changes which).''').trim();

String get shareInfo => L('''
Bu projenin haftalık Claude limitinden en fazla ne kadar kullanabileceği (tahmini pay).

Sınıra gelince yalnız öncelikli (P1) görevleri başlar, reviewer yeni iş yazmaz. Hafta sıfırlanınca kendiliğinden devam eder.''', '''
How much of the weekly Claude limit this project may use at most (an estimated share).

When it reaches it, only priority (P1) tasks start and the reviewer writes no new work. It goes on by itself when the week resets.''').trim();

String get timelineInfo => L('''
Her proje bir şerit. Dolu çubuklar görevlerdir (projenin renginde); soluk olanlar yarım kalmış ya da sıraya geri dönmüştür.

Çubuğun ortasındaki ince turuncu çizgi ağır adım (emülatör, build, test), ince gri çizgi o adım için sırada bekleme.

◆ reviewer turu: reviewer bitenlere baktı, işi planladı. ▲ turuncu: görev yarım kaldı ya da sıra reviewer'ı bekledi; ▲ kırmızı: projenin kullandığı yapay zekânın limiti doldu.

Alttaki çizgi Claude limitlerinin seyri (Flarmony 5 dakikada bir okur).

Açıklamalarda bir öğeye tıklayınca o öğe gizlenir, bir daha tıklayınca geri gelir; ⌥ ile tıklayınca yalnız o kalır. En az bir proje açık kalır. Gizlenen projeler üstteki sayılara da girmez. Seçim bu Mac'te saklanır.''', '''
Each project is a lane. Solid bars are tasks (in the project's colour); faded ones were left unfinished or went back to the queue.

The thin orange line in the middle of a bar is a heavy step (emulator, build, test), the thin grey line waiting in line for that step.

◆ reviewer run: the reviewer looked at what ended and planned the work. ▲ orange: a task was left unfinished or the queue waited for the reviewer; ▲ red: the limit of the AI the project uses was used up.

The line below is how the Claude limits went (Flarmony reads them every 5 minutes).

Click an entry of a legend to hide it, again to show it; ⌥-click shows only that one. One project always stays. Hidden projects are left out of the numbers above too. The choice is kept on this Mac.''').trim();

String budgetName(String b) => switch (b) {
      'tight' => L('Yalnız öncelikli', 'Priority only'),
      'stop' => L('Beklesin', 'Hold'),
      _ => L('Başlasın', 'Start'),
    };

/// A report's status, but "sürüyor" while the project still works on that task.
String reportStatusOf(ProgressInfo p, ProjectState st) {
  if (st.code == 'working' && st.a.isNotEmpty && p.file.contains(st.a)) return L('sürüyor', 'running');
  return reportStatus(p.status);
}

/// "rc=0" → "başarıyla bitti"
String runResult(String detail) {
  final code = detail.replaceAll('rc=', '');
  switch (code) {
    case '0':
      return L('başarıyla bitti', 'ended fine');
    case '143' || '137' || '130':
      return L('durduruldu', 'stopped');
    case '':
      return L('bitti', 'done');
    default:
      return L('hatayla bitti (kod $code)', 'ended with an error (code $code)');
  }
}

/// The first words of a report's status line: "done. All green." → "bitti"
String reportStatus(String status) {
  final low = status.toLowerCase();
  if (low.isEmpty) return L('durum yazılmamış', 'no status written');
  if (low.startsWith('done')) return L('bitti', 'done');
  if (low.startsWith('incomplete') || low.startsWith('partial')) return L('yarım kaldı', 'unfinished');
  if (low.startsWith('blocked')) return L('takıldı', 'blocked');
  if (low.startsWith('failed')) return L('başarısız', 'failed');
  return status.length > 40 ? status.substring(0, 40) : status;
}

/// A state's tone: never colour alone, always with words and an icon (look.dart gives the colours).
enum Tone { good, mine, bad, warn, calm, off }

extension ProjectStateWords on ProjectState {
  Tone get tone => switch (code) {
        'working' || 'starting' || 'gate' || 'reviewing' => Tone.good,
        'asks' => Tone.mine,
        'failing' || 'gatefail' => Tone.bad,
        'limit' || 'nosession' || 'notick' => Tone.warn,
        'queued' || 'held' || 'settingup' || 'unread' => Tone.calm,
        _ => Tone.off,
      };

  String get icon => switch (code) {
        'working' => 'bolt.fill',
        'starting' => 'play.circle.fill',
        'asks' => 'questionmark.bubble.fill',
        'failing' => 'exclamationmark.octagon.fill',
        'limit' => 'hourglass',
        'nosession' => 'terminal',
        'notick' => 'exclamationmark.triangle.fill',
        'queued' => 'clock',
        'held' => 'pause.circle',
        'gate' => 'checklist',
        'gatefail' => 'xmark.seal.fill',
        'off' => 'power',
        'reviewing' || 'settingup' => 'sparkles',
        'unread' => 'bubble.left',
        _ => 'moon.zzz',
      };

  String get title => switch (code) {
        'working' => L('Çalışıyor', 'Working'),
        'starting' => L('Başlıyor', 'Starting'),
        'asks' => L('Seni bekliyor', 'Waiting on you'),
        'failing' => L('Duruyor', 'Stalled'),
        'limit' => L('Limit doldu', 'Limit reached'),
        'nosession' => L('Oturum yok', 'No session'),
        'notick' => L('Yanıt vermiyor', 'Not responding'),
        'queued' => L('Sırada', 'Queued'),
        'held' => L('Reviewer bekleniyor', 'Waiting for the reviewer'),
        'gate' => L('Testler çalışıyor', 'Tests running'),
        'gatefail' => L('Testler geçmedi', 'Tests failed'),
        'off' => L('Kapalı', 'Off'),
        'idle' => L('Boşta', 'Idle'),
        'reviewing' => c == 'setup' ? L('Kuruluyor', 'Being set up') : L('Reviewer çalışıyor', 'Reviewer at work'),
        'settingup' => L('Kuruluyor', 'Being set up'),
        'unread' => L('Mesajın sırada', 'Your message waits'),
        _ => L('Bilinmiyor', 'Unknown'),
      };

  /// One sentence: what happens now, and what the owner should do (or that the owner need not).
  String get detail {
    switch (code) {
      case 'working':
        return L('$a görevinde · ${fmtDur(int.tryParse(b))}.', 'On $a · ${fmtDur(int.tryParse(b))}.');
      case 'starting':
        return L('Görev açılıyor · ${fmtDur(int.tryParse(a))}.', 'The task is starting · ${fmtDur(int.tryParse(a))}.');
      case 'asks':
        return L('$a sorunun cevabını bekliyor. Cevaplayınca iş devam eder.', 'Waiting for your answer to $a. The work goes on once you answer.');
      case 'failing':
        return L('Arka plan çalışması $a kez hemen düştü. Kaydı aç, sorunu gider, sonra yeniden dene.',
            'The background run fell over at once $a times. Open the log, fix the problem, then try again.');
      case 'limit':
        final t = int.tryParse(a);
        if (t != null) {
          return L('Limit doldu; kendiliğinden devam eder (saat ${clockText(t)}).', 'The limit is used up; it goes on by itself (at ${clockText(t)}).');
        }
        return L('Limit doldu; açılınca kendiliğinden devam eder.', 'The limit is used up; it goes on by itself when it opens.');
      case 'nosession':
        return L("Terminal'de çalışacak ama açık oturum yok. Oturumu başlat ya da arka planda çalıştır.",
            'It should run in Terminal but no session is open. Start the session or run it in the background.');
      case 'notick':
        return L('Terminal oturumu son ${fmtDur(int.tryParse(a))} içinde hiç kontrol yapmadı. Oturumu yenile.',
            'The Terminal session has not checked in for ${fmtDur(int.tryParse(a))}. Restart the session.');
      case 'queued':
        switch (b) {
          case 'slot':
            return L('$a görev hazır. Görev yerleri dolu; sıra gelince başlar.', '$a tasks ready. All task slots are taken; they start when their turn comes.');
          case 'budget':
            return L('$a görev hazır. Limit için bekliyor (Yeni görevler ayarı ya da pilot).', '$a tasks ready. Waiting for the limit (the New tasks setting or the pilot).');
          case 'share':
            return L('$a görev hazır. Proje haftalık limit payını doldurdu; yalnız öncelikli görevler başlar.',
                '$a tasks ready. The project used up its weekly share; only priority tasks start.');
          case 'night':
            return L('$a görev hazır; gece çalışacak diye işaretli, gece başlar.', '$a tasks ready; marked to run at night, they start at night.');
          case 'gate':
            return L('$a görev hazır; önce son görevin testleri çalışacak.', "$a tasks ready; the last task's tests run first.");
          case 'secret':
            return L("$a görev hazır ama sıra durdu: son görevin commit'inde gizli bilgi bulundu. Sorusunu cevapla.",
                "$a tasks ready but the queue stopped: a secret was found in the last task's commit. Answer its question.");
          // 3.0.146: still being written, or a project whose settings cannot be read: neither "starts within minutes"
          case 'writing':
            return L('$a görev sırada; reviewer hâlâ yazıyor, bitince başlar.', '$a tasks queued; the reviewer is still writing the first, it starts when that is done.');
          case 'settings':
            return L('$a görev hazır ama ayarları okunamıyor; okununcaya kadar yeni görev başlamaz.', '$a tasks ready, but the settings cannot be read; no new task starts until they can.');
          // 3.0.107 (the owner, 10 Dec: "2 görev hazır; birkaç dakika içinde başlar" while both waited on another task)
          case 'deps':
            return L('$a görev sırada; $c bitmeden başlamaz.', '$a tasks queued; they do not start before $c is done.');
          case 'stuck':
            return L('$a görev sırada ama $c bitmiş sayılmıyor ve kendiliğinden bitmeyecek; reviewer bir sonraki turunda sırayı düzeltir.',
                '$a tasks queued, but $c does not count as done and will not get done by itself; the reviewer settles the queue in its next run.');
          case 'hours':
            return L('$a görev hazır; projenin çalışma saatleri dışında, saat gelince başlar.',
                "$a tasks ready; outside the project's working hours, they start when those come.");
          case 'cap':
            return L('$a görev hazır; bugünkü görev sınırı ($c) doldu, yarın başlar.', "$a tasks ready; today's task cap ($c) is used up, they start tomorrow.");
          default:
            return L('$a görev hazır; birkaç dakika içinde başlar.', '$a tasks ready; they start within a few minutes.');
        }
      case 'held':
        return L('$a yarım kaldı; reviewer bakana kadar sıradaki görev başlamaz. Senden bir şey gerekmiyor.',
            '$a was left unfinished; the next task does not start until the reviewer looks. Nothing is needed from you.');
      case 'gate':
        return L('$a bitti; testleri çalışıyor. Geçerse sıradaki görev başlar.', '$a is done; its tests are running. If they pass, the next task starts.');
      case 'gatefail':
        return L('$a sonrası testler geçmedi. Sıra durdu; reviewer çıktıyı görüp düzeltme görevi yazacak.',
            'The tests after $a failed. The queue stopped; the reviewer will see the output and write a fix task.');
      case 'off':
        return L('Yeni görev almıyor.', 'Takes no new task.');
      case 'idle':
        return L('Yapılacak iş yok; reviewer yeni iş verince başlar.', 'Nothing to do; it starts when the reviewer gives new work.');
      case 'reviewing': // 3.0.144: what its reviewer does now (Snapshot.state)
        final d = a.isEmpty ? '' : ' · ${fmtDur(int.tryParse(a))}';
        if (c == 'setup') return L("Reviewer projeyi kuruyor$d; soruları Sorular'a gelir.", 'The reviewer is setting the project up$d; its questions come to Questions.');
        return L('Reviewer işi planlıyor$d.', 'The reviewer is planning the work$d.') +
            (b.isEmpty || b == '0' ? '' : L(' Mesajını bu turda ya da hemen ardından okur.', ' It reads your message in this run or right after it.'));
      case 'settingup':
        return L("Reviewer birkaç dakika içinde projeyi kurar; soruları Sorular'a gelir.", 'The reviewer sets the project up within minutes; its questions come to Questions.');
      case 'unread':
        return L('Reviewer mesajını birkaç dakika içinde okur.', 'The reviewer reads your message within minutes.');
      default:
        return L('Durum okunamadı.', 'Could not read the state.');
    }
  }

  /// For the menu bar: a few words after the title.
  String get short {
    switch (code) {
      case 'working':
        return '$a · ${fmtDur(int.tryParse(b))}';
      case 'asks':
        return L('$a soru', '$a questions');
      case 'failing':
        return L('$a kez düştü', 'fell over $a times');
      case 'queued':
        return b == 'deps' || b == 'stuck' || b == 'writing' || b == 'settings' ? L('$a görev bekliyor', '$a tasks waiting') : L('$a görev hazır', '$a tasks ready');
      case 'limit':
        final t = int.tryParse(a);
        return t == null ? '' : L('saat ', 'at ') + clockText(t);
      default:
        return '';
    }
  }
}

/// A failed health check (flarmony health) in words.
String healthText(String check, String detail) {
  if (check.startsWith('transcripts:')) {
    final p = check.substring(12);
    return L(
        '${shownName(p)} bugün çalıştı ama token verisi okunamadı: Claude Code\'un oturum dosyası biçimi değişmiş olabilir. Limit payları ve görev ölçümleri eksik kalır.',
        "${shownName(p)} ran today but its token data could not be read: Claude Code's session file format may have changed. Limit shares and task measures stay incomplete.");
  }
  if (check.startsWith('fire:')) {
    final p = check.substring(5);
    return L("${shownName(p)} reviewer'ı anında başlatılamadı (token geçersiz olabilir). Mesajlar bir sonraki saatlik turda işlenir.",
        'The reviewer of ${shownName(p)} could not be started at once (the token may be invalid). Messages are handled in the next hourly run.');
  }
  return switch (check) {
    'claude' => L('Claude Code bulunamadı; arka plan görevleri başlamaz.', 'Claude Code was not found; background tasks do not start.'),
    // 3.0.128: why, too; the hours the machine slept are not counted (lib/42-quota.sh quota_health)
    'quota' => L('Claude limitleri 2 saattir okunamadı. ', 'The Claude limits have not been read for 2 hours. ') + quotaErrorText(detail),
    'disk' => L("Diskte az yer kaldı ($detail). Emülatör ve build'ler düşebilir.", 'Little disk space left ($detail). Emulators and builds may fall over.'),
    'guard' => L('Koruma (guard) çalışmıyor: $detail. Arka plan görevleri korumasız çalışıyor.', 'The guard is not working: $detail. Background tasks run unguarded.'),
    'config' => L('Ayar dosyasında hata: $detail. O satır yok sayılıyor; flarmony config check ile bak.',
        'Error in a settings file: $detail. That line is ignored; look with flarmony config check.'),
    _ => '$check: $detail',
  };
}

/// The tool an answer's alert names (3.0.131): the one the project uses, as Flarmony saw it ("-": it could not tell).
String deciderName(String motor) => motor.isEmpty || motor == '-' ? L('yapay zekâ', 'an AI') : motorLabel(motor);

/// The two answers to "who decided?" (brief "untracked"): the owner, or the tool whose run wrote the answer.
String decidedByMe() => L('Kararı ben verdim', 'I decided');
String decidedByTool(String motor) => L('Kararı ${deciderName(motor)} verdi', '${motor.isEmpty || motor == '-' ? 'An AI' : motorLabel(motor)} decided');

extension AttentionWords on AttentionItem {
  Tone get tone => switch (severity) { 'red' => Tone.bad, 'orange' => Tone.warn, 'amber' => Tone.mine, _ => Tone.calm };

  String get icon => switch (code) {
        'asks' => 'questionmark.bubble.fill',
        'failing' => 'exclamationmark.octagon.fill',
        'nosession' => 'terminal',
        'notick' => 'exclamationmark.triangle.fill',
        'limit' => 'hourglass',
        'net' => 'wifi.slash',
        'asksheld' => 'clock',
        'dispatch' => 'wrench.and.screwdriver',
        'budget' => 'slider.horizontal.3',
        'resident' => 'clock.badge.exclamationmark',
        'quota5' || 'quota7' => 'gauge',
        'quotaerr' => 'key',
        'gate' => 'xmark.seal.fill',
        'secret' => 'key.fill',
        'untracked' => 'person.crop.circle.badge.questionmark',
        'gatebroken' => 'wrench.and.screwdriver',
        'pilot' => 'gauge.with.dots.needle.67percent',
        'health' => 'stethoscope',
        'idle' => 'moon.zzz',
        'offreviewer' => 'sparkles',
        'tasksfail' => 'exclamationmark.arrow.triangle.2.circlepath',
        'stuck' || 'heldstuck' => 'pause.circle',
        'reviewersilent' => 'speaker.slash',
        'selftest' => 'checklist',
        'sandboxprobe' => 'lock.open.trianglebadge.exclamationmark',
        'backup' => 'externaldrive.badge.exclamationmark',
        'halt' => 'stop.circle.fill',
        'dryrun' => 'eye',
        _ => 'info.circle',
      };

  String get text {
    switch (code) {
      case 'asks':
        return b == '1'
            ? L('$a soru cevabını bekliyor. Cevaplanana kadar o iş durur.', '$a questions wait for your answer. That work stops until they are answered.')
            : L('$b projede $a soru cevabını bekliyor. Cevaplanana kadar o işler durur.',
                '$a questions in $b projects wait for your answer. That work stops until they are answered.');
      case 'failing':
        return L(
            'Arka plan çalışması $a kez hemen düştü ve yeniden denenmiyor. Kaydı aç, sorunu gider (çoğunlukla Claude girişi ya da komut seçenekleri), sonra yeniden dene.',
            'The background run fell over at once $a times and is not tried again. Open the log, fix the problem (usually the Claude login or the command options), then try again.');
      case 'nosession':
        return L("Terminal'de çalışacak ama açık oturum yok, görev alınmıyor. Oturumu başlat ya da arka planda çalıştır.",
            'It should run in Terminal but no session is open, so no task is taken. Start the session or run it in the background.');
      case 'notick':
        return L('Terminal oturumu son ${fmtDur(int.tryParse(a))} içinde hiç kontrol yapmadı. Oturumu yenile.',
            'The Terminal session has not checked in for ${fmtDur(int.tryParse(a))}. Restart the session.');
      case 'asksheld':
        final t = int.tryParse(b);
        final when = t == null ? '' : L(" İlki saat ${clockText(t)}'de.", ' The first at ${clockText(t)}.');
        return L('$a soru soru saatini bekliyor; o saatte burada ve sabah özetinde önüne gelir.$when Yüksek riskliler beklemez.',
            '$a questions wait for the question time; then they come to you here and in the morning summary.$when High-risk ones do not wait.');
      case 'net':
        return L("Mac Claude'a ulaşamıyor (internet ya da DNS). Arka plan işleri ve reviewer'lar birkaç dakikada bir yeniden dener; ağ gelince kendiliğinden devam eder.",
            'The Mac cannot reach Claude (internet or DNS). Background work and the reviewers try again every few minutes; it goes on by itself when the network is back.');
      case 'limit':
        final t = int.tryParse(a);
        if (t != null) {
          return L("Claude kullanım limiti doldu. Arka plan işleri ve reviewer'lar kendiliğinden devam eder (saat ${clockText(t)}).",
              'The Claude usage limit is used up. Background work and the reviewers go on by themselves (at ${clockText(t)}).');
        }
        return L('Claude kullanım limiti doldu. İşler limit açılınca kendiliğinden devam eder.', 'The Claude usage limit is used up. The work goes on by itself when the limit opens.');
      case 'dispatch':
        return a == 'missing'
            ? L('Mac kontrolü kurulu değil: arka plan işleri, oturum yenileme ve limit okuma çalışmıyor.',
                'The Mac check is not installed: background work, session restarts and limit reading do not run.')
            : L('Mac kontrolü eski sürümle kurulu: arka plan işleri yarıda kesilebilir.', 'The Mac check is installed from an old version: background work can be cut off.');
      case 'budget':
        return a == 'stop'
            ? L('Yeni görevler bekletiliyor: hiçbir yeni görev başlamıyor, sürenler bitiyor.', 'New tasks are on hold: no new task starts, the running ones finish.')
            : L('Yalnız öncelikli (P1) görevler başlıyor; diğerleri bekliyor.', 'Only priority (P1) tasks start; the others wait.');
      case 'resident':
        return L('Açık bıraktığı $a süresini aştı. Executor kapatmalı; kapatmazsa elle kapat.',
            'What it left on has gone past its time, $a. The executor should close it; if it does not, close it by hand.');
      case 'quota5':
        return L('5 saatlik limitin %$a kadarı doldu (sıfırlanma $b). Yeni görevler limiti doldurabilir; istersen yalnız öncelikli görevler başlasın.',
            '$a% of the 5-hour limit is used (resets $b). New tasks could use it up; you can let only priority tasks start.');
      case 'quota7':
        return L('Haftalık limitin %$a kadarı doldu (sıfırlanma $b). Hafta bitmeden dolabilir; istersen yalnız öncelikli görevler başlasın.',
            '$a% of the weekly limit is used (resets $b). It could run out before the week ends; you can let only priority tasks start.');
      case 'quotaerr':
        return L('Claude limitleri okunamıyor: ', 'The Claude limits cannot be read: ') + quotaErrorText(a);
      case 'secret':
        return L("$b görevinin commit'lerinde anahtar ya da token görünüyor. Projenin kuyruğu sen $a sorusunu cevaplayana kadar duruyor; önce farka bak, sonra cevapla.",
            "A key or token shows in the commits of $b. The project's queue stops until you answer $a; look at the diff first, then answer.");
      case 'untracked':
        // 3.0.131 (the owner, 30 Dec 2026: "Cevap benim" says nothing; who decided, with the tool's name)
        return L('$a cevaplanmış ama cevap senden gelmedi. Kararı kim verdi?', '$a has an answer, but it did not come from you. Who decided?');
      case 'gate':
        return L('$a bitti ama testleri geçmedi. Sıra durdu; reviewer çıktıyı görüp düzeltecek. Acelen varsa çıktıya bak.',
            '$a is done but its tests failed. The queue stopped; the reviewer will see the output and fix it. Look at the output if you are in a hurry.');
      case 'pilot':
        return PilotInfo(mode: a, why: b).line;
      case 'gatebroken':
        return b == 'timeout'
            ? L("$a sonrası testler 20 dakikada bitmedi ve durduruldu. Sıra beklemiyor. Test komutu bu kadar uzun sürmemeli: proje sayfasındaki Testler'i kısalt.",
                "The tests after $a did not end in 20 minutes and were stopped. The queue is not waiting. The test command should not take this long: shorten Tests on the project's page.")
            : L("$a sonrası test komutu çalıştırılamadı (komut bulunamadı). Sıra beklemiyor. Proje sayfasındaki Testler'e bak.",
                "The test command after $a could not run (command not found). The queue is not waiting. Look at Tests on the project's page.");
      case 'health':
        return healthText(a, b);
      case 'idle':
        return L('$a gündür yapacak işi yok ve backlog boş. Yeni iş ver ya da projeyi kapat.',
            'It has had nothing to do for $a days and the backlog is empty. Give it new work or turn the project off.');
      case 'offreviewer':
        return L(
            "Proje kapalı ama zamanlanmış reviewer'ı kapattıktan sonra da çalıştı (son 3 saatte) ve Claude limitini boşa harcıyor. Claude uygulamasında Scheduled tasks'ta bu projenin reviewer'ını Paused yap.",
            "The project is off but its scheduled reviewer still ran after that (in the last 3 hours) and wastes the Claude limit. In the Claude app, set this project's reviewer to Paused under Scheduled tasks.");
      case 'tasksfail':
        final n = int.tryParse(b);
        if (n != null && n > 0) {
          return L(
              'Son $a görev bitmeden kapandı; $n tanesi raporunda engel yazdı (blocked), senden bir şey sormadan. Son görevin raporunda neye takıldığı yazıyor; reviewer bir sonraki turda bakar.',
              "The last $a tasks closed before finishing; $n of them wrote blocked in their report without asking you anything. The last task's report says what it hit; the reviewer looks in its next run.");
        }
        return L('Son $a görev bitmeden kapandı (yarım kaldı ya da düştü). Reviewer bir sonraki turda bakar; tekrarlıyorsa son görevin raporunu aç.',
            "The last $a tasks closed before finishing (unfinished or fell over). The reviewer looks in its next run; if it repeats, open the last task's report.");
      case 'stuck':
        final m = fmtDur((int.tryParse(a) ?? 0) * 60);
        return L('Sıradaki görev $m önce hazırlandı ama başlamadı, onu tutan bir şey de yok. Mac kontrolü çalışıyor mu bak; "Şimdi başlat" ile dene.',
            'The next task was readied $m ago but did not start, and nothing holds it. Check that the Mac check runs; try "Start now".');
      case 'heldstuck':
        final m = fmtDur((int.tryParse(b) ?? 0) * 60);
        return L(
            '$a yarım kaldı; sıra $m önce durdu ve o zamandan beri bir reviewer turu bitti ama sıra açılmadı. "Şimdi başlat" reviewer\'ı yeniden çağırır; açılmazsa Flarmony sohbetinde "${shownName(project)} sırası neden duruyor" de.',
            '$a was left unfinished; the queue stopped $m ago and a reviewer run has ended since, yet it did not open. "Start now" calls the reviewer again; if it does not open, say "why does the ${shownName(project)} queue stop" in the Flarmony chat.');
      case 'reviewersilent':
        // 3.0.127: a counts only the hours it could have run (the machine awake, nothing holding it); b: where it runs
        return b == 'local'
            ? L("Reviewer'ı, Mac açıkken ve onu tutan bir şey yokken $a saattir çalışmadı (en geç 2 saatte bir çalışır). Flarmony her kontrolde yeniden dener; \"Reviewer'ı başlat\" ile şimdi dene, yine başlamazsa nedeni Olaylar'da yazar.",
                'Its reviewer has not run for $a hours although the Mac was awake and nothing held it (it runs at least every 2 hours). Flarmony tries again at every check; try now with "Start the reviewer", and if it still does not start, Events says why.')
            : L("Reviewer'ı, Mac açıkken $a saattir çalışmadı (en geç 2 saatte bir çalışır). Claude uygulaması kapandıysa normal; değilse Claude uygulamasında zamanlanmış görevine bak.",
                'Its reviewer has not run for $a hours while the Mac was awake (it runs at least every 2 hours). That is normal if the Claude app was closed; otherwise look at its scheduled task in the Claude app.');
      case 'halt':
        final t = int.tryParse(a);
        final c = t == null ? '' : clockText(t);
        return L('Her şey durduruldu ($c): hiçbir projede yeni görev başlamıyor. Devam etmek için "Devam et".',
            'Everything is stopped ($c): no new task starts in any project. "Resume" to go on.');
      case 'dryrun':
        return L('Deneme modunda: görev başlamıyor, yalnız hangi görevin başlayacağı kaydediliyor. Hazır olunca proje sayfasında kapat.',
            "In trial mode: no task starts, only which task would start is recorded. Turn it off on the project's page when ready.");
      case 'sandboxprobe':
        return L('Sandbox denemesi korunan bir dosyaya yazabildi: işletim sistemi engeli tutmadı. Guard hâlâ çalışıyor; sohbette "sandbox denemesine bak" de.',
            'The sandbox probe could write a protected file: the OS barrier did not hold. The guard still works; say "look at the sandbox probe" in a chat.');
      case 'selftest':
        return L("Flarmony'nin bu Mac'teki son testi geçmedi. Çalışmalar sürüyor ama bir şey bozuk olabilir: sohbette \"selftest sonucuna bak\" de.",
            "Flarmony's last test on this Mac failed. The runs go on but something may be broken: say \"look at the selftest result\" in a chat.");
      case 'backup':
        return L("Flarmony'nin GitHub yedeği son denemede gönderilemedi. Çalışmalar sürüyor; sohbette \"yedek neden olmadı\" de.",
            "Flarmony's GitHub backup could not be sent in its last try. The runs go on; say \"why did the backup fail\" in a chat.");
      default:
        return code;
    }
  }

  String get short => switch (code) {
        'asks' => L('$a soru cevabını bekliyor', '$a questions wait for your answer'),
        'failing' => L('${shownName(project)}: çalışma düşüyor', '${shownName(project)}: runs fall over'),
        'nosession' => L('${shownName(project)}: oturum yok', '${shownName(project)}: no session'),
        'notick' => L('${shownName(project)}: oturum yanıt vermiyor', '${shownName(project)}: session not responding'),
        'limit' => L('Claude limiti doldu', 'The Claude limit is used up'),
        'net' => L('İnternet yok: işler bekliyor', 'No internet: the work waits'),
        'asksheld' => L('$a soru sonra gelecek', '$a questions come later'),
        'dispatch' => L('Mac kontrolü kurulu değil', 'The Mac check is not installed'),
        'budget' => L('Yeni görevler: ${budgetName(a)}', 'New tasks: ${budgetName(a)}'),
        'resident' => L('${shownName(project)}: $a açık kaldı', '${shownName(project)}: $a was left on'),
        'quota5' => L('5 saatlik limit %$a', '5-hour limit $a%'),
        'quota7' => L('Haftalık limit %$a', 'Weekly limit $a%'),
        'quotaerr' => L('Limitler okunamıyor', 'Limits cannot be read'),
        'gate' => L('${shownName(project)}: testler geçmedi', '${shownName(project)}: tests failed'),
        'secret' => L("${shownName(project)}: commit'te gizli bilgi, sıra durdu", '${shownName(project)}: a secret in a commit, the queue stopped'),
        'untracked' => L('${shownName(project)}: $a kararını kim verdi?', '${shownName(project)}: who decided $a?'),
        'pilot' => L('Pilot yavaşlattı', 'The pilot slowed down'),
        'gatebroken' => L('${shownName(project)}: test komutu çalışmadı', '${shownName(project)}: the test command did not run'),
        'health' => L('Kontrol: $a', 'Check: $a'),
        'idle' => L('${shownName(project)}: iş yok', '${shownName(project)}: no work'),
        'offreviewer' => L('${shownName(project)}: reviewer boşa çalışıyor', '${shownName(project)}: the reviewer runs for nothing'),
        'tasksfail' => L('${shownName(project)}: $a görev üst üste yarım', '${shownName(project)}: $a tasks unfinished in a row'),
        'stuck' => L('${shownName(project)}: sıra ilerlemiyor', '${shownName(project)}: the queue does not move'),
        'heldstuck' => L('${shownName(project)}: sıra $a yüzünden duruyor', '${shownName(project)}: the queue stops at $a'),
        'reviewersilent' => L('${shownName(project)}: reviewer sessiz', '${shownName(project)}: the reviewer is silent'),
        'selftest' => L('Flarmony testi geçmedi', "Flarmony's test failed"),
        'sandboxprobe' => L('Sandbox korunan dosyayı tutmadı', 'The sandbox let a protected file be written'),
        'backup' => L('Yedek gönderilemedi', 'The backup could not be sent'),
        'halt' => L('Her şey durduruldu', 'Everything stopped'),
        'dryrun' => L('${shownName(project)}: deneme modunda', '${shownName(project)}: in trial mode'),
        _ => code,
      };
}
