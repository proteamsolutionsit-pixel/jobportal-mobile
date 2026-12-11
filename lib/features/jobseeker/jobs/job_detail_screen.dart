/// A single posting, and the apply flow.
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
import '../../../core/widgets/jf.dart';
import '../../../core/widgets/states.dart';
import '../../../data/models/models.dart';
import '../../../routing/router.dart';
import '../applications/applications_controller.dart';
import '../authentication/auth_controller.dart';
import '../saved_jobs/saved_controller.dart';
import 'apply_sheet.dart';
import 'job_card.dart';
import 'jobs_controller.dart';
import 'share_job.dart';

class JobDetailScreen extends ConsumerWidget {
  const JobDetailScreen({super.key, required this.jobId});
  final int jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final job = ref.watch(jobDetailProvider(jobId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Job details'),
        actions: [
          ...job.maybeWhen(
            data: (j) => [_SaveAction(job: j)],
            orElse: () => const <Widget>[],
          ),
          const SizedBox(width: Sp.x1),
        ],
      ),
      body: job.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(Sp.x4),
          child: JobCardSkeleton(),
        ),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(jobDetailProvider(jobId)),
        ),
        data: (j) => _JobBody(job: j),
      ),
      bottomNavigationBar: job.maybeWhen(
        data: (j) => _ActionBar(job: j),
        orElse: () => null,
      ),
    );
  }
}

class _JobBody extends ConsumerWidget {
  const _JobBody({required this.job});
  final JobOut job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final company = job.company?.name ?? 'Confidential';
    final similar = ref.watch(similarJobsProvider(job.id));
    const body = TextStyle(fontSize: 14, height: 1.55, color: C.ink700);

    return ListView(
      padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x3, Sp.x4, Sp.x6),
      children: [
        _Header(job: job, company: company),
        const SizedBox(height: Sp.x3),

        JfCard(
          radius: R.brLg,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const JfSectionTitle('Job description'),
              const SizedBox(height: Sp.x2),
              Text(job.description, style: body),

              if (job.responsibilities != null) ...[
                const SizedBox(height: 14),
                const JfSectionTitle('Roles & responsibilities', sub: true),
                const SizedBox(height: 6),
                Text(job.responsibilities!, style: body),
              ],

              if (job.requirements != null) ...[
                const SizedBox(height: 14),
                const JfSectionTitle('Requirements', sub: true),
                const SizedBox(height: 6),
                Text(job.requirements!, style: body),
              ],

              if (job.skillChips.isNotEmpty) ...[
                const SizedBox(height: 14),
                const JfSectionTitle('Key skills', sub: true),
                const SizedBox(height: Sp.x2),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final s in job.skillChips) JfSkillChip(s)],
                ),
              ],

              if (job.benefits.isNotEmpty || job.benefitsOther != null) ...[
                const SizedBox(height: 14),
                const JfSectionTitle('Benefits', sub: true),
                const SizedBox(height: Sp.x2),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    // In the vocabulary's order — jobs.benefits is a canonical
                    // CSV, so two postings with the same selection read
                    // identically.
                    for (final b in job.benefits)
                      JfPill(labelFor(benefitLabels, b), tone: Pills.green, icon: Icons.check_rounded),
                    // "Other" is not a member of the vocabulary — it is the
                    // posting's own free text, printed as itself.
                    if (job.benefitsOther != null) JfPill(job.benefitsOther!, tone: Pills.green),
                  ],
                ),
              ],

              const SizedBox(height: 14),
              Column(
                children: [
                  for (final (k, v) in <(String, String)>[
                    ('Track', labelFor(skillLevelLabels, job.skillLevel)),
                    if (job.industry != null) ('Industry', job.industry!),
                    if (job.functionalArea != null) ('Function', job.functionalArea!),
                    if (job.education != null) ('Education', job.education!),
                    ('Vacancies', '${job.vacancies}'),
                    // expires_at is when APPLICATIONS CLOSE — not the posting's
                    // own status, which is `status`. The two are different
                    // questions.
                    if (job.expiresAt != null) ('Apply by', niceDate(job.expiresAt)),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: JfFactRow(k, v),
                    ),
                ],
              ),
            ],
          ),
        ),

        similar.maybeWhen(
          data: (jobs) {
            if (jobs.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: Sp.x5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const JfSectionTitle('Similar jobs'),
                  const SizedBox(height: Sp.x3),
                  for (final s in jobs.take(4))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: JobCard(
                        job: s,
                        onTap: () => context.pushReplacement(Routes.job(s.id)),
                      ),
                    ),
                ],
              ),
            );
          },
          orElse: () => const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// The top of the posting: the employer's tile, the title and its reference,
