/// Widget tests for the sign-in screens.
///
/// The one that matters most is the enumeration guard: **`/login-code` must
/// render the same thing for a registered address and an unregistered one.**
/// The server spent measured effort making those indistinguishable — equalising
/// timing against a dummy bcrypt hash after finding a real oracle — and a
/// client that says "we've sent you a code" versus "no account found" hands the
/// whole thing back.
library;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http_mock_adapter/http_mock_adapter.dart';
import 'package:jobportal_mobile/core/network/api_client.dart';
import 'package:jobportal_mobile/core/providers.dart';
import 'package:jobportal_mobile/core/theme/app_theme.dart';
import 'package:jobportal_mobile/features/jobseeker/authentication/login_code_screen.dart';
import 'package:jobportal_mobile/features/jobseeker/authentication/login_screen.dart';
import 'package:cookie_jar/cookie_jar.dart';

const _base = 'http://127.0.0.1:8000';

/// The identical sentence the server returns for every outcome on /login-code.
const _oneAnswer =
    'If that address has an account, a sign-in code is on its way.';

({Widget widget, DioAdapter adapter}) harness(Widget screen) {
  final dio = Dio(BaseOptions(
    baseUrl: _base,
    validateStatus: (s) => s != null && s >= 200 && s < 300,
  ));
  final adapter = DioAdapter(dio: dio, matcher: const UrlRequestMatcher());
  final client = ApiClient.create(dio: dio, cookieJar: CookieJar());
  dio.httpClientAdapter = adapter;

  return (
    widget: ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(client)],
      child: MaterialApp(theme: AppTheme.light, home: screen),
    ),
    adapter: adapter,
  );
}

/// Bring the sign-in button on screen, then press it — "Login" on the
/// password screen (the redesign's word), "Sign in" on the code screen.
///
/// The branded screen puts a headline above the card, so at flutter_test's
/// 800x600 default the button sits below the fold; a tap there finds the
/// widget but hit-tests nothing.
Future<void> tapSignIn(WidgetTester tester, {String label = 'Login'}) async {
  final button = find.widgetWithText(FilledButton, label);
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
}

