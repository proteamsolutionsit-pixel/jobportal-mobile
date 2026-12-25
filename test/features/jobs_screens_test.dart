/// Find jobs and job detail, as redrawn to the final design (Dec 2026).
///
/// These pin the behaviour the new look must not lose: the count is the
/// payload's `total` (and says "+" when capped), filter chips write the same
/// query the sheet does, the close date goes through the one date formatter,
/// only facts the posting states are shown, profile-skill matching only runs
/// for a signed-in seeker, and an applied posting offers no second Apply.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobportal_mobile/core/theme/app_theme.dart';
import 'package:jobportal_mobile/core/utils/format.dart';
import 'package:jobportal_mobile/data/models/models.dart';
import 'package:jobportal_mobile/data/repositories/jobs_repository.dart';
import 'package:jobportal_mobile/features/jobseeker/authentication/auth_controller.dart';
import 'package:jobportal_mobile/features/jobseeker/jobs/job_detail_screen.dart';
import 'package:jobportal_mobile/features/jobseeker/jobs/jobs_controller.dart';
import 'package:jobportal_mobile/features/jobseeker/jobs/jobs_screen.dart';
import 'package:jobportal_mobile/features/jobseeker/profile/profile_controller.dart';
import 'package:jobportal_mobile/routing/shell.dart';

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/live/$name.json').readAsStringSync()) as Map<String, dynamic>;

class _SignedInAuth extends AuthController {
  @override
  AuthState build() => SignedIn(UserOut.decode(_fixture('auth_me')));
}

class _FixedSearch extends JobSearchController {
  _FixedSearch(this.page);
  final JobsPage page;

  @override
  Future<JobsPage> build() async {
    ref.watch(jobQueryProvider);
    return page;
  }
}

/// A skill chip by its spoken label ("Sorting, on your profile" when green).
Finder _chip(String label) =>
    find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  final job = JobOut.decode(_fixture('job_detail'));

  Widget detail({
    bool signedIn = false,
    List<Map<String, dynamic>> profileSkills = const [],
    bool applied = false,
  }) {
    final profile = {..._fixture('seeker_profile'), 'skills': profileSkills};
    return ProviderScope(
      overrides: [
        jobDetailProvider(job.id).overrideWith((_) async => job),
        jobStateProvider(job.id).overrideWith(
          (_) async => JobStateOut.decode({'job_id': job.id, 'has_applied': applied, 'is_saved': false}),
        ),
        similarJobsProvider(job.id).overrideWith((_) async => const <JobOut>[]),
        profileProvider.overrideWith((_) async => SeekerProfileOut.decode(profile)),
        if (signedIn) authControllerProvider.overrideWith(_SignedInAuth.new),
      ],
      child: MaterialApp(theme: AppTheme.light, home: JobDetailScreen(jobId: job.id)),
    );
  }

  group('JobDetailScreen', () {
    testWidgets('header pills, close date via the one formatter, stated facts only', (tester) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(detail());
      await _settle(tester);

      expect(find.text('Warehouse Helper'), findsOneWidget);
      expect(find.text('JF-000003'), findsOneWidget);
      expect(find.text('Closes ${niceDate(job.expiresAt)}'), findsOneWidget);
      expect(find.text('0 applicants'), findsOneWidget);

      for (final label in ['Salary', 'Experience', 'Job type', 'Work mode', 'Vacancies']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // The posting states no education, so there is no tile for it.
      expect(find.text('Education'), findsNothing);

      // Signed out: no profile to match against, so no green and no caption.
      expect(find.text('Green = already on your profile'), findsNothing);
      expect(_chip('Sorting'), findsOneWidget);
      expect(_chip('Sorting, on your profile'), findsNothing);

      expect(find.text('Apply now'), findsOneWidget);
    });

    testWidgets('a skill already on the profile is marked, with the caption', (tester) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(detail(
        signedIn: true,
        profileSkills: [
          {'id': 7, 'name': 'sorting', 'slug': 'sorting', 'category': null},
        ],
      ));
      await _settle(tester);

      expect(_chip('Sorting, on your profile'), findsOneWidget);
      expect(_chip('Loading'), findsOneWidget);
      expect(_chip('Loading, on your profile'), findsNothing);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.text('Green = already on your profile'), findsOneWidget);
    });

    testWidgets('an applied posting offers no second Apply', (tester) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(detail(applied: true));
      await _settle(tester);

      expect(find.text('Applied'), findsOneWidget);
      expect(find.text('Apply now'), findsNothing);
    });
  });

  group('JobsScreen', () {
    final items = JobListOut.decode(_fixture('jobs_search')).items;

    Widget screen({required bool capped, JobQuery query = const JobQuery()}) => ProviderScope(
          overrides: [
            jobQueryProvider.overrideWith((_) => query),
            jobSearchProvider.overrideWith(
              () => _FixedSearch(JobsPage(
                items: items,
                total: 500,
                totalCapped: capped,
                page: 1,
                hasMore: false,
              )),
            ),
            unreadCountProvider.overrideWith((_) async => 0),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const JobsScreen()),
        );

    testWidgets('the count is the server total, with "+" when capped', (tester) async {
      await tester.pumpWidget(screen(capped: true));
      await _settle(tester);
      expect(find.text('500+ jobs found'), findsOneWidget);
      // Never the length of the list on screen.
      expect(find.text('${items.length} jobs found'), findsNothing);
    });

    testWidgets('an exact total prints without the "+"', (tester) async {
      await tester.pumpWidget(screen(capped: false));
      await _settle(tester);
      expect(find.text('500 jobs found'), findsOneWidget);
      expect(find.text('500+ jobs found'), findsNothing);
    });

    testWidgets('an active filter chip removes its filter; a quick chip adds one', (tester) async {
      await tester.pumpWidget(screen(capped: false, query: const JobQuery(workModes: ['hybrid'])));
      await _settle(tester);

      final container = ProviderScope.containerOf(tester.element(find.byType(JobsScreen)));
      expect(find.bySemanticsLabel('Filters, 1 applied'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Remove filter Hybrid'));
      await _settle(tester);
      expect(container.read(jobQueryProvider).workModes, isEmpty);

      await tester.tap(find.bySemanticsLabel('Filter: Remote'));
      await _settle(tester);
      expect(container.read(jobQueryProvider).workModes, ['remote']);
    });
  });
}
