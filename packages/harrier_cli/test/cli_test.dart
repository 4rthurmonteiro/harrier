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

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

/// Answers every source and Google. [failRemotive] makes Remotive answer 503,
/// and [gmail] collects what is sent to Gmail.
http.Client _client({bool failRemotive = false, List<http.Request>? gmail, bool refuseToken = false}) => MockClient((
  request,
) async {
  final url = request.url;
  return switch (url.host) {
    'oauth2.googleapis.com' => refuseToken ? _json({'error': 'invalid_grant'}, 400) : _json({'access_token': 'access'}),
    'gmail.googleapis.com' => (() {
      gmail?.add(request);
      return _json({'id': 'msg1'});
    })(),
    'remoteok.com' => _json(_remoteOk),
    'remotive.com' => failRemotive ? http.Response('down', 503) : _json({'jobs': []}),
    'himalayas.app' => _json({'jobs': []}),
    'hn.algolia.com' => _json({'hits': []}),
    'api.github.com' => _json([]),
    'boards-api.greenhouse.io' when url.path == '/v1/boards/acme/jobs' => _json({
      'jobs': [
        for (final (id, title) in [(1, 'Staff Flutter Engineer'), (2, 'Flutter Developer')])
          {
            'id': id,
            'title': title,
            'company_name': 'ACME',
            'absolute_url': 'https://job-boards.greenhouse.io/acme/jobs/$id',
            'location': {'name': 'Remote, Worldwide'},
          },
      ],
    }),
    'weworkremotely.com' => http.Response('<rss version="2.0"><channel></channel></rss>', 200),
    _ => http.Response('unexpected ${request.url}', 404),
  };
});

