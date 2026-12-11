/// The seeker's profile.
///
/// **Card-shaped because the API is.** `PATCH /api/seeker/profile` takes a
/// required `section`, so the profile is saved a card at a time and the server
/// decides which fields each section may write (`docs/decisions.md` D-003).
/// One long form with a single Save is not something this endpoint can express.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/jf.dart';
import '../../../core/widgets/states.dart';
import '../../../data/models/models.dart';
import '../../../routing/router.dart';
import '../../../routing/shell.dart';
import '../authentication/auth_controller.dart';
import 'profile_controller.dart';
import 'profile_sections.dart';
import 'resume_card.dart';
import 'verify_email_sheet.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final user = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: MainTopBar(
        actions: [
          const NotificationBell(),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.push(Routes.settings),
            constraints: const BoxConstraints(minWidth: Touch.primary, minHeight: Touch.primary),
            icon: const Icon(Icons.settings_rounded, size: 24, color: C.ink700),
          ),
        ],
      ),
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) =>
            ErrorView(error: e, onRetry: () => ref.invalidate(profileProvider)),
        data: (p) {
          final missing = profileSections.where((s) => !s.complete(p)).toList();
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(profileProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x3, Sp.x4, Sp.x6),
              children: [
                _Header(
                  profile: p,
                  verified: user?.isEmailVerified ?? false,
                  done: profileSections.length - missing.length,
                ),
                const SizedBox(height: Sp.x3),

                if (missing.isNotEmpty) ...[
                  _ThingsLeft(profile: p, missing: missing),
                  const SizedBox(height: Sp.x3),
                ],

                const ResumeCard(),
                const SizedBox(height: Sp.x3),
              SectionCard(
                title: 'About you',
                icon: Icons.person_outline_rounded,
                tone: Tones.brand,
                actionLabel: 'Edit',
                onAction: () => showBasicsSheet(context, ref, p),
                child: Column(
                  children: [
                    DetailRow('Headline', p.headline ?? 'Not added'),
                    DetailRow('Phone', p.phone ?? 'Not added'),
                    DetailRow('Location', p.currentLocation ?? 'Not added'),
                    if (p.summary != null && p.summary!.isNotEmpty) ...[
                      const SizedBox(height: Sp.x2),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          p.summary!,
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.55,
                            color: C.ink700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: Sp.x3),

              SectionCard(
                title: 'Current role',
                icon: Icons.work_outline_rounded,
                tone: Tones.violet,
                actionLabel: 'Edit',
                onAction: () => showCareerSheet(context, ref, p),
                child: Column(
                  children: [
                    DetailRow('Designation', p.currentDesignation ?? 'Not added'),
                    DetailRow('Company', p.currentCompany ?? 'Not added'),
                    DetailRow(
                      'Experience',
                      experienceLabel(p.experienceYears, p.experienceMonths),
                    ),
                    DetailRow('Current CTC', inrLakhs(p.currentCtc, fallback: 'Not added')),
                    DetailRow('Expected CTC', inrLakhs(p.expectedCtc, fallback: 'Not added')),
                    DetailRow('Notice period', noticeLabel(p.noticePeriodDays)),
                  ],
                ),
              ),
              const SizedBox(height: Sp.x3),

              SectionCard(
                title: 'Skills',
                icon: Icons.bolt_outlined,
                tone: Tones.amber,
                actionLabel: p.skills.isEmpty ? 'Add' : 'Edit',
                onAction: () => context.push(Routes.skills),
                child: p.skills.isEmpty
                    ? Text(
                        'Recruiters search by skill. Adding yours is the single '
                        'quickest way to be found.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      )
                    : Wrap(
                        spacing: Sp.x2,
                        runSpacing: Sp.x2,
                        children: [
                          // Each skill in its own tone — the same one it
                          // wears on the web, via toneOf().
                          for (final s in p.skills) Tag.tone(s.name),
                        ],
                      ),
              ),
              const SizedBox(height: Sp.x3),

              _HistoryCard(
                kind: HistoryKind.employment,
                icon: Icons.business_center_outlined,
                tone: Tones.teal,
                empty: 'Add the roles you have held.',
              ),
              const SizedBox(height: Sp.x3),
              _HistoryCard(
                kind: HistoryKind.education,
                icon: Icons.school_outlined,
                tone: Tones.sky,
                empty: 'Add your qualifications.',
              ),
              const SizedBox(height: Sp.x3),
              _HistoryCard(
                kind: HistoryKind.certifications,
                icon: Icons.workspace_premium_outlined,
                tone: Tones.pink,
                empty: 'Add any certifications you hold.',
              ),
              const SizedBox(height: Sp.x3),

              _LinksCard(),
              const SizedBox(height: Sp.x3),

              SectionCard(
                title: 'Preferences',
                icon: Icons.tune_rounded,
                tone: Tones.brand,
                actionLabel: 'Edit',
                onAction: () => showPreferencesSheet(context, ref, p),
                child: Column(
                  children: [
                    DetailRow(
                      'Preferred locations',
                      p.preferredLocationList.isEmpty
                          ? 'Not added'
                          : p.preferredLocationList.join(', '),
                    ),
                    DetailRow('Highest education', p.highestEducation ?? 'Not added'),
                  ],
                ),
              ),
              const SizedBox(height: Sp.x3),

              _VisibilityCard(profile: p),
            ],
          ),
          );
        },
      ),
    );
  }
}

