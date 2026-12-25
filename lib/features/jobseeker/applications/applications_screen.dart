/// Applications I have sent — the final design's "My applications" tab.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/flood.dart';
import '../../../core/widgets/jf.dart';
import '../../../core/widgets/states.dart';
import '../../../data/models/models.dart';
import '../../../routing/router.dart';
import '../../../routing/shell.dart';
import 'applications_controller.dart';

class ApplicationsScreen extends ConsumerStatefulWidget {
  const ApplicationsScreen({super.key});

  @override
  ConsumerState<ApplicationsScreen> createState() => _ApplicationsScreenState();
}

class _ApplicationsScreenState extends ConsumerState<ApplicationsScreen> {
  final _scroll = ScrollController();

  /// The status chip in force; null is "All".
  String? _filter;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 500) {
        ref.read(applicationsProvider.notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final applications = ref.watch(applicationsProvider);
    final top = MediaQuery.paddingOf(context).top;

    Widget framed(Widget body, {String? subtitle}) => Column(
          children: [
            SizedBox(height: top + 6),
            _Header(subtitle: subtitle),
            Expanded(child: body),
          ],
        );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: FloodBackground(
        child: applications.when(
          loading: () => framed(
            ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, Fx.navClearance),
              itemCount: 4,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, _) => const JobCardSkeleton(),
            ),
          ),
          error: (e, _) => framed(
            Padding(
              padding: const EdgeInsets.only(bottom: Fx.navClearance),
              child: ErrorView(
                error: e,
                onRetry: () => ref.invalidate(applicationsProvider),
              ),
            ),
          ),
          data: (page) {
            if (page.items.isEmpty) {
              return framed(
                Padding(
                  padding: const EdgeInsets.only(bottom: Fx.navClearance),
                  child: EmptyState(
                    icon: Icons.description_outlined,
                    title: 'No applications yet',
                    message: 'Jobs you apply to will appear here so you can track them.',
                    actionLabel: 'Find jobs',
                    onAction: () => context.go(Routes.jobs),
                  ),
                ),
              );
            }
            return _list(page, top);
          },
        ),
      ),
    );
  }

  Widget _list(ApplicationsPage page, double top) {
    // Per-stage counts can only come from the rows loaded so far — there is no
    // per-stage total on the wire. While more pages remain, every such count
    // is a floor and says so with a "+" (rule 5). "All" is the server's total.
    final counts = <String, int>{};
    for (final a in page.items) {
      counts[a.status] = (counts[a.status] ?? 0) + 1;
    }
    String floor(int n) => page.hasMore ? '$n+' : '$n';

    // A filter whose stage has left the loaded rows (after a withdrawal, say)
    // falls back to All rather than showing an empty list.
    final filter = counts.containsKey(_filter) ? _filter : null;
    final shown =
        filter == null ? page.items : [for (final a in page.items) if (a.status == filter) a];

    final further = page.items.where((a) => _furtherStages.contains(a.status)).length;
    final total = page.total;
    final countLabel = '$total ${total == 1 ? 'application' : 'applications'}';

    final chips = <(String?, String)>[
      (null, 'All ${groupIndian(total)}'),
      for (final s in _chipOrder)
        if (counts.containsKey(s)) (s, '${_chipLabel(s)} ${floor(counts[s]!)}'),
    ];

    final footerIndex = shown.length + 2;

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(applicationsProvider),
      edgeOffset: top,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(top: top + 6, bottom: Fx.navClearance),
        itemCount: shown.length + 3,
        itemBuilder: (context, i) {
          if (i == 0) {
            return _Header(
              // The server's total (rule 5), never items.length.
              countLabel: countLabel,
              subtitle: further == 0
                  ? null
                  : page.hasMore
                      ? 'at least $further shortlisted or further'
                      : '$further shortlisted or further',
            );
          }
          if (i == 1) {
            return Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 2),
              child: SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                  itemCount: chips.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, c) => _FilterChip(
                    label: chips[c].$2,
                    selected: chips[c].$1 == filter,
                    onTap: () => setState(() => _filter = chips[c].$1),
                  ),
                ),
              ),
            );
          }
          if (i == footerIndex) {
            if (page.loadingMore) {
              return const Padding(
                padding: EdgeInsets.all(Sp.x4),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                ),
              );
            }
            // A filtered list can be too short to scroll, so the scroll
            // trigger would never fire: offer the next page by hand, and say
            // the filter covers only what has been loaded.
            if (filter != null && page.hasMore) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Column(
                  children: [
                    const Text(
                      'Filtering the applications loaded so far.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: C.ink500),
                    ),
                    const SizedBox(height: 8),
                    FloodOutlineButton(
                      label: 'Load more',
                      onPressed: () => ref.read(applicationsProvider.notifier).loadMore(),
                    ),
                  ],
                ),
              );
            }
            return const SizedBox(height: Sp.x4);
          }
          return Padding(
            padding: EdgeInsets.fromLTRB(16, i == 2 ? 10 : 12, 16, 0),
            child: _ApplicationCard(application: shown[i - 2]),
          );
        },
      ),
    );
  }
}

