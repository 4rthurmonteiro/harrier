import 'package:harrier_core/harrier_core.dart';
import 'package:http/http.dart' as http;

import 'fetch.dart';

/// Services that host the public job board of a company, by the first part of the source id.
const _services = {'greenhouse': 'Greenhouse', 'lever': 'Lever', 'ashby': 'Ashby'};

/// The public job board of one watched company.
///
/// Each company is a source of its own, like `greenhouse:acme`, so one that
/// fails is reported by name and does not hold back the others.
abstract base class CompanyBoardSource implements Source {
  CompanyBoardSource({required this.client, required this.service, required this.company});

  final http.Client client;

  /// Service id, like `greenhouse`.
  final String service;

  /// The company as written in the address of its board.
  final String company;

  @override
  String get id => '$service:$company';

  @override
  String get name => companyBoardName(id)!;

  /// Gets the board from the first of [urls] that has it.
  Future<Object?> getBoard(List<Uri> urls) async {
    for (final url in urls) {
      try {
        return await getJson(client, url, source: id);
      } on SourceException catch (error) {
        if (error.statusCode != 404) rethrow;
      }
    }
    throw SourceException(
      id,
      '${_services[service]} has no job board called `$company`. Check `watched_companies` in the criteria file',
      statusCode: 404,
    );
  }
}

/// The name shown for the source id of a company board, like `Greenhouse (acme)`,
/// or null when [id] is not one.
String? companyBoardName(String id) {
  final separator = id.indexOf(':');
  final service = separator < 0 ? null : _services[id.substring(0, separator)];
  return service == null ? null : '$service (${id.substring(separator + 1)})';
}

/// The work model of a posting on a service that does not say it.
///
/// Remote jobs carry the word in the location. A job that only names a place
/// is at that place, unless the text offers remote work, which leaves it
/// unknown. Other mentions do not count: many texts talk about remote teams or
/// hybrid pricing.
WorkModel workModelFromPlace(String? location, String? description) {
  final place = location?.toLowerCase() ?? '';
  if (place.contains('remot')) return WorkModel.remote;
  if (place.contains('hybrid')) return WorkModel.hybrid;
  if (place.isEmpty || description == null) return WorkModel.unknown;
  if (_offersRemote.hasMatch(description)) return WorkModel.unknown;
  return _hybridWork.hasMatch(description) ? WorkModel.hybrid : WorkModel.onsite;
}

final _offersRemote = RegExp(
  r'\b(?:fully|100%|are|is|be|or|work|open to) remote\b|'
  r'\bremote(?:ly)?[- ](?:role|position|job|first|eligible|within|in|on|from)\b|'
  r'\bwork from (?:home|anywhere)\b',
  caseSensitive: false,
);

final _hybridWork = RegExp(
  r'\bhybrid (?:work|policy|role|position|schedule|basis|baseline|setup|arrangement)',
  caseSensitive: false,
);

/// Pay from amounts published as numbers, or null when there are none.
Pay? payFromRange({required String? currency, Object? min, Object? max, required PayPeriod period}) {
  final low = min is num && min > 0 ? min : null;
  final high = max is num && max > 0 ? max : null;
  if (currency == null || (low == null && high == null)) return null;
  return Pay(currency: currency.toUpperCase(), min: low ?? high, max: high ?? low, period: period);
}

/// Reads an interval like Lever's `per-year-salary` or Ashby's `1 YEAR`.
PayPeriod payPeriodFromInterval(String? interval) {
  final match = RegExp(r'^(?:per-|1 )(hour|day|week|month|year)\b', caseSensitive: false).firstMatch(interval ?? '');
  return match == null ? PayPeriod.unknown : PayPeriod.values.byName(match[1]!.toLowerCase());
}

/// The posting without its long texts, which are already in the description.
Map<String, Object?> withoutTexts(Map<String, Object?> job, Set<String> keys) => {
  for (final MapEntry(:key, :value) in job.entries)
    if (!keys.contains(key)) key: value,
};
