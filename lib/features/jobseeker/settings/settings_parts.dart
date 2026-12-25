/// The pieces the pushed (non-tab) screens of the final design share: the page
/// with its back box and title, the grouped list card with icon-tile rows, the
/// uppercase group label and the green toggle.
///
/// Used by Settings, Job alerts, Notification preferences, Updates and the
/// assistant. Everything here is presentation; no screen's behaviour lives in
/// this file.
library;

import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/flood.dart';

/// The gradient pairs the icon tiles wear, as the design boards draw them.
abstract final class TileGrad {
  static const amber = [Color(0xFFF4B400), C.amber500];
  static const blue = [C.brand500, Color(0xFF4A7CF7)];
  static const teal = [C.teal500, Color(0xFF0B7D77)];
  static const violet = [C.violet500, Color(0xFF6E38E8)];
  static const pink = [C.pink500, Color(0xFFC2275F)];
  static const green = [C.ok500, Color(0xFF1F7A22)];
  static const sky = [C.sky500, Color(0xFF1739A8)];
  static const red = [C.bad500, C.bad600];

  /// In list order, for things the server lists (events, alerts).
  static const cycle = [blue, violet, teal, amber, pink, sky, green];
}

/// A pushed route on the light page: the colour blobs behind a transparent
/// Scaffold, so the page also shows under the keyboard.
class FloodPage extends StatelessWidget {
  const FloodPage({
    super.key,
    required this.header,
    required this.body,
    this.floatingActionButton,
    this.bottom,
  });

  final Widget header;
  final Widget body;
  final Widget? floatingActionButton;

  /// Pinned under the body, outside the safe-area padding at the top.
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    return FloodBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: floatingActionButton,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              header,
              Expanded(child: body),
              ?bottom,
            ],
          ),
        ),
      ),
    );
  }
}

/// The white back box. Carries a "Back" tooltip so it is the screen's back
/// button to assistive tech and to `tester.pageBack()` alike.
class FloodBackBox extends StatelessWidget {
  const FloodBackBox({super.key});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Back',
      excludeFromSemantics: true,
      child: FloodIconBox(
        icon: Icons.chevron_left_rounded,
        label: 'Back',
        onTap: () => Navigator.of(context).maybePop(),
      ),
    );
  }
}

/// Back box, an optional tile, the 22px title with a muted line under it, and
/// actions on the right.
class PushedHeader extends StatelessWidget {
  const PushedHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.titleSize = 22,
  });

  final String title;
  final Widget? subtitle;
  final Widget? leading;
  final List<Widget> actions;
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 12, 4),
      child: Row(
        children: [
          const FloodBackBox(),
          const SizedBox(width: 8),
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: Fonts.display,
                      fontSize: titleSize,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.2,
                      color: C.ink900,
                    ),
                  ),
                ),
                if (subtitle != null)
                  DefaultTextStyle.merge(
                    style: const TextStyle(fontSize: 12.5, color: C.ink500),
                    child: subtitle!,
                  ),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// "JOB SEARCH", "PRIVACY": the small spaced capitals over a group.
class GroupLabel extends StatelessWidget {
  const GroupLabel(this.text, {super.key, this.padding = const EdgeInsets.fromLTRB(22, 20, 22, 8)});

  final String text;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Semantics(
        header: true,
        child: Text(
          text.toUpperCase(),
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.15,
            color: C.ink500,
          ),
        ),
      ),
    );
  }
}

/// The 38px rounded tile with a white icon on a gradient (or a flat wash).
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    this.colors = TileGrad.blue,
    this.size = 38,
    this.wash,
    this.iconColor = Colors.white,
  });

  final IconData icon;
  final List<Color> colors;
  final double size;

  /// A flat background instead of the gradient (the sign-out tile).
  final Color? wash;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: wash,
          gradient: wash == null
              ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors)
              : null,
          borderRadius: BorderRadius.circular(size * .32),
        ),
        child: Icon(icon, size: size * .5, color: iconColor),
      ),
    );
  }
}

/// The white grouped list: rows separated by a hairline.
class GroupCard extends StatelessWidget {
  const GroupCard({super.key, required this.children, this.margin = const EdgeInsets.symmetric(horizontal: 16)});

  final List<Widget> children;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return FloodCard(
      margin: margin,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (i, c) in children.indexed) ...[
            if (i > 0) const Divider(height: 1, thickness: 1, color: Fx.divider),
            c,
          ],
        ],
      ),
    );
  }
}

/// One row of a [GroupCard]: icon tile, title, optional subtitle, and a
/// chevron (when tappable) or [trailing].
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.tile,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.titleColor = C.ink900,
    this.chevron = true,
  });

  final Widget tile;
  final String title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color titleColor;

  /// Draw the chevron when the row is tappable and has no [trailing].
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final end = trailing ??
        (onTap != null && chevron ? const Icon(Icons.chevron_right_rounded, color: C.ink400, size: 22) : null);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                tile,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: titleColor),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 1),
                        DefaultTextStyle.merge(
                          style: const TextStyle(fontSize: 11.5, color: C.ink500, height: 1.35),
                          child: subtitle!,
                        ),
                      ],
                    ],
                  ),
                ),
                if (end != null) ...[const SizedBox(width: 8), end],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The design's green toggle.
class FloodSwitch extends StatelessWidget {
  const FloodSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Switch(
      value: value,
      onChanged: onChanged,
      activeTrackColor: C.ok500,
      inactiveTrackColor: const Color(0xFFD9DEEA),
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    );
  }
}
