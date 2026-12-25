/// The look the sign-in family shares — sign in, create an account, reset a
/// password, sign in with a code, and the splash in front of them — from the
/// final design (`docs/design/mobile-final-2026-12/source/Main.dc.html`,
/// "Option C — light and colourful"): a light page washed with blue, violet,
/// pink and green blobs, the wordmark straight on it, a dark headline with a
/// gradient second line, and the form on a white sheet with 32px top corners
/// rising over it.
///
/// **Contrast.** Copy on the light top is ink-900 (headline) and ink-700
/// (supporting line), both above 7:1 on the palest blob. The gradient line is
/// 29px bold — large text — and its darkest-to-lightest stops (#275DF5,
/// #8951FF, #E0417A) all clear 3:1 on #F5F7FF.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/flood.dart';
import '../../../core/widgets/jf.dart';

/// Colours used only by this family.
abstract final class AuthColors {
  /// Headline ink on the light top.
  static const ink = C.ink900;

  /// Secondary copy on the light top.
  static const soft = C.ink700;

  /// Field fill at rest (the design's #F4F6FB).
  static const field = Fx.sunk;

  /// The violet the "AI-powered" pill writes in.
  static const violetInk = Color(0xFF6E38E8);

  /// The 1.5px outline of the Google button.
  static const outline = Color(0xFFDCE0EC);

  /// The "or" rule.
  static const rule = Color(0xFFE7E9F2);
}

/// The light page with the four colour blobs placed as the sign-in design
/// places them: blue top-left, violet top-right, pink and green either side
/// of where the sheet begins. Fills its parent; paint only.
///
/// [FloodBackground] spreads its blobs down a long feed; this one keeps all
/// four in the first 420px, which is all of the page an auth screen shows.
class AuthBackdrop extends StatelessWidget {
  const AuthBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return const ExcludeSemantics(
      child: CustomPaint(painter: _AuthBlobs(), size: Size.infinite),
    );
  }
}

class _AuthBlobs extends CustomPainter {
  const _AuthBlobs();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Fx.page);
    // Design coordinates are on a 390px-wide phone; x scales with the width,
    // y stays in logical pixels so the blobs sit behind the top, not the form.
    final k = size.width / 390;
    void blob(Offset c, double rx, double ry, Color color) {
      final rect = Rect.fromCenter(center: c, width: rx * 2, height: ry * 2);
      canvas.drawOval(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
            stops: const [0, .7],
          ).createShader(rect),
      );
    }

    final w = size.width;
    // radial-gradient(70% 34% at 0% 0%, rgba(104,146,255,.42) …)
    blob(Offset.zero, 273 * k, 287, const Color(0x6B6892FF));
    // radial-gradient(60% 32% at 100% 6%, rgba(178,128,255,.42) …)
    blob(Offset(w, 51), 234 * k, 270, const Color(0x6BB280FF));
    // radial-gradient(55% 26% at 100% 40%, rgba(255,140,190,.3) …)
    blob(Offset(w, 338), 215 * k, 219, const Color(0x4DFF8CBE));
    // radial-gradient(55% 28% at 0% 44%, rgba(126,242,154,.32) …)
    blob(Offset(0, 371), 215 * k, 236, const Color(0x527EF29A));
  }

  @override
  bool shouldRepaint(_AuthBlobs oldDelegate) => false;
}

/// The full-colour wordmark, straight on the light page.
class AuthLogo extends StatelessWidget {
  const AuthLogo({super.key, required this.name, this.height = 30});

  final String name;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$name logo',
      image: true,
      excludeSemantics: true,
      child: BrandWordmark(height: height),
    );
  }
}

/// "✦ AI-powered" — the white pill at the top right of the sign-in screen.
class AuthAiPill extends StatelessWidget {
  const AuthAiPill({super.key, this.label = 'AI-powered'});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: R.brPill,
        boxShadow: const [
          BoxShadow(color: Color(0x2E8951FF), blurRadius: 14, offset: Offset(0, 4)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const JfSparkle(size: 10, color: C.violet500),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: AuthColors.violetInk,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The logo on the left, an optional pill on the right; at a large text size
/// the pill drops under the logo rather than squeezing it.
class AuthLogoRow extends StatelessWidget {
  const AuthLogoRow({super.key, required this.name, this.pill});

  final String name;
  final Widget? pill;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Sp.x3,
        runSpacing: 10,
        children: [
          AuthLogo(name: name),
          ?pill,
        ],
      ),
    );
  }
}

