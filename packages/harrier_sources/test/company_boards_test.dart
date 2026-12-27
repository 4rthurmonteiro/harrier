import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_sources/harrier_sources.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'fixture_client.dart';

// Fixtures are synthetic, written in the shape of each API's real response.

void main() {
  group('GreenhouseSource', () {
    late FixtureClient fixtures;
    late List<Opportunity> jobs;

    setUp(() async {
      fixtures = FixtureClient({(url) => url.path == '/v1/boards/acme/jobs': 'greenhouse_acme.json'});
      jobs = await GreenhouseSource(client: fixtures.client, company: 'acme').fetch();
    });

    test('asks for texts and pay, and maps every job that has a link', () {
      final url = fixtures.requests.single.url;
      expect(url.host, 'boards-api.greenhouse.io');
      expect(url.queryParameters, {'content': 'true', 'pay_transparency': 'true'});
      expect(jobs.map((job) => job.externalId), ['7001', '7002', '7003']);
      final job = jobs.first;
      expect(job.source, 'greenhouse:acme');
      expect(job.title, 'Staff Mobile Engineer');
      expect(job.organization, 'Acme');
      expect(job.url.toString(), 'https://job-boards.greenhouse.io/acme/jobs/7001');
      expect(job.location, 'Remote, Brazil; Remote, Mexico');
      expect(job.publishedAt, DateTime.utc(2026, 12, 16, 9, 49, 42));
      expect(job.deadline, DateTime.utc(2027, 1, 15, 20));
      expect(job.raw, isNot(contains('content')));
    });

    test('decodes the escaped HTML of the description', () {
      expect(jobs.first.description, 'Build with Flutter & Dart.\n\n- Async');
    });

    test('takes the pay only when there is a single range', () {
      expect(jobs[0].pay, const Pay(currency: 'USD', min: 140000, max: 180000.5, period: PayPeriod.year));
      expect(jobs[1].pay, isNull);
      expect(jobs[2].pay, const Pay(currency: 'EUR', min: 45, max: 60, period: PayPeriod.hour));
    });

    test('a job that names a place and offers no remote work is at the office', () {
      expect(jobs.map((job) => job.workModel), [WorkModel.remote, WorkModel.onsite, WorkModel.unknown]);
    });
  });

  group('LeverSource', () {
    late List<Opportunity> jobs;

    setUp(() async {
      final fixtures = FixtureClient({(url) => url.host == 'api.lever.co': 'lever_acme.json'});
      jobs = await LeverSource(client: fixtures.client, company: 'acme').fetch();
    });

    test('maps a posting', () {
      expect(jobs, hasLength(3));
      final job = jobs.first;
      expect(job.source, 'lever:acme');
      expect(job.title, 'Senior Flutter Engineer');
      expect(job.organization, 'acme');
      expect(job.url.host, 'jobs.lever.co');
      expect(job.location, 'São Paulo; Lisbon');
      expect(job.pay, const Pay(currency: 'EUR', min: 4000, max: 6000, period: PayPeriod.month));
      expect(job.publishedAt, DateTime.fromMillisecondsSinceEpoch(1796083200000, isUtc: true));
      expect(job.raw!.keys, isNot(contains('lists')));
    });

    test('puts the lists and the closing text in the description', () {
      expect(
        jobs.first.description,
        'Build our app.\n\nRequirements:\n- Dart & Flutter\n\n- Firebase\n\nWe answer everyone.',
      );
      expect(jobs.last.description, isNull);
    });

    test('reads the contract and the work model', () {
      expect(jobs.map((job) => (job.contractType, job.workModel)), [
        (ContractType.contractor, WorkModel.remote),
        (ContractType.freelance, WorkModel.onsite),
        (ContractType.unknown, WorkModel.onsite),
      ]);
    });

    test('looks in Europe when the company is not on the main host', () async {
      final fixtures = FixtureClient({(url) => url.host == 'api.eu.lever.co': 'lever_acme.json'});
      expect(await LeverSource(client: fixtures.client, company: 'acme').fetch(), hasLength(3));
      expect(fixtures.requests.map((request) => request.url.host), ['api.lever.co', 'api.eu.lever.co']);
    });
  });

  group('AshbySource', () {
    late List<Opportunity> jobs;

    setUp(() async {
      final fixtures = FixtureClient({(url) => url.path == '/posting-api/job-board/acme': 'ashby_acme.json'});
      jobs = await AshbySource(client: fixtures.client, company: 'acme').fetch();
    });

    test('maps the listed jobs', () {
      expect(jobs, hasLength(2));
      final job = jobs.first;
      expect(job.source, 'ashby:acme');
      expect(job.title, 'AI Engineer');
      expect(job.contractType, ContractType.contractor);
      expect(job.description, 'Agents all day.');
      expect(job.publishedAt, DateTime.utc(2026, 12, 4, 14, 29, 8, 532));
      expect(job.raw, isNot(contains('descriptionHtml')));
    });

    test('names the country of each place, so the filter can tell who it is open to', () {
      expect(jobs.first.location, 'São Paulo, Brazil; Remote - Portugal; Berlin, Germany');
      expect(jobs.last.location, 'London');
    });

    test('takes the salary only when there is a single one', () {
      expect(jobs.first.pay, const Pay(currency: 'EUR', min: 90000, max: 120000, period: PayPeriod.year));
      expect(jobs.last.pay, isNull);
    });

    test('hybrid is not remote, even though Ashby flags it as such', () {
      expect(jobs.map((job) => job.workModel), [WorkModel.remote, WorkModel.hybrid]);
    });
  });

  group('company boards', () {
    test('a company that is not there is reported by name', () {
      final client = MockClient((_) async => http.Response('Not Found', 404));
      for (final source in [
        GreenhouseSource(client: client, company: 'nobody'),
        LeverSource(client: client, company: 'nobody'),
        AshbySource(client: client, company: 'nobody'),
      ]) {
        expect(
          source.fetch(),
          throwsA(isA<SourceException>().having((e) => e.message, 'message', contains('no job board called `nobody`'))),
        );
      }
    });

    test('any other error is not taken for a missing company', () async {
      final requests = <Uri>[];
      final client = MockClient((request) async {
        requests.add(request.url);
        return http.Response('down', 503);
      });
      await expectLater(
        LeverSource(client: client, company: 'acme').fetch(),
        throwsA(isA<SourceException>().having((e) => e.statusCode, 'statusCode', 503)),
      );
      expect(requests, hasLength(1));
    });

    test('a company name cannot change the address', () async {
      final fixtures = FixtureClient({});
      await expectLater(
        GreenhouseSource(client: fixtures.client, company: 'a/../b?c').fetch(),
        throwsA(isA<SourceException>()),
      );
      expect(fixtures.requests.single.url.path, '/v1/boards/a%2F..%2Fb%3Fc/jobs');
    });

    test('each watched company is a source, after the built-in ones', () {
      final sources = allSources(
        client: FixtureClient({}).client,
        watched: const WatchedCompanies(greenhouse: ['a', 'b'], lever: ['c'], ashby: ['d']),
      );
      expect(sources.skip(6).map((source) => source.id), ['greenhouse:a', 'greenhouse:b', 'lever:c', 'ashby:d']);
      expect(sources.last.name, 'Ashby (d)');
    });

    test('names boards by id and leaves out ids it does not know', () {
      final names = sourceNames(['lever:acme', 'remoteok', 'gone', 'other:acme']);
      expect(names['lever:acme'], 'Lever (acme)');
      expect(names['remoteok'], 'Remote OK');
      expect(names, hasLength(7));
    });
  });
}