/// the facts as pills, and what the server can vouch for — when it was
/// posted, how many have applied and looked. Nothing here is decoration
/// standing in for a fact.
class _Header extends StatelessWidget {
  const _Header({required this.job, required this.company});
  final JobOut job;
  final String company;

  @override
  Widget build(BuildContext context) {
    final verified = job.company?.isVerified ?? false;
    final industry = job.industry ?? job.company?.industry;
    final applicants = job.applicationCount;
    final views = job.viewCount;
    final pay = payLabel(
      job.minSalary,
      job.maxSalary,
      hidden: job.hideSalary,
      period: job.salaryPeriod,
      mode: job.salaryMode,
    );

    final meta = [
      if (job.postedAt != null) 'Posted ${niceDate(job.postedAt)}',
      if (applicants != null) '$applicants ${applicants == 1 ? 'applicant' : 'applicants'}',
      if (views != null) '$views ${views == 1 ? 'view' : 'views'}',
    ];

    return JfCard(
      radius: R.brLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 4,
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [C.amber500, C.cta500]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CompanyLogo(path: job.company?.logoPath, name: company, size: 52),
                const SizedBox(width: Sp.x3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            job.title,
                            style: const TextStyle(
                              fontFamily: Fonts.display,
                              fontSize: 20,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              color: C.ink900,
                            ),
                          ),
                          if (job.referenceCode != null) JfRefChip(job.referenceCode!),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: company,
                              style: const TextStyle(
                                color: C.brand500,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (industry != null) TextSpan(text: ' · $industry'),
                          ],
                        ),
                        style: const TextStyle(fontSize: 13, color: C.ink500),
                      ),
                      if (verified) ...[
                        const SizedBox(height: 6),
                        const JfPill(
                          'Verified employer',
                          tone: Pills.green,
                          icon: Icons.verified_rounded,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 5,
                  runSpacing: 5,
                  children: [
                    JfPill(experienceRangeLabel(job.minExperience, job.maxExperience)),
                    // Negotiable and hidden stay distinct; a monthly figure is
                    // never rendered in lakhs.
                    JfPill(pay, tone: Pills.green, icon: pay.startsWith('₹') ? null : Icons.currency_rupee_rounded),
                    if (job.location.isNotEmpty) JfPill(job.location),
                    for (final t in job.jobTypes) JfPill(labelFor(jobTypeLabels, t), tone: Pills.sky),
                    JfPill(labelFor(workModeLabels, job.workMode), tone: Pills.violet),
                    JfPill(labelFor(skillLevelLabels, job.skillLevel), tone: Pills.level(job.skillLevel)),
                    if (!job.isOpen)
                      const JfPill('Closed', tone: Pills.grey, icon: Icons.lock_outline_rounded),
                  ],
                ),
                if (job.hideSalary || job.isNegotiable) ...[
                  const SizedBox(height: Sp.x2),
                  Text(
                    job.hideSalary
                        ? 'This employer has chosen not to publish the salary.'
                        : 'Salary is open to discussion.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          if (meta.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: const BoxDecoration(
                color: Color(0xFFF8F9FC),
                border: Border(top: BorderSide(color: C.line)),
              ),
              child: Text(
                meta.join(' · '),
                style: const TextStyle(fontSize: 12, color: C.ink500),
              ),
            ),
        ],
      ),
    );
  }
}

/// The bookmark in the app bar: saves or un-saves the posting.
class _SaveAction extends ConsumerWidget {
  const _SaveAction({required this.job});
  final JobOut job;

