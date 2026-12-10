/// Settings.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/config/environment.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/states.dart';
import '../../../routing/router.dart';
import '../authentication/auth_controller.dart';
import '../profile/profile_controller.dart';
import '../profile/verify_email_sheet.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final viewers = ref.watch(viewersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          const _Heading('Account'),
          ListTile(
            leading: ToneBadge(icon: Icons.mail_outline_rounded, tone: Tones.sky, size: 36),
            title: const Text('Email address'),
            subtitle: Text(user?.email ?? ''),
            trailing: user?.isEmailVerified == true
                ? const Tag('Verified', background: C.ok50, foreground: C.ok600)
                : const Tag('Unverified',
                    background: C.warn50, foreground: C.warn600),
            // The remedy beside the problem: tapping an unverified address
            // sends the code and asks for it.
            onTap: user == null || user.isEmailVerified
                ? null
                : () => showVerifyEmailSheet(context),
          ),
          ListTile(
            leading: ToneBadge(icon: Icons.lock_outline_rounded, tone: Tones.violet, size: 36),
            title: const Text('Change password'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push(Routes.changePassword),
          ),

          const _Heading('Job search'),
          ListTile(
            leading: ToneBadge(icon: Icons.notifications_active_outlined, tone: Tones.amber, size: 36),
            title: const Text('Job alerts'),
            subtitle: const Text('Get told when matching jobs are posted'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push(Routes.alerts),
          ),
          ListTile(
            leading: ToneBadge(icon: Icons.tune_rounded, tone: Tones.brand, size: 36),
            title: const Text('Notifications'),
            subtitle: const Text('Choose how you hear about each update'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push(Routes.notificationPrefs),
          ),
          ListTile(
            leading: ToneBadge(icon: Icons.visibility_outlined, tone: Tones.teal, size: 36),
            title: const Text('Who viewed my profile'),
            subtitle: viewers.maybeWhen(
              // The payload's own total. NEVER list.length — this is the exact
              // endpoint that once told a candidate opened forty times by three
              // agencies that they had "3 views", because the list was capped
              // at fifty and the label counted recruiter rows.
              data: (v) => Text(
                v.total == 0
                    ? 'No views yet'
                    : '${v.total} ${v.total == 1 ? 'view' : 'views'}',
              ),
              orElse: () => null,
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _showViewers(context, ref),
          ),

          const _Heading('Security'),
          ListTile(
            leading: ToneBadge(icon: Icons.logout_rounded, tone: Tones.pink, size: 36),
            title: const Text('Sign out'),
            onTap: () => _signOut(context, ref, everywhere: false),
          ),
          ListTile(
            leading: ToneBadge(icon: Icons.devices_other_rounded, tone: Tones.lime, size: 36),
            title: const Text('Sign out on all devices'),
            subtitle: const Text('Ends every session, including this one'),
            onTap: () => _signOut(context, ref, everywhere: true),
          ),

          const _Heading('Danger zone'),
          ListTile(
            leading: const ToneBadge(
              icon: Icons.delete_outline_rounded,
              tone: (wash: C.bad50, border: C.bad50, ink: C.bad600, solid: C.bad500),
              size: 36,
            ),
            title: const Text('Delete my account',
                style: TextStyle(color: C.bad600)),
            subtitle: const Text('Permanent. Your profile and CV are removed.'),
            onTap: () => _confirmDelete(context, ref),
          ),

          const SizedBox(height: Sp.x6),
          // The installed build's own version and the brand's own name. This
          // was the literal "JobPortal 1.0.0" on every build, so version 1.1.0
          // told its user it was 1.0.0 under a name the product does not use.
          Center(
            child: FutureBuilder<PackageInfo>(
              future: PackageInfo.fromPlatform(),
              builder: (context, snap) {
                final name = ref.watch(brandingProvider).valueOrNull?.name ?? 'JobsFlood';
                final info = snap.data;
                final version = info == null ? '' : ' ${info.version} (${info.buildNumber})';
                return Text(
                  Env.isProduction ? '$name$version' : '$name$version · ${Env.current.name}',
                  style: const TextStyle(fontSize: 12, color: C.ink400),
                );
              },
            ),
          ),
          const SizedBox(height: Sp.x6),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x5, Sp.x4, Sp.x2),
      child: Text(text, style: Theme.of(context).textTheme.labelMedium),
    );
  }
}

Future<void> _signOut(
  BuildContext context,
  WidgetRef ref, {
  required bool everywhere,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(everywhere ? 'Sign out everywhere?' : 'Sign out?'),
      content: Text(
        everywhere
            ? 'Every device signed in to this account will be signed out, '
                'including this one.'
            : 'You will need to sign in again on this device.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Sign out'),
        ),
      ],
    ),
  );
  if (ok != true) return;

  // Both call the server first and clear locally regardless — clearing only
  // locally would leave a live token until it expires.
  final controller = ref.read(authControllerProvider.notifier);
  everywhere ? await controller.logoutEverywhere() : await controller.logout();
}

Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
  final deleted = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const DeleteAccountSheet(),
  );
  if (deleted == null || !context.mounted) return;

  // The server has already ended the session and cleared both cookies; calling
  // /api/auth/logout now would be a request from an account that is gone.
  showSnack(context, deleted);
  ref.read(authControllerProvider.notifier).markSignedOut();
}