/// The shell every auth screen uses: the light top carrying [top], and the
/// white sheet carrying [sheet], in one scroll so nothing is ever cut off on a
/// short phone, at a large text size or with the keyboard open.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.top, required this.sheet, this.onBack});

  /// Logo row, headline and anything else on the light top.
  final Widget top;

  /// The form.
  final Widget sheet;

  /// Draws a back button before the logo when set.
  final VoidCallback? onBack;

  /// Content width on a tablet: the sheet stays phone-shaped rather than
  /// stretching a form across a landscape screen.
  static const maxContent = 520.0;

  /// How far the sheet rises over the top, so its rounded corners show the
  /// colour behind them.
  static const _overlap = 32.0;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      // White, so the space under a short sheet reads as more sheet.
      backgroundColor: C.surface,
      body: LayoutBuilder(
        builder: (context, box) {
          return SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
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
                            padding: EdgeInsets.fromLTRB(22, pad.top + 10, 22, 20 + _overlap),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (onBack != null)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Padding(
                                      padding: const EdgeInsets.only(bottom: Sp.x2),
                                      child: Transform.translate(
                                        // The 44px target's visible box lines
                                        // up with the logo's left edge.
                                        offset: const Offset(-2, 0),
                                        child: FloodIconBox(
                                          icon: Icons.arrow_back_rounded,
                                          label: 'Back',
                                          onTap: onBack,
                                        ),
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
                  Transform.translate(
                    offset: const Offset(0, -_overlap),
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: C.surface,
                        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x1A273C8C),
                            blurRadius: 40,
                            offset: Offset(0, -12),
                          ),
                        ],
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: maxContent),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(22, 24, 22, Sp.x4 + pad.bottom),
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

/// A headline on the light top: [lead] in ink, then [highlight] in the
/// blue-violet-pink gradient — on its own line when [breakLine] is set ("AI
/// reads your CV." / "Jobs find you.").
class AuthHeadline extends StatelessWidget {
  const AuthHeadline({
    super.key,
    required this.lead,
    required this.highlight,
    this.tail = '',
    this.fontSize = 29,
    this.breakLine = false,
    this.textAlign = TextAlign.start,
  });

  final String lead;
  final String highlight;
  final String tail;
  final double fontSize;
  final bool breakLine;
  final TextAlign textAlign;

  static const gradient = LinearGradient(
    colors: [C.brand500, C.violet500, C.pink500],
    stops: [0, .55, 1],
  );

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(
      fontFamily: Fonts.display,
      fontWeight: FontWeight.w800,
      fontSize: fontSize,
      height: 1.12,
      letterSpacing: -0.02 * fontSize,
      color: AuthColors.ink,
    );

    // The gradient is painted across the highlight's own measured width, so
    // it runs blue to pink across those words at any text size. On a line of
    // its own the highlight starts at x = 0 of the paragraph, which is what
    // the shader's coordinates are measured from.
    TextStyle highlightStyle;
    if (breakLine && textAlign == TextAlign.start) {
      final painter = TextPainter(
        text: TextSpan(text: highlight, style: base),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final width = math.max(painter.width, 1.0);
      painter.dispose();
      highlightStyle = TextStyle(
        foreground: Paint()..shader = gradient.createShader(Rect.fromLTWH(0, 0, width, fontSize)),
      );
    } else {
      // Mid-line or centred, where its x offset is not known before layout:
      // the gradient's middle colour, solid.
      highlightStyle = const TextStyle(color: Color(0xFF6E38E8));
    }

    return Semantics(
      header: true,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: breakLine ? '$lead\n' : lead),
            TextSpan(text: highlight, style: highlightStyle),
            if (tail.isNotEmpty) TextSpan(text: tail),
          ],
        ),
        textAlign: textAlign,
        style: base,
      ),
    );
  }
}

/// The one supporting line under a headline.
class AuthSubline extends StatelessWidget {
  const AuthSubline(this.text, {super.key, this.textAlign = TextAlign.start});

