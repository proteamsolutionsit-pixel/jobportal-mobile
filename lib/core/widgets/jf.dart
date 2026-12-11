/// The redesign's shared pieces (Dec 2026), drawn to match the live
/// jobsflood.com web app — see `docs/design/mobile-redesign-2026-12/` in the
/// ecosystem root for the approved screens they come from.
///
/// Everything here is visual. None of it fetches, decides or formats data:
/// a figure handed to one of these was read from the server by the caller.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../utils/format.dart';
import 'common.dart';

// ---------------------------------------------------------------------------
// Gradient panels
// ---------------------------------------------------------------------------

/// White 1px dots on a 16px grid — the web's `.dots` texture. Decoration only.
class JfDots extends CustomPainter {
  const JfDots({this.opacity = 0.14, this.step = 16});

  final double opacity;
  final double step;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: opacity);
    for (var y = step / 2; y < size.height; y += step) {
      for (var x = step / 2; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1, paint);
      }
    }
  }

  @override
  bool shouldRepaint(JfDots oldDelegate) =>
      oldDelegate.opacity != opacity || oldDelegate.step != step;
}

/// The brand hero: solid brand-500, the 110° sweep over it, and the dot grid.
/// Used as a card (rounded) or a full-bleed band (`radius: BorderRadius.zero`).
///
/// **Contrast.** White body copy sits on brand-600 → brand-500 → indigo; the
/// lightest point is brand-500 (#275DF5), where white is 4.9:1 — AA for body
/// text. Secondary copy is white at 88% or more.
class JfGradientCard extends StatelessWidget {
  const JfGradientCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = R.brXl,
    this.gradient = Gradients.brand,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius radius;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: radius,
      child: DecoratedBox(
        decoration: const BoxDecoration(color: C.brand500),
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(decoration: BoxDecoration(gradient: gradient)),
            ),
            const Positioned.fill(
              child: ExcludeSemantics(child: CustomPaint(painter: JfDots(opacity: 0.12))),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

/// A headline with one highlighted word in mint: "Search every open *role*".
class JfHeadline extends StatelessWidget {
  const JfHeadline({
    super.key,
    required this.lead,
    this.highlight = '',
    this.tail = '',
    this.fontSize = 23,
    this.color = Colors.white,
    this.weight = FontWeight.w700,
  });

  final String lead;
  final String highlight;
  final String tail;
  final double fontSize;
  final Color color;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: lead),
            if (highlight.isNotEmpty)
              TextSpan(
                text: highlight,
                style: const TextStyle(color: C.mint),
              ),
            if (tail.isNotEmpty) TextSpan(text: tail),
          ],
        ),
        style: TextStyle(
          fontFamily: Fonts.display,
          fontSize: fontSize,
          fontWeight: weight,
          height: 1.2,
          letterSpacing: -0.2,
          color: color,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Cards and dividers
// ---------------------------------------------------------------------------

/// A white card: 1px line border, 14 radius, the faint web shadow.
class JfCard extends StatelessWidget {
  const JfCard({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.color = C.surface,
    this.borderColor = C.line,
    this.radius = R.brXl,
    this.onTap,
    this.edge,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color borderColor;
  final BorderRadius radius;
  final VoidCallback? onTap;

  /// A 4px bar down the leading edge — the web's `.jobcard::before`, in the
  /// employer's or the stage's colour. A Stack rather than a left border,
  /// because Flutter refuses a border of mixed colours on a rounded box.
  final Color? edge;

  @override
  Widget build(BuildContext context) {
    Widget body = Padding(padding: padding, child: child);
    if (edge != null) {
      body = Stack(
        children: [
          Positioned(left: 0, top: 0, bottom: 0, child: Container(width: 4, color: edge)),
          body,
        ],
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: radius,
        border: Border.all(color: borderColor),
        boxShadow: Shadows.card,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? body : InkWell(onTap: onTap, child: body),
      ),
    );
  }
}

/// A 1px dashed rule — the web card footer's `border-top: 1px dashed`.
class JfDashedDivider extends StatelessWidget {
  const JfDashedDivider({super.key, this.color = C.lineStrong});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 1,
      width: double.infinity,
      child: CustomPaint(painter: _Dashes(color)),
    );
  }
}

class _Dashes extends CustomPainter {
  const _Dashes(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, 0.5), Offset(math.min(x + 3, size.width), 0.5), p);
    }
  }

  @override
  bool shouldRepaint(_Dashes oldDelegate) => oldDelegate.color != color;
}

