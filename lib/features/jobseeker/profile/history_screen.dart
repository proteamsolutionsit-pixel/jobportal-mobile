/// Employment, education and certifications.
///
/// **Three server schemas, three forms.** `EmploymentIn`, `EducationIn` and
/// `CertificationIn` share almost nothing — years against dates, `institute`
/// against `company_name` — and one generic form posting `institution`,
/// `start_date` and `end_date` to all three is how a degree's institute and
/// years never showed and every edit wiped its specialisation, board, grade and
/// highest-qualification flag. Each form now carries every field its schema
/// has, labelled as the web profile labels it.
///
/// **An edit sends back every field it received.** These are PUTs that replace
/// the row, and the server reads an absent field as cleared.
///
/// **Rendered in the order received.** `history.py`'s three `*_order()` helpers
/// decide it and each ends `id.desc()` — that tiebreak is load-bearing, because
/// without it two rows sharing a start date reorder themselves between two
/// identical requests. Re-sorting here would make this screen and the generated
/// resume disagree about the same rows.
///
/// **These sections feed completeness through columns, not weights.**
/// `COMPLETENESS_WEIGHTS` totals exactly 100 and matches the CodeIgniter build
/// so a score means the same on both sides; instead `sync_denormalised()` writes
/// `current_company`, `current_designation` and `highest_education`, which are
/// already weighted. **It sets and never clears** — deleting your only current
/// role does not blank those columns, deliberately, because that is far more
/// often a correction in progress than a statement of unemployment.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/autosuggest.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/states.dart';
import '../../../data/models/models.dart';
import 'profile_controller.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key, required this.kind});
  final HistoryKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(historyProvider(kind));

    return Scaffold(
      appBar: AppBar(title: Text(kind.label)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showEntrySheet(context, kind, null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add'),
      ),
      body: entries.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(historyProvider(kind)),
        ),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: switch (kind) {
                HistoryKind.employment => Icons.business_center_outlined,
                HistoryKind.education => Icons.school_outlined,
                HistoryKind.certifications => Icons.workspace_premium_outlined,
              },
              title: 'Nothing added yet',
              message: switch (kind) {
                HistoryKind.employment =>
                  'Adding the roles you have held fills in your current company '
                      'and designation, which recruiters filter by.',
                HistoryKind.education =>
                  'Your highest qualification is one of the things recruiters '
                      'filter by.',
                HistoryKind.certifications =>
                  'Certifications help you stand out for specialist roles.',
              },
              actionLabel: 'Add the first one',
              onAction: () => _showEntrySheet(context, kind, null),
            );
          }

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(historyProvider(kind)),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x4, Sp.x4, 96),
              itemCount: list.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: Sp.x3),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return PageHero(
                    title: kind.label,
                    subtitle: switch (kind) {
                      HistoryKind.employment => 'The roles you have held, newest first.',
                      HistoryKind.education => 'Your qualifications — recruiters filter by these.',
                      HistoryKind.certifications => 'Certifications that make you stand out.',
                    },
                    icon: _kindIcon(kind),
                    pills: [
                      (
                        icon: Icons.check_circle_rounded,
                        // The whole list: the server returns every row, capped
                        // at MAX_HISTORY_ENTRIES, not a page of them.
                        text: '${list.length} added',
                      ),
                    ],
                  );
                }
                return _EntryCard(entry: list[i - 1]);
              },
            ),
          );
        },
      ),
    );
  }
}

IconData _kindIcon(HistoryKind kind) => switch (kind) {
      HistoryKind.employment => Icons.business_center_rounded,
      HistoryKind.education => Icons.school_rounded,
      HistoryKind.certifications => Icons.workspace_premium_rounded,
    };

/// The same tone the profile gives each section, so the screen matches the
/// card that opened it.
Tone _kindTone(HistoryKind kind) => switch (kind) {
      HistoryKind.employment => Tones.teal,
      HistoryKind.education => Tones.sky,
      HistoryKind.certifications => Tones.pink,
    };

class _EntryCard extends ConsumerWidget {
  const _EntryCard({required this.entry});

  final HistoryEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final entry = this.entry;
    final period = entry.period;

    final tags = <Widget>[
      if (entry case EmploymentEntry(isCurrent: true))
        const Tag('Current', background: C.ok50, foreground: C.ok600),
      if (entry case EducationEntry(isHighest: true))
        const Tag('Highest', background: C.ok50, foreground: C.ok600),
      if (entry case EducationEntry(:final grade?)) Tag('Grade $grade'),
    ];

