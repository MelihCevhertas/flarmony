// A project's Settings tab as the Mac app draws it (ProjectScreen.swift settingsPage, Roles.swift ProjectRoleRows,
// Audit.swift ProjectAuditorRows and ProjectAppraiseRows; PLAN-FLUTTER D1c): which AI tool does what, its auditor and
// share, its limits, its Codex score, its record, its setup files, and taking it out of Flarmony.
import 'package:flutter/material.dart';

import 'look.dart';
import 'model.dart';
import 'records.dart';
import 'words.dart';

String get limitsInfo => L(
    'Günlük sınır: bu proje bir günde en çok bu kadar görev başlatır. Çalışma saatleri: görevler yalnız bu saatler arasında başlar (başlamış görev bitene kadar sürer). Deneme modu: görevler başlamaz; Flarmony yalnız hangi görevin başlayacağını kaydeder (yeni bir projeyi denemek için).',
    'Daily limit: the project starts at most this many tasks a day. Working hours: tasks start only between these hours (a started task runs to its end). Trial mode: tasks do not start; Flarmony only records which task would start (to try a new project).');

/// A card's label with its ⓘ (ProjectScreen.swift `titled`).
Widget titled(BuildContext context, String title, {String? info}) => Row(mainAxisSize: MainAxisSize.min, children: [
      Text(title, style: TextStyle(fontSize: Fonts.body, color: Look.text(context))),
      if (info != null) ...[const SizedBox(width: 4), InfoButton(title: title, text: info)],
    ]);

Widget _caption(BuildContext context, String text, {bool orange = false}) =>
    Text(text, style: TextStyle(fontSize: Fonts.caption, color: orange ? Look.orange(context) : Look.secondary(context)));

class ProjectSettingsPage extends StatelessWidget {
  const ProjectSettingsPage({super.key, required this.model, required this.project, required this.onRemove});

  final Model model;
  final ProjectItem project;
  final VoidCallback onRemove;

  static String dash(String s) => s.isEmpty || s == '-' ? '–' : s;

  @override
  Widget build(BuildContext context) {
    final p = project;
    final prio = p.prio == '1' ? L('1 · öncelikli', '1 · priority') : (p.prio == '3' ? L('3 · düşük', '3 · low') : L('${p.prio} · normal', '${p.prio} · normal'));
    return ColumnsPage(
      left: [
        Panel(L('Yapay zekâ araçları', 'AI tools'), info: motorsInfo, children: [ProjectRoleRows(model: model, project: p.name)]),
        Panel(L('Denetim', 'Audit'), info: spotCheckInfo, children: [ProjectAuditorRows(model: model, project: p.name)]),
        Panel(L('Sınırlar', 'Limits'), info: limitsInfo, children: limitRows(context)),
        Panel(L('Codex puanı', 'Codex score'), info: projAppraiseInfo, children: [ProjectAppraiseRows(model: model, project: p.name)]),
      ],
      right: [
        Panel(L('Kayıt', 'Record'), children: [
          ProjectTitleRow(key: ValueKey('title-row-${p.name}'), model: model, project: p),
          LabeledRow(labelWidget: titled(context, L('Öncelik', 'Priority'), info: prioInfo), value: prio),
          LabeledRow(label: L('Klasör', 'Folder'), value: p.path),
          LabeledRow(label: L('Rapor klasörü', 'Reports folder'), value: p.reports),
          LabeledRow(label: L('Emülatör / simülatör', 'Emulator / simulator'), value: '${dash(p.emulator)} / ${dash(p.simulator)}'),
          LabeledRow(label: L('Portlar', 'Ports'), value: dash(p.ports)),
          LabeledRow(label: L('Not', 'Note'), value: dash(p.note)),
          Align(alignment: Alignment.centerLeft, child: MacButton(L('Klasörü aç', 'Open the folder'), key: const Key('record-folder'), onPressed: () => model.reveal(p.path))),
        ]),
        Panel(L('Kurulum dosyaları', 'Setup files'), children: [
          _caption(
              context,
              L("~/flarmony/rollout/${p.name}/ altında: CLAUDE.md bölümü ve katılım prompt'u. Reviewer'ın prompt'u orada değil: bu Mac'te çalışan reviewer onu her turda şablondan yazar.",
                  "Under ~/flarmony/rollout/${p.name}/: the CLAUDE.md section and the join prompt. The reviewer's prompt is not there: the reviewer on this Mac writes it from the template in every run.")),
          Wrap(spacing: 8, runSpacing: 8, children: [
            MacButton(L('CLAUDE.md bölümünü kopyala', 'Copy the CLAUDE.md section'),
                key: const Key('files-section'), onPressed: () => model.copyProjectFile(p.name, 'CLAUDE_section.md')),
            MacButton(L("Katılım prompt'unu kopyala", 'Copy the join prompt'), key: const Key('files-join'), onPressed: () => model.copyProjectFile(p.name, 'prompt_join.md')),
            MacButton(L('Dosyaları yeniden üret', 'Make the files again'), key: const Key('files-again'), onPressed: () => model.regenerateFiles(p.name)),
            MacButton(L('Klasörde göster', 'Show in the folder'), key: const Key('files-show'), onPressed: () => model.reveal(model.filesDir(p.name))),
          ]),
        ]),
      ],
      below: [
        Align(
          alignment: Alignment.centerLeft,
          child: MacButton(L("Projeyi Flarmony'den kaldır…", 'Remove the project from Flarmony…'), key: Key('remove-${p.name}'), destructive: true, onPressed: onRemove),
        ),
      ],
    );
  }

