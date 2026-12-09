import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_sources/harrier_sources.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'fixture_client.dart';

// Fixtures are synthetic, written in the shape of the GitHub issues API.

void main() {
  group('GitHubJobsSource', () {
    late FixtureClient fixtures;
    late List<Opportunity> jobs;

    setUp(() async {
      fixtures = FixtureClient({
        (url) => url.path == '/repos/backend-br/vagas/issues': 'github_backend.json',
        (url) => url.path == '/repos/react-brasil/vagas/issues': 'github_react.json',
      });
      jobs = await GitHubJobsSource(
        client: fixtures.client,
        repositories: ['backend-br/vagas', 'react-brasil/vagas'],
        clock: () => DateTime.utc(2026, 12, 9),
      ).fetch();
    });

    Opportunity job(String id) => jobs.singleWhere((job) => job.externalId == id);

    test('asks for the newest open issues of each repository', () {
      final [backend, react] = fixtures.requests;
      expect(backend.url.toString(), startsWith('https://api.github.com/repos/backend-br/vagas/issues?'));
      expect(backend.url.queryParameters, {'state': 'open', 'sort': 'created', 'direction': 'desc', 'per_page': '100'});
      expect(react.url.path, '/repos/react-brasil/vagas/issues');
      expect(backend.headers['User-Agent'], userAgent);
      expect(backend.headers['X-GitHub-Api-Version'], '2022-11-28');
      expect(backend.headers, isNot(contains('Authorization')));
    });

    test('skips pull requests, notices and issues older than the window', () {
      expect(jobs.map((job) => job.externalId), [
        'backend-br/vagas#12510',
        'backend-br/vagas#12509',
        'backend-br/vagas#12507',
        'react-brasil/vagas#3043',
        'react-brasil/vagas#3038',
      ]);
    });

    test('maps a remote PJ job with pay in reais', () {
      final flutter = job('backend-br/vagas#12510');
      expect(flutter.source, 'github');
      expect(flutter.kind, OpportunityKind.job);
      expect(flutter.title, 'Desenvolvedor(a) Flutter Sênior');
      expect(flutter.organization, 'Acme');
      expect(flutter.url.toString(), 'https://github.com/backend-br/vagas/issues/12510');
      expect(flutter.contractType, ContractType.pj);
      expect(flutter.workModel, WorkModel.remote);
      expect(flutter.location, 'Brasil');
      expect(flutter.pay, const Pay(currency: 'BRL', min: 15000, max: 18000, period: PayPeriod.month));
      expect(flutter.publishedAt, DateTime.utc(2026, 12, 8, 15));
      expect(flutter.description, contains('App em Flutter e Dart.'));
      expect(flutter.raw, containsPair('labels', ['PJ', 'Remoto', 'Sênior', 'verificada']));
    });

    test('leaves the contract unknown when both CLT and PJ are accepted', () {
      final onsite = job('backend-br/vagas#12509');
      expect(onsite.contractType, ContractType.unknown);
      expect(onsite.workModel, WorkModel.onsite);
      expect(onsite.location, 'Valinhos/SP, Brasil');
      expect(onsite.organization, 'Hause Tech');
      expect(onsite.pay, isNull);
    });

    test('reads Contrato as contractor and a short company after a dash', () {
      final scanz = job('backend-br/vagas#12507');
      expect(scanz.contractType, ContractType.contractor);
      expect(scanz.title, 'Senior Backend Engineer (Kotlin)');
      expect(scanz.organization, 'Scanz');
      expect(scanz.pay, isNull);
    });

    test('reads labels with emoji, and freela as a gig', () {
      final freela = job('react-brasil/vagas#3043');
      expect(freela.kind, OpportunityKind.gig);
      expect(freela.contractType, ContractType.freelance);
      expect(freela.workModel, WorkModel.remote);
      expect(freela.description, isNull);

      final clt = job('react-brasil/vagas#3038');
      expect(clt.contractType, ContractType.clt);
      expect(clt.location, 'Nova Lima, Brasil');
      expect(clt.workModel, WorkModel.unknown);
    });

    test('sends a token when given one', () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return http.Response('[]', 200);
      });
      await GitHubJobsSource(client: client, repositories: ['a/b'], token: 'secret').fetch();
      expect(requests.single.headers['Authorization'], 'Bearer secret');
    });

    test('fails with the status when GitHub refuses', () async {
      final client = MockClient((request) async => http.Response('{"message":"API rate limit exceeded"}', 403));
      await expectLater(
        GitHubJobsSource(client: client, repositories: ['a/b']).fetch(),
        throwsA(isA<SourceException>().having((e) => e.message, 'message', contains('answered 403'))),
      );
    });
  });

  group('parseJobTitle', () {
    test('splits location, role and company', () {
      expect(parseJobTitle('[Remoto] Tech Lead na MilkBox'), (
        role: 'Tech Lead',
        organization: 'MilkBox',
        location: 'Remoto',
      ));
      expect(parseJobTitle('[São Paulo] Dev Fullstack React @ Protege Cash'), (
        role: 'Dev Fullstack React',
        organization: 'Protege Cash',
        location: 'São Paulo',
      ));
    });

    test('keeps what it cannot split in the role', () {
      expect(parseJobTitle('CTO / Head de Tecnologia (Equity) - Cofundador via Equity'), (
        role: 'CTO / Head de Tecnologia (Equity) - Cofundador via Equity',
        organization: null,
        location: null,
      ));
      expect(parseJobTitle('[] Back-end Engineer'), (role: 'Back-end Engineer', organization: null, location: null));
    });
  });

  test('normalizeLabel drops emoji, accents and case', () {
    expect(normalizeLabel('⚖ PJ'), 'pj');
    expect(normalizeLabel('🏢 Híbrido'), 'hibrido');
    expect(normalizeLabel('⚠ Avisos'), 'avisos');
    expect(normalizeLabel('Sênior'), 'senior');
  });
}
