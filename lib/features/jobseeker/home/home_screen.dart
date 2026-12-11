/// Home.
///
/// The rail reads **`/api/home/jobs`, not `/api/jobs?per_page=8`** — the latter
/// is a filterless public listing that cannot know about the admin's curation
/// (`is_featured`, `featured_rank`), which is why the chosen order once had no
/// route to the page it was chosen for.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/enums.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/jf.dart';
import '../../../core/widgets/states.dart';
import '../../../data/models/models.dart';
import '../../../routing/router.dart';
import '../../../routing/shell.dart';
import '../applications/applications_screen.dart';
import '../authentication/auth_controller.dart';
import '../jobs/job_card.dart';
import '../jobs/jobs_controller.dart';
import '../profile/profile_controller.dart';

/// The stages that count as "shortlisted or further" — `AT_LEAST_SHORTLISTED`
/// in the web dashboard, itself the list the PHP passed to
/// count_for_candidate().
const atLeastShortlisted = {'shortlisted', 'interview', 'offered', 'hired'};

/// How many applications to read to derive the shortlisted tile. There is no
/// stage-count endpoint, so — exactly as the web dashboard does — it is counted
/// over one generous page. Never used for the Applications tile, which reads
/// the server's `total` (rule 5).
const _deriveLimit = 100;

typedef DashboardCounts = ({
  int applications,
  int shortlisted,
  bool shortlistedCapped,
  int saved,
  List<MyApplicationOut> recent,
});

final dashboardCountsProvider = FutureProvider.autoDispose<DashboardCounts>((ref) async {
  final repo = ref.watch(seekerRepositoryProvider);
  final (apps, saved) = await (
    repo.applications(page: 1, perPage: _deriveLimit),
    repo.saved(page: 1, perPage: 1),
  ).wait;
  return (
    applications: apps.total,
    shortlisted: apps.items.where((a) => atLeastShortlisted.contains(a.status)).length,
    // Past one page the derived figure is a floor, and says so (rule 5).
    shortlistedCapped: apps.total > apps.items.length,
    saved: saved.total,
    // The newest few, in the order the server sent them (newest first).
    recent: apps.items.take(3).toList(growable: false),
  );
});

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final featured = ref.watch(homeJobsProvider);
    final suggested = ref.watch(suggestedJobsProvider);
    final profile = ref.watch(profileProvider);

    // The first word that is a name rather than an initial: "A Tirumurthy"
    // is greeted as Tirumurthy, not "A". Initials-first is the common Indian
    // form, and the web's `split(' ')[0]` greets exactly that person as "Hi A".
    final words = (user?.fullName ?? '')
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();
    final firstName = words.firstWhere(
      (w) => w.replaceAll('.', '').length > 1,
      orElse: () => words.isEmpty ? 'there' : words.first,
    );

    return Scaffold(
      appBar: const MainTopBar(),
      floatingActionButton: JfAskButton(onPressed: () => context.push(Routes.assistant)),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(homeJobsProvider);
          ref.invalidate(suggestedJobsProvider);
          ref.invalidate(profileProvider);
          ref.invalidate(dashboardCountsProvider);
        },
        child: ListView(
          // Bottom room for the floating Ask pill, so it never covers the
          // last card.
          padding: const EdgeInsets.fromLTRB(Sp.x4, 14, Sp.x4, 88),
          children: [
            // The web dashboard's greeting card, with the search entry in it.
            JfGradientCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  JfHeadline(lead: 'Hi $firstName', fontSize: 24),
                  const SizedBox(height: 2),
                  Text(
                    'Your applications and matching openings',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.35,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Search entry point. Tapping goes to the Jobs tab rather
                  // than opening a second search — one search screen, one
                  // filter state.
                  Material(
                    color: C.surface,
                    borderRadius: R.brPill,
                    child: InkWell(
                      onTap: () => context.go(Routes.jobs),
                      borderRadius: R.brPill,
                      child: SizedBox(
                        height: Touch.primary,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            children: [
                              const Icon(Icons.search_rounded, size: 19, color: C.ink500),
                              const SizedBox(width: Sp.x2),
                              // Expanded, not bare: at 390px the unconstrained
                              // Text overflowed the row by 156px. Found by
                              // running the flow tests at a real phone width.
                              Expanded(
                                child: Text(
                                  'Search jobs, skills, companies',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 14, color: C.ink400),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Sp.x3),

            // Profile completeness. Read from the server, never computed here —
            // it is rescored on every write and is a campaign-targeting filter,
            // so a locally-guessed figure would disagree with the one that
            // actually decides things.
            profile.maybeWhen(
              data: (p) => p.profileCompleteness >= 100
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _CompletenessNudge(
                        percent: p.profileCompleteness,
                        hasResume: p.hasResume,
                      ),
                    ),
              orElse: () => const SizedBox.shrink(),
            ),

            _StatTiles(
              completeness: profile.valueOrNull?.profileCompleteness,
            ),
            const SizedBox(height: 14),

            const _RecentApplications(),
            const SizedBox(height: Sp.x5),

            _Rail(
              title: 'Featured jobs',
              jobs: featured,
              onSeeAll: () => context.go(Routes.jobs),
            ),

            const SizedBox(height: Sp.x5),

            _Rail(
              title: 'Suggested for you',
              jobs: suggested,
              emptyMessage:
                  'Add your skills and experience and we will match you to roles.',
              onSeeAll: () => context.go(Routes.jobs),
            ),

            const SizedBox(height: Sp.x5),

            // The directory is a browse surface, not a setting, so it
            // lives here rather than under Settings. There is no room for
            // a sixth bottom tab.
            const _BrowseCompanies(),
          ],
        ),
      ),
    );
  }
}

