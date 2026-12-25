/// Job search — the final design's Find jobs tab (Dec 2026,
/// docs/design/mobile-final-2026-12/source/FindJobs.dc.html).
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/enums.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/autosuggest.dart';
import '../../../core/widgets/flood.dart';
import '../../../core/widgets/states.dart';
import '../../../data/repositories/jobs_repository.dart';
import '../../../routing/router.dart';
import '../../../routing/shell.dart';
import 'filter_sheet.dart';
import 'job_card.dart';
import 'jobs_controller.dart';

class JobsScreen extends ConsumerStatefulWidget {
  const JobsScreen({super.key});

  @override
  ConsumerState<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends ConsumerState<JobsScreen> {
  final _search = TextEditingController();
  final _location = TextEditingController();
  final _scroll = ScrollController();

  /// Search as you type. Results used to change only on the keyboard's
  /// search key, so typing and tapping away searched nothing and the tab
  /// looked broken. Debounced, and only from two letters (or an empty box),
  /// so a word is not searched letter by letter — the API's LIKE path is a
  /// scan on a miss, which is exactly what a half-typed word is.
  Timer? _typing;

  void _onTyped() {
    _typing?.cancel();
    final text = _search.text.trim();
    if (text.isNotEmpty && text.length < 2) return;
    _typing = Timer(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      if ((ref.read(jobQueryProvider).q ?? '') != text) _submitSearch(text);
    });
  }

  @override
  void initState() {
    super.initState();
    final query = ref.read(jobQueryProvider);
    _search.text = query.q ?? '';
    _location.text = query.locations.length == 1 ? query.locations.first : '';
    _search.addListener(_onTyped);
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.removeListener(_onTyped);
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _search.dispose();
    _location.dispose();
    super.dispose();
  }

  /// Infinite scroll. The controller guards re-entry — this fires on every
  /// frame near the end, and one flick would otherwise issue a dozen identical
  /// requests.
  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 600) {
      ref.read(jobSearchProvider.notifier).loadMore();
    }
  }

  void _submitSearch(String value) {
    _typing?.cancel();
    ref.read(jobQueryProvider.notifier).state =
        ref.read(jobQueryProvider).copyWith(q: value.trim());
  }

  /// The Search button: the words and the place, both as typed (rule 9 — a
  /// suggestion list is not a whitelist). An empty place clears a single
  /// typed location but leaves a several-city choice from the filter sheet
  /// alone, since this one box cannot show it.
  void _searchBoth() {
    _typing?.cancel();
    final q = ref.read(jobQueryProvider);
    final place = _location.text.trim();
    ref.read(jobQueryProvider.notifier).state = q.copyWith(
      q: _search.text.trim(),
      locations: place.isNotEmpty
          ? [place]
          : (q.locations.length > 1 ? q.locations : const []),
    );
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final results = ref.watch(jobSearchProvider);
    final query = ref.watch(jobQueryProvider);
    final unread = ref.watch(unreadCountProvider).valueOrNull ?? 0;

    // The filter sheet (or a removed chip) can change the place too; keep the
    // box in step when it holds one place (it cannot show several).
    ref.listen(jobQueryProvider.select((q) => q.locations), (_, next) {
      final text = next.length == 1 ? next.first : '';
      if (_location.text != text && next.length <= 1) _location.text = text;
    });

    final head = <Widget>[
      SliverToBoxAdapter(
        child: FloodTitleBar(
          title: 'Find jobs',
          actions: [
            FloodIconBox(
              icon: Icons.auto_awesome_rounded,
              label: 'Ask the assistant',
              color: C.violet500,
              onTap: () => context.push(Routes.assistant),
            ),
            FloodIconBox(
              icon: Icons.notifications_none_rounded,
              label: 'Notifications',
              badge: unread,
              onTap: () => context.push(Routes.notifications),
            ),
          ],
        ),
      ),
      SliverToBoxAdapter(
        child: _SearchCard(
          search: Autosuggest(
            controller: _search,
            hint: 'Skills, designation or company',
            prefixIcon: Icons.search_rounded,
            fetch: (term) => ref.read(jobsRepositoryProvider).suggestTitles(term),
            // Whatever is typed searches, chosen from the list or not.
            onSubmitted: _submitSearch,
          ),
          location: Autosuggest(
            controller: _location,
            hint: 'Enter location',
            fetch: (term) => ref.read(jobsRepositoryProvider).suggestLocations(term),
            // Typed text submits as-is; a chosen suggestion submits its label.
            onSubmitted: (_) => _searchBoth(),
          ),
          onSearch: _searchBoth,
        ),
      ),
      SliverToBoxAdapter(child: _ChipRow(query: query)),
    ];

    final List<Widget> slivers = results.when(
      loading: () => [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, Fx.navClearance),
          sliver: SliverList.separated(
            itemCount: 6,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (_, _) => const JobCardSkeleton(),
          ),
        ),
      ],
      error: (e, _) => [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: const EdgeInsets.only(bottom: Fx.navClearance),
            child: ErrorView(error: e, onRetry: () => ref.invalidate(jobSearchProvider)),
          ),
        ),
      ],
      data: (page) {
        if (page.items.isEmpty) {
          return [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: Fx.navClearance),
                child: EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'No jobs matched',
                  message: query.hasFilters
                      ? 'Try removing a filter or widening the location.'
                      : 'Try a different job title or skill.',
                  actionLabel: query.hasFilters ? 'Clear filters' : null,
                  onAction: query.hasFilters
                      ? () => ref.read(jobQueryProvider.notifier).state =
                          query.copyWith(clearFilters: true)
                      : null,
                ),
              ),
            ),
          ];
        }
        return [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        // The payload's total, never items.length — and when
                        // the backend capped its count, "500+" rather than a
                        // precise-looking wrong number (rule 5).
                        '${resultCount(page.total, capped: page.totalCapped)} '
                        '${page.total == 1 && !page.totalCapped ? 'job' : 'jobs'} found',
                        style: const TextStyle(
                          fontFamily: Fonts.display,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: C.ink900,
                        ),
                      ),
                    ),
                  ),
                  _SortMenu(sort: query.sort),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            sliver: SliverList.separated(
              itemCount: page.items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                final job = page.items[i];
                return JobCard(job: job, onTap: () => context.push(Routes.job(job.id)));
              },
            ),
          ),
          SliverToBoxAdapter(
            child: Column(
              children: [
                if (page.loadingMore)
                  const Padding(
                    padding: EdgeInsets.all(Sp.x4),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      ),
                    ),
                  ),
                // Room for the floating tab bar under the last card.
                const SizedBox(height: Fx.navClearance),
              ],
            ),
          ),
        ];
      },
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: FloodBackground(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: () => ref.read(jobSearchProvider.notifier).refresh(),
            child: CustomScrollView(
              controller: _scroll,
              slivers: [...head, ...slivers],
            ),
          ),
        ),
      ),
    );
  }
}

