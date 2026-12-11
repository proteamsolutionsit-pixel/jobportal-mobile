/// The look the sign-in family shares — sign in, create an account, reset a
/// password, and the splash in front of them — from the approved redesign
/// (`docs/design/mobile-redesign-2026-12/SignInScan`): a dark navy-to-blue top
/// with a violet glow, the wordmark on a white badge, and the form on a white
/// sheet that rises over the gradient.
///
/// **Contrast.** Copy on the gradient is white (headline) or white at 78% and
/// above (supporting line). The lightest point the copy sits over is brand-800
/// (#122B7D), where 78% white is above 7:1. The mint highlight is 11:1 there.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/jf.dart';

/// Colours used only by this family.
abstract final class AuthColors {
  static const navy = C.night;

  /// The headline highlight.
  static const mint = C.mint;

  /// Secondary copy on the gradient.
  static const soft = Color(0xC7FFFFFF); // white @ 78%
}

/// The dark gradient with the violet glow at the top right. Fills its parent.
class AuthBackdrop extends StatelessWidget {
  const AuthBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, box) {
          final glow = math.min(box.maxWidth, 420.0) * 0.8;
          return Stack(
            clipBehavior: Clip.hardEdge,
            fit: StackFit.expand,
            children: [
              const DecoratedBox(decoration: BoxDecoration(gradient: Gradients.night)),
              Positioned(
                right: -glow * 0.37,
                top: -glow * 0.2,
                width: glow,
                height: glow,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [Color(0x998951FF), Color(0x008951FF)],
                      stops: [0, 0.68],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The full-colour wordmark on a white rounded badge, as the designs float it
/// over the dark gradient.
class AuthLogoBadge extends StatelessWidget {
  const AuthLogoBadge({super.key, required this.name, this.height = 26});

  final String name;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: R.brLg,
        boxShadow: const [BoxShadow(color: Color(0x4D070D1F), blurRadius: 16)],
      ),
      child: Semantics(
        label: '$name logo',
        image: true,
        excludeSemantics: true,
        child: BrandWordmark(height: height),
      ),
    );
  }
}

/// "✦ AI-powered" — the mint pill at the top right of the sign-in screen.
class AuthAiPill extends StatelessWidget {
  const AuthAiPill({super.key, this.label = 'AI-powered'});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: C.mint.withValues(alpha: 0.16),
        borderRadius: R.brPill,
        border: Border.all(color: C.mint.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const JfSparkle(size: 10, color: C.mint),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: C.mint),
          ),
        ],
      ),
    );
  }
}

/// The shell every auth screen uses: the dark top carrying [top], and the white
/// sheet carrying [sheet], in one scroll so nothing is ever cut off on a short
/// phone or at a large text size.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.top, required this.sheet, this.onBack});

  /// Logo row, headline and anything else on the gradient.
  final Widget top;

  /// The form.
  final Widget sheet;

  /// Draws a back arrow before the logo when set.
  final VoidCallback? onBack;

  /// Content width on a tablet: the sheet stays phone-shaped rather than
  /// stretching a form across a landscape screen.
  static const maxContent = 520.0;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: C.surface,
      body: LayoutBuilder(
        builder: (context, box) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              // The gradient runs 28px under the sheet, so the sheet's rounded
              // corners show it.
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(
                    children: [
                      const Positioned.fill(child: AuthBackdrop()),
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: maxContent),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(22, pad.top + 12, 22, 24 + 28),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (onBack != null)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Padding(
                                      padding: const EdgeInsets.only(bottom: Sp.x3),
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
                                  ),
                                top,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  // The sheet rises 28px over the gradient.
                  Transform.translate(
                    offset: const Offset(0, -28),
                    child: Container(
                      decoration: const BoxDecoration(
                        color: C.surface,
                        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: maxContent),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(24, 22, 24, Sp.x4 + pad.bottom),
                            child: sheet,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A headline on the gradient: [lead] in white, then [highlight] in mint on
/// its own line when [breakLine] is set ("AI reads your CV." / "Jobs find
/// you.").
class AuthHeadline extends StatelessWidget {
  const AuthHeadline({
    super.key,
    required this.lead,
    required this.highlight,
    this.tail = '',
    this.fontSize = 25,
    this.breakLine = false,
  });

  final String lead;
  final String highlight;
  final String tail;
  final double fontSize;
  final bool breakLine;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: breakLine ? '$lead\n' : lead),
            TextSpan(
              text: highlight,
              style: const TextStyle(color: C.mint),
            ),
            if (tail.isNotEmpty) TextSpan(text: tail),
          ],
        ),
        style: TextStyle(
          fontFamily: Fonts.display,
          fontWeight: FontWeight.w800,
          fontSize: fontSize,
          height: 1.15,
          letterSpacing: -0.4,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// The sheet's heading: violet eyebrow, then the title.
class AuthSheetHeading extends StatelessWidget {
  const AuthSheetHeading({super.key, required this.eyebrow, required this.title});

  final String eyebrow;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        JfEyebrow(eyebrow),
        const SizedBox(height: 4),
        Semantics(
          header: true,
          child: Text(
            title,
            style: const TextStyle(
              fontFamily: Fonts.display,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: C.ink900,
              height: 1.25,
            ),
          ),
        ),
      ],
    );
  }
}