  final String text;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: textAlign,
      style: const TextStyle(fontSize: 13.5, height: 1.4, color: AuthColors.soft),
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
              fontSize: 23,
              fontWeight: FontWeight.w800,
              color: C.ink900,
              height: 1.25,
            ),
          ),
        ),
      ],
    );
  }
}

/// The input look on the sheet: a 16px rounded, softly filled field with a
/// tinted icon square, turning white with a blue border and a 4px blue ring
/// when focused. Only the decoration changes — every field keeps its own
/// validator, autofill hints and server-error mapping.
InputDecoration authInputDecoration({
  required String label,
  IconData? icon,
  ({Color bg, Color fg}) tone = FloodPill.blue,
  Widget? suffix,
  String? helperText,
  int? errorMaxLines,
  String? counterText,
  String? hintText,
  TextStyle? hintStyle,
}) {
  const radius = BorderRadius.all(Radius.circular(16));
  OutlineInputBorder side(Color c, [double w = 1.5]) => OutlineInputBorder(
    borderRadius: radius,
    borderSide: BorderSide(color: c, width: w),
  );

  return InputDecoration(
    labelText: label,
    hintText: hintText,
    hintStyle: hintStyle,
    helperText: helperText,
    helperMaxLines: 2,
    errorMaxLines: errorMaxLines ?? 3,
    counterText: counterText,
    filled: true,
    fillColor: WidgetStateColor.resolveWith(
      (s) => s.contains(WidgetState.focused) ? C.surface : AuthColors.field,
    ),
    labelStyle: const TextStyle(color: C.ink500, fontSize: 15),
    contentPadding: const EdgeInsets.fromLTRB(14, 17, 14, 17),
    prefixIcon: icon == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(left: 11, right: 12),
            child: ExcludeSemantics(
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, size: 17, color: tone.fg),
              ),
            ),
          ),
    prefixIconConstraints: const BoxConstraints(minWidth: 55, minHeight: 32),
    suffixIcon: suffix,
    border: side(AuthColors.field),
    enabledBorder: side(AuthColors.field),
    disabledBorder: side(AuthColors.field),
    focusedBorder: const _RingBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: C.brand500, width: 1.5),
      ring: Color(0x1F275DF5),
    ),
    errorBorder: side(C.bad500),
    focusedErrorBorder: const _RingBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: C.bad500, width: 1.5),
      ring: Color(0x1FD93A22),
    ),
  );
}

/// An outline border that also paints the design's 4px focus ring outside
/// itself (`box-shadow: 0 0 0 4px rgba(39,93,245,.12)`).
class _RingBorder extends OutlineInputBorder {
  const _RingBorder({required super.borderRadius, required super.borderSide, required this.ring});

  final Color ring;

  @override
  _RingBorder copyWith({BorderSide? borderSide, BorderRadius? borderRadius, double? gapPadding}) {
    return _RingBorder(
      borderSide: borderSide ?? this.borderSide,
      borderRadius: borderRadius ?? this.borderRadius,
      ring: ring,
    );
  }

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) {
    final outer = borderRadius.toRRect(rect).inflate(2.75);
    // Where a floating label sits in the border, the ring leaves the same gap
    // the border does, so it never strikes through the label.
    final extent = gapStart == null ? 0.0 : (gapExtent + gapPadding * 2) * gapPercentage;
    canvas.save();
    if (extent > 0) {
      final start = textDirection == TextDirection.rtl
          ? gapStart! + gapPadding - extent
          : gapStart! - gapPadding;
      canvas.clipPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRect(outer.outerRect.inflate(4)),
          Path()..addRect(Rect.fromLTWH(rect.left + start, rect.top - 10, extent, 20)),
        ),
      );
    }
    canvas.drawRRect(
      outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = ring,
    );
    canvas.restore();
    super.paint(
      canvas,
      rect,
      gapStart: gapStart,
      gapExtent: gapExtent,
      gapPercentage: gapPercentage,
      textDirection: textDirection,
    );
  }

  @override
  bool operator ==(Object other) => other is _RingBorder && other.ring == ring && super == other;

  @override
  int get hashCode => Object.hash(super.hashCode, ring);
}

