import 'package:harrier_core/harrier_core.dart';
import 'package:http/http.dart' as http;

import 'fetch.dart';
import 'text.dart';

/// Remotive public API: remote jobs, published here 24 hours after Remotive.
///
/// Endpoint: `https://remotive.com/api/remote-jobs`. No key. Terms in the
/// response: link back to Remotive and name it as the source, and call it at
/// most four times a day. Harrier calls it once. See docs/SOURCES.md.
final class RemotiveSource implements Source {
  RemotiveSource({required this._client});

  final http.Client _client;

  static final endpoint = Uri.parse('https://remotive.com/api/remote-jobs');

  @override
  String get id => 'remotive';

  @override
  String get name => 'Remotive';

  @override
  Future<List<Opportunity>> fetch() async {
    final body = asMap(await getJson(_client, endpoint, source: id), id, 'the response');
    final jobs = asList(body['jobs'], id, '`jobs`');
    return [
      for (final job in jobs)
        if (job is Map<String, Object?> && job['id'] != null && job['title'] != null) _map(job),
    ];
  }

  Opportunity _map(Map<String, Object?> job) {
    final type = text(job['job_type']);
    final description = text(job['description']);
    final published = text(job['publication_date']);
    return Opportunity(
      source: id,
      externalId: text(job['id']),
      kind: type == 'freelance' ? OpportunityKind.gig : OpportunityKind.job,
      title: decodeEntities(text(job['title'])!),
      organization: text(job['company_name']),
      url: Uri.parse(text(job['url']) ?? 'https://remotive.com/remote-jobs/${job['id']}'),
      description: description == null ? null : htmlToText(description),
      contractType: switch (type) {
        'contract' => ContractType.contractor,
        'freelance' => ContractType.freelance,
        _ => ContractType.unknown,
      },
      workModel: WorkModel.remote,
      location: text(job['candidate_required_location']),
      pay: parseSalaryText(text(job['salary'])),
      // Published without a time zone; Remotive serves it in UTC.
      publishedAt: published == null ? null : DateTime.tryParse(published.endsWith('Z') ? published : '${published}Z'),
      raw: job,
    );
  }
}
