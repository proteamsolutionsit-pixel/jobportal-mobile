/// Saved jobs.
///
/// A saved posting can close while it sits here, which is why `SavedJobOut`
/// carries `is_open` separately from the job. The card says so rather than
/// offering an Apply that would be refused.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/states.dart';
import '../../../routing/router.dart';
import '../../../routing/shell.dart';
import '../jobs/job_card.dart';
import '../jobs/jobs_controller.dart';
import 'saved_controller.dart';

class SavedJobsScreen extends ConsumerStatefulWidget {
  const SavedJobsScreen({super.key});

  @override
  ConsumerState<SavedJobsScreen> createState() => _SavedJobsScreenState();
}

class _SavedJobsScreenState extends ConsumerState<SavedJobsScreen> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    // The next page is asked for before the reader reaches the bottom, as on
    // the Applications list.
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 500) {
        ref.read(savedJobsProvider.notifier).loadMore();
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
    final saved = ref.watch(savedJobsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const BrandTitle('Saved jobs'),
        actions: const [NotificationBell(), SizedBox(width: Sp.x1)],
      ),
      body: saved.when(
        loading: () => ListView.separated(
          padding: const EdgeInsets.all(Sp.x4),
          itemCount: 4,
          separatorBuilder: (_, _) => const SizedBox(height: Sp.x3),
          itemBuilder: (_, _) => const JobCardSkeleton(),
        ),
        error: (e, _) =>
            ErrorView(error: e, onRetry: () => ref.invalidate(savedJobsProvider)),
        data: (list) {
          if (list.items.isEmpty) {
            return EmptyState(
              icon: Icons.bookmark_outline_rounded,
              title: 'Nothing saved yet',
              message: 'Tap the bookmark on any job to keep it here for later.',
              actionLabel: 'Browse jobs',
              onAction: () => context.go(Routes.jobs),
            );
          }

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(savedJobsProvider),
            child: ListView.separated(
              controller: _scroll,
              padding: const EdgeInsets.all(Sp.x4),
              itemCount: list.items.length + 2,
              separatorBuilder: (_, _) => const SizedBox(height: Sp.x3),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return PageHero(
                    title: 'Saved for later',
                    subtitle: 'Jobs you bookmarked. Apply before they close.',
                    icon: Icons.bookmarks_rounded,
                    pills: [
                      // The server's total (rule 5), never items.length —
                      // that is only the pages loaded so far.
                      (
                        icon: Icons.bookmark_rounded,
                        text: '${list.total} saved',
                      ),
                    ],
                  );
                }
                if (i == list.items.length + 1) {
                  return list.loadingMore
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
                final entry = list.items[i - 1];
                return JobCard(
                  job: entry.job,
                  saved: true,
                  closed: !entry.isOpen,
                  onTap: () => context.push(Routes.job(entry.job.id)),
                  onToggleSave: () async {
                    try {
                      await ref
                          .read(jobsRepositoryProvider)
                          .toggleSaved(entry.job.id);
                      ref.invalidate(savedJobsProvider);
                      ref.invalidate(jobStateProvider(entry.job.id));
                      if (context.mounted) {
                        showSnack(context, 'Removed from saved.');
                      }
                    } on ApiException catch (e) {
                      if (context.mounted) showSnack(context, e.message, bad: true);
                    }
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }
}