// ---------------------------------------------------------------------------
// Pills, chips and titles
// ---------------------------------------------------------------------------

/// A pill's wash and ink. Named for what the web's `.jmeta--*` classes use.
typedef PillTone = ({Color bg, Color fg});

abstract final class Pills {
  static const blue = (bg: C.brand50, fg: C.brand600);
  static const green = (bg: Color(0xFFE8F6EA), fg: C.ok600);
  static const amber = (bg: Color(0xFFFFF4D6), fg: C.warn600);
  static const sky = (bg: Color(0xFFE4F3FD), fg: Color(0xFF0B6BB0));
  static const violet = (bg: C.violet50, fg: C.violet600);
  static const teal = (bg: C.teal50, fg: Color(0xFF0A7B74));
  static const grey = (bg: Color(0xFFF1F1F5), fg: C.ink700);
  static const red = (bg: Color(0xFFFFE7E2), fg: C.cta600);

  /// One hue per portal track, as `.jmeta--lvl-*` has them.
  static PillTone level(String level) => switch (level) {
    'fresher' => teal,
    'unskilled' => amber,
    _ => blue,
  };
}

/// A small tinted pill: "0 - 2 yrs", "₹ Not disclosed", "Mumbai".
///
/// Colour is decorative; the label always carries the meaning.
class JfPill extends StatelessWidget {
  const JfPill(this.label, {super.key, this.tone = Pills.blue, this.icon, this.semanticsLabel});

  final String label;
  final PillTone tone;

  /// Drawn before the label — the rupee before a salary. An icon rather than
  /// the ₹ glyph, which not every bundled face carries.
  final IconData? icon;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 12,
      height: 1.25,
      fontWeight: FontWeight.w600,
      color: tone.fg,
    );
    final pill = Container(
      constraints: const BoxConstraints(minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: tone.bg, borderRadius: R.brPill),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 13, color: tone.fg), const SizedBox(width: 4)],
          Flexible(
            child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: style),
          ),
        ],
      ),
    );
    if (semanticsLabel == null) return pill;
    return Semantics(label: semanticsLabel, child: pill);
  }
}

/// The job reference chip: "JF-000123", small, muted, tabular.
class JfRefChip extends StatelessWidget {
  const JfRefChip(this.code, {super.key});
  final String code;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Job reference $code',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: C.surfaceSunk,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: C.lineStrong),
        ),
        child: Text(
          code,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: C.ink500,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

/// A skill, outlined in brand blue — the job detail's "Key skills".
class JfSkillChip extends StatelessWidget {
  const JfSkillChip(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F7FF),
        borderRadius: R.brPill,
        border: Border.all(color: C.brand200),
      ),
      child: Text(label, style: const TextStyle(fontSize: 12.5, color: C.brand600, height: 1.25)),
    );
  }
}

/// A section heading with the 4px blue→violet bar (or the lighter sub-bar).
class JfSectionTitle extends StatelessWidget {
  const JfSectionTitle(this.title, {super.key, this.sub = false, this.trailing});

  final String title;

