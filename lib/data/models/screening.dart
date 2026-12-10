/// Screening questions on a posting, and the answers the apply form sends.
///
/// `GET /api/jobs/{id}/questions` → `list[JobQuestionOut]`;
/// `POST /api/jobs/{id}/apply` takes `{cover_letter, answers: [ApplicationAnswerIn]}`.
///
/// The server checks every answer against the **stored** question
/// (`services/screening.py::answers_for`): required-ness, that a choice is one
/// of the options, that a number is a number. Nothing here is a control — the
/// client-side required check is a courtesy so the reader learns which box is
/// empty before pressing the button rather than after a 422.
library;

import '../../core/errors/api_exception.dart';
import 'wire.dart';

/// `models.ANSWER_TYPES`, in the server's order.
enum AnswerType {
  yesNo('yes_no'),
  singleChoice('single_choice'),
  multiChoice('multi_choice'),
  shortText('short_text'),
  number('number');

  const AnswerType(this.wire);
  final String wire;

  /// **Strict.** An answer type this build does not know is a contract change,
  /// and guessing a control for it would send answers the server then refuses
  /// with a message the reader cannot act on.
  static AnswerType parse(String value, String field) {
    for (final t in values) {
      if (t.wire == value) return t;
    }
    throw WireFormatException(field, 'unknown answer type', value);
  }
}

/// `JobQuestionOut`.
class JobQuestion {
  const JobQuestion({
    required this.id,
    required this.prompt,
    required this.answerType,
    required this.isRequired,
    this.options = const [],
  });

  final int id;
  final String prompt;
  final AnswerType answerType;
  final bool isRequired;

  /// The choices, for the two choice types; empty for every other type.
  final List<String> options;

  factory JobQuestion.fromWire(Wire w) {
    final raw = w.json['options'];
    final List<String> options;
    if (raw == null) {
      options = const [];
    } else if (raw is List && raw.every((e) => e is String)) {
      options = List<String>.unmodifiable(raw.cast<String>());
    } else {
      throw WireFormatException('${w.context}.options', 'expected a list of strings', raw);
    }
    return JobQuestion(
      id: w.integer('id'),
      prompt: w.str('prompt'),
      answerType: AnswerType.parse(w.str('answer_type'), '${w.context}.answer_type'),
      isRequired: w.boolean('is_required'),
      options: options,
    );
  }

  static List<JobQuestion> decodeList(Object? json) => Wire.listOf(json, 'JobQuestionOut')
      .map(JobQuestion.fromWire)
      .toList(growable: false);
}

/// The `answers` list for the apply body.
///
/// **Driven by the questions, not by what happens to be in [answers]** — the
/// web form's rule. A skipped question is sent as an empty list rather than
/// omitted, so the server's required check reads the same set this form drew.
/// `values` is always a list whatever the type: `["yes"]`, `["42"]`,
/// `["Pune", "Bengaluru"]`. Multi-choice values are put back into the
/// recruiter's own option order so two applicants ticking the same boxes send
/// the same list.
List<Map<String, dynamic>> answersBody(
  List<JobQuestion> questions,
  Map<int, List<String>> answers,
) {
  return [
    for (final q in questions)
      {
        'question_id': q.id,
        'values': _valuesFor(q, answers[q.id] ?? const []),
      },
  ];
}

List<String> _valuesFor(JobQuestion q, List<String> given) {
  final cleaned = given.where((v) => v.trim().isNotEmpty).toList();
  switch (q.answerType) {
    case AnswerType.multiChoice:
      return [for (final o in q.options) if (cleaned.contains(o)) o];
    case AnswerType.shortText:
    case AnswerType.number:
      return [for (final v in cleaned) v.trim()];
    case AnswerType.yesNo:
    case AnswerType.singleChoice:
      return cleaned;
  }
}

/// The ids of required questions with nothing given. UX only — the server
/// re-checks on submit.
Set<int> unansweredRequired(List<JobQuestion> questions, Map<int, List<String>> answers) {
  return {
    for (final q in questions)
      if (q.isRequired && _valuesFor(q, answers[q.id] ?? const []).isEmpty) q.id,
  };
}

/// Where each part of a refused application belongs.
class ApplyErrors {
  const ApplyErrors({
    this.byQuestion = const {},
    this.coverLetter,
    this.general,
  });

  /// Question id → the server's sentence.
  final Map<int, String> byQuestion;
  final String? coverLetter;

  /// What could not be attached to an input. Shown above the button.
  final String? general;

  bool get isEmpty => byQuestion.isEmpty && coverLetter == null && general == null;
}

/// Attach a 422 from `POST /api/jobs/{id}/apply` to the inputs it is about.
///
/// Two shapes reach this, and both are the server's own words:
///
///  * **pydantic's**, a list with `loc` — `["body", "answers", 2, "values", 0]`
///    means the third answer, which is the third question because
///    [answersBody] sends one answer per question in question order;
///    `["body", "cover_letter"]` is the note.
///  * **`answers_for`'s**, a plain `detail` string `"{prompt} — {why}"`
///    (`services/screening.py::_refuse`). It names its question by prompt, so
///    it is attached to the question whose prompt it starts with. The sentence
///    is shown whole: it is already the product's wording.
ApplyErrors applyErrorsFrom(ApiException e, List<JobQuestion> questions) {
  final byQuestion = <int, String>{};
  String? coverLetter;
  final loose = <String>[];

  for (final item in e.validationItems) {
    final loc = item.loc;
    final at = loc.indexOf('answers');
    if (at >= 0 && at + 1 < loc.length && loc[at + 1] is int) {
      final i = loc[at + 1] as int;
      if (i >= 0 && i < questions.length) {
        byQuestion.putIfAbsent(questions[i].id, () => item.message);
        continue;
      }
    }
    if (loc.isNotEmpty && loc.last == 'cover_letter') {
      coverLetter ??= item.message;
      continue;
    }
    loose.add(item.message);
  }

  if (e.validationItems.isEmpty) {
    final match = _questionNamedBy(e.message, questions);
    if (match != null) {
      byQuestion[match.id] = e.message;
    } else {
      loose.add(e.message);
    }
  }

  return ApplyErrors(
    byQuestion: byQuestion,
    coverLetter: coverLetter,
    general: loose.isEmpty ? null : loose.first,
  );
}

JobQuestion? _questionNamedBy(String message, List<JobQuestion> questions) {
  JobQuestion? best;
  for (final q in questions) {
    // The separator is part of the match, so "Notice period" cannot claim a
    // message about "Notice period in days".
    if (message.startsWith('${q.prompt} — ')) {
      if (best == null || q.prompt.length > best.prompt.length) best = q;
    }
  }
  return best;
}