/// Stages that count as "shortlisted or further" in the summary line.
const _furtherStages = {'shortlisted', 'interview', 'offered', 'hired'};

/// Chips run furthest-first, as the design orders them.
const _chipOrder = [
  'hired',
  'offered',
  'interview',
  'shortlisted',
  'viewed',
  'applied',
  'rejected',
  'withdrawn',
];

String _chipLabel(String stage) => labelFor(applicationStageLabels, stage);

/// Title, summary line and the notification bell.
class _Header extends ConsumerWidget {
  const _Header({this.countLabel, this.subtitle});

  final String? countLabel;
  final String? subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider).valueOrNull ?? 0;
    const muted = TextStyle(fontSize: 12.5, color: C.ink500);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: const Text(
                    'My applications',
                    style: TextStyle(
                      fontFamily: Fonts.display,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.2,
                      color: C.ink900,
                    ),
                  ),
                ),
                if (countLabel != null) ...[
                  const SizedBox(height: 2),
                  Wrap(
                    children: [
                      Semantics(
                        label: countLabel,
                        excludeSemantics: true,
                        child: Text(countLabel!, style: muted),
                      ),
                      if (subtitle != null) Text(' · $subtitle', style: muted),
                    ],
                  ),
                ],
              ],
            ),
          ),
          FloodIconBox(
            icon: Icons.notifications_none_rounded,
            label: 'Notifications',
            badge: unread,
            onTap: () => context.push(Routes.notifications),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? C.ink900 : C.surface,
        borderRadius: R.brPill,
        elevation: 0,
        child: InkWell(
          onTap: onTap,
          borderRadius: R.brPill,
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 13),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: R.brPill,
              boxShadow: selected
                  ? null
                  : const [
                      BoxShadow(color: Color(0x14273C8C), blurRadius: 10, offset: Offset(0, 3)),
                    ],
            ),
            // One Text, label and count together, so a stage name is never
            // drawn as a second loose label on the screen.
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : C.ink900,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A stage's pill, in the web's badge colours (`statusBadgeClass` in
/// `format.ts`): applied and viewed info-blue, shortlisted onwards green,
/// rejected red, withdrawn grey. Every pill carries its label as well.
///
/// Kept for the home dashboard, which imports it from here.
PillTone stagePillTone(String stage) => switch (stage) {
      'shortlisted' || 'interview' || 'offered' || 'hired' => Pills.green,
      'rejected' => (bg: C.bad50, fg: C.bad600),
      'withdrawn' => Pills.grey,
      _ => Pills.blue,
    };

/// The final design's per-stage pill: applied blue, viewed teal, shortlisted
/// green, interview violet. The label always carries the meaning.
({Color bg, Color fg}) _floodStageTone(String stage) => switch (stage) {
      'viewed' => FloodPill.teal,
      'shortlisted' || 'hired' => FloodPill.green,
      'interview' => FloodPill.violet,
      'offered' => FloodPill.pink,
      'rejected' => (bg: C.bad50, fg: C.bad600),
      'withdrawn' => FloodPill.grey,
      _ => FloodPill.blue,
    };

/// The colour a tracker step is drawn in once reached.
Color _stepColour(String stage) => switch (stage) {
      'viewed' => C.teal500,
      'shortlisted' => C.ok500,
      'interview' => C.violet500,
      'offered' => C.pink500,
      'hired' => C.ok600,
      _ => C.brand500,
    };

class _ApplicationCard extends ConsumerWidget {
  const _ApplicationCard({required this.application});
  final MyApplicationOut application;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final job = application.job;
    final company = job?.company?.name ?? 'Confidential';
    final changed = application.statusChangedAt;
    final over = !application.isActive;
    final status = application.status;

    final String? hint = switch (status) {
      'applied' => 'Waiting for the recruiter',
      _ when over => null,
      _ when changed != null => 'Updated ${timeAgo(changed)}',
      _ => null,
    };

    final card = FloodCard(
      onTap: () => context.push(Routes.job(application.jobId)),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CompanyLogo(path: job?.company?.logoPath, name: company, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job?.title ?? 'Job #${application.jobId}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                        color: C.ink900,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '$company · Applied ${niceDate(application.appliedAt)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: C.ink500),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FloodPill.tone(
                labelFor(applicationStageLabels, status),
                _floodStageTone(status),
                semanticsLabel: 'Status',
              ),
            ],
          ),
          const SizedBox(height: 14),
          _StageTracker(status: status),
          if (status == 'interview') ...[
            const SizedBox(height: 12),
            _Callout(
              icon: Icons.calendar_today_rounded,
              tone: FloodPill.violet,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: job?.company?.name ?? 'The employer',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const TextSpan(text: ' would like to interview you.'),
                  ],
                ),
                style: const TextStyle(fontSize: 12.5, height: 1.4, color: C.ink900),
              ),
            ),
          ],
          if (application.recruiterNote != null) ...[
            const SizedBox(height: 10),
            _Callout(
              icon: Icons.chat_bubble_outline_rounded,
              tone: (bg: Fx.sunk, fg: C.ink500),
              // Untrusted text from a recruiter. Rendered as PLAIN TEXT — never
              // as markup.
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(
                      text: 'Recruiter note: ',
                      style: TextStyle(fontWeight: FontWeight.w700, color: C.ink900),
                    ),
                    TextSpan(text: application.recruiterNote!),
                  ],
                ),
                style: const TextStyle(fontSize: 12.5, height: 1.45, color: C.ink700),
              ),
            ),
          ],
          if (application.isActive) ...[
            const SizedBox(height: 12),
            const JfDashedDivider(),
            Row(
              children: [
                Expanded(
                  child: Text(
                    hint ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: C.ink400,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => _confirmWithdraw(context, ref, application),
                  style: TextButton.styleFrom(
                    foregroundColor: C.cta600,
                    minimumSize: const Size(Touch.primary, Touch.primary),
                    padding: const EdgeInsets.symmetric(horizontal: Sp.x2),
                    textStyle: const TextStyle(
                      fontFamily: Fonts.body,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Withdraw'),
                ),
              ],
            ),
          ],
        ],
      ),
    );

    // A finished application recedes, as the web dims it.
    return over ? Opacity(opacity: 0.8, child: card) : card;
  }
}