  /// A sub-heading inside a card: smaller, with a flat light-blue bar.
  final bool sub;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: sub ? 14 : 18,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(2),
            color: sub ? C.brand300 : null,
            gradient: sub ? null : Gradients.bar,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: TextStyle(
                fontFamily: Fonts.display,
                fontSize: sub ? 15 : 17,
                fontWeight: FontWeight.w600,
                color: C.ink900,
                height: 1.3,
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// A grey key/value row — the job detail's facts table.
class JfFactRow extends StatelessWidget {
  const JfFactRow(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    const cell = BoxDecoration(color: C.page, borderRadius: BorderRadius.all(Radius.circular(6)));
    return MergeSemantics(
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 110,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: cell,
              child: Text(label, style: const TextStyle(fontSize: 13, color: C.ink500)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                decoration: cell,
                child: Text(value, style: const TextStyle(fontSize: 13, color: C.ink900)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An uppercase eyebrow: "✦ AI-POWERED JOB MATCHING".
class JfEyebrow extends StatelessWidget {
  const JfEyebrow(this.text, {super.key, this.color = C.violet500, this.sparkle = true});
  final String text;
  final Color color;
  final bool sparkle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (sparkle) ...[JfSparkle(size: 11, color: color), const SizedBox(width: 5)],
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.4,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

/// The four-point sparkle the web uses for "AI" — drawn, not a font glyph, so
/// it is the same shape on every platform.
class JfSparkle extends StatelessWidget {
  const JfSparkle({super.key, this.size = 10, this.color = Colors.white});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _Sparkle(color)),
      ),
    );
  }
}

class _Sparkle extends CustomPainter {
  const _Sparkle(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    // M12 0l2.6 9.4L24 12l-9.4 2.6L12 24l-2.6-9.4L0 12l9.4-2.6z
    final path = Path()
      ..moveTo(12 * s, 0)
      ..lineTo(14.6 * s, 9.4 * s)
      ..lineTo(24 * s, 12 * s)
      ..lineTo(14.6 * s, 14.6 * s)
      ..lineTo(12 * s, 24 * s)
      ..lineTo(9.4 * s, 14.6 * s)
      ..lineTo(0, 12 * s)
      ..lineTo(9.4 * s, 9.4 * s)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Sparkle oldDelegate) => oldDelegate.color != color;
}

// ---------------------------------------------------------------------------
// Buttons
// ---------------------------------------------------------------------------

/// An outlined pill: Share, Build resume, Edit details. Grey by default; pass
/// [color] for the blue variant.
class JfOutlinePill extends StatelessWidget {
  const JfOutlinePill({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color = C.ink700,
    this.borderColor = C.ink500,
    this.height = 40,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color color;
  final Color borderColor;
  final double height;

  @override
  Widget build(BuildContext context) {
    final style = OutlinedButton.styleFrom(
      minimumSize: Size(Touch.min, height),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      foregroundColor: color,
      side: BorderSide(color: borderColor),
      shape: const StadiumBorder(),
      textStyle: const TextStyle(
        fontFamily: Fonts.display,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    );
    if (icon == null) {
      return OutlinedButton(onPressed: onPressed, style: style, child: Text(label));
    }
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: style,
      icon: Icon(icon, size: 16),
      label: Text(label),
    );
  }
}

/// The floating violet "Ask" pill, above the bottom navigation on Dashboard
/// and Jobs. Opens the assistant.
class JfAskButton extends StatelessWidget {
  const JfAskButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Ask the assistant',
      button: true,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: Gradients.ask,
          borderRadius: R.brPill,
          boxShadow: [
            BoxShadow(color: const Color(0xFF5B6CF9).withValues(alpha: 0.4), blurRadius: 24),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onPressed,
            customBorder: const StadiumBorder(),
            child: Container(
              height: Touch.primary,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.rotate(
                    angle: math.pi / 4,
                    child: Container(width: 10, height: 10, color: Colors.white),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Ask',
                    style: TextStyle(
                      fontFamily: Fonts.display,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Figures
// ---------------------------------------------------------------------------

/// A progress ring with the figure in the middle — the profile-strength dial.
/// [percent] is the server's `profile_completeness`; nothing here computes it.
class JfRing extends StatelessWidget {
  const JfRing({
    super.key,
    required this.percent,
    this.size = 44,
    this.track = const Color(0xFFF1E6CF),
    this.fill = C.bad500,
    this.center = C.surface,
  });

  final int percent;
  final double size;
  final Color track;
  final Color fill;
  final Color center;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Profile $percent% complete',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _Ring(percent.clamp(0, 100) / 100, track, fill, center, size * 0.09),
          child: Center(
            child: Text(
              '$percent',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontFamily: Fonts.display,
                fontSize: size * 0.3,
                fontWeight: FontWeight.w700,
                color: C.ink900,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  const _Ring(this.value, this.track, this.fill, this.center, this.stroke);
  final double value;
  final Color track;
  final Color fill;
  final Color center;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    canvas.drawCircle(c, r, Paint()..color = track);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      2 * math.pi * value,
      true,
      Paint()..color = fill,
    );
    canvas.drawCircle(c, r - stroke, Paint()..color = center);
  }

  @override
  bool shouldRepaint(_Ring o) =>
      o.value != value || o.track != track || o.fill != fill || o.center != center;
}

/// A solid initials tile in an employer's tone: "TD" for Tata Digital.
class JfInitialsTile extends StatelessWidget {
  const JfInitialsTile({super.key, required this.name, this.size = 42, this.radius = 8});
  final String name;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final tone = Tones.of(toneOf(name));
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: tone.solid, borderRadius: BorderRadius.circular(radius)),
      alignment: Alignment.center,
      child: Text(
        initials(name),
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontFamily: Fonts.display,
          fontSize: size * 0.36,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// A status pill in the web's colours — applied blue, shortlisted green,
/// withdrawn grey.
class JfStatusPill extends StatelessWidget {
  const JfStatusPill({super.key, required this.label, required this.tone});
  final String label;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: tone.bg, borderRadius: R.brPill),
      child: Text(
        label,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: tone.fg),
      ),
    );
  }
}

/// A white bottom navigation bar with a top border; the active tab sits in a
/// light-blue rounded pill — the web nav's active style.
class JfBottomNav extends StatelessWidget {
  const JfBottomNav({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<({IconData icon, IconData active, String label})> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: C.surface,
        border: Border(top: BorderSide(color: C.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: _NavItem(
                    item: items[i],
                    selected: i == selectedIndex,
                    onTap: () => onSelected(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.item, required this.selected, required this.onTap});
  final ({IconData icon, IconData active, String label}) item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? C.brand500 : C.ink500;
    return Semantics(
      selected: selected,
      button: true,
      child: Align(
        heightFactor: 1,
        child: Material(
          color: selected ? C.brand50 : Colors.transparent,
          borderRadius: R.brLg,
          child: InkWell(
            onTap: onTap,
            borderRadius: R.brLg,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: Touch.primary, minWidth: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(selected ? item.active : item.icon, size: 23, color: color),
                    const SizedBox(height: 2),
                    // Shrunk to fit rather than cut off: five labels share a
                    // 360px phone, and past 1.3x text they no longer would.
                    // The icon and the semantics carry the tab either way.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        item.label,
                        maxLines: 1,
                        textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The white app bar with the full-colour wordmark, for the five main tabs.
/// Sub-screens use the theme's plain back-and-title AppBar instead.
class JfTopBar extends StatelessWidget implements PreferredSizeWidget {
  const JfTopBar({super.key, this.actions = const [], this.brandName = 'JobsFlood'});

  final List<Widget> actions;
  final String brandName;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      toolbarHeight: 56,
      titleSpacing: Sp.x4,
      automaticallyImplyLeading: false,
      title: Semantics(label: brandName, child: const BrandWordmark(height: 32)),
      actions: [
        ...actions,
        const SizedBox(width: Sp.x3),
      ],
    );
  }
}
