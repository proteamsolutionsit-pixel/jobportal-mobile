/// The look the sign-in family shares: sign in, create an account, reset a
/// password, and the splash in front of them.
///
/// Taken from the web sign-in page's left panel (`.aubrand` in `app.css`): a
/// deep navy-to-brand-blue gradient with soft violet, teal and blue glows, and
/// a mint highlight on the headline. Drawn with gradients only — no new image
/// assets — so it is crisp at every density and costs nothing to ship.
///
/// **Contrast.** Body copy on the gradient is white at ≥ 85% opacity. The
/// lightest point of the gradient is brand-600 (#1E4BD8), where 85% white
/// still clears 5:1 — above WCAG AA's 4.5:1 for body text. The glows sit at
/// low opacity at the edges, away from the copy.
library;

import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';

/// Colours used only by this family. Named here rather than in [C] because
/// they are the web auth panel's own, not part of the app-wide palette.
abstract final class AuthColors {
  static const night = Color(0xFF070D1F);
  static const navy = Color(0xFF0D1836);
  static const deep = C.brand800; // #122B7D
  static const bright = C.brand600; // #1E4BD8

  /// The headline highlight. 13:1 on [navy] — legible at any size.
  static const mint = Color(0xFF7EF29A);

  /// Secondary copy on the gradient.
  static const soft = Color(0xD9FFFFFF); // white @ 85%
}

/// Full-bleed gradient with soft coloured glows. Fills its parent.
class AuthBackdrop extends StatelessWidget {
  const AuthBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return const ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-0.9, -1),
                end: Alignment(0.9, 1),
                colors: [
                  AuthColors.night,
                  AuthColors.navy,
                  AuthColors.deep,
                  AuthColors.bright,
                ],
                stops: [0, 0.32, 0.7, 1],
              ),
            ),
          ),
          // Violet, top right.
          _Glow(alignment: Alignment(1.15, -0.95), color: C.violet500, size: 1.05, opacity: 0.55),
          // Teal, left middle.
          _Glow(alignment: Alignment(-1.25, 0.15), color: C.teal500, size: 0.85, opacity: 0.42),
          // Sky blue, bottom.
          _Glow(alignment: Alignment(0.5, 1.2), color: C.sky500, size: 1.0, opacity: 0.45),
          // A whisper of pink, bottom left, so the bottom is not a single hue.
          _Glow(alignment: Alignment(-1.1, 1.15), color: C.pink500, size: 0.6, opacity: 0.28),
          // Fine dot grid, as on the web panel — texture, not content.
          CustomPaint(painter: _DotGrid()),
        ],
      ),
    );
  }
}

/// One soft radial glow, sized relative to the shorter side of the screen.
class _Glow extends StatelessWidget {
  const _Glow({
    required this.alignment,
    required this.color,
    required this.size,
    required this.opacity,
  });

  final Alignment alignment;
  final Color color;
  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final d = box.biggest.shortestSide * size * 1.3;
        return Align(
          alignment: alignment,
          child: Container(
            width: d,
            height: d,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  color.withValues(alpha: opacity),
                  color.withValues(alpha: opacity * 0.35),
                  color.withValues(alpha: 0),
                ],
                stops: const [0, 0.45, 1],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DotGrid extends CustomPainter {
  const _DotGrid();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x0DFFFFFF);
    const step = 22.0;
    for (var y = step / 2; y < size.height; y += step) {
      for (var x = step / 2; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 0.9, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotGrid oldDelegate) => false;
}

/// The app icon on its own soft halo, with the product name beside it.
class AuthLogo extends StatelessWidget {
  const AuthLogo({super.key, required this.name, this.size = 44, this.vertical = false});

  final String name;
  final double size;

  /// Stacked (the splash) rather than side by side (the auth screens).
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final mark = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: C.brand400.withValues(alpha: 0.55),
            blurRadius: size * 0.6,
            spreadRadius: size * 0.04,
          ),
        ],
      ),
      child: Image.asset(
        'assets/images/app-icon.png',
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        semanticLabel: '$name logo',
      ),
    );
    final word = Text(
      name,
      style: TextStyle(
        fontFamily: Fonts.display,
        fontWeight: FontWeight.w800,
        fontSize: vertical ? 30 : 20,
        letterSpacing: -0.3,
        color: Colors.white,
      ),
    );
    if (vertical) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [mark, SizedBox(height: size * 0.22), word],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [mark, const SizedBox(width: Sp.x3), Flexible(child: word)],
    );
  }
}

