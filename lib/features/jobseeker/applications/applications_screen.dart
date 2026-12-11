/// Applications I have sent.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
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

    return Scaffold(
      appBar: const MainTopBar(),
      body: applications.when(
        loading: () => ListView.separated(
          padding: const EdgeInsets.all(Sp.x4),
          itemCount: 5,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, _) => const JobCardSkeleton(),
        ),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(applicationsProvider),
        ),
        data: (page) {
          if (page.items.isEmpty) {
            return EmptyState(
              icon: Icons.description_outlined,
              title: 'No applications yet',
              message: 'Jobs you apply to will appear here so you can track them.',
              actionLabel: 'Find jobs',
              onAction: () => context.go(Routes.jobs),
            );
          }

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(applicationsProvider),
            child: ListView.separated(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(Sp.x4, 14, Sp.x4, Sp.x4),
              itemCount: page.items.length + 2,
              separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 14 : 10),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return PageHero(
                    title: 'My applications',
                    subtitle: 'Every job you applied to, stage by stage',
                    icon: Icons.rocket_launch_rounded,
                    // The server's total (rule 5), never items.length.
                    count: groupIndian(page.total),
                    countLabel: '${page.total} '
                        '${page.total == 1 ? 'application' : 'applications'}',
                  );
                }
                if (i == page.items.length + 1) {
                  return page.loadingMore
                      ? const Padding(
                          padding: EdgeInsets.all(Sp.x4),
                          child: Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.4),
                            ),
                          ),
                        )
                      : const SizedBox(height: Sp.x5);
                }
                return _ApplicationCard(application: page.items[i - 1]);
              },
            ),
          );
        },
      ),
    );
  }
}

/// The stages a successful application moves through, in order. `hired`
/// lands on the last step; `rejected` and `withdrawn` leave the track.
const _track = ['applied', 'viewed', 'shortlisted', 'interview', 'offered'];
const _trackLabels = ['Applied', 'Viewed', 'Shortlisted', 'Interview', 'Offer'];

/// A stage's pill, in the web's badge colours (`statusBadgeClass` in
/// `format.ts`): applied and viewed info-blue, shortlisted onwards green,
/// rejected red, withdrawn grey. Every pill carries its label as well.
PillTone stagePillTone(String stage) => switch (stage) {
      'shortlisted' || 'interview' || 'offered' || 'hired' => Pills.green,
      'rejected' => (bg: C.bad50, fg: C.bad600),
      'withdrawn' => Pills.grey,
      _ => Pills.blue,
    };

/// The solid colour a stage fills the progress bar with.
Color _stageSolid(String stage) => switch (stage) {
      'shortlisted' || 'interview' || 'offered' || 'hired' => C.ok500,
      _ => C.brand500,
    };

class _ApplicationCard extends ConsumerWidget {
  const _ApplicationCard({required this.application});
  final MyApplicationOut application;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final job = application.job;
    final company = job?.company?.name ?? 'Confidential';
    final where = job == null || job.location.isEmpty ? company : '$company · ${job.location}';
    final changed = application.statusChangedAt;
    final over = application.isWithdrawn || application.status == 'rejected';

    final card = JfCard(
      radius: R.brLg,
      // The employer's tone, as on its job card.
      edge: Tones.of(toneOf(job?.company?.name ?? '')).solid,
      padding: const EdgeInsets.fromLTRB(Sp.x4, 14, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => context.push(Routes.job(application.jobId)),
            borderRadius: R.brMd,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  CompanyLogo(path: job?.company?.logoPath, name: company, size: 40),
                  const SizedBox(width: 10),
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
                            fontWeight: FontWeight.w600,
                            color: C.brand500,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          where,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: C.ink500),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Sp.x2),
                  JfStatusPill(
                    label: labelFor(applicationStageLabels, application.status),
                    tone: stagePillTone(application.status),
                  ),
                ],
              ),
            ),
          ),
          _StageTracker(status: application.status),
          if (application.recruiterNote != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(color: C.page, borderRadius: R.brMd),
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
          const SizedBox(height: 10),
          const JfDashedDivider(),
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Sp.x2),
                  child: Text(
                    [
                      'Applied ${niceDate(application.appliedAt)}',
                      if (changed != null && !over) 'updated ${timeAgo(changed)}',
                    ].join(' · '),
                    style: const TextStyle(fontSize: 12, color: C.ink500),
                  ),
                ),
              ),
              if (application.isActive)
                TextButton(
                  onPressed: () => _confirmWithdraw(context, ref, application),
                  style: TextButton.styleFrom(
                    foregroundColor: C.bad600,
                    padding: const EdgeInsets.symmetric(horizontal: Sp.x2),
                    textStyle: const TextStyle(
                      fontFamily: Fonts.body,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: const Text('Withdraw'),
                ),
            ],
          ),
        ],
      ),
    );

    // A finished application recedes, as the web dims it.
    return over ? Opacity(opacity: 0.8, child: card) : card;
  }
}

/// Where an application has got to, as five segments with their labels. Off
/// the track (rejected, withdrawn) it says so plainly instead of drawing a
/// stalled bar.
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

    final reached = status == 'hired' ? _track.length - 1 : _track.indexOf(status);
    final solid = _stageSolid(status);
    final ink = stagePillTone(status).fg;

    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < _track.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 5,
                  decoration: BoxDecoration(
                    color: i <= reached ? solid : C.line,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 5),
        // An equal share each, shrunk only if they must: at a large
        // accessibility font or a narrow phone the five labels overflowed
        // the card by 89px when laid out at their natural width.
        Row(
          children: [
            for (var i = 0; i < _track.length; i++)
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: i == 0
                      ? Alignment.centerLeft
                      : i == _track.length - 1
                          ? Alignment.centerRight
                          : Alignment.center,
                  child: Text(
                    status == 'hired' && i == _track.length - 1 ? 'Hired' : _trackLabels[i],
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: i == reached ? FontWeight.w700 : FontWeight.w500,
                      color: i == reached ? ink : C.ink400,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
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
      title: const Text('Withdraw this application?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            application.job?.title ?? 'Job #${application.jobId}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: Sp.x3),
          const Text(
            'This cannot be undone. You will not be able to apply to this job '
            'again, and the recruiter cannot reverse it either.',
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
          style: FilledButton.styleFrom(backgroundColor: C.bad500),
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
