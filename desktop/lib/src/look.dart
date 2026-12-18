// The look of the Mac app (macapp/Sources/Look.swift): one accent, amber (something waits for the owner or is being
// worked on); cards a little lighter than the page with a soft shadow; macOS's own colours, type sizes and controls;
// one colour per project on every screen; the logo. Only constant colours: a colour with transparency is made from its
// RGB here (`tint`), never derived from another Color, so the code holds on every Flutter the app is built with.
import 'package:flutter/material.dart';

import 'controls.dart';
import 'icons.dart';
import 'words.dart';

export 'controls.dart';

/// A colour from its 0xRRGGBB and an opacity.
Color tint(int rgb, double opacity) => Color(((opacity * 255).round().clamp(0, 255) << 24) | (rgb & 0xFFFFFF));

bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

/// macOS's type sizes (SwiftUI on the Mac): largeTitle 26, title 22, title2 17, title3 15, headline 13 bold, body 13,
/// callout 12, subheadline 11, caption 10, caption2 10.
class Fonts {
  static const largeTitle = 26.0;
  static const title = 22.0;
  static const title2 = 17.0;
  static const title3 = 15.0;
  static const headline = 13.0;
  static const body = 13.0;
  static const callout = 12.0;
  static const subheadline = 11.0;
  static const caption = 10.0;
  static const caption2 = 10.0;
}

class Look {
  // the one accent (Theme.amber) and the logo's colours
  static const amberRgb = 0xF5A524;
  static const amber = Color(0xFFF5A524);
  static const tile = Color(0xFF1B1F25);
  static const rail = Color(0xFF8C95A1);

  // macOS's system colours, light and dark
  static int greenRgb(BuildContext c) => isDark(c) ? 0x30D158 : 0x34C759;
  static int redRgb(BuildContext c) => isDark(c) ? 0xFF453A : 0xFF3B30;
  static int orangeRgb(BuildContext c) => isDark(c) ? 0xFF9F0A : 0xFF9500;
  static int blueRgb(BuildContext c) => isDark(c) ? 0x0A84FF : 0x007AFF;
  static int purpleRgb(BuildContext c) => isDark(c) ? 0xBF5AF2 : 0xAF52DE;
  static const grayRgb = 0x8E8E93;
  static Color green(BuildContext c) => tint(greenRgb(c), 1);
  static Color red(BuildContext c) => tint(redRgb(c), 1);
  static Color orange(BuildContext c) => tint(orangeRgb(c), 1);
  static Color blue(BuildContext c) => tint(blueRgb(c), 1);
  static Color purple(BuildContext c) => tint(purpleRgb(c), 1);
  static const gray = Color(0xFF8E8E93);

  /// The primary and secondary text (labelColor, secondaryLabelColor), the primary at an opacity.
  static int primaryRgb(BuildContext c) => isDark(c) ? 0xFFFFFF : 0x000000;
  static Color text(BuildContext c) => isDark(c) ? const Color(0xD9FFFFFF) : const Color(0xD9000000);
  static Color secondary(BuildContext c) => isDark(c) ? const Color(0x8CFFFFFF) : const Color(0x80000000);
  static Color tertiary(BuildContext c) => isDark(c) ? const Color(0x40FFFFFF) : const Color(0x40000000);
  static Color primaryAt(BuildContext c, double o) => tint(primaryRgb(c), o);

  /// Dark mode a little lighter than macOS's default: cards stand out from the page instead of sinking into it.
  static Color page(BuildContext c) => isDark(c) ? const Color(0xFF2B2B2B) : const Color(0xFFF4F4F4);
  static Color card(BuildContext c) => isDark(c) ? const Color(0xFF3C3C3C) : const Color(0xFFFFFFFF);
  static Color line(BuildContext c) => primaryAt(c, 0.09);
  static Color sidebar(BuildContext c) => isDark(c) ? const Color(0xFF262626) : const Color(0xFFE8E8EA);
  static Color selected(BuildContext c) => isDark(c) ? const Color(0xFF464646) : const Color(0xFFD4D4D8);
  static Color field(BuildContext c) => isDark(c) ? const Color(0xFF323232) : const Color(0xFFFFFFFF);
  static Color control(BuildContext c) => isDark(c) ? const Color(0xFF5A5A5A) : const Color(0xFFFFFFFF);

