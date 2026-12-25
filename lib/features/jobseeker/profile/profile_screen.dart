/// The seeker's profile — the final design (Dec 2026, "Option C").
///
/// **Card-shaped because the API is.** `PATCH /api/seeker/profile` takes a
/// required `section`, so the profile is saved a card at a time and the server
/// decides which fields each section may write (`docs/decisions.md` D-003).
/// One long form with a single Save is not something this endpoint can express.
///
/// **Every number on this screen is the server's.** The strength bar is
/// `profile_completeness`; the "details missing" count is the seven web
/// sections below, each tested against a field the server sent. The design
/// board's "+8% strength" hints are not drawn: they would be completeness
/// weights, which the server owns and does not send.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/flood.dart';
import '../../../core/widgets/states.dart';
import '../../../data/models/models.dart';
import '../../../routing/router.dart';
import '../../../routing/shell.dart';
import '../authentication/auth_controller.dart';
import 'history_screen.dart';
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
    final unread = ref.watch(unreadCountProvider).valueOrNull ?? 0;

    return Scaffold(
      // The shell paints the page and floats the tab bar over it.
      backgroundColor: Colors.transparent,
      body: FloodBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FloodTitleBar(
                title: 'My profile',
                actions: [
                  FloodIconBox(
                    icon: Icons.notifications_none_rounded,
                    label: 'Notifications',
                    badge: unread,
                    onTap: () => context.push(Routes.notifications),
                  ),
                  FloodIconBox(
                    icon: Icons.settings_rounded,
                    label: 'Settings',
                    onTap: () => context.push(Routes.settings),
                  ),
                ],
              ),
              Expanded(
                child: profile.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(profileProvider)),
                  data: (p) => _ProfileBody(profile: p, verified: user?.isEmailVerified ?? false),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileBody extends ConsumerWidget {
  const _ProfileBody({required this.profile, required this.verified});

  final SeekerProfileOut profile;
  final bool verified;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = profile;
    final missing = profileSections.where((s) => !s.complete(p)).toList();
    final hasSummary = p.summary != null && p.summary!.trim().isNotEmpty;

    Widget gap() => const SizedBox(height: 12);

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(profileProvider),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, Fx.navClearance),
        children: [
          _Header(profile: p, verified: verified, missing: missing.length),

          const _Heading('Resume'),
          const ResumeCard(),

          _Heading(
            'Profile summary',
            action: hasSummary ? 'Edit' : null,
            onAction: () => showBasicsSheet(context, ref, p),
          ),
          if (hasSummary)
            FloodCard(
              child: Text(
                p.summary!,
                style: const TextStyle(fontSize: 13.5, height: 1.55, color: C.ink700),
              ),
            )
          else
            ProfilePrompt(
              title: 'Add a profile summary',
              blurb: 'A few lines about your work — the first thing a recruiter reads',
              onAdd: () => showBasicsSheet(context, ref, p),
            ),

          _Heading(
            'Key skills',
            action: p.skills.isEmpty ? null : 'Edit',
            onAction: () => context.push(Routes.skills),
          ),
          if (p.skills.isEmpty)
            ProfilePrompt(
              title: 'Add your key skills',
              blurb: 'Recruiters search by skill — the quickest way to be found',
              onAdd: () => context.push(Routes.skills),
            )
          else
            FloodCard(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  // Each skill in its own tone — the same one it wears on the
                  // web, via toneOf().
                  for (final s in p.skills) _SkillChip(s.name),
                  _AddSkillChip(onTap: () => context.push(Routes.skills)),
                ],
              ),
            ),

          const _HistorySection(
            kind: HistoryKind.employment,
            icon: Icons.business_center_outlined,
            emptyTitle: 'Add your employment',
            emptyBlurb: 'Company, designation and dates — fills your current role',
          ),
          const _HistorySection(
            kind: HistoryKind.education,
            icon: Icons.school_outlined,
            emptyTitle: 'Add your highest education',
            emptyBlurb: 'Degree, college and year',
          ),
          const _HistorySection(
            kind: HistoryKind.certifications,
            icon: Icons.workspace_premium_outlined,
            emptyTitle: 'Add a certification',
            emptyBlurb: 'Certifications help you stand out for specialist roles',
          ),

          _Heading('Basic details', action: 'Edit', onAction: () => showBasicsSheet(context, ref, p)),
          FloodCard(
            padding: const EdgeInsets.all(16),
            child: ProfileFacts(
              facts: [
                (label: 'Headline', value: p.headline),
                (label: 'Mobile number', value: p.phone),
                (label: 'Current location', value: p.currentLocation),
                (label: 'Full name', value: p.fullName),
              ],
            ),
          ),

          _Heading('Current role', action: 'Edit', onAction: () => showCareerSheet(context, ref, p)),
          FloodCard(
            padding: const EdgeInsets.all(16),
            child: ProfileFacts(
              facts: [
                (label: 'Designation', value: p.currentDesignation),
                (label: 'Company', value: p.currentCompany),
                (label: 'Experience', value: experienceLabel(p.experienceYears, p.experienceMonths)),
                (label: 'Notice period', value: p.noticePeriodDays == null ? null : noticeLabel(p.noticePeriodDays)),
                (label: 'Current CTC', value: p.currentCtc == null ? null : inrLakhs(p.currentCtc)),
                (label: 'Expected CTC', value: p.expectedCtc == null ? null : inrLakhs(p.expectedCtc)),
              ],
            ),
          ),

          _Heading('Job preferences', action: 'Edit', onAction: () => showPreferencesSheet(context, ref, p)),
          FloodCard(
            padding: const EdgeInsets.all(16),
            child: ProfileFacts(
              facts: [
                (
                  label: 'Preferred locations',
                  value: p.preferredLocationList.isEmpty ? null : p.preferredLocationList.join(', '),
                ),
                (label: 'Highest education', value: p.highestEducation),
              ],
            ),
          ),

          const _LinksSection(),

          gap(),
          gap(),
          _VisibilityCard(profile: p),
        ],
      ),
    );
  }
}

