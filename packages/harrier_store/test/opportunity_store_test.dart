import 'dart:io';

import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_store/harrier_store.dart';
import 'package:test/test.dart';

Opportunity _job(String id, {String title = 'Staff Flutter Engineer', Map<String, Object?>? raw}) => Opportunity(
  source: 'remoteok',
  externalId: id,
  kind: OpportunityKind.job,
  title: title,
  organization: 'Acme',
  url: Uri.parse('https://example.com/jobs/$id'),
  description: 'Build the app with Claude Code.',
  contractType: ContractType.contractor,
  workModel: WorkModel.remote,
  location: 'Worldwide',
  pay: const Pay(currency: 'USD', min: 7000, max: 9500.5, period: PayPeriod.month),
  deadline: DateTime(2027, 1, 15),
  publishedAt: DateTime.utc(2026, 12, 1, 9),
  raw: raw,
);

void main() {
  late OpportunityStore store;
  final monday = DateTime.utc(2026, 12, 7, 9);
  final tuesday = DateTime.utc(2026, 12, 8, 9);

  setUp(() => store = OpportunityStore.inMemory());
  tearDown(() => store.close());

  test('creates the schema on open', () {
    expect(store.version, schemaVersion);
    expect(store.count, 0);
  });

  group('addNew', () {
    test('returns only opportunities not seen before', () {
      final first = store.addNew([_job('1'), _job('2')], now: monday);
      expect(first.map((o) => o.externalId), ['1', '2']);

      final second = store.addNew([_job('2'), _job('3')], now: tuesday);
      expect(second.map((o) => o.externalId), ['3']);
      expect(store.count, 3);
    });

    test('counts duplicates inside one batch once', () {
      expect(store.addNew([_job('1'), _job('1')], now: monday), hasLength(1));
      expect(store.count, 1);
    });

    test('updates last seen and keeps first seen for known ones', () {
      store.addNew([_job('1')], now: monday);
      store.addNew([_job('1', title: 'Renamed')], now: tuesday);

      final stored = store.find(_job('1').hash)!;
      expect(stored.firstSeen, monday);
      expect(stored.lastSeen, tuesday);
      expect(stored.opportunity.title, 'Staff Flutter Engineer', reason: 'the first version is kept');
    });

    test('starts as new, with no score', () {
      store.addNew([_job('1')], now: monday);
      final stored = store.find(_job('1').hash)!;
      expect(stored.status, OpportunityStatus.newItem);
      expect(stored.score, isNull);
      expect(stored.statusChangedAt, isNull);
    });
  });

  test('round trips every field', () {
    final job = _job(
      '1',
      raw: {
        'id': 1,
        'tags': ['flutter', 'dart'],
        'salary': null,
      },
    );
    store.addNew([job], now: monday);

    final read = store.find(job.hash)!.opportunity;
    expect(read.hash, job.hash);
    expect(read.source, 'remoteok');
    expect(read.externalId, '1');
    expect(read.kind, OpportunityKind.job);
    expect(read.organization, 'Acme');
    expect(read.url, job.url);
    expect(read.description, job.description);
    expect(read.contractType, ContractType.contractor);
    expect(read.workModel, WorkModel.remote);
    expect(read.location, 'Worldwide');
    expect(read.pay, job.pay);
    expect(read.pay!.min, isA<int>());
    expect(read.deadline, DateTime(2027, 1, 15));
    expect(read.publishedAt, DateTime.utc(2026, 12, 1, 9));
    expect(read.raw, job.raw);
  });

  test('round trips an opportunity with only the required fields', () {
    final bare = Opportunity(
      source: 'pncp',
      kind: OpportunityKind.tender,
      title: 'Consultoria em transformação digital',
      url: Uri.parse('https://pncp.gov.br/app/editais/1'),
    );
    store.addNew([bare], now: monday);

    final read = store.find(bare.hash)!.opportunity;
    expect(read.kind, OpportunityKind.tender);
    expect(read.pay, isNull);
    expect(read.deadline, isNull);
    expect(read.raw, isNull);
    expect(read.contractType, ContractType.unknown);
  });

  test('find returns null for an unknown hash', () {
    expect(store.find('nope'), isNull);
  });

  group('status', () {
    test('changes and lists by status, oldest first', () {
      store.addNew([_job('2')], now: tuesday);
      store.addNew([_job('1')], now: monday);
      store.addNew([_job('3')], now: tuesday);

      expect(store.setStatus(_job('3').hash, OpportunityStatus.sent, now: tuesday), isTrue);

      expect(store.withStatus(OpportunityStatus.newItem).map((s) => s.opportunity.externalId), ['1', '2']);
      final sent = store.withStatus(OpportunityStatus.sent).single;
      expect(sent.opportunity.externalId, '3');
      expect(sent.statusChangedAt, tuesday);
    });

    test('returns false for an unknown hash', () {
      expect(store.setStatus('nope', OpportunityStatus.applied), isFalse);
    });

    test('is kept when the opportunity shows up again', () {
      store.addNew([_job('1')], now: monday);
      store.setStatus(_job('1').hash, OpportunityStatus.dismissed);
      expect(store.addNew([_job('1')], now: tuesday), isEmpty);
      expect(store.find(_job('1').hash)!.status, OpportunityStatus.dismissed);
    });
  });

  group('score', () {
    test('saves score and reason', () {
      store.addNew([_job('1')], now: monday);
      expect(store.setScore(_job('1').hash, 82, 'Staff Flutter, remote, USD'), isTrue);
      final stored = store.find(_job('1').hash)!;
      expect(stored.score, 82);
      expect(stored.scoreReason, 'Staff Flutter, remote, USD');
    });

    test('rejects scores outside 0 to 100', () {
      expect(() => store.setScore('x', 101, ''), throwsRangeError);
    });
  });

  group('file database', () {
    late Directory dir;

    setUp(() => dir = Directory.systemTemp.createTempSync('harrier_store_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('keeps the history between opens', () {
      final path = '${dir.path}/harrier.db';
      final first = OpportunityStore.open(path);
      first.addNew([_job('1')], now: monday);
      first.close();

      final second = OpportunityStore.open(path);
      addTearDown(second.close);
      expect(second.version, schemaVersion);
      expect(second.addNew([_job('1'), _job('2')], now: tuesday).map((o) => o.externalId), ['2']);
    });
  });

  group('findByPrefix', () {
    test('finds by the start of the hash, ignoring case', () {
      store.addNew([_job('1'), _job('2')], now: monday);
      final hash = _job('1').hash;
      expect(store.findByPrefix(hash.substring(0, 8).toUpperCase()).single.hash, hash);
      expect(store.findByPrefix(''), isEmpty, reason: 'an empty prefix must not match everything');
    });

    test('rejects text that is not hex', () {
      store.addNew([_job('1')], now: monday);
      expect(store.findByPrefix('%'), isEmpty);
      expect(store.findByPrefix('zz'), isEmpty);
    });
  });

  group('source runs', () {
    test('keeps the last run of each source', () {
      store.recordSourceRun(SourceRun(source: 'remoteok', ranAt: monday, ok: true, fetched: 100, added: 40));
      store.recordSourceRun(SourceRun(source: 'remoteok', ranAt: tuesday, ok: true, fetched: 100, added: 3));
      store.recordSourceRun(
        SourceRun(source: 'remotive', ranAt: tuesday, ok: false, error: 'remotive.com answered 503'),
      );

      final runs = store.sourceRuns();
      expect(runs.keys, ['remoteok', 'remotive']);
      expect(runs['remoteok']!.ranAt, tuesday);
      expect(runs['remoteok']!.added, 3);
      expect(runs['remotive']!.ok, isFalse);
      expect(runs['remotive']!.error, 'remotive.com answered 503');
    });
  });

  test('latest gives the newest first, up to a limit', () {
    store.addNew([_job('1'), _job('2')], now: monday);
    store.addNew([_job('3')], now: tuesday);
    expect(store.latest(OpportunityStatus.newItem, limit: 1).single.opportunity.externalId, '3');
    expect(store.latest(OpportunityStatus.newItem, limit: 10), hasLength(3));
    expect(store.latest(OpportunityStatus.sent, limit: 10), isEmpty);
  });

  test('keptSince leaves out filtered and older ones', () {
    store.addNew([_job('old')], now: monday);
    store.addNew([_job('new'), _job('sent'), _job('filtered')], now: tuesday);
    store.setStatus(_job('sent').hash, OpportunityStatus.sent);
    store.setStatus(_job('filtered').hash, OpportunityStatus.filtered);
    expect(store.keptSince(tuesday).map((item) => item.opportunity.externalId), unorderedEquals(['new', 'sent']));
    expect(store.keptSince(monday), hasLength(3));
  });

  test('counts by source and status, and lists scores', () {
    expect(store.counts(), isEmpty);
    store.addNew([_job('1'), _job('2'), _job('3')], now: monday);
    store.setStatus(_job('3').hash, OpportunityStatus.filtered);
    store.setScore(_job('1').hash, 40, 'So so');
    store.setScore(_job('2').hash, 90, 'Good');
    expect(store.counts(), {
      'remoteok': {OpportunityStatus.newItem: 2, OpportunityStatus.filtered: 1},
    });
    expect(store.scores(OpportunityStatus.newItem), [90, 40]);
    expect(store.scores(OpportunityStatus.filtered), isEmpty);
  });

  test('the filtered status round trips', () {
    store.addNew([_job('1')], now: monday);
    store.setStatus(_job('1').hash, OpportunityStatus.filtered);
    expect(store.withStatus(OpportunityStatus.filtered).single.status, OpportunityStatus.filtered);
  });
}
