import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_sources/harrier_sources.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'fixture_client.dart';

// Fixtures are synthetic, written in the shape of the real RSS feeds.

void main() {
  group('WeWorkRemotelySource', () {
    late FixtureClient fixtures;
    late List<Opportunity> jobs;

    setUp(() async {
      fixtures = FixtureClient({
        (url) => url.path == '/remote-jobs.rss': 'wwr_all.rss',
        (url) => url.path == '/categories/remote-full-stack-programming-jobs.rss': 'wwr_full_stack.rss',
      });
      jobs = await WeWorkRemotelySource(
        client: fixtures.client,
        feeds: ['/remote-jobs.rss', '/categories/remote-full-stack-programming-jobs.rss'],
        clock: () => DateTime.utc(2026, 12, 8, 23),
      ).fetch();
    });

    test('reads every feed once, with the User-Agent', () {
      expect(fixtures.requests.map((request) => request.url.toString()), [
        'https://weworkremotely.com/remote-jobs.rss',
        'https://weworkremotely.com/categories/remote-full-stack-programming-jobs.rss',
      ]);
      expect(fixtures.requests.first.headers['User-Agent'], userAgent);
    });

    test('keeps a job seen in two feeds once, skips old and broken items', () {
      expect(jobs.map((job) => job.externalId), [
        'acme-staff-flutter-engineer',
        'beta-co-ai-engineer-agents',
        'mobile-developer',
      ]);
    });

    test('maps a job', () {
      final job = jobs.first;
      expect(job.source, 'weworkremotely');
      expect(job.kind, OpportunityKind.job);
      expect(job.title, 'Staff Flutter Engineer');
      expect(job.organization, 'Acme');
      expect(job.url.toString(), 'https://weworkremotely.com/remote-jobs/acme-staff-flutter-engineer');
      expect(job.description, 'Headquarters: Remote\n\nWe build apps with Flutter & Dart.');
      expect(job.workModel, WorkModel.remote);
      expect(job.contractType, ContractType.unknown);
      expect(job.location, 'Anywhere in the World');
      expect(job.publishedAt, DateTime.utc(2026, 12, 8, 21, 9, 52));
      expect(job.raw, containsPair('category', 'Front-End Programming'));
      expect(job.raw, containsPair('expires_at', 'Thu, 07 Jan 2027 21:09:52 +0000'));
    });

    test('splits the company at the first colon and reads contracts', () {
      final job = jobs[1];
      expect(job.organization, 'Beta & Co');
      expect(job.title, 'AI Engineer: Agents');
      expect(job.contractType, ContractType.contractor);
      expect(job.location, 'Latin America Only');
      expect(job.publishedAt, DateTime.utc(2026, 12, 7, 13));
    });

    test('keeps a title without a company', () {
      expect(jobs.last.title, 'Mobile Developer');
      expect(jobs.last.organization, isNull);
      expect(jobs.last.description, isNull);
    });

    test('passes the filter only where the region allows it', () {
      final filter = OpportunityFilter(
        Criteria.parse('''
profile:
  titles:
    mobile: [Flutter, Mobile]
    ai: [AI Engineer]
work_model: [remote]
contract_types: [contractor, clt, pj, freelance]
currencies:
  contractor: [USD]
countries: [BR, worldwide]
'''),
        clock: () => DateTime.utc(2026, 12, 8),
      );
      expect(filter.apply(jobs).map((verdict) => verdict.opportunity.externalId), [
        'acme-staff-flutter-engineer',
        'beta-co-ai-engineer-agents',
      ]);
    });

    test('fails on a feed that is not XML or not there', () async {
      final broken = MockClient((request) async => http.Response('<html><body>Just a moment', 200));
      await expectLater(
        WeWorkRemotelySource(client: broken).fetch(),
        throwsA(isA<SourceException>().having((e) => e.message, 'message', contains('not valid XML'))),
      );
      final missing = MockClient((request) async => http.Response('blocked', 403));
      await expectLater(
        WeWorkRemotelySource(client: missing).fetch(),
        throwsA(isA<SourceException>().having((e) => e.message, 'message', contains('answered 403'))),
      );
    });
  });

  group('parseRssDate', () {
    test('reads offsets and named zones', () {
      expect(parseRssDate('Tue, 08 Dec 2026 21:09:52 +0000'), DateTime.utc(2026, 12, 8, 21, 9, 52));
      expect(parseRssDate('Tue, 08 Dec 2026 21:09:52 +0530'), DateTime.utc(2026, 12, 8, 15, 39, 52));
      expect(parseRssDate('8 Dec 2026 21:09 GMT'), DateTime.utc(2026, 12, 8, 21, 9));
    });

    test('gives up on anything else', () {
      expect(parseRssDate('2026-12-08'), isNull);
      expect(parseRssDate('Tue, 08 Foo 2026 21:09:52 +0000'), isNull);
    });
  });
}
