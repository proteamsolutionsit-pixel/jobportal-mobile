/// Sign in.
///
/// The approved redesign's "AI CV scan" screen (`SignInScan` in
/// `docs/design/mobile-redesign-2026-12/`): the dark gradient top with the
/// wordmark badge, the headline and a CV being read by a scanning line, and the
/// form on a white sheet rising over it. The whole screen scrolls, and the
/// illustration shrinks on a short phone or at a large text size, so the form
/// is never cut off.
///
/// Everything below the decoration is unchanged in behaviour. In particular the
/// identical answer for registered and unregistered addresses, and every
/// validator string, stay exactly as they were; they are load-bearing and
/// covered by `test/features/login_screen_test.dart`.
///
/// **This app is for job seekers.** A recruiter or admin who signs in here is
/// signed straight back out by `AuthController._accept`, and this screen shows
/// the sentence saying where they should go instead.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/google_sign_in_service.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/states.dart';
import '../../../routing/router.dart';
import 'auth_backdrop.dart';
import 'auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _busy = false;
  bool _obscure = true;
  String? _error;
  Map<String, String> _fieldErrors = const {};

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = const {};
    });

    try {
      await ref
          .read(authControllerProvider.notifier)
          .login(email: _email.text.trim(), password: _password.text);
      // The router's redirect takes it from here.
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        // The server's own sentence. An unknown address and a wrong password
        // both answer 401 with an identical body, and nothing here may tell
        // them apart — that identity is what stops the form being an
        // enumeration oracle.
        _error = e.message;
        _fieldErrors = e.fieldErrors;
      });
      _form.currentState!.validate();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Sign in with Google.
  ///
  /// A cancelled picker is SILENT. Backing out is a decision, not a failure,
  /// and an error banner for it reads as though something broke.
  Future<void> _google() async {
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = const {};
    });
    try {
      final token = await ref.read(googleSignInServiceProvider).idToken();
      await ref.read(authControllerProvider.notifier).loginWithGoogle(token);
      // The router's redirect takes it from here.
    } on GoogleSignInCancelled {
      // Nothing to say.
    } on GoogleSignInFailed catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on ApiException catch (e) {
      // 404 means Google authenticated them but this application has no
      // account for the address. The server puts the address in the sentence,
      // so it is shown as sent rather than reworded.
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final brand = ref.watch(brandingProvider).valueOrNull;
    final auth = ref.watch(authControllerProvider);
    // Set when a recruiter, admin or agency account was turned away — including
    // on a cold start, where no form was ever submitted on this screen.
    final notice = auth is SignedOut ? auth.notice : null;
    final name = brand?.name ?? 'JobsFlood';

    return AuthScaffold(
      top: _Hero(name: name),
      sheet: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthSheetHeading(eyebrow: 'AI-POWERED JOB MATCHING', title: 'Sign in to $name'),
            const SizedBox(height: Sp.x3),
            ..._fields(context, _error ?? notice),
            const SizedBox(height: Sp.x2),
            AuthSwitchLine(
              prompt: 'New here?',
              action: 'Register and let AI read your CV',
              cta: true,
              onPressed: () => context.push(Routes.register),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _fields(BuildContext context, String? error) => [
    if (error != null) ...[InlineError(error), const SizedBox(height: Sp.x3)],
    TextFormField(
      controller: _email,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.username],
      autocorrect: false,
      decoration: const InputDecoration(labelText: 'Email ID'),
      validator: (v) {
        if (_fieldErrors['email'] != null) return _fieldErrors['email'];
        if (v == null || v.trim().isEmpty) {
          return 'Enter your email address.';
        }
        return null;
      },
    ),
    const SizedBox(height: 10),
    TextFormField(
      controller: _password,
      obscureText: _obscure,
      textInputAction: TextInputAction.done,
      autofillHints: const [AutofillHints.password],
      onFieldSubmitted: (_) => _submit(),
      decoration: InputDecoration(
        labelText: 'Password',
        suffixIcon: Padding(
          padding: const EdgeInsets.only(right: 4),
          child: TextButton(
            onPressed: () => setState(() => _obscure = !_obscure),
            style: TextButton.styleFrom(
              foregroundColor: C.brand500,
              minimumSize: const Size(Touch.primary, Touch.primary),
              textStyle: const TextStyle(
                fontFamily: Fonts.body,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Semantics(
              label: _obscure ? 'Show password' : 'Hide password',
              excludeSemantics: true,
              child: Text(_obscure ? 'Show' : 'Hide'),
            ),
          ),
        ),
      ),
      validator: (v) {
        if (_fieldErrors['password'] != null) {
          return _fieldErrors['password'];
        }
        if (v == null || v.isEmpty) return 'Enter your password.';
        return null;
      },
    ),
    Align(
      alignment: Alignment.centerRight,
      child: TextButton(
        onPressed: () => context.push(Routes.forgotPassword),
        style: TextButton.styleFrom(
          foregroundColor: C.brand500,
          minimumSize: const Size(Touch.min, Touch.primary),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          textStyle: const TextStyle(
            fontFamily: Fonts.body,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        child: const Text('Forgot password?'),
      ),
    ),
    PrimaryButton(label: 'Login', busy: _busy, onPressed: _submit),
    // The other way in.
    //
    // This was "Email me a sign-in code" until 5 Sep 2026, when it became
    // Google -- matching the web, which made the same swap on 1 Sep. The
    // owner's reason there applies here: verifying an address belongs in
    // the profile, not on the sign-in screen.
    //
    // NOTHING WAS REMOVED FROM THE SERVER. /api/auth/login-code and its
    // verify route still exist and are unchanged, because the same
    // machinery issues the codes that verify an address from the profile.
    // What went is this screen's entrance to it.
    //
    // Rendered ONLY when /api/auth/providers says Google is configured --
    // and while that call is in flight, nothing is drawn rather than a
    // button that appears a beat late under someone already reaching for
    // Sign in.
    ref
        .watch(googleAvailableProvider)
        .maybeWhen(
          data: (on) => on
              ? Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _google,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(Touch.primary + 2),
                      foregroundColor: C.ink900,
                      textStyle: const TextStyle(
                        fontFamily: Fonts.body,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    icon: const GoogleMark(),
                    label: const Text('Sign in with Google'),
                  ),
                )
              : const SizedBox.shrink(),
          orElse: () => const SizedBox.shrink(),
        ),
  ];
}

/// Logo, the AI pill, the headline, one supporting line and the CV being read.
class _Hero extends StatelessWidget {
  const _Hero({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    // The illustration gives way first on a short screen or at a large text
    // size, so the form is reached with as little scrolling as possible.
    final mq = MediaQuery.of(context);
    final h = mq.size.height;
    final big = mq.textScaler.scale(10) / 10 > 1.3;
    final art = h >= 780
        ? 200.0
        : h >= 700
        ? 168.0
        : 128.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            // A Wrap: at a large text size the pill drops under the logo
            // rather than squeezing it.
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Sp.x3,
            runSpacing: 10,
            children: [
              AuthLogoBadge(name: name),
              const AuthAiPill(),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const AuthHeadline(lead: 'AI reads your CV.', highlight: 'Jobs find you.', breakLine: true),
        const SizedBox(height: 4),
        const Text(
          'Upload once. AI matches you to the right roles.',
          style: TextStyle(fontSize: 13.5, height: 1.4, color: AuthColors.soft),
        ),
        const SizedBox(height: 12),
        Center(child: CvScanIllustration(height: big ? art * 0.8 : art)),
      ],
    );
  }
}
