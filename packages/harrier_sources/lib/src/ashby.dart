import 'package:harrier_core/harrier_core.dart';

import 'company_board.dart';
import 'fetch.dart';

/// The Ashby job board of one company, through the public job posting API.
///
/// Endpoint: `https://api.ashbyhq.com/posting-api/job-board/<company>`. No key.
/// See docs/SOURCES.md.
final class AshbySource extends CompanyBoardSource {
  AshbySource({required super.client, required super.company}) : super(service: 'ashby');

  @override
  Future<List<Opportunity>> fetch() async {
    final url = Uri(
      scheme: 'https',
      host: 'api.ashbyhq.com',
      pathSegments: ['posting-api', 'job-board', company],
      queryParameters: {'includeCompensation': 'true'},
    );
    final body = asMap(await getBoard([url]), id, 'the response');
    return [
      for (final job in asList(body['jobs'], id, '`jobs`'))
        // Unlisted jobs are only for people who were sent the link.
        if (job is Map<String, Object?> && job['isListed'] != false) ?_map(job),
    ];
  }

  Opportunity? _map(Map<String, Object?> job) {
    final jobId = text(job['id']);
    final title = text(job['title']);
    final url = Uri.tryParse(text(job['jobUrl']) ?? '');
    if (jobId == null || title == null || url == null || !url.hasScheme) return null;

    final secondary = job['secondaryLocations'];
    final location = {
      ?_place(job),
      if (secondary is List<Object?>)
        for (final place in secondary.whereType<Map<String, Object?>>()) ?_place(place),
    }.join('; ');
    final description = text(job['descriptionPlain']);
    return Opportunity(
      source: id,
      externalId: jobId,
      kind: OpportunityKind.job,
      title: title,
      organization: company,
      url: url,
      description: description,
      contractType: job['employmentType'] == 'Contract' ? ContractType.contractor : ContractType.unknown,
      workModel: switch (job['workplaceType']) {
        'Remote' => WorkModel.remote,
        'Hybrid' => WorkModel.hybrid,
        'OnSite' => WorkModel.onsite,
        _ => workModelFromPlace(location, description),
      },
      location: text(location),
      pay: _pay(job['compensation']),
      publishedAt: DateTime.tryParse(text(job['publishedAt']) ?? ''),
      raw: withoutTexts(job, const {'descriptionHtml', 'descriptionPlain'}),
    );
  }

  /// The location as written, with its country when it does not name it.
  String? _place(Map<String, Object?> place) {
    final name = text(place['location']);
    final country = switch (place['address']) {
      {'postalAddress': {'addressCountry': final Object country}} => text(country),
      _ => null,
    };
    if (name == null || country == null || name.toLowerCase().contains(country.toLowerCase())) return name ?? country;
    return '$name, $country';
  }

  /// Several salaries mean one per place or level, and nothing says which one applies.
  Pay? _pay(Object? compensation) {
    if (compensation case {'summaryComponents': final List<Object?> components}) {
      final salaries = components.whereType<Map<String, Object?>>().where((c) => c['compensationType'] == 'Salary');
      if (salaries.length != 1) return null;
      final salary = salaries.single;
      return payFromRange(
        currency: text(salary['currencyCode']),
        min: salary['minValue'],
        max: salary['maxValue'],
        period: payPeriodFromInterval(text(salary['interval'])),
      );
    }
    return null;
  }
}
