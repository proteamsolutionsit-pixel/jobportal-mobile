/// The home feed's sections, top to bottom as the final design orders them.
///
/// Each one watches its own provider and returns nothing while loading, on a
/// failure, or when there is nothing real to show — a section never fills in
/// with placeholder figures. A failure in one leaves the rest of the page as
/// it was.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/enums.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/flood.dart';
import '../../../core/widgets/jf.dart';
import '../../../data/models/models.dart';
import '../../../data/repositories/jobs_repository.dart';
import '../../../routing/router.dart';
import '../jobs/jobs_controller.dart';
import '../profile/profile_controller.dart';
import '../profile/profile_screen.dart' show profileSections;
import '../profile/profile_sections.dart' show showCareerSheet;
import 'home_feed.dart';
import 'home_screen.dart';

const _none = SizedBox.shrink();
const _cardMargin = EdgeInsets.fromLTRB(16, 12, 16, 0);

// ---------------------------------------------------------------------------
// Shared pieces
// ---------------------------------------------------------------------------

/// A horizontally scrolling row of equal-height cards.
class _Rail extends StatelessWidget {
  const _Rail({required this.children, this.top = 12});

  final List<Widget> children;
  final double top;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      // Room for the card shadow, which a scroll view would otherwise clip.
      padding: EdgeInsets.fromLTRB(16, top, 16, 10),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// A tappable surface with a gradient or flat fill and the design's 20px
/// corners (the pastel stat cards and explore tiles).
class _Tile extends StatelessWidget {
  const _Tile({
    required this.child,
    required this.onTap,
    required this.semantics,
    this.gradient,
    this.width,
    this.padding = const EdgeInsets.all(14),
    this.radius = 20,
  });

  final Widget child;
  final VoidCallback? onTap;
  final String semantics;
  final Gradient? gradient;
  final double? width;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);
    return Semantics(
      button: onTap != null,
      label: semantics,
      excludeSemantics: true,
      child: Container(
        width: width,
        decoration: BoxDecoration(
          gradient: gradient,
          color: gradient == null ? C.surface : null,
          borderRadius: br,
          boxShadow: gradient == null ? Fx.cardShadow : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: br,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

const _muted = TextStyle(fontSize: 11.5, color: C.ink500);

// ---------------------------------------------------------------------------
// 3. Profile, views and applications
// ---------------------------------------------------------------------------

/// The top rail: profile strength, recruiter views, applications.
class ProfileRail extends ConsumerWidget {
  const ProfileRail({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).valueOrNull;
    final viewers = ref.watch(viewersProvider).valueOrNull;
    final counts = ref.watch(dashboardCountsProvider).valueOrNull;

    final cards = <Widget>[
      if (profile != null) _ProfileCard(profile: profile),
      if (viewers != null && viewers.total > 0)
        _Tile(
          width: 172,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFEDF3FF), Color(0xFFD6E3FF)],
          ),
          semantics: '${viewers.total} recruiters viewed your profile. See who',
          onTap: () => context.push(Routes.settings),
          child: _StatBody(
            value: groupIndian(viewers.total),
            valueColor: C.brand600,
            title: viewers.total == 1 ? 'Recruiter' : 'Recruiters',
            sub: 'viewed your profile',
            subColor: const Color(0xFF4F5F8A),
            icon: Icons.visibility_outlined,
            iconColor: C.brand500,
          ),
        ),
      if (counts != null)
        _Tile(
          width: 172,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFE9FBEE), Color(0xFFC9F1D4)],
          ),
          semantics:
              '${counts.applications} applications, '
              '${resultCount(counts.shortlisted, capped: counts.shortlistedCapped)} shortlisted',
          onTap: () => context.go(Routes.applications),
          child: _StatBody(
            value: groupIndian(counts.applications),
            valueColor: const Color(0xFF1B6E1E),
            title: counts.applications == 1 ? 'Application' : 'Applications',
            sub: '${resultCount(counts.shortlisted, capped: counts.shortlistedCapped)} shortlisted',
            subColor: const Color(0xFF3D6B40),
            icon: Icons.near_me_outlined,
            iconColor: C.ok500,
          ),
        ),
    ];
    if (cards.isEmpty) return _none;
    return _Rail(top: 14, children: cards);
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.profile});
  final SeekerProfileOut profile;

  @override
  Widget build(BuildContext context) {
    // Read from the server, never computed here — it is rescored on every
    // write, so a locally guessed figure would disagree with the one that
    // decides things. The missing count is the profile screen's own seven
    // sections, so the two screens agree.
    final percent = profile.profileCompleteness;
    final missing = profileSections.where((s) => !s.complete(profile)).length;
    final updated = profile.updatedAt == null ? null : timeAgo(profile.updatedAt, fallback: '');

    return _Tile(
      width: 236,
      semantics:
          'Your profile, $percent% complete'
          '${missing > 0 ? ', $missing sections missing' : ''}',
      onTap: () => context.go(Routes.profile),
      child: Row(
        children: [
          JfRing(
            percent: percent,
            size: 56,
            fill: const Color(0xFFE08A00),
            track: const Color(0xFFF1E6CC),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your profile',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: C.ink900),
                ),
                if (updated != null && updated.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    'Updated $updated',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _muted,
                  ),
                ],
                if (missing > 0) ...[
                  const SizedBox(height: 3),
                  Text(
                    '$missing ${missing == 1 ? 'section' : 'sections'} missing',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFC2275F),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatBody extends StatelessWidget {
  const _StatBody({
    required this.value,
    required this.valueColor,
    required this.title,
    required this.sub,
    required this.subColor,
    required this.icon,
    required this.iconColor,
  });

  final String value;
  final Color valueColor;
  final String title;
  final String sub;
  final Color subColor;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontFamily: Fonts.display,
                  fontSize: 26,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  color: valueColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: C.ink900,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: subColor),
              ),
            ],
          ),
        ),
        Icon(icon, size: 22, color: iconColor),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 4. Boost