/// The sheet's main action: a gradient pill — [hero] is the blue, violet and
/// pink of "Login" and "Create account"; otherwise blue to violet.
///
/// Built on a real [FilledButton] laid over the gradient, so it keeps the
/// platform button's focus, disabled and semantics behaviour (and the
/// `FilledButton` the widget tests look for); only the paint is the design's.
class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.hero = true,
    this.arrow = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final bool hero;
  final bool arrow;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    return Opacity(
      opacity: enabled || busy ? 1 : .5,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: hero ? Fx.hero : Fx.apply,
          borderRadius: R.brPill,
          boxShadow: busy
              ? null
              : const [BoxShadow(color: Color(0x598951FF), blurRadius: 24, offset: Offset(0, 10))],
        ),
        child: FilledButton(
          onPressed: busy ? null : onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white,
            shadowColor: Colors.transparent,
            minimumSize: const Size.fromHeight(54),
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            textStyle: const TextStyle(
              fontFamily: Fonts.display,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          child: busy
              ? Semantics(
                  label: label,
                  child: const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
                    Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    if (arrow) ...[
                      const SizedBox(width: 8),
                      const ExcludeSemantics(child: Icon(Icons.arrow_forward_rounded, size: 18)),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

/// The white pill with the soft grey outline — "Sign in with Google", "Back to
/// sign in".
class AuthOutlineButton extends StatelessWidget {
  const AuthOutlineButton({super.key, required this.label, required this.onPressed, this.leading});

  final String label;
  final VoidCallback? onPressed;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final text = Text(label, maxLines: 2, textAlign: TextAlign.center);
    final style = OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(50),
      foregroundColor: C.ink900,
      backgroundColor: C.surface,
      side: const BorderSide(color: AuthColors.outline, width: 1.5),
      shape: const StadiumBorder(),
      textStyle: const TextStyle(
        fontFamily: Fonts.body,
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
      ),
    );
    return leading == null
        ? OutlinedButton(onPressed: onPressed, style: style, child: text)
        : OutlinedButton.icon(onPressed: onPressed, style: style, icon: leading, label: text);
  }
}

/// "— or —" between the two ways in.
class AuthOrDivider extends StatelessWidget {
  const AuthOrDivider({super.key});

  @override
  Widget build(BuildContext context) {
    const rule = Expanded(child: Divider(height: 1, thickness: 1, color: AuthColors.rule));
    return const Row(
      children: [
        rule,
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            'or',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.ink400),
          ),
        ),
        rule,
      ],
    );
  }
}