/// "New here? Register and let AI read your CV" — the switch between sign in
/// and register, on the white sheet. The action is red-orange when it leads to
/// registering (the CTA colour is reserved for Register and Apply) and brand
/// blue when it leads back to signing in.
class AuthSwitchLine extends StatelessWidget {
  const AuthSwitchLine({
    super.key,
    required this.prompt,
    required this.action,
    required this.onPressed,
    this.cta = false,
  });

  final String prompt;
  final String action;
  final VoidCallback onPressed;
  final bool cta;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(prompt, style: const TextStyle(fontSize: 14, color: C.ink700)),
        TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: cta ? C.cta500 : C.brand500,
            minimumSize: const Size(Touch.min, Touch.primary),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            // The family is restated: a ButtonStyle textStyle REPLACES the
            // theme's, so without it the label fell back to the platform face.
            textStyle: const TextStyle(
              fontFamily: Fonts.body,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          child: Text(action, textAlign: TextAlign.center),
        ),
      ],
    );
  }
}

/// The Google "G", drawn as four coloured arcs and the bar — no image asset.
class GoogleMark extends StatelessWidget {
  const GoogleMark({super.key, this.size = 18});
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: const CustomPaint(painter: _GoogleG()),
      ),
    );
  }
}

class _GoogleG extends CustomPainter {
  const _GoogleG();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final stroke = w * 0.2;
    final rect = Rect.fromCircle(center: Offset(w / 2, w / 2), radius: w / 2 - stroke / 2);
    Paint arc(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    // Angles in radians from 3 o'clock, clockwise.
    canvas.drawArc(rect, -math.pi / 4, math.pi / 4 + 0.05, false, arc(const Color(0xFF4285F4)));
    canvas.drawArc(rect, 0, math.pi * 0.75, false, arc(const Color(0xFF34A853)));
    canvas.drawArc(rect, math.pi * 0.75, math.pi * 0.5, false, arc(const Color(0xFFFBBC05)));
    canvas.drawArc(rect, math.pi * 1.25, math.pi * 0.5, false, arc(const Color(0xFFEA4335)));
    canvas.drawRect(
      Rect.fromLTWH(w / 2, w / 2 - stroke / 2, w / 2 - stroke * 0.1, stroke),
      Paint()..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(_GoogleG oldDelegate) => false;
}

/// The sign-in illustration: a CV card being read, a green line scanning it,
/// skill tags floating out of it and the "4 skills found" badge.
///
/// Decorative and read as one image. The scan line sweeps down and back
/// [sweeps] times and then rests — it says "this reads your CV" in the first
/// seconds, and a loop that never ends would only spend battery on a sign-in
/// screen. With the platform's reduce-motion setting on it never moves.
class CvScanIllustration extends StatefulWidget {
  const CvScanIllustration({super.key, this.height = 200, this.sweeps = 4});

  final double height;
  final int sweeps;

  /// The canvas the illustration is drawn on, scaled to fit.
  static const canvas = Size(390, 212);

  @override
  State<CvScanIllustration> createState() => _CvScanIllustrationState();
}

class _CvScanIllustrationState extends State<CvScanIllustration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scan = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  int _passes = 0;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _scan.addStatusListener((status) {
      if (status != AnimationStatus.completed && status != AnimationStatus.dismissed) return;
      _passes++;
      if (_passes >= widget.sweeps) return;
      status == AnimationStatus.completed ? _scan.reverse() : _scan.forward();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _scan.stop();
      _scan.value = 0.35;
    } else if (!_started) {
      _started = true;
      _scan.forward();
    }
  }

  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Illustration: AI reading a CV and matching skills to jobs',
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        height: widget.height,
        child: FittedBox(
          fit: BoxFit.contain,
          child: MediaQuery.withNoTextScaling(
            child: SizedBox.fromSize(
              size: CvScanIllustration.canvas,
              child: _Drawing(scan: _scan),
            ),
          ),
        ),
      ),
    );
  }
}