  /// "Diğer" in the limit bars and "Mac'te diğer" (sessions outside the projects).
  static const other = Color(0x528E8E93);
  static const mac = Color(0xFF737885);

  /// One colour per project on every screen (by name, not by the cards' order): no red, orange or green, which mean a
  /// problem, the heavy step and "working".
  static const palette = [
    Color(0xFF4587F5), Color(0xFFA36BF2), Color(0xFF29BAB8), Color(0xFFED6BB3),
    Color(0xFFBD8F61), Color(0xFF6BC7FA), Color(0xFF8F99B8), Color(0xFFD9C759),
  ];

  // the old names of the Windows app's first screens (3.0.112), until D1b–D2b replace them
  static const amberSoft = Color(0x33F5A524);
  static const amberLine = Color(0x99F5A524);
  static Color dim(BuildContext c) => secondary(c);
  static Color faint(BuildContext c) => tertiary(c);
}

/// A project's colour: by its place among the sorted names (the same on every page); "_mac" and "_other" their own.
Color projectColor(List<String> names, String project) {
  if (project == '_mac') return Look.mac;
  if (project == '_other') return Look.other;
  final sorted = [...names]..sort();
  final i = sorted.indexOf(project);
  return i < 0 ? Look.gray : Look.palette[i % Look.palette.length];
}

int _toneRgb(BuildContext c, Tone t) => switch (t) {
      Tone.good => Look.greenRgb(c),
      Tone.mine => Look.amberRgb,
      Tone.bad => Look.redRgb(c),
      Tone.warn => Look.orangeRgb(c),
      Tone.calm => Look.blueRgb(c),
      Tone.off => isDark(c) ? 0xFFFFFF : 0x000000,
    };

/// A tone's colour (Tone.color in Words.swift); off is the secondary text colour.
Color toneColor(BuildContext c, Tone t) => t == Tone.off ? Look.secondary(c) : tint(_toneRgb(c, t), 1);

/// A tone's colour at an opacity (its badge's and icon's background).
Color toneAt(BuildContext c, Tone t, double o) => tint(_toneRgb(c, t), t == Tone.off ? o * 0.55 : o);

/// A rounded surface: every box on every screen (Look.swift `Card`).
class FlCard extends StatelessWidget {
  const FlCard({super.key, required this.child, this.tint, this.padding = const EdgeInsets.all(14)});

  final Widget child;
  final Color? tint;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: Look.card(context),
          borderRadius: const BorderRadius.all(Radius.circular(14)),
          border: Border.all(color: tint ?? Look.line(context), width: tint == null ? 1 : 1.5),
          boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 8, offset: Offset(0, 2))],
        ),
        child: child,
      );
}

/// A state in words, with its icon and colour: never colour alone.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.title, required this.icon, required this.tone});

  final String title;
  final String icon;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final fg = toneColor(context, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: toneAt(context, tone, 0.14), borderRadius: const BorderRadius.all(Radius.circular(20))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(sf(icon), size: 11, color: fg),
        const SizedBox(width: 4),
        Text(title, style: TextStyle(fontSize: Fonts.caption, fontWeight: FontWeight.w600, color: fg)),
      ]),
    );
  }
}

/// A small capsule with a word in it (Look.swift `Chip`).
class FlChip extends StatelessWidget {
  const FlChip(this.text, {super.key, this.icon, this.color});

  final String text;
  final String? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? Look.secondary(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: Look.primaryAt(context, 0.06), borderRadius: const BorderRadius.all(Radius.circular(20))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(sf(icon!), size: 10, color: fg), const SizedBox(width: 3)],
        Text(text, maxLines: 1, style: TextStyle(fontSize: Fonts.caption2, fontWeight: FontWeight.w500, color: fg)),
      ]),
    );
  }
}

class ToneIcon extends StatelessWidget {
  const ToneIcon({super.key, required this.icon, required this.tone, this.size = 28});

  final String icon;
  final Tone tone;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: toneAt(context, tone, 0.15), shape: BoxShape.circle),
        child: Icon(sf(icon), size: size * 0.46, color: toneColor(context, tone)),
      );
}

/// A coloured dot (a project's colour).
class Dot extends StatelessWidget {
  const Dot(this.color, {super.key, this.size = 8});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

/// A floating box anchored under its button, closed by a click outside it (SwiftUI's popover).
class Popover extends StatefulWidget {
  const Popover({super.key, required this.anchor, required this.content, this.width = 360});

