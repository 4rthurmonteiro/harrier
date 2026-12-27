import 'package:harrier_core/harrier_core.dart';

import 'company_board.dart';
import 'fetch.dart';
import 'text.dart';

/// The Greenhouse job board of one company, through the public Job Board API.
///
/// Endpoint: `https://boards-api.greenhouse.io/v1/boards/<company>/jobs`. No
/// key. See docs/SOURCES.md.
final class GreenhouseSource extends CompanyBoardSource {
  GreenhouseSource({required super.client, required super.company}) : super(service: 'greenhouse');

  @override
  Future<List<Opportunity>> fetch() async {
    final url = Uri(
      scheme: 'https',
      host: 'boards-api.greenhouse.io',
      pathSegments: ['v1', 'boards', company, 'jobs'],
      queryParameters: {'content': 'true', 'pay_transparency': 'true'},
    );
    final body = asMap(await getBoard([url]), id, 'the response');
    return [
      for (final job in asList(body['jobs'], id, '`jobs`'))
        if (job is Map<String, Object?>) ?_map(job),
    ];
  }

  Opportunity? _map(Map<String, Object?> job) {
    final jobId = text(job['id']);
    final title = text(job['title']);
    final url = Uri.tryParse(text(job['absolute_url']) ?? '');
    if (jobId == null || title == null || url == null || !url.hasScheme) return null;

    final location = switch (job['location']) {
      {'name': final Object name} => text(name),
      _ => null,
    };
    // The HTML comes with its own tags escaped.
    final content = text(job['content']);
    final description = content == null ? null : text(htmlToText(decodeEntities(content)));
    return Opportunity(
      source: id,
      externalId: jobId,
      kind: OpportunityKind.job,
      title: title,
      organization: text(job['company_name']) ?? company,
      url: url,
      description: description,
      workModel: workModelFromPlace(location, description),
      location: location,
      pay: _pay(job['pay_input_ranges']),
      deadline: DateTime.tryParse(text(job['application_deadline']) ?? ''),
      publishedAt: DateTime.tryParse(text(job['first_published']) ?? ''),
      raw: withoutTexts(job, const {'content', 'pay_input_ranges', 'data_compliance'}),
    );
  }

  /// Several ranges mean one per place, and nothing says which one applies.
  Pay? _pay(Object? ranges) {
    if (ranges case [{'currency_type': final String currency} && final Map<String, Object?> range]) {
      num? amount(String key) => switch (range[key]) {
        final num cents => cents % 100 == 0 ? cents ~/ 100 : cents / 100,
        _ => null,
      };
      final (min, max) = (amount('min_cents'), amount('max_cents'));
      return payFromRange(
        currency: currency,
        min: min,
        max: max,
        period: payPeriodIn(text(range['title']) ?? '', currency: currency, highest: max ?? min ?? 0),
      );
    }
    return null;
  }
}