/// The design's section heading, flush with the 16px card gutter.
class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    // FloodSection's look, but with the action link held to the 32px touch
    // floor rather than Material's padded 48, so a heading with an action and
    // one without sit the same distance above their card.
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 0, 6),
      child: SizedBox(
        height: Touch.min,
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: Fonts.display,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: C.ink900,
                  ),
                ),
              ),
            ),
            if (action != null)
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  minimumSize: const Size(Touch.primary, Touch.min),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: C.brand500,
                  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                child: Text(action!),
              ),
          ],
        ),
      ),
    );
  }
}

/// One of the seven profile sections the web profile counts — `SECTIONS` in
/// `frontend/src/pages/seeker/Profile.tsx`, the same titles, blurbs and
/// completion tests, so "4 details missing" means the same thing on both.
/// Every test reads a field the server sent; nothing is scored here.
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

/// The web profile's strength words, by the server's completeness, with the
/// bar colours the design board uses for each band.
({String label, Color ink, Color track, List<Color> bar}) _strength(int pc) => pc >= 90
    ? (label: 'Excellent', ink: C.ok600, track: const Color(0xFFDDF1DE), bar: const [C.ok500, C.ok600])
    : pc >= 70
        ? (label: 'Good', ink: C.ok600, track: const Color(0xFFDDF1DE), bar: const [Color(0xFF34C3A5), C.ok500])
        : pc >= 40
            ? (label: 'Needs work', ink: const Color(0xFF8A5A00), track: const Color(0xFFF1E6CC), bar: const [Color(0xFFF4B400), Color(0xFFE07A00)])
            : (label: 'Just started', ink: const Color(0xFFC2275F), track: const Color(0xFFFBE0E9), bar: const [Color(0xFFFF8CBE), C.pink500]);

class _Header extends ConsumerWidget {
  const _Header({required this.profile, required this.verified, required this.missing});

  final SeekerProfileOut profile;
  final bool verified;
  final int missing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = profile;
    final pc = p.profileCompleteness.clamp(0, 100);
    final strength = _strength(pc);

    final role = [
      if (_filled(p.currentDesignation)) p.currentDesignation!,
      if (_filled(p.currentCompany)) p.currentCompany!,
    ].join(' · ');
    final where = [
      experienceLabel(p.experienceYears, p.experienceMonths),
      if (_filled(p.currentLocation)) p.currentLocation!,
    ].join(' · ');

