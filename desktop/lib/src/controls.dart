// The macOS controls the window uses (macapp/Sources/Look.swift): buttons, a disclosure, a hairline, the number
// tiles, the logo, and 3.0.112's small helpers; split from look.dart (no source file over 700 lines).
import 'package:flutter/material.dart';

import 'icons.dart';
import 'look.dart';

enum MacStyle { bordered, prominent, borderless, plain }

/// A macOS button: bordered (the default), prominent (the accent), borderless (text in the accent or [color]).
class MacButton extends StatelessWidget {
  const MacButton(this.label, {super.key, this.icon, this.onPressed, this.style = MacStyle.bordered, this.color, this.destructive = false, this.help});

  final String label;
  final String? icon;
  final VoidCallback? onPressed;
  final MacStyle style;
  final Color? color;
  final bool destructive;
  final String? help;

  @override
  Widget build(BuildContext context) {
    final on = onPressed != null;
    final fg = !on
        ? Look.tertiary(context)
        : switch (style) {
            MacStyle.prominent => Colors.white,
            MacStyle.borderless => color ?? (destructive ? Look.red(context) : Look.amber),
            _ => color ?? (destructive ? Look.red(context) : Look.text(context)),
          };
    final bg = switch (style) {
      MacStyle.prominent => on ? Look.amber : Look.primaryAt(context, 0.1),
      MacStyle.bordered => Look.control(context),
      _ => null,
    };
    final content = Row(mainAxisSize: MainAxisSize.min, children: [
      if (icon != null) ...[Icon(sf(icon!), size: 13, color: fg), if (label.isNotEmpty) const SizedBox(width: 4)],
      if (label.isNotEmpty) Text(label, style: TextStyle(fontSize: Fonts.body, fontWeight: style == MacStyle.prominent ? FontWeight.w600 : FontWeight.w400, color: fg)),
    ]);
    final padded = Padding(
      padding: style == MacStyle.borderless || style == MacStyle.plain
          ? const EdgeInsets.symmetric(horizontal: 2, vertical: 2)
          : const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      child: content,
    );
    final button = Material(
      color: bg ?? Colors.transparent,
      shape: style == MacStyle.bordered
          ? RoundedRectangleBorder(borderRadius: const BorderRadius.all(Radius.circular(6)), side: BorderSide(color: Look.primaryAt(context, 0.12)))
          : const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(6))),
      child: InkWell(borderRadius: const BorderRadius.all(Radius.circular(6)), onTap: onPressed, child: padded),
    );
    return help == null || help!.isEmpty ? button : Tooltip(message: help!, child: button);
  }
}

/// The old name of a small button (3.0.112's screens): bordered, or the accent.
class SmallButton extends StatelessWidget {
  const SmallButton(this.label, {super.key, this.icon, this.onPressed, this.accent = false, this.danger = false});

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool accent;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final fg = onPressed == null ? Look.tertiary(context) : (accent ? Colors.white : (danger ? Look.red(context) : Look.text(context)));
    return Material(
      color: accent && onPressed != null ? Look.amber : Look.control(context),
      shape: RoundedRectangleBorder(borderRadius: const BorderRadius.all(Radius.circular(6)), side: BorderSide(color: Look.primaryAt(context, 0.12))),
      child: InkWell(
        borderRadius: const BorderRadius.all(Radius.circular(6)),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 13, color: fg), const SizedBox(width: 4)],
            Text(label, style: TextStyle(fontSize: Fonts.body, color: fg)),
          ]),
        ),
      ),
    );
  }
}

/// A macOS text field (SwiftUI's TextField with the rounded border): its placeholder in grey, monospaced if asked.
class MacField extends StatelessWidget {
  const MacField({
    super.key,
    required this.controller,
    this.hint = '',
    this.mono = false,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.minLines = 1,
    this.maxLines = 1,
    this.focusNode,
    this.fieldKey,
  });

  final TextEditingController controller;
  final String hint;
  final bool mono;
  final void Function(String v)? onChanged;
  final void Function(String v)? onSubmitted;
  final bool enabled;

  /// A field that grows with its text (SwiftUI's TextField(axis: .vertical) with .lineLimit(min...max)).
  final int minLines;
  final int maxLines;
  final FocusNode? focusNode;

  /// The TextField's own key (a test reads its controller by it).
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder edge(Color c) => OutlineInputBorder(borderRadius: const BorderRadius.all(Radius.circular(5)), borderSide: BorderSide(color: c));
    return TextField(
      key: fieldKey,
      controller: controller,
      focusNode: focusNode,
      minLines: minLines,
      maxLines: maxLines,
      enabled: enabled,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      style: TextStyle(fontSize: Fonts.body, fontFamily: mono ? 'monospace' : null, color: Look.text(context)),
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: TextStyle(fontSize: Fonts.body, color: Look.tertiary(context)),
        filled: true,
        fillColor: Look.field(context),
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        border: edge(Look.primaryAt(context, 0.15)),
        enabledBorder: edge(Look.primaryAt(context, 0.15)),
        disabledBorder: edge(Look.primaryAt(context, 0.08)),
        focusedBorder: edge(Look.amber),
      ),
    );
  }
}

/// A disclosure triangle and its label; the content under it when open (SwiftUI's DisclosureGroup).
class Disclosure extends StatelessWidget {
  const Disclosure({super.key, required this.label, required this.open, required this.onToggle, required this.child});

