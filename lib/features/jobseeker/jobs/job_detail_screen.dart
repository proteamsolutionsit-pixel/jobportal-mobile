/// A single posting, and the apply flow — the final design's job detail
/// (Dec 2026, docs/design/mobile-final-2026-12/source/JobDetail.dc.html).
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
import '../applications/applications_controller.dart';
import '../authentication/auth_controller.dart';
import '../profile/profile_controller.dart';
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
      backgroundColor: Colors.transparent,
      body: FloodBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _TopRow(job: job.valueOrNull),
              Expanded(
                child: job.when(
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
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: job.maybeWhen(
        data: (j) => _ActionBar(job: j),
        orElse: () => null,
      ),
    );
  }
}

/// Saves or un-saves a posting; a signed-out reader is sent to sign in.
/// Shared by the header bookmark and the bottom bar's pink one, so the two
/// can never disagree.
Future<void> _toggleSaved(BuildContext context, WidgetRef ref, JobOut job) async {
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

bool _isSaved(WidgetRef ref, int jobId) =>
    ref.watch(jobStateProvider(jobId)).valueOrNull?.isSaved ?? false;

/// Back on the left; share and bookmark on the right once the posting loads.
class _TopRow extends ConsumerWidget {
  const _TopRow({required this.job});
  final JobOut? job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final j = job;
    final saved = j != null && _isSaved(ref, j.id);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
      child: Row(
        children: [
          FloodIconBox(
            icon: Icons.arrow_back_ios_new_rounded,
            label: 'Back',
            onTap: () => context.canPop() ? context.pop() : context.go(Routes.jobs),
          ),
          const Spacer(),
          if (j != null) ...[
            // Offered only for a live posting — the same rule the web's share
            // panel and the promo-image endpoint apply: a link to a closed or
            // paused job would 404 for whoever receives it.
            if (j.status == 'active')
              FloodIconBox(
                icon: Icons.share_outlined,
                label: 'Share this job',
                onTap: () => showShareJobSheet(context, job: j),
              ),
            FloodIconBox(
              icon: saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              label: saved ? 'Remove from saved' : 'Save this job',
              color: saved ? C.pink500 : C.ink900,
              onTap: () => _toggleSaved(context, ref, j),
            ),
          ],
        ],
      ),
    );
  }
}

class _JobBody extends ConsumerWidget {
  const _JobBody({required this.job});
  final JobOut job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final similar = ref.watch(similarJobsProvider(job.id));

    // Profile skills, only for a signed-in seeker — the profile endpoint is
    // theirs alone, and a signed-out reader sees every chip neutral.
    final signedIn = ref.watch(authControllerProvider) is SignedIn;
    final mine = signedIn
        ? ref.watch(profileProvider).valueOrNull?.skills.map((s) => s.name.trim().toLowerCase()).toSet()
        : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, Sp.x6),
      children: [
        _Header(job: job),
        const SizedBox(height: 12),
        _FactGrid(job: job),
        if (job.hideSalary || job.isNegotiable) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              job.hideSalary
                  ? 'This employer has chosen not to publish the salary.'
                  : 'Salary is open to discussion.',
              style: const TextStyle(fontSize: 12, color: C.ink500),
            ),
          ),
        ],

        if (job.skillChips.isNotEmpty) ...[
          const _Heading('Key skills'),
          FloodCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in job.skillChips)
                      _SkillChip(s, mine: mine != null && mine.contains(s.trim().toLowerCase())),
                  ],
                ),
                // The caption explains the green, so it shows only when
                // matching against the profile actually ran.
                if (mine != null && mine.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Green = already on your profile',
                    style: TextStyle(fontSize: 11.5, color: C.ink500),
                  ),
                ],
              ],
            ),
          ),
        ],

        const _Heading('About the job'),
        _AboutJob(job: job),

        if (job.benefits.isNotEmpty || job.benefitsOther != null) ...[
          const _Heading('Benefits'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              // In the vocabulary's order — jobs.benefits is a canonical CSV,
              // so two postings with the same selection read identically.
              for (final b in job.benefits) _WhiteChip(labelFor(benefitLabels, b)),
              // "Other" is not a member of the vocabulary — it is the
              // posting's own free text, printed as itself.
              if (job.benefitsOther != null) _WhiteChip(job.benefitsOther!),
            ],
          ),
        ],

        if (job.company != null) ...[
          const _Heading('About the company'),
          _AboutCompany(company: job.company!, industry: job.industry),
        ],

        const SizedBox(height: 14),
        const _SafetyStrip(),

        similar.maybeWhen(
          data: (jobs) {
            if (jobs.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Heading('Similar jobs'),
                for (final s in jobs.take(4))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: JobCard(
                      job: s,
                      onTap: () => context.pushReplacement(Routes.job(s.id)),
                    ),
                  ),
              ],
            );
          },
          orElse: () => const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return FloodSection(title: title, padding: const EdgeInsets.fromLTRB(4, 24, 4, 12));
  }
}

