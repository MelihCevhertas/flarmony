// What needs the owner, in words: the Mac app's AttentionItem texts (macapp/Sources/Words.swift), so the two apps say
// the same thing (3.0.112: the Windows app showed brief's raw codes, "Makine: health claude").
import 'package:flutter/material.dart';

import 'look.dart';
import 'records.dart';
import 'words.dart';

/// An epoch as a clock time: today "14:05", this week "Pzt 14:05", else "12.12 14:05".
String clockText(int epoch) {
  final d = DateTime.fromMillisecondsSinceEpoch(epoch * 1000);
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final hm = '${two(d.hour)}:${two(d.minute)}';
  if (d.year == now.year && d.month == now.month && d.day == now.day) return hm;
  if (d.difference(now).inDays.abs() < 6) {
    final tr = const ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'][d.weekday - 1];
    final en = const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1];
    return '${L(tr, en)} $hm';
  }
  return '${two(d.day)}.${two(d.month)} $hm';
}

String budgetName(String b) => switch (b) {
      'tight' => L('Yalnız öncelikli', 'Priority only'),
      'stop' => L('Beklesin', 'Hold'),
      _ => L('Başlasın', 'Start'),
    };

String quotaErrorText(String e) => switch (e) {
      'no-login' => L("Claude Code'un girişi bulunamadı. Bir kez claude ile giriş yap.", "Claude Code's login was not found. Log in once with claude."),
      'login-expired' => L("Claude Code'un girişinin süresi dolmuş; Claude Code bir sonraki çalışmasında yeniler.",
          "Claude Code's login has expired; Claude Code renews it on its next run."),
      'http-401' || 'http-403' => L('Giriş reddedildi ($e); Claude Code bir sonraki çalışmasında yeniler.',
          'The login was refused ($e); Claude Code renews it on its next run.'),
      'http-429' => L('Çok sık okundu (429); 15 dakika sonra yeniden denenir.', 'Read too often (429); tried again in 15 minutes.'),
      'network' => L('api.anthropic.com cevap vermedi.', 'api.anthropic.com did not answer.'),
      'never' => L('Henüz okunmadı.', 'Not read yet.'),
      'off' => L('Kapalı (policy.conf: QUOTA=off).', 'Off (policy.conf: QUOTA=off).'),
      _ => e,
    };

String pilotText(String mode, String why) => switch (why) {
      'reserve' => L('Pilot yeni görevleri durdurdu: 5 saatlik limitin son kısmı senin için ayrılmış. Pencere sıfırlanınca kendiliğinden devam eder.',
          'Pilot stopped new tasks: the last part of the 5-hour limit is kept for you. It goes on by itself when the window resets.'),
      'near-reserve' => L('Pilot yavaşlattı: 5 saatlik limit senin payına yaklaştı, aynı anda tek görev çalışıyor.',
          'Pilot slowed down: the 5-hour limit is near your share, one task runs at a time.'),
      'week-ahead' => mode == 'tight'
          ? L('Pilot yavaşlattı: haftalık limit planın çok önünde; yalnız öncelikli görevler, tek tek.',
              'Pilot slowed down: the weekly limit is far ahead of the plan; priority tasks only, one at a time.')
          : L('Pilot yavaşlattı: haftalık limit planın biraz önünde; aynı anda tek görev.',
              'Pilot slowed down: the weekly limit is a little ahead of the plan; one task at a time.'),
      'week-full' => L('Pilot durdurdu: haftalık limit doldu.', 'Pilot stopped: the weekly limit is used up.'),
      _ => L('Pilot açık.', 'Pilot on.'),
    };

/// A failed health check (flarmony health) in words.
String healthText(String check, String detail) {
  if (check.startsWith('transcripts:')) {
    final p = check.substring(12);
    return L('$p bugün çalıştı ama token verisi okunamadı: Claude Code\'un oturum dosyası biçimi değişmiş olabilir.',
        "$p ran today but its token data could not be read: Claude Code's session file format may have changed.");
  }
  if (check.startsWith('fire:')) {
    final p = check.substring(5);
    return L("$p reviewer'ı anında başlatılamadı. Mesajlar bir sonraki saatlik turda işlenir.",
        'The reviewer of $p could not be started at once. Messages are handled in the next hourly run.');
  }
  return switch (check) {
    'claude' => L('Claude Code bulunamadı; arka plan görevleri başlamaz.', 'Claude Code was not found; background tasks do not start.'),
    'codex' => detail.isNotEmpty ? detail : L('Codex bulunamadı; arka plan görevleri başlamaz.', 'Codex was not found; background tasks do not start.'),
    'quota' => L('Claude limitleri 2 saattir okunamadı; pilot limitleri göremiyor.', 'The Claude limits have not been read for 2 hours; the pilot cannot see them.'),
    'disk' => L('Diskte az yer kaldı ($detail). Emülatör ve build\'ler düşebilir.', 'Little disk space left ($detail). Emulators and builds may fall over.'),
    'guard' => L('Koruma (guard) çalışmıyor: $detail. Arka plan görevleri korumasız çalışıyor.', 'The guard is not working: $detail. Background tasks run unguarded.'),
    'config' => L('Ayar dosyasında hata: $detail. O satır yok sayılıyor.', 'Error in a settings file: $detail. That line is ignored.'),
    _ => detail.isEmpty ? check : '$check: $detail',
  };
}