  /// The button: it gets the function that opens the popover.
  final Widget Function(BuildContext context, VoidCallback open) anchor;

  /// What the popover shows: it gets the function that closes it.
  final Widget Function(BuildContext context, VoidCallback close) content;
  final double width;

  @override
  State<Popover> createState() => _PopoverState();
}

class _PopoverState extends State<Popover> {
  OverlayEntry? entry;

  void _open() {
    if (entry != null) return;
    final box = context.findRenderObject() as RenderBox?;
    final overlay = Overlay.of(context);
    final room = overlay.context.findRenderObject() as RenderBox?;
    if (box == null || room == null || !box.hasSize) return;
    final at = box.localToGlobal(Offset.zero, ancestor: room);
    final size = room.size;
    // centred under its button and kept inside the window; over the button when it is low in the window (3.0.117:
    // the Mac's popovers turn the same way; one under a task near the bottom ran off the window)
    final w = widget.width;
    final left = (at.dx + box.size.width / 2 - w / 2).clamp(8.0, size.width - w - 8 < 8 ? 8.0 : size.width - w - 8).toDouble();
    final up = at.dy + box.size.height > size.height * 0.6;
    final room1 = up ? at.dy - 14 : size.height - at.dy - box.size.height - 14;
    final e = OverlayEntry(
      builder: (ctx) => Stack(children: [
        Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _close)),
        Positioned(
          left: left,
          top: up ? null : at.dy + box.size.height + 6,
          bottom: up ? size.height - at.dy + 6 : null,
          child: Material(
            color: Look.card(ctx),
            elevation: 8,
            shadowColor: const Color(0x66000000),
            borderRadius: const BorderRadius.all(Radius.circular(10)),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: room1 < 120 ? 120 : room1),
              child: SizedBox(width: w, child: SingleChildScrollView(child: widget.content(ctx, _close))),
            ),
          ),
        ),
      ]),
    );
    entry = e;
    overlay.insert(e);
  }

  void _close() {
    entry?.remove();
    entry = null;
  }

  @override
  void dispose() {
    _close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.anchor(context, _open);
}

/// A small ⓘ next to a label: what it means, in a popover (Look.swift `InfoButton`).
class InfoButton extends StatelessWidget {
  const InfoButton({super.key, required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Popover(
        anchor: (c, open) => Tooltip(
          message: title + L(': açıklama', ': explanation'),
          child: InkWell(
            borderRadius: const BorderRadius.all(Radius.circular(20)),
            onTap: open,
            child: Padding(padding: const EdgeInsets.all(2), child: Icon(Icons.info_outline, size: 14, color: Look.secondary(c))),
          ),
        ),
        content: (c, close) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(c))),
            const SizedBox(height: 8),
            Text(text, style: TextStyle(fontSize: Fonts.callout, color: Look.text(c))),
          ]),
        ),
      );
}

/// The old name of InfoButton (3.0.112's screens).
class InfoMark extends InfoButton {
  const InfoMark({super.key, required super.title, required super.text});
}

/// A page's head: its title (large, bold), a line under it, and what belongs on its right (Look.swift `PageHeader`).
class PageHeader extends StatelessWidget {
  const PageHeader(this.title, {super.key, this.subtitle = '', this.trailing, this.leading, this.subtitleLines = 2});

  final String title;
  final String subtitle;
  final Widget? trailing;
  final Widget? leading;
  final int subtitleLines;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              if (leading != null) ...[leading!, const SizedBox(width: 10)],
              Flexible(
                child: Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: Fonts.largeTitle, fontWeight: FontWeight.w700, color: Look.text(context))),
              ),
            ]),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(subtitle,
                  maxLines: subtitleLines, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.body, color: Look.secondary(context))),
            ],
          ]),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ]);
}

Color meterColor(BuildContext c, double v) => v >= 90 ? Look.red(c) : (v >= 75 ? Look.orange(c) : Look.amber);

class QuotaSegment {
  const QuotaSegment(this.id, this.color, this.value, this.label);
  final String id;
  final Color color;
  final double value;
  final String label;
}

/// A limit's bar: the projects' parts side by side, the rest of the track empty.
class SegmentBar extends StatelessWidget {
  const SegmentBar({super.key, required this.segments, this.height = 10});

