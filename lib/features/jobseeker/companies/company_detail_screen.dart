/// One employer, and the roles it has open — drawn in the final design's light
/// look (Dec 2026), the same header shape as the job detail.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/flood.dart';
import '../../../core/widgets/states.dart';
import '../../../data/models/models.dart';
import '../../../routing/router.dart';

class CompanyDetailScreen extends ConsumerWidget {
  const CompanyDetailScreen({super.key, required this.companyId});

  final int companyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(companyDetailProvider(companyId));

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: FloodBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                child: Row(
                  children: [
                    FloodIconBox(
                      icon: Icons.arrow_back_ios_new_rounded,
                      label: 'Back',
                      onTap: () => context.canPop() ? context.pop() : context.go(Routes.companies),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: detail.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => ErrorView(
                    error: e,
                    onRetry: () => ref.invalidate(companyDetailProvider(companyId)),
                  ),
                  data: (d) => RefreshIndicator(
                    onRefresh: () async => ref.invalidate(companyDetailProvider(companyId)),
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        14,
                        16,
                        Sp.x6 + MediaQuery.paddingOf(context).bottom,
                      ),
                      children: [
                        _Header(company: d.company),
                        if (d.company.about != null && d.company.about!.trim().isNotEmpty) ...[
                          const FloodSection(title: 'About', padding: EdgeInsets.fromLTRB(4, 24, 4, 12)),
                          FloodCard(
                            padding: const EdgeInsets.all(16),
                            // Plain Text, never markup. Employer-supplied copy
                            // is untrusted, and this is the same rule the job
                            // description and the recruiter note follow.
                            child: Text(
                              d.company.about!.trim(),
                              style: const TextStyle(fontSize: 13.5, height: 1.55, color: Color(0xFF2B3048)),
                            ),
                          ),
                        ],
                        FloodSection(
                          // The server's open_jobs where it sent one: the list
                          // may be a page, and a count of it is not the
                          // employer's total.
                          title: switch (d.company.jobCount ?? d.jobs.length) {
                            0 => 'Open roles',
                            1 => '1 open role',
                            final n => '$n open roles',
                          },
                          padding: const EdgeInsets.fromLTRB(4, 24, 4, 12),
                        ),
                        if (d.jobs.isEmpty)
                          const EmptyState(
                            icon: Icons.work_outline_rounded,
                            title: 'Nothing open right now',
                            message: 'This employer has no live postings today.',
                          )
                        else
                          ...d.jobs.map(
                            (j) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _RoleRow(job: j),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.company});

  final CompanyOut company;

  @override
  Widget build(BuildContext context) {
    final facts = <String>[
      if (company.industry != null && company.industry!.isNotEmpty) company.industry!,
      if (company.city != null && company.city!.isNotEmpty) company.city!,
      if (company.sizeBucket != null && company.sizeBucket!.isNotEmpty) '${company.sizeBucket} employees',
    ];

    return FloodCard(
      padding: EdgeInsets.zero,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 78,
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [C.violet500, Color(0xFF5B6CF9), C.brand500],
                  stops: [0, .55, 1],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 46, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 62,
                  height: 62,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(19),
                    boxShadow: const [BoxShadow(color: Color(0x33273C8C), blurRadius: 20, offset: Offset(0, 8))],
                  ),
                  child: CompanyLogo(path: company.logoPath, name: company.name, size: 50),
                ),
                const SizedBox(height: 12),
                Text(
                  company.name,
                  style: const TextStyle(
                    fontFamily: Fonts.display,
                    fontSize: 22,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    color: C.ink900,
                  ),
                ),
                if (facts.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(facts.join(' · '), style: const TextStyle(fontSize: 13.5, color: C.ink700)),
                ],
                if (company.isVerified) ...[
                  const SizedBox(height: 10),
                  FloodPill.tone('Verified employer', FloodPill.green, icon: Icons.verified_rounded),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleRow extends StatelessWidget {
  const _RoleRow({required this.job});

  final JobBriefOut job;

  @override
  Widget build(BuildContext context) {
    final tone = FloodBarRow.palette[(toneOf(job.title) - 1) % FloodBarRow.palette.length];
    return FloodCard(
      onTap: () => context.push('${Routes.jobs}/${job.id}'),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: LinearGradient(colors: tone, begin: Alignment.topLeft, end: Alignment.bottomRight),
            ),
            child: const Icon(Icons.work_outline_rounded, size: 20, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  job.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: C.ink900),
                ),
                if (job.location.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(job.location, style: const TextStyle(fontSize: 12.5, color: C.ink500)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right_rounded, size: 20, color: C.ink400),
        ],
      ),
    );
  }
}
