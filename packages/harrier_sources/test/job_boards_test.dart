import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_sources/harrier_sources.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'fixture_client.dart';

// Fixtures are synthetic, written in the shape of each API's real response.

void main() {
  group('RemoteOkSource', () {
    late FixtureClient fixtures;
    late List<Opportunity> jobs;

    setUp(() async {
      fixtures = FixtureClient({(url) => url.host == 'remoteok.com': 'remoteok.json'});
      jobs = await RemoteOkSource(client: fixtures.client).fetch();
    });

    test('skips the legal notice and maps every job', () {
      expect(jobs.map((job) => job.externalId), ['1001', '1002']);
      final job = jobs.first;
      expect(job.source, 'remoteok');
      expect(job.kind, OpportunityKind.job);
      expect(job.title, 'Staff Flutter Engineer');
      expect(job.organization, 'Acme');
      expect(job.url.toString(), 'https://remoteok.com/remote-jobs/remote-staff-flutter-engineer-acme-1001');
      expect(job.workModel, WorkModel.remote);
      expect(job.location, 'Worldwide');
      expect(job.publishedAt, DateTime.utc(2026, 12, 7, 20, 20, 8));
      expect(job.raw?['slug'], 'remote-staff-flutter-engineer-acme-1001');
    });

    test('reads yearly USD salaries and treats zero as unpublished', () {
      expect(jobs.first.pay, const Pay(currency: 'USD', min: 120000, max: 160000, period: PayPeriod.year));
      expect(jobs.last.pay, isNull);
    });

    test('turns HTML into text and decodes entities', () {
      expect(jobs.first.description, 'About Acme\n\nWe build apps with Flutter & Dart.\n\n- Remote\n- Async');
      expect(jobs.last.title, 'Sales Lead & Partnerships');
      expect(jobs.last.description, isNull);
      expect(jobs.last.location, isNull);
    });

    test('sends a User-Agent', () {
      expect(fixtures.requests.single.headers['User-Agent'], userAgent);
    });
  });

  group('RemotiveSource', () {
    late List<Opportunity> jobs;

    setUp(() async {
      final fixtures = FixtureClient({(url) => url.path == '/api/remote-jobs': 'remotive.json'});
      jobs = await RemotiveSource(client: fixtures.client).fetch();
    });

    test('maps job types to kinds and contract types', () {
      expect(jobs.map((job) => (job.kind, job.contractType)), [
        (OpportunityKind.job, ContractType.contractor),
        (OpportunityKind.gig, ContractType.freelance),
        (OpportunityKind.job, ContractType.unknown),
      ]);
    });

    test('reads the salary text', () {
      expect(jobs[0].pay, const Pay(currency: 'USD', min: 3500, max: 5000, period: PayPeriod.month));
      expect(jobs[1].pay, const Pay(currency: 'USD', min: 50, max: 75, period: PayPeriod.hour));
      expect(jobs[2].pay, isNull);
    });

    test('maps the rest of the fields', () {
      final job = jobs.first;
      expect(job.externalId, '2001');
      expect(job.organization, 'Gamma');
      expect(job.location, 'LATAM');
      expect(job.description, 'Contract role for a Flutter developer.');
      expect(job.publishedAt, DateTime.utc(2026, 12, 7, 1, 10, 52));
    });
  });

  group('HimalayasSource', () {
    late FixtureClient fixtures;
    late List<Opportunity> jobs;

    setUp(() async {
      fixtures = FixtureClient({
        (url) => url.queryParameters['page'] == '1': 'himalayas_page1.json',
        (url) => url.queryParameters['page'] == '2': 'himalayas_page2.json',
      });
      jobs = await HimalayasSource(client: fixtures.client, clock: () => DateTime.utc(2026, 12, 8, 12)).fetch();
    });

    test('searches recent jobs open to Brazil', () {
      final url = fixtures.requests.first.url;
      expect(url.path, '/jobs/api/search');
      expect(url.queryParameters, {'country': 'BR', 'sort': 'recent', 'ai_training': 'hide', 'page': '1'});
    });

    test('pages until jobs are older than the lookback, deduplicating on guid', () {
      expect(fixtures.requests, hasLength(2));
      expect(jobs.map((job) => job.title), [
        'AI-Native Software Engineer',
        'Mobile Engineer (Flutter)',
        'Platform Engineer',
      ]);
    });

    test('maps pay, contract type, location and dates', () {
      final first = jobs.first;
      expect(first.contractType, ContractType.contractor);
      expect(first.pay, const Pay(currency: 'USD', min: 90000, max: 120000, period: PayPeriod.year));
      expect(first.location, 'Brazil, Argentina');
      expect(first.url.toString(), 'https://himalayas.app/companies/company-1/jobs/job-1?utm_source=api');
      expect(first.externalId, 'https://himalayas.app/companies/company-1/jobs/job-1');
      expect(first.publishedAt, DateTime.utc(2026, 12, 8, 11));
      expect(first.deadline, DateTime.utc(2027, 2, 6, 11));

      expect(jobs[1].pay?.period, PayPeriod.hour);
      expect(jobs[1].contractType, ContractType.unknown);
      expect(jobs[1].location, 'Worldwide');
      expect(jobs[2].pay, isNull);
    });

    test('keeps weekly and daily pay apart', () async {
      Future<PayPeriod?> period(String name) async {
        final client = MockClient(
          (request) async => http.Response(
            request.url.queryParameters['page'] == '1'
                ? '{"jobs": [{"guid": "https://x.com/1", "title": "Dev", "minSalary": 2000, "currency": "USD", '
                      '"salaryPeriod": "$name"}]}'
                : '{"jobs": []}',
            200,
          ),
        );
        return (await HimalayasSource(client: client).fetch()).single.pay?.period;
      }

      expect(await period('weekly'), PayPeriod.week);
      expect(await period('daily'), PayPeriod.day);
    });

    test('asks for worldwide jobs when no country is set', () {
      final url = HimalayasSource(client: http.Client(), country: null).pageUrl(3);
      expect(url.queryParameters['worldwide'], 'true');
      expect(url.queryParameters.containsKey('country'), isFalse);
      expect(url.queryParameters['page'], '3');
    });

    test('stops at maxPages', () async {
      final client = FixtureClient({(url) => true: 'himalayas_page1.json'});
      await HimalayasSource(client: client.client, maxPages: 3, clock: () => DateTime.utc(2026, 12, 8, 12)).fetch();
      expect(client.requests, hasLength(3));
    });
  });

  group('errors', () {
    test('a bad status names the source', () async {
      final client = MockClient((request) async => http.Response('down', 503));
      expect(
        RemoteOkSource(client: client).fetch(),
        throwsA(isA<SourceException>().having((error) => error.toString(), 'message', contains('remoteok'))),
      );
    });

    test('a body that is not JSON fails clearly', () async {
      final client = MockClient((request) async => http.Response('<html>', 200));
      expect(RemotiveSource(client: client).fetch(), throwsA(isA<SourceException>()));
    });

    test('a body of the wrong shape fails clearly', () async {
      final client = MockClient((request) async => http.Response('{"jobs": 3}', 200));
      expect(RemotiveSource(client: client).fetch(), throwsA(isA<SourceException>()));
    });
  });
}