    return FloodCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _Photo(profile: p),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.fullName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: Fonts.display,
                        fontSize: 19,
                        height: 1.25,
                        fontWeight: FontWeight.w800,
                        color: C.ink900,
                      ),
                    ),
                    if (role.isNotEmpty)
                      Text(role, maxLines: 2, overflow: TextOverflow.ellipsis, style: profileMuted)
                    else if (_filled(p.headline))
                      Text(p.headline!, maxLines: 2, overflow: TextOverflow.ellipsis, style: profileMuted)
                    else
                      // The prompt opens the form that writes it.
                      InkWell(
                        onTap: () => showBasicsSheet(context, ref, p),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            'Add a headline',
                            style: TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic, color: C.ink400),
                          ),
                        ),
                      ),
                    Text(where, maxLines: 1, overflow: TextOverflow.ellipsis, style: profileMuted),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _EmailRow(email: p.email, verified: verified),
          const SizedBox(height: 14),
          Semantics(
            label: 'Profile $pc% complete',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(text: 'Profile strength'),
                            TextSpan(
                              text: '  · ${strength.label}',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: strength.ink),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.ink900),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$pc%',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: strength.ink),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    height: 8,
                    color: strength.track,
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: pc / 100,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          gradient: LinearGradient(colors: strength.bar),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 7),
          Text(
            missing == 0
                ? 'All ${profileSections.length} sections complete'
                : '$missing detail${missing == 1 ? '' : 's'} missing — add '
                    '${missing == 1 ? 'it' : 'them'} to appear in more recruiter searches',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: missing == 0 ? C.ok600 : const Color(0xFFC2275F),
            ),
          ),
        ],
      ),
    );
  }
}

/// The account's address and whether it is verified.
///
/// The badge means something: registration leaves `email_verified_at` NULL,
/// and signing in with an emailed code (or the verify sheet) is what stamps it.
/// Filling in a form proves nothing about the address in it.
class _EmailRow extends StatelessWidget {
  const _EmailRow({required this.email, required this.verified});