/// The top of the posting: the dotted violet-to-blue banner, the employer's
/// tile, the title, "Company · place · work mode", and what the server can
/// vouch for as pills. Nothing here is decoration standing in for a fact.
class _Header extends StatelessWidget {
  const _Header({required this.job});
  final JobOut job;

  @override
  Widget build(BuildContext context) {
    final company = job.company;
    final name = company?.name ?? 'Confidential';
    final applicants = job.applicationCount;
    final views = job.viewCount;
    final where = [
      if (job.location.isNotEmpty) job.location,
      labelFor(workModeLabels, job.workMode),
    ].join(' · ');

    return FloodCard(
      padding: EdgeInsets.zero,
      child: Stack(
        children: [
          const Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 78,
            child: CustomPaint(painter: _DottedBanner()),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 46, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _LogoTile(company: company, name: name),
                const SizedBox(height: 12),
                Text(
                  job.title,
                  style: const TextStyle(
                    fontFamily: Fonts.display,
                    fontSize: 22,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    color: C.ink900,
                  ),
                ),
                const SizedBox(height: 3),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (company != null)
                      Semantics(
                        button: true,
                        label: 'View $name',
                        excludeSemantics: true,
                        child: InkWell(
                          onTap: () => context.push('${Routes.companies}/${company.id}'),
                          borderRadius: R.brSm,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(
                              name,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: C.brand500,
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      Text(name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.ink700)),
                    Text(' · $where', style: const TextStyle(fontSize: 13.5, color: C.ink700)),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (job.referenceCode != null)
                      FloodPill.tone(job.referenceCode!, FloodPill.grey, semanticsLabel: 'Reference'),
                    if (job.postedAt != null)
                      FloodPill.tone('Posted ${timeAgo(job.postedAt)}', FloodPill.green),
                    // expires_at is when APPLICATIONS CLOSE — not the posting's
                    // own status, which is `status`.
                    if (job.expiresAt != null && job.isOpen)
                      FloodPill.tone('Closes ${niceDate(job.expiresAt)}', FloodPill.pink),
                    if (!job.isOpen)
                      FloodPill.tone('Closed', FloodPill.grey, icon: Icons.lock_outline_rounded),
                    if (applicants != null)
                      FloodPill.tone(
                        '$applicants ${applicants == 1 ? 'applicant' : 'applicants'}',
                        FloodPill.blue,
                      ),
                    if (views != null)
                      FloodPill.tone('$views ${views == 1 ? 'view' : 'views'}', FloodPill.grey),
                    if (company?.isVerified ?? false)
                      FloodPill.tone('Verified employer', FloodPill.green, icon: Icons.verified_rounded),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `linear-gradient(120deg, #8951FF, #5B6CF9 55%, #275DF5)` under a 14px grid
/// of faint white dots.
class _DottedBanner extends CustomPainter {
  const _DottedBanner();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [C.violet500, Color(0xFF5B6CF9), C.brand500],
          stops: [0, .55, 1],
        ).createShader(rect),
    );
    final dot = Paint()..color = const Color(0x29FFFFFF);
    for (var y = 7.0; y < size.height; y += 14) {
      for (var x = 7.0; x < size.width; x += 14) {
        canvas.drawCircle(Offset(x, y), 1, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_DottedBanner oldDelegate) => false;
}

/// The 62px white tile: the employer's logo, or its initials in the hero
/// gradient.
class _LogoTile extends StatelessWidget {
  const _LogoTile({required this.company, required this.name});
  final CompanyOut? company;
  final String name;

  @override
  Widget build(BuildContext context) {
    final logo = company?.logoPath;
    return Container(
      width: 62,
      height: 62,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        boxShadow: const [BoxShadow(color: Color(0x33273C8C), blurRadius: 20, offset: Offset(0, 8))],
      ),
      child: logo != null && logo.isNotEmpty
          ? CompanyLogo(path: logo, name: name, size: 50)
          : ExcludeSemantics(
              child: ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (r) => Fx.hero.createShader(r),
                child: Text(
                  FloodInitials.initialsOf(name),
                  style: const TextStyle(
                    fontFamily: Fonts.display,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
    );
  }
}

/// Six pastel facts in a three-column grid — only those the posting states.
class _FactGrid extends StatelessWidget {
  const _FactGrid({required this.job});
  final JobOut job;

  @override
  Widget build(BuildContext context) {
    // Negotiable and hidden stay distinct; a monthly figure is never rendered
    // in lakhs. hide_salary has already blanked the figures on the server.
    final pay = payLabel(
      job.minSalary,
      job.maxSalary,
      hidden: job.hideSalary,
      period: job.salaryPeriod,
      mode: job.salaryMode,
    );
    final types = job.jobTypes.map((t) => labelFor(jobTypeLabels, t)).join(', ');
    final facts = <FloodFactTile>[
      FloodFactTile(label: 'Salary', value: pay, tone: FloodPill.green),
      FloodFactTile(
        label: 'Experience',
        value: experienceRangeLabel(job.minExperience, job.maxExperience),
        tone: FloodPill.blue,
      ),
      if (types.isNotEmpty) FloodFactTile(label: 'Job type', value: types, tone: FloodPill.amber),
      FloodFactTile(label: 'Work mode', value: labelFor(workModeLabels, job.workMode), tone: FloodPill.teal),
      if (job.vacancies > 0) FloodFactTile(label: 'Vacancies', value: '${job.vacancies}', tone: FloodPill.violet),
      if (job.education != null && job.education!.trim().isNotEmpty)
        FloodFactTile(label: 'Education', value: job.education!, tone: FloodPill.pink),
    ];

    final rows = <Widget>[];
    for (var i = 0; i < facts.length; i += 3) {
      final row = facts.sublist(i, (i + 3).clamp(0, facts.length));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var k = 0; k < 3; k++) ...[
                if (k > 0) const SizedBox(width: 8),
                Expanded(child: k < row.length ? row[k] : const SizedBox.shrink()),
              ],
            ],
          ),
        ),
      );
    }
    return Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          rows[i],
        ],
      ],
    );
  }
}

class _SkillChip extends StatelessWidget {
  const _SkillChip(this.name, {required this.mine});
  final String name;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final tone = mine ? FloodPill.green : FloodPill.grey;
    return Semantics(
      label: mine ? '$name, on your profile' : name,
      excludeSemantics: true,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: tone.bg, borderRadius: R.brPill),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (mine) ...[
              Icon(Icons.check_rounded, size: 14, color: tone.fg),
              const SizedBox(width: 5),
            ],
            Text(name, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: tone.fg)),
          ],
        ),
      ),
    );
  }
}