extension AttentionWords on Attention {
  Tone get tone => switch (severity) { 'red' => Tone.bad, 'orange' => Tone.warn, 'amber' => Tone.mine, _ => Tone.calm };

  IconData get icon => switch (code) {
        'asks' => Icons.question_answer_outlined,
        'failing' => Icons.error_outline,
        'notick' || 'nosession' => Icons.warning_amber_rounded,
        'limit' => Icons.hourglass_empty,
        'net' => Icons.wifi_off,
        'asksheld' => Icons.schedule,
        'dispatch' || 'gatebroken' => Icons.build_outlined,
        'budget' => Icons.tune,
        'quota5' || 'quota7' || 'pilot' => Icons.speed,
        'quotaerr' || 'secret' => Icons.vpn_key_outlined,
        'gate' || 'tasksfail' => Icons.error_outline,
        'health' => Icons.medical_services_outlined,
        'idle' => Icons.nights_stay_outlined,
        'stuck' || 'heldstuck' => Icons.pause_circle_outline,
        'reviewersilent' => Icons.volume_off,
        'selftest' => Icons.checklist,
        'backup' => Icons.backup_outlined,
        'halt' => Icons.stop_circle_outlined,
        'dryrun' => Icons.visibility_outlined,
        _ => Icons.info_outline,
      };

