/// The redesign's shared pieces (`lib/core/widgets/jf.dart`) and the two
/// helpers ported from the web for them.
///
/// Each check here was run against the behaviour it guards being broken first
/// (a derived reference, a hard-coded label, an animation that never rests) and
/// seen to fail.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobportal_mobile/core/theme/app_theme.dart';
import 'package:jobportal_mobile/core/utils/format.dart';
import 'package:jobportal_mobile/core/widgets/jf.dart';
import 'package:jobportal_mobile/data/models/models.dart';
import 'package:jobportal_mobile/features/jobseeker/authentication/auth_backdrop.dart';
import 'package:jobportal_mobile/features/jobseeker/jobs/job_card.dart';

Widget _host(Widget child, {bool still = false}) => MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Scaffold(body: Center(child: child)),
      ),
    );

JobOut _job({String? reference}) => JobOut.decode({
      'id': 3,
      'title': 'Warehouse Helper',
      'slug': 'warehouse-helper',
      'description': '<p>Support day-to-day warehouse operations.</p>',
      'location': 'Mumbai',
      'min_experience': 0,
      'max_experience': 2,
      'hide_salary': true,
      'skill_level': 'unskilled',
      'job_type': 'full_time',
      'work_mode': 'onsite',
      'vacancies': 1,
      'status': 'active',
      'key_skills': 'Loading, Sorting, Inventory',
      'reference_code': ?reference,
      'company': {'id': 9, 'name': 'Tata Digital'},
    });

bool _labelled(Widget w, String label) => w is Semantics && w.properties.label == label;

void main() {
  group('initials() — the web helper, ported', () {
    test('two words give first and last initials', () {
      expect(initials('Tata Digital'), 'TD');
      expect(initials('Arjun Kumar Desai'), 'AD');
    });
    test('one word gives its first two letters', () {
      expect(initials('Freshworks'), 'FR');
      expect(initials('3M'), '?');
    });
    test('bracketed asides and non-letter words are skipped', () {
      expect(initials('Acme (India) Pvt'), 'AP');
      expect(initials('  '), '?');
      expect(initials(null), '?');
    });
  });

  group('excerpt() — the web helper, ported', () {
    test('strips tags and decodes the common entities', () {
      expect(excerpt('<p>Tom &amp; Jerry&nbsp;ltd</p>'), 'Tom & Jerry ltd');
    });
    test('cuts on a word boundary near the limit', () {
      final out = excerpt('one two three four five six seven', chars: 20);
      expect(out, 'one two three four…');
    });
  });

  testWidgets('a job card shows the server reference and never derives one',
      (tester) async {
    await tester.pumpWidget(_host(JobCard(job: _job(reference: 'JF-000003'), onTap: () {})));
    expect(find.text('JF-000003'), findsOneWidget);

    // Same posting without the field: nothing is invented from the id.
    await tester.pumpWidget(_host(JobCard(job: _job(), onTap: () {})));
    expect(find.textContaining('JF-'), findsNothing);
  });

  testWidgets('a job card reads as the final design (Dec 2026) draws it', (tester) async {
    await tester.pumpWidget(_host(JobCard(job: _job(reference: 'JF-000003'), onTap: () {})));
    expect(find.text('TD'), findsOneWidget); // the initials tile
    expect(find.text('0 - 2 yrs'), findsOneWidget);
    expect(find.text('Not disclosed'), findsOneWidget); // hidden on the server
    expect(find.text('Loading · Sorting · Inventory'), findsOneWidget);
    // The final card carries three facts, not the description or the track;
    // sharing moved to the job page's header.
    expect(find.text('Support day-to-day warehouse operations.'), findsNothing);
    expect(find.text('Share'), findsNothing);
  });

  testWidgets('the bottom nav marks the selected tab and reports taps', (tester) async {
    int? tapped;
    await tester.pumpWidget(_host(SizedBox(
      width: 390,
      child: JfBottomNav(
        items: const [
          (icon: Icons.home_outlined, active: Icons.home_rounded, label: 'Dashboard'),
          (icon: Icons.search_rounded, active: Icons.search_rounded, label: 'Jobs'),
        ],
        selectedIndex: 0,
        onSelected: (i) => tapped = i,
      ),
    )));
    expect(find.byIcon(Icons.home_rounded), findsOneWidget); // active icon
    bool? selected(String label) => tester
        .widget<Semantics>(find
            .ancestor(
              of: find.text(label),
              matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.selected != null),
            )
            .first)
        .properties
        .selected;
    expect(selected('Dashboard'), isTrue);
    expect(selected('Jobs'), isFalse);
    await tester.tap(find.text('Jobs'));
    expect(tapped, 1);
    // 44px floor for a primary control.
    expect(tester.getSize(find.byType(InkWell).last).height, greaterThanOrEqualTo(44));
  });

  testWidgets('the Ask pill names itself and opens on tap', (tester) async {
    var opened = false;
    await tester.pumpWidget(_host(JfAskButton(onPressed: () => opened = true)));
    expect(find.byWidgetPredicate((w) => _labelled(w, 'Ask the assistant')), findsOneWidget);
    await tester.tap(find.text('Ask'));
    expect(opened, isTrue);
  });

  testWidgets('the ring reads the server figure aloud', (tester) async {
    await tester.pumpWidget(_host(const JfRing(percent: 30)));
    expect(find.text('30'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => _labelled(w, 'Profile 30% complete')), findsOneWidget);
  });

  testWidgets('pills and section titles carry their labels', (tester) async {
    await tester.pumpWidget(_host(const Column(
      children: [
        JfPill('Mumbai'),
        JfSectionTitle('Job description'),
        JfRefChip('JF-000123'),
        JfSkillChip('Excel'),
      ],
    )));
    expect(find.text('Mumbai'), findsOneWidget);
    expect(find.text('Job description'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => _labelled(w, 'Job reference JF-000123')), findsOneWidget);
    expect(find.text('Excel'), findsOneWidget);
  });

  group('the CV scan illustration', () {
    testWidgets('sweeps a few times and then rests, so the screen settles',
        (tester) async {
      await tester.pumpWidget(_host(const CvScanIllustration()));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.hasRunningAnimations, isTrue);
      // Four 1.5s passes, then it stops by itself.
      for (var i = 0; i < 70; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('never moves with reduce-motion on', (tester) async {
      await tester.pumpWidget(_host(const CvScanIllustration(), still: true));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('is one image to a screen reader', (tester) async {
      await tester.pumpWidget(_host(const CvScanIllustration(), still: true));
      expect(
        find.byWidgetPredicate(
          (w) => _labelled(w, 'Illustration: AI reading a CV and matching skills to jobs'),
        ),
        findsOneWidget,
      );
    });
  });
}
