import 'package:harrier_core/harrier_core.dart';

import 'company_board.dart';
import 'fetch.dart';
import 'text.dart';

/// The Lever job site of one company, through the public Postings API.
///
/// Endpoint: `https://api.lever.co/v0/postings/<company>?mode=json`, or
/// `api.eu.lever.co` for companies hosted in Europe. No key. See
/// docs/SOURCES.md.
final class LeverSource extends CompanyBoardSource {
  LeverSource({required super.client, required super.company}) : super(service: 'lever');

  @override
  Future<List<Opportunity>> fetch() async {
    final postings = await getBoard([
      for (final host in const ['api.lever.co', 'api.eu.lever.co'])
        Uri(scheme: 'https', host: host, pathSegments: ['v0', 'postings', company], queryParameters: {'mode': 'json'}),
    ]);
    return [
      for (final posting in asList(postings, id, 'the response'))
        if (posting is Map<String, Object?>) ?_map(posting),
    ];
  }

  Opportunity? _map(Map<String, Object?> posting) {
    final postingId = text(posting['id']);
    final title = text(posting['text']);
    final url = Uri.tryParse(text(posting['hostedUrl']) ?? '');
    if (postingId == null || title == null || url == null || !url.hasScheme) return null;

    final categories = posting['categories'];
    final (commitment, location) = categories is Map<String, Object?>
        ? (
            text(categories['commitment'])?.toLowerCase() ?? '',
            switch (categories['allLocations']) {
              final List<Object?> all when all.isNotEmpty => all.join('; '),
              _ => text(categories['location']),
            },
          )
        : ('', null);
    final description = _description(posting);
    final created = posting['createdAt'];
    return Opportunity(
      source: id,
      externalId: postingId,
      kind: OpportunityKind.job,
      title: title,
      organization: company,
      url: url,
      description: description,
      // The commitment is free text, chosen by each company.
      contractType: commitment.contains('freelance')
          ? ContractType.freelance
          : commitment.contains('contract')
          ? ContractType.contractor
          : ContractType.unknown,
      workModel: switch (text(posting['workplaceType'])) {
        'remote' => WorkModel.remote,
        'hybrid' => WorkModel.hybrid,
        'onsite' || 'on-site' => WorkModel.onsite,
        _ => workModelFromPlace(location, description),
      },
      location: location,
      pay: switch (posting['salaryRange']) {
        final Map<String, Object?> range => payFromRange(
          currency: text(range['currency']),
          min: range['min'],
          max: range['max'],
          period: payPeriodFromInterval(text(range['interval'])),
        ),
        _ => null,
      },
      publishedAt: created is int ? DateTime.fromMillisecondsSinceEpoch(created, isUtc: true) : null,
      raw: withoutTexts(posting, const {
        'description',
        'descriptionPlain',
        'descriptionBody',
        'descriptionBodyPlain',
        'opening',
        'openingPlain',
        'additional',
        'additionalPlain',
        'lists',
      }),
    );
  }

  /// The introduction, the titled lists (requirements and so on) and the closing text.
  String? _description(Map<String, Object?> posting) {
    final lists = posting['lists'];
    return text(
      [
        ?text(posting['descriptionPlain']),
        if (lists is List<Object?>)
          for (final list in lists.whereType<Map<String, Object?>>())
            [?text(list['text']), htmlToText(text(list['content']) ?? '')].join('\n'),
        ?text(posting['additionalPlain']),
      ].join('\n\n'),
    );
  }
}