  String get text => switch (code) {
        'asks' => b == '1' || b.isEmpty
            ? L('$a soru cevabını bekliyor. Cevaplanana kadar o iş durur.', '$a questions wait for your answer. That work stops until they are answered.')
            : L('$b projede $a soru cevabını bekliyor. Cevaplanana kadar o işler durur.',
                '$a questions in $b projects wait for your answer. That work stops until they are answered.'),
        'failing' => L('Arka plan çalışması $a kez hemen düştü ve yeniden denenmiyor. Kaydı aç, sorunu gider, sonra yeniden dene.',
            'The background run fell over at once $a times and is not tried again. Open the log, fix the problem, then try again.'),
        'asksheld' => L('$a soru soru saatini bekliyor; o saatte burada önüne gelir. Yüksek riskliler beklemez.',
            '$a questions wait for the question time; then they come to you here. High-risk ones do not wait.'),
        'net' => L('Bilgisayar internete ulaşamıyor. Arka plan işleri ve reviewer\'lar birkaç dakikada bir yeniden dener.',
            'The computer cannot reach the internet. Background work and the reviewers try again every few minutes.'),
        'limit' => int.tryParse(a) != null
            ? L('Kullanım limiti doldu. İşler kendiliğinden devam eder (saat ${clockText(int.parse(a))}).',
                'The usage limit is used up. The work goes on by itself (at ${clockText(int.parse(a))}).')
            : L('Kullanım limiti doldu. İşler limit açılınca kendiliğinden devam eder.', 'The usage limit is used up. The work goes on by itself when it opens.'),
        'dispatch' => a == 'missing'
            ? L('Zamanlayıcı (dispatch) kurulu değil: arka plan işleri çalışmıyor. flarmony init çalıştır.',
                'The scheduler (dispatch) is not installed: background work does not run. Run flarmony init.')
            : L('Zamanlayıcı eski sürümle kurulu: arka plan işleri yarıda kesilebilir.', 'The scheduler is installed from an old version: background work can be cut off.'),
        'budget' => a == 'stop'
            ? L('Yeni görevler bekletiliyor: hiçbir yeni görev başlamıyor, sürenler bitiyor.', 'New tasks are on hold: no new task starts, the running ones finish.')
            : L('Yalnız öncelikli (P1) görevler başlıyor; diğerleri bekliyor.', 'Only priority (P1) tasks start; the others wait.'),
        'resident' => L('Açık bıraktığı şey ($a) süresini aştı. Executor kapatmalı; kapatmazsa elle kapat.',
            'What it left on ($a) has gone past its time. The executor should close it; if it does not, close it by hand.'),
        'quota5' => L('5 saatlik Claude limitinin %$a kadarı doldu (sıfırlanma $b).', '$a% of the 5-hour Claude limit is used (resets $b).'),
        'quota7' => L('Haftalık Claude limitinin %$a kadarı doldu (sıfırlanma $b).', '$a% of the weekly Claude limit is used (resets $b).'),
        'quotaerr' => L('Claude limitleri okunamıyor: ', 'The Claude limits cannot be read: ') + quotaErrorText(a),
        'secret' => L("$b görevinin commit'lerinde anahtar ya da token görünüyor. Proje sen $a sorusunu cevaplayana kadar duruyor.",
            'A key or token shows in the commits of $b. The project stops until you answer $a.'),
        'untracked' => L('$a sorusunun cevabı senin üzerinden gelmedi: dosyaya başka biri yazdı. Reviewer bu cevabı uygulamaz.',
            'The answer to $a did not come through you: someone else wrote it into the file. The reviewer does not apply it.'),
        'gate' => L('$a bitti ama testleri geçmedi. Sıra durdu; reviewer çıktıyı görüp düzeltecek.',
            '$a is done but its tests failed. The queue stopped; the reviewer will see the output and fix it.'),
        'pilot' => pilotText(a, b),
        'gatebroken' => b == 'timeout'
            ? L('$a sonrası testler 20 dakikada bitmedi ve durduruldu. Test komutunu kısalt.', 'The tests after $a did not end in 20 minutes and were stopped. Shorten the test command.')
            : L('$a sonrası test komutu çalıştırılamadı (komut bulunamadı).', 'The test command after $a could not run (command not found).'),
        'health' => healthText(a, b),
        'idle' => L('$a gündür yapacak işi yok ve backlog boş. Yeni iş ver ya da projeyi kapat.',
            'It has had nothing to do for $a days and the backlog is empty. Give it new work or turn the project off.'),
        'tasksfail' => L('Son $a görev bitmeden kapandı. Reviewer bir sonraki turda bakar; tekrarlıyorsa son görevin raporunu aç.',
            "The last $a tasks closed before finishing. The reviewer looks in its next run; if it repeats, open the last task's report."),
        'stuck' => L('Sıradaki görev ${fmtDur((int.tryParse(a) ?? 0) * 60)} önce hazırlandı ama başlamadı. "Şimdi başlat" ile dene.',
            'The next task was readied ${fmtDur((int.tryParse(a) ?? 0) * 60)} ago but did not start. Try "Start now".'),
        'heldstuck' => L('$a yarım kaldı; sıra ${fmtDur((int.tryParse(b) ?? 0) * 60)} önce durdu. "Şimdi başlat" reviewer\'ı yeniden çağırır.',
            '$a was left unfinished; the queue stopped ${fmtDur((int.tryParse(b) ?? 0) * 60)} ago. "Start now" calls the reviewer again.'),
        'reviewersilent' => L("Reviewer'ı $a saattir çalışmadı (en geç 2 saatte bir çalışır). Bilgisayar uyuduysa normal.",
            'Its reviewer has not run for $a hours (it runs at least every 2 hours). That is normal if the computer slept.'),
        'halt' => L('Her şey durduruldu: hiçbir projede yeni görev başlamıyor. Devam etmek için "Devam et".',
            'Everything is stopped: no new task starts in any project. "Resume" to go on.'),
        'dryrun' => L('Deneme modunda: görev başlamıyor, yalnız hangi görevin başlayacağı kaydediliyor.',
            'In trial mode: no task starts, only which task would start is recorded.'),
        'selftest' => L("Flarmony'nin bu bilgisayardaki son testi geçmedi.", "Flarmony's last test on this computer failed."),
        'backup' => L("Flarmony'nin GitHub yedeği son denemede gönderilemedi.", "Flarmony's GitHub backup could not be sent in its last try."),
        _ => [code, if (a.isNotEmpty && a != '-') a].join(' '),
      };

  /// One line of it, for a project's pill and the sidebar.
  String get short => switch (code) {
        'asks' => L('$a soru', '$a questions'),
        'failing' => L('çalışma düşüyor', 'runs fall over'),
        'limit' => L('limit doldu', 'limit used up'),
        'gate' => L('testler geçmedi', 'tests failed'),
        'gatebroken' => L('test komutu çalışmadı', 'the test command did not run'),
        'idle' => L('iş yok', 'no work'),
        'tasksfail' => L('$a görev üst üste yarım', '$a tasks unfinished in a row'),
        'stuck' => L('sıra ilerlemiyor', 'the queue does not move'),
        'heldstuck' => L('sıra duruyor', 'the queue stops'),
        'reviewersilent' => L('reviewer sessiz', 'the reviewer is silent'),
        'secret' => L("commit'te gizli bilgi", 'a secret in a commit'),
        'dryrun' => L('deneme modunda', 'in trial mode'),
        'health' => L('kontrol', 'check'),
        _ => L('uyarı', 'alert'),
      };
}
