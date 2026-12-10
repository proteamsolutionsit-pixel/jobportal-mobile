/// Saved jobs, a page at a time.
///
/// This read one page of fifty and stopped, so a seeker with more saved jobs
/// than that could never reach the rest. It now pages like the Applications
/// list, and the count is the payload's `total` — never `items.length`, which
/// is only what has been loaded so far (rule 5).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../data/models/models.dart';

class SavedPage {
  const SavedPage({
    required this.items,
    required this.total,
    required this.page,
    required this.hasMore,
    this.loadingMore = false,
  });

  final List<SavedJobOut> items;

  /// From the payload, never `items.length`.
  final int total;

  final int page;
  final bool hasMore;
  final bool loadingMore;

  SavedPage copyWith({
    List<SavedJobOut>? items,
    int? page,
    bool? hasMore,
    bool? loadingMore,
  }) =>
      SavedPage(
        items: items ?? this.items,
        total: total,
        page: page ?? this.page,
        hasMore: hasMore ?? this.hasMore,
        loadingMore: loadingMore ?? this.loadingMore,
      );
}

class SavedJobsController extends AutoDisposeAsyncNotifier<SavedPage> {
  static const perPage = 20;

  @override
  Future<SavedPage> build() async {
    final result =
        await ref.watch(seekerRepositoryProvider).saved(page: 1, perPage: perPage);
    return SavedPage(
      items: result.items,
      total: result.total,
      page: 1,
      hasMore: result.hasMore,
    );
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (current == null || !current.hasMore || current.loadingMore) return;

    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final next = await ref
          .read(seekerRepositoryProvider)
          .saved(page: current.page + 1, perPage: perPage);
      state = AsyncData(current.copyWith(
        items: [...current.items, ...next.items],
        page: current.page + 1,
        hasMore: next.hasMore,
        loadingMore: false,
      ));
    } catch (_) {
      // The rows already shown stay; scrolling again retries.
      state = AsyncData(current.copyWith(loadingMore: false));
    }
  }
}

final savedJobsProvider =
    AsyncNotifierProvider.autoDispose<SavedJobsController, SavedPage>(
  SavedJobsController.new,
);
