/// The job card, used on home, search, saved and the similar rail — the web's
/// `JobCard.tsx` (itself the PHP build's `partials/job_card.php`), redrawn to
/// the approved redesign.
library;

import 'package:flutter/material.dart';

import '../../../core/constants/enums.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/jf.dart';
import '../../../data/models/models.dart';
import 'share_job.dart';

/// How many skills a card lists before "+N more" — the web card's limit.
const _skillLimit = 5;

class JobCard extends StatelessWidget {
  const JobCard({
    super.key,
    required this.job,
    required this.onTap,
    this.saved,
    this.onToggleSave,
    this.closed = false,
    this.trailing,
  });

  final JobOut job;
  final VoidCallback onTap;
  final bool? saved;
  final VoidCallback? onToggleSave;

  /// A saved posting can close. The card says so rather than offering Apply.
  final bool closed;

  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final company = job.company?.name ?? 'Confidential';
    // The employer's tone, hashed from the same text the web hashes
    // (`toneOf(job.company_name ?? '')` in JobCard.tsx), so the accent bar and
    // the initials tile agree here and on the site.
    final tone = Tones.of(toneOf(job.company?.name ?? ''));
    final skills = job.skillChips;
    final more = skills.length - _skillLimit;
    final summary = excerpt(job.description, chars: 165);

    return JfCard(
      radius: R.brLg,
      edge: tone.solid,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(Sp.x4, 14, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: Fonts.display,
                        fontSize: 16,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: C.ink900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    // The reference sits BELOW the title, small and muted, as
                    // on the web: it is what somebody quotes once they have
                    // decided to ask about a posting, not what they scan for.
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          company,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, color: C.ink700),
                        ),
                        if (job.referenceCode != null) JfRefChip(job.referenceCode!),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Logo on the right, as the reference boards and the web card
              // have it: the title owns the left edge because it is what you
              // scan.
              CompanyLogo(path: job.company?.logoPath, name: company, size: 42),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: _pills(job),
          ),
          if (summary.isNotEmpty) ...[
            const SizedBox(height: Sp.x2),
            Text(
              summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, height: 1.45, color: C.ink700),
            ),
          ],
          if (skills.isNotEmpty) ...[
            const SizedBox(height: 6),
            // Dot-separated rather than chips: at five-plus skills the chips
            // became the loudest thing on the card (the web's reasoning).
            Text(
              [
                ...skills.take(_skillLimit),
                if (more > 0) '+$more more',
              ].join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, height: 1.4, color: C.ink500),
            ),
          ],
          if (closed) ...[
            const SizedBox(height: Sp.x2),
            const Tag(
              'No longer accepting applications',
              icon: Icons.lock_outline_rounded,
              background: C.warn50,
              foreground: C.warn600,
            ),
          ],
          const SizedBox(height: 10),
          const JfDashedDivider(),
          Row(
            children: [
              Expanded(
                child: Text(
                  job.postedAt == null ? '' : niceDate(job.postedAt),
                  style: const TextStyle(fontSize: 12, color: C.ink500),
                ),
              ),
              // Offered only for a live posting — the same rule the web's
              // share panel applies: a link to a closed job would 404.
              if (job.isOpen && !closed) _Share(job: job),
              if (onToggleSave != null)
                IconButton(
                  tooltip: saved == true ? 'Remove from saved' : 'Save this job',
                  constraints: const BoxConstraints(
                    minWidth: Touch.primary,
                    minHeight: Touch.primary,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: onToggleSave,
                  icon: Icon(
                    saved == true ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
                    size: 21,
                    color: saved == true ? C.brand600 : C.ink400,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// The facts people compare across cards, each in its own hue — the web's
  /// `.jmeta--*` pills. The label always carries the meaning.
  static List<Widget> _pills(JobOut job) {
    // hide_salary is informational — the figures are already blank. payLabel
    // keeps "Negotiable" and "Not disclosed" distinct, and never renders a
    // monthly figure in lakhs.
    final pay = payLabel(
      job.minSalary,
      job.maxSalary,
      hidden: job.hideSalary,
      period: job.salaryPeriod,
      mode: job.salaryMode,
    );
    return [
      JfPill(
        experienceRangeLabel(job.minExperience, job.maxExperience),
        semanticsLabel: 'Experience',
      ),
      JfPill(
        pay,
        tone: Pills.green,
        icon: pay.startsWith('₹') ? null : Icons.currency_rupee_rounded,
        semanticsLabel: 'Salary',
      ),
      JfPill(
        job.location.isEmpty ? 'Location not stated' : job.location,
        semanticsLabel: 'Location',
      ),
      // work_mode: 'field' renders as "On the Road / Field Work", which is what
      // people call it. On-site is the default and, as on the web, unstated.
      if (job.workMode != 'onsite')
        JfPill(labelFor(workModeLabels, job.workMode), tone: Pills.violet),
      JfPill(labelFor(skillLevelLabels, job.skillLevel), tone: Pills.level(job.skillLevel)),
      // Rendered in the order received — primary first, then the vocabulary's
      // order. Re-sorting would make two reads of the same posting disagree.
      if (job.jobTypes.length > 1)
        for (final t in job.jobTypes) JfPill(labelFor(jobTypeLabels, t), tone: Pills.sky),
    ];
  }
}

class _Share extends StatelessWidget {
  const _Share({required this.job});
  final JobOut job;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Share this job',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => showShareJobSheet(context, job: job),
        borderRadius: R.brPill,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Touch.primary, minWidth: Touch.primary),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.near_me_rounded, size: 14, color: C.ink500),
                SizedBox(width: 4),
                Text('Share', style: TextStyle(fontSize: 12, color: C.ink500)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
