import 'package:harrier_core/harrier_core.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import 'fetch.dart';
import 'text.dart';

/// We Work Remotely: remote jobs, read from its public RSS feeds.
///
/// Reads the latest jobs across every category plus the programming and
/// DevOps category feeds, which go further back. No key. Each job links back
/// to its page on We Work Remotely. See docs/SOURCES.md.
final class WeWorkRemotelySource implements Source {
  WeWorkRemotelySource({
    required this._client,
    this.feeds = defaultFeeds,
    this.maxAge = const Duration(days: 14),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final http.Client _client;
  final DateTime Function() _clock;

  /// Feed paths under `https://weworkremotely.com`.
  final List<String> feeds;

  /// Jobs published longer ago than this are skipped. Some category feeds
  /// keep jobs from years ago.
  final Duration maxAge;

  static const defaultFeeds = [
    '/remote-jobs.rss',
    '/categories/remote-full-stack-programming-jobs.rss',
    '/categories/remote-back-end-programming-jobs.rss',
    '/categories/remote-front-end-programming-jobs.rss',
    '/categories/remote-devops-sysadmin-jobs.rss',
  ];

  static Uri feedUrl(String path) => Uri.https('weworkremotely.com', path);

  @override
  String get id => 'weworkremotely';

  @override
  String get name => 'We Work Remotely';

  @override
  Future<List<Opportunity>> fetch() async {
    final oldest = _clock().toUtc().subtract(maxAge);
    final jobs = <String, Opportunity>{};
    for (final path in feeds) {
      final url = feedUrl(path);
      final XmlDocument document;
      try {
        document = XmlDocument.parse(await getText(_client, url, source: id, accept: 'application/rss+xml'));
      } on XmlException catch (error) {
        throw SourceException(id, '$path is not valid XML: ${error.message}');
      }
      for (final item in document.findAllElements('item')) {
        final job = _map(item);
        if (job == null || jobs.containsKey(job.externalId)) continue;
        final published = job.publishedAt;
        if (published != null && published.isBefore(oldest)) continue;
        jobs[job.externalId!] = job;
      }
    }
    return jobs.values.toList();
  }

  Opportunity? _map(XmlElement item) {
    String? field(String name) {
      final value = item.getElement(name)?.innerText.trim();
      return value == null || value.isEmpty ? null : value;
    }

    final guid = field('guid') ?? field('link');
    final heading = field('title');
    if (guid == null || heading == null) return null;
    final url = Uri.tryParse(guid);
    if (url == null || url.pathSegments.isEmpty) return null;

    // Titles read `Company: Role`.
    final separator = heading.indexOf(': ');
    final organization = separator > 0 ? heading.substring(0, separator).trim() : null;
    final title = separator > 0 ? heading.substring(separator + 2).trim() : heading;
    final description = field('description');
    final published = field('pubDate');
    return Opportunity(
      source: id,
      externalId: url.pathSegments.last,
      kind: OpportunityKind.job,
      title: decodeEntities(title),
      organization: organization == null ? null : decodeEntities(organization),
      url: Uri.https(url.host, url.path),
      description: description == null ? null : htmlToText(description),
      contractType: field('type') == 'Contract' ? ContractType.contractor : ContractType.unknown,
      workModel: WorkModel.remote,
      location: field('region') ?? field('country'),
      publishedAt: published == null ? null : parseRssDate(published),
      raw: {
        for (final name in ['category', 'type', 'region', 'country', 'state', 'skills', 'pubDate', 'expires_at'])
          name: ?field(name),
      },
    );
  }
}

const _months = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

/// Parses an RFC 822 date as RSS uses it, like `Tue, 08 Dec 2026 21:09:52 +0000`.
DateTime? parseRssDate(String value) {
  final match = RegExp(
    r'^(?:\w{3},\s*)?(\d{1,2})\s+(\w{3})\s+(\d{4})\s+(\d{2}):(\d{2})(?::(\d{2}))?\s*([+-]\d{4}|GMT|UTC|UT|Z)?$',
  ).firstMatch(value.trim());
  final month = match == null ? null : _months[match[2]!.toLowerCase()];
  if (match == null || month == null) return null;
  var date = DateTime.utc(
    int.parse(match[3]!),
    month,
    int.parse(match[1]!),
    int.parse(match[4]!),
    int.parse(match[5]!),
    int.parse(match[6] ?? '0'),
  );
  final zone = match[7];
  if (zone != null && (zone.startsWith('+') || zone.startsWith('-'))) {
    final offset = Duration(hours: int.parse(zone.substring(1, 3)), minutes: int.parse(zone.substring(3)));
    date = zone.startsWith('+') ? date.subtract(offset) : date.add(offset);
  }
  return date;
}
