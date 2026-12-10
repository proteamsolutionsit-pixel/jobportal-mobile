/// `FacetsOut` — counts for the search filters.
///
/// Each group is counted with its **own** filter lifted and every other one
/// kept, so "Remote (14)" beside a ticked Remote box is the number of results
/// ticking it would give, not zero. A value missing from a group has nothing
/// live under the current filters; it is not a zero the server forgot.
library;

import 'wire.dart';

class JobFacets {
  const JobFacets({
    required this.track,
    required this.workMode,
    required this.jobType,
    required this.location,
  });

  /// Keyed by `skill_level`, in the portal's order (Fresher, Experienced,
  /// Unskilled); a track with nothing live is absent.
  final Map<String, int> track;
  final Map<String, int> workMode;
  final Map<String, int> jobType;

  /// The eight largest, largest first.
  final Map<String, int> location;

  static const empty = JobFacets(track: {}, workMode: {}, jobType: {}, location: {});

  factory JobFacets.fromWire(Wire w) => JobFacets(
        track: _counts(w, 'track'),
        workMode: _counts(w, 'work_mode'),
        jobType: _counts(w, 'job_type'),
        location: _counts(w, 'location'),
      );

  static JobFacets decode(Object? json) => JobFacets.fromWire(Wire.of(json, 'FacetsOut'));

  /// Required, and every value an integer. All four fields are declared
  /// without a default on the server, so an absent one is a contract change.
  static Map<String, int> _counts(Wire w, String field) {
    final raw = w.json[field];
    if (raw is! Map) {
      throw WireFormatException('${w.context}.$field', 'expected an object of counts', raw);
    }
    final out = <String, int>{};
    raw.forEach((k, v) {
      if (k is! String) {
        throw WireFormatException('${w.context}.$field', 'expected string keys', k);
      }
      if (v is int) {
        out[k] = v;
      } else if (v is double && v == v.truncateToDouble()) {
        out[k] = v.toInt();
      } else {
        throw WireFormatException('${w.context}.$field.$k', 'expected an integer', v);
      }
    });
    return Map.unmodifiable(out);
  }
}
