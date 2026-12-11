/// Job search.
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
import '../../../core/widgets/jf.dart';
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

    // The filter sheet can change the place too; keep the box in step when
    // it holds one place (it cannot show several).
    ref.listen(jobQueryProvider.select((q) => q.locations), (_, next) {
      final text = next.length == 1 ? next.first : '';
      if (_location.text != text && next.length <= 1) _location.text = text;
    });

    final page = results.valueOrNull;

    final band = _SearchBand(
      search: Autosuggest(
        controller: _search,
        hint: 'Skills, designation or company',
        prefixIcon: Icons.search_rounded,
        fetch: (term) => ref.read(jobsRepositoryProvider).suggestTitles(term),
        // Whatever is typed searches, chosen from the list or not.
        onSubmitted: _submitSearch,
      ),
      location: TextField(
        controller: _location,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _searchBoth(),
        decoration: const InputDecoration(
          hintText: 'Enter location',
          prefixIcon: Icon(Icons.place_outlined, size: 19, color: C.ink500),
        ),
      ),
      onSearch: _searchBoth,
      // The payload's total, never items.length — and when the backend capped
      // its count, "500+" rather than a precise-looking wrong number.
      total: page == null ? null : resultCount(page.total, capped: page.totalCapped),
      chips: _WorkModeChips(selected: query.workModes),
    );

    final List<Widget> slivers = results.when(
      loading: () => [
        SliverPadding(
          padding: const EdgeInsets.all(Sp.x4),
          sliver: SliverList.separated(
            itemCount: 6,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, _) => const JobCardSkeleton(),
          ),
        ),
      ],
      error: (e, _) => [
        SliverFillRemaining(
          hasScrollBody: false,
          child: ErrorView(error: e, onRetry: () => ref.invalidate(jobSearchProvider)),
        ),
      ],
      data: (page) {
        if (page.items.isEmpty) {
          return [
            SliverFillRemaining(
              hasScrollBody: false,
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
          ];
        }
        return [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x3, Sp.x4, 10),
              child: _ResultsHeader(page: page, sort: query.sort, filters: query.filterCount),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: Sp.x4),
            sliver: SliverList.separated(
              itemCount: page.items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final job = page.items[i];
                return JobCard(job: job, onTap: () => context.push(Routes.job(job.id)));
              },
            ),
          ),
          SliverToBoxAdapter(
            child: page.loadingMore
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
                // Room for the floating Ask pill under the last card.
                : const SizedBox(height: 88),
          ),
        ];
      },
    );

    return Scaffold(
      appBar: const MainTopBar(),
      floatingActionButton: JfAskButton(onPressed: () => context.push(Routes.assistant)),
      body: RefreshIndicator(
        onRefresh: () => ref.read(jobSearchProvider.notifier).refresh(),
        child: CustomScrollView(
          controller: _scroll,
          slivers: [SliverToBoxAdapter(child: band), ...slivers],
        ),
      ),
    );
  }
}

/// The search band: the web hero's headline with "role" in mint, the live
/// count, the white search card and the one-tap work-mode chips.
class _SearchBand extends StatelessWidget {
  const _SearchBand({
    required this.search,
    required this.location,
    required this.onSearch,
    required this.total,
    required this.chips,
  });

  final Widget search;
  final Widget location;
  final VoidCallback onSearch;

  /// Null until the first page answers.
  final String? total;
  final Widget chips;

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
        contentPadding: const EdgeInsets.symmetric(vertical: 13),
      ),
    );
    final soft = Colors.white.withValues(alpha: 0.9);

    return JfGradientCard(
      radius: BorderRadius.zero,
      gradient: Gradients.band2,
      padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x4, Sp.x4, Sp.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const JfHeadline(lead: 'Search every open ', highlight: 'role'),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(
              children: [
                if (total != null) ...[
                  TextSpan(
                    text: total,
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                  const TextSpan(text: ' openings live right now'),
                ] else
                  const TextSpan(text: 'Openings live right now'),
                const TextSpan(text: ' · updated continuously'),
              ],
            ),
            style: TextStyle(fontSize: 13, height: 1.35, color: soft),
          ),
          const SizedBox(height: Sp.x3),
          Container(
            decoration: BoxDecoration(
              color: C.surface,
              borderRadius: R.brXl,
              boxShadow: const [
                BoxShadow(color: Color(0x40070D1F), blurRadius: 26),
              ],
            ),
            child: Theme(
              data: bare,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 2, right: 6),
                    child: search,
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 0, 6, 0),
                    child: Row(
                      children: [
                        Expanded(child: location),
                        FilledButton(
                          onPressed: onSearch,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(64, 38),
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                          ),
                          child: const Text('Search'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Sp.x3),
          chips,
        ],
      ),
    );
  }
}

