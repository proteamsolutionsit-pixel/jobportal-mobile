/// The section edit sheets.
///
/// **Every sheet sends back the whole section, not just what changed.**
/// `PATCH /api/seeker/profile` takes a required `section` and the server writes
/// the fields that section owns; omitting one that the reader did not touch
/// writes NULL over it. That is not hypothetical — `education`,
/// `functional_area` and `expires_at` were once absent from `JobOut`, so the
/// edit form prefilled `''` and a normal save wrote NULL over all three,
/// meaning changing a job's title dropped the date applications closed on it.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/flood.dart';
import '../../../core/widgets/states.dart';
import '../../../data/models/models.dart';
import 'profile_controller.dart';

/// Name, headline, phone, location, summary.
Future<void> showBasicsSheet(
  BuildContext context,
  WidgetRef ref,
  SeekerProfileOut p,
) {
  final name = TextEditingController(text: p.fullName);
  final headline = TextEditingController(text: p.headline ?? '');
  final phone = TextEditingController(text: p.phone ?? '');
  final location = TextEditingController(text: p.currentLocation ?? '');
  final summary = TextEditingController(text: p.summary ?? '');

  return _sheet(
    context: context,
    ref: ref,
    title: 'About you',
    section: 'basic',
    // Every field of the section, whether or not it was touched.
    build: () => {
      'full_name': name.text.trim(),
      'headline': headline.text.trim(),
      'phone': phone.text.trim(),
      'current_location': location.text.trim(),
      'summary': summary.text.trim(),
    },
    dispose: () {
      name.dispose();
      headline.dispose();
      phone.dispose();
      location.dispose();
      summary.dispose();
    },
    fields: (errors) => [
      _Field(
        controller: name,
        label: 'Full name',
        error: errors['full_name'],
        capitalization: TextCapitalization.words,
      ),
      _Field(
        controller: headline,
        label: 'Headline',
        hint: 'Senior Accountant · 6 years in manufacturing',
        error: errors['headline'],
      ),
      _Field(
        controller: phone,
        label: 'Mobile number',
        keyboard: TextInputType.phone,
        error: errors['phone'],
      ),
      _Field(
        controller: location,
        label: 'Current location',
        error: errors['current_location'],
      ),
      _Field(
        controller: summary,
        label: 'About you',
        maxLines: 5,
        error: errors['summary'],
        capitalization: TextCapitalization.sentences,
      ),
    ],
  );
}

/// Current role, experience, CTC, notice.
Future<void> showCareerSheet(
  BuildContext context,
  WidgetRef ref,
  SeekerProfileOut p,
) {
  final designation = TextEditingController(text: p.currentDesignation ?? '');
  final company = TextEditingController(text: p.currentCompany ?? '');
  final years = TextEditingController(text: numVal(p.experienceYears));
  final months = TextEditingController(text: numVal(p.experienceMonths));
  final currentCtc = TextEditingController(text: numVal(p.currentCtc));
  final expectedCtc = TextEditingController(text: numVal(p.expectedCtc));
  final notice = TextEditingController(text: numVal(p.noticePeriodDays));

  return _sheet(
    context: context,
    ref: ref,
    title: 'Current role',
    section: 'career',
    build: () => {
      'current_designation': designation.text.trim(),
      'current_company': company.text.trim(),
      'experience_years': int.tryParse(years.text.trim()) ?? 0,
      'experience_months': int.tryParse(months.text.trim()) ?? 0,
      // Money goes back as a NUMBER even though it arrived as a string —
      // docs/decisions.md D-002.
      'current_ctc': double.tryParse(currentCtc.text.trim()),
      'expected_ctc': double.tryParse(expectedCtc.text.trim()),
      'notice_period_days': int.tryParse(notice.text.trim()),
    },
    dispose: () {
      designation.dispose();
      company.dispose();
      years.dispose();
      months.dispose();
      currentCtc.dispose();
      expectedCtc.dispose();
      notice.dispose();
    },
    fields: (errors) => [
      _Field(
        controller: designation,
        label: 'Designation',
        error: errors['current_designation'],
        capitalization: TextCapitalization.words,
      ),
      _Field(
        controller: company,
        label: 'Company',
        error: errors['current_company'],
        capitalization: TextCapitalization.words,
      ),
      Row(
        children: [
          Expanded(
            child: _Field(
              controller: years,
              label: 'Years',
              keyboard: TextInputType.number,
              error: errors['experience_years'],
            ),
          ),
          const SizedBox(width: Sp.x3),
          Expanded(
            child: _Field(
              controller: months,
              label: 'Months',
              keyboard: TextInputType.number,
              error: errors['experience_months'],
            ),
          ),
        ],
      ),
      _Field(
        controller: currentCtc,
        label: 'Current CTC (per year, in rupees)',
        hint: '450000',
        keyboard: TextInputType.number,
        error: errors['current_ctc'],
      ),
      _Field(
        controller: expectedCtc,
        label: 'Expected CTC (per year, in rupees)',
        keyboard: TextInputType.number,
        error: errors['expected_ctc'],
      ),
      _Field(
        controller: notice,
        label: 'Notice period (days)',
        keyboard: TextInputType.number,
        error: errors['notice_period_days'],
      ),
    ],
  );
}

