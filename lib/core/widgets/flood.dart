/// The final design's parts (Dec 2026, "Option C — light and colourful"),
/// drawn from the design-system board in docs/design/mobile-final-2026-12.
///
/// Light page washed with four soft colour blobs, white 22px cards on a soft
/// blue shadow, blue-to-violet gradient buttons, pastel fact tiles, and a dark
/// floating tab bar with a mint active circle. Colour decorates; a label or an
/// icon always carries the meaning.
library;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

abstract final class Fx {
  /// Page base under the blobs.
  static const page = Color(0xFFF5F7FF);

  /// The dark floating tab bar.
  static const navBar = Color(0xFF0F1A3D);

  /// Card shadow: `0 4px 16px rgba(39,60,140,.08)`.
  static const cardShadow = [
    BoxShadow(color: Color(0x14273C8C), blurRadius: 16, offset: Offset(0, 4)),
  ];

  /// Small white controls (icon boxes, chips): `0 4px 14px rgba(39,60,140,.1)`.
  static const softShadow = [
    BoxShadow(color: Color(0x1A273C8C), blurRadius: 14, offset: Offset(0, 4)),
  ];

  static const cardRadius = BorderRadius.all(Radius.circular(22));

  /// Primary action: blue to violet.
  static const apply = LinearGradient(colors: [C.brand500, C.violet500]);

  /// The headline action (Login, Build my CV): blue, violet, pink.
  static const hero = LinearGradient(
    colors: [C.brand500, C.violet500, C.pink500],
    stops: [0, .58, 1],
  );

  /// Room under scrolling content for the floating tab bar.
  static const navClearance = 112.0;

  static const divider = Color(0xFFEEF0F6);
  static const sunk = Color(0xFFF4F6FB);
}

/// The light page with its four colour blobs (blue top-left, violet top-right,
/// pink mid-right, green lower-left). Paint-only, so it costs nothing to scroll.
class FloodBackground extends StatelessWidget {
  const FloodBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: const _Blobs(), child: child);
  }
}

class _Blobs extends CustomPainter {
  const _Blobs();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Fx.page);
    void blob(Offset c, double r, Color color) {
      final rect = Rect.fromCircle(center: c, radius: r);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
            stops: const [0, .7],
          ).createShader(rect),
      );
    }

    final w = size.width;
    blob(Offset.zero, 360, const Color(0x666892FF));
    blob(Offset(w, 30), 330, const Color(0x5CB280FF));
    blob(Offset(w, 900), 320, const Color(0x24FF8CBE));
    blob(const Offset(0, 1300), 340, const Color(0x297EF29A));
  }

  @override
  bool shouldRepaint(_Blobs oldDelegate) => false;
}

/// White 22px card on the soft blue shadow. [accent] draws the 4px left bar the
/// job cards use.
class FloodCard extends StatelessWidget {
  const FloodCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin,
    this.onTap,
    this.accent,
    this.color = C.surface,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Color? accent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    Widget body = Padding(padding: padding, child: child);
    if (accent != null) {
      body = Stack(
        children: [
          body,
          Positioned(
            left: 0,
            top: 16,
            bottom: 16,
            child: Container(
              width: 4,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
              ),
            ),
          ),
        ],
      );
    }
    return Container(
      margin: margin,
      decoration: BoxDecoration(color: color, borderRadius: Fx.cardRadius, boxShadow: Fx.cardShadow),
      child: Material(
        color: Colors.transparent,
        borderRadius: Fx.cardRadius,
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? body : InkWell(onTap: onTap, child: body),
      ),
    );
  }
}