  List<Widget> limitRows(BuildContext context) {
    final name = project.name;
    final ps = model.snap.projSet[name] ?? const ProjSet();
    String hour(int h) => '${h.toString().padLeft(2, '0')}:00';
    return [
      PickerRow<int>(
        title: L('Günlük görev sınırı', 'Daily task limit'),
        popKey: Key('cap-$name'),
        value: ps.cap ?? 0,
        items: [(0, L('Sınır yok', 'No limit')), for (final n in const [1, 2, 3, 5, 8, 12, 20]) (n, L('Günde $n', '$n a day'))],
        onChanged: (v) => model.setCap(name, v == 0 ? null : v),
      ),
      ToggleRow(
        label: L('Yalnız belli saatlerde başlasın', 'Start only at certain hours'),
        switchKey: Key('hours-$name'),
        value: ps.hours.isNotEmpty,
        onChanged: (on) => on ? model.setHours(name, 9, 18) : model.setHours(name, null, null),
      ),
      if (ps.hours.isNotEmpty)
        Row(children: [
          const Spacer(),
          Text(L('Başlangıç', 'Start'), style: TextStyle(fontSize: Fonts.body, color: Look.text(context))),
          const SizedBox(width: 6),
          PopUp<int>(
            key: Key('hours-from-$name'),
            value: ps.hoursFrom ?? 9,
            items: [for (var h = 0; h < 24; h++) (h, hour(h))],
            onChanged: (v) => model.setHours(name, v, ps.hoursTo ?? 18),
          ),
          const SizedBox(width: 12),
          Text(L('Bitiş', 'End'), style: TextStyle(fontSize: Fonts.body, color: Look.text(context))),
          const SizedBox(width: 6),
          PopUp<int>(
            key: Key('hours-to-$name'),
            value: ps.hoursTo ?? 18,
            items: [for (var h = 1; h < 25; h++) (h, hour(h))],
            onChanged: (v) => model.setHours(name, ps.hoursFrom ?? 9, v),
          ),
        ]),
      ToggleRow(
        label: L('Deneme modu (görev başlatma, yalnız kaydet)', 'Trial mode (do not start tasks, only record)'),
        switchKey: Key('dryrun-$name'),
        value: ps.dryRun,
        onChanged: (on) => model.setDryRun(name, on),
      ),
    ];
  }
}

/// The name the app shows for the project, as its owner writes it (3.0.145); empty: its id, which files and commands keep.
class ProjectTitleRow extends StatefulWidget {
  const ProjectTitleRow({super.key, required this.model, required this.project});

  final Model model;
  final ProjectItem project;

  @override
  State<ProjectTitleRow> createState() => _ProjectTitleRowState();
}

class _ProjectTitleRowState extends State<ProjectTitleRow> {
  static String shownBy(ProjectItem p) => p.title.isEmpty ? p.name : p.title;

  late final TextEditingController text = TextEditingController(text: shownBy(widget.project));

