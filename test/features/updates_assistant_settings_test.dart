/// The final-design Updates, Assistant and Settings screens, mounted directly
/// on the real ApiClient over a fake transport.
///
/// What is asserted is behaviour, not paint: the day headings come from the
/// UTC stamp read in local time (rule 3), the unread line is the payload's
/// count (rule 5), the assistant still carries each answer's context back, and
/// the recruiter-search toggle writes the privacy endpoint.
library;

import 'dart:convert';
import 'dart:io';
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
import 'package:jobportal_mobile/features/jobseeker/assistant/assistant_screen.dart';
import 'package:jobportal_mobile/features/jobseeker/notifications/notifications_screen.dart';
import 'package:jobportal_mobile/features/jobseeker/settings/settings_screen.dart';

const _base = 'http://127.0.0.1:8000';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.route);

  (int, Object?) Function(RequestOptions o) route;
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

/// A bare UTC stamp, as the API sends it.
String _wire(DateTime utc) => utc.toUtc().toIso8601String().replaceFirst(RegExp(r'\.\d+Z$|Z$'), '');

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

  group('Updates day headings', () {
    test('the same local day is Today, anything before is Earlier', () {
      final now = DateTime(2026, 12, 25, 18);
      expect(notificationGroup(DateTime(2026, 12, 25, 0, 5).toUtc(), now: now), 'Today');
      expect(notificationGroup(DateTime(2026, 12, 24, 23, 55).toUtc(), now: now), 'Earlier');
      expect(notificationGroup(null, now: now), 'Earlier');
    });

    test('a bare wire stamp is read as UTC, not local', () {
      // 25 Dec, 00:30 local, written the way the API writes it (UTC, no zone).
      final local = DateTime(2026, 12, 25, 0, 30);
      final now = DateTime(2026, 12, 25, 12);
      expect(notificationGroup(_wire(local), now: now), 'Today');
    });
  });

  group('Updates screen', () {
    testWidgets('groups by day and reads unread from the payload', (tester) async {
      final now = DateTime.now();
      final h = await _client((o) {
        if (o.path == '/api/notifications') {
          return (200, {
            'items': [
              {
                'id': 1,
                'kind': 'application.shortlisted',
                'title': 'You were shortlisted',
                'read': false,
                'created_at': _wire(now.subtract(const Duration(minutes: 5))),
              },
              {
                'id': 2,
                'kind': 'application.received',
                'title': 'Application sent',
                'read': true,
                'created_at': _wire(now.subtract(const Duration(days: 3))),
              },
            ],
            // Twelve unread with one on screen: counting the list is the
            // "3 views" bug.
            'unread': 12,
            'more': true,
          });
        }
        if (o.path == '/api/notifications/read-all' || o.method == 'POST') return (200, {});
        return (404, {'detail': 'Not found.'});
      });
      await tester.pumpWidget(_app(h.client, const NotificationsScreen()));
      await _settle(tester);

      expect(find.text('Updates'), findsOneWidget);
      expect(find.text('12 unread'), findsOneWidget);
      expect(find.text('TODAY'), findsOneWidget);
      expect(find.text('EARLIER'), findsOneWidget);
      expect(find.text('You were shortlisted'), findsOneWidget);
      expect(find.text('5 mins ago'), findsOneWidget);
      expect(find.text('Mark all read'), findsOneWidget);
      expect(find.byTooltip('Back'), findsOneWidget);
    });
  });

  group('Assistant screen', () {
    testWidgets('chips from intents, answers, and the context goes back', (tester) async {
      var turn = 0;
      final h = await _client((o) {
        if (o.path == '/api/assistant/intents') {
          return (200, {'role': 'seeker', 'chips': ['Remote jobs'], 'intents': []});
        }
        if (o.path == '/api/assistant/ask') {
          turn++;
          return turn == 1
              ? (200, {
                  'question': 'Remote jobs',
                  'answer': {
                    'intent': 'find_jobs',
                    'text': 'One open job matches.',
                    'items': [
                      {'title': 'Senior Accountant', 'meta': 'Acme Ltd · 4 - 7 LPA', 'url': '/jobs/41'},
                    ],
                    'facts': [
                      {'label': 'Open jobs', 'value': '1'},
                    ],
                    'chips': ['What about Pune?'],
                    'context': {
                      'intent': 'find_jobs',
                      'filters': {'work_mode': 'remote'},
                      'awaiting': null,
                    },
                  },
                })
              : (200, {
                  'question': 'What about Pune?',
                  'answer': {'intent': 'find_jobs', 'text': 'Nothing remote in Pune right now.'},
                });
        }
        return (404, {'detail': 'Not found.'});
      });
      await tester.pumpWidget(_app(h.client, const AssistantScreen()));
      await _settle(tester);

      expect(find.text('Remote jobs'), findsOneWidget);
      await tester.tap(find.text('Remote jobs'));
      await _settle(tester);

      expect(find.text('One open job matches.'), findsOneWidget);
      expect(find.text('Open jobs'), findsOneWidget);
      expect(find.text('Senior Accountant'), findsOneWidget);
      expect(find.text('Acme Ltd · 4 - 7 LPA'), findsOneWidget);
      // The mini card's tile is the employer's initials, from the meta line.
      expect(find.text('AL'), findsOneWidget);

      await tester.tap(find.text('What about Pune?'));
      await _settle(tester);
      expect(find.text('Nothing remote in Pune right now.'), findsOneWidget);

      final asks = [
        for (final o in h.adapter.sent)
          if (o.path == '/api/assistant/ask') Map<String, dynamic>.from(o.data as Map),
      ];
      expect(asks, hasLength(2));
      expect(asks[0].containsKey('context'), isFalse);
      expect(asks[1]['context'], {
        'intent': 'find_jobs',
        'filters': {'work_mode': 'remote'},
        'awaiting': null,
      });
    });

    testWidgets('typing and sending works, and a failure is not a hang', (tester) async {
      final h = await _client((o) {
        if (o.path == '/api/assistant/intents') return (200, {'role': 'seeker', 'chips': []});
        if (o.path == '/api/assistant/ask') return (500, {'detail': 'Something went wrong.'});
        return (404, {'detail': 'Not found.'});
      });
      await tester.pumpWidget(_app(h.client, const AssistantScreen()));
      await _settle(tester);

      await tester.enterText(find.byType(TextField), 'Find me a job');
      await tester.tap(find.byTooltip('Send'));
      await _settle(tester);

      expect(find.text('Find me a job'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
      expect(find.text('Thinking…'), findsNothing);
    });
  });

  group('Settings screen', () {
    testWidgets('the recruiter-search toggle writes the privacy endpoint', (tester) async {
      final profile = jsonDecode(File('test/fixtures/live/seeker_profile.json').readAsStringSync())
          as Map<String, dynamic>;
      final h = await _client((o) {
        if (o.method == 'GET' && o.path == '/api/seeker/profile') return (200, profile);
        if (o.method == 'PATCH' && o.path == '/api/seeker/privacy') {
          return (200, {...profile, 'is_searchable': false});
        }
        if (o.path == '/api/seeker/viewers') return (200, {'items': [], 'total': 7});
        if (o.path == '/api/seeker/alerts') return (200, []);
        return (404, {'detail': 'Not found.'});
      });
      await tester.pumpWidget(_app(h.client, const SettingsScreen()));
      await _settle(tester);

      // The server's total, not a list length (the list here is empty).
      expect(find.text('7 views'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
      expect(find.text('Sign out on all devices'), findsOneWidget);
      expect(find.text('Delete my account'), findsOneWidget);

      final toggle = find.byType(Switch);
      expect(tester.widget<Switch>(toggle).value, isTrue);
      await tester.tap(toggle);
      await _settle(tester);

      final patch = h.adapter.sent.lastWhere((o) => o.method == 'PATCH');
      expect(patch.path, '/api/seeker/privacy');
      expect(Map<String, dynamic>.from(patch.data as Map), {'is_searchable': false});
    });
  });
}
