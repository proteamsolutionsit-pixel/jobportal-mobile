/// Sign in.
///
/// The design carries the brand and a reason to trust it: the web sign-in
/// page's deep blue gradient with soft colour glows (see `auth_backdrop.dart`),
/// a headline, a "For job seekers" pill and three trust points, with the form
/// on a white card floating over it. On a phone the trust points sit under the
/// card so the form is never pushed below the fold; on a tablet the hero takes
/// the left column and the card the right.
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
      await ref.read(authControllerProvider.notifier).login(
            email: _email.text.trim(),
            password: _password.text,
          );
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

    return AuthLayout(
      hero: _Hero(name: brand?.name ?? 'JobsFlood'),
      heroBelowOnPhone: const TrustPoints(),
      card: AuthCard(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Sign in',
                style: TextStyle(
                  fontFamily: Fonts.display,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: C.ink900,
                ),
              ),
              const SizedBox(height: Sp.x1),
              Text(
                'Welcome back. Pick up where you left off.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: Sp.x5),
              ..._fields(context, _error ?? notice),
            ],
          ),
        ),
      ),
      below: AuthSwitchLine(
        prompt: 'New here?',
        action: 'Create an account',
        onPressed: () => context.push(Routes.register),
      ),
    );
  }

  List<Widget> _fields(BuildContext context, String? error) => [
        if (error != null) ...[
          InlineError(error),
          const SizedBox(height: Sp.x4),
        ],
        TextFormField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.username],
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Email address',
            prefixIcon: Icon(Icons.mail_outline_rounded, size: 19),
          ),
          validator: (v) {
            if (_fieldErrors['email'] != null) return _fieldErrors['email'];
            if (v == null || v.trim().isEmpty) {
              return 'Enter your email address.';
            }
            return null;
          },
        ),
        const SizedBox(height: Sp.x4),
        TextFormField(
          controller: _password,
          obscureText: _obscure,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.password],
          onFieldSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: 'Password',
            prefixIcon: const Icon(Icons.lock_outline_rounded, size: 19),
            suffixIcon: IconButton(
              tooltip: _obscure ? 'Show password' : 'Hide password',
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 20,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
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
              minimumSize: const Size(Touch.min, Touch.primary),
            ),
            child: const Text('Forgot password?'),
          ),
        ),
        const SizedBox(height: Sp.x1),
        GradientButton(label: 'Sign in', busy: _busy, onPressed: _submit),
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
        ref.watch(googleAvailableProvider).maybeWhen(
              data: (on) => on
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: Sp.x4),
                        Row(
                          children: [
                            const Expanded(child: Divider()),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: Sp.x3),
                              child: Text(
                                'or',
                                style:
                                    Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            const Expanded(child: Divider()),
                          ],
                        ),
                        const SizedBox(height: Sp.x4),
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                              minHeight: Touch.primary + 4),
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _google,
                            style: OutlinedButton.styleFrom(
                              minimumSize:
                                  const Size.fromHeight(Touch.primary + 4),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: const Icon(Icons.g_mobiledata_rounded,
                                size: 26),
                            label: const Text('Continue with Google'),
                          ),
                        ),
                      ],
                    )
                  : const SizedBox.shrink(),
              orElse: () => const SizedBox.shrink(),
            ),
      ];
}

/// Logo, audience pill, headline and one supporting line.
class _Hero extends StatelessWidget {
  const _Hero({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= AuthLayout.wideBreakpoint;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AuthLogo(name: name),
        SizedBox(height: wide ? Sp.x6 : Sp.x5),
        const AuthPill(label: 'For job seekers'),
        const SizedBox(height: Sp.x3),
        Semantics(
          header: true,
          child: AuthHeadline(
            lead: 'Your next job is ',
            highlight: 'closer',
            tail: ' than you think',
            fontSize: wide ? 44 : 30,
          ),
        ),
        const SizedBox(height: Sp.x3),
        Text(
          'Jobs from verified employers, matched to your profile — '
          'and every application tracked in one place.',
          style: TextStyle(
            fontSize: wide ? 16 : 14.5,
            height: 1.45,
            color: AuthColors.soft,
          ),
        ),
      ],
    );
  }
}