  @override
  void didUpdateWidget(ProjectTitleRow old) {
    super.didUpdateWidget(old);
    final was = shownBy(old.project), now = shownBy(widget.project);
    if (was != now && text.text.trim() == was) text.text = now; // changed elsewhere, and nothing else typed here
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  void _save() {
    final t = text.text.trim(), id = widget.project.name;
    if (t.isEmpty) text.text = id;
    widget.model.setTitle(id, t == id ? '' : t);
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.project.name;
    final typed = text.text.trim();
    final changed = (typed.isEmpty ? id : typed) != shownBy(widget.project);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Text(L('Görünen ad', 'Shown name'), style: TextStyle(fontSize: Fonts.body, color: Look.text(context))),
        const SizedBox(width: 12),
        Expanded(
          child: MacField(key: Key('title-$id'), controller: text, hint: id, onChanged: (_) => setState(() {}), onSubmitted: (_) => changed ? _save() : null),
        ),
        const SizedBox(width: 8),
        MacButton(L('Kaydet', 'Save'), key: Key('title-save-$id'), onPressed: changed ? _save : null),
      ]),
      if (shownBy(widget.project) != id) ...[
        const SizedBox(height: 4),
        _caption(context, L('Klasörde ve komutlarda adı: $id', 'Its name in folders and commands: $id')),
      ],
    ]);
  }
}

/// A project's AI tools on its Settings tab (3.0.99): who does its tasks, where and on what its reviewer runs, who gives
/// a second opinion on its risky tasks. Its auditor is in the audit panel below (ProjectAuditorRows).
class ProjectRoleRows extends StatelessWidget {
  const ProjectRoleRows({super.key, required this.model, required this.project});

  final Model model;
  final String project;

  /// The tools found here that can take the role, and the one set now even if it is not found any more.
  List<String> offered(String role, String current) {
    final l = [for (final m in model.snap.motors) if (m.can(role) && (m.installed || m.name == current)) m.name];
    if (l.isEmpty && role != 'second-opinion') l.add('claude'); // a snapshot without its motors yet
    if (current != 'off' && current.isNotEmpty && !l.contains(current)) l.add(current);
    return l;
  }

  MotorInfo? motor(String name) {
    for (final m in model.snap.motors) {
      if (m.name == name) return m;
    }
    return null;
  }