/// The 40px white rounded square used for back, share, bell and other header
/// buttons. Tappable area is the full 44px floor.
class FloodIconBox extends StatelessWidget {
  const FloodIconBox({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.color = C.ink900,
    this.badge = 0,
    this.background = C.surface,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color color;
  final int badge;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: badge > 0 ? '$label, $badge unread' : label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 26,
        child: SizedBox(
          width: Touch.primary,
          height: Touch.primary,
          child: Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: Fx.softShadow,
                  ),
                  child: Icon(icon, size: 20, color: color),
                ),
                if (badge > 0)
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: C.cta500,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: Text(
                        badge > 99 ? '99+' : '$badge',
                        textScaler: TextScaler.noScaling,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Gradient pill button. [hero] uses the three-colour gradient (Login, Build
/// my CV); otherwise blue to violet (Apply, Search).
class FloodButton extends StatelessWidget {
  const FloodButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingArrow = false,
    this.height = Touch.primary,
    this.hero = false,
    this.loading = false,
    this.fontSize = 14.5,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool trailingArrow;
  final double height;
  final bool hero;
  final bool loading;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled || loading ? 1 : .5,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            gradient: hero ? Fx.hero : Fx.apply,
            borderRadius: R.brPill,
            boxShadow: const [
              BoxShadow(color: Color(0x4D5B6CF9), blurRadius: 18, offset: Offset(0, 8)),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: R.brPill,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? onPressed : null,
              child: Center(
                child: loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (icon != null) ...[
                            Icon(icon, size: 18, color: Colors.white),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: Fonts.display,
                                fontSize: fontSize,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          if (trailingArrow) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.arrow_forward_rounded, size: 18, color: Colors.white),
                          ],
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

/// White pill with a light-blue outline and blue text — the secondary action.
class FloodOutlineButton extends StatelessWidget {
  const FloodOutlineButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = Touch.primary,
    this.color = C.brand500,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          backgroundColor: C.surface,
          side: const BorderSide(color: Color(0xFFC9D6FF), width: 1.5),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          textStyle: const TextStyle(fontFamily: Fonts.display, fontSize: 14, fontWeight: FontWeight.w800),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 17), const SizedBox(width: 6)],
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
    );
  }
}

/// Small coloured pill: location, salary, experience, status.
class FloodPill extends StatelessWidget {
  const FloodPill(
    this.text, {
    super.key,
    this.background = const Color(0xFFF1F3F9),
    this.foreground = C.ink700,
    this.icon,
    this.semanticsLabel,
  });

  final String text;
  final Color background;
  final Color foreground;
  final IconData? icon;
  final String? semanticsLabel;

  static const blue = (bg: C.brand50, fg: C.brand600);
  static const green = (bg: Color(0xFFE8F6EA), fg: C.ok600);
  static const amber = (bg: Color(0xFFFFF4D6), fg: C.warn600);
  static const pink = (bg: Color(0xFFFFE8F0), fg: Color(0xFFC2275F));
  static const violet = (bg: Color(0xFFF2ECFF), fg: C.violet600);
  static const teal = (bg: Color(0xFFE1F5F3), fg: Color(0xFF0B7D77));
  static const grey = (bg: Color(0xFFF1F3F9), fg: C.ink700);

  factory FloodPill.tone(
    String text,
    ({Color bg, Color fg}) tone, {
    Key? key,
    IconData? icon,
    String? semanticsLabel,
  }) =>
      FloodPill(
        text,
        key: key,
        background: tone.bg,
        foreground: tone.fg,
        icon: icon,
        semanticsLabel: semanticsLabel,
      );

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      constraints: const BoxConstraints(minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: background, borderRadius: R.brPill),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 12, color: foreground), const SizedBox(width: 4)],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: foreground, height: 1.2),
            ),
          ),
        ],
      ),
    );
    if (semanticsLabel == null) return pill;
    return Semantics(label: '$semanticsLabel: $text', excludeSemantics: true, child: pill);
  }
}

/// Pastel fact tile: a small label over a bold value (job detail's six facts).
class FloodFactTile extends StatelessWidget {
  const FloodFactTile({super.key, required this.label, required this.value, required this.tone});

  final String label;
  final String value;
  final ({Color bg, Color fg}) tone;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF5F6889))),
            const SizedBox(height: 3),
            Text(
              value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: Fonts.display,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: tone.fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Screen title row: big Jakarta title on the left, actions on the right.
class FloodTitleBar extends StatelessWidget {
  const FloodTitleBar({super.key, required this.title, this.actions = const [], this.leading});

  final String title;
  final List<Widget> actions;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 14, 0),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 6)],
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: Fonts.display,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.2,
                  color: C.ink900,
                ),
              ),
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// Section heading: bold title, optional muted count, optional subtitle, and a
/// blue action link on the right.
class FloodSection extends StatelessWidget {
  const FloodSection({
    super.key,
    required this.title,
    this.count,
    this.subtitle,
    this.action,
    this.onAction,
    this.icon,
    this.padding = const EdgeInsets.fromLTRB(20, 24, 12, 0),
  });

  final String title;
  final String? count;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;
  final Widget? icon;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        if (icon != null) WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: const EdgeInsets.only(right: 6), child: icon)),
                        TextSpan(text: title),
                        if (count != null)
                          TextSpan(
                            text: '  ($count)',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.ink500),
                          ),
                      ],
                    ),
                    style: const TextStyle(
                      fontFamily: Fonts.display,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: C.ink900,
                    ),
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: const TextStyle(fontSize: 12, color: C.ink500)),
                ],
              ],
            ),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                minimumSize: const Size(Touch.primary, Touch.min),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                foregroundColor: C.brand500,
                textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              child: Text(action!),
            ),
        ],
      ),
    );
  }
}