class _WhiteChip extends StatelessWidget {
  const _WhiteChip(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: R.brPill,
        boxShadow: [BoxShadow(color: Color(0x14273C8C), blurRadius: 10, offset: Offset(0, 3))],
      ),
      child: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.ink900)),
    );
  }
}

/// Description, responsibilities and requirements, folded after a few lines
/// with "Read full description". Plain Text, never markup: employer-supplied
/// copy is untrusted.
class _AboutJob extends StatefulWidget {
  const _AboutJob({required this.job});
  final JobOut job;

  @override
  State<_AboutJob> createState() => _AboutJobState();
}

class _AboutJobState extends State<_AboutJob> {
  bool _open = false;

  static const _body = TextStyle(fontSize: 13.5, height: 1.55, color: Color(0xFF2B3048));
  static const _sub = TextStyle(
    fontFamily: Fonts.display,
    fontSize: 14,
    fontWeight: FontWeight.w800,
    color: C.ink900,
  );

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    final details = <(String, String)>[
      ('Track', labelFor(skillLevelLabels, job.skillLevel)),
      if (job.industry != null) ('Industry', job.industry!),
      if (job.functionalArea != null) ('Function', job.functionalArea!),
    ];
    final long = job.description.length > 320 ||
        job.responsibilities != null ||
        job.requirements != null;
    final open = _open || !long;

