import 'dart:convert';
import 'dart:io';

import 'package:harrier_cli/harrier_cli.dart';
import 'package:harrier_store/harrier_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

// Responses are synthetic, in the shape of each API's real response.

const _criteria = '''
profile:
  titles:
    mobile: [Flutter]
  description_keywords: [Claude Code]
work_model: [remote]
contract_types: [contractor, clt, pj, freelance]
currencies:
  contractor: [USD]
countries: [BR, worldwide]
''';

final _remoteOk = [
  {'legal': 'Link back to Remote OK.'},
  {
    'id': '1',
    'position': 'Staff Flutter Engineer',
    'company': 'Acme',
    'url': 'https://remoteok.com/remote-jobs/1',
    'location': 'Worldwide',
    'salary_min': 0,
    'salary_max': 0,
    'date': '2026-12-08T10:00:00+00:00',
  },
  {
    'id': '2',
    'position': 'Java Developer',
    'company': 'Beta',
    'url': 'https://remoteok.com/remote-jobs/2',
    'location': 'Worldwide',
    'date': '2026-12-08T09:00:00+00:00',
  },
];

http.Response _json(Object body) =>
    http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});

/// Answers every source. [failRemotive] makes Remotive answer 503.
http.Client _client({bool failRemotive = false}) => MockClient((request) async {
  final url = request.url;
  return switch (url.host) {
    'remoteok.com' => _json(_remoteOk),
    'remotive.com' => failRemotive ? http.Response('down', 503) : _json({'jobs': []}),
    'himalayas.app' => _json({'jobs': []}),
    'hn.algolia.com' => _json({'hits': []}),
    _ => http.Response('unexpected ${request.url}', 404),
  };
});

