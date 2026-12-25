/// In-app notifications — "Updates" in the final design.
///
/// **There is no push transport.** `/api/notifications` is in-app and email
/// only; FCM/APNs would be genuinely new backend work (task MOB-B-004). So this
/// list refreshes when opened and on pull — **it does not poll**, which would
/// multiply server load by the installed base for a badge.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/flood.dart';
import '../../../core/widgets/states.dart';
import '../../../data/models/models.dart';
import '../../../routing/router.dart';
import '../../../routing/shell.dart';
import '../profile/profile_controller.dart';
import '../settings/settings_parts.dart';

/// Which heading a notification sits under: "Today" when it was created on the
/// reader's own calendar day, "Earlier" otherwise.
///
/// Read through [parseStamp] (rule 3): the wire stamp is UTC, and the day it
/// belongs to is the reader's LOCAL day — a 23:30 UTC notice is "today" in
/// India the next morning.
String notificationGroup(Object? createdAt, {DateTime? now}) {
  final ts = parseStamp(createdAt);
  if (ts == null) return 'Earlier';
  final d = ts.toLocal();
  final n = (now ?? DateTime.now()).toLocal();
  return d.year == n.year && d.month == n.month && d.day == n.day ? 'Today' : 'Earlier';
}

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  Future<void> _markAll(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(seekerRepositoryProvider).markAllRead();
      ref.invalidate(notificationsProvider);
      ref.invalidate(unreadCountProvider);
    } on ApiException catch (e) {
      if (context.mounted) {
        showSnack(context, e.message, bad: true);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationsProvider);

    return FloodPage(
      header: PushedHeader(
        title: 'Updates',
        // The payload's own unread count, not a count of what is on screen.
        subtitle: notifications.maybeWhen(
          data: (list) => Text(list.unread == 0 ? 'All caught up' : '${list.unread} unread'),
          orElse: () => null,
        ),
        actions: [
          notifications.maybeWhen(
            data: (list) => list.unread == 0
                ? const SizedBox.shrink()
                : TextButton(
                    onPressed: () => _markAll(context, ref),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(Touch.primary, Touch.primary),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      foregroundColor: C.brand500,
                      textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                    ),
                    child: const Text('Mark all read'),
                  ),
            orElse: () => const SizedBox.shrink(),
          ),
          FloodIconBox(
            icon: Icons.tune_rounded,
            label: 'Notification settings',
            onTap: () => context.push(Routes.notificationPrefs),
          ),
        ],
      ),
      body: notifications.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(notificationsProvider),
        ),
        data: (list) {
          if (list.items.isEmpty) {
            return const EmptyState(
              icon: Icons.notifications_none_rounded,
              title: 'Nothing yet',
              message: 'We will tell you when a recruiter moves your application '
                  'forward.',
            );
          }

          // A heading wherever the group changes, in the server's order.
          final now = DateTime.now();
          final rows = <Widget>[];
          String? group;
          for (final n in list.items) {
            final g = notificationGroup(n.createdAt, now: now);
            if (g != group) {
              rows.add(GroupLabel(g, padding: const EdgeInsets.fromLTRB(6, 18, 6, 8)));
              group = g;
            }
            rows.add(Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _NotificationTile(notification: n),
            ));
          }

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(notificationsProvider);
              ref.invalidate(unreadCountProvider);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom),
              children: rows,
            ),
          );
        },
      ),
    );
  }
}

class _NotificationTile extends ConsumerWidget {
  const _NotificationTile({required this.notification});
  final NotificationOut notification;

  List<Color> get _colors => switch (notification.kind) {
        'application.shortlisted' => TileGrad.green,
        'application.stage' => TileGrad.violet,
        'application.rejected' => TileGrad.sky,
        'application.received' => TileGrad.blue,
        _ => TileGrad.amber,
      };

  /// The 1.5px outline an unread card wears, in its tile's family.
  Color get _border => switch (notification.kind) {
        'application.shortlisted' => const Color(0xFFCDEBCF),
        'application.stage' => const Color(0xFFE2D6FF),
        'application.rejected' => const Color(0xFFC2E5FB),
        'application.received' => const Color(0xFFC9D6FF),
        _ => const Color(0xFFF5E2B0),
      };

  IconData get _icon => switch (notification.kind) {
        'application.shortlisted' => Icons.star_rounded,
        'application.stage' => Icons.trending_up_rounded,
        'application.rejected' => Icons.info_outline_rounded,
        'application.received' => Icons.person_add_alt_outlined,
        _ => Icons.notifications_none_rounded,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = !notification.read;
    const radius = BorderRadius.all(Radius.circular(20));
    return Semantics(
      button: true,
      label: unread ? 'Unread' : null,
      child: Container(
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: radius,
          boxShadow: Fx.cardShadow,
          border: Border.all(color: unread ? _border : Colors.transparent, width: 1.5),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () async {
              if (!notification.read) {
                try {
                  await ref.read(seekerRepositoryProvider).markRead(notification.id);
                  ref.invalidate(notificationsProvider);
                  ref.invalidate(unreadCountProvider);
                } on ApiException {
                  // Failing to mark it read must not block navigation.
                }
              }
              if (!context.mounted) return;
              // The link becomes a ROUTE. It is never opened as a URL — that
              // would make navigation a server-controlled primitive.
              context.push(routeForNotificationLink(notification.link));
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconTile(icon: _icon, colors: _colors, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: Text(
                            notification.title,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: unread ? FontWeight.w700 : FontWeight.w600,
                              color: C.ink900,
                              height: 1.35,
                            ),
                          ),
                        ),
                        if (notification.body != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            notification.body!,
                            style: const TextStyle(fontSize: 12, color: C.ink500, height: 1.4),
                          ),
                        ],
                        const SizedBox(height: 5),
                        Text(
                          timeAgo(notification.createdAt),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: C.ink400),
                        ),
                      ],
                    ),
                  ),
                  if (unread)
                    Container(
                      width: 9,
                      height: 9,
                      margin: const EdgeInsets.only(top: 2),
                      decoration: const BoxDecoration(color: C.cta500, shape: BoxShape.circle),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
