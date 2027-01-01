// What the app does for the owner beyond one command (3.0.144): the language of the questions follows the app's, the work
// of a project macOS keeps from the background job, Claude's limits turned on, the prompt for a chat.
import 'model.dart';
import 'words.dart';

extension ModelOwner on Model {
  /// The questions, the replies and the summaries in the language picked in the app (flarmony language).
  Future<void> sendLanguage(String lang) async {
    final r = await cli.run(['language', lang]);
    prefs.langSent = lang;
    if (r.code != 0) {
      notify(L('Uygulamanın dili değişti, soruların dili değişmedi: ', "The app's language changed, the questions' did not: ") + r.out.trim().replaceAll('flarmony: ', ''), error: true);
      return;
    }
    await refresh();
  }

  /// A language picked before 3.0.144 was the app's alone (a friend's Mac: the app in Turkish, the questions in English):
  /// sent once.
  void syncLanguage() {
    final lang = prefs.lang;
    if (lang == null || prefs.langSent == lang || snap.ownerLang.isEmpty || !snap.ok) return;
    if (Lang.code(snap.ownerLang) == lang) {
      prefs.langSent = lang;
      return;
    }
    prefs.langSent = lang; // once, whatever comes of it
    sendLanguage(lang);
  }

  /// The dispatch, run by the app every two minutes for the projects the background job may not read: macOS lets the app
  /// in, and what the app starts.
  Future<void> helpRefused(DateTime now) async {
    if (snap.refused.isEmpty || helping || now.difference(lastHelp) < const Duration(seconds: 120)) return;
    helping = true;
    lastHelp = now;
    try {
      await cli.run(['dispatch', '--app']);
    } finally {
      helping = false;
    }
  }

  /// "Limitleri göster": Flarmony reads Claude's limits from now on.
  Future<void> readClaudeLimits() async {
    await act(['quota', 'on'], success: L('Claude limitleri okunuyor.', "Claude's limits are being read."));
    await readQuota();
  }

  /// The tool a chat is opened with: the one that does the project's work, else the one new projects start on (the only one
  /// found here, when there is one).
  String chatTool([String project = '']) {
    final a = project.isEmpty ? '' : (snap.projSet[project]?.agent ?? '');
    if (a == 'codex' || a == 'claude') return a;
    final here = [for (final m in snap.motors) if (m.installed && (m.name == 'claude' || m.name == 'codex')) m.name];
    return here.length == 1 ? here.single : (quota.tool == 'codex' ? 'codex' : 'claude');
  }

  /// The prompt for a chat, onto the clipboard; [project] empty: a new project from the start.
  Future<void> copyChatPrompt([String project = '']) async {
    final r = await cli.run(['project', 'prompt', if (project.isNotEmpty) project]);
    if (r.code != 0 || r.out.trim().isEmpty) {
      notify(L('Metin okunamadı: ', 'Could not read the text: ') + r.out.trim(), error: true);
      return;
    }
    await host.copy(r.out.trim());
    notify(L('Kopyalandı. Şimdi ${chatPlace(chatTool(project))} yeni bir sohbete yapıştır.', 'Copied. Now paste it into a new chat ${chatPlace(chatTool(project))}.'));
  }
}