/// Preferred locations and highest education.
Future<void> showPreferencesSheet(
  BuildContext context,
  WidgetRef ref,
  SeekerProfileOut p,
) {
  final locations =
      TextEditingController(text: p.preferredLocationList.join(', '));
  final education = TextEditingController(text: p.highestEducation ?? '');

  return _sheet(
    context: context,
    ref: ref,
    title: 'Preferences',
    section: 'preferences',
    build: () => {
      'preferred_locations': locations.text.trim(),
      'highest_education': education.text.trim(),
    },
    dispose: () {
      locations.dispose();
      education.dispose();
    },
    fields: (errors) => [
      _Field(
        controller: locations,
        label: 'Preferred locations',
        hint: 'Bengaluru, Pune, Remote',
        error: errors['preferred_locations'],
      ),
      _Field(
        controller: education,
        label: 'Highest education',
        hint: 'B.Com',
        error: errors['highest_education'],
      ),
    ],
  );
}

// ---------------------------------------------------------------------------

typedef _FieldsBuilder = List<Widget> Function(Map<String, String> errors);

Future<void> _sheet({
  required BuildContext context,
  required WidgetRef ref,
  required String title,
  required String section,
  required Map<String, dynamic> Function() build,
  required _FieldsBuilder fields,
  required VoidCallback dispose,
}) async {
  await showModalBottomSheet(
    context: context,
    // Above the floating tab bar, which the shell paints over its own
    // navigator (extendBody).
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (context) => _SectionSheet(
      title: title,
      section: section,
      build: build,
      fields: fields,
    ),
  );
  dispose();
}

class _SectionSheet extends ConsumerStatefulWidget {
  const _SectionSheet({
    required this.title,
    required this.section,
    required this.build,
    required this.fields,
  });

  final String title;
  final String section;
  final Map<String, dynamic> Function() build;
  final _FieldsBuilder fields;

  @override
  ConsumerState<_SectionSheet> createState() => _SectionSheetState();
}

