// Genel bakış as the Mac app draws it (macapp/Sources/Overview.swift; PLAN-FLUTTER D1b): the title with the new
// tasks' picker, a red card when Flarmony cannot be read, what waits on the owner (one line per project, the owner
// 30 Nov; what belongs to no project written out with its buttons), the week in numbers, Claude's limits with the
// pilot, the projects (overview_projects.dart) and the heavy steps.
import 'package:flutter/material.dart';

import 'first_steps.dart';
import 'limits.dart';
import 'look.dart';
import 'model.dart';
import 'overview_projects.dart';
import 'records.dart';
import 'words.dart';

export 'limits.dart';

class OverviewPage extends StatelessWidget {
  const OverviewPage({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) {
    // no project yet: what to do first, not "all is well" (3.0.144, a friend's first minutes)
    if (model.snap.ok && model.snap.formatVersion > 0 && model.projects.isEmpty) {
      return SingleChildScrollView(
        key: const Key('overview'),
        padding: const EdgeInsets.all(22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PageHeader(L('Başlangıç', 'Getting started'), subtitle: L('Flarmony hazır. Sıra ilk projende.', 'Flarmony is ready. Your first project is next.')),
          const SizedBox(height: 18),
          FirstSteps(model: model),
          const SizedBox(height: 18),
          LimitsCard(model: model),
        ]),
      );
    }
    final parts = <Widget>[
      PageHeader(L('Genel bakış', 'Overview'), subtitle: model.headerLine, trailing: BudgetPicker(model: model)),
      if (!model.snap.ok)
        FlCard(
          key: const Key('read-error'),
          tint: tint(Look.redRgb(context), 0.6),
          child: SelectableText(problemText(model.snap.error), style: TextStyle(color: Look.red(context))),
        ),
      AttentionCard(model: model),
      // the weekly audit has its own page in the sidebar (the owner, 30 Nov: it took too much room here)
      WeekCard(model: model),
      LimitsCard(model: model),
      ProjectsGrid(model: model),
      HeavyStepsCard(model: model),
    ];
    return SingleChildScrollView(
      key: const Key('overview'),
      padding: const EdgeInsets.all(22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < parts.length; i++) ...[if (i > 0) const SizedBox(height: 18), parts[i]],
      ]),
    );
  }
}

/// What a failed read means to the owner: Overview.swift's red card ("Flarmony okunamadı: …"), and what it means when
/// Flarmony is not installed here or WSL cannot run it (3.0.112: the app showed bash's own error).
String problemText(String raw) {
  if (raw.contains('No such file or directory') && raw.contains('flarmony')) {
    return L("Flarmony bu bilgisayarda kurulu değil ya da yarım kalmış. Başlat menüsünden \"Flarmony kurulumu\"nu çalıştır.",
        'Flarmony is not installed on this computer, or only partly. Run "Flarmony setup" from the Start menu.');
  }
  if (raw.contains('cannot run flarmony') || raw.contains('wsl.exe')) {
    return L('Flarmony çalıştırılamadı (WSL). Ayarlar\'da WSL dağıtımına bak ya da kurulumu yeniden çalıştır.\n$raw',
        'Flarmony could not be run (WSL). Look at the WSL distribution in Settings, or run the setup again.\n$raw');
  }
  return L('Flarmony okunamadı: $raw', 'Could not read Flarmony: $raw');
}

