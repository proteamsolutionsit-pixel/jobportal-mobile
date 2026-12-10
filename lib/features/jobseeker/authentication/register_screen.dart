/// Create a seeker account.
///
/// The server narrows anything that is not seeker or recruiter to **seeker**
/// rather than erroring, so a posted `"admin"` mints an ordinary account. This
/// app only ever sends seeker.
///
/// **The terms box is required by the server.** `POST /api/auth/register`
/// refuses with `"accept_terms: Please accept the terms and conditions."` until
/// it is ticked, and before this screen asked, every sign-up from the app
/// failed. The marketing box beside it is optional and never pre-ticked: a
/// pre-ticked box is not consent under the DPDP Act or the GDPR.
///
/// **Fresher or experienced is a question, not a number** — the same as the web
/// register page. Asking a first-time job seeker to type 0 into "Years of
/// experience" reads as being told they have nothing; the figures appear only
/// once "Experienced" is chosen.
///
/// **Registration does not verify the address.** `email_verified_at` stays NULL
/// and the profile shows "Unverified" with the remedy beside it — filling in a
/// form proves nothing about the address in it.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/states.dart';
import '../../../routing/router.dart';
import 'auth_backdrop.dart';
import 'auth_controller.dart';

/// Where the documents live. Shown as text: the app has no browser-launching
/// dependency, and adding one for two links is not worth the surface.
const termsUrl = 'https://jobsflood.com/terms';
const privacyUrl = 'https://jobsflood.com/privacy';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  /// Null until answered; the server records an unanswered question as such.
  bool? _fresher;
  int? _years;
  int? _months;

  /// Required. Unticked by default; there is no version of this that starts
  /// ticked.
  bool _acceptTerms = false;

  /// Optional, and NEVER pre-ticked.
  bool _marketing = false;

  bool _busy = false;
  bool _obscure = true;
  String? _error;
  String? _termsError;
  Map<String, String> _fieldErrors = const {};

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final formOk = _form.currentState!.validate();
    // The server's own sentence for the same refusal, so the copy does not
    // change depending on which side noticed first.
    setState(() => _termsError =
        _acceptTerms ? null : 'Please accept the terms and conditions.');
    if (!formOk || !_acceptTerms) return;

    setState(() {
      _busy = true;
      _error = null;
      _termsError = null;
      _fieldErrors = const {};
    });

    try {
      await ref.read(authControllerProvider.notifier).register(
            fullName: _name.text.trim(),
            email: _email.text.trim(),
            password: _password.text,
            passwordConfirm: _confirm.text,
            phone: _phone.text.trim(),
            isFresher: _fresher,
            experienceYears: _fresher == false ? _years : null,
            experienceMonths: _fresher == false ? _months : null,
            acceptTerms: _acceptTerms,
            marketingOptIn: _marketing,
          );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        // The server's own wording. app/main.py translates pydantic's text into
        // product copy at the boundary and keeps `loc` intact so each message
        // lands on its field; paraphrasing here would undo that.
        final fields = Map<String, String>.of(e.fieldErrors);
        _termsError = fields.remove('accept_terms');
        final years = fields.remove('experience_years');
        final months = fields.remove('experience_months');
        if (years != null) fields['experience'] = years;
        if (months != null) fields.putIfAbsent('experience', () => months);
        _fieldErrors = fields;
        _error = e.fieldErrors.isEmpty ? e.message : null;
      });
      _form.currentState!.validate();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = ref.watch(brandingProvider).valueOrNull?.name ?? 'JobsFlood';
    final wide =
        MediaQuery.sizeOf(context).width >= AuthLayout.wideBreakpoint;

    return AuthLayout(
      onBack: () => context.canPop() ? context.pop() : context.go(Routes.login),
      hero: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthLogo(name: name, size: 38),
          const SizedBox(height: Sp.x4),
          Semantics(
            header: true,
            child: AuthHeadline(
              lead: 'Create your ',
              highlight: 'free',
              tail: ' account',
              fontSize: wide ? 40 : 28,
            ),
          ),
          const SizedBox(height: Sp.x2),
          const Text(
            'Join in under a minute. Add your CV and the rest of your profile '
            'afterwards.',
            style: TextStyle(fontSize: 14.5, height: 1.45, color: AuthColors.soft),
          ),
        ],
      ),
      heroBelowOnPhone: wide ? const TrustPoints() : null,
      card: AuthCard(child: _formBody(context)),
      below: AuthSwitchLine(
        prompt: 'Already have an account?',
        action: 'Sign in',
        onPressed: () => context.go(Routes.login),
      ),
    );
  }

  Widget _formBody(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            InlineError(_error!),
            const SizedBox(height: Sp.x4),
          ],

          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            decoration: const InputDecoration(
              labelText: 'Full name',
              prefixIcon: Icon(Icons.person_outline_rounded, size: 19),
            ),
            validator: (v) =>
                _fieldErrors['full_name'] ??
                ((v == null || v.trim().isEmpty) ? 'Enter your name.' : null),
          ),
          const SizedBox(height: Sp.x4),

          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(
              labelText: 'Email address',
              prefixIcon: Icon(Icons.mail_outline_rounded, size: 19),
            ),
            validator: (v) =>
                _fieldErrors['email'] ??
                ((v == null || v.trim().isEmpty)
                    ? 'Enter your email address.'
                    : null),
          ),
          const SizedBox(height: Sp.x4),

          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.telephoneNumber],
            decoration: const InputDecoration(
              labelText: 'Mobile number (optional)',
              prefixIcon: Icon(Icons.phone_outlined, size: 19),
              // Deliberately no "we will verify this". Mobile number
              // verification was deferred by the owner and there is no
              // sender behind it — promising it would be a lie.
              helperText: 'Recruiters use this to contact you.',
            ),
            validator: (v) => _fieldErrors['phone'],
          ),
          const SizedBox(height: Sp.x4),

          TextFormField(
            controller: _password,
            obscureText: _obscure,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: const Icon(Icons.lock_outline_rounded, size: 19),
              helperText: 'At least 8 characters.',
              errorMaxLines: 3,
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
              if (v == null || v.isEmpty) return 'Choose a password.';
              // The floor only. The real policy — Have I Been Pwned, own
              // name/email, keyboard runs — is the server's, and restating it
              // here would go stale the moment it changes.
              if (v.length < 8) return 'Use at least 8 characters.';
              return null;
            },
          ),
          const SizedBox(height: Sp.x4),

          TextFormField(
            controller: _confirm,
            obscureText: _obscure,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'Confirm password',
              prefixIcon: Icon(Icons.lock_outline_rounded, size: 19),
            ),
            validator: (v) {
              if (_fieldErrors['password_confirm'] != null) {
                return _fieldErrors['password_confirm'];
              }
              if (v != _password.text) return 'The passwords do not match.';
              return null;
            },
          ),
          const SizedBox(height: Sp.x5),

          // ---- career stage ------------------------------------------------
          Text('Where are you in your career?',
              style: text.titleSmall?.copyWith(color: C.ink900)),
          const SizedBox(height: Sp.x2),
          SegmentedButton<bool>(
            key: const ValueKey('career-stage'),
            segments: const [
              ButtonSegment(
                value: true,
                label: Text('Fresher'),
                icon: Icon(Icons.school_outlined, size: 18),
              ),
              ButtonSegment(
                value: false,
                label: Text('Experienced'),
                icon: Icon(Icons.work_outline_rounded, size: 18),
              ),
            ],
            selected: {?_fresher},
            emptySelectionAllowed: true,
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              minimumSize: const Size(0, Touch.primary),
              selectedBackgroundColor: C.brand50,
              selectedForegroundColor: C.brand600,
            ),
            onSelectionChanged: (s) => setState(() {
              _fresher = s.isEmpty ? null : s.first;
            }),
          ),
          if (_fresher == false) ...[
            const SizedBox(height: Sp.x3),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    key: const ValueKey('experience-years'),
                    initialValue: _years,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Years'),
                    items: [
                      for (var y = 0; y <= 40; y++)
                        DropdownMenuItem(
                          value: y,
                          child: Text(y == 1 ? '1 year' : '$y years'),
                        ),
                    ],
                    onChanged: (v) => setState(() => _years = v),
                  ),
                ),
                const SizedBox(width: Sp.x3),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    key: const ValueKey('experience-months'),
                    initialValue: _months,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Months'),
                    items: [
                      for (var m = 0; m <= 11; m++)
                        DropdownMenuItem(
                          value: m,
                          child: Text(m == 1 ? '1 month' : '$m months'),
                        ),
                    ],
                    onChanged: (v) => setState(() => _months = v),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: Sp.x2),
          Text(
            _fieldErrors['experience'] ??
                (_fresher == true
                    ? 'Recruiters filter for freshers — this puts you in that list.'
                    : 'You can change this any time on your profile.'),
            style: text.bodySmall?.copyWith(
              color: _fieldErrors['experience'] != null ? C.bad600 : null,
            ),
          ),
          const SizedBox(height: Sp.x4),

          // ---- consent -----------------------------------------------------
          // Two separate boxes, and the order matters: the required one first,
          // so nobody ticks the optional one thinking it was the one asked for.
          _ConsentBox(
            key: const ValueKey('accept-terms'),
            value: _acceptTerms,
            onChanged: (v) => setState(() {
              _acceptTerms = v;
              if (v) _termsError = null;
            }),
            label: 'I accept the Terms and Privacy policy',
            required: true,
            detail: 'Read them at $termsUrl and $privacyUrl',
            error: _termsError,
          ),
          _ConsentBox(
            key: const ValueKey('marketing-opt-in'),
            value: _marketing,
            onChanged: (v) => setState(() => _marketing = v),
            label: 'Send me job alerts, updates and offers',
            detail: 'Optional. You can turn this off any time.',
          ),
          const SizedBox(height: Sp.x4),

          GradientButton(
            label: 'Create account',
            busy: _busy,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

/// One consent tick-box: the whole row is the target, at least 44px tall.
class _ConsentBox extends StatelessWidget {
  const _ConsentBox({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.detail,
    this.error,
    this.required = false,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;
  final String? detail;
  final String? error;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        onTap: () => onChanged(!value),
        borderRadius: R.brMd,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Touch.primary),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Sp.x1),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: Touch.primary,
                  height: Touch.primary,
                  child: Checkbox(
                    value: value,
                    onChanged: (v) => onChanged(v ?? false),
                    isError: error != null,
                  ),
                ),
                const SizedBox(width: Sp.x1),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 11),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            text: label,
                            children: [
                              if (required)
                                const TextSpan(
                                  text: ' *',
                                  style: TextStyle(color: C.bad600),
                                ),
                            ],
                          ),
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.35,
                            color: C.ink900,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (detail != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            detail!,
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.35,
                              color: C.ink600,
                            ),
                          ),
                        ],
                        if (error != null) ...[
                          const SizedBox(height: Sp.x1),
                          Text(
                            error!,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: C.bad600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