  final Widget label;
  final bool open;
  final void Function(bool open) onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        InkWell(
          onTap: () => onToggle(!open),
          child: Row(children: [
            AnimatedRotation(
              turns: open ? 0.25 : 0,
              duration: const Duration(milliseconds: 150),
              child: Icon(Icons.chevron_right, size: 16, color: Look.secondary(context)),
            ),
            const SizedBox(width: 2),
            Flexible(child: label),
          ]),
        ),
        if (open) Padding(padding: const EdgeInsets.only(left: 18), child: child),
      ]);
}

/// The Mac's small switch (SwiftUI's Toggle with .switch and .controlSize(.small)): the accent when on.
class MacSwitch extends StatelessWidget {
  const MacSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final void Function(bool v)? onChanged;

  @override
  Widget build(BuildContext context) {
    final on = onChanged != null;
    return GestureDetector(
      onTap: on ? () => onChanged!(!value) : null,
      child: MouseRegion(
        cursor: on ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: Opacity(
          opacity: on ? 1 : 0.5,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 30,
            height: 17,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: value ? Look.amber : Look.primaryAt(context, 0.12),
              borderRadius: const BorderRadius.all(Radius.circular(9)),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 120),
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 13,
                height: 13,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 1.5, offset: Offset(0, 0.5))],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A macOS checkbox and its words (SwiftUI's Toggle outside a card's row: in a popover, on a sheet).
class MacCheckbox extends StatelessWidget {
  const MacCheckbox({super.key, required this.label, required this.value, required this.onChanged, this.enabled = true, this.boxKey, this.expand = true});

  final String label;
  final bool value;
  final void Function(bool v) onChanged;
  final bool enabled;
  final Key? boxKey;

  /// Its words take the row's room (a card's row); false: as wide as its words (a page header's controls, 3.0.119).
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final on = value && enabled;
    return InkWell(
      key: boxKey,
      onTap: enabled ? () => onChanged(!value) : null,
      child: Row(mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 14,
          height: 14,
          margin: const EdgeInsets.only(top: 1),
          decoration: BoxDecoration(
            color: on ? Look.amber : (value ? Look.primaryAt(context, 0.15) : Look.control(context)),
            borderRadius: const BorderRadius.all(Radius.circular(3)),
            border: Border.all(color: value ? const Color(0x00000000) : Look.primaryAt(context, enabled ? 0.25 : 0.12)),
          ),
          child: value ? Icon(Icons.check, size: 11, color: enabled ? Colors.white : Look.tertiary(context)) : null,
        ),
        const SizedBox(width: 6),
        if (expand)
          Expanded(child: Text(label, style: TextStyle(fontSize: Fonts.body, color: enabled ? Look.text(context) : Look.tertiary(context))))
        else
          Text(label, style: TextStyle(fontSize: Fonts.body, color: enabled ? Look.text(context) : Look.tertiary(context))),
      ]),
    );
  }
}

/// A hairline between rows.
class Hairline extends StatelessWidget {
  const Hairline({super.key, this.height = 1});

  final double height;

  @override
  Widget build(BuildContext context) => Container(height: height, color: Look.line(context));
}

/// A number with what it counts (TimelineView.swift `StatTile`): a card of its own, the tiles in a row share the width.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.value, required this.title, required this.icon, this.help});

  final String value;
  final String title;
  final String icon;
  final String? help;

  @override
  Widget build(BuildContext context) {
    final tile = FlCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(sf(icon), size: 11, color: Look.secondary(context)),
          const SizedBox(width: 4),
          Flexible(child: Text(title, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fonts.caption, color: Look.secondary(context)))),
        ]),
        const SizedBox(height: 4),
        Text(value, maxLines: 1, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: Look.text(context))),
      ]),
    );
    return Expanded(child: help == null || help!.isEmpty ? tile : Tooltip(message: help!, child: tile));
  }
}

/// The logo: a staff of three project lanes, the heavy lock across them as a bar line, the step whose turn it is as a
/// note (Look.swift `LogoMark`).
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(size, size), painter: _LogoPainter());
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 100;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, 100 * k, 100 * k), Radius.circular(24 * k)), Paint()..color = Look.tile);
    final lane = Paint()
      ..color = Look.rail
      ..strokeWidth = 7 * k
      ..strokeCap = StrokeCap.round;
    for (final y in const [32.0, 50.0, 68.0]) {
      canvas.drawLine(Offset(20 * k, y * k), Offset(80 * k, y * k), lane);
    }
    final amber = Paint()
      ..color = Look.amber
      ..strokeWidth = 6 * k
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(60 * k, 20 * k), Offset(60 * k, 80 * k), amber);
    canvas.drawOval(Rect.fromLTWH(29 * k, 43.5 * k, 17 * k, 13 * k), Paint()..color = Look.amber);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---- the old helpers of 3.0.112's screens (overview, project page, pages), until D1b–D2b redraw them

/// A small rounded label.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.icon, this.color, this.background});

  final String text;
  final IconData? icon;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? Look.secondary(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: background ?? Look.primaryAt(context, 0.06), borderRadius: const BorderRadius.all(Radius.circular(20))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 11, color: fg), const SizedBox(width: 4)],
        Text(text, style: TextStyle(fontSize: Fonts.caption, fontWeight: FontWeight.w600, color: fg)),
      ]),
    );
  }
}
