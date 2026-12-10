/// Profile history, job alerts and the saved list — against the server's own
/// schemas (`backend/app/schemas/seeker.py`).
///
/// The history screen used one generic model for three different schemas: it
/// read `institution` (never sent) and `issued_on` (never sent), and it posted
/// `institution`, `start_date` and `end_date` to education, which ignored all
/// three. So a degree's institute and years never showed, and editing any
/// entry wrote NULL over the fields its form did not carry — the employment
/// form had no `location`, the education form no specialisation, board, grade
/// or highest-qualification flag, the certification form no `credential_url`.
///
/// Every test here was run against the old code first and failed there.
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
import 'package:jobportal_mobile/data/models/models.dart';
import 'package:jobportal_mobile/data/models/wire.dart';
import 'package:jobportal_mobile/data/repositories/seeker_repository.dart';
import 'package:jobportal_mobile/features/jobseeker/profile/history_screen.dart';
import 'package:jobportal_mobile/features/jobseeker/saved_jobs/saved_jobs_screen.dart';
import 'package:jobportal_mobile/features/jobseeker/settings/alerts_screen.dart';

const _base = 'http://127.0.0.1:8000';

// ---------------------------------------------------------------------------
// Realistic payloads, every column of each *Out schema populated.
// ---------------------------------------------------------------------------

const _employment = {
  'id': 11,
  'company_name': 'Infosys',
  'designation': 'Software Engineer',
  'location': 'Pune',
  'start_date': '2020-07-01',
  'end_date': null,
  'is_current': true,
  'description': 'Built the billing service.',
};

const _education = {
  'id': 21,
  'degree': 'B.Tech',
  'specialization': 'Computer Science',
  'institute': 'IIT Delhi',
  'board_university': 'IIT Delhi',
  'start_year': 2016,
  'end_year': 2020,
  'grade': '8.2',
  'is_highest': true,
};

const _certification = {
  'id': 31,
  'name': 'AWS Solutions Architect',
  'issuer': 'Amazon Web Services',
  'issue_date': '2023-03-15',
  'expiry_date': '2026-03-15',
  'credential_id': 'AWS-123',
  'credential_url': 'https://aws.example/verify/123',
};

/// A fake transport: answers each request from [route] and records it. The
/// real ApiClient — cookie jar, CSRF interceptor, error mapping — runs on top.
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

