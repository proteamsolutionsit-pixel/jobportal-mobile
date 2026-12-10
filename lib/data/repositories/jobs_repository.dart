/// Jobs: listing, search, detail, save, apply, suggestions.
library;

import '../../core/network/api_client.dart';
import '../models/facets.dart';
import '../models/models.dart';
import '../models/screening.dart';

/// `GET /api/jobs?sort=` — the three the server orders by (`api/jobs.py::SORTS`),
/// labelled as the web's "Sort by" box labels them. "Most applied" is spelled
/// `relevance` on the wire because that is what the PHP build called it. An
/// unknown value falls back to recent on the server rather than erroring.
const jobSortValues = ['recent', 'salary', 'relevance'];
const jobSortLabels = {
  'recent': 'Most recent',
  'salary': 'Highest salary',
  'relevance': 'Most applied',
};

/// The filter set the search screen holds.
///
/// **The plural forms are used and the singular ones are not.** `GET /api/jobs`
/// declares both (`location` and `locations[]`, `work_mode` and `work_modes[]`,
/// and so on); the plurals are the newer multi-select filters. Sending both in
/// one request is untested and the precedence is undocumented — task MOB-B-002
/// asks the backend to state it. Until then this sends exactly one family.
///
/// **Salary is in lakhs a year**, the unit `min_salary` / `max_salary` take on
/// this route (`_filter_clauses` multiplies by 100,000 and annualises the
/// posting's own figure). Rupees here would be refused outright — the server
/// caps both at 10,000.
class JobQuery {
  const JobQuery({
    this.q,
    this.locations = const [],
    this.workModes = const [],
    this.jobTypes = const [],
    this.skillLevels = const [],
    this.skills = const [],
    this.companyIds = const [],
    this.company,
    this.expMin,
    this.expMax,
    this.minSalary,
    this.maxSalary,
    this.postedWithin,
    this.sort,
  });

  final String? q;
  final List<String> locations;
  final List<String> workModes;
  final List<String> jobTypes;
  final List<String> skillLevels;

  /// Every one must be on the posting (AND, not OR).
  final List<String> skills;
  final List<int> companyIds;

  /// A company **name**, matched as text — the web's company box.
  final String? company;
  final int? expMin;
  final int? expMax;

  /// Lakhs a year.
  final double? minSalary;

  /// Lakhs a year.
  final double? maxSalary;

  /// Days.
  final int? postedWithin;

  /// One of [jobSortValues]; null is the server's default, `recent`.
  final String? sort;

  bool get _hasCompany => company != null && company!.trim().isNotEmpty;

  bool get hasFilters =>
      locations.isNotEmpty ||
      workModes.isNotEmpty ||
      jobTypes.isNotEmpty ||
      skillLevels.isNotEmpty ||
      skills.isNotEmpty ||
      companyIds.isNotEmpty ||
      _hasCompany ||
      expMin != null ||
      expMax != null ||
      minSalary != null ||
      maxSalary != null ||
      postedWithin != null;

  int get filterCount => [
        locations.isNotEmpty,
        workModes.isNotEmpty,
        jobTypes.isNotEmpty,
        skillLevels.isNotEmpty,
        skills.isNotEmpty,
        companyIds.isNotEmpty || _hasCompany,
        expMin != null || expMax != null,
        minSalary != null || maxSalary != null,
        postedWithin != null,
      ].where((e) => e).length;

  Map<String, dynamic> toQuery({required int page, required int perPage}) => {
        'page': page,
        'per_page': perPage,
        if (q != null && q!.trim().isNotEmpty) 'q': q!.trim(),
        if (locations.isNotEmpty) 'locations': locations,
        if (workModes.isNotEmpty) 'work_modes': workModes,
        if (jobTypes.isNotEmpty) 'job_types': jobTypes,
        if (skillLevels.isNotEmpty) 'skill_levels': skillLevels,
        if (skills.isNotEmpty) 'skills': skills,
        if (companyIds.isNotEmpty) 'company_id': companyIds,
        if (_hasCompany) 'company': company!.trim(),
        if (expMin != null) 'exp_min': expMin,
        if (expMax != null) 'exp_max': expMax,
        if (minSalary != null) 'min_salary': _lakhs(minSalary!),
        if (maxSalary != null) 'max_salary': _lakhs(maxSalary!),
        if (postedWithin != null) 'posted_within': postedWithin,
        if (sort != null) 'sort': sort,
      };

