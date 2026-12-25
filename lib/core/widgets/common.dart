/// Shared building blocks: chips, logos, section cards, form scaffolding.
library;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../config/environment.dart';
import '../theme/tokens.dart';
import '../utils/format.dart';
import 'flood.dart';
import 'jf.dart';

/// A small status or attribute chip.
///
/// Colour is decorative here and **must never be the only carrier of meaning** —
/// every chip carries its label, and the tone is a reinforcement.
class Tag extends StatelessWidget {
  const Tag(
    this.label, {
    super.key,
    this.icon,
    this.background = C.surfaceSunk,
    this.foreground = C.ink700,
    this.border,
  });

  final String label;
  final IconData? icon;
  final Color background;
  final Color foreground;
  final Color? border;

  /// A chip coloured by its own text — the web's `.chip--tN`, via [toneOf], so a
  /// skill is the same colour in the app and on the site.
  factory Tag.tone(String label, {IconData? icon}) {
    final t = Tones.of(toneOf(label));
    return Tag(label, icon: icon, background: t.wash, foreground: t.ink, border: t.border);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Sp.x3, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: R.brPill,
        border: Border.all(color: border ?? Colors.transparent),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: foreground),
            const SizedBox(width: 5),
          ],
          // Flexible, not bare: a Tag laid out as a direct child of a Column
          // gets the full width constraint, and a long label ("No longer
          // accepting applications") overflowed it by 128px at 390px wide.
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A company logo, or its initial on a tinted square.
///
/// **Logos are public and cache normally** — unlike resumes, which are never
/// written to disk.
class CompanyLogo extends StatelessWidget {
  const CompanyLogo({
    super.key,
    this.path,
    required this.name,
    this.size = 44,
  });

  final String? path;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    // A solid tile in the employer's own tone with white initials — the
    // redesign's (and the web card's) mark, so a list of logo-less companies
    // is not a column of identical squares.
    // Final design (Dec 2026): a gradient tile in the employer's tone.
    final fallback = FloodInitials(
      name: name,
      size: size,
      colors: FloodInitials.gradients[(toneOf(name) - 1) % FloodInitials.gradients.length],
    );

    if (path == null || path!.isEmpty) return fallback;

    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .32),
      child: CachedNetworkImage(
        imageUrl: absoluteMediaUrl(path!),
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, _) => fallback,
        errorWidget: (_, _, _) => fallback,
      ),
    );
  }
}

/// A candidate's own photograph.
class Avatar extends StatelessWidget {
  const Avatar({super.key, this.path, required this.name, this.size = 56});

  final String? path;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    // The redesign's initials avatar: a red-orange disc with white letters,
    // as the web header draws the signed-in user.
    final fallback = Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(shape: BoxShape.circle, color: C.cta500),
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

    if (path == null || path!.isEmpty) return fallback;

    return ClipOval(
      child: CachedNetworkImage(
        imageUrl: absoluteMediaUrl(path!),
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, _) => fallback,
        errorWidget: (_, _, _) => fallback,
      ),
    );
  }
}

/// Resolve a stored media path against the API origin.
///
/// The server stores `uploads/photos/x.png` — relative, and relative to the API
/// host rather than to anything the app knows. Building it in one place stops
/// each screen guessing.
String absoluteMediaUrl(String path) {
  if (path.startsWith('http://') || path.startsWith('https://')) return path;
  final base = Env.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
  final rel = path.startsWith('/') ? path : '/$path';
  return '$base$rel';
}

/// A titled card. The mobile equivalent of the web's `.pcard`.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.actionLabel,
    this.onAction,
    this.icon,
    this.tone,
    this.padding = const EdgeInsets.all(Sp.x4),
  });

  final String title;
  final Widget child;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? icon;

  /// Kept for callers. The redesign draws every section title with the same
  /// blue→violet bar (the web's `.jdh`), so [icon] and [tone] no longer paint.
  final Tone? tone;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return JfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x3, Sp.x2, Sp.x2),
            child: JfSectionTitle(
              title,
              trailing: actionLabel != null && onAction != null
                  // 32px floor — this is the control that measured 29px on
                  // the web for the life of the project, because the audit's
                  // selector excluded a bare <a>.
                  ? TextButton(
                      onPressed: onAction,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, Touch.min),
                        padding: const EdgeInsets.symmetric(horizontal: Sp.x3),
                        shape: const StadiumBorder(),
                      ),
                      child: Text(actionLabel!),
                    )
                  : null,
            ),
          ),
          Padding(padding: padding.copyWith(top: padding.top == 0 ? 0 : Sp.x1), child: child),
        ],
      ),
    );
  }
}

/// A label/value row for read-only detail.
class DetailRow extends StatelessWidget {
  const DetailRow(this.label, this.value, {super.key, this.icon});

  final String label;
  final String value;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, size: 16, color: C.ink400),
            ),
            const SizedBox(width: Sp.x2),
          ],
          SizedBox(
            width: 118,
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                color: C.ink800,
                fontWeight: FontWeight.w500,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A full-width primary action with a busy state.
///
/// The busy state is not cosmetic: it is **how a double submit is prevented**,
/// and applying twice is not something the candidate can undo.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.icon,
    this.cta = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final IconData? icon;

  /// The red-orange CTA. **Reserved for the single most important action on a
  /// screen — Apply, Register. Using it anywhere else destroys its meaning.**
  final bool cta;

  @override
  Widget build(BuildContext context) {
    final glow = (cta ? C.cta500 : C.brand500).withValues(alpha: 0.3);
    return Container(
      width: double.infinity,
      height: Touch.primary + 4,
      // The pill's soft coloured shadow, as the designs draw it.
      decoration: BoxDecoration(
        borderRadius: R.brPill,
        boxShadow: busy || onPressed == null
            ? null
            : [BoxShadow(color: glow, blurRadius: 20)],
      ),
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        style: cta
            ? FilledButton.styleFrom(
                backgroundColor: C.cta500,
                foregroundColor: Colors.white,
                disabledBackgroundColor: C.cta500.withValues(alpha: 0.5),
                disabledForegroundColor: Colors.white70,
              )
            : null,
        child: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  valueColor: AlwaysStoppedAnimation(Colors.white),
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 18),
                    const SizedBox(width: Sp.x2),
                  ],
                  Text(label),
                ],
              ),
      ),
    );
  }
}

