/// Request a password reset link.
///
/// **Identical answer for every address**, same rule as `/login-code`: a
/// registered address, an unregistered one and a malformed one all get the same
/// sentence and the same 200. The screen shows what the server said and stops
/// there — it must never confirm or deny that an account exists.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/flood.dart';
import '../../../core/widgets/states.dart';
import '../../../routing/router.dart';
import 'auth_backdrop.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _email = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _sent;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _error = 'Enter your email address.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final message = await ref.read(authRepositoryProvider).forgotPassword(email);
      if (!mounted) return;
      // Verbatim, and the same for every outcome.
      setState(() => _sent = message.detail);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = ref.watch(brandingProvider).valueOrNull?.name ?? 'JobsFlood';
    return AuthScaffold(
      onBack: () => context.canPop() ? context.pop() : context.go(Routes.login),
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthLogoRow(name: name),
          const SizedBox(height: 18),
          const AuthHeadline(lead: 'Back in', highlight: 'two minutes.', breakLine: true),
          const SizedBox(height: 6),
          const AuthSubline('Reset your password with a link we email you.'),
        ],
      ),
      sheet: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_sent != null) ...[
            const AuthSheetHeading(eyebrow: 'ACCOUNT RECOVERY', title: 'Check your inbox'),
            const SizedBox(height: 14),
            InlineNotice(_sent!, icon: Icons.mark_email_read_outlined),
            const SizedBox(height: Sp.x4),
            const Text(
              'Open the link on this device and you will be able to set a '
              'new password.',
              style: TextStyle(fontSize: 14, height: 1.45, color: C.ink700),
            ),
            const SizedBox(height: Sp.x5),
            AuthOutlineButton(
              onPressed: () => context.go(Routes.login),
              label: 'Back to sign in',
            ),
            const SizedBox(height: Sp.x2),
            Center(
              child: AuthTextLink(
                onPressed: () =>
                    context.pushReplacement(Routes.loginCode, extra: _email.text.trim()),
                label: 'Or sign in with an emailed code instead',
              ),
            ),
          ] else ...[
            const AuthSheetHeading(eyebrow: 'ACCOUNT RECOVERY', title: 'Reset your password'),
            const SizedBox(height: 6),
            const Text(
              'Enter the address you signed up with and we will email you a '
              'link.',
              style: TextStyle(fontSize: 14, height: 1.45, color: C.ink700),
            ),
            const SizedBox(height: Sp.x4),

            if (_error != null) ...[InlineError(_error!), const SizedBox(height: Sp.x3)],

            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofocus: true,
              autocorrect: false,
              autofillHints: const [AutofillHints.email],
              onSubmitted: (_) => _submit(),
              decoration: authInputDecoration(
                label: 'Email address',
                icon: Icons.mail_outline_rounded,
                tone: FloodPill.blue,
              ),
            ),
            const SizedBox(height: Sp.x4),

            AuthPrimaryButton(
              label: 'Send reset link',
              hero: false,
              busy: _busy,
              onPressed: _submit,
            ),
          ],
        ],
      ),
    );
  }
}