  /// `8` rather than `8.0` for a whole number — the same figure, and the
  /// form the web's own links carry.
  static num _lakhs(double v) => v == v.truncateToDouble() ? v.toInt() : v;

  static const _keep = Object();

  /// Copy with changes. **Passing `null` to a nullable field clears it**;
  /// leaving it out keeps it. (The previous signature could not clear one at
  /// all: sliding the salary back to "Any" kept the old figure.)
  JobQuery copyWith({
    Object? q = _keep,
    List<String>? locations,
    List<String>? workModes,
    List<String>? jobTypes,
    List<String>? skillLevels,
    List<String>? skills,
    List<int>? companyIds,
    Object? company = _keep,
    Object? expMin = _keep,
    Object? expMax = _keep,
    Object? minSalary = _keep,
    Object? maxSalary = _keep,
    Object? postedWithin = _keep,
    Object? sort = _keep,
    bool clearFilters = false,
  }) {
    T? pick<T>(Object? given, T? current) =>
        identical(given, _keep) ? current : given as T?;

    final nextQ = pick<String>(q, this.q);
    final nextSort = pick<String>(sort, this.sort);
    if (clearFilters) return JobQuery(q: nextQ, sort: nextSort);
    return JobQuery(
      q: nextQ,
      locations: locations ?? this.locations,
      workModes: workModes ?? this.workModes,
      jobTypes: jobTypes ?? this.jobTypes,
      skillLevels: skillLevels ?? this.skillLevels,
      skills: skills ?? this.skills,
      companyIds: companyIds ?? this.companyIds,
      company: pick<String>(company, this.company),
      expMin: pick<int>(expMin, this.expMin),
      expMax: pick<int>(expMax, this.expMax),
      minSalary: pick<double>(minSalary, this.minSalary),
      maxSalary: pick<double>(maxSalary, this.maxSalary),
      postedWithin: pick<int>(postedWithin, this.postedWithin),
      sort: nextSort,
    );
  }
}

class JobsRepository {
  const JobsRepository(this._api);
  final ApiClient _api;

  Future<JobListOut> search(JobQuery query, {int page = 1, int perPage = 20}) async {
    final json = await _api.get<Map<String, dynamic>>(
      '/api/jobs',
      query: query.toQuery(page: page, perPage: perPage),
    );
    return JobListOut.decode(json);
  }

  Future<JobOut> detail(int jobId) async {
    final json = await _api.get<Map<String, dynamic>>('/api/jobs/$jobId');
    return JobOut.decode(json);
  }

  /// `GET /api/jobs/{id}/state` — whether this seeker has applied or saved.
  /// Separate from the posting so a signed-out reader can still see the job.
  Future<JobStateOut> state(int jobId) async {
    final json = await _api.get<Map<String, dynamic>>('/api/jobs/$jobId/state');
    return JobStateOut.decode(json);
  }

  Future<List<JobOut>> similar(int jobId) async {
    final json = await _api.get<dynamic>('/api/jobs/$jobId/similar');
    final list = json is Map ? json['items'] : json;
    if (list is! List) return const [];
    return list.map(JobOut.decode).toList(growable: false);
  }

  /// **A toggle, not an idempotent set.** Calling it twice unsaves.
  Future<SavedToggleOut> toggleSaved(int jobId) async {
    final json = await _api.post<Map<String, dynamic>>('/api/jobs/$jobId/save');
    return SavedToggleOut.decode(json);
  }

  /// `POST /api/jobs/{id}/apply` — **the route the web client uses.**
  ///
  /// `POST /api/applications` is a second path to the same thing with no
  /// consumer; using it would mean a business-rule change could land on one
  /// client and not the other. Task MOB-B-003 asks for it to be removed or
  /// documented as an alias.
  ///
  /// **Never retried blindly.** A retry after a 500 can produce a second
  /// application row if the first partially succeeded, and applying twice is not
  /// something the candidate can undo — `has_applied` counts a row whatever its
  /// stage.
  ///
  /// [questions] and [answers] are the posting's screening questions and what
  /// the reader gave; see [answersBody] for the shape. A job that asks nothing
  /// sends no `answers` key at all, which the server reads as `[]`.
  Future<MyApplicationOut> apply(
    int jobId, {
    String? coverLetter,
    List<JobQuestion> questions = const [],
    Map<int, List<String>> answers = const {},
  }) async {
    final json = await _api.post<Map<String, dynamic>>(
      '/api/jobs/$jobId/apply',
      body: {
        if (coverLetter != null && coverLetter.trim().isNotEmpty)
          'cover_letter': coverLetter.trim(),
        if (questions.isNotEmpty) 'answers': answersBody(questions, answers),
      },
    );
    return MyApplicationOut.decode(json);
  }

