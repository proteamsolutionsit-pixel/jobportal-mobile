/// Confirming the signed-in account's email address with an emailed code.
///
/// Two calls, both on the signed-in session:
///
///  * `POST /api/auth/verify-email/request` — sends six digits to the
///    account's OWN address (there is no address field, deliberately: naming
///    one would make this a route for stamping somebody else's row).
///  * `POST /api/auth/verify-email` with `{code}` — stamps
///    `email_verified_at` and answers the updated `UserOut`.
///
/// The app used to make only the first call, so a code arrived and there was
/// nowhere to type it.
///
/// Unlike `/login-code`, these answers MAY differ by case — the caller is
/// signed in and the recipient is their own inbox, so there is no enumeration
/// question. The server's sentences are shown as sent.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/states.dart';
import '../authentication/auth_controller.dart';

/// Open the sheet. It sends the code itself as it opens.
Future<void> showVerifyEmailSheet(BuildContext context) async {
  final verified = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true, // above the floating tab bar
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const VerifyEmailSheet(),
  );
  if (verified == true && context.mounted) {
    showSnack(context, 'Your email address is verified.');
  }
}

class VerifyEmailSheet extends ConsumerStatefulWidget {
  const VerifyEmailSheet({super.key});

  @override
  ConsumerState<VerifyEmailSheet> createState() => _VerifyEmailSheetState();
}

class _VerifyEmailSheetState extends ConsumerState<VerifyEmailSheet> {
  final _code = TextEditingController();
  bool _sending = false;
  bool _busy = false;
  String? _notice;
  String? _error;
  String? _codeError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _send());
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
      _notice = null;
    });
    try {
      final message =
          await ref.read(authRepositoryProvider).requestEmailVerification();
      if (mounted) setState(() => _notice = message.detail);
    } on ApiException catch (e) {
      // A 429 says a code was JUST sent — still worth typing it in, so the
      // field stays.
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (code.length != 6) {
      setState(() => _codeError = 'Enter the six-digit code from your email.');
      return;
    }
    setState(() {
      _busy = true;
      _codeError = null;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).verifyEmail(code);
      // Re-read /api/auth/me so every Verified badge in the app picks it up.
      await ref.read(authControllerProvider.notifier).refresh();
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _codeError = e.fieldErrors['code'] ?? e.message;
        _code.clear();
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final email = ref.watch(currentUserProvider)?.email;

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Sp.x5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Verify your email', style: text.titleLarge),
            const SizedBox(height: Sp.x2),
            Text(
              email == null
                  ? 'We send a six-digit code to your inbox.'
                  : 'We send a six-digit code to $email.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: Sp.x4),
            if (_sending)
              const Padding(
                padding: EdgeInsets.only(bottom: Sp.x4),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            if (_notice != null) ...[
              InlineNotice(_notice!, icon: Icons.mark_email_read_outlined),
              const SizedBox(height: Sp.x4),
            ],
            if (_error != null) ...[
              InlineError(_error!),
              const SizedBox(height: Sp.x4),
            ],
            TextField(
              key: const ValueKey('verify-code'),
              controller: _code,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(
                fontSize: 24,
                letterSpacing: 8,
                fontWeight: FontWeight.w700,
                color: C.ink900,
              ),
              decoration: InputDecoration(
                counterText: '',
                hintText: '000000',
                errorText: _codeError,
                errorMaxLines: 3,
              ),
              onSubmitted: (_) => _verify(),
            ),
            const SizedBox(height: Sp.x4),
            PrimaryButton(label: 'Verify', busy: _busy, onPressed: _verify),
            const SizedBox(height: Sp.x2),
            SizedBox(
              height: Touch.primary,
              child: TextButton(
                onPressed: _sending || _busy ? null : _send,
                child: const Text('Send a new code'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