void main() {
  late Directory home;
  late StringBuffer out;
  late StringBuffer err;
  var failRemotive = false;

  Future<int> harrier(List<String> args) => HarrierRunner(
    CliContext(
      out: out,
      err: err,
      environment: {'HARRIER_HOME': home.path},
      workingDirectory: home.path,
      httpClient: () => _client(failRemotive: failRemotive),
      clock: () => DateTime.utc(2026, 12, 8, 12),
    ),
  ).run(args);

  setUp(() {
    home = Directory.systemTemp.createTempSync('harrier_cli_test');
    File(p.join(home.path, 'criteria.yaml')).writeAsStringSync(_criteria);
    out = StringBuffer();
    err = StringBuffer();
    failRemotive = false;
  });

  tearDown(() => home.deleteSync(recursive: true));

  group('run', () {
    test('collects, stores and filters', () async {
      expect(await harrier(['run']), ExitCode.ok);
      expect(out.toString(), contains('ok Remote OK: 2 fetched, 2 new, 1 kept'));
      expect(out.toString(), contains('1 new opportunity passed the filter. 1 waiting in total'));

      final store = OpportunityStore.open(p.join(home.path, 'harrier.db'));
      addTearDown(store.close);
      expect(store.withStatus(OpportunityStatus.newItem).single.opportunity.title, 'Staff Flutter Engineer');
      expect(store.withStatus(OpportunityStatus.filtered).single.opportunity.title, 'Java Developer');
    });

    test('a second run finds nothing new', () async {
      await harrier(['run']);
      out.clear();
      expect(await harrier(['run']), ExitCode.ok);
      expect(out.toString(), contains('ok Remote OK: 2 fetched, 0 new, 0 kept'));
      expect(out.toString(), contains('1 waiting in total'));
    });

    test('goes on after a source fails, and exits with 1', () async {
      failRemotive = true;
      expect(await harrier(['run']), ExitCode.failure);
      expect(err.toString(), contains('failed Remotive'));
      expect(err.toString(), contains('503'));
      expect(out.toString(), contains('ok Remote OK'));
      expect(out.toString(), contains('ok Hacker News'));
    });

    test('runs only the sources asked for', () async {
      expect(await harrier(['run', '--only', 'remoteok']), ExitCode.ok);
      expect(out.toString(), contains('Remote OK'));
      expect(out.toString(), isNot(contains('Remotive')));
    });

    test('rejects an unknown source', () async {
      expect(await harrier(['run', '--only', 'nope']), ExitCode.failure);
      expect(err.toString(), contains('Unknown source nope'));
    });

    test('explains a missing criteria file', () async {
      File(p.join(home.path, 'criteria.yaml')).deleteSync();
      expect(await harrier(['run']), ExitCode.failure);
      expect(err.toString(), contains('No criteria file at'));
    });

    test('explains a bad criteria file', () async {
      File(p.join(home.path, 'criteria.yaml')).writeAsStringSync(_criteria.replaceFirst('[remote]', '[beach]'));
      expect(await harrier(['run']), ExitCode.failure);
      expect(err.toString(), contains('Invalid criteria at `work_model[0]`'));
    });

    test('reads the criteria file given with --criteria', () async {
      final other = File(p.join(home.path, 'other.yaml'))..writeAsStringSync(_criteria);
      File(p.join(home.path, 'criteria.yaml')).deleteSync();
      expect(await harrier(['--criteria', other.path, 'run', '--only', 'remoteok']), ExitCode.ok);
    });
  });

  test('sources shows the last run of each source', () async {
    expect(await harrier(['sources']), ExitCode.ok);
    expect(out.toString(), contains('remoteok     Remote OK    never run'));

    failRemotive = true;
    await harrier(['run']);
    out.clear();
    await harrier(['sources']);
    expect(out.toString(), contains('remoteok     Remote OK    ok at 2026-12-08T12:00:00.000Z: 2 fetched, 2 new'));
    expect(out.toString(), contains('remotive     Remotive     failed at 2026-12-08T12:00:00.000Z'));
  });

  group('list and mark', () {
    setUp(() => harrier(['run']));

    String idOf(String title) {
      final line = out.toString().split('\n').firstWhere((line) => line.contains(title));
      return line.substring(0, 8);
    }

    test('list shows the new ones with a short id', () async {
      out.clear();
      expect(await harrier(['list']), ExitCode.ok);
      expect(out.toString(), contains('Staff Flutter Engineer'));
      expect(out.toString(), contains('Acme | Remote OK'));
      expect(out.toString(), isNot(contains('Java Developer')));
      expect(out.toString(), contains('1 with status new.'));
    });

    test('list can show filtered ones', () async {
      out.clear();
      await harrier(['list', '--status', 'filtered']);
      expect(out.toString(), contains('Java Developer'));
    });

    test('mark changes the status by short id', () async {
      out.clear();
      await harrier(['list']);
      final id = idOf('Staff Flutter Engineer');
      out.clear();

      expect(await harrier(['mark', id, 'applied']), ExitCode.ok);
      expect(out.toString(), contains('Marked "Staff Flutter Engineer" as applied.'));
      out.clear();
      await harrier(['list', '-s', 'applied']);
      expect(out.toString(), contains('Staff Flutter Engineer'));
    });

    test('mark rejects unknown ids and statuses', () async {
      expect(await harrier(['mark', 'ffffffff', 'applied']), ExitCode.failure);
      expect(err.toString(), contains('No opportunity with id ffffffff'));
      expect(await harrier(['mark', 'abc', 'maybe']), ExitCode.usage);
      expect(await harrier(['mark', 'abc']), ExitCode.usage);
    });
  });

  group('digest', () {
    test('prints the digest with --dry-run', () async {
      await harrier(['run']);
      out.clear();
      expect(await harrier(['digest', '--dry-run']), ExitCode.ok);
      expect(out.toString(), startsWith('Harrier digest for 2026-12-08: 1 opportunity'));
      expect(out.toString(), contains('Acme, via Remote OK'));
    });

    test('says so on a day with nothing new', () async {
      expect(await harrier(['digest', '--dry-run']), ExitCode.ok);
      expect(out.toString(), contains('Nothing new today'));
    });

    test('does not send yet', () async {
      expect(await harrier(['digest']), ExitCode.failure);
      expect(err.toString(), contains('--dry-run'));
    });
  });

  test('an unknown command is a usage error', () async {
    expect(await harrier(['fly']), ExitCode.usage);
  });
}
