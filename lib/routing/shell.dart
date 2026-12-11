/// The five-tab shell.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/providers.dart';
import '../core/theme/tokens.dart';
import '../core/widgets/common.dart';
import '../core/widgets/jf.dart';
import '../features/jobseeker/authentication/auth_controller.dart';
import 'router.dart';

/// Unread count for the bell. Refreshed on demand rather than polled — **there
/// is no push transport** (task MOB-B-004), and polling for notifications would
/// multiply server load by the installed base for a badge.
final unreadCountProvider = FutureProvider.autoDispose<int>((ref) async {
  try {
    final list = await ref.watch(seekerRepositoryProvider).notifications(limit: 1);
    // The payload's own count, not items.length — the list is capped by `limit`
    // and here that limit is 1.
    return list.unread;
  } catch (_) {
    return 0;
  }
});

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  /// The web nav's five destinations and order. "Dashboard" is the web's word
  /// for the home tab; the route stays `/home`.
  static const _tabs = <({String path, IconData icon, IconData active, String label})>[
    (path: Routes.home, icon: Icons.home_outlined, active: Icons.home_rounded, label: 'Dashboard'),
    (path: Routes.jobs, icon: Icons.search_rounded, active: Icons.search_rounded, label: 'Jobs'),
    (
      path: Routes.applications,
      icon: Icons.article_outlined,
      active: Icons.article_rounded,
      label: 'Applications',
    ),
    (
      path: Routes.saved,
      icon: Icons.star_outline_rounded,
      active: Icons.star_rounded,
      label: 'Saved',
    ),
    (
      path: Routes.profile,
      icon: Icons.person_outline_rounded,
      active: Icons.person_rounded,
      label: 'Profile',
    ),
  ];

  int get _index {
    final i = _tabs.indexWhere((t) => location.startsWith(t.path));
    return i < 0 ? 0 : i;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopScope(
      // Android hardware back: from any tab other than Home, go Home rather
      // than leaving the app. Leaving from the middle of a task is the most
      // common accidental exit on Android.
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(Routes.home);
      },
      child: Scaffold(
        body: SafeArea(top: false, child: child),
        bottomNavigationBar: JfBottomNav(
          items: [for (final t in _tabs) (icon: t.icon, active: t.active, label: t.label)],
          selectedIndex: _index,
          onSelected: (i) {
            if (i == _index) return;
            context.go(_tabs[i].path);
          },
        ),
      ),
    );
  }
}

/// The bell, amber, with its red unread badge. Shown in each tab's app bar.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider).valueOrNull ?? 0;

    return Semantics(
      label: unread > 0 ? 'Notifications, $unread unread' : 'Notifications',
      button: true,
      excludeSemantics: true,
      child: IconButton(
        onPressed: () => context.push(Routes.notifications),
        constraints: const BoxConstraints(minWidth: Touch.primary, minHeight: Touch.primary),
        icon: Stack(
          clipBehavior: Clip.none,
          children: [
            const Icon(Icons.notifications_rounded, size: 25, color: C.amber500),
            if (unread > 0)
              Positioned(
                right: -6,
                top: -5,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: C.cta500,
                    borderRadius: BorderRadius.circular(R.pill),
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: Text(
                    unread > 99 ? '99+' : '$unread',
                    textAlign: TextAlign.center,
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The signed-in person as the web header draws them: a red-orange disc with
/// their initials. Opens the profile.
///
/// Initials only, from the session's own user: reading the photograph would
/// fetch the whole profile on every tab just to draw a 36px circle.
class UserAvatarButton extends ConsumerWidget {
  const UserAvatarButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(currentUserProvider)?.fullName ?? '';
    return Semantics(
      label: 'My profile',
      button: true,
      excludeSemantics: true,
      child: InkResponse(
        onTap: () => context.go(Routes.profile),
        radius: 24,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Avatar(name: name, size: 36),
        ),
      ),
    );
  }
}

/// The main tabs' app bar: wordmark left, bell and avatar right.
class MainTopBar extends ConsumerWidget implements PreferredSizeWidget {
  const MainTopBar({super.key, this.actions});

  /// Replaces the bell-and-avatar pair (the Profile tab shows Settings in
  /// place of the avatar).
  final List<Widget>? actions;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(brandingProvider).valueOrNull?.name ?? 'JobsFlood';
    return JfTopBar(
      brandName: name,
      actions: actions ?? const [NotificationBell(), SizedBox(width: Sp.x1), UserAvatarButton()],
    );
  }
}
