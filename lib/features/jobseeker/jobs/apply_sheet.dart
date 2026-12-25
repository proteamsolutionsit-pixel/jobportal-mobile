/// The apply sheet: the employer's screening questions, an optional note, and
/// the one request that creates the application.
///
/// **The sheet sends the application itself**, rather than handing a note back
/// to the screen, so that a refused answer can be shown under the question it
/// is about while everything the reader typed is still on screen. The web form
/// does the same: questions first, then the note, then the button.
///
/// **Never retried automatically.** A retry after a 500 could produce a second
/// application row if the first partially succeeded, and applying twice is not
/// something the candidate can undo. The busy flag blocks a double tap; a
/// failure leaves the decision to press again with the reader.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/flood.dart';
import '../../../data/models/models.dart';
import '../../../data/models/screening.dart';

/// What the sheet ended with. Null from [showApplySheet] means the reader
/// backed out and nothing was sent.
sealed class ApplyOutcome {
  const ApplyOutcome();
}

class Applied extends ApplyOutcome {
  const Applied(this.application);
  final MyApplicationOut application;
}

/// A refusal that is not about an input — "already applied", "upload your
/// resume", offline. The screen shows it; the sheet has closed.
class ApplyRefused extends ApplyOutcome {
  const ApplyRefused(this.error);
  final ApiException error;
}

/// The screening questions for one posting. A GET, so retrying it is safe.
final jobQuestionsProvider =
    FutureProvider.autoDispose.family<List<JobQuestion>, int>((ref, jobId) {
  return ref.watch(jobsRepositoryProvider).questions(jobId);
});

Future<ApplyOutcome?> showApplySheet(BuildContext context, {required JobOut job}) {
  return showModalBottomSheet<ApplyOutcome>(
    context: context,
    isScrollControlled: true,
    builder: (_) => ApplySheet(job: job),
  );
}

class ApplySheet extends ConsumerStatefulWidget {
  const ApplySheet({super.key, required this.job});
  final JobOut job;

  @override
  ConsumerState<ApplySheet> createState() => _ApplySheetState();
}

class _ApplySheetState extends ConsumerState<ApplySheet> {
  final _note = TextEditingController();
  final Map<int, List<String>> _answers = {};
  final Map<int, TextEditingController> _text = {};

  bool _sending = false;
  ApplyErrors _errors = const ApplyErrors();

  /// Shown under a required question left empty — the server's own sentence
  /// for the same refusal (`services/screening.py`), so the two read alike.
  static const _requiredCopy = 'This question has to be answered.';
  Set<int> _missing = const {};

  @override
  void dispose() {
    _note.dispose();
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _textFor(JobQuestion q) =>
      _text.putIfAbsent(q.id, () => TextEditingController());

  void _set(JobQuestion q, List<String> values) {
    setState(() {
      _answers[q.id] = values;
      // An edited answer is no longer the one the server refused.
      if (_errors.byQuestion.containsKey(q.id)) {
        _errors = ApplyErrors(
          byQuestion: {..._errors.byQuestion}..remove(q.id),
          coverLetter: _errors.coverLetter,
          general: _errors.general,
        );
      }
      if (_missing.contains(q.id)) _missing = {..._missing}..remove(q.id);
    });
  }

  Future<void> _send(List<JobQuestion> questions, {bool withNote = true}) async {
    if (_sending) return;

    final missing = unansweredRequired(questions, _answers);
    if (missing.isNotEmpty) {
      setState(() => _missing = missing);
      return;
    }

    setState(() {
      _sending = true;
      _missing = const {};
      _errors = const ApplyErrors();
    });

    final note = withNote ? _note.text.trim() : '';
    try {
      final out = await ref.read(jobsRepositoryProvider).apply(
            widget.job.id,
            coverLetter: note.isEmpty ? null : note,
            questions: questions,
            answers: _answers,
          );
      if (mounted) Navigator.of(context).pop(Applied(out));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.kind == ApiErrorKind.validation) {
        // Stay open: the answer the server refused is on screen, and the
        // reader can change it and press again.
        setState(() {
          _sending = false;
          _errors = applyErrorsFrom(e, questions);
        });
        return;
      }
      Navigator.of(context).pop(ApplyRefused(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final questions = ref.watch(jobQuestionsProvider(widget.job.id));
    final media = MediaQuery.of(context);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
      child: Padding(
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: questions.when(
          loading: () => const SizedBox(
            height: 220,
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
            ),
          ),
          error: (e, _) => Padding(
            padding: const EdgeInsets.all(Sp.x4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Apply', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: Sp.x3),
                // Not skipped: a posting with a required question would refuse
                // an application sent without its answers.
                Text(
                  e is ApiException ? e.message : 'The employer\'s questions could not be loaded.',
                  style: const TextStyle(color: C.bad600),
                ),
                const SizedBox(height: Sp.x3),
                OutlinedButton(
                  onPressed: () => ref.invalidate(jobQuestionsProvider(widget.job.id)),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
          data: (qs) => _form(context, qs),
        ),
      ),
    );
  }

  Widget _form(BuildContext context, List<JobQuestion> questions) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x2, Sp.x4, Sp.x4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            questions.isEmpty ? 'Add a note' : 'A few questions from the employer',
            style: const TextStyle(
              fontFamily: Fonts.display,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: C.ink900,
            ),
          ),
          const SizedBox(height: Sp.x2),
          Text(
            questions.isEmpty
                ? 'Optional. A short line about why you are a good fit.'
                : 'Your answers go to the employer with your profile and CV.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: Sp.x4),

          for (final q in questions) ...[
            _QuestionField(
              question: q,
              values: _answers[q.id] ?? const [],
              textController: q.answerType == AnswerType.shortText ||
                      q.answerType == AnswerType.number
                  ? _textFor(q)
                  : null,
              error: _errors.byQuestion[q.id] ??
                  (_missing.contains(q.id) ? _requiredCopy : null),
              onChanged: (v) => _set(q, v),
            ),
            const SizedBox(height: Sp.x4),
          ],

          if (questions.isNotEmpty) ...[
            Text('Add a note to the recruiter (optional)',
                style: theme.textTheme.titleSmall),
            const SizedBox(height: Sp.x2),
          ],
          TextField(
            key: const ValueKey('apply-note'),
            controller: _note,
            maxLines: 5,
            maxLength: 1500,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'Dear hiring team, …',
              errorText: _errors.coverLetter,
              errorMaxLines: 3,
            ),
          ),

          if (_errors.general != null) ...[
            const SizedBox(height: Sp.x2),
            Text(_errors.general!, style: const TextStyle(color: C.bad600)),
          ],
          if (_missing.isNotEmpty) ...[
            const SizedBox(height: Sp.x2),
            Text(
              _missing.length == 1
                  ? 'One required question has not been answered.'
                  : '${_missing.length} required questions have not been answered.',
              style: const TextStyle(color: C.bad600),
            ),
          ],

          const SizedBox(height: Sp.x2),
          FloodButton(
            label: 'Send application',
            trailingArrow: true,
            loading: _sending,
            onPressed: () => _send(questions),
          ),
          if (questions.isEmpty) ...[
            const SizedBox(height: Sp.x2),
            TextButton(
              onPressed: _sending ? null : () => _send(questions, withNote: false),
              child: const Text('Apply without a note'),
            ),
          ],
        ],
      ),
    );
  }
}

