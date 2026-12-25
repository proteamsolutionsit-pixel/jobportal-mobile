/// The home feed (final design, Dec 2026).
///
/// Each section is fed through its provider so the test controls exactly what
/// the server "said". The assertions are the ones that fail silently in
/// production: a count read from a list instead of `total`, a capped total
/// printed as exact, one failed request blanking the page, and a boost card
/// nagging about a field that is already filled in.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jobportal_mobile/core/providers.dart';
import 'package:jobportal_mobile/core/theme/app_theme.dart';
import 'package:jobportal_mobile/data/models/facets.dart';
import 'package:jobportal_mobile/data/models/models.dart';
import 'package:jobportal_mobile/features/jobseeker/authentication/auth_controller.dart';
import 'package:jobportal_mobile/features/jobseeker/home/home_feed.dart';
import 'package:jobportal_mobile/features/jobseeker/home/home_screen.dart';
import 'package:jobportal_mobile/features/jobseeker/jobs/jobs_controller.dart';
import 'package:jobportal_mobile/features/jobseeker/profile/profile_controller.dart';
import 'package:jobportal_mobile/routing/router.dart';
import 'package:jobportal_mobile/routing/shell.dart';

const _user = {
  'id': 7,
  'email': 'seeker@jobsflood.local',
  'full_name': 'Asha Rao',
  'role': 'seeker',
  'status': 'active',
  'candidate_id': 3,
  'must_set_password': false,
  'email_verified_at': '2026-08-29T09:00:00',
  'impersonating': false,
};

Map<String, dynamic> _profile({Object? ctc = '450000.00'}) => {
      'id': 3,
      'full_name': 'Asha Rao',
      'email': 'seeker@jobsflood.local',
      'is_searchable': true,
      'is_public': false,
      'source': 'self_signup',
      'status': 'active',
      'profile_completeness': 62,
      'has_resume': true,
      'current_location': 'Bengaluru',
      'current_ctc': ctc,
      'skills': [
        {'id': 1, 'name': 'Tally', 'slug': 'tally'},
        {'id': 2, 'name': 'GST', 'slug': 'gst'},
      ],
    };

JobOut _job(int id, String title) => JobOut.decode({
      'id': id,
      'title': title,
      'slug': 'job-$id',
      'description': 'Own the monthly close.',
      'location': 'Bengaluru',
      'min_experience': 3,
      'max_experience': 6,
      'hide_salary': false,
      'skill_level': 'experienced',
      'job_type': 'full_time',
      'work_mode': 'onsite',
      'vacancies': 2,
      'status': 'active',
      'min_salary': '600000.00',
      'max_salary': '900000.00',
      'posted_at': '2026-08-20T10:30:00',
      'company': {'id': 2, 'name': 'Acme Ltd'},
    });

/// One posting per skill on the page, with a much larger server total: the
/// figure on screen must be the total.
final _skillPages = {
  'Tally': JobListOut(items: [_job(41, 'Senior Accountant')], total: 37, page: 1, perPage: 6),
  'GST': JobListOut(
    items: [_job(42, 'GST Executive')],
    total: 50,
    page: 1,
    perPage: 6,
    totalCapped: true,
  ),
};

class _Pushed {
  final paths = <String>[];
}

ProviderScope _scope({
  Map<String, dynamic>? profile,
  bool featuredFails = false,
  ({List<Map<String, dynamic>> viewers, int total})? viewers,
  DashboardCounts? counts,
  required _Pushed pushed,
}) {
  Never fail() => throw Exception('offline');
  Widget page(String name) => Scaffold(body: Text('page:$name'));
  GoRoute route(String path) => GoRoute(
        path: path,
        builder: (_, state) {
          pushed.paths.add(state.uri.toString());
          return page(path);
        },
      );

  final router = GoRouter(
    initialLocation: Routes.home,
    routes: [
      GoRoute(path: Routes.home, builder: (_, _) => const HomeScreen()),
      route(Routes.jobs),
      route('/jobs/:id'),
      route(Routes.applications),
      route(Routes.profile),
      route(Routes.settings),
      route(Routes.skills),
      route(Routes.notifications),
      route(Routes.assistant),
      route(Routes.alerts),
      route(Routes.companies),
      route(Routes.importCv),
    ],
  );

  return ProviderScope(
    overrides: [
      currentUserProvider.overrideWithValue(UserOut.decode(_user)),
      brandingProvider.overrideWith((ref) => fail()),
      unreadCountProvider.overrideWith((ref) => 3),
      profileProvider.overrideWith((ref) => SeekerProfileOut.decode(profile ?? _profile())),
      skillJobsProvider.overrideWith((ref, skill) => _skillPages[skill] ?? fail()),
      topSkillFacetsProvider.overrideWith((ref) => (
            skill: 'Tally',
            facets: const JobFacets(
              track: {},
              workMode: {'remote': 4},
              jobType: {},
              location: {'Bengaluru': 12, 'Pune': 8},
            ),
          )),
      allFacetsProvider.overrideWith((ref) => const JobFacets(
            track: {},
            workMode: {'remote': 9},
            jobType: {'full_time': 30, 'internship': 2},
            location: {},
          )),
      postedTodayProvider.overrideWith(
          (ref) => const JobListOut(items: [], total: 5, page: 1, perPage: 1)),
      suggestedJobsProvider.overrideWith((ref) => [_job(43, 'Audit Associate')]),
      homeJobsProvider.overrideWith(
          (ref) => featuredFails ? fail() : [_job(44, 'Finance Manager')]),
      topCompaniesProvider.overrideWith((ref) => fail()),
      viewersProvider.overrideWith((ref) => viewers ?? fail()),
      alertsProvider.overrideWith((ref) => fail()),
      dashboardCountsProvider.overrideWith((ref) => counts ?? fail()),
    ],
    child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
  );
}