/// The week in numbers (flarmony score): what the work delivered, across the projects.
class WeekCard extends StatelessWidget {
  const WeekCard({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) {
    final t = model.score.total;
    final empty = t.tasks + t.asks + t.runs == 0;
    if (empty && !model.scoreFailed) return const SizedBox.shrink();
    final rate = t.acceptRate;
    return FlCard(
      key: const Key('week'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(L('Bu hafta', 'This week'), style: _headline(context)),
          const SizedBox(width: 4),
          InfoButton(
              title: L('Bu hafta', 'This week'),
              text: L(
                  'Son 7 gün, bütün projeler. Biten: raporu "done" diyen görevler / bütün görevler (yarım kalan sayılmaz). Kabul: reviewer\'ın kabul ettiği görevlerin oranı. Geri dönen: reviewer\'ın kabul etmediği ya da geri aldırdığın işler. Çıkan iş: reviewer\'ın kabul ettiği ve ürünün kodunu değiştiren görevler (yalnız belge, spec ya da test değiştiren sayılmaz). Proje başına sayılar proje sayfasında.',
                  'The last 7 days, all projects. Done: tasks whose report says "done" / all tasks (unfinished ones are not counted). Accepted: the share of tasks the reviewer accepted. Came back: work the reviewer did not accept or that you had reverted. Shipped: accepted tasks that changed the product\'s code (only docs, specs or tests do not count). Per-project numbers are on the project\'s page.')),
        ]),
        if (model.scoreFailed)
          Text(
              empty
                  ? L('Bu haftanın sayıları şu an okunamadı; bir sonraki okumada yeniden denenir.', 'This week\'s numbers could not be read now; the next read tries again.')
                  : L('Son okuma olmadı: sayılar bir önceki okumadan.', 'The last read failed: the numbers are from the one before.'),
              key: const Key('week-failed'),
              style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
        if (!empty) const SizedBox(height: 10),
        if (!empty) Row(children: [
          StatTile(value: '${t.done}/${t.tasks}', title: L('Biten', 'Done'), icon: 'checkmark.circle'),
          const SizedBox(width: 10),
          StatTile(value: rate == null ? '–' : L('%$rate', '$rate%'), title: L('Kabul', 'Accepted'), icon: 'checkmark.seal'),
          const SizedBox(width: 10),
          StatTile(
              value: '${t.cameBack}',
              title: L('Geri dönen', 'Came back'),
              icon: 'arrow.uturn.backward',
              help: t.seen7 > 0
                  ? L('7 gün içinde geri dönen: ${t.back7}/${t.seen7} (7–30 gün önce biten görevler; cetvelin ölçüsü)',
                      'Came back within 7 days: ${t.back7}/${t.seen7} (tasks done 7–30 days ago; the ruler\'s measure)')
                  : ''),
          const SizedBox(width: 10),
          StatTile(value: '${t.shipped}', title: L('Çıkan iş', 'Shipped'), icon: 'shippingbox'),
          const SizedBox(width: 10),
          StatTile(value: '${t.asks}', title: L('Soru', 'Questions'), icon: 'questionmark.bubble'),
        ]),
      ]),
    );
  }
}

TextStyle _headline(BuildContext c) => TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(c));

/// "Yeni görevler": start, priority only, hold (320 wide, as on the Mac).
class BudgetPicker extends StatelessWidget {
  const BudgetPicker({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Text(L('Yeni görevler', 'New tasks'), style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
          const SizedBox(width: 4),
          InfoButton(title: L('Yeni görevler', 'New tasks'), text: newTasksInfo),
        ]),
        const SizedBox(height: 3),
        Seg<String>(
          keyPrefix: 'budget',
          width: 320,
          value: model.snap.budget,
          items: [('normal', L('Başlasın', 'Start')), ('tight', L('Yalnız öncelikli', 'Priority only')), ('stop', L('Beklesin', 'Hold'))],
          onPick: model.setBudget,
        ),
      ]);
}

/// The first thing on the screen: what needs the owner, each with what to do; or that nothing does.
class AttentionCard extends StatelessWidget {
  const AttentionCard({super.key, required this.model});

  final Model model;

  static const askCodes = {'asks', 'asksheld'};

  @override
  Widget build(BuildContext context) {
    final items = model.allAttention;
    final needed = items.where((i) => i.rank <= 2).length;
    if (items.isEmpty) {
      return FlCard(
        key: const Key('attention'),
        tint: tint(Look.greenRgb(context), 0.35),
        child: Row(children: [
          const ToneIcon(icon: 'checkmark', tone: Tone.good, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(L('Her şey yolunda, senden bir şey beklenmiyor.', 'All is well, nothing is waiting on you.'), style: _headline(context)),
              const SizedBox(height: 2),
              Text(model.calmLine, style: TextStyle(color: Look.secondary(context))),
            ]),
          ),
        ]),
      );
    }
    // the owner, 30 Nov: what belongs to a project is in that project's page; here one line says where, and only
    // what belongs to no project (the limits, the dispatch, a stop) is written out with its buttons
    final system = items.where((i) => i.project.isEmpty && !askCodes.contains(i.code)).toList();
    final per = perProject(items);
    final rows = <Widget>[
      Row(children: [
        Flexible(
          child: Text(
              needed == 0
                  ? L('Bilgi', 'Info')
                  : (needed == 1 ? L('Senden beklenen 1 şey var', '1 thing is waiting on you') : L('Senden beklenen $needed şey var', '$needed things are waiting on you')),
              style: _headline(context)),
        ),
        const SizedBox(width: 6),
        InfoButton(title: L('Senden beklenenler', 'Waiting on you'), text: attentionInfo),
      ]),
      if (per.isNotEmpty) ProjectWaitLine(model: model, per: per),
      for (final item in system) ...[
        if (item != system.first || per.isNotEmpty) const Hairline(),
        AttentionRow(model: model, item: item),
      ],
    ];
    return FlCard(
      key: const Key('attention'),
      tint: needed > 0 ? toneAt(context, items.first.tone, 0.55) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 12), rows[i]],
      ]),
    );
  }

  /// Each project with what waits there (its open questions and its alerts), the most urgent first.
  List<ProjectWait> perProject(List<AttentionItem> items) {
    final w = <String, ProjectWait>{};
    for (final a in model.asks.where((a) => a.state == 'open' && !a.held)) {
      (w[a.project] ??= ProjectWait(a.project)).asks += 1;
    }
    for (final a in model.asks.where((a) => a.held)) {
      (w[a.project] ??= ProjectWait(a.project)).later += 1;
    }
    for (final i in items.where((i) => i.project.isNotEmpty && !askCodes.contains(i.code))) {
      final p = w[i.project] ??= ProjectWait(i.project);
      p.alerts += 1;
      p.texts.add(i.text);
      if (i.rank < p.rank) p.rank = i.rank;
    }
    final out = w.values.where((p) => p.asks + p.alerts + p.later > 0).toList();
    out.sort((x, y) {
      if (x.rank != y.rank) return x.rank.compareTo(y.rank);
      final nx = x.asks + x.alerts, ny = y.asks + y.alerts;
      if (nx != ny) return ny.compareTo(nx);
      return x.project.compareTo(y.project);
    });
    return out;
  }
}

