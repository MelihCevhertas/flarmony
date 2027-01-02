// The overview's limit card with the pilot (macapp/Sources/Overview.swift; split from overview.dart in 3.0.144): the limits
// of the AI tool that does the work here. Claude's where a project works on Claude Code; Codex's where Codex does (a Mac
// with Codex alone read "Claude limits: off", a friend's, 1 Jan 2027), and a line of Codex's under Claude's where it helps.
import 'package:flutter/material.dart';

import 'clock.dart';
import 'data.dart';
import 'icons.dart';
import 'items.dart';
import 'look.dart';
import 'model.dart';
import 'model_owner.dart';
import 'words.dart';

TextStyle _headline(BuildContext c) => TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(c));

/// "max" → "Max" (Swift's capitalized).
String capitalized(String s) =>
    s.split(' ').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1).toLowerCase()).join(' ');

/// The 5-hour and weekly limits of the tool that does the work; Claude's split into the projects' parts.
class LimitsCard extends StatelessWidget {
  const LimitsCard({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) {
    final q = model.quota;
    final codex = q.tool == 'codex';
    final of = codex ? q.codex : q;
    final title = limitsTitle(q.tool);
    final off = !codex && q.off;
    return FlCard(
      key: const Key('limits'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text(title, style: _headline(context)),
          if (of.plan.isNotEmpty) ...[const SizedBox(width: 8), FlChip(capitalized(of.plan))],
          const SizedBox(width: 8),
          Expanded(
            child: Text(off || q.tool == 'none' ? '' : limitsReadLine(of),
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: Fonts.caption, color: of.failed && !of.tokenRests ? Look.orange(context) : Look.secondary(context))),
          ),
          const SizedBox(width: 8),
          MacButton('',
              key: const Key('quota-read'),
              icon: 'arrow.clockwise',
              style: MacStyle.borderless,
              onPressed: (off || q.tool == 'none') && q.codexHere == 'no' ? null : model.refreshQuota,
              help: codex
                  ? L('Şimdi oku (kendiliğinden 15 dakikada bir okunur)', 'Read now (it is read by itself every 15 minutes)')
                  : L('Şimdi oku (kendiliğinden 5 dakikada bir okunur)', 'Read now (it is read by itself every 5 minutes)')),
          const SizedBox(width: 8),
          InfoButton(title: title, text: codex ? codexLimitsInfo : model.quotaInfoText),
        ]),
        const SizedBox(height: 14),
        if (q.tool == 'none')
          Text(L("Antigravity'nin limitini Flarmony okuyamıyor; dolunca kendiliğinden bekler.", "Flarmony cannot read Antigravity's limit; when it is used up, the work waits by itself."),
              key: const Key('limits-none'), style: TextStyle(color: Look.secondary(context)))
        else if (off)
          _off(context)
        else if (!of.hasNumbers)
          Text(codex ? codexErrorText(of.error) : quotaErrorText(of.error),
              key: const Key('limits-error'), style: TextStyle(color: of.error == 'never' ? Look.secondary(context) : Look.orange(context)))
        else ...[
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: LimitColumn(model: model, of: codex ? of : null, keyName: 'five_hour', title: L('5 saatlik', '5-hour'))),
            const SizedBox(width: 28),
            Expanded(child: LimitColumn(model: model, of: codex ? of : null, keyName: 'seven_day', title: L('Haftalık', 'Weekly'))),
          ]),
          if (!codex) ...[const SizedBox(height: 14), LimitLegend(model: model)],
        ],
        if (!codex && q.codexHere != 'no' && q.codex.hasNumbers) ...[
          const SizedBox(height: 14),
          Text(codexSideLine(q.codex), key: const Key('codex-line'), style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context))),
        ],
        if (q.tool != 'none' && !off) ...[
          const SizedBox(height: 14),
          const Hairline(),
          const SizedBox(height: 14),
          PilotRow(model: model),
        ],
      ]),
    );
  }

  /// Claude's limits are not read: what that means and the button that changes it (it was "QUOTA=off in policy.conf").
  Widget _off(BuildContext context) => Row(children: [
        Expanded(
          child: Text(
              L("Limitler şu an okunmuyor. Açarsan Flarmony onları Claude Code'un girişiyle okur ve limit dolmadan yeni işleri yavaşlatır. macOS ilk okumada izin sorabilir.",
                  "The limits are not read now. When you turn this on, Flarmony reads them with Claude Code's login and slows new work down before the limit is used up. macOS may ask for permission at the first read."),
              style: TextStyle(color: Look.secondary(context))),
        ),
        const SizedBox(width: 12),
        MacButton(L('Limitleri göster', 'Show the limits'), key: const Key('quota-on'), onPressed: model.readClaudeLimits),
      ]);
}