/// The amber nudge: the server's completeness on a red→orange ring, one line
/// on why it matters, and the way to fix it.
class _CompletenessNudge extends StatelessWidget {
  const _CompletenessNudge({required this.percent, required this.hasResume});

  final int percent;
  final bool hasResume;

  @override
  Widget build(BuildContext context) {
    const wash = Color(0xFFFFF8E6);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JfCard(
          color: wash,
          borderColor: const Color(0xFFF5E2B0),
          radius: R.brLg,
          edge: C.amber500,
          padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x3, Sp.x3, Sp.x3),
          child: Row(
            children: [
              JfRing(percent: percent, center: wash),
              const SizedBox(width: Sp.x3),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'Your profile is $percent% complete. ',
                        style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink900),
                      ),
                      TextSpan(
                        text: hasResume
                            ? 'Recruiters filter on experience, CTC and skills.'
                            : 'Adding your CV makes the biggest difference.',
                      ),
                    ],
                  ),
                  style: const TextStyle(fontSize: 13, height: 1.4, color: C.ink700),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        PrimaryButton(
          label: hasResume ? 'Complete profile' : 'Upload your CV',
          onPressed: () => context.go(Routes.profile),
        ),
      ],
    );
  }
}

class _Rail extends ConsumerWidget {
  const _Rail({
    required this.title,
    required this.jobs,
    this.onSeeAll,
    this.emptyMessage,
  });