/// The danger zone, mirroring the web profile page's: what deletion does, a
/// tick that says it is understood, and the current password.
///
/// **The password is the server's requirement, not a flourish.**
/// `AccountDeleteIn.current_password` is required, and without it every
/// deletion from this app answered 422. A wrong one is a 403 naming
/// `current_password`, and that sentence lands under the field.
///
/// Pops with the server's own sentence once the account is gone.
class DeleteAccountSheet extends ConsumerStatefulWidget {
  const DeleteAccountSheet({super.key});

  @override
  ConsumerState<DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends ConsumerState<DeleteAccountSheet> {
  final _password = TextEditingController();
  bool _understood = false;
  bool _obscure = true;
  bool _busy = false;
  String? _passwordError;
  String? _confirmError;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() {
      _passwordError = null;
      _confirmError = null;
      _error = null;
    });
    if (!_understood) {
      setState(() =>
          _confirmError = 'Confirm you understand this cannot be undone.');
      return;
    }
    if (_password.text.isEmpty) {
      setState(() => _passwordError = 'Enter your password to confirm.');
      return;
    }

    setState(() => _busy = true);
    try {
      final message = await ref
          .read(seekerRepositoryProvider)
          .deleteAccount(currentPassword: _password.text);
      if (mounted) Navigator.of(context).pop(message.detail);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        final onField = e.fieldErrors['current_password'];
        _passwordError = onField;
        _error = onField == null ? e.message : null;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Sp.x5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Delete your account?',
                style: text.titleLarge?.copyWith(color: C.bad600)),
            const SizedBox(height: Sp.x3),
            Text('Deleting your account is permanent. It will:',
                style: text.bodyMedium),
            const SizedBox(height: Sp.x2),
            for (final line in const [
              'Erase your personal details — name, contact information, '
                  'summary, salary and date of birth',
              'Delete your CV and photograph from our storage',
              'Disable sign-in on this account immediately',
              'Keep an anonymised record of applications you have already '
                  'sent, so those employers keep their hiring record',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: Sp.x1),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 7, right: Sp.x2),
                      child: Icon(Icons.circle, size: 6, color: C.ink500),
                    ),
                    Expanded(child: Text(line, style: text.bodySmall)),
                  ],
                ),
              ),
            const SizedBox(height: Sp.x4),
            if (_error != null) ...[
              InlineError(_error!),
              const SizedBox(height: Sp.x3),
            ],
            TextField(
              key: const ValueKey('delete-password'),
              controller: _password,
              obscureText: _obscure,
              autocorrect: false,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                labelText: 'Confirm your password',
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 19),
                errorText: _passwordError,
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
            ),
            const SizedBox(height: Sp.x2),
            CheckboxListTile(
              key: const ValueKey('delete-understood'),
              value: _understood,
              onChanged: (v) => setState(() => _understood = v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: const Text(
                  'I understand this is permanent and cannot be undone.'),
              subtitle: _confirmError == null
                  ? null
                  : Text(_confirmError!,
                      style: const TextStyle(color: C.bad600)),
            ),
            const SizedBox(height: Sp.x3),
            SizedBox(
              height: Touch.primary + 4,
              child: FilledButton(
                onPressed: _busy ? null : _delete,
                style: FilledButton.styleFrom(backgroundColor: C.bad500),
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          valueColor: AlwaysStoppedAnimation(Colors.white),
                        ),
                      )
                    : const Text('Permanently delete my account'),
              ),
            ),
            const SizedBox(height: Sp.x2),
            SizedBox(
              height: Touch.primary,
              child: TextButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showViewers(BuildContext context, WidgetRef ref) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) => Consumer(
      builder: (context, ref, _) {
        final viewers = ref.watch(viewersProvider);
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          builder: (context, scrollController) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(Sp.x4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Who viewed my profile',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    viewers.maybeWhen(
                      data: (v) => Text(
                        '${v.total}',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      orElse: () => const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: viewers.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (_, _) => const Center(
                    child: Text('Could not load right now.'),
                  ),
                  data: (v) => v.viewers.isEmpty
                      ? const Center(child: Text('No views yet.'))
                      : ListView.separated(
                          controller: scrollController,
                          itemCount: v.viewers.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, i) {
                            final row = v.viewers[i];
                            final name = (row['company_name'] ??
                                    row['company'] ??
                                    row['name'] ??
                                    'A recruiter')
                                .toString();
                            return ListTile(
                              leading: CompanyLogo(
                                path: row['logo_path'] as String?,
                                name: name,
                                size: 38,
                              ),
                              title: Text(name),
                              subtitle: row['viewed_at'] == null
                                  ? null
                                  : Text('Viewed ${row['viewed_at']}'),
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
