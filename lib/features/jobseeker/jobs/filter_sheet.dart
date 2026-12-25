/// The filter sheet.
///
/// **Only the plural filter parameters are sent.** `GET /api/jobs` declares both
/// `location` and `locations[]`, `work_mode` and `work_modes[]`, and so on; the
/// plurals are the newer multi-select forms. Sending both families in one
/// request is untested and the precedence is undocumented — MOB-B-002 asks the
/// backend to state it. Until then this sends exactly one family.
///
/// The groups mirror the web's search rail: location, role level, work mode,
/// job type, experience, salary (min **and** max, in lakhs), company, skills
/// and freshness. Counts beside an option come from `GET /api/jobs/facets`
/// under the filters already applied — each group counted with its own filter
/// lifted, so the number beside an option is what ticking it would give.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/enums.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/autosuggest.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/flood.dart';
import '../../../data/repositories/jobs_repository.dart';
import 'jobs_controller.dart';

Future<void> showJobFilterSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _FilterSheet(),
  );
}

/// The web rail's salary choices, in lakhs a year (`Jobs.tsx`).
const salaryFloors = <int>[3, 5, 8, 12, 20, 30];
const salaryCeilings = <int>[5, 10, 15, 20, 30, 50, 100];

class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet();

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late JobQuery _draft;
  final _location = TextEditingController();
  final _company = TextEditingController();
  final _skill = TextEditingController();

  @override
  void initState() {
    super.initState();
    _draft = ref.read(jobQueryProvider);
    _company.text = _draft.company ?? '';
  }

  @override
  void dispose() {
    _location.dispose();
    _company.dispose();
    _skill.dispose();
    super.dispose();
  }

  void _apply() {
    // The company box applies with the rest; a name typed and not submitted
    // still counts, as it would on the web after pressing its Apply.
    final company = _company.text.trim();
    ref.read(jobQueryProvider.notifier).state =
        _draft.copyWith(company: company.isEmpty ? null : company);
    Navigator.of(context).pop();
  }

  void _clear() {
    setState(() {
      _draft = _draft.copyWith(clearFilters: true);
      _location.clear();
      _company.clear();
      _skill.clear();
    });
  }

  void _toggle(List<String> current, String value, void Function(List<String>) set) {
    final next = [...current];
    next.contains(value) ? next.remove(value) : next.add(value);
    set(next);
  }

  void _addLocation(String value) {
    final v = value.trim();
    if (v.isEmpty) return;
    setState(() {
      _draft = _draft.copyWith(locations: {..._draft.locations, v}.toList());
      _location.clear();
    });
  }

  void _addSkill(String value) {
    final v = value.trim();
    if (v.isEmpty) return;
    setState(() {
      if (!_draft.skills.contains(v)) {
        _draft = _draft.copyWith(skills: [..._draft.skills, v]);
      }
      _skill.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // Counts are a help, not the filter: while they load, or if they fail,
    // the options are still there to tick — just without numbers.
    final facets = ref.watch(jobFacetsProvider).valueOrNull;

    final hasDraftFilters = _draft.hasFilters || _company.text.trim().isNotEmpty;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.86,
      maxChildSize: 0.94,
      builder: (context, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x2, Sp.x2, Sp.x2),
            child: Row(
              children: [
                const ToneBadge(icon: Icons.tune_rounded, tone: (wash: C.brand50, border: C.brand100, ink: C.brand600, solid: C.brand500), size: 32),
                const SizedBox(width: Sp.x3),
                const Expanded(
                  child: Text(
                    'Filters',
                    style: TextStyle(
                      fontFamily: Fonts.display,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: C.ink900,
                    ),
                  ),
                ),
                if (hasDraftFilters)
                  TextButton(onPressed: _clear, child: const Text('Clear all')),
              ],
            ),
          ),
          const Divider(height: 1),

          Expanded(
            child: ListView(
              controller: scrollController,
              padding: EdgeInsets.fromLTRB(
                Sp.x4,
                Sp.x4,
                Sp.x4,
                Sp.x4 + media.viewInsets.bottom,
              ),
              children: [
                _Group(
                  title: 'Location',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Autosuggest(
                        controller: _location,
                        hint: 'City, district or state',
                        prefixIcon: Icons.location_on_outlined,
                        textInputAction: TextInputAction.done,
                        fetch: (term) =>
                            ref.read(jobsRepositoryProvider).suggestLocations(term),
                        // Submit is never swallowed: whatever was typed is
                        // added, chosen from the list or not.
                        onSubmitted: _addLocation,
                      ),
                      if (_draft.locations.isNotEmpty) ...[
                        const SizedBox(height: Sp.x3),
                        Wrap(
                          spacing: Sp.x2,
                          runSpacing: Sp.x2,
                          children: [
                            for (final loc in _draft.locations)
                              InputChip(
                                label: Text(loc),
                                onDeleted: () => setState(() {
                                  _draft = _draft.copyWith(
                                    locations:
                                        _draft.locations.where((l) => l != loc).toList(),
                                  );
                                }),
                              ),
                          ],
                        ),
                      ],
                      // The busiest places under the current search, one tap
                      // each — the web rail's location facet.
                      if (facets != null &&
                          facets.location.keys.any((l) => !_draft.locations.contains(l))) ...[
                        const SizedBox(height: Sp.x3),
                        Text('Popular', style: Theme.of(context).textTheme.bodySmall),
                        const SizedBox(height: Sp.x2),
                        Wrap(
                          spacing: Sp.x2,
                          runSpacing: Sp.x2,
                          children: [
                            for (final e in facets.location.entries)
                              if (!_draft.locations.contains(e.key))
                                ActionChip(
                                  label: Text('${e.key} (${e.value})'),
                                  onPressed: () => _addLocation(e.key),
                                ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                _Group(
                  title: 'Role level',
                  child: _Choices(
                    values: skillLevelValues,
                    labels: skillLevelLabels,
                    selected: _draft.skillLevels,
                    counts: facets?.track,
                    onToggle: (v) => _toggle(
                      _draft.skillLevels,
                      v,
                      (next) =>
                          setState(() => _draft = _draft.copyWith(skillLevels: next)),
                    ),
                  ),
                ),

                _Group(
                  title: 'Work mode',
                  child: _Choices(
                    values: workModeValues,
                    labels: workModeLabels,
                    selected: _draft.workModes,
                    counts: facets?.workMode,
                    onToggle: (v) => _toggle(
                      _draft.workModes,
                      v,
                      (next) => setState(
                        () => _draft = _draft.copyWith(workModes: next),
                      ),
                    ),
                  ),
                ),

                _Group(
                  title: 'Employment type',
                  child: _Choices(
                    values: jobTypeValues,
                    labels: jobTypeLabels,
                    selected: _draft.jobTypes,
                    counts: facets?.jobType,
                    onToggle: (v) => _toggle(
                      _draft.jobTypes,
                      v,
                      (next) => setState(() => _draft = _draft.copyWith(jobTypes: next)),
                    ),
                  ),
                ),

                _Group(
                  title: 'Experience',
                  subtitle: _draft.expMin == null && _draft.expMax == null
                      ? 'Any experience'
                      : experienceRangeLabel(_draft.expMin, _draft.expMax),
                  child: RangeSlider(
                    values: RangeValues(
                      (_draft.expMin ?? 0).toDouble(),
                      (_draft.expMax ?? 20).toDouble(),
                    ),
                    min: 0,
                    max: 20,
                    divisions: 20,
                    labels: RangeLabels(
                      '${_draft.expMin ?? 0} yrs',
                      '${_draft.expMax ?? 20} yrs',
                    ),
                    onChanged: (r) => setState(() {
                      _draft = _draft.copyWith(
                        expMin: r.start.round(),
                        expMax: r.end.round(),
                      );
                    }),
                  ),
                ),

                _Group(
                  title: 'Salary',
                  subtitle: 'Lakhs a year. Jobs that do not publish a salary are '
                      'not matched by either end.',
                  child: Row(
                    children: [
                      Expanded(
                        child: _SalaryPicker(
                          key: const ValueKey('salary-min'),
                          label: 'Minimum',
                          anyLabel: 'Any',
                          options: salaryFloors,
                          optionLabel: (l) => '$l+ lakhs',
                          value: _draft.minSalary,
                          onChanged: (v) =>
                              setState(() => _draft = _draft.copyWith(minSalary: v)),
                        ),
                      ),
                      const SizedBox(width: Sp.x3),
                      Expanded(
                        child: _SalaryPicker(
                          key: const ValueKey('salary-max'),
                          label: 'Maximum',
                          anyLabel: 'Any',
                          options: salaryCeilings,
                          optionLabel: (l) => 'Up to $l lakhs',
                          value: _draft.maxSalary,
                          onChanged: (v) =>
                              setState(() => _draft = _draft.copyWith(maxSalary: v)),
                        ),
                      ),
                    ],
                  ),
                ),

                _Group(
                  title: 'Company',
                  child: TextField(
                    key: const ValueKey('filter-company'),
                    controller: _company,
                    textInputAction: TextInputAction.done,
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'e.g. Infosys',
                      prefixIcon: Icon(Icons.business_rounded, size: 20),
                    ),
                  ),
                ),

                _Group(
                  title: 'Skills',
                  subtitle: 'Every skill added has to be on the job.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        key: const ValueKey('filter-skill'),
                        controller: _skill,
                        textInputAction: TextInputAction.done,
                        onSubmitted: _addSkill,
                        decoration: InputDecoration(
                          hintText: 'e.g. Kubernetes',
                          prefixIcon: const Icon(Icons.bolt_rounded, size: 20),
                          suffixIcon: IconButton(
                            tooltip: 'Add skill',
                            icon: const Icon(Icons.add_rounded),
                            onPressed: () => _addSkill(_skill.text),
                          ),
                        ),
                      ),
                      if (_draft.skills.isNotEmpty) ...[
                        const SizedBox(height: Sp.x3),
                        Wrap(
                          spacing: Sp.x2,
                          runSpacing: Sp.x2,
                          children: [
                            for (final s in _draft.skills)
                              InputChip(
                                label: Text(s),
                                onDeleted: () => setState(() {
                                  _draft = _draft.copyWith(
                                    skills: _draft.skills.where((x) => x != s).toList(),
                                  );
                                }),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                _Group(
                  title: 'Posted within',
                  child: Wrap(
                    spacing: Sp.x2,
                    runSpacing: Sp.x2,
                    children: [
                      for (final option in const [
                        (1, 'Last 24 hours'),
                        (3, 'Last 3 days'),
                        (7, 'Last week'),
                        (30, 'Last month'),
                      ])
                        ChoiceChip(
                          label: Text(option.$2),
                          selected: _draft.postedWithin == option.$1,
                          onSelected: (on) => setState(() {
                            _draft = _draft.copyWith(postedWithin: on ? option.$1 : null);
                          }),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(Sp.x4),
              child: FloodButton(label: 'Show results', onPressed: _apply),
            ),
          ),
        ],
      ),
    );
  }
}

/// Each filter group's own colour and icon — the order the sheet lists them.
const _groupStyle = <String, ({IconData icon, int tone})>{
  'Location': (icon: Icons.place_rounded, tone: 7),
  'Role level': (icon: Icons.route_rounded, tone: 4),
  'Work mode': (icon: Icons.apartment_rounded, tone: 3),
  'Employment type': (icon: Icons.badge_rounded, tone: 2),
  'Experience': (icon: Icons.workspace_premium_rounded, tone: 1),
  'Salary': (icon: Icons.payments_rounded, tone: 6),
  'Company': (icon: Icons.business_rounded, tone: 3),
  'Skills': (icon: Icons.bolt_rounded, tone: 2),
  'Posted within': (icon: Icons.schedule_rounded, tone: 5),
};

Tone _toneFor(String title) => Tones.of(_groupStyle[title]?.tone ?? 1);

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.child, this.subtitle});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Sp.x5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ToneBadge(
                icon: _groupStyle[title]?.icon ?? Icons.tune_rounded,
                tone: _toneFor(title),
                size: 28,
              ),
              const SizedBox(width: Sp.x2 + 2),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
          ],
          const SizedBox(height: Sp.x3),
          child,
        ],
      ),
    );
  }
}

/// Multi-select chips, with the facet count beside each when there is one.
class _Choices extends StatelessWidget {
  const _Choices({
    required this.values,
    required this.labels,
    required this.selected,
    required this.onToggle,
    this.counts,
  });

  final List<String> values;
  final Map<String, String> labels;
  final List<String> selected;
  final ValueChanged<String> onToggle;

  /// Null while the counts are loading or unavailable — then no number is
  /// shown at all, rather than a zero that is not true. Once loaded, an option
  /// absent from the map has nothing live under the current search.
  final Map<String, int>? counts;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: Sp.x2,
      runSpacing: Sp.x2,
      children: [
        for (final v in values)
          FilterChip(
            label: Text(choiceLabel(labelFor(labels, v), counts, v)),
            selected: selected.contains(v),
            onSelected: (_) => onToggle(v),
            showCheckmark: false,
            selectedColor: C.brand500,
            labelStyle: TextStyle(
              fontWeight: FontWeight.w600,
              color: selected.contains(v) ? Colors.white : C.ink700,
            ),
            side: BorderSide(color: selected.contains(v) ? C.brand500 : C.lineStrong),
          ),
      ],
    );
  }
}

/// "Remote (14)" — or just "Remote" when there are no counts to show.
String choiceLabel(String label, Map<String, int>? counts, String value) =>
    counts == null ? label : '$label (${counts[value] ?? 0})';

/// A min or max salary, in lakhs.
class _SalaryPicker extends StatelessWidget {
  const _SalaryPicker({
    super.key,
    required this.label,
    required this.anyLabel,
    required this.options,
    required this.optionLabel,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String anyLabel;
  final List<int> options;
  final String Function(int) optionLabel;
  final double? value;
  final ValueChanged<double?> onChanged;

  @override
  Widget build(BuildContext context) {
    // A value that is not one of the options (an older search) is still
    // shown, rather than silently reading as "Any".
    final current = value?.round();
    final items = {...options, ?current}.toList()..sort();
    return DropdownButtonFormField<int?>(
      initialValue: current,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        DropdownMenuItem<int?>(value: null, child: Text(anyLabel)),
        for (final l in items)
          DropdownMenuItem<int?>(value: l, child: Text(optionLabel(l))),
      ],
      onChanged: (v) => onChanged(v?.toDouble()),
    );
  }
}