    return Container(
      padding: const EdgeInsets.all(Sp.x4),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: R.brLg,
        border: Border.all(color: C.line),
        boxShadow: Shadows.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ToneBadge(
                icon: _kindIcon(entry.kind),
                tone: _kindTone(entry.kind),
                size: 38,
              ),
              const SizedBox(width: Sp.x3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.title, style: text.titleMedium),
                    if (entry.subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(entry.subtitle!, style: text.bodySmall),
                    ],
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                icon: const Icon(Icons.more_vert_rounded, size: 20),
                onSelected: (value) async {
                  if (value == 'edit') {
                    _showEntrySheet(context, entry.kind, entry);
                  } else {
                    await _confirmDelete(context, ref, entry);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          if (period != null && period.isNotEmpty) ...[
            const SizedBox(height: Sp.x2),
            Row(
              children: [
                const Icon(Icons.calendar_today_outlined, size: 14, color: C.ink400),
                const SizedBox(width: 6),
                Expanded(child: Text(period, style: text.bodySmall)),
              ],
            ),
          ],
          if (tags.isNotEmpty) ...[
            const SizedBox(height: Sp.x2),
            Wrap(spacing: Sp.x2, runSpacing: Sp.x2, children: tags),
          ],
          if (entry case EmploymentEntry(:final description?)) ...[
            const SizedBox(height: Sp.x3),
            Text(
              description,
              style: const TextStyle(fontSize: 13.5, height: 1.5, color: C.ink700),
            ),
          ],
          if (entry case CertificationEntry(:final credentialId?)) ...[
            const SizedBox(height: Sp.x2),
            Text('Credential $credentialId', style: text.bodySmall),
          ],
          if (entry case CertificationEntry(:final credentialUrl?)) ...[
            const SizedBox(height: Sp.x1),
            // Plain, selectable text — never a tappable link to a string the
            // reader typed. The server has scheme-checked it; this screen has
            // no business launching it.
            SelectableText(
              credentialUrl,
              style: const TextStyle(fontSize: 12.5, color: C.brand600),
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> _confirmDelete(
  BuildContext context,
  WidgetRef ref,
  HistoryEntry entry,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Delete "${entry.title}"?'),
      content: const Text('This removes it from your profile and your resume.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(backgroundColor: C.bad500),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (ok != true) return;

  try {
    await ref.read(seekerRepositoryProvider).deleteHistory(entry.kind, entry.id);
    ref.invalidate(historyProvider(entry.kind));
    ref.invalidate(profileProvider);
    if (context.mounted) showSnack(context, 'Deleted.');
  } on ApiException catch (e) {
    if (context.mounted) showSnack(context, e.message, bad: true);
  }
}

Future<void> _showEntrySheet(
  BuildContext context,
  HistoryKind kind,
  HistoryEntry? existing,
) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => HistoryEntrySheet(kind: kind, existing: existing),
  );
}

/// The add / edit form for one entry. Public so a widget test can open it
/// directly against a known entry.
class HistoryEntrySheet extends ConsumerStatefulWidget {
  const HistoryEntrySheet({super.key, required this.kind, this.existing});

  final HistoryKind kind;
  final HistoryEntry? existing;

  @override
  ConsumerState<HistoryEntrySheet> createState() => _HistoryEntrySheetState();
}

/// The wire names each form owns — a 422 whose `loc` names one of these is
/// drawn under that input; anything else (a model-level rule such as "the end
/// date cannot be before the start date", `loc: ["body"]`) goes in the banner.
const _wireFields = {
  HistoryKind.employment: {
    'company_name', 'designation', 'location', 'start_date', 'end_date',
    'is_current', 'description',
  },
  HistoryKind.education: {
    'degree', 'specialization', 'institute', 'board_university', 'start_year',
    'end_year', 'grade', 'is_highest',
  },
  HistoryKind.certifications: {
    'name', 'issuer', 'issue_date', 'expiry_date', 'credential_id',
    'credential_url',
  },
};

class _HistoryEntrySheetState extends ConsumerState<HistoryEntrySheet> {
  // Employment
  late final _company = TextEditingController();
  late final _designation = TextEditingController();
  late final _location = TextEditingController();
  late final _description = TextEditingController();
  DateTime? _start;
  DateTime? _end;
  bool _current = false;

  // Education
  late final _degree = TextEditingController();
  late final _specialization = TextEditingController();
  late final _institute = TextEditingController();
  late final _board = TextEditingController();
  late final _startYear = TextEditingController();
  late final _endYear = TextEditingController();
  late final _grade = TextEditingController();
  bool _highest = false;

  // Certification
  late final _certName = TextEditingController();
  late final _issuer = TextEditingController();
  late final _credentialId = TextEditingController();
  late final _credentialUrl = TextEditingController();
  DateTime? _issued;
  DateTime? _expires;
  bool _noExpiry = true;

  bool _busy = false;
  String? _error;
  Map<String, String> _fieldErrors = const {};

  @override
  void initState() {
    super.initState();
    // Seed EVERY field from what the server sent, so a save after changing
    // one of them sends the other untouched values straight back.
    switch (widget.existing) {
      case EmploymentEntry e:
        _company.text = e.companyName;
        _designation.text = e.designation;
        _location.text = e.location ?? '';
        _description.text = e.description ?? '';
        _start = e.startDate;
        _end = e.endDate;
        _current = e.isCurrent;
      case EducationEntry e:
        _degree.text = e.degree;
        _specialization.text = e.specialization ?? '';
        _institute.text = e.institute ?? '';
        _board.text = e.boardUniversity ?? '';
        _startYear.text = e.startYear?.toString() ?? '';
        _endYear.text = e.endYear?.toString() ?? '';
        _grade.text = e.grade ?? '';
        _highest = e.isHighest;
      case CertificationEntry e:
        _certName.text = e.name;
        _issuer.text = e.issuer ?? '';
        _credentialId.text = e.credentialId ?? '';
        _credentialUrl.text = e.credentialUrl ?? '';
        _issued = e.issueDate;
        _expires = e.expiryDate;
        _noExpiry = e.expiryDate == null;
      case null:
        break;
    }
  }

  @override
  void dispose() {
    for (final c in [
      _company, _designation, _location, _description, _degree,
      _specialization, _institute, _board, _startYear, _endYear, _grade,
      _certName, _issuer, _credentialId, _credentialUrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  int get _id => widget.existing?.id ?? 0;

  /// A year box: blank is null, anything else must be a whole number.
  int? _year(TextEditingController c) => int.tryParse(c.text.trim());

  HistoryEntry _entry() => switch (widget.kind) {
        HistoryKind.employment => EmploymentEntry(
            id: _id,
            companyName: _company.text,
            designation: _designation.text,
            location: _location.text,
            startDate: _start,
            endDate: _current ? null : _end,
            isCurrent: _current,
            description: _description.text,
          ),
        HistoryKind.education => EducationEntry(
            id: _id,
            degree: _degree.text,
            specialization: _specialization.text,
            institute: _institute.text,
            boardUniversity: _board.text,
            startYear: _year(_startYear),
            endYear: _year(_endYear),
            grade: _grade.text,
            isHighest: _highest,
          ),
        HistoryKind.certifications => CertificationEntry(
            id: _id,
            name: _certName.text,
            issuer: _issuer.text,
            issueDate: _issued,
            expiryDate: _noExpiry ? null : _expires,
            credentialId: _credentialId.text,
            credentialUrl: _credentialUrl.text,
          ),
      };

  /// The checks the server would make, in its words, so the common mistakes
  /// are caught before a round trip. The server still decides.
  Map<String, String> _localErrors() {
    final out = <String, String>{};
    switch (widget.kind) {
      case HistoryKind.employment:
        if (_company.text.trim().isEmpty) out['company_name'] = 'Enter the company.';
        if (_designation.text.trim().isEmpty) {
          out['designation'] = 'Enter your designation.';
        }
        if (_start == null) out['start_date'] = 'Choose the month you started.';
        if (!_current && _end == null) {
          out['end_date'] = 'Give an end date, or tick "I currently work here".';
        }
      case HistoryKind.education:
        if (_degree.text.trim().isEmpty) out['degree'] = 'Enter the degree.';
        for (final (key, c) in [('start_year', _startYear), ('end_year', _endYear)]) {
          if (c.text.trim().isNotEmpty && _year(c) == null) {
            out[key] = 'Enter a year, such as 2020.';
          }
        }
      case HistoryKind.certifications:
        if (_certName.text.trim().isEmpty) {
          out['name'] = 'Enter the certificate name.';
        }
        if (!_noExpiry && _expires == null) {
          out['expiry_date'] = 'Choose the expiry date, or tick "Does not expire".';
        }
    }
    return out;
  }

  Future<void> _save() async {
    final local = _localErrors();
    if (local.isNotEmpty) {
      setState(() {
        _fieldErrors = local;
        _error = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = const {};
    });

    try {
      final repo = ref.read(seekerRepositoryProvider);
      final entry = _entry();
      if (widget.existing == null) {
        await repo.addHistory(entry);
      } else {
        await repo.editHistory(widget.existing!.id, entry);
      }
      ref.invalidate(historyProvider(widget.kind));
      // sync_denormalised() may have moved current_company / highest_education,
      // so the profile card is stale until this is re-read.
      ref.invalidate(profileProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      showSnack(context, 'Saved.');
    } on ApiException catch (e) {
      if (!mounted) return;
      final own = _wireFields[widget.kind]!;
      final onFields = {
        for (final f in e.fieldErrors.entries)
          if (own.contains(f.key)) f.key: f.value,
      };
      final elsewhere = [
        for (final f in e.fieldErrors.entries)
          if (!own.contains(f.key)) f.value,
      ];
      setState(() {
        _fieldErrors = onFields;
        _error = elsewhere.isNotEmpty
            ? elsewhere.join('\n')
            : (onFields.isEmpty ? e.message : null);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Employment is month-granular, as on the web (`<input type="month">`,
  /// stored as the 1st). Certificates keep the day.
  Future<DateTime?> _pick(DateTime? current, {required bool monthOnly}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current == null
          ? now
          : DateTime(current.year, current.month, current.day),
      firstDate: DateTime(1960),
      lastDate: DateTime(now.year + 10, 12, 31),
      initialDatePickerMode: monthOnly ? DatePickerMode.year : DatePickerMode.day,
    );
    if (picked == null) return null;
    // Components only — never through a time zone (see Wire.dateOrNull).
    return DateTime.utc(picked.year, picked.month, monthOnly ? 1 : picked.day);
  }

  Widget _text(
    String wire,
    TextEditingController c,
    String label, {
    String? hint,
    int maxLines = 1,
    TextInputType? keyboard,
    TextCapitalization caps = TextCapitalization.words,
    List<TextInputFormatter>? formatters,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: Sp.x4),
        child: TextField(
          key: ValueKey('field-$wire'),
          controller: c,
          maxLines: maxLines,
          keyboardType: keyboard,
          textCapitalization: caps,
          inputFormatters: formatters,
          decoration: InputDecoration(
            labelText: label,
            helperText: hint,
            errorText: _fieldErrors[wire],
          ),
        ),
      );

  List<Widget> _employmentFields() => [
        _text('company_name', _company, 'Company'),
        _text('designation', _designation, 'Designation'),
        _text('location', _location, 'Location (optional)'),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _DateField(
                key: const ValueKey('field-start_date'),
                label: 'Start month',
                text: monthLabel(_start),
                error: _fieldErrors['start_date'],
                onTap: () async {
                  final d = await _pick(_start, monthOnly: true);
                  if (d != null) setState(() => _start = d);
                },
              ),
            ),
            const SizedBox(width: Sp.x3),
            Expanded(
              child: _DateField(
                key: const ValueKey('field-end_date'),
                label: 'End month',
                text: _current ? 'Present' : monthLabel(_end),
                error: _fieldErrors['end_date'],
                enabled: !_current,
                onTap: () async {
                  final d = await _pick(_end, monthOnly: true);
                  if (d != null) setState(() => _end = d);
                },
              ),
            ),
          ],
        ),
        CheckboxListTile(
          key: const ValueKey('field-is_current'),
          value: _current,
          onChanged: (v) => setState(() => _current = v ?? false),
          title: const Text('I currently work here'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
        ),
        const SizedBox(height: Sp.x2),
        _text(
          'description',
          _description,
          'Description (optional)',
          hint: 'What you did here.',
          maxLines: 4,
          caps: TextCapitalization.sentences,
        ),
      ];

  List<Widget> _educationFields() {
    final jobs = ref.read(jobsRepositoryProvider);
    final years = [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)];
    return [
      // Offered, never enforced: the column is free text and a degree the
      // vocabulary has never heard of must still save.
      Padding(
        padding: const EdgeInsets.only(bottom: Sp.x4),
        child: Autosuggest(
          key: const ValueKey('field-degree'),
          controller: _degree,
          label: 'Degree',
          hint: 'B.E, B.Com, MBA…',
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.characters,
          errorText: _fieldErrors['degree'],
          fetch: jobs.suggestEducation,
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: Sp.x4),
        child: Autosuggest(
          key: const ValueKey('field-specialization'),
          controller: _specialization,
          label: 'Specialisation (optional)',
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.words,
          errorText: _fieldErrors['specialization'],
          // Narrowed by the degree typed above, as on the web.
          fetch: (term) =>
              jobs.suggestSpecializations(term, degree: _degree.text),
        ),
      ),
      _text('institute', _institute, 'Institute (optional)',
          hint: 'College or school.'),
      _text('board_university', _board, 'Board or university (optional)'),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _text('start_year', _startYear, 'Start year',
                keyboard: TextInputType.number, formatters: years),
          ),
          const SizedBox(width: Sp.x3),
          Expanded(
            child: _text('end_year', _endYear, 'End year',
                hint: 'An expected year is fine.',
                keyboard: TextInputType.number,
                formatters: years),
          ),
        ],
      ),
      _text('grade', _grade, 'Grade or percentage (optional)',
          caps: TextCapitalization.none),
      SwitchListTile(
        key: const ValueKey('field-is_highest'),
        value: _highest,
        onChanged: (v) => setState(() => _highest = v),
        title: const Text('This is my highest qualification'),
        contentPadding: EdgeInsets.zero,
      ),
    ];
  }

  List<Widget> _certificationFields() => [
        _text('name', _certName, 'Certificate name'),
        _text('issuer', _issuer, 'Issued by (optional)'),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _DateField(
                key: const ValueKey('field-issue_date'),
                label: 'Issue date',
                text: _dmy(_issued),
                error: _fieldErrors['issue_date'],
                onTap: () async {
                  final d = await _pick(_issued, monthOnly: false);
                  if (d != null) setState(() => _issued = d);
                },
                onClear: _issued == null ? null : () => setState(() => _issued = null),
              ),
            ),
            const SizedBox(width: Sp.x3),
            Expanded(
              child: _DateField(
                key: const ValueKey('field-expiry_date'),
                label: 'Expiry date',
                text: _noExpiry ? 'Does not expire' : _dmy(_expires),
                error: _fieldErrors['expiry_date'],
                enabled: !_noExpiry,
                onTap: () async {
                  final d = await _pick(_expires, monthOnly: false);
                  if (d != null) setState(() => _expires = d);
                },
              ),
            ),
          ],
        ),
        CheckboxListTile(
          key: const ValueKey('field-no_expiry'),
          value: _noExpiry,
          onChanged: (v) => setState(() => _noExpiry = v ?? false),
          title: const Text('Does not expire'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
        ),
        const SizedBox(height: Sp.x2),
        _text('credential_id', _credentialId, 'Credential ID (optional)',
            caps: TextCapitalization.none),
        _text('credential_url', _credentialUrl, 'Credential URL (optional)',
            hint: 'Must start http:// or https://.',
            keyboard: TextInputType.url,
            caps: TextCapitalization.none),
      ];

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.95,
      builder: (context, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x2, Sp.x4, Sp.x2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.existing == null
                        ? 'Add ${widget.kind.label.toLowerCase()}'
                        : 'Edit entry',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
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
                Sp.x4 + MediaQuery.of(context).viewInsets.bottom,
              ),
              children: [
                if (_error != null) ...[
                  InlineError(_error!),
                  const SizedBox(height: Sp.x4),
                ],
                ...switch (widget.kind) {
                  HistoryKind.employment => _employmentFields(),
                  HistoryKind.education => _educationFields(),
                  HistoryKind.certifications => _certificationFields(),
                },
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(Sp.x4),
              child: PrimaryButton(label: 'Save', busy: _busy, onPressed: _save),
            ),
          ),
        ],
      ),
    );
  }
}

/// "01-04-2021" from the date's own components — the app's one numeric date
/// shape, without a trip through a time zone.
String? _dmy(DateTime? d) {
  if (d == null) return null;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}-${two(d.month)}-${d.year}';
}

class _DateField extends StatelessWidget {
  const _DateField({
    super.key,
    required this.label,
    required this.text,
    required this.onTap,
    this.error,
    this.enabled = true,
    this.onClear,
  });

  final String label;
  final String? text;
  final VoidCallback onTap;
  final String? error;
  final bool enabled;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: R.brMd,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          enabled: enabled,
          errorText: error,
          errorMaxLines: 3,
          suffixIcon: onClear != null && enabled
              ? IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.close_rounded, size: 17),
                  onPressed: onClear,
                )
              : const Icon(Icons.calendar_today_outlined, size: 17),
        ),
        child: Text(
          text ?? 'Not set',
          style: TextStyle(
            fontSize: 14.5,
            color: enabled ? C.ink800 : C.ink400,
          ),
        ),
      ),
    );
  }
}