// ---------------------------------------------------------------------------

/// Shown only while the current CTC is blank — recruiter search filters on
/// it, so a blank one hides the candidate. Opens the same sheet the profile
/// screen uses to edit it.
class BoostCard extends ConsumerWidget {
  const BoostCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profileProvider).valueOrNull;
    if (p == null || p.currentCtc != null) return _none;

    void open() => showCareerSheet(context, ref, p);
    return Padding(
      padding: _cardMargin,
      child: _Tile(
        gradient: const LinearGradient(colors: [Color(0xFFFFF3D6), Color(0xFFFFE2B8)]),
        semantics: 'Add your current CTC. Recruiters filter by it',
        onTap: open,
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFF4B400), Color(0xFFE07A00)],
                ),
              ),
              child: const Icon(Icons.arrow_upward_rounded, size: 19, color: Colors.white),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'BOOST YOUR PROFILE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .6,
                      color: Color(0xFFB4540E),
                    ),
                  ),
                  SizedBox(height: 1),
                  Text(
                    'Add your current CTC — recruiters filter by it',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF5C3D00),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: Color(0xFF8A5A00), borderRadius: R.brPill),
              child: const Text(
                'Add now',
                style: TextStyle(
                  fontFamily: Fonts.display,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 5. Jobs for your skills
// ---------------------------------------------------------------------------

class SkillsChart extends ConsumerWidget {
  const SkillsChart({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(skillCountsProvider).valueOrNull;
    if (counts == null || counts.isEmpty) return _none;
    final max = counts.fold<int>(0, (m, c) => c.total > m ? c.total : m);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FloodSection(
          title: 'Jobs for your skills',
          subtitle: 'Open jobs that need each of your skills',
          action: 'Edit skills',
          onAction: () => context.push(Routes.skills),
        ),
        FloodCard(
          margin: _cardMargin,
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < counts.length; i++)
                FloodBarRow(
                  label: counts[i].skill,
                  value: counts[i].total,
                  max: max,
                  colors: FloodBarRow.palette[i % FloodBarRow.palette.length],
                  valueLabel: resultCount(counts[i].total, capped: counts[i].capped),
                  onTap: () => openJobSearch(context, ref, JobQuery(skills: [counts[i].skill])),
                ),
              const SizedBox(height: 4),
              const Text(
                'Tap a skill to see its jobs',
                style: TextStyle(fontSize: 12, color: C.ink500),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 6. Where these jobs are
// ---------------------------------------------------------------------------

class CitiesChart extends ConsumerWidget {
  const CitiesChart({super.key});

  static String _key(String? s) => (s ?? '').split(',').first.trim().toLowerCase();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(topSkillFacetsProvider).valueOrNull;
    if (data == null) return _none;
    final myCity = _key(ref.watch(profileProvider).valueOrNull?.currentLocation);
    final skill = data.skill;

    final rows = <({String label, int value, bool mine, JobQuery query})>[
      for (final e in data.facets.location.entries.where((e) => e.value > 0).take(6))
        (
          label: e.key,
          value: e.value,
          mine: myCity.isNotEmpty && _key(e.key) == myCity,
          query: JobQuery(skills: [skill], locations: [e.key]),
        ),
    ];
    final remote = data.facets.workMode['remote'] ?? 0;
    if (remote > 0 && !rows.any((r) => _key(r.label) == 'remote')) {
      rows.add((
        label: labelFor(workModeLabels, 'remote'),
        value: remote,
        mine: false,
        query: JobQuery(skills: [skill], workModes: const ['remote']),
      ));
    }
    if (rows.isEmpty) return _none;
    final max = rows.fold<int>(0, (m, r) => r.value > m ? r.value : m);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FloodSection(
          title: 'Where these jobs are',
          subtitle: 'Open $skill jobs by city',
          action: 'All cities',
          onAction: () => openJobSearch(context, ref, JobQuery(skills: [skill])),
        ),
        FloodCard(
          margin: _cardMargin,
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++)
                FloodBarRow(
                  label: rows[i].label,
                  value: rows[i].value,
                  max: max,
                  badge: rows[i].mine ? 'YOUR CITY' : null,
                  colors: FloodBarRow.palette[i % FloodBarRow.palette.length],
                  onTap: () => openJobSearch(context, ref, rows[i].query),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 7. AI suggested for you
// ---------------------------------------------------------------------------

class SuggestedSection extends ConsumerStatefulWidget {
  const SuggestedSection({super.key});

  @override
  ConsumerState<SuggestedSection> createState() => _SuggestedSectionState();
}

class _SuggestedSectionState extends ConsumerState<SuggestedSection> {
  static const _first = 3;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(suggestedJobsProvider).valueOrNull;
    if (list == null || list.isEmpty) return _none;
    final shown = _all ? list : list.take(_first).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FloodSection(
          icon: const Icon(Icons.auto_awesome_rounded, size: 15, color: C.violet500),
          title: 'AI suggested for you',
          subtitle: 'Scored on your skills, experience, location and pay',
          // Expands in place: there is no separate suggestions screen, and
          // "See all" opening an unfiltered search would be a different list.
          action: list.length > _first ? (_all ? 'Show fewer' : 'See all ${list.length}') : null,
          onAction: () => setState(() => _all = !_all),
        ),
        FloodCard(
          margin: _cardMargin,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(
            children: [
              for (var i = 0; i < shown.length; i++) ...[
                if (i > 0) const Divider(height: 1, color: Fx.divider),
                _SuggestedRow(job: shown[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SuggestedRow extends StatelessWidget {
  const _SuggestedRow({required this.job});
  final JobOut job;

  @override
  Widget build(BuildContext context) {
    final company = job.company?.name ?? 'Confidential';
    final pay = payLabel(
      job.minSalary,
      job.maxSalary,
      hidden: job.hideSalary,
      period: job.salaryPeriod,
      mode: job.salaryMode,
    );
    final meta = [company, if (job.location.isNotEmpty) job.location, pay].join(' · ');
    return InkWell(
      onTap: () => context.push(Routes.job(job.id)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Touch.primary),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              CompanyLogo(path: job.company?.logoPath, name: company, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: C.ink900,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: C.ink500),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: C.ink400),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 8 and 11. Job rails
// ---------------------------------------------------------------------------

/// The design's vertical rail card. **Apply opens the job** — an application
/// is never submitted from a home card: the detail screen carries the
/// screening questions, the already-applied state and the confirmation.
class RailJobCard extends StatelessWidget {
  const RailJobCard({super.key, required this.job, this.featured = false});

  final JobOut job;
  final bool featured;

  static const _meta = TextStyle(fontSize: 12.5, color: C.ink700);

  @override
  Widget build(BuildContext context) {
    final company = job.company?.name ?? 'Confidential';
    void open() => context.push(Routes.job(job.id));
    final place = job.location.isEmpty ? 'Location not stated' : job.location;
    final where = job.workMode == 'onsite'
        ? place
        : '$place · ${labelFor(workModeLabels, job.workMode)}';
    final pay = payLabel(
      job.minSalary,
      job.maxSalary,
      hidden: job.hideSalary,
      period: job.salaryPeriod,
      mode: job.salaryMode,
    );
    final closes = _closesIn(job.expiresAt);

    Widget meta(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(icon, size: 14, color: C.ink400),
          const SizedBox(width: 7),
          Expanded(
            child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: _meta),
          ),
        ],
      ),
    );

    return Container(
      width: 262,
      decoration: BoxDecoration(
        color: featured ? null : C.surface,
        gradient: featured
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [C.surface, C.surface, Color(0xFFFFF6E0)],
                stops: [0, .55, 1],
              )
            : null,
        borderRadius: BorderRadius.circular(20),
        boxShadow: Fx.cardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CompanyLogo(path: job.company?.logoPath, name: company, size: 40),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            job.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: C.ink900,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            company,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: C.ink500),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                meta(Icons.location_on_outlined, where),
                meta(Icons.payments_outlined, pay),
                meta(
                  Icons.work_outline_rounded,
                  experienceRangeLabel(job.minExperience, job.maxExperience),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (featured) FloodPill.tone('★ Featured', FloodPill.amber),
                    if (job.vacancies > 0)
                      FloodPill.tone(
                        '${job.vacancies} ${job.vacancies == 1 ? 'vacancy' : 'vacancies'}',
                        FloodPill.grey,
                      ),
                    if (closes != null) FloodPill.tone(closes, FloodPill.pink),
                  ],
                ),
                const Spacer(),
                const SizedBox(height: 12),
                FloodButton(label: 'Apply', height: 40, fontSize: 13.5, onPressed: open),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// "Closes in 3 days" inside the last week of a posting — the job card's rule.
  static String? _closesIn(DateTime? expires) {
    if (expires == null) return null;
    final days = expires.difference(DateTime.now().toUtc()).inHours / 24;
    if (days < 0 || days > 7) return null;
    final d = days.ceil();
    return d <= 1 ? 'Closes today' : 'Closes in $d days';
  }
}

/// "`<Skill>` jobs (N)" — the [rank]th skill by open jobs, from the same request
/// that counted it.
class SkillRail extends ConsumerWidget {
  const SkillRail({super.key, required this.rank});
  final int rank;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(skillCountsProvider).valueOrNull;
    final live = counts?.where((c) => c.total > 0 && c.items.isNotEmpty).toList();
    if (live == null || live.length <= rank) return _none;
    final s = live[rank];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FloodSection(
          title: '${s.skill} jobs',
          count: resultCount(s.total, capped: s.capped),
          subtitle: 'Open jobs that need your ${s.skill} skill',
          action: 'View all',
          onAction: () => openJobSearch(context, ref, JobQuery(skills: [s.skill])),
        ),
        _Rail(children: [for (final j in s.items) RailJobCard(job: j)]),
      ],
    );
  }
}

/// The admin's curated rail — `/api/home/jobs` (rule 13).
class FeaturedRail extends ConsumerWidget {
  const FeaturedRail({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobs = ref.watch(homeJobsProvider).valueOrNull;
    if (jobs == null || jobs.isEmpty) return _none;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FloodSection(
          title: 'Featured jobs',
          action: 'View all',
          onAction: () => context.go(Routes.jobs),
        ),
        _Rail(children: [for (final j in jobs) RailJobCard(job: j, featured: true)]),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 9. Explore more jobs
// ---------------------------------------------------------------------------

/// "Posted today" and "Work from home". The design's "Closing this week" has
/// no server filter behind it, so it is replaced rather than counted from a
/// page of results.
class ExploreTiles extends ConsumerWidget {
  const ExploreTiles({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(postedTodayProvider).valueOrNull;
    final remote = ref.watch(allFacetsProvider).valueOrNull?.workMode['remote'];

    final tiles = <Widget>[
      if (today != null && today.total > 0)
        _ExploreTile(
          value: resultCount(today.total, capped: today.totalCapped),
          label: 'Posted today',
          icon: Icons.star_rounded,
          wash: const [Color(0xFFE9FBEE), Color(0xFFC9F1D4)],
          badge: const [C.ok500, Color(0xFF1F7A22)],
          ink: const Color(0xFF1B6E1E),
          onTap: () => openJobSearch(context, ref, const JobQuery(postedWithin: 1)),
        ),
      if (remote != null && remote > 0)
        _ExploreTile(
          value: '$remote',
          label: 'Work from home',
          icon: Icons.home_work_outlined,
          wash: const [Color(0xFFFFEEF4), Color(0xFFFFD4E3)],
          badge: const [C.pink500, Color(0xFFC2275F)],
          ink: const Color(0xFFC2275F),
          onTap: () => openJobSearch(context, ref, const JobQuery(workModes: ['remote'])),
        ),
    ];
    if (tiles.isEmpty) return _none;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FloodSection(title: 'Explore more jobs'),
        Padding(
          padding: _cardMargin,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tiles[0]),
                const SizedBox(width: 10),
                Expanded(child: tiles.length > 1 ? tiles[1] : const SizedBox()),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ExploreTile extends StatelessWidget {
  const _ExploreTile({
    required this.value,
    required this.label,
    required this.icon,
    required this.wash,
    required this.badge,
    required this.ink,
    required this.onTap,
  });

  final String value;
  final String label;
  final IconData icon;
  final List<Color> wash;
  final List<Color> badge;
  final Color ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _Tile(
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: wash),
      semantics: '$label: $value jobs',
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: badge,
              ),
            ),
            child: Icon(icon, size: 16, color: Colors.white),
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: TextStyle(
              fontFamily: Fonts.display,
              fontSize: 24,
              height: 1,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF2B3048),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 10. Jobs by job type
// ---------------------------------------------------------------------------

/// The design's "Jobs by role" — the server has no role facet, so the tiles
/// are the job-type facet, labelled from the shared vocabulary.
class JobTypeTiles extends ConsumerWidget {
  const JobTypeTiles({super.key});

  static const _tones = [
    FloodPill.blue,
    FloodPill.teal,
    FloodPill.amber,
    FloodPill.violet,
    FloodPill.pink,
    FloodPill.green,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final facets = ref.watch(allFacetsProvider).valueOrNull;
    if (facets == null) return _none;
    final types = [
      for (final t in jobTypeValues)
        if ((facets.jobType[t] ?? 0) > 0) (value: t, count: facets.jobType[t]!),
    ];
    if (types.isEmpty) return _none;

    Widget tile(int i) {
      final t = types[i];
      final tone = _tones[i % _tones.length];
      final label = labelFor(jobTypeLabels, t.value);
      return _Tile(
        radius: 14,
        semantics: '$label: ${t.count} jobs',
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
        onTap: () => openJobSearch(context, ref, JobQuery(jobTypes: [t.value])),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Touch.min),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                    color: C.ink900,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                constraints: const BoxConstraints(minWidth: 28),
                height: 24,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(8)),
                child: Text(
                  groupIndian(t.count),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: tone.fg),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FloodSection(title: 'Jobs by job type'),
        Padding(
          padding: _cardMargin,
          child: Column(
            children: [
              for (var row = 0; row * 2 < types.length; row++) ...[
                if (row > 0) const SizedBox(height: 8),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: tile(row * 2)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: row * 2 + 1 < types.length ? tile(row * 2 + 1) : const SizedBox(),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 12. Top companies hiring
// ---------------------------------------------------------------------------

class TopCompanies extends ConsumerWidget {
  const TopCompanies({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(topCompaniesProvider).valueOrNull;
    final hiring = page?.items.where((c) => (c.jobCount ?? 0) > 0).toList();
    if (hiring == null || hiring.isEmpty) return _none;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FloodSection(
          title: 'Top companies hiring',
          action: 'All companies',
          onAction: () => context.push(Routes.companies),
        ),
        _Rail(children: [for (final c in hiring) _CompanyCard(company: c)]),
      ],
    );
  }
}

class _CompanyCard extends StatelessWidget {
  const _CompanyCard({required this.company});
  final CompanyOut company;

  @override
  Widget build(BuildContext context) {
    final n = company.jobCount ?? 0;
    void open() => context.push('${Routes.companies}/${company.id}');
    return _Tile(
      width: 156,
      semantics: '${company.name}, $n open ${n == 1 ? 'job' : 'jobs'}',
      onTap: open,
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
      child: Column(
        children: [
          CompanyLogo(path: company.logoPath, name: company.name, size: 48),
          const SizedBox(height: 10),
          Text(
            company.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: C.ink900),
          ),
          if ((company.industry ?? '').isNotEmpty) ...[
            const SizedBox(height: 1),
            Text(
              company.industry!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: _muted,
            ),
          ],
          const SizedBox(height: 8),
          Text(
            '$n open ${n == 1 ? 'job' : 'jobs'}',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: C.brand600),
          ),
          const Spacer(),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FloodOutlineButton(label: 'View jobs', height: Touch.min, onPressed: open),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 13. Recruiters are noticing you
// ---------------------------------------------------------------------------

/// The payload's `total` — distinct recruiters — never the list's length:
/// this is the endpoint that once told a candidate opened forty times "3 views".
class ViewersCard extends ConsumerWidget {
  const ViewersCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(viewersProvider).valueOrNull;
    if (v == null || v.total <= 0) return _none;

    // ViewerOut names a viewer by `company` (null for an agency agent) and
    // `recruiter`. Nothing else is read.
    String? nameOf(Map<String, dynamic> row) {
      for (final k in const ['company', 'recruiter']) {
        final s = row[k];
        if (s is String && s.trim().isNotEmpty) return s.trim();
      }
      return null;
    }

    final shown = v.viewers.take(2).toList();
    final names = <String>{for (final r in shown) ?nameOf(r)}.toList();
    final more = v.total - shown.length;
    final who = names.isEmpty
        ? null
        : '${more > 0 ? '${names.join(', ')} and $more more' : names.join(' and ')} looked at your profile';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FloodSection(title: 'Recruiters are noticing you'),
        FloodCard(
          margin: _cardMargin,
          padding: const EdgeInsets.all(16),
          onTap: () => context.push(Routes.settings),
          child: Semantics(
            button: true,
            label: 'Viewed by ${v.total} recruiters. See who viewed',
            excludeSemantics: true,
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [C.brand500, C.violet500],
                    ),
                  ),
                  child: const Icon(Icons.visibility_outlined, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Viewed by ${groupIndian(v.total)} ${v.total == 1 ? 'recruiter' : 'recruiters'}',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: C.ink900,
                        ),
                      ),
                      if (who != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          who,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: C.ink500),
                        ),
                      ],
                      const SizedBox(height: 6),
                      const Text(
                        'See who viewed →',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: C.brand500,
                        ),
                      ),
                    ],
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

// ---------------------------------------------------------------------------
// 14. Your applications
// ---------------------------------------------------------------------------

/// Applied is the server's `total`. The other three are counted over one page
/// of applications (there is no stage-count endpoint), and past one page they
/// carry a "+" because they are floors.
class ApplicationsTracker extends ConsumerWidget {
  const ApplicationsTracker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(dashboardCountsProvider).valueOrNull;
    if (c == null) return _none;
    final capped = c.shortlistedCapped;

    final steps = [
      (label: 'Applied', value: groupIndian(c.applications), color: C.brand500),
      (label: 'Viewed', value: resultCount(c.viewed, capped: capped), color: C.teal500),
      (label: 'Shortlisted', value: resultCount(c.shortlisted, capped: capped), color: C.ok500),
      (label: 'Interview', value: resultCount(c.interview, capped: capped), color: C.violet500),
    ];
    final iv = c.interviewing;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FloodSection(
          title: 'Your applications',
          action: 'View all',
          onAction: () => context.go(Routes.applications),
        ),
        FloodCard(
          margin: _cardMargin,
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
          child: c.applications == 0
              ? const Text(
                  'Jobs you apply to will appear here.',
                  style: TextStyle(fontSize: 13, color: C.ink700),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Stack(
                      children: [
                        Positioned(
                          left: 28,
                          right: 28,
                          top: 19,
                          child: Container(
                            height: 3,
                            decoration: const BoxDecoration(
                              borderRadius: BorderRadius.all(Radius.circular(2)),
                              gradient: LinearGradient(
                                colors: [C.brand500, C.teal500, C.ok500, C.violet500],
                              ),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (final s in steps)
                              Expanded(
                                child: Semantics(
                                  // Its own node: without it the four steps
                                  // merged into the section heading's label.
                                  container: true,
                                  label: '${s.label}: ${s.value}',
                                  excludeSemantics: true,
                                  child: Column(
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: s.color,
                                          shape: BoxShape.circle,
                                        ),
                                        child: FittedBox(
                                          child: Padding(
                                            padding: const EdgeInsets.all(4),
                                            child: Text(
                                              s.value,
                                              style: const TextStyle(
                                                fontFamily: Fonts.display,
                                                fontSize: 15,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        s.label,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: C.ink700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    if (iv != null) ...[
                      const SizedBox(height: 14),
                      Material(
                        color: const Color(0xFFF4EEFF),
                        borderRadius: BorderRadius.circular(14),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => context.push(Routes.job(iv.jobId)),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: Touch.primary),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              child: Row(
                                children: [
                                  const Icon(Icons.event_outlined, size: 16, color: C.violet600),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(
                                            text: iv.job?.company?.name ?? 'A recruiter',
                                            style: const TextStyle(fontWeight: FontWeight.w800),
                                          ),
                                          TextSpan(
                                            text:
                                                ' moved you to interview'
                                                '${iv.job == null ? '' : ' · ${iv.job!.title}'}',
                                          ),
                                        ],
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: Color(0xFF4A2BA8),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 15. CV
// ---------------------------------------------------------------------------

/// The design's "Turn your profile into a CV". The app has no CV builder, so
/// the card offers what it does have: reading a CV into the profile when
/// there is none, and the profile's CV card when there is one.
class CvCard extends ConsumerWidget {
  const CvCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profileProvider).valueOrNull;
    if (p == null) return _none;
    final has = p.hasResume;
    final title = has ? 'Keep your CV current' : 'Add your CV';
    final sub = has
        ? 'Recruiters download the CV on your profile'
        : 'Upload a CV and we fill in your profile from it';
    final action = has ? 'Update my CV' : 'Upload my CV';
    void go() => has ? context.go(Routes.profile) : context.push(Routes.importCv);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 26, 16, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF6C4DF6), C.violet500, C.pink500],
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x4D8951FF), blurRadius: 30, offset: Offset(0, 14)),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const ExcludeSemantics(child: _CvSheet()),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: Fonts.display,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      sub,
                      style: TextStyle(fontSize: 12.5, color: Colors.white.withValues(alpha: .85)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Semantics(
            button: true,
            label: action,
            excludeSemantics: true,
            child: Material(
              color: Colors.white,
              borderRadius: R.brPill,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: go,
                child: SizedBox(
                  height: Touch.primary,
                  child: Center(
                    child: Text(
                      action,
                      style: const TextStyle(
                        fontFamily: Fonts.display,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF6C4DF6),
                      ),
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

class _CvSheet extends StatelessWidget {
  const _CvSheet();

  @override
  Widget build(BuildContext context) {
    Widget line(double w, {Color color = const Color(0xFFE3E7F2), double h = 4, double top = 4}) =>
        Padding(
          padding: EdgeInsets.only(top: top),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: w,
            child: Container(
              height: h,
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
            ),
          ),
        );
    return Container(
      width: 48,
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(color: Color(0x4D140A3C), blurRadius: 18, offset: Offset(0, 8)),
        ],
      ),
      child: Column(
        children: [
          line(.7, color: const Color(0xFF6C4DF6), h: 5, top: 0),
          line(1, top: 6),
          line(.85),
          line(.92),
          line(.6),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 16. Ask JobsFlood AI
// ---------------------------------------------------------------------------

/// Opens the assistant. The field and the two example questions are a
/// preview of it, not inputs: the whole card is one button, and nothing is
/// sent on the reader's behalf.
class AskCard extends StatelessWidget {
  const AskCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FloodSection(title: 'Ask JobsFlood AI'),
        // Labelled outside the card: inside, the card's ink well merges the
        // label into its own node and a screen reader hears it twice.
        Semantics(
          button: true,
          label: 'Ask JobsFlood AI about jobs, your profile or your applications',
          excludeSemantics: true,
          child: FloodCard(
            margin: _cardMargin,
            padding: const EdgeInsets.all(16),
            onTap: () => context.push(Routes.assistant),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(15),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [C.mint, C.teal500],
                        ),
                      ),
                      child: const Icon(Icons.auto_awesome_rounded, size: 20, color: C.night),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'I can find jobs, check your profile or track your applications.',
                        style: TextStyle(fontSize: 13, height: 1.4, color: C.ink700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  height: 46,
                  padding: const EdgeInsets.fromLTRB(14, 0, 5, 0),
                  decoration: BoxDecoration(
                    color: Fx.sunk,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Ask anything about jobs…',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13.5, color: C.ink400),
                        ),
                      ),
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          gradient: Fx.apply,
                        ),
                        child: const Icon(Icons.send_rounded, size: 16, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FloodPill.tone('Jobs that match my skills', FloodPill.teal),
                    FloodPill.tone('How complete is my profile?', FloodPill.blue),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 17. Job alert
// ---------------------------------------------------------------------------

class AlertStrip extends ConsumerWidget {
  const AlertStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(alertsProvider).valueOrNull;
    final active = alerts?.where((a) => a.isActive).toList();
    if (active == null || active.isEmpty) return _none;
    final first = active.first;
    final freq = first.frequency == 'daily' ? 'Daily' : 'Weekly';
    final n = active.length;

    return FloodCard(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      onTap: () => context.push(Routes.alerts),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [C.pink500, Color(0xFFC2275F)],
              ),
            ),
            child: const Icon(Icons.notifications_active_outlined, size: 19, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Job alert: ${first.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: C.ink900,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  '$freq e-mail · $n active ${n == 1 ? 'alert' : 'alerts'}',
                  style: const TextStyle(fontSize: 12, color: C.ink500),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => context.push(Routes.alerts),
            style: TextButton.styleFrom(
              minimumSize: const Size(Touch.primary, Touch.primary),
              foregroundColor: C.brand500,
              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            child: const Text('Manage'),
          ),
        ],
      ),
    );
  }
}