class ProjectWait {
  ProjectWait(this.project);

  final String project;
  int asks = 0, alerts = 0, later = 0;
  int rank = 3;

  /// Its alerts in words (3.0.127, the owner 28 Dec: "1 uyarı" and no word of what): the pill shows them on hover, its
  /// page writes them out with their buttons (project_alerts.dart).
  final List<String> texts = [];

  String get label {
    final parts = <String>[];
    if (asks > 0) parts.add(asks == 1 ? L('1 soru', '1 question') : L('$asks soru', '$asks questions'));
    if (alerts > 0) parts.add(alerts == 1 ? L('1 uyarı', '1 alert') : L('$alerts uyarı', '$alerts alerts'));
    if (later > 0) parts.add(L('$later sonra', '$later later'));
    return parts.join(', ');
  }
}

/// One line: each project and what waits there; a click opens that project's page (its questions when only questions
/// wait there), where its alerts are written out; on hover the pill says them too.
class ProjectWaitLine extends StatelessWidget {
  const ProjectWaitLine({super.key, required this.model, required this.per});

  final Model model;
  final List<ProjectWait> per;

  @override
  Widget build(BuildContext context) => Wrap(key: const Key('wait-lines'), spacing: 8, runSpacing: 8, children: [
        for (final w in per)
          Tooltip(
            key: Key('wait-tip-${w.project}'),
            message: [L('${shownName(w.project)} sayfasını aç', "Open ${shownName(w.project)}'s page"), for (final t in w.texts) '• $t'].join('\n'),
            child: InkWell(
              key: Key('wait-${w.project}'),
              borderRadius: kPillRadius,
              onTap: () => w.alerts == 0 && w.asks > 0 ? model.openAsks(w.project) : model.openProject(w.project),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: Look.primaryAt(context, 0.09 * 0.35), borderRadius: kPillRadius),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Dot(model.quotaColor(w.project), size: 7),
                  const SizedBox(width: 5),
                  Text(shownName(w.project), style: TextStyle(fontSize: Fonts.callout, fontWeight: FontWeight.w600, color: Look.text(context))),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(w.label, style: TextStyle(fontSize: Fonts.callout, color: w.rank <= 1 ? Look.orange(context) : Look.secondary(context))),
                  ),
                ]),
              ),
            ),
          ),
      ]);
}

class AttentionRow extends StatelessWidget {
  const AttentionRow({super.key, required this.model, required this.item});

  final Model model;
  final AttentionItem item;

  @override
  Widget build(BuildContext context) => Row(key: Key('att-${item.id}'), children: [
        ToneIcon(icon: item.icon, tone: item.tone),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (item.project.isNotEmpty) ...[
              Text(shownName(item.project), style: TextStyle(fontSize: Fonts.caption, fontWeight: FontWeight.w600, color: model.quotaColor(item.project))),
              const SizedBox(height: 2),
            ],
            Text(item.code == 'pilot' ? model.snap.pilot.line : item.text, style: TextStyle(color: Look.text(context))),
          ]),
        ),
        const SizedBox(width: 12),
        AttentionActions(model: model, item: item),
      ]);
}