  final List<QuotaSegment> segments;
  final double height;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, size) {
        final w = size.maxWidth;
        return Container(
          height: height,
          decoration: BoxDecoration(color: Look.primaryAt(context, 0.07), borderRadius: const BorderRadius.all(Radius.circular(4))),
          child: Row(children: [
            for (final s in segments)
              Tooltip(
                message: L('${s.label} %${pctText(s.value)}', '${s.label} ${pctText(s.value)}%'),
                child: Container(
                  margin: const EdgeInsets.only(right: 2),
                  width: (w * (s.value > 100 ? 100 : s.value) / 100 - 2).clamp(2.0, w < 2 ? 2.0 : w),
                  decoration: BoxDecoration(color: s.color, borderRadius: const BorderRadius.all(Radius.circular(3))),
                ),
              ),
          ]),
        );
      });
}

/// A card's title with its ⓘ (Panel's head).
class CardTitle extends StatelessWidget {
  const CardTitle(this.text, {super.key, this.info, this.trailing, this.bottom = 10});

  final String text;
  final String? info;
  final Widget? trailing;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final title = Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(
        child: Text(text,
            overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.headline, fontWeight: FontWeight.w600, color: Look.text(context))),
      ),
      if (info != null) ...[const SizedBox(width: 4), InfoButton(title: text, text: info!)],
    ]);
    // 3.0.112: with a control on the right, a narrow card puts it on the next line instead of running off the card
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: trailing == null
          ? title
          : Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 8, children: [title, trailing!]),
    );
  }
}

/// A titled card of settings rows: a label on the left, its value or control on the right (Look.swift `Panel`).
class Panel extends StatelessWidget {
  const Panel(this.title, {super.key, this.info, required this.children});

  final String title;
  final String? info;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => FlCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CardTitle(title, info: info, bottom: 12),
          for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 12), children[i]],
        ]),
      );
}

/// LabeledContent on a card: the label on the left, the value (secondary) on the right.
class LabeledRow extends StatelessWidget {
  const LabeledRow({super.key, this.label, this.labelWidget, this.value, this.valueWidget});

  final String? label;
  final Widget? labelWidget;
  final String? value;
  final Widget? valueWidget;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        labelWidget ?? Text(label ?? '', style: TextStyle(fontSize: Fonts.body, color: Look.text(context))),
        const SizedBox(width: 12),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: DefaultTextStyle.merge(
              style: TextStyle(fontSize: Fonts.body, color: Look.secondary(context)),
              textAlign: TextAlign.right,
              child: valueWidget ?? SelectableText(value ?? '', textAlign: TextAlign.right),
            ),
          ),
        ),
      ]);
}

/// A Toggle on a card: its words on the left, a switch on the right.
class ToggleRow extends StatelessWidget {
  const ToggleRow({super.key, required this.label, required this.value, required this.onChanged, this.enabled = true, this.switchKey});

  final String label;
  final bool value;
  final void Function(bool v) onChanged;
  final bool enabled;
  final Key? switchKey;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(label, style: TextStyle(fontSize: Fonts.body, color: enabled ? Look.text(context) : Look.tertiary(context)))),
        const SizedBox(width: 12),
        MacSwitch(key: switchKey, value: value, onChanged: enabled ? onChanged : null),
      ]);
}

/// A macOS pop-up button: the picked one's name and the arrows; the list opens on a click.
class PopUp<T> extends StatelessWidget {
  const PopUp({super.key, required this.value, required this.items, required this.onChanged, this.enabled = true});

  final T value;
  final List<(T, String)> items;
  final void Function(T v) onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    var label = '';
    for (final (v, l) in items) {
      if (v == value) label = l;
    }
    return PopupMenuButton<T>(
      enabled: enabled,
      tooltip: '',
      initialValue: value,
      onSelected: (v) {
        if (v != value) onChanged(v);
      },
      itemBuilder: (c) => [for (final (v, l) in items) PopupMenuItem<T>(value: v, height: 30, child: Text(l, style: const TextStyle(fontSize: Fonts.body)))],
      child: Container(
        padding: const EdgeInsets.fromLTRB(9, 3, 4, 3),
        decoration: BoxDecoration(
          color: Look.control(context),
          borderRadius: const BorderRadius.all(Radius.circular(6)),
          border: Border.all(color: Look.primaryAt(context, 0.12)),
          boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 1, offset: Offset(0, 1))],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: Text(label,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.body, color: enabled ? Look.text(context) : Look.tertiary(context))),
          ),
          const SizedBox(width: 4),
          Icon(Icons.unfold_more, size: 14, color: Look.secondary(context)),
        ]),
      ),
    );
  }
}

