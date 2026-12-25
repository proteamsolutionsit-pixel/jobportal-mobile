/// The company directory.
///
/// Public: a signed-out reader can browse employers, the same as they can
/// browse jobs. Mirrors the web application's Companies page, drawn in the
/// final design's light look (Dec 2026) to match Find jobs.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/flood.dart';
import '../../../core/widgets/states.dart';
import '../../../data/models/models.dart';
import '../../../routing/router.dart';

class CompaniesScreen extends ConsumerStatefulWidget {
  const CompaniesScreen({super.key});

  @override
  ConsumerState<CompaniesScreen> createState() => _CompaniesScreenState();
}

class _CompaniesScreenState extends ConsumerState<CompaniesScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  /// Debounced, because the provider is keyed by the query string: without it
  /// every keystroke starts a request and keeps its own cache entry.
  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final directory = ref.watch(companyDirectoryProvider(_query));
    final theme = Theme.of(context);
    final bare = theme.copyWith(
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
      ),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: FloodBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              FloodTitleBar(
                title: 'Companies',
                leading: Navigator.of(context).canPop()
                    ? FloodIconBox(
                        icon: Icons.arrow_back_ios_new_rounded,
                        label: 'Back',
                        onTap: () => context.pop(),
                      )
                    : null,
              ),
              FloodCard(
                margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Theme(
                  data: bare,
                  child: TextField(
                    controller: _search,
                    onChanged: _onChanged,
                    textInputAction: TextInputAction.search,
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                    decoration: InputDecoration(
                      hintText: 'Search employers',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20, color: C.ink500),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear',
                              icon: const Icon(Icons.close_rounded, size: 20),
                              onPressed: () {
                                _search.clear();
                                _onChanged('');
                                setState(() {});
                              },
                            ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: directory.when(
                  loading: () => ListView.builder(
                    padding: const EdgeInsets.all(Sp.x4),
                    itemCount: 6,
                    itemBuilder: (_, _) => const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: JobCardSkeleton(),
                    ),
                  ),
                  error: (e, _) => ErrorView(
                    error: e,
                    onRetry: () => ref.invalidate(companyDirectoryProvider(_query)),
                  ),
                  data: (page) {
                    if (page.items.isEmpty) {
                      return EmptyState(
                        icon: Icons.domain_outlined,
                        title: _query.isEmpty
                            ? 'No companies yet'
                            : 'No employers match “$_query”',
                        message: _query.isEmpty
                            ? 'Employers appear here once they post a role.'
                            : 'Try a shorter or differently spelled name.',
                      );
                    }
                    return RefreshIndicator(
                      onRefresh: () async =>
                          ref.invalidate(companyDirectoryProvider(_query)),
                      child: ListView.separated(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          10,
                          16,
                          Sp.x6 + MediaQuery.paddingOf(context).bottom,
                        ),
                        // +1 for the count header.
                        itemCount: page.items.length + 1,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, i) {
                          if (i == 0) {
                            return Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Semantics(
                                header: true,
                                child: Text(
                                  // The server's `total`, never items.length —
                                  // the list is one page.
                                  page.total == 1 ? '1 company hiring' : '${page.total} companies hiring',
                                  style: const TextStyle(
                                    fontFamily: Fonts.display,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: C.ink900,
                                  ),
                                ),
                              ),
                            );
                          }
                          return _CompanyCard(company: page.items[i - 1]);
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompanyCard extends StatelessWidget {
  const _CompanyCard({required this.company});

  final CompanyOut company;

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      if (company.industry != null && company.industry!.isNotEmpty) company.industry!,
      if (company.city != null && company.city!.isNotEmpty) company.city!,
    ].join(' · ');

    return FloodCard(
      onTap: () => context.push('${Routes.companies}/${company.id}'),
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
      child: Row(
        children: [
          CompanyLogo(path: company.logoPath, name: company.name, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        company.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.ink900),
                      ),
                    ),
                    if (company.isVerified) ...[
                      const SizedBox(width: 4),
                      const Icon(Icons.verified_rounded, size: 16, color: C.ok500, semanticLabel: 'Verified'),
                    ],
                  ],
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: C.ink500),
                  ),
                ],
                if (company.jobCount != null && company.jobCount! > 0) ...[
                  const SizedBox(height: 8),
                  FloodPill.tone(
                    company.jobCount == 1 ? '1 open role' : '${company.jobCount} open roles',
                    FloodPill.green,
                    icon: Icons.work_rounded,
                  ),
                ],
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, size: 20, color: C.ink400),
        ],
      ),
    );
  }
}
