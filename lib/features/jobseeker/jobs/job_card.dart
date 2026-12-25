/// The job card, used on home, search, saved and the similar rail — the web's
/// `JobCard.tsx` (itself the PHP build's `partials/job_card.php`), redrawn to
/// the approved redesign.
library;

import 'package:flutter/material.dart';

import '../../../core/constants/enums.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/flood.dart';
import '../../../core/widgets/jf.dart';
import '../../../data/models/models.dart';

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
    this.applied = false,
  });

  final JobOut job;
  final VoidCallback onTap;
  final bool? saved;
  final VoidCallback? onToggleSave;

  /// A saved posting can close. The card says so rather than offering Apply.
  final bool closed;

  final Widget? trailing;

  /// The candidate already applied — the footer says so.
  final bool applied;

  @override
  Widget build(BuildContext context) {
    final company = job.company?.name ?? 'Confidential';
    // The employer's tone, hashed from the same text the web hashes, so the
    // accent bar and the initials tile agree here and on the site.
    final tone = Tones.of(toneOf(job.company?.name ?? ''));
    final skills = job.skillChips;
    final more = skills.length - _skillLimit;
    final closes = _closesSoon(job.expiresAt);

    return FloodCard(
      accent: tone.solid,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(18, 14, 14, 12),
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
                      style: const TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w700, color: C.ink900),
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
              if (onToggleSave != null) ...[
                const SizedBox(width: 8),
                _SaveBox(saved: saved == true, onTap: onToggleSave!),
              ],
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: _pills(job)),
          if (skills.isNotEmpty) ...[
            const SizedBox(height: 10),
            // Dot-separated rather than chips: at five-plus skills the chips
            // became the loudest thing on the card (the web's reasoning).
            Text(
              [...skills.take(_skillLimit), if (more > 0) '+$more more'].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, height: 1.4, color: C.ink500),
            ),
          ],
          if (closed) ...[
            const SizedBox(height: Sp.x2),
            FloodPill.tone('No longer accepting applications', FloodPill.amber, icon: Icons.lock_outline_rounded),
          ],
          const SizedBox(height: 10),
          const JfDashedDivider(),
          const SizedBox(height: 8),
          Row(
            children: [
              if (job.referenceCode != null) ...[
                Text(job.referenceCode!, style: _foot),
                if (job.postedAt != null) const Text(' · ', style: _foot),
              ],
              Expanded(
                child: Text(
                  job.postedAt == null ? '' : timeAgo(job.postedAt, fallback: ''),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _foot,
                ),
              ),
              if (applied)
                FloodPill.tone('✓ Applied', FloodPill.green)
              else if (closes != null && !closed)
                FloodPill.tone(closes, FloodPill.pink)
              else if ((job.applicationCount ?? 0) > 0)
                Text(
                  '${job.applicationCount} applicant${job.applicationCount == 1 ? '' : 's'}',
                  style: _foot,
                ),
            ],
          ),
        ],
      ),
    );
  }

  static const _foot = TextStyle(fontSize: 11.5, color: C.ink400, fontWeight: FontWeight.w600);

  /// "Closes in 3 days" inside the last week of a posting, else nothing.
  static String? _closesSoon(DateTime? expires) {
    if (expires == null) return null;
    final days = expires.difference(DateTime.now().toUtc()).inHours / 24;
    if (days < 0 || days > 7) return null;
    final d = days.ceil();
    if (d <= 1) return 'Closes today';
    return 'Closes in $d days';
  }

  /// Location (with work mode), salary and experience — the three facts people
  /// compare across cards, each in its own hue. The label carries the meaning.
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
    final place = job.location.isEmpty ? 'Location not stated' : job.location;
    // On-site is the default and, as on the web, unstated.
    final where = job.workMode == 'onsite' ? place : '$place · ${labelFor(workModeLabels, job.workMode)}';
    return [
      FloodPill.tone(where, FloodPill.blue, semanticsLabel: 'Location'),
      FloodPill.tone(pay, FloodPill.green, semanticsLabel: 'Salary'),
      FloodPill.tone(
        experienceRangeLabel(job.minExperience, job.maxExperience),
        FloodPill.amber,
        semanticsLabel: 'Experience',
      ),
      // Rendered in the order received — primary first, then the vocabulary's
      // order. Only when there is more than one: a single type is the default.
      if (job.jobTypes.length > 1)
        for (final t in job.jobTypes) FloodPill.tone(labelFor(jobTypeLabels, t), FloodPill.violet),
    ];
  }
}

class _SaveBox extends StatelessWidget {
  const _SaveBox({required this.saved, required this.onTap});
  final bool saved;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: const ValueKey('job-card-save'),
      button: true,
      label: saved ? 'Remove from saved' : 'Save this job',
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: SizedBox(
          width: Touch.primary,
          height: Touch.primary,
          child: Center(
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: saved ? const Color(0xFFFFE8F0) : Fx.sunk,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                size: 19,
                color: saved ? C.pink500 : C.ink500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