  Future<void> _toggle(BuildContext context, WidgetRef ref) async {
    final auth = ref.read(authControllerProvider);
    if (auth is! SignedIn) {
      context.push(Routes.login);
      return;
    }
    try {
      await ref.read(jobsRepositoryProvider).toggleSaved(job.id);
      ref.invalidate(jobStateProvider(job.id));
      ref.invalidate(savedJobsProvider);
    } on ApiException catch (e) {
      if (context.mounted) showSnack(context, e.message, bad: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(jobStateProvider(job.id)).valueOrNull?.isSaved ?? false;
    return IconButton(
      tooltip: saved ? 'Remove from saved' : 'Save this job',
      onPressed: () => _toggle(context, ref),
      constraints: const BoxConstraints(minWidth: Touch.primary, minHeight: Touch.primary),
      icon: Icon(
        saved ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
        size: 24,
        color: saved ? C.brand500 : C.ink700,
      ),
    );
  }
}

/// Share and Apply.
class _ActionBar extends ConsumerStatefulWidget {
  const _ActionBar({required this.job});
  final JobOut job;

  @override
  ConsumerState<_ActionBar> createState() => _ActionBarState();
}

class _ActionBarState extends ConsumerState<_ActionBar> {
  bool _applying = false;

  /// Apply.
  ///
  /// **Duplicate submission is prevented by the busy flag**, and a failure is
  /// never retried automatically. A retry after a 500 could produce a second
  /// application row if the first partially succeeded, and applying twice is not
  /// something the candidate can undo — `has_applied` counts a row whatever its
  /// stage.
  Future<void> _apply() async {
    if (_applying) return;

    final auth = ref.read(authControllerProvider);
    if (auth is! SignedIn) {
      context.push(Routes.login);
      return;
    }

    // The sheet asks the employer's screening questions, takes the optional
    // note and sends the application itself, so a refused answer is shown
    // under its question with everything typed still on screen.
    setState(() => _applying = true);
    final outcome = await showApplySheet(context, job: widget.job);
    if (!mounted) return;
    setState(() => _applying = false);

    switch (outcome) {
      case null:
        return; // Backed out; nothing was sent.
      case Applied():
        ref.invalidate(jobStateProvider(widget.job.id));
        ref.invalidate(applicationsProvider);
        showSnack(context, 'Application sent.');
      case ApplyRefused(:final error):
        // A 409 here is "you have already applied" — a rule refusing, not a
        // failure to retry.
        showSnack(context, error.message, bad: true);
        if (error.kind == ApiErrorKind.conflict) {
          ref.invalidate(jobStateProvider(widget.job.id));
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(jobStateProvider(widget.job.id)).valueOrNull;
    final applied = state?.hasApplied ?? false;
    final closed = !widget.job.isOpen;

    return Container(
      decoration: const BoxDecoration(
        color: C.surface,
        border: Border(top: BorderSide(color: C.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x3, Sp.x4, Sp.x3),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!closed && !applied)
                Padding(
                  padding: const EdgeInsets.only(bottom: Sp.x2),
                  child: Row(
                    children: [
                      Icon(Icons.bolt_rounded, size: 16, color: Tones.ok.ink),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          // True to the apply flow: the saved profile and CV
                          // are what the application carries.
                          'One tap: your saved profile and CV go with it.',
                          style: TextStyle(fontSize: 12.5, color: Tones.ok.ink),
                        ),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  // Offered only for a live posting — the same rule the web's
                  // share panel and the promo-image endpoint apply: a link to a
                  // closed or paused job would 404 for whoever receives it.
                  if (widget.job.status == 'active') ...[
                    JfOutlinePill(
                      label: 'Share',
                      icon: Icons.near_me_rounded,
                      height: Touch.primary + 4,
                      onPressed: () => showShareJobSheet(context, job: widget.job),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: closed
                        ? const _Disabled(label: 'No longer accepting applications')
                        : applied
                            ? const _Disabled(
                                label: 'Applied',
                                icon: Icons.check_circle_outline_rounded,
                              )
                            : PrimaryButton(
                                label: 'Apply now',
                                busy: _applying,
                                // The CTA colour: this is the single most
                                // important action on the screen.
                                cta: true,
                                onPressed: _apply,
                              ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Disabled extends StatelessWidget {
  const _Disabled({required this.label, this.icon});
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: Touch.primary + 4,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: Sp.x3),
      decoration: BoxDecoration(
        color: C.surfaceSunk,
        borderRadius: R.brPill,
        border: Border.all(color: C.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: C.ink600),
            const SizedBox(width: Sp.x2),
          ],
          // Flexible: "No longer accepting applications" overflowed this row
          // by 196px at 390px wide.
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: C.ink600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