  /// A tool with no check before a step asks first; the others are set at once.
  Future<void> choose(BuildContext context, String role, String m, String current) async {
    if (m == current) return;
    final info = motor(m);
    if (info != null && !info.guarded && m != 'agy') {
      final label = motorLabel(m);
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(
              role == 'executor' ? L('${shownName(project)} görevlerini $label yapsın mı?', "Let $label do ${shownName(project)}'s tasks?") : L("${shownName(project)} reviewer'ını $label yapsın mı?", 'Let $label review ${shownName(project)}?'),
              style: const TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600)),
          content: Text(
              L("Flarmony $label aracının adımlarını önceden kontrol edemez: korunan dosyalar (migration'lar, dışa aktarılmış veriler gibi) bir adımdan önce durdurulmaz. Onu bu projeye ve Flarmony'nin durum klasörüne yalnız kendi sandbox'ı sınırlar. Bu projenin klasöründe production verisi varsa seçme.",
                  "Flarmony cannot check $label's steps before they run: protected files (migrations, exported data and the like) are not stopped before a step. Only its own sandbox keeps it to this project and Flarmony's state folder. Do not choose it if this project's folder holds production data."),
              style: const TextStyle(fontSize: Fonts.body)),
          actions: [
            MacButton(L('Vazgeç', 'Cancel'), key: const Key('role-cancel'), onPressed: () => Navigator.pop(c, false)),
            MacButton(L('$label olsun', 'Use $label'), key: const Key('role-confirm'), onPressed: () => Navigator.pop(c, true)),
          ],
        ),
      );
      if (ok != true) return;
    }
    if (role == 'executor') {
      await model.setAgent(project, m);
    } else {
      await model.setReviewerMotor(project, m);
    }
  }

  /// One line under a choice: what it leaves out, or what keeps it from working.
  (String, bool)? noteText(String m, String role) {
    if (m == 'off' || m.isEmpty) return null;
    final info = motor(m);
    final label = motorLabel(m);
    if (info != null && !info.installed) return (L('$label bu Mac\'te bulunamadı: bu iş başlamaz.', '$label is not found on this Mac: this work does not start.'), true);
    if (info != null && info.login == 'out') return (L('$label giriş yapılmamış: bu iş başlamaz.', '$label is not logged in: this work does not start.'), true);
    if (m == 'agy' && role != 'second-opinion' && model.snap.agyState != 'ready') {
      return (
        L("Flarmony'nin Antigravity kontrolü bu sürümde doğrulanmadı: görev başlamaz (flarmony _agy-probe --again).",
            "Flarmony's check of the Antigravity CLI is not proven on this version: no task starts (flarmony _agy-probe --again)."),
        true
      );
    }
    if (m == 'agy' && role == 'second-opinion' && model.snap.agyState != 'ready') {
      return (
        L("Flarmony'nin Antigravity kontrolü bu sürümde doğrulanmadı: ikinci görüş başlamaz (flarmony _agy-probe --again).",
            "Flarmony's check of the Antigravity CLI is not proven on this version: no second opinion starts (flarmony _agy-probe --again)."),
        true
      );
    }
    if (role == 'second-opinion') {
      return m == 'codex'
          ? (L('Codex değişikliklere projenin klasöründe salt okunur bakar (git ile); hiçbir şeyi değiştiremez.', "Codex looks at the changes read-only in the project's folder (with git); it cannot change anything."), false)
          : (L("$label görevin prompt'unu, commit'lerini ve farkını metin olarak alır; hiçbir aracı yok, hiçbir şeyi değiştiremez.", "$label gets the task's prompt, commits and diff as text; it has no tool and cannot change anything."), false);
    }
    if (info != null && !info.guarded && m != 'agy') {
      return (
        L("Flarmony $label aracının adımlarını önceden kontrol edemez: korunan dosyalar bir adımdan önce durdurulmaz; onu yalnız kendi sandbox'ı bu projeye ve Flarmony'nin durum klasörüne sınırlar.",
            "Flarmony cannot check $label's steps before they run: protected files are not stopped before a step; only its own sandbox keeps it to this project and Flarmony's state folder."),
        true
      );
    }
    return null;
  }

  List<Widget> _note(BuildContext context, String m, String role) {
    final t = noteText(m, role);
    return t == null ? const [] : [_caption(context, t.$1, orange: t.$2)];
  }

  @override
  Widget build(BuildContext context) {
    final ps = model.snap.projSet[project] ?? const ProjSet();
    final rows = <Widget>[
      PickerRow<String>(
        title: L('Görevleri yapan', 'Does the tasks'),
        popKey: Key('executor-$project'),
        value: ps.agent,
        items: [for (final m in offered('executor', ps.agent)) (m, motorLabel(m))],
        onChanged: (v) => choose(context, 'executor', v, ps.agent),
      ),
      ..._note(context, ps.agent, 'executor'),
      // 3.0.133 (the owner, 30 Dec 2026: "we choose a model for the auditor, why not for who does the task"); the
      // Antigravity CLI runs on its own default model
      if (ps.agent == 'claude' || ps.agent == 'codex') ...[
        ModelBox(
          model: model,
          project: project,
          role: 'executor',
          tool: ps.agent,
          value: ps.agentModel,
          hint: ps.agent == 'claude'
              ? L('Model: varsayılan (reviewer işe göre seçer)', 'Model: the default (the reviewer picks by the job)')
              : L('Model: varsayılan (${motorLabel(ps.agent)} kendi modeliyle)', "Model: the default (${motorLabel(ps.agent)}'s own)"),
          onSave: (m) => model.setAgentModel(project, m),
        ),
        _caption(context, agentModelNote(ps, interactive: model.snap.mode(project) == 'interactive')),
      ],
      PickerRow<String>(
        title: L('Reviewer nerede çalışır', 'Where the reviewer runs'),
        popKey: Key('runner-$project'),
        value: ps.runner,
        items: [('cloud', L("Claude'un bulutu", "Claude's cloud")), ('local', L('Bu Mac', 'This Mac'))],
        onChanged: (v) => model.setRunner(project, v),
      ),
      if (ps.runner == 'local') ...[
        PickerRow<String>(
          title: L("Reviewer'ı yapan", 'Reviews it'),
          popKey: Key('reviewer-$project'),
          value: ps.reviewer,
          items: [for (final m in offered('reviewer', ps.reviewer)) (m, motorLabel(m))],
          onChanged: (v) => choose(context, 'reviewer', v, ps.reviewer),
        ),
        // the same tool for both: its warning is above already (3.0.144)
        if (ps.reviewer != ps.agent) ..._note(context, ps.reviewer, 'reviewer'),
        _caption(
            context,
            L('Reviewer her reviewer saatinde bu Mac\'te başlar. Buluttaki zamanlanmış görev çalışırsa hiçbir şey yapmadan biter. Mac uyurken reviewer çalışmaz.',
                'The reviewer starts on this Mac at every reviewer hour. If the scheduled task in the cloud runs, it ends without doing anything. The reviewer does not run while the Mac sleeps.')),
      ] else
        _caption(
            context,
            L('Reviewer bulutta çalışırken onu Claude yapar. Başka bir araç seçmek için reviewer bu Mac\'te çalışmalı.',
                'While the reviewer runs in the cloud, Claude does it. To choose another tool, the reviewer has to run on this Mac.')),
      PickerRow<String>(
        title: L('Riskli görevlerde ikinci görüş', 'Second opinion on risky tasks'),
        popKey: Key('second-$project'),
        value: ps.second,
        items: [('off', L('Kapalı', 'Off')), for (final m in offered('second-opinion', ps.second)) (m, motorLabel(m))],
        onChanged: (v) => model.setSecond(project, v),
      ),
      ..._note(context, ps.second, 'second-opinion'),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 12), rows[i]],
    ]);
  }
}