/// One of the seven profile sections the web profile counts — `SECTIONS` in
/// `frontend/src/pages/seeker/Profile.tsx`, the same titles, blurbs and
/// completion tests, so "1 of 7 sections complete" means the same thing on
/// both. Every test reads a field the server sent; nothing is scored here.
typedef ProfileSection = ({
  String key,
  String title,
  String blurb,
  bool Function(SeekerProfileOut p) complete,
});

bool _filled(Object? v) => v != null && v != '';

final profileSections = <ProfileSection>[
  (
    key: 'basics',
    title: 'Basic details',
    blurb: "Name, contact and where you're based",
    complete: (p) => _filled(p.fullName) && _filled(p.phone) && _filled(p.currentLocation),
  ),
  (
    key: 'summary',
    title: 'About you',
    blurb: 'A headline and summary — the first thing a recruiter reads',
    complete: (p) => _filled(p.summary),
  ),
  (
    key: 'work',
    title: 'Employment',
    blurb: "Where you work now and how long you've been working",
    complete: (p) => _filled(p.currentCompany) && _filled(p.currentDesignation),
  ),
  (
    key: 'salary',
    title: 'Salary & notice period',
    blurb: 'Recruiters filter hard on these — blank hides you',
    complete: (p) => p.currentCtc != null && p.noticePeriodDays != null,
  ),
  (
    key: 'skills',
    title: 'Key skills',
    blurb: 'The single biggest factor in whether recruiters find you',
    complete: (p) => p.skills.isNotEmpty,
  ),
  (
    key: 'education',
    title: 'Education',
    blurb: 'Your highest qualification',
    complete: (p) => _filled(p.highestEducation),
  ),
  (
    key: 'resume',
    title: 'Resume',
    blurb: "Most recruiters won't shortlist without one",
    complete: (p) => p.hasResume,
  ),
];

/// The web profile's strength words, by the server's completeness.
({String label, PillTone tone, Color solid, Gradient bar}) _strength(int pc) => pc >= 90
    ? (label: 'Excellent', tone: Pills.green, solid: C.ok500, bar: const LinearGradient(colors: [C.ok500, C.ok500]))
    : pc >= 70
        ? (label: 'Good', tone: Pills.green, solid: C.ok500, bar: const LinearGradient(colors: [C.ok600, C.ok500]))
        : pc >= 40
            ? (label: 'Needs work', tone: Pills.amber, solid: C.amber500, bar: const LinearGradient(colors: [C.amber500, Color(0xFFF0B42E)]))
            : (label: 'Just started', tone: Pills.red, solid: C.bad500, bar: Gradients.strength);

class _Header extends ConsumerWidget {
  const _Header({required this.profile, required this.verified, required this.done});

  final SeekerProfileOut profile;
  final bool verified;
  final int done;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pc = profile.profileCompleteness;
    final strength = _strength(pc);

