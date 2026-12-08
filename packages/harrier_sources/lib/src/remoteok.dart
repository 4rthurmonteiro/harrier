import 'package:harrier_core/harrier_core.dart';
import 'package:http/http.dart' as http;

import 'fetch.dart';
import 'text.dart';

/// Remote OK public API: the latest remote jobs, about a hundred per request.
///
/// Endpoint: `https://remoteok.com/api`. No key. The first item of the list is
/// a legal notice: link back to the job on Remote OK and name Remote OK as the
/// source. The digest does both. See docs/SOURCES.md.
final class RemoteOkSource implements Source {
  RemoteOkSource({required this._client});

  final http.Client _client;

  static final endpoint = Uri.parse('https://remoteok.com/api');

  @override
  String get id => 'remoteok';

  @override
  String get name => 'Remote OK';

  @override
  Future<List<Opportunity>> fetch() async {
    final items = asList(await getJson(_client, endpoint, source: id), id, 'the response');
    return [
      for (final item in items)
        if (item is Map<String, Object?> && item['id'] != null && item['position'] != null) _map(item),
    ];
  }

  Opportunity _map(Map<String, Object?> job) {
    final min = job['salary_min'];
    final max = job['salary_max'];
    final low = min is num && min > 0 ? min : null;
    final high = max is num && max > 0 ? max : null;
    final description = text(job['description']);
    return Opportunity(
      source: id,
      externalId: text(job['id']),
      kind: OpportunityKind.job,
      title: decodeEntities(text(job['position'])!),
      organization: text(job['company']),
      url: Uri.parse(text(job['url']) ?? 'https://remoteok.com/remote-jobs/${job['id']}'),
      description: description == null ? null : htmlToText(description),
      workModel: WorkModel.remote,
      location: text(job['location']),
      // Remote OK publishes yearly salaries in USD.
      pay: low == null && high == null
          ? null
          : Pay(currency: 'USD', min: low ?? high, max: high ?? low, period: PayPeriod.year),
      publishedAt: DateTime.tryParse(text(job['date']) ?? ''),
      raw: job,
    );
  }
}