    return FloodCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            job.description,
            style: _body,
            maxLines: open ? null : 5,
            overflow: open ? null : TextOverflow.ellipsis,
          ),
          if (open) ...[
            if (job.responsibilities != null) ...[
              const SizedBox(height: 12),
              const Text('Responsibilities', style: _sub),
              const SizedBox(height: 6),
              Text(job.responsibilities!, style: _body),
            ],
            if (job.requirements != null) ...[
              const SizedBox(height: 12),
              const Text('Requirements', style: _sub),
              const SizedBox(height: 6),
              Text(job.requirements!, style: _body),
            ],
            const SizedBox(height: 12),
            for (final (k, v) in details)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '$k: ', style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink900)),
                      TextSpan(text: v),
                    ],
                  ),
                  style: const TextStyle(fontSize: 12.5, color: C.ink700),
                ),
              ),
          ],
          if (long)
            TextButton(
              onPressed: () => setState(() => _open = !_open),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, Touch.min),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: C.brand500,
                textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              child: Text(_open ? 'Show less' : 'Read full description'),
            ),
        ],
      ),
    );
  }
}

class _AboutCompany extends StatelessWidget {
  const _AboutCompany({required this.company, required this.industry});
  final CompanyOut company;
  final String? industry;

  @override
  Widget build(BuildContext context) {
    final count = company.jobCount;
    final line = [
      ?(company.industry ?? industry),
      if (count != null && count > 0) '$count open ${count == 1 ? 'job' : 'jobs'}',
    ].join(' · ');
    void open() => context.push('${Routes.companies}/${company.id}');

    return FloodCard(
      onTap: open,
      child: Row(
        children: [
          CompanyLogo(path: company.logoPath, name: company.name, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  company.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.ink900),
                ),
                if (line.isNotEmpty)
                  Text(line, style: const TextStyle(fontSize: 12.5, color: C.ink500)),
              ],
            ),
          ),
          TextButton(
            onPressed: open,
            style: TextButton.styleFrom(
              minimumSize: const Size(Touch.primary, Touch.min),
              foregroundColor: C.brand500,
              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            child: const Text('View'),
          ),
        ],
      ),
    );
  }
}

/// The scam warning. There is no report-a-job flow in this app yet, so
/// "report this job" is the design's wording only, not a link to nothing.
class _SafetyStrip extends StatelessWidget {
  const _SafetyStrip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: const Color(0xFFFFF1ED), borderRadius: BorderRadius.circular(16)),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, size: 18, color: C.bad600),
          SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: 'Never pay anyone to get a job.', style: TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: ' If someone asks you for money, report this job.'),
                ],
              ),
              style: TextStyle(fontSize: 12.5, height: 1.45, color: Color(0xFF8A2A12)),
            ),
          ),
        ],
      ),
    );
  }
}

/// The sticky bottom panel: the pink bookmark and Apply.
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
    final saved = state?.isSaved ?? false;
    final closed = !widget.job.isOpen;

    return Container(
      decoration: const BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [BoxShadow(color: Color(0x140B1430), blurRadius: 30, offset: Offset(0, -10))],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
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
                  Semantics(
                    button: true,
                    label: saved ? 'Remove from saved' : 'Save this job',
                    excludeSemantics: true,
                    child: Material(
                      color: const Color(0xFFFFE8F0),
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _toggleSaved(context, ref, widget.job),
                        child: SizedBox(
                          width: 52,
                          height: 52,
                          child: Icon(
                            saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                            size: 22,
                            color: C.pink500,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: closed
                        ? const _Disabled(label: 'No longer accepting applications')
                        : applied
                            ? const _Disabled(
                                label: 'Applied',
                                icon: Icons.check_circle_outline_rounded,
                              )
                            : FloodButton(
                                label: 'Apply now',
                                trailingArrow: true,
                                height: 52,
                                fontSize: 16,
                                loading: _applying,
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
      height: 52,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: Sp.x3),
      decoration: BoxDecoration(
        color: Fx.sunk,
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