void main() {
  late Directory home;
  late StringBuffer out;
  late StringBuffer err;
  var failRemotive = false;
  var refuseToken = false;
  late List<http.Request> gmail;
  late Map<String, String> environment;

  Future<int> harrier(List<String> args) => HarrierRunner(
    CliContext(
      out: out,
      err: err,
      environment: {'HARRIER_HOME': home.path, ...environment},
      workingDirectory: home.path,
      httpClient: () => _client(failRemotive: failRemotive, gmail: gmail, refuseToken: refuseToken),
      clock: () => DateTime.utc(2026, 12, 8, 12),
    ),
  ).run(args);

  setUp(() {
    home = Directory.systemTemp.createTempSync('harrier_cli_test');
    File(p.join(home.path, 'criteria.yaml')).writeAsStringSync(_criteria);
    out = StringBuffer();
    err = StringBuffer();
    failRemotive = false;
    refuseToken = false;
    gmail = [];
    environment = {};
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

    test('reads each watched company, and keeps a repeated job only once', () async {
      File(p.join(home.path, 'criteria.yaml'))
          .writeAsStringSync('${_criteria}watched_companies:\n  greenhouse: [gone, acme]\n');
      expect(await harrier(['run']), ExitCode.failure);
      expect(err.toString(), contains('failed Greenhouse (gone)'));
      expect(err.toString(), contains('no job board called `gone`'));
      expect(
        out.toString(),
        contains('ok Greenhouse (acme): 2 fetched, 2 new, 1 kept, 1 already kept from another posting'),
      );

      out.clear();
      await harrier(['list']);
      expect('Staff Flutter Engineer'.allMatches(out.toString()), hasLength(1));
      expect(out.toString(), contains('ACME | Greenhouse (acme)'));
      out.clear();
      await harrier(['sources']);
      expect(out.toString(), matches(RegExp(r'greenhouse:gone +Greenhouse \(gone\) +failed')));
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

  group('scoring', () {
    /// Installs a helper that answers "Flutter" for every posting, or runs [script] instead.
    void installHelper({String? script}) {
      final file = File(p.join(home.path, 'bin', 'harrier-stack'))..createSync(recursive: true);
      const answer = r"""sed -E 's/^.*"id":"([0-9a-f]+)".*$/{"id":"\1","stack":["Flutter"]}/'""";
      file.writeAsStringSync('#!/bin/sh\n${script ?? answer}\n');
      Process.runSync('chmod', ['+x', file.path]);
    }

    void writeCriteria({int titlePoints = 55}) => File(p.join(home.path, 'criteria.yaml'))
        .writeAsStringSync('${_criteria}scoring:\n  title_points: {mobile: $titlePoints}\n  core_skills: [Flutter]\n');

    setUp(writeCriteria);

    test('run scores what passed the filter, and the digest shows it', () async {
      installHelper();
      expect(await harrier(['run']), ExitCode.ok);
      expect(out.toString(), contains('Scored 1 of 1: 1 at or above the cutoff of 60.'));
      out.clear();
      await harrier(['digest', '--dry-run']);
      expect(out.toString(), contains('Score 85: Title matches `Flutter`; asks for Flutter; open to `worldwide`'));
    });

    test('a job below the cutoff is not in the digest', () async {
      writeCriteria(titlePoints: 10);
      installHelper();
      expect(await harrier(['run']), ExitCode.ok);
      expect(out.toString(), contains('Scored 1 of 1: 0 at or above'));
      await harrier(['digest', '--dry-run']);
      expect(out.toString(), contains('Nothing new today'));
    });

    test('score scores the waiting jobs again with the new criteria', () async {
      installHelper();
      await harrier(['run']);
      writeCriteria(titlePoints: 40);
      out.clear();
      await harrier(['run']);
      expect(out.toString(), isNot(contains('Scored')));
      expect(await harrier(['score']), ExitCode.ok);
      await harrier(['list']);
      expect(out.toString(), contains('score 70'));
    });

    test('is skipped without the helper or without the section', () async {
      expect(await harrier(['run']), ExitCode.ok);
      expect(out.toString(), contains('Not scored: no helper at ${p.join(home.path, 'bin', 'harrier-stack')}'));
      File(p.join(home.path, 'criteria.yaml')).writeAsStringSync(_criteria);
      installHelper();
      expect(await harrier(['run']), ExitCode.ok);
      expect(out.toString(), contains('no `scoring` section'));
    });

    test('a broken helper fails the run, and the job stays in the digest', () async {
      installHelper(script: 'echo "model is off" >&2; exit 2');
      expect(await harrier(['run']), ExitCode.failure);
      expect(err.toString(), contains('failed scoring, after 0 of 1: the helper exited with 2: model is off'));
      await harrier(['digest', '--dry-run']);
      expect(out.toString(), contains('Staff Flutter Engineer'));
    });

    test('fails when no posting can be read', () async {
      installHelper(script: r"""sed -E 's/^.*"id":"([0-9a-f]+)".*$/{"id":"\1","error":"refused"}/'""");
      expect(await harrier(['run']), ExitCode.failure);
      expect(err.toString(), contains('1 could not be read and stay unscored: refused'));
    });
  }, testOn: '!windows');

  test('sources shows the last run of each source', () async {
    expect(await harrier(['sources']), ExitCode.ok);
    expect(out.toString(), matches(RegExp(r'remoteok +Remote OK +never run')));

    failRemotive = true;
    await harrier(['run']);
    out.clear();
    await harrier(['sources']);
    expect(
      out.toString(),
      matches(RegExp(r'remoteok +Remote OK +ok at 2026\-12\-08T12:00:00\.000Z: 2 fetched, 2 new')),
    );
    expect(out.toString(), matches(RegExp(r'remotive +Remotive +failed at 2026\-12\-08T12:00:00\.000Z')));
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
    const gmailEnvironment = {
      'HARRIER_GMAIL_CLIENT_ID': 'client',
      'HARRIER_GMAIL_CLIENT_SECRET': 'secret',
      'HARRIER_GMAIL_REFRESH_TOKEN': 'refresh',
      'HARRIER_DIGEST_TO': 'me@example.com',
    };

    String sentMessage() {
      final raw = (jsonDecode(gmail.single.body) as Map)['raw'] as String;
      return utf8.decode(base64Url.decode(raw));
    }

    test('prints the digest with --dry-run, and leaves the items new', () async {
      await harrier(['run']);
      out.clear();
      expect(await harrier(['digest', '--dry-run']), ExitCode.ok);
      expect(out.toString(), startsWith('Subject: Harrier: 1 new opportunity for 2026-12-08'));
      expect(out.toString(), contains('Harrier digest for 2026-12-08: 1 opportunity'));
      expect(out.toString(), contains('Acme, via Remote OK'));
      expect(gmail, isEmpty);
      out.clear();
      await harrier(['list']);
      expect(out.toString(), contains('Staff Flutter Engineer'));
    });

    test('says so on a day with nothing new', () async {
      expect(await harrier(['digest', '--dry-run']), ExitCode.ok);
      expect(out.toString(), contains('Nothing new today'));
    });

    test('sends through Gmail and marks the items sent', () async {
      environment = gmailEnvironment;
      await harrier(['run']);
      out.clear();

      expect(await harrier(['digest']), ExitCode.ok);
      expect(out.toString(), contains('Sent the digest with 1 to me@example.com.'));
      final message = sentMessage();
      expect(message, contains('To: me@example.com\r\n'));
      expect(message, contains('Subject: Harrier: 1 new opportunity for 2026-12-08\r\n'));
      final body = utf8.decode(base64.decode(message.split('\r\n\r\n').last.replaceAll('\r\n', '')));
      expect(body, contains('Staff Flutter Engineer'));

      out.clear();
      await harrier(['list', '-s', 'sent']);
      expect(out.toString(), contains('Staff Flutter Engineer'));

      gmail.clear();
      out.clear();
      expect(await harrier(['digest']), ExitCode.ok);
      expect(out.toString(), contains('Nothing new today'));
      expect(gmail, isEmpty);
    });

    test('names the missing settings, even on a quiet day', () async {
      expect(await harrier(['digest']), ExitCode.failure);
      expect(err.toString(), contains('HARRIER_GMAIL_CLIENT_ID'));
      expect(err.toString(), contains('docs/GMAIL.md'));
    });

    test('keeps the items new when Google refuses', () async {
      environment = gmailEnvironment;
      refuseToken = true;
      await harrier(['run']);

      expect(await harrier(['digest']), ExitCode.failure);
      expect(err.toString(), contains('invalid_grant'));
      out.clear();
      await harrier(['list']);
      expect(out.toString(), contains('Staff Flutter Engineer'));
    });
  });

  group('notify', () {
    const gmailEnvironment = {
      'HARRIER_GMAIL_CLIENT_ID': 'client',
      'HARRIER_GMAIL_CLIENT_SECRET': 'secret',
      'HARRIER_GMAIL_REFRESH_TOKEN': 'refresh',
      'HARRIER_DIGEST_TO': 'me@example.com',
    };

    String sentMessage() {
      final raw = (jsonDecode(gmail.single.body) as Map)['raw'] as String;
      return utf8.decode(base64Url.decode(raw));
    }

    String sentBody() => utf8.decode(base64.decode(sentMessage().split('\r\n\r\n').last.replaceAll('\r\n', '')));

    test('emails a file, with the default subject', () async {
      environment = gmailEnvironment;
      File(p.join(home.path, 'tail.log')).writeAsStringSync('failed Remotive: 503');

      expect(await harrier(['notify', '--file', 'tail.log']), ExitCode.ok);
      expect(sentMessage(), contains('Subject: Harrier: the daily run failed\r\n'));
      expect(sentBody(), 'failed Remotive: 503');
      expect(out.toString(), contains('to me@example.com'));
    });

    test('emails a message with its own subject', () async {
      environment = gmailEnvironment;
      expect(await harrier(['notify', '-s', 'Hello', '-m', 'Testing']), ExitCode.ok);
      expect(sentMessage(), contains('Subject: Hello\r\n'));
      expect(sentBody(), 'Testing');
    });

    test('needs exactly one of --message and --file', () async {
      environment = gmailEnvironment;
      expect(await harrier(['notify']), ExitCode.usage);
      expect(await harrier(['notify', '-m', 'a', '-f', 'b']), ExitCode.usage);
      expect(gmail, isEmpty);
    });

    test('explains a missing file or missing settings', () async {
      environment = gmailEnvironment;
      expect(await harrier(['notify', '-f', 'nope.log']), ExitCode.failure);
      expect(err.toString(), contains('Cannot read'));
      environment = {};
      expect(await harrier(['notify', '-m', 'x']), ExitCode.failure);
      expect(err.toString(), contains('HARRIER_GMAIL_CLIENT_ID'));
    });
  });

  test('an unknown command is a usage error', () async {
    expect(await harrier(['fly']), ExitCode.usage);
  });
}