/// What the pilot does now, and its settings.
class PilotRow extends StatelessWidget {
  const PilotRow({super.key, required this.model});

  final Model model;

  @override
  Widget build(BuildContext context) {
    final p = model.snap.pilot;
    final color = !p.on ? Look.secondary(context) : (p.acting && p.why != 'week-behind' ? Look.orange(context) : Look.green(context));
    return Row(children: [
      Icon(sf('gauge.with.dots.needle.67percent'), size: 15, color: color),
      const SizedBox(width: 10),
      Expanded(child: Text(p.line, key: const Key('pilot-line'), style: TextStyle(fontSize: Fonts.callout, color: Look.text(context)))),
      const SizedBox(width: 10),
      Popover(
        anchor: (c, open) => MacButton(L('Pilot ayarları', 'Pilot settings'), key: const Key('pilot-settings'), onPressed: open),
        content: (c, close) => ListenableBuilder(
          listenable: model,
          builder: (c, _) => Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('Pilot', style: _headline(c)),
              const SizedBox(height: 12),
              PilotControls(model: model),
            ]),
          ),
        ),
      ),
      const SizedBox(width: 10),
      InfoButton(title: 'Pilot', text: pilotInfoFor(p.tool)),
    ]);
  }
}

/// The pilot's settings, in the overview's popover and on the settings page (3.0.31). In the popover its toggles are
/// the Mac's checkboxes; on the settings page's card ([switches]) its row switches.
class PilotControls extends StatelessWidget {
  const PilotControls({super.key, required this.model, this.switches = false});

  final Model model;
  final bool switches;

  Widget _toggle(String label, bool value, void Function(bool) onChanged, {bool enabled = true, required Key key}) => switches
      ? ToggleRow(label: label, value: value, onChanged: onChanged, enabled: enabled, switchKey: key)
      : MacCheckbox(label: label, value: value, onChanged: onChanged, enabled: enabled, boxKey: key);

  @override
  Widget build(BuildContext context) {
    final p = model.snap.pilot;
    final note = TextStyle(fontSize: Fonts.caption, color: Look.secondary(context));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      _toggle(L('Limit yaklaşınca yeni işleri yavaşlat', 'Slow new work down near the limit'), p.on, model.setPilot, key: const Key('pilot-on')),
      const SizedBox(height: 12),
      PickerRow<int>(
        title: L('Gündüz sana ayrılan pay', 'Your share by day'),
        value: p.reserve,
        items: [for (final n in const [0, 10, 20, 30, 40]) (n, n == 0 ? L('Yok', 'None') : L('Son %$n', 'Last $n%'))],
        onChanged: model.setReserve,
        enabled: p.on,
      ),
      const SizedBox(height: 12),
      Text(
          L('5 saatlik limitin bu kısmı senin kendi ${toolName(p.tool)} kullanımın için kalır. Gece son %${p.reserveNight}.',
              'This part of the 5-hour limit stays for your own ${toolName(p.tool)} use. At night the last ${p.reserveNight}%.'),
          style: note),
      const SizedBox(height: 12),
      _toggle(L('Haftalık limiti sıfırlanmaya kadar düzenli harca', 'Spend the weekly limit evenly until it resets'), p.week, model.setPilotWeek,
          enabled: p.on, key: const Key('pilot-week')),
      const SizedBox(height: 12),
      Text(L('Kapalıyken haftalık limit hızına karışılmaz; yalnız dolunca durur.', 'When off, the weekly pace is left alone; it stops only when the limit is used up.'),
          style: note),
    ]);
  }
}

class LimitColumn extends StatelessWidget {
  const LimitColumn({super.key, required this.model, required this.keyName, required this.title, this.of});

  final Model model;

  /// Codex's numbers, which belong to no project; null: Claude's, with the projects' parts.
  final QuotaInfo? of;
  final String keyName;
  final String title;

