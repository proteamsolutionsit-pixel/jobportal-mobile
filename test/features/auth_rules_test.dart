/// The account rules the app has to get right on its own side.
///
///  1. **Job seekers only.** Every way a session can begin — password, Google,
///     emailed code, registration, cold-start restore and refresh — turns away
///     a recruiter, admin, agency or resume-uploader account, ends the session
///     ON THE SERVER, and leaves a sentence on the sign-in screen saying where
///     to go instead.
///  2. **Registration sends `accept_terms`.** The server refuses a sign-up
///     without it, and before this the app never sent it — every sign-up from
///     a phone failed.
///  3. **Deleting the account sends `current_password`.** Required by
///     `AccountDeleteIn`; without it every deletion answered 422.
///  4. **Email verification can be finished.** The code that is sent can be
///     typed in, and the Verified badge follows.
///  5. **Employers are public.** `/api/companies` takes no session.
///
/// The transport is faked; the cookie jar, interceptors, error mapping, strict
/// models and the controller under test are the real ones.
library;

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http_mock_adapter/http_mock_adapter.dart';
import 'package:jobportal_mobile/core/auth/google_sign_in_service.dart';
import 'package:jobportal_mobile/core/errors/api_exception.dart';
import 'package:jobportal_mobile/core/network/api_client.dart';
import 'package:jobportal_mobile/core/network/csrf_interceptor.dart';
import 'package:jobportal_mobile/core/providers.dart';
import 'package:jobportal_mobile/core/theme/app_theme.dart';
import 'package:jobportal_mobile/features/jobseeker/authentication/auth_controller.dart';
import 'package:jobportal_mobile/features/jobseeker/authentication/login_screen.dart';
import 'package:jobportal_mobile/features/jobseeker/authentication/register_screen.dart';
import 'package:jobportal_mobile/features/jobseeker/profile/verify_email_sheet.dart';
import 'package:jobportal_mobile/features/jobseeker/settings/settings_screen.dart';
import 'package:jobportal_mobile/routing/router.dart';

const _base = 'http://127.0.0.1:8000';

Map<String, dynamic> _user(String role, {String? verifiedAt}) => {
      'id': 7,
      'email': 'someone@jobsflood.local',
      'full_name': 'Asha Rao',
      'role': role,
      'status': 'active',
      'candidate_id': role == 'seeker' ? 3 : null,
      'company_id': role == 'seeker' ? null : 9,
      'must_set_password': false,
      'email_verified_at': verifiedAt,
      'impersonating': false,
    };

class _FakeGoogle implements GoogleSignInService {
  int signOuts = 0;

  @override
  Future<String> idToken() async => 'google-token';

  @override
  Future<void> signOut() async => signOuts++;
}

/// Fake transport, real everything else, and a log of what was sent.
class _Harness {
  _Harness() {
    dio = Dio(BaseOptions(
      baseUrl: _base,
      validateStatus: (s) => s != null && s >= 200 && s < 300,
    ));
    adapter = DioAdapter(dio: dio, matcher: const UrlRequestMatcher());
    client = ApiClient.create(dio: dio, cookieJar: jar);
    client.raw.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      seen.add(o);
      h.next(o);
    }));
    dio.httpClientAdapter = adapter;
    adapter
      ..onGet('/api/branding', (s) => s.reply(200, {'name': 'JobsFlood'}))
      ..onGet('/api/auth/providers', (s) => s.reply(200, {'google': false}))
      ..onPost('/api/auth/logout', (s) => s.reply(200, {'detail': 'Signed out.'}));
  }

  final jar = CookieJar();
  late final Dio dio;
  late final DioAdapter adapter;
  late final ApiClient client;
  final google = _FakeGoogle();
  final seen = <RequestOptions>[];

  List<Override> get overrides => [
        apiClientProvider.overrideWithValue(client),
        googleSignInServiceProvider.overrideWithValue(google),
      ];

  ProviderContainer container() {
    final c = ProviderContainer(overrides: overrides);
    addTearDown(c.dispose);
    // Keep the controller alive between reads.
    c.listen(authControllerProvider, (_, _) {});
    return c;
  }

  /// A session in the jar, as a successful sign-in's Set-Cookie leaves it.
  Future<void> primeSession() => jar.saveFromResponse(Uri.parse(_base), [
        Cookie(sessionCookieName, 'jwt')..path = '/',
        Cookie(csrfCookieName, 'csrf-token')..path = '/',
      ]);

  bool called(String method, String path) =>
      seen.any((o) => o.method == method && o.path == path);

  RequestOptions last(String method, String path) =>
      seen.lastWhere((o) => o.method == method && o.path == path);

  /// Stub every door to answer with a user of [role].
  void everyDoorAnswers(String role) {
    adapter
      ..onPost('/api/auth/login', (s) => s.reply(200, _user(role)))
      ..onPost('/api/auth/google/mobile', (s) => s.reply(200, _user(role)))
      ..onPost('/api/auth/login-code/verify', (s) => s.reply(200, _user(role)))
      ..onPost('/api/auth/register', (s) => s.reply(201, _user(role)))
      ..onGet('/api/auth/me', (s) => s.reply(200, _user(role)));
  }
}

