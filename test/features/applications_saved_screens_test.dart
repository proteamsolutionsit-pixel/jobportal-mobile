/// The "My applications" and "Saved jobs" tabs in the final design.
///
/// What the restyle must not lose: counts come from the server's `total`, and
/// any per-stage count derived from a loaded page admits it is a floor
/// (rule 5); withdrawal is offered only on a live application; a closed saved
/// posting offers no Apply; removing a saved job calls the toggle endpoint.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobportal_mobile/core/network/api_client.dart';
import 'package:jobportal_mobile/core/network/csrf_interceptor.dart';
import 'package:jobportal_mobile/core/providers.dart';
import 'package:jobportal_mobile/core/theme/app_theme.dart';
import 'package:jobportal_mobile/features/jobseeker/applications/applications_screen.dart';
import 'package:jobportal_mobile/features/jobseeker/saved_jobs/saved_jobs_screen.dart';

const _base = 'http://127.0.0.1:8000';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.route);

  final (int, Object?) Function(RequestOptions o) route;
  final sent = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    sent.add(o);
    final (status, body) = route(o);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Future<({ApiClient client, _FakeAdapter adapter})> _client(
  (int, Object?) Function(RequestOptions o) route,
) async {
  final jar = CookieJar();
  await jar.saveFromResponse(Uri.parse(_base), [
    Cookie(sessionCookieName, 'jwt')..path = '/',
    Cookie(csrfCookieName, 'csrf')..path = '/',
  ]);
  final dio = Dio(BaseOptions(
    baseUrl: _base,
    validateStatus: (s) => s != null && s >= 200 && s < 300,
  ));
  final client = ApiClient.create(dio: dio, cookieJar: jar);
  final adapter = _FakeAdapter(route);
  dio.httpClientAdapter = adapter;
  return (client: client, adapter: adapter);
}

Widget _app(ApiClient client, Widget home) => ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(client)],
      child: MaterialApp(theme: AppTheme.light, home: home),
    );

Future<void> _settle(WidgetTester tester, [int frames = 12]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

const _notifications = (200, {'items': <Object>[], 'unread': 0, 'more': false});

Map<String, dynamic> _application(int id, String status, String title) => {
      'id': id,
      'job_id': 100 + id,
      'status': status,
      'applied_at': '2026-12-20T10:00:00',
      'job': {
        'id': 100 + id,
        'title': title,
        'slug': 'x',
        'location': 'Pune',
        'job_type': 'full_time',
        'work_mode': 'onsite',
        'status': 'active',
        'company': {'id': id, 'name': 'Acme $id'},
      },
    };

Map<String, dynamic> _job(int id, String title, {String status = 'active'}) => {
      'id': id,
      'title': title,
      'slug': 'job-$id',
      'description': 'x',
      'location': 'Mumbai',
      'min_experience': 0,
      'hide_salary': false,
      'skill_level': 'unskilled',
      'job_type': 'full_time',
      'work_mode': 'onsite',
      'vacancies': 1,
      'status': status,
      'company': {'id': 1, 'name': 'Acme'},
    };

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(1170, 2532)
      ..devicePixelRatio = 3.0;
  });

  tearDown(() {
    binding.platformDispatcher.views.first
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
  });

  group('my applications', () {
    testWidgets('All reads the total; per-stage chips from a partial page are floors',
        (tester) async {
      final h = await _client((o) {
        if (o.path == '/api/notifications') return _notifications;
        return (200, {
          'items': [
            _application(1, 'interview', 'Talent Partner'),
            _application(2, 'applied', 'Payroll Analyst'),
          ],
          // Two loaded, 37 in all: more pages remain.
          'total': 37,
          'page': 1,
          'per_page': 2,
        });
      });
      await tester.pumpWidget(_app(h.client, const ApplicationsScreen()));
      await _settle(tester);

      expect(
        find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label == '37 applications',
        ),
        findsOneWidget,
      );
      expect(find.text('All 37'), findsOneWidget);
      expect(find.text('Interview 1+'), findsOneWidget);
      expect(find.text('Applied 1+'), findsOneWidget);
      expect(find.text(' · at least 1 shortlisted or further'), findsOneWidget);
      expect(find.text('Acme 1 would like to interview you.', findRichText: true),
          findsOneWidget);
      // Both are live, so both can be withdrawn.
      expect(find.text('Withdraw'), findsNWidgets(2));

      await tester.tap(find.text('Interview 1+'));
      await _settle(tester);
      expect(find.text('Talent Partner'), findsOneWidget);
      expect(find.text('Payroll Analyst'), findsNothing);
      // A short filtered list cannot scroll to fetch more, so it offers to.
      expect(find.text('Load more'), findsOneWidget);
    });

    testWidgets('a complete list counts exactly; a finished application has no Withdraw',
        (tester) async {
      final h = await _client((o) {
        if (o.path == '/api/notifications') return _notifications;
        return (200, {
          'items': [
            _application(1, 'shortlisted', 'Senior Recruiter'),
            _application(2, 'withdrawn', 'HR Coordinator'),
          ],
          'total': 2,
          'page': 1,
          'per_page': 20,
        });
      });
      await tester.pumpWidget(_app(h.client, const ApplicationsScreen()));
      await _settle(tester);

      expect(find.text('All 2'), findsOneWidget);
      expect(find.text('Shortlisted 1'), findsOneWidget);
      expect(find.text('Withdrawn 1'), findsOneWidget);
      expect(find.text(' · 1 shortlisted or further'), findsOneWidget);
      expect(find.text('You withdrew this application.'), findsOneWidget);
      expect(find.text('Withdraw'), findsOneWidget);
    });
  });

  group('saved jobs', () {
    testWidgets('a closed posting offers no Apply; an open one does', (tester) async {
      final h = await _client((o) {
        if (o.path == '/api/notifications') return _notifications;
        return (200, {
          'items': [
            {'job': _job(1, 'Open role'), 'is_open': true},
            {'job': _job(2, 'Closed role', status: 'closed'), 'is_open': false},
          ],
          'total': 2,
          'page': 1,
          'per_page': 20,
        });
      });
      await tester.pumpWidget(_app(h.client, const SavedJobsScreen()));
      await _settle(tester);

      expect(find.text('2 saved'), findsOneWidget);
      expect(find.text('Apply now'), findsOneWidget);
      expect(find.text('No longer accepting applications'), findsOneWidget);
      expect(find.text('Closed'), findsOneWidget);
      expect(find.text('View job'), findsNWidgets(2));
      // Everything is loaded, so the alert prompt closes the list.
      expect(find.text('Create alert'), findsOneWidget);
    });

    testWidgets('the bookmark removes the job through the toggle endpoint',
        (tester) async {
      var saved = true;
      final h = await _client((o) {
        if (o.path == '/api/notifications') return _notifications;
        if (o.path == '/api/jobs/1/save') {
          saved = false;
          return (200, {'job_id': 1, 'saved': false, 'detail': 'Removed'});
        }
        return (200, {
          'items': [
            if (saved) {'job': _job(1, 'Open role'), 'is_open': true},
          ],
          'total': saved ? 1 : 0,
          'page': 1,
          'per_page': 20,
        });
      });
      await tester.pumpWidget(_app(h.client, const SavedJobsScreen()));
      await _settle(tester);

      await tester.tap(find.bySemanticsLabel('Remove from saved'));
      await _settle(tester);

      expect(
        h.adapter.sent.where((o) => o.method == 'POST' && o.path == '/api/jobs/1/save'),
        hasLength(1),
      );
      expect(find.text('Nothing saved yet'), findsOneWidget);
    });
  });
}
