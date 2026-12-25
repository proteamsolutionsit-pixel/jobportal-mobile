/// Saved jobs — the final design's "Saved jobs" tab.
///
/// A saved posting can close while it sits here, which is why `SavedJobOut`
/// carries `is_open` separately from the job. The card says so rather than
/// offering an Apply that would be refused.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/enums.dart';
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
import '../applications/applications_controller.dart';
import '../jobs/apply_sheet.dart';
import '../jobs/jobs_controller.dart';
import 'saved_controller.dart';

class SavedJobsScreen extends ConsumerStatefulWidget {
  const SavedJobsScreen({super.key});

  @override
  ConsumerState<SavedJobsScreen> createState() => _SavedJobsScreenState();
}

class _SavedJobsScreenState extends ConsumerState<SavedJobsScreen> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    // The next page is asked for before the reader reaches the bottom, as on
    // the Applications list.
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 500) {
        ref.read(savedJobsProvider.notifier).loadMore();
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
    final saved = ref.watch(savedJobsProvider);
    final top = MediaQuery.paddingOf(context).top;

    Widget framed(Widget body) => Column(
          children: [
            SizedBox(height: top + 6),
            const _Header(),
            Expanded(child: body),
          ],
        );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: FloodBackground(
        child: saved.when(
          loading: () => framed(
            ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, Fx.navClearance),
              itemCount: 3,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (_, _) => const JobCardSkeleton(),
            ),
          ),
          error: (e, _) => framed(
            Padding(
              padding: const EdgeInsets.only(bottom: Fx.navClearance),
              child: ErrorView(error: e, onRetry: () => ref.invalidate(savedJobsProvider)),
            ),
          ),
          data: (list) {
            if (list.items.isEmpty) {
              return framed(
                Padding(
                  padding: const EdgeInsets.only(bottom: Fx.navClearance),
                  child: EmptyState(
                    icon: Icons.bookmark_outline_rounded,
                    title: 'Nothing saved yet',
                    message: 'Tap the bookmark on any job to keep it here for later.',
                    actionLabel: 'Browse jobs',
                    onAction: () => context.go(Routes.jobs),
                  ),
                ),
              );
            }

            final footer = list.items.length + 1;
            return RefreshIndicator(
              onRefresh: () async => ref.invalidate(savedJobsProvider),
              edgeOffset: top,
              child: ListView.builder(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(top: top + 6, bottom: Fx.navClearance),
                itemCount: list.items.length + 2,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    // The server's total (rule 5), never items.length — that
                    // is only the pages loaded so far.
                    return _Header(count: '${list.total} saved');
                  }
                  if (i == footer) {
                    if (list.loadingMore) {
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
                    // The alert prompt closes the list once everything is in.
                    return list.hasMore
                        ? const SizedBox(height: Sp.x4)
                        : const Padding(
                            padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
                            child: _AlertPrompt(),
                          );
                  }
                  final entry = list.items[i - 1];
                  return Padding(
                    padding: EdgeInsets.fromLTRB(16, i == 1 ? 14 : 12, 16, 0),
                    child: _SavedCard(entry: entry),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({this.count});

  final String? count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider).valueOrNull ?? 0;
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
                    'Saved jobs',
                    style: TextStyle(
                      fontFamily: Fonts.display,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.2,
                      color: C.ink900,
                    ),
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(height: 2),
                  Text(count!, style: const TextStyle(fontSize: 12.5, color: C.ink500)),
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

/// One saved posting: a "closes soon" or "closed" band, the job, its three
/// facts, then View job and Apply now.
class _SavedCard extends ConsumerStatefulWidget {
  const _SavedCard({required this.entry});
  final SavedJobOut entry;

  @override
  ConsumerState<_SavedCard> createState() => _SavedCardState();
}

class _SavedCardState extends ConsumerState<_SavedCard> {
  bool _applying = false;
  bool _removing = false;

  JobOut get _job => widget.entry.job;

  Future<void> _remove() async {
    if (_removing) return;
    setState(() => _removing = true);
    try {
      await ref.read(jobsRepositoryProvider).toggleSaved(_job.id);
      ref.invalidate(savedJobsProvider);
      ref.invalidate(jobStateProvider(_job.id));
      if (mounted) showSnack(context, 'Removed from saved.');
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message, bad: true);
    } finally {
      if (mounted) setState(() => _removing = false);
    }
  }

  /// Apply, through the same sheet and with the same outcomes as the job
  /// page. **The busy flag prevents a double submission**, and a failure is
  /// never retried automatically — applying is not something the candidate
  /// can undo. A 409 ("already applied") is a rule refusing, shown as such.
  Future<void> _apply() async {
    if (_applying) return;
    setState(() => _applying = true);
    final outcome = await showApplySheet(context, job: _job);
    if (!mounted) return;
    setState(() => _applying = false);

    switch (outcome) {
      case null:
        return; // Backed out; nothing was sent.
      case Applied():
        ref.invalidate(jobStateProvider(_job.id));
        ref.invalidate(applicationsProvider);
        showSnack(context, 'Application sent.');
      case ApplyRefused(:final error):
        showSnack(context, error.message, bad: true);
        if (error.kind == ApiErrorKind.conflict) {
          ref.invalidate(jobStateProvider(_job.id));
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = _job;
    final closed = !widget.entry.isOpen;
    final company = job.company?.name ?? 'Confidential';
    final closes = closed ? null : _closesSoon(job.expiresAt);

    return FloodCard(
      padding: EdgeInsets.zero,
      onTap: () => context.push(Routes.job(job.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (closed)
            const _Band(
              icon: Icons.lock_outline_rounded,
              text: 'No longer accepting applications',
              colours: [Color(0xFFF1F3F9), Color(0xFFF7F8FC)],
              ink: C.ink600,
            )
          else if (closes != null)
            _Band(
              icon: Icons.timer_outlined,
              text: '$closes — apply soon',
              colours: const [Color(0xFFFFE8F0), Color(0xFFFFF3F7)],
              ink: const Color(0xFFC2275F),
            ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CompanyLogo(path: job.company?.logoPath, name: company, size: 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            job.title,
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
                            company,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, color: C.ink500),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _RemoveBox(busy: _removing, onTap: _remove),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(spacing: 6, runSpacing: 6, children: _pills(job)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FloodOutlineButton(
                        label: 'View job',
                        height: 42,
                        onPressed: () => context.push(Routes.job(job.id)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: closed
                          ? const _ClosedButton()
                          : FloodButton(
                              label: 'Apply now',
                              height: 42,
                              loading: _applying,
                              onPressed: _apply,
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "Closes in 3 days" inside the last week of a posting, else nothing —
  /// the same rule as the job card's footer.
  static String? _closesSoon(DateTime? expires) {
    if (expires == null) return null;
    final days = expires.difference(DateTime.now().toUtc()).inHours / 24;
    if (days < 0 || days > 7) return null;
    final d = days.ceil();
    if (d <= 1) return 'Closes today';
    return 'Closes in $d days';
  }

  /// Location (with work mode), salary and experience, as on the job card.
  /// The salary is already blank when the employer hid it — hiding is done by
  /// the server (rule 6); payLabel only words it.
  static List<Widget> _pills(JobOut job) {
    final pay = payLabel(
      job.minSalary,
      job.maxSalary,
      hidden: job.hideSalary,
      period: job.salaryPeriod,
      mode: job.salaryMode,
    );
    final place = job.location.isEmpty ? 'Location not stated' : job.location;
    final where =
        job.workMode == 'onsite' ? place : '$place · ${labelFor(workModeLabels, job.workMode)}';
    return [
      FloodPill.tone(where, FloodPill.blue, semanticsLabel: 'Location'),
      FloodPill.tone(pay, FloodPill.green, semanticsLabel: 'Salary'),
      FloodPill.tone(
        experienceRangeLabel(job.minExperience, job.maxExperience),
        FloodPill.amber,
        semanticsLabel: 'Experience',
      ),
    ];
  }
}

class _Band extends StatelessWidget {
  const _Band({required this.icon, required this.text, required this.colours, required this.ink});

  final IconData icon;
  final String text;
  final List<Color> colours;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 38),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(gradient: LinearGradient(colors: colours)),
      child: Row(
        children: [
          Icon(icon, size: 16, color: ink),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// The pink bookmark box: tapping it un-saves the job.
class _RemoveBox extends StatelessWidget {
  const _RemoveBox({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Remove from saved',
      excludeSemantics: true,
      child: InkResponse(
        onTap: busy ? null : onTap,
        radius: 24,
        child: SizedBox(
          width: Touch.primary,
          height: Touch.primary,
          child: Center(
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFFFFE8F0),
                borderRadius: BorderRadius.circular(12),
              ),
              child: busy
                  ? const Padding(
                      padding: EdgeInsets.all(10),
                      child: CircularProgressIndicator(strokeWidth: 2, color: C.pink500),
                    )
                  : const Icon(Icons.bookmark_rounded, size: 19, color: C.pink500),
            ),
          ),
        ),
      ),
    );
  }
}

/// Stands where Apply would be on a closed posting. Not a button: there is
/// nothing to do.
class _ClosedButton extends StatelessWidget {
  const _ClosedButton();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: Fx.sunk, borderRadius: R.brPill),
      child: const Text(
        'Closed',
        style: TextStyle(
          fontFamily: Fonts.display,
          fontSize: 14,
          fontWeight: FontWeight.w800,
          color: C.ink400,
        ),
      ),
    );
  }
}

/// "Get jobs like these" — opens the real job-alerts screen.
class _AlertPrompt extends StatelessWidget {
  const _AlertPrompt();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: Fx.cardRadius,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFEEF4), Color(0xFFF3EEFF)],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [C.pink500, Color(0xFFC2275F)],
              ),
            ),
            child: const Icon(Icons.notifications_none_rounded, size: 20, color: Colors.white),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Get jobs like these',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: C.ink900),
                ),
                SizedBox(height: 1),
                Text('Set up a job alert', style: TextStyle(fontSize: 12.5, color: C.ink500)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: Touch.primary,
            child: TextButton(
              onPressed: () => context.push(Routes.alerts),
              style: TextButton.styleFrom(
                backgroundColor: const Color(0xFFC2275F),
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: const TextStyle(
                  fontFamily: Fonts.display,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: const Text('Create alert'),
            ),
          ),
        ],
      ),
    );
  }
}