Future<void> _pump(WidgetTester tester, Widget app) async {
  // Tall enough that the lazy list builds every section.
  await tester.binding.setSurfaceSize(const Size(390, 7000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(app);
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('skill counts are the server total, a capped one as a floor',
      (tester) async {
    await _pump(tester, _scope(pushed: _Pushed()));

    expect(find.text('Jobs for your skills'), findsOneWidget);
    // One posting came back for each skill; the totals are 37 and 50-capped.
    expect(find.bySemanticsLabel('Tally: 37 jobs'), findsOneWidget);
    expect(find.bySemanticsLabel('GST: 50+ jobs'), findsOneWidget);
    expect(find.bySemanticsLabel('Tally: 1 jobs'), findsNothing);
    // The rail header carries the same server total.
    expect(find.text('GST jobs  (50+)'), findsOneWidget);
  });

  testWidgets('tapping a skill opens the search filtered by that skill',
      (tester) async {
    final pushed = _Pushed();
    await _pump(tester, _scope(pushed: pushed));

    final container = ProviderScope.containerOf(tester.element(find.byType(HomeScreen)));
    await tester.tap(find.bySemanticsLabel('Tally: 37 jobs'));
    await tester.pumpAndSettle();

    expect(find.text('page:${Routes.jobs}'), findsOneWidget);
    expect(container.read(jobQueryProvider).skills, ['Tally']);
  });

  testWidgets('one failing section hides itself and leaves the rest',
      (tester) async {
    await _pump(tester, _scope(pushed: _Pushed(), featuredFails: true));

    expect(find.text('Featured jobs'), findsNothing);
    expect(find.text('Jobs for your skills'), findsOneWidget);
    expect(find.text('Where these jobs are'), findsOneWidget);
    // The failed viewers and companies requests show nothing, not zeros.
    expect(find.text('Recruiters are noticing you'), findsNothing);
    expect(find.text('Top companies hiring'), findsNothing);
  });

  testWidgets('the candidate\'s own city is marked, and remote has a row',
      (tester) async {
    await _pump(tester, _scope(pushed: _Pushed()));
    expect(find.text('YOUR CITY'), findsOneWidget);
    expect(find.bySemanticsLabel('Remote: 4 jobs'), findsOneWidget);
  });

  testWidgets('the boost card appears only while the current CTC is blank',
      (tester) async {
    await _pump(tester, _scope(pushed: _Pushed(), profile: _profile(ctc: null)));
    expect(find.text('Add now'), findsOneWidget);
  });

  testWidgets('no boost card once the current CTC is filled in', (tester) async {
    await _pump(tester, _scope(pushed: _Pushed()));
    expect(find.text('Profile'), findsNothing);
    expect(find.text('Add now'), findsNothing);
    expect(find.text('Jobs for your skills'), findsOneWidget);
  });

  testWidgets('viewers read the payload total, never the list length',
      (tester) async {
    await _pump(
      tester,
      _scope(
        pushed: _Pushed(),
        viewers: (
          viewers: [
            {'recruiter': 'R One', 'company': 'Wipro', 'view_count': 9, 'resume_download_count': 0},
            {'recruiter': 'R Two', 'company': 'Bosch', 'view_count': 3, 'resume_download_count': 0},
          ],
          total: 40,
        ),
      ),
    );
    expect(find.text('Viewed by 40 recruiters'), findsOneWidget);
    expect(find.text('Wipro, Bosch and 38 more looked at your profile'), findsOneWidget);
    expect(find.text('Viewed by 2 recruiters'), findsNothing);
  });

  testWidgets('derived stage counts carry a "+" past one page', (tester) async {
    await _pump(
      tester,
      _scope(
        pushed: _Pushed(),
        counts: (
          applications: 240,
          shortlisted: 12,
          shortlistedCapped: true,
          saved: 0,
          recent: const <MyApplicationOut>[],
          viewed: 30,
          interview: 4,
          interviewing: null,
        ),
      ),
    );
    expect(find.text('Your applications'), findsOneWidget);
    expect(find.bySemanticsLabel('Applied: 240'), findsOneWidget);
    expect(find.bySemanticsLabel('Shortlisted: 12+'), findsOneWidget);
    expect(find.bySemanticsLabel('Interview: 4+'), findsOneWidget);
  });

  test('atLeastShortlisted is the web dashboard set', () {
    expect(atLeastShortlisted, {'shortlisted', 'interview', 'offered', 'hired'});
  });
}