  /// `GET /api/jobs/{id}/promo-image?format=` — the server-rendered PNG the
  /// web's share panel offers. Public exactly when the job is, and it masks a
  /// hidden salary itself. [format] is `landscape` (1200x630, link previews),
  /// `square` or `story`.
  Future<List<int>> promoImage(int jobId, {String format = 'landscape'}) =>
      _api.getBytes('/api/jobs/$jobId/promo-image', query: {'format': format});

  /// `GET /api/jobs/{id}/questions` — the posting's screening questions, in
  /// the recruiter's order. Public, and empty for almost every posting.
  Future<List<JobQuestion>> questions(int jobId) async {
    final json = await _api.get<dynamic>('/api/jobs/$jobId/questions');
    return JobQuestion.decodeList(json);
  }

  /// The home rail. **`/api/home/jobs`, not `/api/jobs?per_page=8`** — the
  /// latter is a filterless public listing that cannot know about the admin's
  /// curation (`is_featured`, `featured_rank`), which is why the chosen order
  /// once had no route to the page it was chosen for.
  Future<List<JobOut>> homeJobs() async {
    final json = await _api.get<dynamic>('/api/home/jobs');
    final list = json is Map ? (json['items'] ?? json['jobs']) : json;
    if (list is! List) return const [];
    return list.map(JobOut.decode).toList(growable: false);
  }

  /// `GET /api/jobs/facets` — counts for the filter options, **under the same
  /// filters as the list** (each group counted with its own filter lifted).
  /// Paging and sort are not filters, so they are not sent.
  Future<JobFacets> facets(JobQuery query) async {
    final params = query.toQuery(page: 1, perPage: 1)
      ..remove('page')
      ..remove('per_page')
      ..remove('sort');
    final json = await _api.get<Map<String, dynamic>>('/api/jobs/facets', query: params);
    return JobFacets.decode(json);
  }

  // --- suggestions ---------------------------------------------------------
  // Public endpoints, deliberately: the seeker's search box is on the
  // signed-out landing page, so a suggester behind a session is one that only
  // works after you sign in. Budget is 2 SQL statements and ~6 ms per
  // keystroke, so DEBOUNCE — do not fan out.

  Future<List<Suggestion>> suggestLocations(String term) async {
    if (term.trim().length < 2) return const [];
    final json = await _api.get<dynamic>(
      '/api/suggest/locations',
      query: {'q': term.trim()},
    );
    return Suggestion.decodeList(json);
  }

  /// Qualifications — the vocabulary recruiter search filters on, so picking
  /// one here is what makes a profile turn up under that filter. Offered,
  /// never enforced: a degree the list has not heard of still saves.
  Future<List<Suggestion>> suggestEducation(String term) async {
    if (term.trim().length < 2) return const [];
    final json = await _api.get<dynamic>(
      '/api/suggest/education',
      query: {'q': term.trim(), 'limit': 25},
    );
    return decodeEducationSuggestions(json);
  }

  /// Specialisations, narrowed by the [degree] already typed (loosely, and
  /// never to an empty list — an unrecognised degree falls back to them all).
  Future<List<Suggestion>> suggestSpecializations(
    String term, {
    String degree = '',
  }) async {
    if (term.trim().length < 2) return const [];
    final json = await _api.get<dynamic>(
      '/api/suggest/specializations',
      query: {
        'q': term.trim(),
        if (degree.trim().isNotEmpty) 'degree': degree.trim(),
        'limit': 25,
      },
    );
    return decodeSpecializationSuggestions(json);
  }

  Future<List<Suggestion>> suggestTitles(String term) async {
    if (term.trim().length < 2) return const [];
    final json = await _api.get<dynamic>(
      '/api/suggest/titles',
      query: {'q': term.trim()},
    );
    return Suggestion.decodeList(json);
  }
}
