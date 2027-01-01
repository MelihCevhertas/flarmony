// The words of the limits, the pilot and the first steps (3.0.144): they name the AI tool that does the work here.
import 'clock.dart';
import 'data.dart';
import 'words.dart';

/// The tool whose limits are spoken of, by its short name: Claude, Codex.
String toolName(String tool) => tool == 'codex' ? 'Codex' : 'Claude';

String limitsTitle(String tool) => switch (tool) {
      'codex' => L('Codex limitleri', 'Codex limits'),
      'none' => L('Limitler', 'Limits'),
      _ => L('Claude limitleri', 'Claude limits'),
    };

/// When the numbers were read, at the card's right; why not when they never were.
String limitsReadLine(QuotaInfo q) {
  final ok = q.okAt;
  if (ok == null) return '';
  final ago = L('${fmtDur(nowEpoch() - ok)} önce okundu', 'read ${fmtDur(nowEpoch() - ok)} ago');
  return q.failed ? ago + L(' · son okuma olmadı', ' · the last read failed') : ago;
}

String codexErrorText(String e) => e == 'never'
    ? L('Henüz okunmadı; birkaç dakika içinde okunur.', 'Not read yet; it is read within a few minutes.')
    : L("Codex limitini söylemedi. Codex'e giriş yapılmış mı bak; Flarmony yarım saat içinde yeniden sorar.",
        'Codex did not say its limits. Check that Codex is logged in; Flarmony asks again within half an hour.');

/// Codex's limits in one line, under Claude's card where Codex only helps.
String codexSideLine(QuotaInfo q) {
  final parts = <String>[];
  for (final (key, tr, en) in const [('five_hour', '5 saatlik', '5-hour'), ('seven_day', 'haftalık', 'weekly')]) {
    final w = q.windows[key];
    if (w != null) parts.add(L('$tr %${pctText(q.openUsed(key))}', '$en ${pctText(q.openUsed(key))}%'));
  }
  final ok = q.okAt;
  if (ok != null) parts.add(L('${fmtDur(nowEpoch() - ok)} önce okundu', 'read ${fmtDur(nowEpoch() - ok)} ago'));
  return 'Codex: ${parts.join(' · ')}';
}

String get codexLimitsInfo => L('''
Yüzdeleri Codex'in kendisi söyler: Flarmony 15 dakikada bir Codex'e limitinden ne kadar kullanıldığını sorar. Sormak limitten bir şey harcamaz.

Aynı limit ChatGPT uygulamasındaki Codex işlerin için de geçerli: burada harcanan, orada da düşer.''', '''
Codex itself says these percentages: every 15 minutes Flarmony asks Codex how much of its limits is used. Asking uses nothing up.

The same limits hold for your own Codex work in the ChatGPT app: what is spent here comes off there too.''').trim();

String pilotInfoFor(String tool) => L('''
Pilot, ${toolName(tool)} limitlerine bakıp yeni görevleri kendiliğinden ayarlar; sen bir şey yapmazsın.

5 saatlik limit: gündüz son %20'si, gece son %5'i senin kendi ${toolName(tool)} kullanımın için ayrılır. Limit o noktaya yaklaşınca aynı anda tek görev çalışır, gelince yeni görev başlamaz. Pencere sıfırlanınca kendiliğinden devam eder. Süren görevler kesilmez.

Haftalık plan (açıkken): haftalık limit sıfırlanmaya kadar düzenli harcanır. Planın önündeyse yavaşlar, gerisindeyse bir görev fazla çalıştırır.

"Yeni görevler" ayarın hep geçerli; pilot yalnız daha sıkı olduğunda devreye girer. Her kararı Olaylar'a yazılır.''', '''
The pilot watches the ${toolName(tool)} limits and sets the pace of new tasks by itself; you do nothing.

5-hour limit: the last 20% by day and the last 5% at night are kept for your own ${toolName(tool)} use. When the limit gets near that point one task runs at a time; when it reaches it no new task starts. It goes on by itself when the window resets. Running tasks are not cut off.

Weekly plan (when on): the weekly limit is spent evenly until it resets. Ahead of the plan it slows down; behind it, it runs one task more.

Your "New tasks" setting always holds; the pilot steps in only when it is stricter. Each of its decisions is written to Events.''').trim();

// ---- the first steps and the prompt for a chat

/// An answer with its stamp; where nobody gave a name, flarmony signs "Owner": that is you (3.0.144).
String answerShown(String answer) => answer.replaceFirst('(Owner, ', L('(sen, ', '(you, '));

/// Where a chat with the tool is opened on this machine.
String chatPlace(String tool) => tool == 'codex'
    ? L("ChatGPT uygulamasındaki Codex'te", 'in Codex, in the ChatGPT app')
    : L('Claude uygulamasının Code sekmesinde', "in the Claude app's Code tab");

/// What to do with the copied text; the project's folder, when there is one, is what the chat is opened in.
String chatHow(String tool, {String folder = ''}) => folder.isEmpty
    ? L('Metni kopyala, ${chatPlace(tool)} yeni bir sohbet aç ve yapıştır. Sana tek tek sorar, projeyi Flarmony\'ye kendisi ekler.',
        'Copy the text, open a new chat ${chatPlace(tool)} and paste it. It asks you step by step and adds the project to Flarmony itself.')
    : L("Metni kopyala, ${chatPlace(tool)} $folder klasörüyle yeni bir sohbet aç ve yapıştır. Soruları seninle tek tek konuşur, cevaplarını Flarmony'ye kaydeder.",
        'Copy the text, open a new chat ${chatPlace(tool)} with the folder $folder and paste it. It goes through the questions with you and records your answers in Flarmony.');

/// A folder macOS keeps from background jobs: ~/Documents, ~/Desktop, ~/Downloads, iCloud Drive, another disk.
bool macGuardedFolder(String path, String home) {
  final p = path.startsWith('~/') ? '$home/${path.substring(2)}' : path;
  if (p.startsWith('/Volumes/')) return true;
  return home.isNotEmpty && ['Documents', 'Desktop', 'Downloads', 'Library/Mobile Documents'].any((d) => p == '$home/$d' || p.startsWith('$home/$d/'));
}

String get guardedFolderNote => L(
    'macOS bu klasörü arka plandaki işlere kapatır. Flarmony açıkken proje çalışır, Flarmony kapalıyken bekler. Ev klasöründe bir yer daha iyi.',
    'macOS keeps this folder from background jobs. The project works while Flarmony is open and waits while it is closed. A place in your home folder is better.');

String get refusedText => L(
    "macOS bu klasörü arka plandaki işlere kapatıyor. Flarmony açıkken iş sürer; Flarmony'yi kapatırsan bu proje bekler. Kalıcı çözüm: projeyi Belgeler, Masaüstü ve İndirilenler dışında, ev klasöründe tut.",
    'macOS keeps this folder from background jobs. The work goes on while Flarmony is open; if you quit Flarmony, this project waits. For good: keep the project in your home folder, outside Documents, Desktop and Downloads.');