/// The buttons of what waits on the owner, by its code (Overview.swift AttentionActions).
class AttentionActions extends StatelessWidget {
  const AttentionActions({super.key, required this.model, required this.item});

  final Model model;
  final AttentionItem item;

  List<Widget> _buttons() {
    final p = item.project;
    MacButton b(String label, VoidCallback onPressed, {bool prominent = false, String? help}) =>
        MacButton(label, key: Key('act-${item.code}-$label'), onPressed: onPressed, style: prominent ? MacStyle.prominent : MacStyle.bordered, help: help);
    switch (item.code) {
      case 'asks':
        return [b(L('Sorulara git', 'Go to the questions'), () => model.openAsks(), prominent: true)];
      case 'failing':
        return [b(L('Kaydı aç', 'Open the log'), () => model.openRunLog(p)), b(L('Yeniden dene', 'Try again'), () => model.runNow(p), prominent: true)];
      case 'nosession':
        return [
          b(L('Arka planda çalıştır', 'Run in the background'), () => model.setMode(p, 'headless')),
          b(L('Oturumu başlat', 'Start the session'), () => model.startExecutor(p), prominent: true),
        ];
      case 'notick':
        return [b(L('Oturumu yenile', 'Restart the session'), () => model.restartSession(p), prominent: true)];
      case 'limit':
        return [
          b(L('Şimdi dene', 'Try now'), model.clearLimit,
              help: L('Limit erken açıldıysa beklemeden devam eder; doluysa bir sonraki çalışma yeniden kaydeder.',
                  'If the limit opened early it goes on without waiting; if it is used up the next run records it again.')),
        ];
      case 'dispatch':
        return [b(item.a == 'missing' ? L('Kur', 'Install') : L('Yeniden kur', 'Reinstall'), model.installDispatcher, prominent: true)];
      case 'budget':
        return [b(L('Hepsi başlasın', 'Let all start'), () => model.setBudget('normal'))];
      case 'quota5':
      case 'quota7':
        return [if (model.snap.budget == 'normal') b(L('Yalnız öncelikli', 'Priority only'), () => model.setBudget('tight'))];
      case 'quotaerr':
        return [b(L('Yeniden oku', 'Read again'), model.refreshQuota)];
      case 'resident':
        return [b(L('Projeyi aç', 'Open the project'), () => model.openProject(p))];
      case 'secret':
        return [b(L('Soruya git', 'Go to the question'), () => model.openAsks(p.isEmpty ? null : p), prominent: true)];
      case 'gate':
        return [b(L('Çıktıyı aç', 'Open the output'), () => model.openGateReport(p)), b(L("Reviewer'a yaz", 'Write to the reviewer'), () => model.openProject(p))];
      case 'gatebroken':
        return [b(L('Testleri aç', 'Open the tests'), () => model.openProject(p))];
      case 'pilot':
        return [
          if (model.snap.pilot.why == 'reserve')
            b(L('Pilotu kapat', 'Turn the pilot off'), () => model.setPilot(false),
                help: L('Yeni görevler limit dolana kadar başlar; senin payın kalmaz. Limit kartındaki Pilot ayarlarından yeniden aç.',
                    'New tasks start until the limit is used up; no share is kept for you. Turn it on again in the Pilot settings on the limit card.')),
        ];
      case 'health':
        return [if (item.a == 'quota') b(L('Yeniden oku', 'Read again'), model.refreshQuota)];
      case 'idle':
        return [b(L("Reviewer'a yaz", 'Write to the reviewer'), () => model.openProject(p)), b(L('Kapat', 'Close'), () => model.setMode(p, 'off'))];
      case 'offreviewer':
        return [b(L("Claude'u aç", 'Open Claude'), model.openClaude)];
      case 'reviewersilent':   // 3.0.127: one on this machine is Flarmony's own to start
        return [item.b == 'local' ? b(L("Reviewer'ı başlat", 'Start the reviewer'), () => model.fireReviewer(p)) : b(L("Claude'u aç", 'Open Claude'), model.openClaude)];
      case 'tasksfail':
        return [b(L('Projeyi aç', 'Open the project'), () => model.openProject(p))];
      case 'stuck':
      case 'heldstuck':
        return [b(L('Şimdi başlat', 'Start now'), () => model.runNow(p), prominent: true)];
      case 'halt':
        return [b(L('Devam et', 'Resume'), model.resume, prominent: true)];
      case 'dryrun':
        return [b(L('Deneme modunu kapat', 'Turn trial mode off'), () => model.setDryRun(p, false))];
      default:
        return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _buttons();
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < list.length; i++) ...[if (i > 0) const SizedBox(width: 8), list[i]],
    ]);
  }
}
