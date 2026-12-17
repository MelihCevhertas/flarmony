// The look of the Mac app (macapp/Sources/Look.swift), for Windows and Linux (3.0.112; the owner, 17 Dec 2026: "I want
// the same UI as on the Mac"): one accent, amber (something waits for the owner or is being worked on), cards a little
// lighter than the page, one colour per project on every screen, the logo. Only constant colours: no colour is derived
// from another, so the code holds on every Flutter the app is built with.
import 'package:flutter/material.dart';

class Look {
  static const amber = Color(0xFFF5A524);
  static const amberSoft = Color(0x33F5A524);
  static const amberLine = Color(0xB3F5A524);
  static const green = Color(0xFF34C759);
  static const greenSoft = Color(0x2E34C759);
  static const red = Color(0xFFFF453A);
  static const redSoft = Color(0x2EFF453A);
  static const orange = Color(0xFFFF9F0A);
  static const orangeSoft = Color(0x2EFF9F0A);
  static const grey = Color(0xFF8E8E93);
  static const greySoft = Color(0x268E8E93);
  static const blue = Color(0xFF4587F5);
  static const tile = Color(0xFF1B1F25);
  static const rail = Color(0xFF8C95A1);

  /// One colour per project (by its name among the sorted names, as on the Mac): no red, orange or green, which mean a
  /// problem, the heavy step and "working".
  static const palette = [
    Color(0xFF4587F5), Color(0xFFA36BF2), Color(0xFF29BAB8), Color(0xFFED6BB3),
    Color(0xFFBD8F61), Color(0xFF6BC7FA), Color(0xFF8F99B8), Color(0xFFD9C759),
  ];

  static bool dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  static Color page(BuildContext c) => dark(c) ? const Color(0xFF2B2B2B) : const Color(0xFFF4F4F4);
  static Color card(BuildContext c) => dark(c) ? const Color(0xFF3C3C3C) : Colors.white;
  static Color sidebar(BuildContext c) => dark(c) ? const Color(0xFF242424) : const Color(0xFFE9E9EB);
  static Color selected(BuildContext c) => dark(c) ? const Color(0xFF3A3A3C) : const Color(0xFFD6D6DA);
  static Color line(BuildContext c) => dark(c) ? const Color(0x1FFFFFFF) : const Color(0x1A000000);
  static Color field(BuildContext c) => dark(c) ? const Color(0xFF323234) : const Color(0xFFF0F0F2);
  static Color text(BuildContext c) => dark(c) ? const Color(0xFFEDEDED) : const Color(0xFF1D1D1F);
  static Color dim(BuildContext c) => dark(c) ? const Color(0x99FFFFFF) : const Color(0x8A000000);
  static Color faint(BuildContext c) => dark(c) ? const Color(0x66FFFFFF) : const Color(0x61000000);
}

const kRadius = BorderRadius.all(Radius.circular(14));
const kSmallRadius = BorderRadius.all(Radius.circular(7));
const kPillRadius = BorderRadius.all(Radius.circular(20));

/// A project's colour: by its place among the sorted names (the same on every page).
Color projectColor(List<String> names, String project) {
  final sorted = [...names]..sort();
  final i = sorted.indexOf(project);
  return i < 0 ? Look.grey : Look.palette[i % Look.palette.length];
}

/// A state's tone: green working, amber waits on the owner, red stopped, orange needs a look, grey calm.
enum Tone { good, mine, bad, warn, calm }

Color toneColor(Tone t) => switch (t) {
      Tone.good => Look.green,
      Tone.mine => Look.amber,
      Tone.bad => Look.red,
      Tone.warn => Look.orange,
      Tone.calm => Look.grey,
    };

Color toneSoft(Tone t) => switch (t) {
      Tone.good => Look.greenSoft,
      Tone.mine => Look.amberSoft,
      Tone.bad => Look.redSoft,
      Tone.warn => Look.orangeSoft,
      Tone.calm => Look.greySoft,
    };

Tone stateTone(String code) => switch (code) {
      'working' || 'starting' || 'gate' => Tone.good,
      'asks' => Tone.mine,
      'failing' || 'gatefail' => Tone.bad,
      'limit' || 'nosession' || 'notick' || 'held' => Tone.warn,
      _ => Tone.calm,
    };

IconData stateIcon(String code) => switch (code) {
      'working' || 'starting' => Icons.play_circle_outline,
      'asks' => Icons.question_answer_outlined,
      'failing' || 'gatefail' => Icons.error_outline,
      'limit' => Icons.hourglass_empty,
      'queued' => Icons.schedule,
      'gate' => Icons.checklist,
      'off' => Icons.pause_circle_outline,
      'idle' => Icons.nights_stay_outlined,
      _ => Icons.circle_outlined,
    };

/// A card: a little lighter than the page, rounded, with a hairline; tinted when it holds something for the owner.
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
          borderRadius: kRadius,
          border: Border.all(color: tint ?? Look.line(context), width: tint == null ? 1 : 1.5),
        ),
        child: child,
      );
}