class _Callout extends StatelessWidget {
  const _Callout({required this.icon, required this.tone, required this.child});

  final IconData icon;
  final ({Color bg, Color fg}) tone;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(14)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 16, color: tone.fg),
          ),
          const SizedBox(width: 8),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Where an application has got to: a dot per step on a connecting line,
/// checked once reached, haloed where it stands now. Applied → Viewed →
/// Shortlisted → Interview, with a fifth step only once an offer (or a hire)
/// exists. Off the track (rejected, withdrawn) it says so plainly instead of
/// drawing a stalled line.
class _StageTracker extends StatelessWidget {
  const _StageTracker({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    if (status == 'rejected' || status == 'withdrawn') {
      return Text(
        status == 'withdrawn'
            ? 'You withdrew this application.'
            : 'Not taken forward this time — keep going, the right role is out there.',
        style: const TextStyle(fontSize: 12.5, color: C.ink600, height: 1.4),
      );
    }

    final steps = [
      'applied',
      'viewed',
      'shortlisted',
      'interview',
      if (status == 'offered' || status == 'hired') status,
    ];
    final reached = steps.indexOf(status).clamp(0, steps.length - 1);
    final current = _stepColour(steps[reached]);

    return LayoutBuilder(
      builder: (context, c) {
        final slot = c.maxWidth / steps.length;
        final first = slot / 2;
        final span = c.maxWidth - slot;
        final filled = steps.length < 2 ? 0.0 : span * reached / (steps.length - 1);

        return Stack(
          children: [
            Positioned(
              left: first,
              width: span,
              top: 8.5,
              height: 3,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFE7EAF3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            if (filled > 0)
              Positioned(
                left: first,
                width: filled,
                top: 8.5,
                height: 3,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [C.brand500, current]),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            Row(
              children: [
                for (var i = 0; i < steps.length; i++)
                  SizedBox(
                    width: slot,
                    child: _Step(
                      label: labelFor(applicationStageLabels, steps[i]),
                      colour: _stepColour(steps[i]),
                      done: i <= reached,
                      now: i == reached,
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.label, required this.colour, required this.done, required this.now});

  final String label;
  final Color colour;
  final bool done;
  final bool now;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label${now ? ', current stage' : done ? ', done' : ''}',
      excludeSemantics: true,
      child: Column(
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? colour : C.surface,
              border: done ? null : Border.all(color: const Color(0xFFD5DAE8), width: 2),
              boxShadow: now
                  ? [BoxShadow(color: colour.withValues(alpha: .2), spreadRadius: 4)]
                  : null,
            ),
            child: done ? const Icon(Icons.check_rounded, size: 13, color: Colors.white) : null,
          ),
          const SizedBox(height: 5),
          // Shrunk only if it must: at a large accessibility font or on a
          // narrow phone the labels would otherwise overflow the card.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: done ? colour : C.ink400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The confirmation.
///
/// **It says the action is permanent, in those words**, because it is:
/// `has_applied` counts an application row whatever its stage, so withdrawing
/// blocks re-applying for good, and no recruiter can reverse it. Nothing in the
/// product can undo it, and a dialog that says only "Are you sure?" would be
/// hiding that.
Future<void> _confirmWithdraw(
  BuildContext context,
  WidgetRef ref,
  MyApplicationOut application,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: C.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: Fx.cardRadius),
      title: const Text(
        'Withdraw this application?',
        style: TextStyle(
          fontFamily: Fonts.display,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: C.ink900,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            application.job?.title ?? 'Job #${application.jobId}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.ink900),
          ),
          const SizedBox(height: Sp.x3),
          const Text(
            'This cannot be undone. You will not be able to apply to this job '
            'again, and the recruiter cannot reverse it either.',
            style: TextStyle(fontSize: 13.5, height: 1.45, color: C.ink700),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Keep it'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: C.bad500,
            shape: const StadiumBorder(),
          ),
          child: const Text('Withdraw permanently'),
        ),
      ],
    ),
  );

  if (confirmed != true || !context.mounted) return;

  try {
    await ref.read(applicationsProvider.notifier).withdraw(application.id);
    if (context.mounted) showSnack(context, 'Application withdrawn.');
  } on ApiException catch (e) {
    if (context.mounted) showSnack(context, e.message, bad: true);
  }
}