/// "Showing 1–20 of 137 jobs", then sort and filters.
class _ResultsHeader extends StatelessWidget {
  const _ResultsHeader({required this.page, required this.sort, required this.filters});

  final JobsPage page;
  final String? sort;
  final int filters;

  @override
  Widget build(BuildContext context) {
    const strong = TextStyle(fontWeight: FontWeight.w700, color: C.ink900);
    // A Wrap, not a Row: on a narrow phone (or at a large text size) the
    // controls drop under the count rather than overflowing it.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Sp.x2,
      runSpacing: Sp.x2,
      children: [
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Showing '),
              // How many are on screen is a range, not a total; the total is
              // the payload's (rule 5).
              TextSpan(text: '1–${page.items.length}', style: strong),
              const TextSpan(text: ' of '),
              TextSpan(
                text: resultCount(page.total, capped: page.totalCapped),
                style: strong,
              ),
              TextSpan(text: page.total == 1 ? ' job' : ' jobs'),
            ],
          ),
          style: const TextStyle(fontSize: 13, color: C.ink700),
        ),
        // A Wrap too: "Highest salary" beside "Filters · 4" is wider than a
        // 390px phone's row.
        Wrap(
          spacing: Sp.x2,
          runSpacing: Sp.x2,
          children: [
            _SortMenu(sort: sort),
            _FilterButton(count: filters),
          ],
        ),
      ],
    );
  }
}

/// One-tap work-mode filter: the most common narrowing, kept out of the
/// sheet. It writes the same `work_modes` the filter sheet does, so the two
/// never disagree. Frosted pills on the band, as the web hero's are.
class _WorkModeChips extends ConsumerWidget {
  const _WorkModeChips({required this.selected});
  final List<String> selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void pick(List<String> modes) {
      final q = ref.read(jobQueryProvider);
      ref.read(jobQueryProvider.notifier).state = q.copyWith(workModes: modes);
    }

    Widget chip(String label, List<String> modes) {
      final on = modes.isEmpty
          ? selected.isEmpty
          : selected.length == 1 && selected.first == modes.first;
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Semantics(
          selected: on,
          button: true,
          child: Material(
            color: on ? Colors.white : Colors.white.withValues(alpha: 0.14),
            borderRadius: R.brPill,
            child: InkWell(
              borderRadius: R.brPill,
              onTap: () => pick(modes),
              child: Container(
                constraints: const BoxConstraints(minHeight: Touch.min),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: R.brPill,
                  border: Border.all(color: Colors.white.withValues(alpha: on ? 1 : 0.28)),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: on ? C.brand600 : Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: Touch.min,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                'WORK MODE',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
            ),
          ),
          chip('All jobs', const []),
          chip(labelFor(workModeLabels, 'remote'), const ['remote']),
          chip(labelFor(workModeLabels, 'hybrid'), const ['hybrid']),
          chip(labelFor(workModeLabels, 'onsite'), const ['onsite']),
        ],
      ),
    );
  }
}

/// "Sort by", as the web's results header offers it: most recent, highest
/// salary, most applied. Changing it starts a fresh page 1, like a filter.
class _SortMenu extends ConsumerWidget {
  const _SortMenu({required this.sort});
  final String? sort;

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
            child: Text(jobSortLabels[v]!),
          ),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: Touch.min + 2),
        padding: const EdgeInsets.only(left: 10, right: 6),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: R.brMd,
          border: Border.all(color: C.field),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              jobSortLabels[current] ?? jobSortLabels.values.first,
              style: const TextStyle(fontSize: 12.5, color: C.ink900),
            ),
            const Icon(Icons.arrow_drop_down_rounded, size: 20, color: C.ink700),
          ],
        ),
      ),
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: count > 0 ? 'Filters, $count applied' : 'Filters',
      button: true,
      excludeSemantics: true,
      child: Material(
        color: C.brand50,
        borderRadius: R.brMd,
        child: InkWell(
          onTap: () => showJobFilterSheet(context),
          borderRadius: R.brMd,
          child: Container(
            constraints: const BoxConstraints(minHeight: Touch.min + 2),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              borderRadius: R.brMd,
              border: Border.all(color: C.brand500),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.tune_rounded, size: 15, color: C.brand600),
                const SizedBox(width: 5),
                Text(
                  count > 0 ? 'Filters · $count' : 'Filters',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: C.brand600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