/// "New here? Register and let AI read your CV →" — the switch between sign in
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
        Text(prompt, style: const TextStyle(fontSize: 13.5, color: C.ink700)),
        TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: cta ? C.cta500 : C.brand500,
            minimumSize: const Size(Touch.min, Touch.primary),
            padding: const EdgeInsets.symmetric(horizontal: 5),
            // The family is restated: a ButtonStyle textStyle REPLACES the
            // theme's, so without it the label fell back to the platform face.
            textStyle: const TextStyle(
              fontFamily: Fonts.body,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: Text(action, textAlign: TextAlign.center)),
              if (cta) ...[
                const SizedBox(width: 4),
                const ExcludeSemantics(child: Icon(Icons.arrow_forward_rounded, size: 15)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// A right-aligned blue text link on the sheet ("Forgot password?").
class AuthTextLink extends StatelessWidget {
  const AuthTextLink({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: C.brand500,
        minimumSize: const Size(Touch.min, Touch.primary),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        textStyle: const TextStyle(
          fontFamily: Fonts.body,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: Text(label, textAlign: TextAlign.center),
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

/// The sign-in illustration: a tilted CV card being read, a green line
/// scanning it, the facts it found floating out as ticked chips, and the
/// gradient "jobs matched" badge.
///
/// Decorative and read as one image. The chips are illustrative labels, not
/// data. The scan line sweeps down and back [sweeps] times and then rests — it
/// says "this reads your CV" in the first seconds, and a loop that never ends
/// would only spend battery on a sign-in screen (and keep the frame pump
/// running for anything waiting on the screen to settle). With the platform's
/// reduce-motion setting on it never moves.
class CvScanIllustration extends StatefulWidget {
  const CvScanIllustration({super.key, this.height = 172, this.sweeps = 4});

  final double height;
  final int sweeps;

  /// The canvas the illustration is drawn on, scaled to fit.
  static const canvas = Size(390, 172);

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
        height: 6,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
      ),
    ),
  );

  static Widget _star(double left, double top, double size, Color color) => Positioned(
    left: left,
    top: top,
    child: JfSparkle(size: size, color: color),
  );

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        _star(14, 0, 10, C.violet500),
        _star(344, 24, 13, C.pink500),
        _star(160, 150, 11, C.brand500),

        // The CV, tilted 6 degrees anticlockwise.
        Positioned(
          left: 30,
          top: 8,
          width: 120,
          height: 152,
          child: Transform.rotate(
            angle: -6 * math.pi / 180,
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.all(Radius.circular(16)),
                boxShadow: [
                  BoxShadow(color: Color(0x38273C8C), blurRadius: 36, offset: Offset(0, 18)),
                ],
              ),
              child: Stack(
                children: [
                  Container(
                    height: 22,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(colors: [C.brand500, C.violet500]),
                    ),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    // Scaled down rather than overflowing if a fallback face
                    // sets the label wider than the 120px card.
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          JfSparkle(size: 9),
                          SizedBox(width: 4),
                          Text(
                            'AI SCANNING…',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.54,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 32, 12, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 22,
                              height: 22,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [C.brand100, Color(0xFFE6DBFF)],
                                ),
                              ),
                            ),
                            const SizedBox(width: 7),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 56,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: C.ink900,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  width: 34,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: _ln,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        _line(1, top: 12),
                        _line(0.84, color: const Color(0xFFC9F7D5)),
                        _line(0.56, color: C.ink900, top: 12),
                        _line(1, color: const Color(0xFFD6E5FF), top: 7),
                        _line(0.76, color: const Color(0xFFE6DBFF)),
                        _line(0.9),
                        _line(0.64, color: const Color(0xFFFFEBB8)),
                      ],
                    ),
                  ),
                  // The scan line, 30px to 138px down the card and back.
                  AnimatedBuilder(
                    animation: scan,
                    builder: (context, _) {
                      final t = Curves.easeInOut.transform(scan.value);
                      return Positioned(
                        left: 0,
                        right: 0,
                        top: 30 + 108 * t,
                        child: Container(
                          height: 3,
                          decoration: const BoxDecoration(
                            color: Color(0xFF2FD07A),
                            boxShadow: [
                              BoxShadow(color: Color(0x8C2FD07A), blurRadius: 14, spreadRadius: 4),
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
        ),

        const Positioned(
          left: 168,
          top: 6,
          child: _Tag('Recruitment', fg: C.ok600, tick: C.ok500, degrees: 3),
        ),
        const Positioned(
          left: 216,
          top: 46,
          child: _Tag('MS Excel', fg: C.brand600, tick: C.brand500, degrees: -2),
        ),
        const Positioned(
          left: 170,
          top: 86,
          child: _Tag('3 yrs 6 mos', fg: AuthColors.violetInk, tick: C.violet500, degrees: 2),
        ),
        const Positioned(
          left: 298,
          top: 86,
          child: _Tag('Pune', fg: C.warn600, tick: C.amber500, degrees: -4),
        ),
        Positioned(
          left: 192,
          top: 128,
          child: Container(
            height: 36,
            padding: const EdgeInsets.fromLTRB(12, 0, 15, 0),
            decoration: const BoxDecoration(
              gradient: AuthHeadline.gradient,
              borderRadius: R.brPill,
              boxShadow: [
                BoxShadow(color: Color(0x668951FF), blurRadius: 24, offset: Offset(0, 10)),
              ],
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                JfSparkle(size: 12),
                SizedBox(width: 6),
                Text(
                  '48 jobs matched',
                  style: TextStyle(
                    fontFamily: Fonts.display,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A white chip with a coloured tick, slightly tilted.
class _Tag extends StatelessWidget {
  const _Tag(this.label, {required this.fg, required this.tick, required this.degrees});

  final String label;
  final Color fg;
  final Color tick;
  final double degrees;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: degrees * math.pi / 180,
      child: Container(
        height: 30,
        padding: const EdgeInsets.fromLTRB(6, 0, 12, 0),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: R.brPill,
          boxShadow: [BoxShadow(color: Color(0x29273C8C), blurRadius: 20, offset: Offset(0, 8))],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(color: tick, shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, size: 12, color: Colors.white),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
            ),
          ],
        ),
      ),
    );
  }
}