    return JfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The web profile's band.
          const SizedBox(
            height: 74,
            child: JfGradientCard(
              radius: BorderRadius.zero,
              padding: EdgeInsets.zero,
              gradient: LinearGradient(
                begin: Alignment(-0.94, -0.34),
                end: Alignment(0.94, 0.34),
                colors: [Color(0xEB275DF5), Color(0xD96A5CF6), Color(0xD97CA3FA)],
                stops: [0, 0.6, 1],
              ),
              child: SizedBox.expand(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      // 80px of photo in a 50px slot: the top 30px rises over
                      // the band, as the web's does, without leaving a gap.
                      SizedBox(
                        width: 80,
                        height: 50,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned(top: -30, left: 0, child: _Photo(profile: profile)),
                          ],
                        ),
                      ),
                      const SizedBox(width: Sp.x3),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profile.fullName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: Fonts.display,
                                  fontSize: 20,
                                  height: 1.25,
                                  fontWeight: FontWeight.w600,
                                  color: C.ink900,
                                ),
                              ),
                              // The headline, or the prompt to add one — the
                              // prompt opens the form that writes it.
                              if (profile.headline != null && profile.headline!.isNotEmpty)
                                Text(
                                  profile.headline!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13, color: C.ink700),
                                )
                              else
                                InkWell(
                                  onTap: () => showBasicsSheet(context, ref, profile),
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 2),
                                    child: Text(
                                      'Add a headline',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontStyle: FontStyle.italic,
                                        color: C.ink400,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: Sp.x3),
                Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: JfOutlinePill(
                              label: 'Import CV',
                              onPressed: () => context.push(Routes.importCv),
                            ),
                          ),
                          const SizedBox(width: Sp.x2),
                          Expanded(
                            child: JfOutlinePill(
                              label: 'Edit details',
                              color: C.brand500,
                              borderColor: C.brand500,
                              onPressed: () => showBasicsSheet(context, ref, profile),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Sp.x3),
                      _InfoBox(
                        label: 'EMAIL',
                        value: profile.email,
                        icon: Icons.mail_rounded,
                        tone: _Info.blue,
                        // The badge means something now: registration leaves
                        // email_verified_at NULL, and signing in with an emailed
                        // code is what stamps it. Filling in a form proves
                        // nothing about the address in it.
                        trailing: verified
                            ? const JfStatusPill(label: 'Verified', tone: Pills.green)
                            : Semantics(
                                button: true,
                                child: InkWell(
                                  onTap: () => showVerifyEmailSheet(context),
                                  borderRadius: R.brPill,
                                  child: const SizedBox(
                                    height: Touch.min,
                                    child: Center(
                                      child: JfStatusPill(label: 'Verify your email', tone: Pills.amber),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(height: Sp.x2),
                      Row(
                        children: [
                          Expanded(
                            child: _InfoBox(
                              label: 'PHONE',
                              value: profile.phone ?? 'Not added',
                              icon: Icons.phone_rounded,
                              tone: _Info.teal,
                            ),
                          ),
                          const SizedBox(width: Sp.x2),
                          Expanded(
                            child: _InfoBox(
                              label: 'LOCATION',
                              value: profile.currentLocation ?? 'Not added',
                              icon: Icons.place_rounded,
                              tone: _Info.pink,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Sp.x2),
                      Row(
                        children: [
                          Expanded(
                            child: _InfoBox(
                              label: 'EXPERIENCE',
                              value: experienceLabel(profile.experienceYears, profile.experienceMonths),
                              icon: Icons.work_rounded,
                              tone: _Info.violet,
                            ),
                          ),
                          const SizedBox(width: Sp.x2),
                          Expanded(
                            child: _InfoBox(
                              label: 'NOTICE',
                              value: noticeLabel(profile.noticePeriodDays),
                              icon: Icons.schedule_rounded,
                              tone: _Info.amber,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Sp.x3),
                      // Profile strength: the server's completeness, the web's
                      // word for it, and the seven-section count.
                      Container(
                        padding: const EdgeInsets.all(Sp.x3),
                        decoration: BoxDecoration(
                          borderRadius: R.brLg,
                          border: Border.all(color: const Color(0xFFE2E6F5)),
                          gradient: const LinearGradient(
                            begin: Alignment(-1, -0.2),
                            end: Alignment(1, 0.2),
                            colors: [Color(0xFFEEF3FF), Color(0xFFFDEEF3)],
                          ),
                        ),
                        child: Row(
                          children: [
                            JfRing(
                              percent: pc,
                              size: 46,
                              track: C.line,
                              fill: strength.solid,
                            ),
                            const SizedBox(width: Sp.x3),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      const Text(
                                        'Profile strength',
                                        style: TextStyle(
                                          fontFamily: Fonts.display,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: C.ink900,
                                        ),
                                      ),
                                      JfStatusPill(label: strength.label, tone: strength.tone),
                                    ],
                                  ),
                                  const SizedBox(height: 7),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(3),
                                    child: Container(
                                      height: 6,
                                      color: Colors.white,
                                      alignment: Alignment.centerLeft,
                                      child: FractionallySizedBox(
                                        widthFactor: pc.clamp(0, 100) / 100,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(gradient: strength.bar),
                                          child: const SizedBox.expand(),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    '$done of ${profileSections.length} sections complete',
                                    style: const TextStyle(fontSize: 11.5, color: C.ink500),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The photo, ringed in white over the band, with the camera button that
/// replaces it.
class _Photo extends ConsumerWidget {
  const _Photo({required this.profile});
  final SeekerProfileOut profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Color(0x2E121224), blurRadius: 16)],
          ),
          child: Avatar(path: profile.photoPath, name: profile.fullName, size: 72),
        ),
        Positioned(
          right: -2,
          bottom: -2,
          child: Semantics(
            label: 'Change photo',
            button: true,
            excludeSemantics: true,
            child: Material(
              color: C.brand500,
              shape: const CircleBorder(side: BorderSide(color: Colors.white, width: 2)),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => uploadPhoto(context, ref),
                child: const SizedBox(
                  width: Touch.min,
                  height: Touch.min,
                  child: Icon(Icons.camera_alt_rounded, size: 15, color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The colour-coded fact boxes under the profile header.
typedef _InfoTone = ({Color bg, Color border, Color solid, Color ink});

abstract final class _Info {
  static const _InfoTone blue = (bg: Color(0xFFEEF3FF), border: Color(0xFFD6E1FD), solid: C.brand500, ink: C.brand500);
  static const _InfoTone teal = (bg: Color(0xFFE6F6F4), border: Color(0xFFC8EBE7), solid: C.teal500, ink: Color(0xFF0B7D77));
  static const _InfoTone pink = (bg: Color(0xFFFDEEF3), border: Color(0xFFF7D3DF), solid: C.pink500, ink: Color(0xFFC2275F));
  static const _InfoTone violet = (bg: Color(0xFFF3EEFF), border: Color(0xFFE2D6FF), solid: C.violet500, ink: Color(0xFF6E38E8));
  static const _InfoTone amber = (bg: Color(0xFFFFF6E0), border: Color(0xFFF5E2B0), solid: C.amber500, ink: C.warn600);
}

class _InfoBox extends StatelessWidget {
  const _InfoBox({
    required this.label,
    required this.value,
    required this.icon,
    required this.tone,
    this.trailing,
  });

  final String label;
  final String value;
  final IconData icon;
  final _InfoTone tone;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.fromLTRB(8, 7, 10, 7),
      decoration: BoxDecoration(
        color: tone.bg,
        borderRadius: R.brLg,
        border: Border.all(color: tone.border),
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(color: tone.solid, shape: BoxShape.circle),
            child: Icon(icon, size: 14, color: Colors.white),
          ),
          const SizedBox(width: Sp.x2),
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: tone.ink,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: C.ink900),
                  ),
                ],
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 6), trailing!],
        ],
      ),
    );
  }
}

/// "6 things left · 70% to go" — the sections still empty, each opening the
/// form that fills it. The "to go" figure is 100 minus the server's score.
class _ThingsLeft extends ConsumerWidget {
  const _ThingsLeft({required this.profile, required this.missing});

  final SeekerProfileOut profile;
  final List<ProfileSection> missing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    VoidCallback? open(String key) => switch (key) {
          'basics' || 'summary' => () => showBasicsSheet(context, ref, profile),
          'work' || 'salary' => () => showCareerSheet(context, ref, profile),
          'skills' => () => context.push(Routes.skills),
          'education' => () => showPreferencesSheet(context, ref, profile),
          'resume' => () => context.push(Routes.importCv),
          _ => null,
        };

    final pills = [C.brand500, C.violet500, C.teal500, C.amber500, C.pink500, C.lime500, C.sky500];

    return JfCard(
      borderColor: const Color(0xFFF0D9A0),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${missing.length} thing${missing.length == 1 ? '' : 's'} left',
                  style: const TextStyle(
                    fontFamily: Fonts.display,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: C.ink900,
                  ),
                ),
              ),
              JfStatusPill(
                label: '${100 - profile.profileCompleteness}% to go',
                tone: Pills.amber,
              ),
            ],
          ),
          for (final s in missing)
            InkWell(
              onTap: open(s.key),
              borderRadius: R.brMd,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: pills[profileSections.indexOf(s) % pills.length],
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.add_rounded, size: 16, color: Colors.white),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Add ${s.title.toLowerCase()}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: C.ink900,
                            ),
                          ),
                          Text(s.blurb, style: const TextStyle(fontSize: 12, color: C.ink500)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HistoryCard extends ConsumerWidget {
  const _HistoryCard({
    required this.kind,
    required this.icon,
    required this.tone,
    required this.empty,
  });

  final HistoryKind kind;
  final IconData icon;
  final Tone tone;
  final String empty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(historyProvider(kind));

    return SectionCard(
      title: kind.label,
      icon: icon,
      tone: tone,
      actionLabel: 'Manage',
      onAction: () => context.push(Routes.history(kind)),
      child: entries.when(
        loading: () => const Skeleton(height: 40),
        error: (_, _) => Text(
          'Could not load right now.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        data: (list) {
          if (list.isEmpty) {
            return Text(empty, style: Theme.of(context).textTheme.bodyMedium);
          }
          return Column(
            // In the order received. history.py's *_order() helpers decide it,
            // each ending id.desc(); re-sorting here would make this screen and
            // the resume disagree about the same rows.
            children: [
              for (final e in list.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: Sp.x2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Icon(Icons.circle, size: 7, color: tone.solid),
                      ),
                      const SizedBox(width: Sp.x3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e.title,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: C.ink800,
                              ),
                            ),
                            // "IIT Delhi, 2016–2020, Grade 8.2" under
                            // "B.Tech — Computer Science".
                            if (e.details.isNotEmpty)
                              Text(
                                e.details.join(', '),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              if (list.length > 3)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '+ ${list.length - 3} more',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _LinksCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final links = ref.watch(linksProvider);

    return SectionCard(
      title: 'Online presence',
      icon: Icons.link_rounded,
      tone: Tones.lime,
      actionLabel: 'Manage',
      onAction: () => context.push(Routes.links),
      child: links.when(
        loading: () => const Skeleton(height: 32),
        error: (_, _) => Text(
          'Could not load right now.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        data: (list) => list.isEmpty
            ? Text(
                'Add your LinkedIn, GitHub or portfolio.',
                style: Theme.of(context).textTheme.bodyMedium,
              )
            : Wrap(
                spacing: Sp.x2,
                runSpacing: Sp.x2,
                children: [
                  for (final l in list)
                    Tag(l.label ?? l.url, icon: Icons.open_in_new_rounded),
                ],
              ),
      ),
    );
  }
}

class _VisibilityCard extends ConsumerWidget {
  const _VisibilityCard({required this.profile});
  final SeekerProfileOut profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> set({bool? searchable, bool? public}) async {
      try {
        await ref.read(seekerRepositoryProvider).updatePrivacy(
              isSearchable: searchable,
              isPublic: public,
            );
        ref.invalidate(profileProvider);
      } on ApiException catch (e) {
        if (context.mounted) showSnack(context, e.message, bad: true);
      }
    }

    return SectionCard(
      title: 'Visibility',
      icon: Icons.visibility_outlined,
      tone: Tones.ok,
      padding: EdgeInsets.zero,
      // Material between the card's coloured Container and the tiles: a
      // ListTile inside a DecoratedBox that paints a background asserts,
      // because its own ink splashes would be invisible underneath.
      child: Material(
        color: Colors.transparent,
        child: Column(
        children: [
          SwitchListTile(
            value: profile.isSearchable,
            onChanged: (v) => set(searchable: v),
            title: const Text('Let recruiters find me'),
            subtitle: const Text('Your profile appears in recruiter searches.'),
            contentPadding: const EdgeInsets.symmetric(horizontal: Sp.x4),
          ),
          const Divider(height: 1),
          SwitchListTile(
            value: profile.isPublic,
            onChanged: (v) => set(public: v),
            title: const Text('Public profile page'),
            subtitle: const Text('Anyone with the link can view your profile.'),
            contentPadding: const EdgeInsets.symmetric(horizontal: Sp.x4),
          ),
        ],
        ),
      ),
    );
  }
}