/// A small frosted pill: "For job seekers".
class AuthPill extends StatelessWidget {
  const AuthPill({super.key, required this.label, this.icon = Icons.auto_awesome_rounded});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Sp.x3, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: R.brPill,
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AuthColors.mint),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A headline with one highlighted phrase: `lead`, then `highlight` in mint,
/// then `tail`.
class AuthHeadline extends StatelessWidget {
  const AuthHeadline({
    super.key,
    required this.lead,
    required this.highlight,
    this.tail = '',
    this.fontSize = 30,
    this.textAlign = TextAlign.start,
  });

  final String lead;
  final String highlight;
  final String tail;
  final double fontSize;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(
      fontFamily: Fonts.display,
      fontWeight: FontWeight.w800,
      fontSize: fontSize,
      height: 1.15,
      letterSpacing: -0.6,
      color: Colors.white,
    );
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          TextSpan(text: lead),
          TextSpan(text: highlight, style: const TextStyle(color: AuthColors.mint)),
          TextSpan(text: tail),
        ],
      ),
      textAlign: textAlign,
    );
  }
}

/// One reason to trust the product, with a coloured icon.
class TrustPoint extends StatelessWidget {
  const TrustPoint({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [color, Color.lerp(color, Colors.white, 0.25)!],
              ),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.45),
                  blurRadius: 14,
                ),
              ],
            ),
            child: Icon(icon, size: 19, color: Colors.white),
          ),
          const SizedBox(width: Sp.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: Fonts.display,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    color: AuthColors.soft,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The three reasons, as the sign-in and register screens show them.
class TrustPoints extends StatelessWidget {
  const TrustPoints({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TrustPoint(
          icon: Icons.verified_rounded,
          color: C.ok500,
          title: 'Verified employers',
          detail: 'Real companies hiring now, checked before they post.',
        ),
        SizedBox(height: Sp.x4),
        TrustPoint(
          icon: Icons.workspace_premium_rounded,
          color: C.violet500,
          title: 'Free for candidates — always',
          detail: 'Search, apply and track every application at no cost.',
        ),
        SizedBox(height: Sp.x4),
        TrustPoint(
          icon: Icons.shield_rounded,
          color: C.teal500,
          title: 'Your data stays private',
          detail: 'You choose who can find your profile and CV.',
        ),
      ],
    );
  }
}

/// The white sheet the form floats on.
class AuthCard extends StatelessWidget {
  const AuthCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(Sp.x5, Sp.x5, Sp.x5, Sp.x5),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          // Centred halos rather than offset drop shadows: on the dark
          // backdrop a soft all-round shadow reads as "floating", and it stays
          // tidy in renderers that draw a shadow without its blur.
          BoxShadow(color: Color(0x73050A1A), blurRadius: 56, spreadRadius: 2),
          BoxShadow(color: Color(0x40275DF5), blurRadius: 24),
        ],
      ),
      child: child,
    );
  }
}