  @override
  Widget build(BuildContext context) {
    final q = of ?? model.quota;
    final w = q.windows[keyName];
    final est = q.estimate(keyName);
    // 3.0.128: only an old token, which Claude Code renews when it next runs: said calmly, nothing is broken
    final rests = q.tokenRests;
    final used = est ?? q.openUsed(keyName);
    final pct = est == null ? L('%${pctText(used)}', '${pctText(used)}%') : L('≈%${pctText(used)}', '≈${pctText(used)}%');
    return Column(key: Key('limit-$keyName'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(title, style: TextStyle(fontSize: Fonts.subheadline, color: Look.secondary(context))),
      const SizedBox(height: 6),
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Text(pct,
            style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w600,
                color: used >= 90 ? Look.red(context) : (used >= 75 ? Look.orange(context) : Look.text(context)))),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
              est == null
                  ? resetText(w)
                  : rests
                      ? L('yerel tahmin · sıradaki Claude Code turunda okunur', 'local estimate · read at the next Claude Code run')
                      : L('yerel tahmin · limit okunamıyor', 'local estimate · the limit cannot be read'),
              style: TextStyle(fontSize: Fonts.caption, color: est == null || rests ? Look.secondary(context) : Look.orange(context))),
        ),
      ]),
      const SizedBox(height: 6),
      SegmentBar(segments: [
        if (of != null) ...[
          if (used > 0) QuotaSegment('_total', Look.amber, used, L('Toplam', 'Total')),
        ] else
          for (final (id, color, value, label) in model.quotaSegments(keyName)) QuotaSegment(id, color, value, label),
      ]),
    ]);
  }

  static String resetText(QuotaWindow? w) {
    if (w == null) return L('bilgi yok', 'no data');
    final r = w.reset;
    if (!w.isOpen || r == null) return L('açık pencere yok, ilk istekle başlar', 'no open window, it starts with the first request');
    return L('sıfırlanma ${clockText(r)} · ${fmtLeft(r - nowEpoch())} sonra', 'resets ${clockText(r)} · in ${fmtLeft(r - nowEpoch())}');
  }
}

/// Who used how much: each project in both windows, "Mac'te diğer" and "Diğer".
class LimitLegend extends StatelessWidget {
  const LimitLegend({super.key, required this.model});

  final Model model;

  List<(String, Color, String)> rows() {
    final q = model.quota;
    final names = <String>[];
    for (final key in const ['five_hour', 'seven_day']) {
      for (final sh in q.shares[key] ?? const <QuotaShare>[]) {
        if (!names.contains(sh.project)) names.add(sh.project);
      }
    }
    final windows = [('five_hour', L('5 sa', '5 h')), ('seven_day', L('hafta', 'week'))];
    final out = <(String, Color, String)>[];
    for (final name in names) {
      final parts = <String>[];
      for (final (key, title) in windows) {
        final w = q.windows[key];
        final sh = q.share(name, key);
        if (w == null || !w.isOpen || sh == null) continue;
        final p = sh.pct;
        parts.add(p != null ? L('$title ≈%${pctText(p)}', '$title ≈${pctText(p)}%') : '$title ${apiText(sh.usd)}');
      }
      if (parts.isEmpty) continue;
      final label = name == '_mac' ? L("Mac'te diğer", 'Other on the Mac') : shownName(name);
      out.add((name, model.quotaColor(name), '$label  ${parts.join(' · ')}'));
    }
    final other = <String>[];
    for (final (key, title) in windows) {
      final o = q.other[key];
      if (o != null && q.windows[key]?.isOpen == true) other.add(L('$title ≈%${pctText(o)}', '$title ≈${pctText(o)}%'));
    }
    if (other.isNotEmpty) out.add(('_other', Look.other, L('Diğer  ', 'Other  ') + other.join(' · ')));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final list = rows();
    final caption = TextStyle(fontSize: Fonts.caption, color: Look.secondary(context));
    return Column(key: const Key('legend'), crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (list.isEmpty)
        Text(L("Bu pencerede Mac'te Claude Code kullanımı yok.", 'No Claude Code use on the Mac in this window.'), style: caption)
      else
        Wrap(spacing: 14, runSpacing: 14, children: [
          for (final (id, color, text) in list)
            Row(key: Key('legend-$id'), mainAxisSize: MainAxisSize.min, children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: const BorderRadius.all(Radius.circular(2)))),
              const SizedBox(width: 5),
              Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.caption, color: Look.text(context)))),
            ]),
        ]),
      if (model.quota.windowUSD == null && list.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(
            L('Proje payları ilk 5 saatlik pencere kapanınca yüzde olarak görünecek. Şimdilik API karşılığı görünüyor: aynı iş API\'yle yapılsaydı tutacak para. Sen bunu ödemiyorsun; limitinden düşüyor.',
                'The projects\' shares show as percentages once the first 5-hour window closes. For now the API equivalent shows: what the same work would cost with the API. You do not pay it; it comes out of your limit.'),
            style: caption),
      ],
    ]);
  }
}
