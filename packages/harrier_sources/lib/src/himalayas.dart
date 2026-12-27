import 'package:harrier_core/harrier_core.dart';
import 'package:http/http.dart' as http;

import 'fetch.dart';
import 'text.dart';

/// Himalayas public search API: remote jobs open to a country, newest first.
///
/// Endpoint: `https://himalayas.app/jobs/api/search`. No key needed; a free key
/// only raises rate limits. Pages hold up to 20 jobs, so Harrier walks pages
/// until jobs are older than [lookback], up to [maxPages]. A country filter
/// includes worldwide roles. Terms: use `applicationLink` unchanged for apply
/// links, name Himalayas as the source, and do not pass jobs on to other job
/// boards. See docs/SOURCES.md.
final class HimalayasSource implements Source {
  HimalayasSource({
    required this._client,
    this.country = 'BR',
    this.lookback = const Duration(days: 2),
    this.maxPages = 10,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final http.Client _client;
  final DateTime Function() _clock;

  /// ISO country code the jobs must be open to, or null for worldwide jobs only.
  final String? country;

  /// How far back to collect. A daily run needs a little more than a day.
  final Duration lookback;

  final int maxPages;

  @override
  String get id => 'himalayas';

  @override
  String get name => 'Himalayas';

  Uri pageUrl(int page) => Uri.https('himalayas.app', '/jobs/api/search', {
    if (country != null) 'country': country else 'worldwide': 'true',
    'sort': 'recent',
    'ai_training': 'hide',
    'page': '$page',
  });

  @override
  Future<List<Opportunity>> fetch() async {
    final since = _clock().toUtc().subtract(lookback);
    final seen = <String>{};
    final opportunities = <Opportunity>[];
    for (var page = 1; page <= maxPages; page++) {
      final body = asMap(await getJson(_client, pageUrl(page), source: id), id, 'the response');
      final jobs = asList(body['jobs'], id, '`jobs`');
      if (jobs.isEmpty) break;
      var older = false;
      for (final job in jobs.whereType<Map<String, Object?>>()) {
        final opportunity = _map(job);
        if (opportunity == null) continue;
        final published = opportunity.publishedAt;
        if (published != null && published.isBefore(since)) {
          older = true;
          continue;
        }
        // Results can shift between pages: deduplicate on guid.
        if (seen.add(opportunity.externalId!)) opportunities.add(opportunity);
      }
      if (older) break;
    }
    return opportunities;
  }

  Opportunity? _map(Map<String, Object?> job) {
    final guid = text(job['guid']);
    final title = text(job['title']);
    final link = text(job['applicationLink']) ?? guid;
    if (guid == null || title == null || link == null) return null;

    final restrictions = (job['locationRestrictions'] as List?)?.map((place) => '$place').toList() ?? const [];
    final type = text(job['employmentType']);
    final description = text(job['description']);
    return Opportunity(
      source: id,
      externalId: guid,
      kind: OpportunityKind.job,
      title: decodeEntities(title),
      organization: text(job['companyName']),
      url: Uri.parse(link),
      description: description == null ? null : htmlToText(description),
      contractType: type == 'Contractor' ? ContractType.contractor : ContractType.unknown,
      workModel: WorkModel.remote,
      location: restrictions.isEmpty ? 'Worldwide' : restrictions.join(', '),
      pay: _pay(job),
      deadline: _epoch(job['expiryDate']),
      publishedAt: _epoch(job['pubDate']),
      raw: job,
    );
  }

  Pay? _pay(Map<String, Object?> job) {
    final min = job['minSalary'];
    final max = job['maxSalary'];
    final currency = text(job['currency']);
    if (currency == null || (min is! num && max is! num)) return null;
    final low = min is num ? min : max as num;
    final high = max is num ? max : low;
    return Pay(
      currency: currency.toUpperCase(),
      min: low,
      max: high,
      period: switch (text(job['salaryPeriod'])) {
        'annual' => PayPeriod.year,
        'monthly' => PayPeriod.month,
        'weekly' => PayPeriod.week,
        'daily' => PayPeriod.day,
        'hourly' => PayPeriod.hour,
        _ => PayPeriod.unknown,
      },
    );
  }
}

DateTime? _epoch(Object? seconds) =>
    seconds is int ? DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true) : null;