class _SectionSheetState extends ConsumerState<_SectionSheet> {
  bool _busy = false;
  String? _error;
  Map<String, String> _fieldErrors = const {};

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = const {};
    });

    try {
      await ref.read(seekerRepositoryProvider).updateProfile(
            section: widget.section,
            fields: widget.build(),
          );
      ref.invalidate(profileProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      showSnack(context, 'Saved.');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        // Server wording, attached to fields by `loc`.
        _error = e.fieldErrors.isEmpty ? e.message : null;
        _fieldErrors = e.fieldErrors;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (context, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x2, Sp.x4, Sp.x2),
            child: Row(
              children: [
                Expanded(
                  child: Text(widget.title, style: sheetTitleStyle),
                ),
                IconButton(
                  tooltip: 'Close',
                  constraints: const BoxConstraints(minWidth: Touch.primary, minHeight: Touch.primary),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Fx.divider),
          Expanded(
            child: ListView(
              controller: scrollController,
              padding: EdgeInsets.fromLTRB(
                Sp.x4,
                Sp.x4,
                Sp.x4,
                Sp.x4 + MediaQuery.of(context).viewInsets.bottom,
              ),
              children: [
                if (_error != null) ...[
                  InlineError(_error!),
                  const SizedBox(height: Sp.x4),
                ],
                ...widget.fields(_fieldErrors),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(Sp.x4),
              child: SizedBox(
                width: double.infinity,
                child: FloodButton(label: 'Save', loading: _busy, onPressed: _save),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    this.hint,
    this.error,
    this.maxLines = 1,
    this.keyboard,
    this.capitalization = TextCapitalization.none,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? error;
  final int maxLines;
  final TextInputType? keyboard;
  final TextCapitalization capitalization;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Sp.x4),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: keyboard,
        textCapitalization: capitalization,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          errorText: error,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared parts of the profile's final design (Dec 2026). Kept here, beside
// the sheets, so the profile screen and its sub-screens draw one look.

/// The title on every profile sheet.
const sheetTitleStyle = TextStyle(
  fontFamily: Fonts.display,
  fontSize: 18,
  fontWeight: FontWeight.w800,
  color: C.ink900,
);

/// Muted secondary line (`.t2` on the design board).
const profileMuted = TextStyle(fontSize: 12.5, color: Color(0xFF717B9E), height: 1.35);

/// The amber "nothing here yet" card with a dashed edge and a brown Add pill.
///
/// The design adds "+8% strength" to the blurb. That figure would be a
/// completeness weight, and weights belong to the server
/// (`COMPLETENESS_WEIGHTS`), which does not send them — so it is not printed.
class ProfilePrompt extends StatelessWidget {
  const ProfilePrompt({
    super.key,
    required this.title,
    required this.blurb,
    required this.onAdd,
    this.actionLabel = 'Add',
  });

  final String title;
  final String blurb;
  final VoidCallback? onAdd;
  final String actionLabel;

  static const _ink = Color(0xFF5C3D00);
  static const _sub = Color(0xFF7A5A12);
  static const _pill = Color(0xFF8A5A00);

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: const DashedBorderPainter(color: Color(0xFFF2C66B), radius: 20, width: 2),
      child: Material(
        color: const Color(0xFFFFFBEF),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onAdd,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: _ink),
                      ),
                      const SizedBox(height: 2),
                      Text(blurb, style: const TextStyle(fontSize: 12, color: _sub, height: 1.35)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Semantics(
                  button: true,
                  label: '$actionLabel: $title',
                  excludeSemantics: true,
                  child: Material(
                    color: _pill,
                    shape: const StadiumBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onAdd,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: Touch.min, minWidth: 56),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Center(
                            widthFactor: 1,
                            heightFactor: 1,
                            child: Text(
                              actionLabel,
                              style: const TextStyle(
                                fontFamily: Fonts.display,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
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

/// A dashed rounded-rectangle outline. Flutter has no dashed border.
class DashedBorderPainter extends CustomPainter {
  const DashedBorderPainter({
    required this.color,
    this.radius = 16,
    this.width = 1.5,
    this.dash = 6,
    this.gap = 4,
  });

  final Color color;
  final double radius;
  final double width;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = width / 2;
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(inset, inset, size.width - width, size.height - width),
      Radius.circular(radius),
    );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius || oldDelegate.width != width;
}

/// A label over a bold value, two to a row (the design's "Job preferences"
/// grid). A value not filled in reads "Add" in orange.
class ProfileFacts extends StatelessWidget {
  const ProfileFacts({super.key, required this.facts});

  final List<({String label, String? value})> facts;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = (c.maxWidth - 14) / 2;
        return Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            for (final f in facts)
              SizedBox(
                width: w,
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f.label,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF717B9E)),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _blank(f.value) ? 'Add' : f.value!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: _blank(f.value) ? const Color(0xFFB4540E) : C.ink900,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  static bool _blank(String? v) => v == null || v.trim().isEmpty;
}

/// The light page every profile sub-screen sits on: the colour-blob
/// background, a back box, the big title, an optional subtitle and count, and
/// an optional pinned bottom action.
class ProfileSubScaffold extends StatelessWidget {
  const ProfileSubScaffold({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.pill,
    this.bottom,
    this.floatingActionButton,
  });

  final String title;
  final String? subtitle;
  final String? pill;
  final Widget body;
  final Widget? bottom;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Fx.page,
      floatingActionButton: floatingActionButton,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      body: FloodBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FloodTitleBar(
                title: title,
                // A real BackButton dressed as the design's 40px white box, so
                // it keeps the platform's back semantics and tooltip.
                leading: SizedBox(
                  width: Touch.primary,
                  height: Touch.primary,
                  child: Center(
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: C.surface,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: Fx.softShadow,
                      ),
                      child: BackButton(
                        color: C.ink900,
                        style: IconButton.styleFrom(
                          fixedSize: const Size(40, 40),
                          minimumSize: const Size(40, 40),
                          padding: EdgeInsets.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (subtitle != null || pill != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (subtitle != null)
                        Expanded(child: Text(subtitle!, style: profileMuted))
                      else
                        const Spacer(),
                      if (pill != null) ...[
                        const SizedBox(width: 10),
                        FloodPill.tone(pill!, FloodPill.blue),
                      ],
                    ],
                  ),
                ),
              Expanded(child: body),
              if (bottom != null)
                SafeArea(
                  top: false,
                  child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), child: bottom),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The gradient primary action, stretched to the width it is given.
class WideFloodButton extends StatelessWidget {
  const WideFloodButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: FloodButton(label: label, onPressed: onPressed, loading: loading, icon: icon),
      );
}