/// The primary action on the card: brand blue sweeping into violet.
///
/// Still a [FilledButton] underneath — the semantics, focus, disabled state and
/// every `find.widgetWithText(FilledButton, ...)` in the tests stay as they
/// were; only the paint changes.
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(14));
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Touch.primary + 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            colors: busy || onPressed == null
                ? [C.brand400, C.brand300]
                : const [C.brand600, C.brand500, C.violet500],
            stops: busy || onPressed == null ? null : const [0, 0.55, 1],
          ),
          boxShadow: [
            BoxShadow(
              color: C.brand500.withValues(alpha: 0.38),
              blurRadius: 18,
            ),
          ],
        ),
        child: FilledButton(
          onPressed: busy ? null : onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white,
            shadowColor: Colors.transparent,
            minimumSize: const Size.fromHeight(Touch.primary + 8),
            shape: const RoundedRectangleBorder(borderRadius: radius),
            textStyle: const TextStyle(
              fontFamily: Fonts.display,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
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
                    Flexible(child: Text(label, textAlign: TextAlign.center)),
                    const SizedBox(width: Sp.x2),
                    const Icon(Icons.arrow_forward_rounded, size: 18),
                  ],
                ),
        ),
      ),
    );
  }
}

/// The shell every auth screen uses: backdrop, safe area, scroll, and a
/// two-column layout on a wide screen (hero left, card right) that collapses
/// to hero-over-card on a phone.
class AuthLayout extends StatelessWidget {
  const AuthLayout({
    super.key,
    required this.hero,
    required this.card,
    this.below,
    this.heroBelowOnPhone,
    this.onBack,
  });

  /// Logo, pill and headline.
  final Widget hero;

  /// The form.
  final Widget card;

  /// Under the card (a "New here?" line), on the gradient.
  final Widget? below;

  /// Extra hero content that, on a phone, goes UNDER the card so the form is
  /// not pushed below the fold — the trust points. On a wide screen it stays
  /// in the hero column.
  final Widget? heroBelowOnPhone;

  /// Draws a back arrow at the top left when set.
  final VoidCallback? onBack;

  static const wideBreakpoint = 900.0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuthColors.navy,
      body: Stack(
        children: [
          const Positioned.fill(child: AuthBackdrop()),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, box) {
                final wide = box.maxWidth >= wideBreakpoint;
                final content = wide ? _wide() : _narrow();
                return SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: wide ? Sp.x7 : Sp.x4 + 2,
                    vertical: Sp.x4,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: box.maxHeight - Sp.x4 * 2,
                    ),
                    child: Column(
                      mainAxisAlignment:
                          wide ? MainAxisAlignment.center : MainAxisAlignment.start,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (onBack != null)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: IconButton(
                              onPressed: onBack,
                              tooltip: 'Back',
                              color: Colors.white,
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.white.withValues(alpha: 0.12),
                                minimumSize: const Size(Touch.primary, Touch.primary),
                              ),
                              icon: const Icon(Icons.arrow_back_rounded),
                            ),
                          ),
                        content,
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _narrow() => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: Sp.x2),
              hero,
              const SizedBox(height: Sp.x5),
              card,
              if (below != null) ...[const SizedBox(height: Sp.x3), below!],
              if (heroBelowOnPhone != null) ...[
                const SizedBox(height: Sp.x5),
                heroBelowOnPhone!,
                const SizedBox(height: Sp.x4),
              ],
            ],
          ),
        ),
      );

  Widget _wide() => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    hero,
                    if (heroBelowOnPhone != null) ...[
                      const SizedBox(height: Sp.x6),
                      heroBelowOnPhone!,
                    ],
                  ],
                ),
              ),
              const SizedBox(width: Sp.x7),
              SizedBox(
                width: 420,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    card,
                    if (below != null) ...[const SizedBox(height: Sp.x3), below!],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

/// "New here? Create an account" — the switch between sign in and register,
/// on the gradient.
class AuthSwitchLine extends StatelessWidget {
  const AuthSwitchLine({
    super.key,
    required this.prompt,
    required this.action,
    required this.onPressed,
  });

  final String prompt;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(prompt, style: const TextStyle(fontSize: 14, color: AuthColors.soft)),
        TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: AuthColors.mint,
            minimumSize: const Size(Touch.min, Touch.primary),
            // The family is restated: a ButtonStyle textStyle REPLACES the
            // theme's, so without it the label fell back to the platform face.
            textStyle: const TextStyle(
              fontFamily: Fonts.body,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          child: Text(action),
        ),
      ],
    );
  }
}