/// The white search card: keywords, a hairline, the place with its pink pin,
/// and the gradient Search button.
class _SearchCard extends StatelessWidget {
  const _SearchCard({required this.search, required this.location, required this.onSearch});

  final Widget search;
  final Widget location;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    // Borderless fields inside the white card; the card is the border.
    final theme = Theme.of(context);
    final bare = theme.copyWith(
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        hintStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: C.ink400),
      ),
    );

    return FloodCard(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Theme(
        data: bare,
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              search,
              const Divider(height: 1, indent: 8, endIndent: 8, color: Fx.divider),
              Row(
                children: [
                  const Padding(
                    padding: EdgeInsets.only(left: 12, right: 4),
                    child: Icon(Icons.place_outlined, size: 19, color: C.pink500),
                  ),
                  Expanded(child: location),
                ],
              ),
              const SizedBox(height: 4),
              FloodButton(label: 'Search', onPressed: onSearch),
            ],
          ),
        ),
      ),
    );
  }
}

/// One horizontal row: the dark Filters chip with its mint count, every
/// active filter as a light-blue chip with ✕, then quick one-tap filters.
/// Every chip writes the same [JobQuery] the filter sheet does, so the two
/// never disagree.
class _ChipRow extends ConsumerWidget {
  const _ChipRow({required this.query});
  final JobQuery query;

  static const _posted = {1: 'Last 24 hours', 3: 'Last 3 days', 7: 'Last week', 30: 'Last month'};

  static String _lakhs(double v) => v == v.truncateToDouble() ? '${v.toInt()}' : '$v';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void set(JobQuery next) => ref.read(jobQueryProvider.notifier).state = next;
    final q = query;

    final active = <(String, VoidCallback)>[
      for (final l in q.locations)
        (l, () => set(q.copyWith(locations: q.locations.where((x) => x != l).toList()))),
      for (final m in q.workModes)
        (labelFor(workModeLabels, m), () => set(q.copyWith(workModes: q.workModes.where((x) => x != m).toList()))),
      for (final t in q.jobTypes)
        (labelFor(jobTypeLabels, t), () => set(q.copyWith(jobTypes: q.jobTypes.where((x) => x != t).toList()))),
      for (final s in q.skillLevels)
        (labelFor(skillLevelLabels, s), () => set(q.copyWith(skillLevels: q.skillLevels.where((x) => x != s).toList()))),
      for (final s in q.skills)
        (s, () => set(q.copyWith(skills: q.skills.where((x) => x != s).toList()))),
      if (q.company != null && q.company!.trim().isNotEmpty)
        (q.company!.trim(), () => set(q.copyWith(company: null))),
      if (q.companyIds.isNotEmpty)
        (
          q.companyIds.length == 1 ? '1 company' : '${q.companyIds.length} companies',
          () => set(q.copyWith(companyIds: const [])),
        ),
      if (q.expMin != null || q.expMax != null)
        (experienceRangeLabel(q.expMin, q.expMax), () => set(q.copyWith(expMin: null, expMax: null))),
      if (q.minSalary != null || q.maxSalary != null)
        (
          q.minSalary != null && q.maxSalary != null
              ? '${_lakhs(q.minSalary!)} - ${_lakhs(q.maxSalary!)} LPA'
              : q.minSalary != null
                  ? '${_lakhs(q.minSalary!)}+ LPA'
                  : 'Up to ${_lakhs(q.maxSalary!)} LPA',
          () => set(q.copyWith(minSalary: null, maxSalary: null)),
        ),
      if (q.postedWithin != null)
        (_posted[q.postedWithin] ?? 'Last ${q.postedWithin} days', () => set(q.copyWith(postedWithin: null))),
    ];

