/// Screening questions, the search query, facets and the share text.
library;

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobportal_mobile/core/errors/api_exception.dart';
import 'package:jobportal_mobile/data/models/facets.dart';
import 'package:jobportal_mobile/data/models/models.dart';
import 'package:jobportal_mobile/data/models/screening.dart';
import 'package:jobportal_mobile/data/models/wire.dart';
import 'package:jobportal_mobile/data/repositories/jobs_repository.dart';
import 'package:jobportal_mobile/features/jobseeker/jobs/share_job.dart';

ApiException _from422(Object body) => ApiException.from(DioException(
      requestOptions: RequestOptions(path: '/api/jobs/41/apply', method: 'POST'),
      type: DioExceptionType.badResponse,
      response: Response(
        requestOptions: RequestOptions(path: '/api/jobs/41/apply'),
        statusCode: 422,
        data: body,
      ),
    ));

/// One of each type, as `GET /api/jobs/{id}/questions` serialises them
/// (`JobQuestionOut`: options is always a list, empty for non-choice types).
final _questionsJson = [
  {'id': 1, 'prompt': 'Do you have a two-wheeler?', 'answer_type': 'yes_no', 'is_required': true, 'options': []},
  {'id': 2, 'prompt': 'Preferred shift', 'answer_type': 'single_choice', 'is_required': true, 'options': ['Day', 'Night']},
  {'id': 3, 'prompt': 'Languages', 'answer_type': 'multi_choice', 'is_required': false, 'options': ['English', 'Hindi', 'Kannada']},
  {'id': 4, 'prompt': 'Why this role?', 'answer_type': 'short_text', 'is_required': false, 'options': []},
  {'id': 5, 'prompt': 'Notice period', 'answer_type': 'number', 'is_required': false, 'options': []},
];