/// Every door, as the controller exposes it.
final _doors = <String, Future<void> Function(AuthController c)>{
  'password': (c) => c.login(email: 'a@b.com', password: 'pw-123456'),
  'google': (c) => c.loginWithGoogle('google-token'),
  'emailed code': (c) => c.verifyLoginCode(email: 'a@b.com', code: '123456'),
  'registration': (c) => c.register(
        fullName: 'Asha Rao',
        email: 'a@b.com',
        password: 'pw-123456',
        acceptTerms: true,
      ),
};

void main() {
  // ===========================================================================
  group('job seekers only', () {
    for (final door in _doors.entries) {
      test('${door.key}: a recruiter is signed out on the server and told why',
          () async {
        final h = _Harness()..everyDoorAnswers('recruiter');
        final c = h.container();
        await h.primeSession();

        await expectLater(
          door.value(c.read(authControllerProvider.notifier)),
          throwsA(isA<NotASeekerException>()
              .having((e) => e.message, 'message', notASeekerMessage)),
        );

        final state = c.read(authControllerProvider);
        expect(state, isA<SignedOut>());
        expect((state as SignedOut).notice, notASeekerMessage);
        expect(h.called('POST', '/api/auth/logout'), isTrue,
            reason: 'clearing only locally leaves a live token on the server');
        expect(await h.client.hasStoredSession(), isFalse);
      });
    }

    test('google: the SDK is signed out too, so the picker is offered again',
        () async {
      final h = _Harness()..everyDoorAnswers('recruiter');
      final c = h.container();
      await expectLater(
        c.read(authControllerProvider.notifier).loginWithGoogle('google-token'),
        throwsA(isA<NotASeekerException>()),
      );
      expect(h.google.signOuts, 1);
    });

    for (final role in ['admin', 'recruiter_agent', 'resume_uploader', 'agency']) {
      test('password: "$role" is refused too', () async {
        final h = _Harness()..everyDoorAnswers(role);
        final c = h.container();
        await expectLater(
          c.read(authControllerProvider.notifier)
              .login(email: 'a@b.com', password: 'pw-123456'),
          throwsA(isA<NotASeekerException>()),
        );
        expect(h.called('POST', '/api/auth/logout'), isTrue);
      });
    }

    test('session restore: a stored recruiter session is ended, not restored',
        () async {
      final h = _Harness()..everyDoorAnswers('recruiter');
      await h.primeSession();
      final c = h.container();

      // Must not throw: the splash calls this and nothing catches it there.
      await c.read(authControllerProvider.notifier).restore();

      final state = c.read(authControllerProvider);
      expect(state, isA<SignedOut>());
      expect((state as SignedOut).notice, notASeekerMessage);
      expect(h.called('POST', '/api/auth/logout'), isTrue);
      expect(await h.client.hasStoredSession(), isFalse);
    });

    test('refresh: a role that is no longer seeker drops the session', () async {
      final h = _Harness()..everyDoorAnswers('recruiter');
      await h.primeSession();
      final c = h.container();

      await c.read(authControllerProvider.notifier).refresh();

      expect(c.read(authControllerProvider), isA<SignedOut>());
      expect(h.called('POST', '/api/auth/logout'), isTrue);
    });

    test('a failed logout call still leaves the app signed out', () async {
      final h = _Harness()..everyDoorAnswers('recruiter');
      h.adapter.onPost('/api/auth/logout', (s) => s.reply(500, {}));
      await h.primeSession();
      final c = h.container();

      await expectLater(
        c.read(authControllerProvider.notifier)
            .login(email: 'a@b.com', password: 'pw-123456'),
        throwsA(isA<NotASeekerException>()),
      );
      expect(c.read(authControllerProvider), isA<SignedOut>());
      expect(await h.client.hasStoredSession(), isFalse);
    });

    for (final door in _doors.entries) {
      test('${door.key}: a seeker is signed in as before', () async {
        final h = _Harness()..everyDoorAnswers('seeker');
        final c = h.container();

        await door.value(c.read(authControllerProvider.notifier));

        expect(c.read(authControllerProvider), isA<SignedIn>());
        expect(h.called('POST', '/api/auth/logout'), isFalse);
      });
    }

    testWidgets('the sign-in screen says where a recruiter should go',
        (tester) async {
      final h = _Harness()..everyDoorAnswers('recruiter');
      await tester.pumpWidget(ProviderScope(
        overrides: h.overrides,
        child: MaterialApp(theme: AppTheme.light, home: const LoginScreen()),
      ));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, 'hr@acme.com');
      await tester.enterText(find.byType(TextFormField).last, 'pw-123456');
      final button = find.widgetWithText(FilledButton, 'Sign in');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(find.text(notASeekerMessage), findsOneWidget);
      expect(h.called('POST', '/api/auth/logout'), isTrue);
    });
  });

  // ===========================================================================
  group('registration', () {
    Future<_Harness> openForm(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(1179, 2556)
        ..devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      final h = _Harness()..everyDoorAnswers('seeker');
      await tester.pumpWidget(ProviderScope(
        overrides: h.overrides,
        child: MaterialApp(theme: AppTheme.light, home: const RegisterScreen()),
      ));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Asha Rao');
      await tester.enterText(fields.at(1), 'asha@example.com');
      await tester.enterText(fields.at(3), 'Seeker@123');
      await tester.enterText(fields.at(4), 'Seeker@123');
      return h;
    }

    Future<void> tapVisible(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    Future<void> submit(WidgetTester tester) =>
        tapVisible(tester, find.widgetWithText(FilledButton, 'Create account'));

    testWidgets('will not send a sign-up until the terms are accepted',
        (tester) async {
      final h = await openForm(tester);
      await submit(tester);

      expect(h.called('POST', '/api/auth/register'), isFalse);
      expect(find.text('Please accept the terms and conditions.'), findsOneWidget);
    });

    testWidgets('a fresher sends accept_terms, is_fresher and no figures',
        (tester) async {
      final h = await openForm(tester);
      await tapVisible(tester, find.text('Fresher'));
      await tapVisible(tester, find.byKey(const ValueKey('accept-terms')));
      await submit(tester);

      final body = h.last('POST', '/api/auth/register').data as Map;
      expect(body['role'], 'seeker');
      expect(body['accept_terms'], isTrue);
      // Never pre-ticked: left alone, it is false.
      expect(body['marketing_opt_in'], isFalse);
      expect(body['is_fresher'], isTrue);
      expect(body['experience_years'], isNull);
      expect(body['experience_months'], isNull);
      expect(body['full_name'], 'Asha Rao');
      expect(body['password_confirm'], 'Seeker@123');
    });

    testWidgets('an experienced candidate sends years, months and opt-in',
        (tester) async {
      final h = await openForm(tester);
      await tapVisible(tester, find.text('Experienced'));

      await tapVisible(tester, find.byKey(const ValueKey('experience-years')));
      await tester.tap(find.text('3 years').last);
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const ValueKey('experience-months')));
      await tester.tap(find.text('6 months').last);
      await tester.pumpAndSettle();

      await tapVisible(tester, find.byKey(const ValueKey('accept-terms')));
      await tapVisible(tester, find.byKey(const ValueKey('marketing-opt-in')));
      await submit(tester);

      final body = h.last('POST', '/api/auth/register').data as Map;
      expect(body['is_fresher'], isFalse);
      expect(body['experience_years'], 3);
      expect(body['experience_months'], 6);
      expect(body['accept_terms'], isTrue);
      expect(body['marketing_opt_in'], isTrue);
    });

    testWidgets('the server\'s accept_terms refusal lands under the box',
        (tester) async {
      final h = await openForm(tester);
      h.adapter.onPost(
        '/api/auth/register',
        (s) => s.reply(422, {
          'detail': 'accept_terms: Please accept the terms and conditions.',
        }),
      );
      await tapVisible(tester, find.byKey(const ValueKey('accept-terms')));
      await submit(tester);

      // The bare sentence, without the column name, and not in a banner.
      expect(find.text('Please accept the terms and conditions.'), findsOneWidget);
      expect(find.textContaining('accept_terms'), findsNothing);
    });
  });

  // ===========================================================================
  group('a router refusal that names its field', () {
    test('"field: sentence" becomes a field error and a bare message', () async {
      final h = _Harness();
      h.adapter.onDelete(
        '/api/seeker/account',
        (s) => s.reply(403, {
          'detail': 'current_password: That is not your current password.',
        }),
      );
      try {
        await h.client.delete<Map<String, dynamic>>('/api/seeker/account',
            body: {'current_password': 'x'});
        fail('should have thrown');
      } on ApiException catch (e) {
        expect(e.fieldErrors,
            {'current_password': 'That is not your current password.'});
        expect(e.message, 'That is not your current password.');
      }
    });

    test('an ordinary sentence with a colon is left alone', () async {
      final h = _Harness();
      h.adapter.onGet('/api/x',
          (s) => s.reply(409, {'detail': 'Closed: this job no longer takes applications.'}));
      try {
        await h.client.get<Map<String, dynamic>>('/api/x');
        fail('should have thrown');
      } on ApiException catch (e) {
        expect(e.fieldErrors, isEmpty);
        expect(e.message, 'Closed: this job no longer takes applications.');
      }
    });
  });

  // ===========================================================================
  group('deleting the account', () {
    Future<_Harness> openSheet(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(1179, 2556)
        ..devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      final h = _Harness();
      await h.primeSession();
      await tester.pumpWidget(ProviderScope(
        overrides: h.overrides,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: DeleteAccountSheet()),
        ),
      ));
      await tester.pumpAndSettle();
      return h;
    }

    Future<void> confirmAndDelete(WidgetTester tester, String password) async {
      await tester.enterText(find.byKey(const ValueKey('delete-password')), password);
      await tester.tap(find.byKey(const ValueKey('delete-understood')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Permanently delete my account'));
      await tester.pumpAndSettle();
    }

    testWidgets('lists what deletion does before asking', (tester) async {
      await openSheet(tester);
      expect(find.textContaining('Deleting your account is permanent'), findsOneWidget);
      expect(find.textContaining('Delete your CV and photograph'), findsOneWidget);
      expect(find.textContaining('anonymised record'), findsOneWidget);
    });

    testWidgets('sends DELETE with {current_password} as the JSON body',
        (tester) async {
      final h = await openSheet(tester);
      h.adapter.onDelete(
        '/api/seeker/account',
        (s) => s.reply(200, {
          'detail': 'Your account and personal data have been deleted.',
        }),
      );
      await confirmAndDelete(tester, 'My-Pass-123');

      final sent = h.last('DELETE', '/api/seeker/account');
      expect(sent.data, {'current_password': 'My-Pass-123'});
      expect(await h.client.hasStoredSession(), isFalse);
    });

    testWidgets('a wrong password is shown on the password field',
        (tester) async {
      final h = await openSheet(tester);
      h.adapter.onDelete(
        '/api/seeker/account',
        (s) => s.reply(403, {
          'detail': 'current_password: That is not your current password.',
        }),
      );
      await confirmAndDelete(tester, 'wrong');

      final field = tester.widget<TextField>(
          find.byKey(const ValueKey('delete-password')));
      expect(field.decoration?.errorText, 'That is not your current password.');
      // Still signed in: nothing was deleted.
      expect(await h.client.hasStoredSession(), isTrue);
    });

    testWidgets('will not send without the tick or the password',
        (tester) async {
      final h = await openSheet(tester);
      await tester.tap(find.text('Permanently delete my account'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm you understand this cannot be undone.'), findsOneWidget);
      expect(h.called('DELETE', '/api/seeker/account'), isFalse);
    });
  });

  // ===========================================================================
  group('verifying the email address', () {
    Future<(_Harness, ProviderContainer)> openSheet(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(1179, 2556)
        ..devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      final h = _Harness();
      await h.primeSession();
      h.adapter
        ..onGet('/api/auth/me', (s) => s.reply(200, _user('seeker')))
        ..onPost('/api/auth/verify-email/request',
            (s) => s.reply(200, {'detail': 'We have emailed you a six-digit code.'}));
      final c = ProviderContainer(overrides: h.overrides);
      addTearDown(c.dispose);
      await tester.runAsync(() => c.read(authControllerProvider.notifier).restore());
      await tester.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: VerifyEmailSheet()),
        ),
      ));
      await tester.pumpAndSettle();
      return (h, c);
    }

    testWidgets('sends the code, takes it, verifies and re-reads the account',
        (tester) async {
      final (h, c) = await openSheet(tester);
      expect(h.called('POST', '/api/auth/verify-email/request'), isTrue);
      expect(find.text('We have emailed you a six-digit code.'), findsOneWidget);

      h.adapter
        ..onPost('/api/auth/verify-email',
            (s) => s.reply(200, _user('seeker', verifiedAt: '2026-12-10T09:00:00')))
        ..onGet('/api/auth/me',
            (s) => s.reply(200, _user('seeker', verifiedAt: '2026-12-10T09:00:00')));
      final meCalls = h.seen.where((o) => o.path == '/api/auth/me').length;

      await tester.enterText(find.byKey(const ValueKey('verify-code')), '482913');
      await tester.tap(find.widgetWithText(FilledButton, 'Verify'));
      await tester.pumpAndSettle();

      expect(h.last('POST', '/api/auth/verify-email').data, {'code': '482913'});
      expect(h.seen.where((o) => o.path == '/api/auth/me').length, meCalls + 1);
      expect(c.read(currentUserProvider)?.isEmailVerified, isTrue);
    });

    testWidgets('a wrong code shows the server sentence on the field',
        (tester) async {
      final (h, _) = await openSheet(tester);
      h.adapter.onPost(
        '/api/auth/verify-email',
        (s) => s.reply(400, {
          'detail': 'That code is not valid or has expired. Request a new one.',
        }),
      );
      await tester.enterText(find.byKey(const ValueKey('verify-code')), '000000');
      await tester.tap(find.widgetWithText(FilledButton, 'Verify'));
      await tester.pumpAndSettle();

      expect(find.text('That code is not valid or has expired. Request a new one.'),
          findsOneWidget);
    });
  });

  // ===========================================================================
  group('public employers', () {
    test('the directory and a company page are open to a signed-out reader', () {
      expect(isPublicLocation('/companies'), isTrue);
      expect(isPublicLocation('/companies/12'), isTrue);
      expect(isPublicLocation('/jobs/41'), isTrue);
    });

    test('a seeker\'s own screens are not', () {
      expect(isPublicLocation('/profile'), isFalse);
      expect(isPublicLocation('/applications'), isFalse);
      expect(isPublicLocation('/companiesx'), isFalse);
    });
  });
}
