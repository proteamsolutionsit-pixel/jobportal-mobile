/// The data behind the long home feed (final design, Dec 2026).
///
/// Every figure here is the server's: a total is read from `total` (rule 5),
/// a capped total is shown as a floor, and nothing is counted from a list the
/// server paged. Each section has its own provider so one failing request
/// hides one section, never the page.
///
/// **Requests are deliberately few.** The production host answers a burst
/// with a JavaScript challenge (CLAUDE.md, "Deployment realities"), so the
/// per-skill search fetches its rail cards in the same request that counts it,
/// and the "Work from home" figure comes out of the facets call already made
/// for the job-type tiles instead of a search of its own. Sections further down
/// are built lazily by the list, so their requests wait until they are reached.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../data/models/facets.dart';
import '../../../data/models/models.dart';
import '../../../data/repositories/jobs_repository.dart';
import '../../../routing/router.dart';
import '../jobs/jobs_controller.dart';
import '../profile/profile_controller.dart';

/// How many of the candidate's skills the "Jobs for your skills" chart counts.
const homeSkillLimit = 5;

/// How many cards a per-skill rail carries. Fetched in the counting request.
const homeRailSize = 6;

/// How many per-skill rails the feed shows.
const homeSkillRails = 2;

/// One skill's open jobs: the server's total (and whether it is a floor), and
/// the first few postings for its rail.
typedef SkillJobs = ({String skill, int total, bool capped, List<JobOut> items});

/// `GET /api/jobs?skills=<skill>&per_page=6` — the count and the rail in one.
final skillJobsProvider =
    FutureProvider.autoDispose.family<JobListOut, String>((ref, skill) {
  return ref
      .watch(jobsRepositoryProvider)
      .search(JobQuery(skills: [skill]), page: 1, perPage: homeRailSize);
});

/// The candidate's first [homeSkillLimit] skills with their open-job totals,
/// largest first. A skill whose search failed is left out rather than shown
/// as zero — a zero would be a claim the server never made.
final skillCountsProvider = FutureProvider.autoDispose<List<SkillJobs>>((ref) async {
  final profile = await ref.watch(profileProvider.future);
  final skills = profile.skills
      .map((s) => s.name.trim())
      .where((s) => s.isNotEmpty)
      .toSet()
      .take(homeSkillLimit)
      .toList(growable: false);
  if (skills.isEmpty) return const [];

  final pending = [for (final s in skills) (s, ref.watch(skillJobsProvider(s).future))];
  final out = <SkillJobs>[];
  for (final (skill, future) in pending) {
    try {
      final r = await future;
      out.add((skill: skill, total: r.total, capped: r.totalCapped, items: r.items));
    } catch (_) {
      // One skill's failure hides that bar, not the chart.
    }
  }
  // Stable sort: equal totals keep the profile's order.
  final indexed = out.indexed.toList()
    ..sort((a, b) {
      final c = b.$2.total.compareTo(a.$2.total);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  return [for (final e in indexed) e.$2];
});

/// The skill with the most open jobs, or null when none has any.
final topSkillProvider = FutureProvider.autoDispose<String?>((ref) async {
  final counts = await ref.watch(skillCountsProvider.future);
  for (final c in counts) {
    if (c.total > 0) return c.skill;
  }
  return null;
});

/// Where the top skill's jobs are: `/api/jobs/facets?skills=<top skill>`.
///
/// One skill, not all of them: the `skills` filter is AND (every term must be
/// on the posting), so filtering by five skills would count the handful of
/// postings that need all five — not "where these jobs are".
final topSkillFacetsProvider =
    FutureProvider.autoDispose<({String skill, JobFacets facets})?>((ref) async {
  final skill = await ref.watch(topSkillProvider.future);
  if (skill == null) return null;
  final facets =
      await ref.watch(jobsRepositoryProvider).facets(JobQuery(skills: [skill]));
  return (skill: skill, facets: facets);
});

/// Facets with no filter: the job-type tiles and the work-from-home count.
final allFacetsProvider = FutureProvider.autoDispose<JobFacets>((ref) {
  return ref.watch(jobsRepositoryProvider).facets(const JobQuery());
});

/// Jobs posted in the last day — `posted_within=1`, one row, read `total`.
final postedTodayProvider = FutureProvider.autoDispose<JobListOut>((ref) {
  return ref
      .watch(jobsRepositoryProvider)
      .search(const JobQuery(postedWithin: 1), page: 1, perPage: 1);
});

/// The directory's first page. The server orders it by open jobs, most first
/// (`api/companies.py`), so the first page *is* "top companies hiring".
final topCompaniesProvider = FutureProvider.autoDispose<CompanyListOut>((ref) {
  return ref.watch(companiesRepositoryProvider).list(page: 1, perPage: 8);
});

/// Open the Jobs tab on [query]. The tab reads [jobQueryProvider], so the
/// list there is the one the tapped figure counted.
void openJobSearch(BuildContext context, WidgetRef ref, JobQuery query) {
  ref.read(jobQueryProvider.notifier).state = query;
  context.go(Routes.jobs);
}
