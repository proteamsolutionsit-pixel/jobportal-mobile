/// Job alerts.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/enums.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/autosuggest.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/states.dart';
import '../../../data/models/models.dart';
import '../profile/profile_controller.dart';

class AlertsScreen extends ConsumerWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(alertsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Job alerts')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAlertSheet(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New alert'),
      ),
      body: alerts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) =>
            ErrorView(error: e, onRetry: () => ref.invalidate(alertsProvider)),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.notifications_active_outlined,
              title: 'No alerts yet',
              message: 'Tell us what you are looking for and we will email you '
                  'when matching jobs are posted.',
              actionLabel: 'Create an alert',
              onAction: () => _showAlertSheet(context, ref),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x4, Sp.x4, 96),
            itemCount: list.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: Sp.x3),
            itemBuilder: (context, i) {
              if (i == 0) {
                return PageHero(
                  title: 'Job alerts',
                  subtitle: 'New matching jobs, sent to you automatically.',
                  icon: Icons.notifications_active_rounded,
                  pills: [
                    // The whole list: alerts are not paged.
                    (
                      icon: Icons.bolt_rounded,
                      text: '${list.where((a) => a.isActive).length} active',
                    ),
                  ],
                );
              }
              final alert = list[i - 1];
              final tone = alert.isActive ? Tones.of(toneOf(alert.name)) : Tones.sky;
              return Container(
                padding: const EdgeInsets.all(Sp.x4),
                decoration: BoxDecoration(
                  color: C.surface,
                  borderRadius: R.brLg,
                  border: Border.all(color: C.line),
                  boxShadow: Shadows.sm,
                ),
                child: Row(
                  children: [
                    ToneBadge(
                      icon: alert.isActive
                          ? Icons.notifications_active_rounded
                          : Icons.notifications_paused_rounded,
                      tone: tone,
                      size: 38,
                    ),
                    const SizedBox(width: Sp.x3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            alert.name,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: Sp.x2),
                          Wrap(
                            spacing: Sp.x2,
                            runSpacing: Sp.x2,
                            children: [
                              if (alert.keywords != null)
                                Tag(
                                  alert.keywords!,
                                  icon: Icons.search_rounded,
                                  background: Tones.brand.wash,
                                  foreground: Tones.brand.ink,
                                ),
                              if (alert.location != null)
                                Tag(
                                  alert.location!,
                                  icon: Icons.location_on_outlined,
                                  background: Tones.sky.wash,
                                  foreground: Tones.sky.ink,
                                ),
                              if (alert.minExperience != null)
                                Tag(
                                  '${alert.minExperience}+ yrs',
                                  icon: Icons.work_history_outlined,
                                ),
                              // Rupees on the wire; the card reads it in
                              // lakhs, as the web's does.
                              if (alert.minSalary != null && alert.minSalary! > 0)
                                Tag(
                                  '₹ ${inrLakhs(alert.minSalary)}+',
                                  icon: Icons.payments_outlined,
                                  background: Tones.ok.wash,
                                  foreground: Tones.ok.ink,
                                ),
                              if (alert.workMode != null)
                                Tag(
                                  labelFor(workModeLabels, alert.workMode),
                                  icon: Icons.home_work_outlined,
                                ),
                              Tag(
                                alert.frequency == 'daily' ? 'Daily' : 'Weekly',
                                icon: Icons.schedule_rounded,
                                background: Tones.violet.wash,
                                foreground: Tones.violet.ink,
                              ),
                              if (!alert.isActive) const Tag('Paused', icon: Icons.pause_rounded),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: alert.isActive,
                      onChanged: (_) async {
                        try {
                          await ref
                              .read(seekerRepositoryProvider)
                              .toggleAlert(alert.id);
                          ref.invalidate(alertsProvider);
                        } on ApiException catch (e) {
                          if (context.mounted) {
                            showSnack(context, e.message, bad: true);
                          }
                        }
                      },
                    ),
                    IconButton(
                      tooltip: 'Delete alert',
                      onPressed: () async {
                        try {
                          await ref
                              .read(seekerRepositoryProvider)
                              .deleteAlert(alert.id);
                          ref.invalidate(alertsProvider);
                          if (context.mounted) {
                            showSnack(context, 'Alert deleted.');
                          }
                        } on ApiException catch (e) {
                          if (context.mounted) {
                            showSnack(context, e.message, bad: true);
                          }
                        }
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 20),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

Future<void> _showAlertSheet(BuildContext context, WidgetRef ref) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => const AlertSheet(),
  );
}

/// "New alert" — every field `AlertIn` takes, as on the web's Alerts page:
/// name, keywords, location, minimum experience, minimum salary (in LPA),
/// work mode and frequency. Public so a widget test can open it directly.
class AlertSheet extends ConsumerStatefulWidget {
  const AlertSheet({super.key});

  @override
  ConsumerState<AlertSheet> createState() => _AlertSheetState();
}

/// The salary box is in lakhs; `job_alerts.min_salary` is rupees.
const _lakh = 100000;

class _AlertSheetState extends ConsumerState<AlertSheet> {
  final _name = TextEditingController();
  final _keyword = TextEditingController();
  final _location = TextEditingController();
  final _experience = TextEditingController();
  final _salary = TextEditingController();

  String? _workMode;
  String _frequency = alertFrequencyValues.first;
  bool _busy = false;
  String? _error;
  Map<String, String> _fieldErrors = const {};

  @override
  void dispose() {
    _name.dispose();
    _keyword.dispose();
    _location.dispose();
    _experience.dispose();
    _salary.dispose();
    super.dispose();
  }

  /// Blank is null — **never 0**, which the search reads as "fresher roles
  /// only" for experience.
  int? get _minExperience => int.tryParse(_experience.text.trim());

  double? get _minSalary {
    final lpa = double.tryParse(_salary.text.trim());
    return lpa == null ? null : lpa * _lakh;
  }

  /// The name the reader typed, or one made from the criteria — "warehouse in
  /// Mumbai" — so a quick alert does not stall on a box nobody cares about.
  String _resolvedName() {
    final typed = _name.text.trim();
    if (typed.isNotEmpty) return typed;
    final what = _keyword.text.trim().isNotEmpty
        ? _keyword.text.trim()
        : (_workMode != null ? labelFor(workModeLabels, _workMode) : 'Jobs');
    final where = _location.text.trim();
    return where.isEmpty ? what : '$what in $where';
  }

  AlertDraft _draft() => AlertDraft(
        name: _resolvedName(),
        keywords: _keyword.text,
        location: _location.text,
        minExperience: _minExperience,
        minSalary: _minSalary,
        workMode: _workMode,
        frequency: _frequency,
      );

  Future<void> _save() async {
    final local = <String, String>{
      if (_experience.text.trim().isNotEmpty &&
          (_minExperience == null || _minExperience! > 60))
        'min_experience': 'Enter whole years, 0 to 60.',
      if (_salary.text.trim().isNotEmpty && _minSalary == null)
        'min_salary': 'Enter a figure in lakhs, such as 4.5.',
    };
    final draft = _draft();
    if (local.isNotEmpty || !draft.hasCriteria) {
      setState(() {
        _fieldErrors = local;
        _error = draft.hasCriteria
            ? null
            : 'Add at least one criterion — otherwise the alert would match '
                'every new job.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = const {};
    });

    try {
      await ref.read(seekerRepositoryProvider).createAlert(draft);
      ref.invalidate(alertsProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      showSnack(context, 'Alert created.');
    } on ApiException catch (e) {
      if (!mounted) return;
      const own = {'name', 'keywords', 'location', 'min_experience', 'min_salary'};
      setState(() {
        _fieldErrors = {
          for (final f in e.fieldErrors.entries)
            if (own.contains(f.key)) f.key: f.value,
        };
        final rest = [
          for (final f in e.fieldErrors.entries)
            if (!own.contains(f.key)) f.value,
        ];
        _error = rest.isNotEmpty
            ? rest.join('\n')
            : (_fieldErrors.isEmpty ? e.message : null);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final titleSmall = Theme.of(context).textTheme.titleSmall;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x2, Sp.x4, Sp.x4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('New job alert', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: Sp.x4),
            if (_error != null) ...[
              InlineError(_error!),
              const SizedBox(height: Sp.x4),
            ],

            TextField(
              key: const ValueKey('alert-name'),
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Alert name (optional)',
                hintText: 'PHP jobs in Pune',
                helperText: 'Left blank, we name it from what you choose below.',
                errorText: _fieldErrors['name'],
              ),
            ),
            const SizedBox(height: Sp.x4),

            Autosuggest(
              key: const ValueKey('alert-keywords'),
              controller: _keyword,
              label: 'Keywords',
              hint: 'Job title or skill',
              prefixIcon: Icons.work_outline_rounded,
              textInputAction: TextInputAction.next,
              errorText: _fieldErrors['keywords'],
              fetch: (term) => ref.read(jobsRepositoryProvider).suggestTitles(term),
            ),
            const SizedBox(height: Sp.x4),

            Autosuggest(
              key: const ValueKey('alert-location'),
              controller: _location,
              label: 'Location',
              prefixIcon: Icons.location_on_outlined,
              textInputAction: TextInputAction.next,
              errorText: _fieldErrors['location'],
              fetch: (term) =>
                  ref.read(jobsRepositoryProvider).suggestLocations(term),
            ),
            const SizedBox(height: Sp.x4),

            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('alert-min_experience'),
                    controller: _experience,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(2),
                    ],
                    decoration: InputDecoration(
                      labelText: 'Min experience',
                      suffixText: 'yrs',
                      errorText: _fieldErrors['min_experience'],
                    ),
                  ),
                ),
                const SizedBox(width: Sp.x3),
                Expanded(
                  child: TextField(
                    key: const ValueKey('alert-min_salary'),
                    controller: _salary,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    decoration: InputDecoration(
                      labelText: 'Min salary',
                      suffixText: 'LPA',
                      errorText: _fieldErrors['min_salary'],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Sp.x4),

            Text('Work mode', style: titleSmall),
            const SizedBox(height: Sp.x2),
            Wrap(
              spacing: Sp.x2,
              runSpacing: Sp.x2,
              children: [
                ChoiceChip(
                  label: const Text('Any'),
                  selected: _workMode == null,
                  onSelected: (_) => setState(() => _workMode = null),
                ),
                for (final m in workModeValues)
                  ChoiceChip(
                    label: Text(labelFor(workModeLabels, m)),
                    selected: _workMode == m,
                    onSelected: (_) => setState(() => _workMode = m),
                  ),
              ],
            ),
            const SizedBox(height: Sp.x4),

            Text('How often', style: titleSmall),
            const SizedBox(height: Sp.x2),
            Wrap(
              spacing: Sp.x2,
              children: [
                for (final f in alertFrequencyValues)
                  ChoiceChip(
                    label: Text(f == 'daily' ? 'Daily' : 'Weekly'),
                    selected: _frequency == f,
                    onSelected: (_) => setState(() => _frequency = f),
                  ),
              ],
            ),
            const SizedBox(height: Sp.x5),

            PrimaryButton(label: 'Create alert', busy: _busy, onPressed: _save),
          ],
        ),
      ),
    );
  }
}
