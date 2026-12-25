/// Home — the long feed of the final design (Dec 2026, "Option C").
///
/// The featured rail reads **`/api/home/jobs`, not `/api/jobs?per_page=8`** —
/// the latter is a filterless public listing that cannot know about the
/// admin's curation (`is_featured`, `featured_rank`), which is why the chosen
/// order once had no route to the page it was chosen for (rule 13).
///
/// Every section loads on its own and hides itself when its data is empty or
/// its request failed; nothing on this page is sample data.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/flood.dart';
import '../../../data/models/models.dart';
import '../../../routing/router.dart';
import '../../../routing/shell.dart';
import '../authentication/auth_controller.dart';
import '../jobs/jobs_controller.dart';
import '../profile/profile_controller.dart';
import 'home_feed.dart';
import 'home_sections.dart';

/// The stages that count as "shortlisted or further" — `AT_LEAST_SHORTLISTED`
/// in the web dashboard, itself the list the PHP passed to
/// count_for_candidate().
const atLeastShortlisted = {'shortlisted', 'interview', 'offered', 'hired'};

/// "Viewed or further" for the tracker's second step. `rejected` is left out:
/// the stage does not say whether the recruiter opened the application first.
const atLeastViewed = {'viewed', ...atLeastShortlisted};

/// "Interview or further" for the tracker's last step.
const atLeastInterview = {'interview', 'offered', 'hired'};

/// How many applications to read to derive the stage counts. There is no
/// stage-count endpoint, so — exactly as the web dashboard does — they are
/// counted over one generous page. Never used for the Applied figure, which
/// reads the server's `total` (rule 5).
const _deriveLimit = 100;

typedef DashboardCounts = ({
  int applications,
  int shortlisted,
  bool shortlistedCapped,
  int saved,
  List<MyApplicationOut> recent,
  int viewed,
  int interview,

  /// The newest application at the interview stage, if any — the tracker's
  /// call-out.
  MyApplicationOut? interviewing,
});

final dashboardCountsProvider = FutureProvider.autoDispose<DashboardCounts>((ref) async {
  final repo = ref.watch(seekerRepositoryProvider);
  final (apps, saved) = await (
    repo.applications(page: 1, perPage: _deriveLimit),
    repo.saved(page: 1, perPage: 1),
  ).wait;
  int count(Set<String> stages) => apps.items.where((a) => stages.contains(a.status)).length;
  return (
    applications: apps.total,
    shortlisted: count(atLeastShortlisted),
    // Past one page every derived figure is a floor, and says so (rule 5).
    shortlistedCapped: apps.total > apps.items.length,
    saved: saved.total,
    // The newest few, in the order the server sent them (newest first).
    recent: apps.items.take(3).toList(growable: false),
    viewed: count(atLeastViewed),
    interview: count(atLeastInterview),
    interviewing: apps.items.where((a) => a.status == 'interview').firstOrNull,
  );
});

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref
      ..invalidate(profileProvider)
      ..invalidate(homeJobsProvider)
      ..invalidate(suggestedJobsProvider)
      ..invalidate(dashboardCountsProvider)
      ..invalidate(unreadCountProvider)
      ..invalidate(viewersProvider)
      ..invalidate(alertsProvider)
      ..invalidate(skillJobsProvider)
      ..invalidate(skillCountsProvider)
      ..invalidate(topSkillProvider)
      ..invalidate(topSkillFacetsProvider)
      ..invalidate(allFacetsProvider)
      ..invalidate(postedTodayProvider)
      ..invalidate(topCompaniesProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);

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
      backgroundColor: Colors.transparent,
      body: FloodBackground(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: () => _refresh(ref),
            child: ListView(
              // Room under the last card for the floating tab bar.
              padding: const EdgeInsets.only(bottom: Fx.navClearance),
              children: [
                const _Header(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Hi $firstName',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: Fonts.display,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: C.ink900,
                      ),
                    ),
                  ),
                ),
                const _SearchEntry(),
                const ProfileRail(),
                const BoostCard(),
                const SkillsChart(),
                const CitiesChart(),
                const SuggestedSection(),
                for (var i = 0; i < homeSkillRails; i++) SkillRail(rank: i),
                const ExploreTiles(),
                const JobTypeTiles(),
                const FeaturedRail(),
                const TopCompanies(),
                const ViewersCard(),
                const ApplicationsTracker(),
                const CvCard(),
                const AskCard(),
                const AlertStrip(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Wordmark left; bell with the unread badge and the initials avatar right.
class _Header extends ConsumerWidget {
  const _Header();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider).valueOrNull ?? 0;
    final brand = ref.watch(brandingProvider).valueOrNull?.name ?? 'JobsFlood';
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 12, 0),
      child: Row(
        children: [
          Semantics(label: brand, child: const BrandWordmark(height: 28)),
          const Spacer(),
          FloodIconBox(
            icon: Icons.notifications_none_rounded,
            label: 'Notifications',
            badge: unread,
            onTap: () => context.push(Routes.notifications),
          ),
          const SizedBox(width: 2),
          const UserAvatarButton(),
        ],
      ),
    );
  }
}

/// The search entry point. Tapping goes to the Jobs tab rather than opening a
/// second search — one search screen, one filter state.
class _SearchEntry extends StatelessWidget {
  const _SearchEntry();

  static const _hint = 'Search jobs, skills or companies';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Semantics(
        button: true,
        label: _hint,
        excludeSemantics: true,
        child: Container(
          height: 50,
          decoration: const BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.all(Radius.circular(16)),
            boxShadow: Fx.cardShadow,
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: const BorderRadius.all(Radius.circular(16)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => context.go(Routes.jobs),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, size: 19, color: C.ink500),
                    SizedBox(width: 10),
                    // Expanded, not bare: at 390px an unconstrained Text
                    // overflowed the row. Found by the flow tests.
                    Expanded(
                      child: Text(
                        _hint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: C.ink400),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