/// A card's title, with what it means one tap away.
class CardTitle extends StatelessWidget {
  const CardTitle(this.text, {super.key, this.info, this.trailing});

  final String text;
  final String? info;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final title = Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(
        child: Text(text,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Look.text(context))),
      ),
      if (info != null) InfoMark(title: text, text: info!),
    ]);
    // 3.0.112: with a control on the right (the mode switch), a narrow card puts it on the next line instead of
    // running off the card (the Mac selftest's 800-pixel window ran 174 pixels over)
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: trailing == null
          ? title
          : Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [title, trailing!],
            ),
    );
  }
}

/// "i": what something means, in a small window (the Mac app's InfoButton).
class InfoMark extends StatelessWidget {
  const InfoMark({super.key, required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: kPillRadius,
        onTap: () => showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(title),
            content: SizedBox(width: 420, child: Text(text)),
            actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Icon(Icons.info_outline, size: 14, color: Look.dim(context)),
        ),
      );
}

/// A page's head: its title, a line under it, and what belongs on its right.
class PageHeader extends StatelessWidget {
  const PageHeader(this.title, {super.key, this.subtitle = '', this.trailing, this.leading});

  final String title;
  final String subtitle;
  final Widget? trailing;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (leading != null) ...[leading!, const SizedBox(width: 10)],
                Flexible(
                  child: Text(title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Look.text(context))),
                ),
              ]),
              if (subtitle.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(subtitle, maxLines: 2, style: TextStyle(fontSize: 13, color: Look.dim(context))),
                ),
            ]),
          ),
          if (trailing != null) Padding(padding: const EdgeInsets.only(left: 12), child: trailing!),
        ]),
      );
}

/// A small rounded label: a project's state, a count, a tag.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.icon, this.color, this.background});

  final String text;
  final IconData? icon;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? Look.dim(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: background ?? Look.field(context), borderRadius: kPillRadius),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 12, color: fg), const SizedBox(width: 4)],
        Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: fg)),
      ]),
    );
  }
}

/// A project's state as a pill in its tone.
class StatePill extends StatelessWidget {
  const StatePill({super.key, required this.code, required this.title});

  final String code;
  final String title;

  @override
  Widget build(BuildContext context) {
    final t = stateTone(code);
    return Pill(title, icon: stateIcon(code), color: t == Tone.calm ? Look.dim(context) : toneColor(t), background: toneSoft(t));
  }
}

/// A project's coloured dot.
class Dot extends StatelessWidget {
  const Dot(this.color, {super.key, this.size = 9});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

/// The Mac's segmented control: a row of choices, the picked one raised.
class Seg<T> extends StatelessWidget {
  const Seg({super.key, required this.value, required this.items, required this.onPick, this.keyPrefix = ''});

  final T value;
  final List<(T, String)> items;
  final void Function(T v) onPick;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(color: Look.field(context), borderRadius: kSmallRadius),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (v, label) in items)
            InkWell(
              key: keyPrefix.isEmpty ? null : Key('$keyPrefix-$v'),
              borderRadius: kSmallRadius,
              onTap: v == value ? null : () => onPick(v),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(color: v == value ? Look.selected(context) : null, borderRadius: kSmallRadius),
                child: Text(label,
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: v == value ? FontWeight.w600 : FontWeight.w400,
                        color: v == value ? Look.text(context) : Look.dim(context))),
              ),
            ),
        ]),
      );
}

/// A number with what it counts, as on the Mac's "Bu hafta" card.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.value, required this.title, required this.icon});

  final String value;
  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Look.field(context), borderRadius: kSmallRadius),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, size: 12, color: Look.dim(context)),
              const SizedBox(width: 4),
              Flexible(child: Text(title, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: Look.dim(context)))),
            ]),
            const SizedBox(height: 6),
            Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: Look.text(context))),
          ]),
        ),
      );
}

/// A small flat button of the Mac's kind ("Cevapla", "Reviewer'a yaz", "Şimdi başlat").
class SmallButton extends StatelessWidget {
  const SmallButton(this.label, {super.key, this.icon, this.onPressed, this.accent = false, this.danger = false});

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool accent;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final fg = onPressed == null
        ? Look.faint(context)
        : danger
            ? Look.red
            : accent
                ? Colors.black
                : Look.text(context);
    return Material(
      color: accent && onPressed != null ? Look.amber : Look.field(context),
      borderRadius: kSmallRadius,
      child: InkWell(
        borderRadius: kSmallRadius,
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 14, color: fg), const SizedBox(width: 5)],
            Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: fg)),
          ]),
        ),
      ),
    );
  }
}

/// The logo: a staff of three project lanes, the heavy lock across them as a bar line, the step whose turn it is as a
/// note (the Mac app's LogoMark).
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(size, size), painter: _LogoPainter());
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 100;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, 100 * k, 100 * k), Radius.circular(24 * k)),
        Paint()..color = Look.tile);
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
