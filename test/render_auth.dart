/// Renders the sign-in family — sign in, create an account, reset a password
/// and the splash — to PNGs, at a small phone, a large phone, a tablet and at
/// 1.6x text, so the design can be LOOKED AT rather than reasoned about. Not
/// part of the suite (no `_test` suffix) — run it deliberately:
///
///   flutter test test/render_auth.dart
///
/// Writes `auth-*.png` into `$RENDER_OUT`, or `build/` when that is unset. A
/// layout overflow fails the run, so a clean run is also an overflow check.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http_mock_adapter/http_mock_adapter.dart';
import 'package:jobportal_mobile/core/network/api_client.dart';
import 'package:jobportal_mobile/core/providers.dart';
import 'package:jobportal_mobile/core/theme/app_theme.dart';
import 'package:jobportal_mobile/features/jobseeker/authentication/forgot_password_screen.dart';
import 'package:jobportal_mobile/features/jobseeker/authentication/login_screen.dart';
import 'package:jobportal_mobile/features/jobseeker/authentication/register_screen.dart';
import 'package:jobportal_mobile/routing/splash.dart';

final _out = Platform.environment['RENDER_OUT'] ?? 'build';

Future<void> _loadFonts() async {
  for (final (family, path) in [
    ('InterVar', 'assets/fonts/inter-var.ttf'),
    ('Jakarta', 'assets/fonts/jakarta-var.ttf'),
    ('MaterialIcons',
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
  ]) {
    final f = File(path);
    if (!f.existsSync()) continue;
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)));
    await loader.load();
  }
}

Widget _app(Widget screen, {double textScale = 1.0}) {
  final dio = Dio(BaseOptions(
    baseUrl: 'http://127.0.0.1:8000',
    validateStatus: (s) => s != null && s >= 200 && s < 300,
  ));
  final adapter = DioAdapter(dio: dio, matcher: const UrlRequestMatcher());
  final client = ApiClient.create(dio: dio, cookieJar: CookieJar());
  dio.httpClientAdapter = adapter;
  adapter
    ..onGet('/api/branding', (s) => s.reply(200, {'name': 'JobsFlood'}))
    ..onGet('/api/auth/providers', (s) => s.reply(200, {'google': true}));

  return ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(client)],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: RepaintBoundary(key: const ValueKey('snap'), child: child!),
      ),
      home: screen,
    ),
  );
}

Future<void> _frames(WidgetTester tester, [int n = 24]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _snap(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    for (final el in find.byType(Image).evaluate()) {
      await precacheImage((el.widget as Image).image, el);
    }
  });
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('snap')),
  );
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1.0);
    return image.toByteData(format: ui.ImageByteFormat.png);
  });
  final out = File('$_out/auth-$name.png')..parent.createSync(recursive: true);
  out.writeAsBytesSync(bytes!.buffer.asUint8List());
  // ignore: avoid_print
  print('WROTE ${out.absolute.path}');
}

void _viewport(WidgetTester tester, Size logical, {double dpr = 2.0}) {
  tester.view
    ..physicalSize = logical * dpr
    ..devicePixelRatio = dpr;
  addTearDown(tester.view.reset);
}

Future<void> _scrollToEnd(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
    await tester.pump(const Duration(milliseconds: 60));
  }
  await _frames(tester, 6);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  const small = Size(360, 640);
  const phone = Size(390, 844);
  const tablet = Size(1024, 768);

  for (final (label, size, scale) in [
    ('small', small, 1.0),
    ('phone', phone, 1.0),
    ('tablet', tablet, 1.0),
    ('small-text160', small, 1.6),
  ]) {
    testWidgets('login $label', (tester) async {
      await tester.runAsync(_loadFonts);
      _viewport(tester, size);
      await tester.pumpWidget(_app(const LoginScreen(), textScale: scale));
      await _frames(tester);
      await _snap(tester, 'login-$label');
      await _scrollToEnd(tester);
      await _snap(tester, 'login-$label-end');
    });

    testWidgets('register $label', (tester) async {
      await tester.runAsync(_loadFonts);
      _viewport(tester, size);
      await tester.pumpWidget(_app(const RegisterScreen(), textScale: scale));
      await _frames(tester);
      await _snap(tester, 'register-$label');
      // Show the experience question answered, then the bottom of the form.
      await tester.ensureVisible(find.text('Experienced'));
      await tester.tap(find.text('Experienced'));
      await _frames(tester, 8);
      await tester.ensureVisible(find.text('Create account').last);
      await _frames(tester, 6);
      await _snap(tester, 'register-$label-end');
    });
  }

  testWidgets('forgot password', (tester) async {
    await tester.runAsync(_loadFonts);
    _viewport(tester, phone);
    await tester.pumpWidget(_app(const ForgotPasswordScreen()));
    await _frames(tester);
    await _snap(tester, 'forgot-phone');
  });

  for (final (label, size) in [('small', small), ('tablet', tablet)]) {
    testWidgets('splash $label', (tester) async {
      await tester.runAsync(_loadFonts);
      _viewport(tester, size);
      await tester.pumpWidget(_app(const SplashScreen()));
      await _frames(tester);
      await _snap(tester, 'splash-$label');
    });
  }
}