/// One question, with the control its answer type asks for.
class _QuestionField extends StatelessWidget {
  const _QuestionField({
    required this.question,
    required this.values,
    required this.onChanged,
    this.textController,
    this.error,
  });

  final JobQuestion question;
  final List<String> values;
  final ValueChanged<List<String>> onChanged;
  final TextEditingController? textController;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final q = question;
    final theme = Theme.of(context);

    Widget choice(String value, String label) {
      final on = values.isNotEmpty && values.first == value;
      return ChoiceChip(
        label: Text(label),
        selected: on,
        onSelected: (_) => onChanged([value]),
        showCheckmark: false,
        selectedColor: C.brand500,
        labelStyle: TextStyle(
          fontWeight: FontWeight.w600,
          color: on ? Colors.white : C.ink700,
        ),
        side: BorderSide(color: on ? C.brand500 : C.lineStrong),
      );
    }

    final Widget control = switch (q.answerType) {
      AnswerType.yesNo => Wrap(
          spacing: Sp.x2,
          runSpacing: Sp.x2,
          children: [choice('yes', 'Yes'), choice('no', 'No')],
        ),
      AnswerType.singleChoice => Wrap(
          spacing: Sp.x2,
          runSpacing: Sp.x2,
          children: [for (final o in q.options) choice(o, o)],
        ),
      AnswerType.multiChoice => Column(
          children: [
            for (final o in q.options)
              CheckboxListTile(
                value: values.contains(o),
                title: Text(o),
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (on) => onChanged(
                  on == true
                      // Kept in the recruiter's own option order.
                      ? [for (final x in q.options) if (x == o || values.contains(x)) x]
                      : values.where((x) => x != o).toList(),
                ),
              ),
          ],
        ),
      AnswerType.shortText => TextField(
          controller: textController,
          maxLength: 500,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (v) => onChanged([v]),
          decoration: const InputDecoration(hintText: 'Your answer'),
        ),
      AnswerType.number => TextField(
          controller: textController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-]'))],
          onChanged: (v) => onChanged([v]),
          decoration: const InputDecoration(hintText: 'A number'),
        ),
    };

    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              text: q.prompt,
              children: [
                if (q.isRequired)
                  const TextSpan(text: ' *', style: TextStyle(color: C.bad600)),
              ],
            ),
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: Sp.x2),
          control,
          if (error != null) ...[
            const SizedBox(height: Sp.x1),
            Text(
              error!,
              key: ValueKey('question-error-${q.id}'),
              style: const TextStyle(color: C.bad600, fontSize: 12.5),
            ),
          ],
        ],
      );
  }
}