  final String title;
  final AsyncValue<List<dynamic>> jobs;
  final VoidCallback? onSeeAll;
  final String? emptyMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        JfSectionTitle(
          title,
          trailing: onSeeAll == null
              ? null
              : TextButton(onPressed: onSeeAll, child: const Text('See all')),
        ),
        const SizedBox(height: Sp.x2),
        jobs.when(
          loading: () => Column(
            children: const [
              JobCardSkeleton(),
              SizedBox(height: Sp.x3),
              JobCardSkeleton(),
            ],
          ),
          error: (e, _) => ErrorView(error: e),
          data: (list) {
            if (list.isEmpty) {
              return JfCard(
                padding: const EdgeInsets.all(Sp.x4),
                child: Text(
                  emptyMessage ?? 'Nothing to show yet.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              );
            }
            return Column(
              children: [
                for (final job in list.take(5))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: JobCard(
                      job: job,
                      onTap: () => context.push(Routes.job(job.id as int)),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// The newest applications, as the web dashboard lists them: employer tile,
/// title, employer and date, and the stage in its colour.
class _RecentApplications extends ConsumerWidget {
  const _RecentApplications();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recent = ref.watch(dashboardCountsProvider).valueOrNull?.recent;
    if (recent == null) return const SizedBox.shrink();

    return JfCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Recent applications',
                    style: TextStyle(
                      fontFamily: Fonts.display,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: C.ink900,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => context.go(Routes.applications),
                  child: const Text('View all'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (recent.isEmpty)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'Jobs you apply to will appear here.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            )
          else
            for (final a in recent) _RecentRow(application: a),
        ],
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.application});
  final MyApplicationOut application;

  @override
  Widget build(BuildContext context) {
    final job = application.job;
    final company = job?.company?.name ?? 'Confidential';
    return InkWell(
      onTap: () => context.push(Routes.job(application.jobId)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: Sp.x3),
        child: Row(
          children: [
            CompanyLogo(path: job?.company?.logoPath, name: company, size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    job?.title ?? 'Job #${application.jobId}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: C.brand500,
                    ),
                  ),
                  Text(
                    '$company · ${niceDate(application.appliedAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: C.ink500),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Sp.x2),
            JfStatusPill(
              label: labelFor(applicationStageLabels, application.status),
              tone: stagePillTone(application.status),
            ),
          ],
        ),
      ),
    );
  }
}

/// Entry point to the employer directory.
///
/// A card rather than a bottom tab: the tab bar already carries five
/// destinations, and browsing companies is an occasional act, not one of the
/// five things a job seeker does every session.
class _BrowseCompanies extends StatelessWidget {
  const _BrowseCompanies();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return JfCard(
      onTap: () => context.push(Routes.companies),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          ToneBadge(icon: Icons.domain_rounded, tone: Tones.sky, size: 36),
          const SizedBox(width: Sp.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Browse companies', style: text.titleSmall),
                const SizedBox(height: 2),
                Text(
                  'See who is hiring and what they have open',
                  style: text.bodySmall,
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: C.brand600),
        ],
      ),
    );
  }
}

/// The web dashboard's four `.tile`s: brand, ok, violet, teal. Each opens the
/// screen its figure comes from.
class _StatTiles extends ConsumerWidget {
  const _StatTiles({required this.completeness});

  final int? completeness;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(dashboardCountsProvider).valueOrNull;
    final tiles = [
      StatTile(
        label: 'Applications',
        value: counts == null ? null : groupIndian(counts.applications),
        icon: Icons.near_me_rounded,
        tone: Tones.brand,
        onTap: () => context.go(Routes.applications),
      ),
      StatTile(
        label: 'Shortlisted or further',
        value: counts == null
            ? null
            : '${groupIndian(counts.shortlisted)}${counts.shortlistedCapped ? '+' : ''}',
        icon: Icons.star_rounded,
        tone: Tones.ok,
        onTap: () => context.go(Routes.applications),
      ),
      StatTile(
        label: 'Saved jobs',
        value: counts == null ? null : groupIndian(counts.saved),
        icon: Icons.bookmark_rounded,
        tone: Tones.violet,
        onTap: () => context.go(Routes.saved),
      ),
      StatTile(
        label: 'Profile strength',
        value: completeness == null ? null : '$completeness%',
        icon: Icons.visibility_rounded,
        tone: Tones.teal,
        onTap: () => context.go(Routes.profile),
      ),
    ];

    return Column(
      children: [
        for (var row = 0; row < 2; row++) ...[
          if (row > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tiles[row * 2]),
                const SizedBox(width: 10),
                Expanded(child: tiles[row * 2 + 1]),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