/// One bar of a "how many" chart: label, gradient bar scaled to [max], count.
class FloodBarRow extends StatelessWidget {
  const FloodBarRow({
    super.key,
    required this.label,
    required this.value,
    required this.max,
    required this.colors,
    this.badge,
    this.onTap,
    this.valueLabel,
  });

  final String label;
  final int value;
  final int max;
  final List<Color> colors;
  final String? badge;
  final VoidCallback? onTap;

  /// Shown instead of the number, e.g. "50+" when the count is a floor.
  final String? valueLabel;

  @override
  Widget build(BuildContext context) {
    final shown = valueLabel ?? '$value';
    final frac = max <= 0 ? 0.0 : (value / max).clamp(0.04, 1.0);
    return Semantics(
      button: onTap != null,
      label: '$label: $shown jobs',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: R.brMd,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Touch.min),
          child: Row(
            children: [
              SizedBox(
                width: 118,
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.ink900),
                      ),
                    ),
                    if (badge != null) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(color: const Color(0xFFE8F6EA), borderRadius: R.brPill),
                        child: Text(
                          badge!,
                          style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: C.ok600),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) => Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: c.maxWidth * frac,
                      height: 8,
                      decoration: BoxDecoration(gradient: LinearGradient(colors: colors), borderRadius: R.brPill),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 40,
                child: Text(
                  shown,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontFamily: Fonts.display,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: colors.last,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The bar colours the design cycles through, in order.
  static const palette = <List<Color>>[
    [C.brand500, Color(0xFF5B6CF9)],
    [C.violet500, Color(0xFFB280FF)],
    [C.teal500, Color(0xFF34C3A5)],
    [C.pink500, Color(0xFFFF8CBE)],
    [C.amber500, Color(0xFFF4B400)],
    [C.sky500, Color(0xFF5DB8F5)],
  ];
}

/// Initials tile with a gradient fill, the logo stand-in on cards.
class FloodInitials extends StatelessWidget {
  const FloodInitials({super.key, required this.name, required this.colors, this.size = 44});

  final String name;
  final List<Color> colors;
  final double size;

  static String initialsOf(String name) {
    final words = name.split(RegExp(r'[\s&.,-]+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) return words.first.substring(0, words.first.length.clamp(1, 2)).toUpperCase();
    return (words[0][0] + words[1][0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * .32),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
        ),
        child: Text(
          initialsOf(name),
          style: TextStyle(
            fontFamily: Fonts.display,
            fontSize: size * .32,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  /// Gradient pairs for initials tiles, matched to the accent bar colours.
  static const gradients = <List<Color>>[
    [C.violet500, Color(0xFF5B2FD6)],
    [Color(0xFFF4B400), Color(0xFFE07A00)],
    [C.teal500, Color(0xFF0B7D77)],
    [C.sky500, C.brand700],
    [C.pink500, Color(0xFFA8235A)],
    [C.brand500, C.brand700],
  ];
}

/// The dark floating tab bar with the mint circle behind the active icon.
class FloodNavBar extends StatelessWidget {
  const FloodNavBar({super.key, required this.items, required this.selectedIndex, required this.onSelected});

  final List<({IconData icon, String label})> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottom > 0 ? bottom : 18),
      child: Container(
        height: 66,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: Fx.navBar,
          borderRadius: BorderRadius.circular(33),
          boxShadow: const [BoxShadow(color: Color(0x610B1430), blurRadius: 36, offset: Offset(0, 14))],
        ),
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(child: _FloodNavItem(item: items[i], selected: i == selectedIndex, onTap: () => onSelected(i))),
          ],
        ),
      ),
    );
  }
}

class _FloodNavItem extends StatelessWidget {
  const _FloodNavItem({required this.item, required this.selected, required this.onTap});

  final ({IconData icon, String label}) item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      item.label,
      maxLines: 1,
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
      style: TextStyle(
        fontSize: 10,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
        color: selected ? Colors.white : Colors.white.withValues(alpha: .62),
      ),
    );
    return Semantics(
      selected: selected,
      button: true,
      label: item.label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 32,
        child: SizedBox(
          height: 66,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (selected)
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(color: C.mint, shape: BoxShape.circle),
                  child: Icon(item.icon, size: 20, color: C.night),
                )
              else
                Icon(item.icon, size: 22, color: Colors.white.withValues(alpha: .7)),
              SizedBox(height: selected ? 2 : 4),
              FittedBox(fit: BoxFit.scaleDown, child: label),
            ],
          ),
        ),
      ),
    );
  }
}