/// The model of one of a project's roles: a box to type it in, the tool's models to choose from, Save (the auditor's
/// since 3.0.73; 3.0.133: one box for the auditor and for who does the tasks). Empty: what the hint says.
class ModelBox extends StatefulWidget {
  const ModelBox({super.key, required this.model, required this.project, required this.role, required this.tool, required this.value, required this.hint, required this.onSave});

  final Model model;
  final String project;

  /// executor | auditor: what the box's keys start with.
  final String role;

  /// claude | codex: whose models the menu offers.
  final String tool;

  /// The model as flarmony has it now.
  final String value;
  final String hint;
  final void Function(String model) onSave;

  @override
  State<ModelBox> createState() => _ModelBoxState();
}

class _ModelBoxState extends State<ModelBox> {
  late final text = TextEditingController(text: widget.value);
  ModelMenu menu = const ModelMenu();

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// The tool's models on this machine (3.0.136: Claude Code's versions too, not only opus, sonnet and haiku).
  void _load() {
    final tool = widget.tool;
    widget.model.modelMenu(tool).then((l) {
      if (mounted && widget.tool == tool) setState(() => menu = l);
    });
  }

  @override
  void didUpdateWidget(ModelBox old) {
    super.didUpdateWidget(old);
    // another tool, or another model saved meanwhile: the box shows it; what is being typed stays otherwise
    if (old.value != widget.value || old.tool != widget.tool) text.text = widget.value;
    if (old.tool != widget.tool) {
      menu = const ModelMenu();
      _load();
    }
  }

  /// One model of the menu: an alias says what it is, one this Claude Code is too old for says what it needs.
  PopupMenuItem<String> _item(BuildContext context, ModelChoice c) {
    final more = modelChoiceNote(c, menu.version);
    const style = TextStyle(fontSize: Fonts.body);
    return PopupMenuItem<String>(
      value: c.name,
      height: 28,
      enabled: !c.old,
      child: more.isEmpty
          ? Text(c.name, style: style)
          : Text.rich(
              TextSpan(text: c.name, style: style, children: [TextSpan(text: ' · $more', style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context)))]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
    );
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final typed = text.text.trim();
    final id = '${widget.role}-model';
    final warn = modelTypedNote(typed, menu);
    final row = Row(children: [
      Expanded(child: MacField(key: Key('$id-${widget.project}'), controller: text, onChanged: (_) => setState(() {}), hint: widget.hint)),
      if (menu.models.isNotEmpty) ...[
        const SizedBox(width: 8),
        PopupMenuButton<String>(
          key: Key('${id}s-${widget.project}'),
          tooltip: '',
          constraints: const BoxConstraints(minWidth: 160, maxWidth: 460),
          onSelected: (s) => setState(() => text.text = s),
          itemBuilder: (c) => [
            for (final m in menu.models.where((m) => m.alias)) _item(context, m),
            if (menu.models.any((m) => m.alias)) const PopupMenuDivider(),
            for (final m in menu.models.where((m) => !m.alias)) _item(context, m),
            const PopupMenuDivider(),
            PopupMenuItem<String>(value: '', height: 28, child: Text(L('Varsayılan', 'The default'), style: const TextStyle(fontSize: Fonts.body))),
          ],
          child: IgnorePointer(child: MacButton(L('Seç', 'Choose'), icon: 'chevron.down', onPressed: () {})),
        ),
      ],
      const SizedBox(width: 8),
      MacButton(L('Kaydet', 'Save'), key: Key('${widget.role}-save-${widget.project}'), onPressed: typed == widget.value ? null : () => widget.onSave(typed)),
    ]);
    if (warn.isEmpty) return row;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      row,
      const SizedBox(height: 6),
      KeyedSubtree(key: Key('$id-warn-${widget.project}'), child: _caption(context, warn, orange: true)),
    ]);
  }
}