/// Show a message without inventing wording for it.
void showSnack(BuildContext context, String message, {bool bad = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: bad ? C.bad600 : C.ink800,
      ),
    );
}

/// A white icon on a solid tone — the web's `.tile__icon` and the profile
/// section icons.
class ToneBadge extends StatelessWidget {
  const ToneBadge({super.key, required this.icon, required this.tone, this.size = 34});

  final IconData icon;
  final Tone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tone.solid,
        borderRadius: R.brMd,
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: size * 0.53, color: Colors.white),
    );
  }
}

/// The brand gradient panel with its dot grid — the redesign's hero card.
/// A thin name for [JfGradientCard], kept because a dozen screens build one.
class GradientBanner extends StatelessWidget {
  const GradientBanner({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = R.brXl,
  });

  final Widget child;
  final EdgeInsets padding;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) =>
      JfGradientCard(padding: padding, radius: radius, child: child);
}

/// A coloured statistic tile — the web dashboard's `.tile.tile--{tone}`: a
/// tinted wash with a 4px edge in the tone, the label, the figure in the
/// tone's ink, and a solid icon square top right.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.tone,
    this.note,
    this.onTap,
  });

  final String label;

  /// Null while loading, which draws a placeholder rather than a 0 that reads
  /// like an answer.
  final String? value;
  final IconData icon;
  final Tone tone;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      label: value == null ? label : '$label: $value',
      excludeSemantics: true,
      child: Container(
        decoration: BoxDecoration(
          color: tone.wash,
          borderRadius: R.brLg,
          border: Border.all(color: tone.border),
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: R.brLg,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: Container(width: 4, color: tone.solid),
                ),
                Positioned(
                  right: 10,
                  top: 10,
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(color: tone.solid, borderRadius: R.brMd),
                    child: Icon(icon, size: 16, color: Colors.white),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x3, Sp.x3, Sp.x3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 36),
                        child: Text(
                          label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, height: 1.3, color: C.ink700),
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (value == null)
                        Container(
                          width: 36,
                          height: 26,
                          decoration: BoxDecoration(color: tone.border, borderRadius: R.brSm),
                        )
                      else
                        Text(
                          value!,
                          style: TextStyle(
                            fontFamily: Fonts.display,
                            fontSize: 26,
                            height: 1.15,
                            fontWeight: FontWeight.w700,
                            color: tone.ink,
                          ),
                        ),
                      if (note != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          note!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, color: C.ink500),
                        ),
                      ],
                    ],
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

/// One figure in a [PageHero]: the value bold, its label beside it.
typedef HeroPill = ({IconData icon, String text});

/// The gradient header at the top of a page — the redesign's hero card: the
/// title and a line under it on the brand sweep, and on the right either the
/// page's own count in a frosted square or the page's icon. Every figure
/// handed to it must come from the server (a `total`, never a list length).
class PageHero extends StatelessWidget {
  const PageHero({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.pills = const [],
    this.child,
    this.count,
    this.countLabel,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final List<HeroPill> pills;

  /// Anything else that belongs inside the banner — a search field.
  final Widget? child;

  /// A figure for the frosted square ("3"), from the server's `total`.
  final String? count;

  /// What [count] counts, read aloud with it ("3 applications").
  final String? countLabel;

  @override
  Widget build(BuildContext context) {
    final square = Container(
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: R.brLg,
        border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
      ),
      alignment: Alignment.center,
      child: count == null
          ? Icon(icon, color: Colors.white, size: 22)
          : Text(
              count!,
              style: const TextStyle(
                fontFamily: Fonts.display,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
    );

    return GradientBanner(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontFamily: Fonts.display,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          height: 1.2,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Sp.x3),
              if (count != null && countLabel != null)
                Semantics(label: countLabel, excludeSemantics: true, child: square)
              else
                ExcludeSemantics(child: square),
            ],
          ),
          if (pills.isNotEmpty) ...[
            const SizedBox(height: Sp.x3),
            Wrap(
              spacing: Sp.x2,
              runSpacing: Sp.x2,
              children: [for (final p in pills) _HeroPillChip(p)],
            ),
          ],
          if (child != null) ...[const SizedBox(height: Sp.x3), child!],
        ],
      ),
    );
  }
}

class _HeroPillChip extends StatelessWidget {
  const _HeroPillChip(this.pill);
  final HeroPill pill;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: R.brPill,
        border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(pill.icon, size: 14, color: Colors.white),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              pill.text,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The JobsFlood wordmark — the logo production serves at /api/branding
/// (uploads/logos/site_198832eec4de.png), bundled at app size so it shows
/// before the network answers and on a bad connection.
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({super.key, this.height = 30});
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'JobsFlood',
      image: true,
      child: Image.asset(
        'assets/images/jobsflood-wordmark.png',
        height: height,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