void main() {
  group('screening questions decode strictly', () {
    test('every answer type', () {
      final qs = JobQuestion.decodeList(_questionsJson);
      expect(qs.map((q) => q.answerType), [
        AnswerType.yesNo,
        AnswerType.singleChoice,
        AnswerType.multiChoice,
        AnswerType.shortText,
        AnswerType.number,
      ]);
      expect(qs[1].options, ['Day', 'Night']);
      expect(qs[0].isRequired, isTrue);
      expect(qs[0].options, isEmpty);
    });

    test('an unknown answer type is a contract change, not a text box', () {
      expect(
        () => JobQuestion.decodeList([
          {..._questionsJson.first, 'answer_type': 'date'},
        ]),
        throwsA(isA<WireFormatException>()),
      );
    });

    test('a missing is_required throws rather than defaulting', () {
      final bad = Map<String, dynamic>.of(_questionsJson.first)..remove('is_required');
      expect(() => JobQuestion.decodeList([bad]), throwsA(isA<WireFormatException>()));
    });

    test('options must be strings', () {
      expect(
        () => JobQuestion.decodeList([
          {..._questionsJson[1], 'options': [1, 2]},
        ]),
        throwsA(isA<WireFormatException>()),
      );
    });
  });

  group('the answers body', () {
    final qs = JobQuestion.decodeList(_questionsJson);

    test('one entry per question, values always a list', () {
      final body = answersBody(qs, {
        1: ['yes'],
        2: ['Night'],
        // ticked out of order: sent in the recruiter's order
        3: ['Kannada', 'English'],
        4: ['  I like the team  '],
        5: ['30'],
      });
      expect(body, [
        {'question_id': 1, 'values': ['yes']},
        {'question_id': 2, 'values': ['Night']},
        {'question_id': 3, 'values': ['English', 'Kannada']},
        {'question_id': 4, 'values': ['I like the team']},
        {'question_id': 5, 'values': ['30']},
      ]);
    });

    test('a skipped question is sent empty, not left out', () {
      final body = answersBody(qs, {1: ['no'], 2: ['Day'], 4: ['   ']});
      expect(body.map((a) => a['question_id']), [1, 2, 3, 4, 5]);
      expect(body[2]['values'], isEmpty);
      expect(body[3]['values'], isEmpty, reason: 'blank text is no answer');
    });

    test('required questions left empty are named', () {
      expect(unansweredRequired(qs, {}), {1, 2});
      expect(unansweredRequired(qs, {1: ['yes'], 2: ['  ']}), {2});
      expect(unansweredRequired(qs, {1: ['yes'], 2: ['Day']}), isEmpty);
    });
  });

  group('a refused application is attached to its question', () {
    final qs = JobQuestion.decodeList(_questionsJson);

    test("answers_for's sentence names the question by its prompt", () {
      final e = _from422({'detail': 'Notice period — enter a number.'});
      final out = applyErrorsFrom(e, qs);
      expect(out.byQuestion, {5: 'Notice period — enter a number.'});
      expect(out.general, isNull);
    });

    test('pydantic loc is read by answer index, not by field name', () {
      final e = _from422({
        'detail': [
          {
            'loc': ['body', 'answers', 3, 'values', 0],
            'msg': 'Keep this under 500 characters.',
            'type': 'string_too_long',
          },
          {
            'loc': ['body', 'cover_letter'],
            'msg': 'Keep the note under 5000 characters.',
            'type': 'string_too_long',
          },
        ],
      });
      expect(e.validationItems.first.loc, ['body', 'answers', 3, 'values', 0]);
      final out = applyErrorsFrom(e, qs);
      expect(out.byQuestion, {4: 'Keep this under 500 characters.'});
      expect(out.coverLetter, 'Keep the note under 5000 characters.');
    });

    test('a message about no question is shown above the button', () {
      final e = _from422({'detail': 'Something else went wrong.'});
      final out = applyErrorsFrom(e, qs);
      expect(out.byQuestion, isEmpty);
      expect(out.general, 'Something else went wrong.');
    });
  });

  group('the search query', () {
    test('salary is sent in lakhs, the unit the route takes', () {
      final q = const JobQuery(minSalary: 5, maxSalary: 12.5).toQuery(page: 1, perPage: 20);
      expect(q['min_salary'], 5);
      expect(q['max_salary'], 12.5);
    });

    test('sort, role level, company and skills', () {
      final q = const JobQuery(
        sort: 'relevance',
        skillLevels: ['fresher', 'unskilled'],
        company: '  Infosys ',
        skills: ['SQL', 'Tally'],
      ).toQuery(page: 2, perPage: 20);
      expect(q['sort'], 'relevance');
      expect(q['skill_levels'], ['fresher', 'unskilled']);
      expect(q['company'], 'Infosys');
      expect(q['skills'], ['SQL', 'Tally']);
      expect(jobSortValues, ['recent', 'salary', 'relevance']);
    });

    test('copyWith clears a field given null and keeps one left out', () {
      const q = JobQuery(minSalary: 8, maxSalary: 20, postedWithin: 7, company: 'Acme');
      final cleared = q.copyWith(minSalary: null, company: null);
      expect(cleared.minSalary, isNull);
      expect(cleared.company, isNull);
      expect(cleared.maxSalary, 20);
      expect(cleared.postedWithin, 7);
    });

    test('a company name counts as a filter', () {
      expect(const JobQuery(company: 'Acme').hasFilters, isTrue);
      expect(const JobQuery(company: 'Acme').filterCount, 1);
      expect(const JobQuery(company: '  ').hasFilters, isFalse);
    });

    test('clearing filters keeps the words and the sort', () {
      const q = JobQuery(q: 'sap', sort: 'salary', skills: ['abap'], maxSalary: 10);
      final c = q.copyWith(clearFilters: true);
      expect(c.q, 'sap');
      expect(c.sort, 'salary');
      expect(c.hasFilters, isFalse);
    });
  });

  group('facets', () {
    test('the live payload decodes', () {
      final f = JobFacets.decode(
        jsonDecode(File('test/fixtures/live/facets.json').readAsStringSync()),
      );
      expect(f.track, {'experienced': 2, 'unskilled': 1});
      expect(f.workMode['onsite'], 3);
      expect(f.location.keys, containsAll(['Bengaluru', 'Chennai', 'Mumbai']));
    });

    test('a missing group throws rather than reading as no counts', () {
      expect(
        () => JobFacets.decode({'track': {}, 'work_mode': {}, 'job_type': {}}),
        throwsA(isA<WireFormatException>()),
      );
    });

    test('a count that is not a number throws', () {
      expect(
        () => JobFacets.decode({
          'track': {'fresher': '2'},
          'work_mode': {},
          'job_type': {},
          'location': {},
        }),
        throwsA(isA<WireFormatException>()),
      );
    });
  });

  group('share text', () {
    JobOut job({String? company}) => JobOut.decode({
          'id': 41,
          'title': 'Senior Accountant',
          'slug': 'job-41',
          'description': 'Own the monthly close.',
          'location': 'Bengaluru',
          'min_experience': 3,
          'hide_salary': false,
          'skill_level': 'experienced',
          'job_type': 'full_time',
          'work_mode': 'onsite',
          'vacancies': 1,
          'status': 'active',
          'company': company == null ? null : {'id': 2, 'name': company},
        });

    test('title, company, place and the public link', () {
      final url = jobShareUrl(41, base: 'https://jobsflood.com/');
      expect(url, 'https://jobsflood.com/jobs/41');
      expect(
        jobShareText(job(company: 'Acme Ltd'), url: url),
        'Senior Accountant at Acme Ltd (Bengaluru)\nhttps://jobsflood.com/jobs/41',
      );
      expect(jobShareSubject(job(company: 'Acme Ltd')), 'Senior Accountant at Acme Ltd');
    });

    test('no company is left out, not called "Confidential"', () {
      expect(
        jobShareText(job(), url: 'https://jobsflood.com/jobs/41'),
        'Senior Accountant (Bengaluru)\nhttps://jobsflood.com/jobs/41',
      );
    });
  });
}
