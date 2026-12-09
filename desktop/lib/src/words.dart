// The app's words, in the owner's language (brief "owner|name|file|language"): Turkish or English, as the Mac app.
import 'records.dart';

class Words {
  static bool turkish = false;

  /// The language picked in the app's settings: owner (the owner's, from brief), tr or en.
  static String pick = 'owner';
  static String _owner = '';

  /// The owner's language (ASK_LANG) decides unless one was picked in the settings.
  static void useOwner(String lang) {
    _owner = lang;
    _apply();
  }

  static void usePick(String p) {
    pick = p;
    _apply();
  }

  static void _apply() {
    if (pick == 'tr' || pick == 'en') {
      turkish = pick == 'tr';
      return;
    }
    final l = _owner.toLowerCase();
    turkish = l.startsWith('turk') || l.startsWith('türk') || l == 'tr';
  }
}

// ignore: non_constant_identifier_names
String L(String tr, String en) => Words.turkish ? tr : en;

String fmtDur(int? s) {
  if (s == null || s < 0) return '–';
  if (s < 60) return L('$s sn', '$s s');
  if (s < 3600) return L('${s ~/ 60} dk', '${s ~/ 60} min');
  return L('${s ~/ 3600} sa ${s % 3600 ~/ 60} dk', '${s ~/ 3600} h ${s % 3600 ~/ 60} min');
}

extension StateWords on ProjectState {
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
        _ => L('Bilinmiyor', 'Unknown'),
      };

  String get detail => switch (code) {
        'working' => L('$a görevinde · ${fmtDur(int.tryParse(b))}.', 'On $a · ${fmtDur(int.tryParse(b))}.'),
        'starting' => L('Claude Code açılıyor.', 'Claude Code is starting.'),
        'asks' => L('$a sorunun cevabını bekliyor. Cevaplayınca iş devam eder.',
            'Waiting for your answer to $a. The work goes on once you answer.'),
        'failing' => L('Arka plan çalışması $a kez hemen düştü. Kaydı aç, sorunu gider.',
            'The background run fell over at once $a times. Open the log and fix the problem.'),
        'limit' => L('Claude limiti doldu; açılınca kendiliğinden devam eder.',
            'The Claude limit is used up; it goes on by itself when it opens.'),
        'queued' => switch (b) {
            // 3.0.107: a queue that waits for another task is not "ready"
            'deps' => L('$a görev sırada; $c bitmeden başlamaz.', '$a tasks queued; they do not start before $c is done.'),
            'stuck' => L('$a görev sırada ama $c bitmiş sayılmıyor ve kendiliğinden bitmeyecek; reviewer bir sonraki turunda sırayı düzeltir.',
                '$a tasks queued, but $c does not count as done and will not get done by itself; the reviewer settles the queue in its next run.'),
            'hours' => L('$a görev hazır; projenin çalışma saatleri dışında.', '$a tasks ready; outside the project\'s working hours.'),
            'cap' => L('$a görev hazır; bugünkü görev sınırı ($c) doldu, yarın başlar.',
                '$a tasks ready; today\'s task cap ($c) is used up, they start tomorrow.'),
            _ => L('$a görev hazır.', '$a tasks ready.'),
          },
        'held' => L('$a yarım kaldı; reviewer bakana kadar sıradaki görev başlamaz.',
            '$a was left unfinished; the next task waits for the reviewer.'),
        'gate' => L('$a bitti; testleri çalışıyor.', '$a is done; its tests are running.'),
        'gatefail' => L('$a sonrası testler geçmedi; reviewer düzeltme görevi yazacak.',
            'The tests after $a failed; the reviewer will write a fix task.'),
        'off' => L('Yeni görev almıyor.', 'Takes no new task.'),
        'idle' => L('Yapılacak iş yok; reviewer yeni iş verince başlar.',
            'Nothing to do; it starts when the reviewer gives new work.'),
        _ => L('Durum okunamadı.', 'Could not read the state.'),
      };
}