class _Drawing extends StatelessWidget {
  const _Drawing({required this.scan});
  final Animation<double> scan;

  static const _ln = Color(0xFFE3E7F2);

  Widget _line(double width, {Color color = _ln, double top = 6}) => Padding(
    padding: EdgeInsets.only(top: top),
    child: FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: width,
      child: Container(
        height: 7,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // The CV.
        Positioned(
          left: 115,
          top: 0,
          width: 160,
          height: 186,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: R.brXl,
              boxShadow: const [BoxShadow(color: Color(0x73070D1F), blurRadius: 40)],
            ),
            child: Stack(
              children: [
                Container(
                  height: 22,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [C.brand500, C.violet500]),
                  ),
                  alignment: Alignment.center,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      JfSparkle(size: 10),
                      SizedBox(width: 5),
                      Text(
                        'AI SCANNING…',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 34, 14, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: const BoxDecoration(
                              color: C.brand100,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 70,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: C.ink900,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                width: 46,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: _ln,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      _line(1, top: 16),
                      _line(0.86),
                      _line(0.92, color: const Color(0xFFC9F7D5)),
                      _line(0.6, color: C.ink900, top: 14),
                      _line(1, top: 7),
                      _line(0.78, color: const Color(0xFFE6DBFF)),
                      _line(0.9),
                      _line(0.7, color: C.brand100),
                    ],
                  ),
                ),
                // The scan line, 30px to 166px down the card.
                AnimatedBuilder(
                  animation: scan,
                  builder: (context, _) {
                    final t = Curves.easeInOut.transform(scan.value);
                    return Positioned(
                      left: 0,
                      right: 0,
                      top: 30 + 136 * t,
                      child: Container(
                        height: 3,
                        decoration: BoxDecoration(
                          color: C.mint,
                          boxShadow: [
                            BoxShadow(
                              color: C.mint.withValues(alpha: 0.7),
                              blurRadius: 16,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        const Positioned(
          left: 18,
          top: 26,
          child: _Tag('Recruitment', bg: Color(0xFFE8F6EA), fg: C.ok600, star: C.ok500),
        ),
        const Positioned(
          right: 14,
          top: 58,
          child: _Tag(
            '3 yrs 6 mos',
            bg: Color(0xFFF2ECFF),
            fg: Color(0xFF6E38E8),
            star: C.violet500,
          ),
        ),
        const Positioned(
          left: 26,
          top: 122,
          child: _Tag('MS Excel', bg: C.brand50, fg: C.brand600, star: C.brand500),
        ),
        const Positioned(
          right: 22,
          top: 148,
          child: _Tag('Pune', bg: Color(0xFFFFF4D6), fg: C.warn600, star: C.amber500),
        ),
        const Positioned(
          left: 92,
          top: 176,
          child: _Tag(
            '4 skills found · jobs matched',
            bg: C.night,
            fg: C.mint,
            star: C.mint,
            border: Color(0x807EF29A),
          ),
        ),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label, {required this.bg, required this.fg, required this.star, this.border});

  final String label;
  final Color bg;
  final Color fg;
  final Color star;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: R.brPill,
        border: border == null ? null : Border.all(color: border!),
        boxShadow: const [BoxShadow(color: Color(0x4D070D1F), blurRadius: 18)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          JfSparkle(size: 10, color: star),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: fg),
          ),
        ],
      ),
    );
  }
}