/// A Picker on a card: its name on the left, the pop-up on the right.
class PickerRow<T> extends StatelessWidget {
  const PickerRow(
      {super.key, required this.title, required this.value, required this.items, required this.onChanged, this.enabled = true, this.label, this.popKey});

  final String title;
  final Widget? label;
  final T value;
  final List<(T, String)> items;
  final void Function(T v) onChanged;
  final bool enabled;

  /// The pop-up's own key (a test opens it by this).
  final Key? popKey;

  @override
  Widget build(BuildContext context) => LabeledRow(
        label: title,
        labelWidget: label,
        valueWidget: PopUp<T>(key: popKey, value: value, items: items, onChanged: onChanged, enabled: enabled),
      );
}

/// The Mac's segmented control: a row of choices, the picked one raised.
class Seg<T> extends StatelessWidget {
  const Seg({super.key, required this.value, required this.items, required this.onPick, this.keyPrefix = '', this.width});

  final T value;
  final List<(T, String)> items;
  final void Function(T v) onPick;
  final String keyPrefix;
  final double? width;

  Widget _bar(BuildContext context, {required bool squeeze}) => Container(
        width: width,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(color: Look.primaryAt(context, 0.07), borderRadius: const BorderRadius.all(Radius.circular(7))),
        child: Row(mainAxisSize: width == null ? MainAxisSize.min : MainAxisSize.max, children: [
          for (final (v, label) in items)
            squeeze ? Flexible(child: _segment(context, v, label)) : _segment(context, v, label),
        ]),
      );

  // 3.0.117: where the row is narrower than the words (the project page's five tabs in a narrow window), each segment
  // gives way and cuts its words, as the Mac's do, instead of running off the page
  @override
  Widget build(BuildContext context) => width != null
      ? _bar(context, squeeze: false)
      : LayoutBuilder(builder: (context, size) => _bar(context, squeeze: size.maxWidth.isFinite));

  Widget _segment(BuildContext context, T v, String label) {
    final on = v == value;
    final cell = InkWell(
      key: keyPrefix.isEmpty ? null : Key('$keyPrefix-$v'),
      borderRadius: const BorderRadius.all(Radius.circular(5)),
      onTap: on ? null : () => onPick(v),
      child: Container(
        // centred in a share of a fixed width; otherwise as wide as its words (a Flexible may then cut them)
        alignment: width == null ? null : Alignment.center,
        // a fixed width (the overview's 320) shares it out evenly, as the Mac's segments do: less room around the words
        padding: EdgeInsets.symmetric(horizontal: width == null ? 10 : 4, vertical: 3),
        decoration: BoxDecoration(
          color: on ? Look.control(context) : null,
          borderRadius: const BorderRadius.all(Radius.circular(5)),
          boxShadow: on ? const [BoxShadow(color: Color(0x1F000000), blurRadius: 2, offset: Offset(0, 1))] : null,
        ),
        child: Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: Fonts.body, fontWeight: on ? FontWeight.w600 : FontWeight.w400, color: Look.text(context))),
      ),
    );
    return width == null ? cell : Expanded(child: cell);
  }
}

/// A page of cards: two columns when the page is wide enough, one otherwise; the whole page scrolls.
class ColumnsPage extends StatelessWidget {
  const ColumnsPage({super.key, required this.left, required this.right, this.below = const []});

  final List<Widget> left;
  final List<Widget> right;
  final List<Widget> below;

  static List<Widget> _spaced(List<Widget> l) => [
        for (var i = 0; i < l.length; i++) ...[if (i > 0) const SizedBox(height: 16), l[i]],
      ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, size) => SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (size.maxWidth >= 880)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _spaced(left))),
                const SizedBox(width: 16),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _spaced(right))),
              ])
            else
              ..._spaced([...left, ...right]),
            for (final b in below) ...[const SizedBox(height: 16), b],
          ]),
        ),
      );
}

const kRadius = BorderRadius.all(Radius.circular(14));
const kSmallRadius = BorderRadius.all(Radius.circular(7));
const kPillRadius = BorderRadius.all(Radius.circular(20));