  final String email;
  final bool verified;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: Touch.primary),
      padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
      decoration: BoxDecoration(color: Fx.sunk, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          const Icon(Icons.mail_outline_rounded, size: 16, color: C.brand500),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              email,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: C.ink800),
            ),
          ),
          const SizedBox(width: 6),
          if (verified)
            FloodPill.tone('Verified', FloodPill.green, icon: Icons.check_circle_rounded)
          else
            Semantics(
              button: true,
              label: 'Verify your email',
              excludeSemantics: true,
              child: InkWell(
                onTap: () => showVerifyEmailSheet(context),
                borderRadius: R.brPill,
                child: SizedBox(
                  height: Touch.primary,
                  child: Center(
                    widthFactor: 1,
                    child: FloodPill.tone('Verify your email', FloodPill.amber),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The photo (or initials) with the camera button that replaces it.
class _Photo extends ConsumerWidget {
  const _Photo({required this.profile});
  final SeekerProfileOut profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      width: 76,
      height: 76,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 4,
            child: Avatar(path: profile.photoPath, name: profile.fullName, size: 68),
          ),
          // A 26px blue disc drawn inside a 32px tap target.
          Positioned(
            right: -4,
            bottom: -4,
            child: Semantics(
              label: 'Change photo',
              button: true,
              excludeSemantics: true,
              child: InkResponse(
                onTap: () => uploadPhoto(context, ref),
                radius: 20,
                child: SizedBox(
                  width: Touch.min,
                  height: Touch.min,
                  child: Center(
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: C.brand500,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(Icons.photo_camera_outlined, size: 13, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A skill pill in the skill's own tone.
class _SkillChip extends StatelessWidget {
  const _SkillChip(this.name);
  final String name;

  @override
  Widget build(BuildContext context) {
    final t = Tones.of(toneOf(name));
    return Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: t.wash, borderRadius: R.brPill),
      child: Text(
        name,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: t.ink, height: 1.3),
      ),
    );
  }
}

class _AddSkillChip extends StatelessWidget {
  const _AddSkillChip({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Add skill',
      excludeSemantics: true,
      child: CustomPaint(
        foregroundPainter: const DashedBorderPainter(color: Color(0xFFC3AEFF), radius: 16, width: 1.5),
        child: Material(
          color: C.surface,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: const SizedBox(
              height: 32,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    '+ Add skill',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.violet600),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Employment, education or certifications: the rows as the server ordered
/// them, "+ Add" opening the entry form, and a tap on the card opening the
/// full list where rows are edited and deleted.
class _HistorySection extends ConsumerWidget {
  const _HistorySection({
    required this.kind,
    required this.icon,
    required this.emptyTitle,
    required this.emptyBlurb,
  });

  final HistoryKind kind;
  final IconData icon;
  final String emptyTitle;
  final String emptyBlurb;

  static const _shown = 3;

  Future<void> _add(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        // Above the floating tab bar, which the shell paints over its own
        // navigator (extendBody).
        useRootNavigator: true,
        isScrollControlled: true,
        builder: (_) => HistoryEntrySheet(kind: kind),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(historyProvider(kind));
    final empty = entries.valueOrNull?.isEmpty ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(kind.label, action: empty ? null : '+ Add', onAction: () => _add(context)),
        entries.when(
          loading: () => const FloodCard(child: Skeleton(height: 40)),
          error: (_, _) => FloodCard(
            onTap: () => ref.invalidate(historyProvider(kind)),
            child: const Text('Could not load right now. Tap to retry.', style: profileMuted),
          ),
          data: (list) {
            if (list.isEmpty) {
              return ProfilePrompt(title: emptyTitle, blurb: emptyBlurb, onAdd: () => _add(context));
            }
            return FloodCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              onTap: () => context.push(Routes.history(kind)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                // In the order received. history.py's *_order() helpers decide
                // it, each ending id.desc(); re-sorting here would make this
                // screen and the resume disagree about the same rows.
                children: [
                  for (var i = 0; i < list.length && i < _shown; i++) ...[
                    if (i > 0) const Divider(height: 1, color: Fx.divider),
                    _HistoryRow(entry: list[i], icon: icon, first: i == 0),
                  ],
                  const Divider(height: 1, color: Fx.divider),
                  SizedBox(
                    height: Touch.primary,
                    child: Row(
                      children: [
                        Text(
                          list.length > _shown ? '+ ${list.length - _shown} more · Manage' : 'Manage',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.brand500),
                        ),
                        const Spacer(),
                        const Icon(Icons.chevron_right_rounded, size: 20, color: C.brand500),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.entry, required this.icon, required this.first});

  final HistoryEntry entry;
  final IconData icon;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final line = [?entry.subtitle, ?entry.period].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: first ? const Color(0xFFEDF4FF) : const Color(0xFFF1F3F9),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 18, color: first ? C.brand500 : const Color(0xFF717B9E)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.ink900),
                ),
                if (line.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(line, style: profileMuted),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LinksSection extends ConsumerWidget {
  const _LinksSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final links = ref.watch(linksProvider);
    final empty = links.valueOrNull?.isEmpty ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading('Online presence', action: empty ? null : 'Manage', onAction: () => context.push(Routes.links)),
        links.when(
          loading: () => const FloodCard(child: Skeleton(height: 32)),
          error: (_, _) => FloodCard(
            onTap: () => ref.invalidate(linksProvider),
            child: const Text('Could not load right now. Tap to retry.', style: profileMuted),
          ),
          data: (list) => list.isEmpty
              ? ProfilePrompt(
                  title: 'Add your LinkedIn or portfolio',
                  blurb: 'Show recruiters more of your work',
                  onAdd: () => context.push(Routes.links),
                )
              : FloodCard(
                  onTap: () => context.push(Routes.links),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final l in list)
                        FloodPill.tone(
                          l.label ?? l.url,
                          l.isSafe ? FloodPill.blue : FloodPill.grey,
                          icon: l.isSafe ? Icons.link_rounded : Icons.warning_amber_rounded,
                        ),
                    ],
                  ),
                ),
        ),
      ],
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

    Widget row({
      required bool value,
      required ValueChanged<bool> onChanged,
      required String title,
      required String subtitle,
    }) =>
        SwitchListTile(
          value: value,
          onChanged: onChanged,
          activeThumbColor: Colors.white,
          activeTrackColor: C.ok500,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          title: Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.ink900),
          ),
          subtitle: Text(subtitle, style: profileMuted),
        );

    return FloodCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          row(
            value: profile.isSearchable,
            onChanged: (v) => set(searchable: v),
            title: 'Let recruiters find me',
            subtitle: 'Show my profile in recruiter search',
          ),
          const Divider(height: 1, color: Fx.divider),
          row(
            value: profile.isPublic,
            onChanged: (v) => set(public: v),
            title: 'Public profile page',
            subtitle: 'Anyone with the link can view your profile',
          ),
        ],
      ),
    );
  }
}