    final quick = <(String, VoidCallback)>[
      if (!q.workModes.contains('remote'))
        (labelFor(workModeLabels, 'remote'), () => set(q.copyWith(workModes: [...q.workModes, 'remote']))),
      if (!q.workModes.contains('hybrid'))
        (labelFor(workModeLabels, 'hybrid'), () => set(q.copyWith(workModes: [...q.workModes, 'hybrid']))),
      // A floor from the sheet's own salary choices (salaryFloors).
      if (q.minSalary == null && q.maxSalary == null)
        ('${salaryFloors[1]}+ LPA', () => set(q.copyWith(minSalary: salaryFloors[1].toDouble()))),
      if (q.postedWithin == null) ('Last week', () => set(q.copyWith(postedWithin: 7))),
    ];

    final count = q.filterCount;
    return SizedBox(
      height: 34 + 14 + 8,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        clipBehavior: Clip.none,
        children: [
          _Chip(
            label: 'Filters',
            semantics: count > 0 ? 'Filters, $count applied' : 'Filters',
            dark: true,
            icon: Icons.tune_rounded,
            badge: count,
            onTap: () => showJobFilterSheet(context),
          ),
          for (final (label, remove) in active)
            _Chip(label: label, semantics: 'Remove filter $label', active: true, onTap: remove),
          for (final (label, add) in quick) _Chip(label: label, semantics: 'Filter: $label', onTap: add),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.semantics,
    required this.onTap,
    this.dark = false,
    this.active = false,
    this.icon,
    this.badge = 0,
  });

  final String label;
  final String semantics;
  final VoidCallback onTap;
  final bool dark;
  final bool active;
  final IconData? icon;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final bg = dark ? C.ink900 : (active ? C.brand50 : C.surface);
    final fg = dark ? Colors.white : (active ? C.brand600 : C.ink900);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        label: semantics,
        excludeSemantics: true,
        child: Container(
          decoration: const BoxDecoration(
            borderRadius: R.brPill,
            boxShadow: [BoxShadow(color: Color(0x14273C8C), blurRadius: 10, offset: Offset(0, 3))],
          ),
          child: Material(
            color: bg,
            borderRadius: R.brPill,
            child: InkWell(
              borderRadius: R.brPill,
              onTap: onTap,
              child: Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 13),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[Icon(icon, size: 15, color: fg), const SizedBox(width: 6)],
                    Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: fg)),
                    if (active) ...[
                      const SizedBox(width: 6),
                      Icon(Icons.close_rounded, size: 14, color: fg),
                    ],
                    if (badge > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        constraints: const BoxConstraints(minWidth: 18),
                        height: 18,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: C.mint, borderRadius: BorderRadius.circular(9)),
                        child: Text(
                          '$badge',
                          textScaler: TextScaler.noScaling,
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: C.night),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Sort by", as the web's results header offers it: most recent, highest
/// salary, most applied. Changing it starts a fresh page 1, like a filter.
/// Drawn as the design's quiet "Newest first ▾".
class _SortMenu extends ConsumerWidget {
  const _SortMenu({required this.sort});
  final String? sort;

  /// The design's wording for the default order; the others keep the web's.
  static String _label(String v) => v == 'recent' ? 'Newest first' : (jobSortLabels[v] ?? v);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = sort ?? jobSortValues.first;
    return PopupMenuButton<String>(
      tooltip: 'Sort by',
      initialValue: current,
      onSelected: (v) {
        final q = ref.read(jobQueryProvider);
        ref.read(jobQueryProvider.notifier).state = q.copyWith(sort: v);
      },
      itemBuilder: (_) => [
        for (final v in jobSortValues)
          CheckedPopupMenuItem<String>(
            value: v,
            checked: v == current,
            child: Text(_label(v)),
          ),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: Touch.primary),
        padding: const EdgeInsets.only(left: 8, right: 2),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _label(current),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.ink500),
            ),
            const Icon(Icons.arrow_drop_down_rounded, size: 20, color: C.ink500),
          ],
        ),
      ),
    );
  }
}