/// A project's auditor (3.0.73; 3.0.99: the only place it is set, with the share of its accepted tasks picked), on its
/// Settings tab: off, the owner, or an AI found here (Claude Code, Codex with its model, Antigravity on its own).
class ProjectAuditorRows extends StatelessWidget {
  const ProjectAuditorRows({super.key, required this.model, required this.project});

  final Model model;
  final String project;

  /// The AIs found here that can audit, and the one set now even if it is not found any more.
  List<String> offered(String current) {
    final l = [for (final m in model.snap.motors) if (m.can('auditor') && (m.installed || m.name == current)) m.name];
    if (!const ['off', 'owner', ''].contains(current) && !l.contains(current)) l.add(current);
    return l;
  }

  String counts(int picks, int? accepted, bool on) {
    if (!on) return '';
    if (accepted != null) {
      return L('Son 7 günde $accepted görev kabul edildi, $picks tanesi denetime seçildi.', 'In the last 7 days $accepted tasks were accepted and $picks picked for the audit.');
    }
    return L('Son 7 günde bu projeden $picks görev denetime seçildi.', "$picks of this project's tasks were picked for the audit in the last 7 days.");
  }

  String explain(String a) => switch (a) {
        'owner' => L('Seçilen görevleri sen puanlarsın (Denetim sayfası).', 'You rate the picked tasks (the Audit page).'),
        'codex' => L('Seçilen görevlere Codex not verir: görevin metnini salt okunur okur, hiçbir dosyaya yazamaz. "Kötü" derse sana sorulur.',
            'Codex rates the picked tasks: it reads the task\'s text read-only and cannot write any file. If it says "bad", you are asked.'),
        'claude' => L('Seçilen görevlere Claude not verir: görevin metnini alır, hiçbir aracı yok. "Kötü" derse sana sorulur.',
            'Claude rates the picked tasks: it gets the task\'s text and has no tool. If it says "bad", you are asked.'),
        'agy' => L('Seçilen görevlere Antigravity CLI kendi varsayılan modeliyle not verir: görevin metnini alır, hiçbir aracı yok. "Kötü" derse sana sorulur.',
            'The Antigravity CLI rates the picked tasks with its own default model: it gets the task\'s text and has no tool. If it says "bad", you are asked.'),
        'off' => L('Denetim kapalı: bu projeden görev seçilmez.', "Audit off: none of this project's tasks is picked."),
        _ => '',
      };

  @override
  Widget build(BuildContext context) {
    final ps = model.snap.projSet[project] ?? const ProjSet();
    final who = ps.auditor.isEmpty ? 'off' : ps.auditor;
    final picks = model.snap.ratePicks.where((p) => p.project == project).length;
    final accepted = model.stats.outcomes[project]?.accepted;
    final rows = <Widget>[
      PickerRow<String>(
        title: L('Denetçi', 'Auditor'),
        popKey: Key('auditor-$project'),
        value: who,
        items: [('off', L('Kapalı', 'Off')), ('owner', L('Ben puanlarım', 'I rate them')), for (final m in offered(who)) (m, motorLabel(m))],
        onChanged: (v) => model.setProjectAuditor(project, v, model: v == ps.auditor ? ps.auditorModel : ''),
      ),
      if (who != 'off')
        PickerRow<int>(
          title: L('Denetlenen görev oranı', 'Share of tasks audited'),
          popKey: Key('audit-$project'),
          value: ps.auditPct ?? 5,
          items: [for (final n in const [1, 2, 5, 10, 20, 50, 100]) (n, '%$n')],
          onChanged: (v) => model.setProjectAuditPct(project, v),
        ),
      if (who == 'codex' || who == 'claude')
        ModelBox(
          model: model,
          project: project,
          role: 'auditor',
          tool: who,
          value: ps.auditorModel,
          hint: L('Model (boş: ${motorLabel(who)} varsayılanı)', "Model (empty: ${motorLabel(who)}'s default)"),
          onSave: (m) => model.setProjectAuditor(project, who, model: m),
        ),
      if (who == ps.agent && who != 'owner' && who != 'off')
        _caption(context, L('Bu projenin görevlerini de ${motorLabel(who)} yapıyor: bu dışarıdan bir bakış olmaz.', "${motorLabel(who)} also does this project's tasks: this is no outside look."),
            orange: true),
      _caption(context, '${explain(who)} ${counts(picks, accepted, who != 'off')}'),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 12), rows[i]],
    ]);
  }
}