/// The body of the one request sent with [method].
Map<String, dynamic> _body(_FakeAdapter a, String method) =>
    Map<String, dynamic>.from(a.sent.lastWhere((o) => o.method == method).data as Map);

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

  // =========================================================================
  // Decoding — strict, one shape per endpoint
  // =========================================================================

  group('history decodes each schema by its own field names', () {
    test('employment', () {
      final e = HistoryEntry.decodeList(HistoryKind.employment, [_employment]).single
          as EmploymentEntry;
      expect(e.id, 11);
      expect(e.companyName, 'Infosys');
      expect(e.designation, 'Software Engineer');
      expect(e.location, 'Pune');
      expect(e.startDate, DateTime.utc(2020, 7, 1));
      expect(e.endDate, isNull);
      expect(e.isCurrent, isTrue);
      expect(e.description, 'Built the billing service.');
      expect(e.subtitle, 'Infosys · Pune');
      expect(e.period, 'Jul 2020 – Present');
    });

    test('education — institute and years, not institution and dates', () {
      final e = HistoryEntry.decodeList(HistoryKind.education, [_education]).single
          as EducationEntry;
      expect(e.degree, 'B.Tech');
      expect(e.specialization, 'Computer Science');
      expect(e.institute, 'IIT Delhi');
      expect(e.boardUniversity, 'IIT Delhi');
      expect(e.startYear, 2016);
      expect(e.endYear, 2020);
      expect(e.grade, '8.2');
      expect(e.isHighest, isTrue);
      expect(e.title, 'B.Tech — Computer Science');
      expect(e.period, '2016–2020');
    });

    test('the education row reads as one line on the profile', () {
      final e = HistoryEntry.decodeList(HistoryKind.education, [
        {..._education, 'board_university': null},
      ]).single;
      expect(e.summary, 'B.Tech — Computer Science, IIT Delhi, 2016–2020, Grade 8.2');
    });

    test('certification — issue_date / expiry_date / credential_url', () {
      final c = HistoryEntry.decodeList(HistoryKind.certifications, [_certification])
          .single as CertificationEntry;
      expect(c.name, 'AWS Solutions Architect');
      expect(c.issuer, 'Amazon Web Services');
      expect(c.issueDate, DateTime.utc(2023, 3, 15));
      expect(c.expiryDate, DateTime.utc(2026, 3, 15));
      expect(c.credentialId, 'AWS-123');
      expect(c.credentialUrl, 'https://aws.example/verify/123');
      expect(c.period, 'Issued Mar 2023 · Expires Mar 2026');
    });

    test('a blank expiry reads "Does not expire"', () {
      final c = HistoryEntry.decodeList(HistoryKind.certifications, [
        {..._certification, 'expiry_date': null},
      ]).single;
      expect(c.period, 'Issued Mar 2023 · Does not expire');
    });

    test('the list is a bare array; an {items} envelope is refused', () {
      for (final kind in HistoryKind.values) {
        expect(
          () => HistoryEntry.decodeList(kind, {'items': <Object>[]}),
          throwsA(isA<WireFormatException>()),
          reason: '${kind.name}: the server sends list[...Out] and nothing else',
        );
      }
    });

    test('a row missing its required column throws instead of guessing', () {
      // The old model fell through designation -> degree -> name -> title, so
      // an education row decoded happily as an employment row.
      expect(
        () => HistoryEntry.decodeList(HistoryKind.employment, [_education]),
        throwsA(isA<WireFormatException>()),
      );
      expect(
        () => HistoryEntry.decodeList(HistoryKind.education, [
          {..._education, 'start_year': '2016'},
        ]),
        throwsA(isA<WireFormatException>()),
      );
    });

    test('a date is read by its components, not through a time zone', () {
      // 2021-04-01 read as UTC midnight and shown in local time is 31 March
      // anywhere west of Greenwich; written back, it moves the row a day.
      final e = EmploymentEntry.fromWire(Wire(
        {..._employment, 'start_date': '2021-04-01'},
        'EmploymentOut',
      ));
      expect(isoDate(e.startDate), '2021-04-01');
    });
  });

  // =========================================================================
  // Request bodies — every field of the *In schema, always
  // =========================================================================

  group('history request bodies', () {
    test('employment sends all seven EmploymentIn fields', () {
      final e = HistoryEntry.decodeList(HistoryKind.employment, [_employment]).single;
      expect(e.toJson(), {
        'company_name': 'Infosys',
        'designation': 'Software Engineer',
        'location': 'Pune',
        'start_date': '2020-07-01',
        'end_date': null,
        'is_current': true,
        'description': 'Built the billing service.',
      });
    });

    test('education sends all eight EducationIn fields — none of the old names', () {
      final body =
          HistoryEntry.decodeList(HistoryKind.education, [_education]).single.toJson();
      expect(body, {
        'degree': 'B.Tech',
        'specialization': 'Computer Science',
        'institute': 'IIT Delhi',
        'board_university': 'IIT Delhi',
        'start_year': 2016,
        'end_year': 2020,
        'grade': '8.2',
        'is_highest': true,
      });
      expect(body.keys, isNot(contains('institution')));
      expect(body.keys, isNot(contains('start_date')));
    });

    test('certification sends all six CertificationIn fields', () {
      final body = HistoryEntry.decodeList(HistoryKind.certifications, [_certification])
          .single
          .toJson();
      expect(body, {
        'name': 'AWS Solutions Architect',
        'issuer': 'Amazon Web Services',
        'issue_date': '2023-03-15',
        'expiry_date': '2026-03-15',
        'credential_id': 'AWS-123',
        'credential_url': 'https://aws.example/verify/123',
      });
    });

    test('blank optional text goes out as null, the stored shape', () {
      const e = EducationEntry(degree: ' MBA ', grade: '  ', institute: '');
      final body = e.toJson();
      expect(body['degree'], 'MBA');
      expect(body['grade'], isNull);
      expect(body['institute'], isNull);
      // Present, not omitted: the PUT reads an absent field as cleared, and an
      // explicit null says so out loud.
      expect(body.keys, hasLength(8));
    });
  });

  group('repository', () {
    test('create POSTs the full body to the entry\'s own endpoint', () async {
      final h = await _client((o) => (201, {..._education, 'id': 99}));
      final repo = SeekerRepository(h.client);
      final e = HistoryEntry.decodeList(HistoryKind.education, [_education]).single;

      await repo.addHistory(e);

      final sent = h.adapter.sent.single;
      expect(sent.method, 'POST');
      expect(sent.path, '/api/seeker/education');
      expect(sent.data, e.toJson());
    });

    test('edit PUTs the full body to /{id}', () async {
      final h = await _client((o) => (200, _certification));
      final repo = SeekerRepository(h.client);
      final c = HistoryEntry.decodeList(HistoryKind.certifications, [_certification])
          .single;

      await repo.editHistory(31, c);

      final sent = h.adapter.sent.single;
      expect(sent.method, 'PUT');
      expect(sent.path, '/api/seeker/certifications/31');
      expect((sent.data as Map).keys, hasLength(6));
      expect((sent.data as Map)['credential_url'], 'https://aws.example/verify/123');
    });
  });

  // =========================================================================
  // The edit form preserves what the reader did not touch
  // =========================================================================

  group('editing an entry', () {
    Future<_FakeAdapter> openEdit(
      WidgetTester tester,
      HistoryKind kind,
      Map<String, dynamic> row, {
      (int, Object?)? putReply,
    }) async {
      final path = switch (kind) {
        HistoryKind.employment => '/api/seeker/employment',
        HistoryKind.education => '/api/seeker/education',
        HistoryKind.certifications => '/api/seeker/certifications',
      };
      final h = await _client((o) {
        if (o.method == 'GET' && o.path == path) return (200, [row]);
        if (o.method == 'GET' && o.path == '/api/seeker/profile') return (500, {});
        if (o.method == 'GET' && o.path.startsWith('/api/suggest/')) {
          return (200, o.path.endsWith('specializations') ? [] : {'items': []});
        }
        if (o.method == 'PUT') return putReply ?? (200, row);
        return (404, {'detail': 'Not stubbed: ${o.method} ${o.path}'});
      });
      await tester.pumpWidget(_app(h.client, HistoryScreen(kind: kind)));
      await _settle(tester);

      await tester.tap(find.byTooltip('More'));
      await _settle(tester);
      await tester.tap(find.text('Edit'));
      await _settle(tester);
      return h.adapter;
    }

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.text('Save'));
      await _settle(tester, 16);
    }

    testWidgets('education: changing the grade keeps everything else', (tester) async {
      final sent = await openEdit(tester, HistoryKind.education, _education);

      // The form shows what the server holds — the old one read `institution`
      // and showed an empty box.
      expect(find.text('IIT Delhi'), findsWidgets);
      expect(find.text('Computer Science'), findsOneWidget);
      expect(find.text('2016'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const ValueKey('field-grade')));
      await tester.enterText(find.byKey(const ValueKey('field-grade')), '9.1');
      await save(tester);

      expect(_body(sent, 'PUT'), {
        'degree': 'B.Tech',
        'specialization': 'Computer Science',
        'institute': 'IIT Delhi',
        'board_university': 'IIT Delhi',
        'start_year': 2016,
        'end_year': 2020,
        'grade': '9.1',
        'is_highest': true,
      });
      expect(sent.sent.lastWhere((o) => o.method == 'PUT').path,
          '/api/seeker/education/21');
    });

    testWidgets('employment: changing the designation keeps the location',
        (tester) async {
      final sent = await openEdit(tester, HistoryKind.employment, _employment);

      await tester.enterText(
          find.byKey(const ValueKey('field-designation')), 'Senior Engineer');
      await save(tester);

      expect(_body(sent, 'PUT'), {
        'company_name': 'Infosys',
        'designation': 'Senior Engineer',
        'location': 'Pune',
        'start_date': '2020-07-01',
        'end_date': null,
        'is_current': true,
        'description': 'Built the billing service.',
      });
    });

    testWidgets('certification: changing the issuer keeps the credential link',
        (tester) async {
      final sent =
          await openEdit(tester, HistoryKind.certifications, _certification);

      await tester.enterText(find.byKey(const ValueKey('field-issuer')), 'AWS');
      await save(tester);

      final body = _body(sent, 'PUT');
      expect(body['issuer'], 'AWS');
      expect(body['credential_url'], 'https://aws.example/verify/123');
      expect(body['credential_id'], 'AWS-123');
      expect(body['issue_date'], '2023-03-15');
      expect(body['expiry_date'], '2026-03-15');
    });

    testWidgets('a 422 is drawn under the field its loc names', (tester) async {
      await openEdit(
        tester,
        HistoryKind.education,
        _education,
        putReply: (422, {
          'detail': [
            {
              'loc': ['body', 'end_year'],
              'msg': 'Enter a year between 1950 and 2032.',
              'type': 'value_error',
            },
          ],
        }),
      );
      await save(tester);

      final field = find.byKey(const ValueKey('field-end_year'));
      expect(
        find.descendant(of: field, matching: find.text('Enter a year between 1950 and 2032.')),
        findsOneWidget,
      );
    });

    testWidgets('a model-level 422 (loc: ["body"]) goes in the banner, not lost',
        (tester) async {
      await openEdit(
        tester,
        HistoryKind.education,
        _education,
        putReply: (422, {
          'detail': [
            {
              'loc': ['body'],
              'msg': 'The ending year cannot be before the starting year.',
              'type': 'value_error',
            },
          ],
        }),
      );
      await save(tester);

      expect(find.text('The ending year cannot be before the starting year.'),
          findsOneWidget);
    });
  });

  // =========================================================================
  // Job alerts
  // =========================================================================

  group('job alerts', () {
    test('decode every AlertOut field; min_salary arrives as a string (D-002)', () {
      final a = JobAlert.decodeList([
        {
          'id': 4,
          'name': 'PHP jobs in Pune',
          'keywords': 'php',
          'location': 'Pune',
          'min_experience': 3,
          'min_salary': '450000.00',
          'work_mode': 'remote',
          'frequency': 'weekly',
          'is_active': false,
          'last_sent_at': null,
          'created_at': '2026-10-05T11:09:02',
        },
      ]).single;
      expect(a.minExperience, 3);
      expect(a.minSalary, 450000.0);
      expect(a.workMode, 'remote');
      expect(a.frequency, 'weekly');
      expect(a.isActive, isFalse);
    });

    test('the alert list is a bare array; an envelope is refused', () {
      expect(() => JobAlert.decodeList({'items': <Object>[]}),
          throwsA(isA<WireFormatException>()));
    });

    test('AlertIn carries every field, money as a number', () {
      const d = AlertDraft(
        name: 'PHP jobs in Pune',
        keywords: 'php',
        location: 'Pune',
        minExperience: 3,
        minSalary: 450000,
        workMode: 'remote',
        frequency: 'weekly',
      );
      final body = d.toJson();
      expect(body, {
        'name': 'PHP jobs in Pune',
        'keywords': 'php',
        'location': 'Pune',
        'min_experience': 3,
        'min_salary': 450000,
        'work_mode': 'remote',
        'frequency': 'weekly',
      });
      expect(body['min_salary'], isA<num>());
    });

    test('an alert with no criterion is caught before the server refuses it', () {
      expect(const AlertDraft(name: 'x', keywords: '  ').hasCriteria, isFalse);
      expect(const AlertDraft(name: 'x', minExperience: 0).hasCriteria, isTrue);
    });

    testWidgets('the sheet sends name, experience, salary in rupees and work mode',
        (tester) async {
      final h = await _client((o) {
        if (o.method == 'GET' && o.path == '/api/seeker/alerts') return (200, []);
        if (o.method == 'GET' && o.path.startsWith('/api/suggest/')) {
          return (200, {'items': []});
        }
        if (o.method == 'POST') return (201, {});
        return (404, {});
      });
      await tester.pumpWidget(_app(h.client, const AlertsScreen()));
      await _settle(tester);

      await tester.tap(find.text('New alert'));
      await _settle(tester);

      await tester.enterText(find.byKey(const ValueKey('alert-name')), 'PHP jobs in Pune');
      await tester.enterText(
        find.descendant(
            of: find.byKey(const ValueKey('alert-keywords')),
            matching: find.byType(TextField)),
        'php',
      );
      await tester.enterText(
        find.descendant(
            of: find.byKey(const ValueKey('alert-location')),
            matching: find.byType(TextField)),
        'Pune',
      );
      await tester.enterText(find.byKey(const ValueKey('alert-min_experience')), '3');
      await tester.enterText(find.byKey(const ValueKey('alert-min_salary')), '4.5');
      await _settle(tester);
      await tester.ensureVisible(find.text('Remote'));
      await tester.tap(find.text('Remote'));
      await tester.ensureVisible(find.text('Weekly'));
      await tester.tap(find.text('Weekly'));
      await _settle(tester);
      await tester.ensureVisible(find.text('Create alert'));
      await tester.tap(find.text('Create alert'));
      await _settle(tester, 16);

      expect(_body(h.adapter, 'POST'), {
        'name': 'PHP jobs in Pune',
        'keywords': 'php',
        'location': 'Pune',
        'min_experience': 3,
        'min_salary': 450000.0,
        'work_mode': 'remote',
        'frequency': 'weekly',
      });
    });

    testWidgets('each row shows its experience, salary and work mode', (tester) async {
      final h = await _client((o) => (200, [
            {
              'id': 4,
              'name': 'PHP jobs in Pune',
              'keywords': 'php',
              'location': 'Pune',
              'min_experience': 3,
              'min_salary': '450000.00',
              'work_mode': 'remote',
              'frequency': 'weekly',
              'is_active': true,
              'last_sent_at': null,
              'created_at': null,
            },
          ]));
      await tester.pumpWidget(_app(h.client, const AlertsScreen()));
      await _settle(tester);

      expect(find.text('PHP jobs in Pune'), findsOneWidget);
      expect(find.text('3+ yrs'), findsOneWidget);
      expect(find.text('₹ 4.5 LPA+'), findsOneWidget);
      expect(find.text('Remote'), findsOneWidget);
      expect(find.text('Weekly'), findsOneWidget);
    });
  });

  // =========================================================================
  // Saved jobs page past the first page
  // =========================================================================

  group('saved jobs', () {
    Map<String, dynamic> job(int id) => {
          'id': id,
          'title': 'Saved job $id',
          'slug': 'job-$id',
          'description': 'x',
          'location': 'Mumbai',
          'min_experience': 0,
          'hide_salary': false,
          'skill_level': 'unskilled',
          'job_type': 'full_time',
          'work_mode': 'onsite',
          'vacancies': 1,
          'status': 'active',
          'company': {'id': 1, 'name': 'Acme'},
        };

    testWidgets('scrolling loads the next page; the count is the payload total',
        (tester) async {
      final h = await _client((o) {
        // The app bar's notification bell asks too; it is not under test.
        if (o.path == '/api/notifications') {
          return (200, {'items': [], 'unread': 0, 'more': false});
        }
        final page = int.parse('${o.queryParameters['page']}');
        final per = int.parse('${o.queryParameters['per_page']}');
        final ids = [
          for (var i = (page - 1) * per + 1; i <= page * per && i <= 25; i++) i,
        ];
        return (200, {
          'items': [
            for (final i in ids) {'job': job(i), 'is_open': true, 'saved_at': null},
          ],
          'total': 25,
          'page': page,
          'per_page': per,
        });
      });
      await tester.pumpWidget(_app(h.client, const SavedJobsScreen()));
      await _settle(tester);

      // The total, not the 20 loaded.
      List<Object?> pages() => [
            for (final o in h.adapter.sent)
              if (o.path == '/api/seeker/saved') o.queryParameters['page'],
          ];

      expect(find.text('25 saved'), findsOneWidget);
      expect(pages(), [1]);

      await tester.scrollUntilVisible(find.text('Saved job 25'), 400,
          scrollable: find.byType(Scrollable).first);
      await _settle(tester);

      expect(find.text('Saved job 25'), findsOneWidget);
      expect(
        pages(),
        [1, 2],
        reason: 'one request per page, and no third once total is reached',
      );
    });
  });
}