void main() {
  group('LoginScreen', () {
    testWidgets('offers both doors', (tester) async {
      final h = harness(const LoginScreen());
      await tester.pumpWidget(h.widget);
      await tester.pumpAndSettle();

      expect(find.widgetWithText(FilledButton, 'Login'), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);
    });

    testWidgets('carries the approved design\'s copy', (tester) async {
      final h = harness(const LoginScreen());
      await tester.pumpWidget(h.widget);
      await tester.pumpAndSettle();

      expect(find.text('AI-POWERED JOB MATCHING'), findsOneWidget);
      // "Sign in to" the server's site name (the fallback here, unmocked).
      expect(find.textContaining('Sign in to '), findsOneWidget);
      expect(find.text('Upload once. AI matches you to the right roles.'), findsOneWidget);
      expect(find.text('Email ID'), findsOneWidget);
      expect(find.text('Show'), findsOneWidget);
      expect(find.text('Register and let AI read your CV'), findsOneWidget);
      // The two-line headline, the second line in mint.
      expect(find.textContaining('AI reads your CV.', findRichText: true), findsOneWidget);
      expect(find.textContaining('Jobs find you.', findRichText: true), findsOneWidget);
    });

    testWidgets('the password toggle shows and hides what was typed',
        (tester) async {
      final h = harness(const LoginScreen());
      await tester.pumpWidget(h.widget);
      await tester.pumpAndSettle();

      EditableText field() => tester.widget<EditableText>(find.descendant(
            of: find.byType(TextFormField).last,
            matching: find.byType(EditableText),
          ));
      expect(field().obscureText, isTrue);
      await tester.ensureVisible(find.text('Show'));
      await tester.tap(find.text('Show'));
      await tester.pump();
      expect(field().obscureText, isFalse);
      expect(find.text('Hide'), findsOneWidget);
    });

    testWidgets('does not overflow a small phone at 1.6x text', (tester) async {
      tester.view
        ..physicalSize = const Size(720, 1280)
        ..devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      final h = harness(const LoginScreen());
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(size: Size(360, 640), textScaler: TextScaler.linear(1.6)),
        child: h.widget,
      ));
      await tester.pumpAndSettle();
      // A RenderFlex overflow is reported as an exception; none means the
      // sheet scrolled rather than spilling.
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Login'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('will not submit an empty form', (tester) async {
      final h = harness(const LoginScreen());
      await tester.pumpWidget(h.widget);
      await tester.pumpAndSettle();

      await tapSignIn(tester);
      await tester.pumpAndSettle();

      expect(find.text('Enter your email address.'), findsOneWidget);
      expect(find.text('Enter your password.'), findsOneWidget);
    });

    testWidgets('shows the server\'s 401 sentence, not one of ours',
        (tester) async {
      // Unknown address and wrong password answer identically. The screen
      // renders whatever the server said, so it cannot tell them apart either.
      const serverSaid = 'Those details do not match an account.';
      final h = harness(const LoginScreen());
      h.adapter.onPost(
        '/api/auth/login',
        (s) => s.reply(401, {'detail': serverSaid}),
      );

      await tester.pumpWidget(h.widget);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, 'a@b.com');
      await tester.enterText(find.byType(TextFormField).last, 'wrong-password');
      await tapSignIn(tester);
      await tester.pumpAndSettle();

      expect(find.text(serverSaid), findsOneWidget);
    });
  });

  group('LoginCodeScreen — the enumeration guard', () {
    Future<void> requestCodeFor(WidgetTester tester, String email) async {
      await tester.enterText(find.byType(TextField).first, email);
      await tester.tap(find.widgetWithText(FilledButton, 'Email me a code'));
      await tester.pumpAndSettle();
    }

    testWidgets('a registered address gets the server sentence', (tester) async {
      final h = harness(const LoginCodeScreen(email: ''));
      h.adapter.onPost(
        '/api/auth/login-code',
        (s) => s.reply(200, {'detail': _oneAnswer}),
      );

      await tester.pumpWidget(h.widget);
      await tester.pumpAndSettle();
      await requestCodeFor(tester, 'registered@example.com');

      expect(find.text(_oneAnswer), findsOneWidget);
      expect(find.text('Enter your code'), findsOneWidget);
    });

    testWidgets('an UNREGISTERED address renders exactly the same', (tester) async {
      // Same 200, same sentence, same next screen. This is the whole point:
      // the client must not be able to tell, because then neither can a
      // stranger probing addresses.
      final h = harness(const LoginCodeScreen(email: ''));
      h.adapter.onPost(
        '/api/auth/login-code',
        (s) => s.reply(200, {'detail': _oneAnswer}),
      );

      await tester.pumpWidget(h.widget);
      await tester.pumpAndSettle();
      await requestCodeFor(tester, 'nobody@example.com');

      expect(find.text(_oneAnswer), findsOneWidget);
      expect(find.text('Enter your code'), findsOneWidget);

      // And nothing anywhere on screen hints either way.
      expect(find.textContaining('not found'), findsNothing);
      expect(find.textContaining('no account'), findsNothing);
      expect(find.textContaining('does not exist'), findsNothing);
    });

    testWidgets('states that three wrong guesses kill the code', (tester) async {
      // Three failures CONSUME the code — refusing a fourth while leaving the
      // code alive would be a rate limit, not a cap. Copy saying "try again"
      // leaves people entering a dead code.
      final h = harness(const LoginCodeScreen(email: 'a@b.com'));
      h.adapter.onPost(
        '/api/auth/login-code',
        (s) => s.reply(200, {'detail': _oneAnswer}),
      );

      await tester.pumpWidget(h.widget);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Email me a code'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('three incorrect attempts'),
        findsOneWidget,
        reason: 'the cap must be stated before people hit it',
      );
      expect(find.textContaining('need a new one'), findsOneWidget);
    });

    testWidgets('a short code is refused before a request is made',
        (tester) async {
      final h = harness(const LoginCodeScreen(email: 'a@b.com'));
      h.adapter.onPost(
        '/api/auth/login-code',
        (s) => s.reply(200, {'detail': _oneAnswer}),
      );

      await tester.pumpWidget(h.widget);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Email me a code'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).last, '123');
      await tapSignIn(tester, label: 'Sign in');
      await tester.pumpAndSettle();

      expect(find.textContaining('six-digit code'), findsWidgets);
    });

    testWidgets('the resend button goes on cooldown — one code a minute',
        (tester) async {
      final h = harness(const LoginCodeScreen(email: 'a@b.com'));
      h.adapter.onPost(
        '/api/auth/login-code',
        (s) => s.reply(200, {'detail': _oneAnswer}),
      );

      await tester.pumpWidget(h.widget);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Email me a code'));

      // Pumped by hand rather than pumpAndSettle: the cooldown is a PERIODIC
      // timer, so a settle would never return. Two pumps let the request's
      // future complete and the rebuild land.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Stated rather than discovered by being refused.
      expect(find.textContaining('Send another code in'), findsOneWidget);

      // Dispose the screen so its periodic timer is cancelled — otherwise the
      // test ends with a pending timer and fails for an unrelated reason.
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