/// The project's Codex appraisal on its Settings tab (3.0.74, the owner 4 Dec 2026 20:40: a "Puanlat" button and an
/// interval the user chooses; off by default).
class ProjectAppraiseRows extends StatelessWidget {
  const ProjectAppraiseRows({super.key, required this.model, required this.project});

  final Model model;
  final String project;

  @override
  Widget build(BuildContext context) {
    final a = model.snap.projAppraise[project] ?? const ProjAppraise();
    final secondary = TextStyle(fontSize: Fonts.body, color: Look.secondary(context));
    final sc = a.score;
    final rows = <Widget>[
      LabeledRow(
        label: L('Son puan', 'Last score'),
        valueWidget: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          if (sc != null) ...[
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text('$sc/100', style: TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(context))),
              if (a.high != null) ...[const SizedBox(width: 8), Text(L('85+ olan: ${a.high}/9', 'at 85+: ${a.high}/9'), style: secondary)],
            ]),
            if (a.doneAt != null) ...[const SizedBox(height: 2), _caption(context, localTime(a.doneAt))],
          ] else
            Text(L('Henüz yok', 'None yet'), style: secondary),
        ]),
      ),
      if (a.state == 'running')
        LabeledRow(label: L('Şimdi', 'Now'), value: L('Codex şu an puanlıyor', 'Codex is appraising it now'))
      else if (a.state == 'waiting')
        LabeledRow(label: L('Şimdi', 'Now'), value: L('Sırada: başka puanlama yoksa sıradaki kontrolde başlar', 'Queued: starts at the next check when no other appraisal runs'))
      else if (a.failReason.isNotEmpty)
        LabeledRow(
            label: L('Son deneme', 'Last try'),
            valueWidget: Text(L('Olmadı: ${appraiseReason(a.failReason)}', 'Failed: ${appraiseReason(a.failReason)}'),
                textAlign: TextAlign.right, style: TextStyle(fontSize: Fonts.body, color: Look.orange(context)))),
      PickerRow<int>(
        title: L('Otomatik puanlama', 'Scheduled appraisal'),
        popKey: Key('appraise-every-$project'),
        value: a.every ?? 0,
        items: [(0, L('Kapalı', 'Off')), (7, L('7 günde bir', 'Every 7 days')), (14, L('14 günde bir', 'Every 14 days')), (30, L('30 günde bir', 'Every 30 days'))],
        onChanged: (v) => model.setProjectAppraise(project, v == 0 ? null : v),
      ),
      Row(children: [
        MacButton(L('Puanlat', 'Appraise'),
            key: Key('appraise-$project'), onPressed: a.state == 'running' || a.state == 'waiting' ? null : () => model.requestProjectAppraisal(project)),
        if (a.file.isNotEmpty) ...[
          const SizedBox(width: 8),
          MacButton(L('Raporu aç', 'Open the report'), key: Key('appraise-report-$project'), onPressed: () => model.reveal(a.file)),
        ],
      ]),
      _caption(
          context,
          L('Model: ', 'Model: ') +
              (a.model.isEmpty ? L("Codex'in varsayılanı", "Codex's default") : a.model) +
              L('. Otomatik puanlama gece başlar; aynı anda tek puanlama.', '. A scheduled one starts at night; one appraisal at a time.')),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 12), rows[i]],
    ]);
  }
}
