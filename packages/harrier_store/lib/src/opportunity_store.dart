import 'dart:convert';

import 'package:harrier_core/harrier_core.dart';
import 'package:sqlite3/sqlite3.dart';

import 'schema.dart';

/// Where an opportunity is in its life.
enum OpportunityStatus {
  /// Collected, not emailed yet.
  newItem('new'),

  /// Emailed in a digest.
  sent('sent'),

  /// Marked as applied from the digest.
  applied('applied'),

  /// Marked as not interesting from the digest.
  dismissed('dismissed'),

  /// Collected but dropped by the fixed filter, or the same job as one kept before. Never emailed.
  filtered('filtered');

  const OpportunityStatus(this.key);

  /// Value stored in the database.
  final String key;

  static OpportunityStatus fromKey(String key) => values.firstWhere(
    (status) => status.key == key,
    orElse: () => throw StateError('Unknown status `$key` in the database'),
  );
}

/// An opportunity as kept in the history.
final class StoredOpportunity {
  const StoredOpportunity({
    required this.opportunity,
    required this.firstSeen,
    required this.lastSeen,
    required this.status,
    this.statusChangedAt,
    this.score,
    this.scoreReason,
  });

  final Opportunity opportunity;

  /// When a run first collected it. UTC.
  final DateTime firstSeen;

  /// When a run last collected it. UTC.
  final DateTime lastSeen;

  final OpportunityStatus status;
  final DateTime? statusChangedAt;

  /// From 0 to 100, once scored.
  final int? score;
  final String? scoreReason;

  String get hash => opportunity.hash;
}

/// The result of one fetch of one source.
final class SourceRun {
  const SourceRun({
    required this.source,
    required this.ranAt,
    required this.ok,
    this.fetched = 0,
    this.added = 0,
    this.error,
  });

  /// Source id, like `remoteok`.
  final String source;
  final DateTime ranAt;
  final bool ok;

  /// How many opportunities the source returned.
  final int fetched;

  /// How many of those were not seen before.
  final int added;

  /// Why the fetch failed, when it did.
  final String? error;
}

/// The local SQLite history of every opportunity seen.
///
/// Deduplication happens here: [addNew] stores only hashes it has not seen and
/// returns them, so nothing shows up twice in a digest.
final class OpportunityStore {
  OpportunityStore._(this._db) {
    _db.execute('PRAGMA foreign_keys = ON');
    // The daily run and the desktop app may write at the same moment.
    _db.execute('PRAGMA busy_timeout = 5000');
    _migrate();
  }

  /// Opens or creates the database file at [path].
  factory OpportunityStore.open(String path) => OpportunityStore._(sqlite3.open(path));

  /// A database that lives only in memory, for tests.
  factory OpportunityStore.inMemory() => OpportunityStore._(sqlite3.openInMemory());

  final Database _db;

  /// The schema version of the open database.
  int get version => _db.userVersion;

  void _migrate() {
    final current = _db.userVersion;
    if (current > schemaVersion) {
      throw StateError('The database is at schema version $current, newer than this Harrier ($schemaVersion)');
    }
    for (var step = current; step < schemaVersion; step++) {
      _transaction(() {
        _db.execute(migrations[step]);
        _db.userVersion = step + 1;
      });
    }
  }

  T _transaction<T>(T Function() body) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      final result = body();
      _db.execute('COMMIT');
      return result;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Stores the opportunities not seen before and returns them, in order.
  ///
  /// Ones already in the history only get their last seen time updated.
  /// Duplicates inside [opportunities] count once.
  List<Opportunity> addNew(Iterable<Opportunity> opportunities, {DateTime? now}) {
    final seenAt = _time(now ?? DateTime.now());
    final insert = _db.prepare('''
      INSERT INTO opportunities (
        hash, source, external_id, kind, title, organization, url, description, contract_type, work_model,
        location, pay_currency, pay_min, pay_max, pay_period, deadline, published_at, raw, first_seen, last_seen
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT (hash) DO NOTHING
    ''');
    final touch = _db.prepare('UPDATE opportunities SET last_seen = ? WHERE hash = ?');
    try {
      return _transaction(() {
        final added = <Opportunity>[];
        for (final opportunity in opportunities) {
          final pay = opportunity.pay;
          insert.execute([
            opportunity.hash,
            opportunity.source,
            opportunity.externalId,
            opportunity.kind.name,
            opportunity.title,
            opportunity.organization,
            opportunity.url.toString(),
            opportunity.description,
            opportunity.contractType.name,
            opportunity.workModel.name,
            opportunity.location,
            pay?.currency,
            pay?.min,
            pay?.max,
            pay?.period.name,
            _optionalTime(opportunity.deadline),
            _optionalTime(opportunity.publishedAt),
            opportunity.raw == null ? null : jsonEncode(opportunity.raw),
            seenAt,
            seenAt,
          ]);
          if (_db.updatedRows == 1) {
            added.add(opportunity);
          } else {
            touch.execute([seenAt, opportunity.hash]);
          }
        }
        return added;
      });
    } finally {
      insert.close();
      touch.close();
    }
  }

  /// The stored opportunity with [hash], if any.
  StoredOpportunity? find(String hash) {
    final rows = _db.select('SELECT * FROM opportunities WHERE hash = ?', [hash]);
    return rows.isEmpty ? null : _read(rows.single);
  }

  /// Opportunities whose hash starts with [prefix], for short ids typed by people.
  List<StoredOpportunity> findByPrefix(String prefix) {
    final cleaned = prefix.trim().toLowerCase();
    if (!RegExp(r'^[0-9a-f]+$').hasMatch(cleaned)) return const [];
    return [
      for (final row in _db.select('SELECT * FROM opportunities WHERE hash LIKE ? ORDER BY hash', ['$cleaned%']))
        _read(row),
    ];
  }

  /// Opportunities with [status], oldest first.
  List<StoredOpportunity> withStatus(OpportunityStatus status) => [
    for (final row in _db.select('SELECT * FROM opportunities WHERE status = ? ORDER BY first_seen, hash', [
      status.key,
    ]))
      _read(row),
  ];

  /// The [limit] opportunities with [status] seen most recently for the first time, newest first.
  List<StoredOpportunity> latest(OpportunityStatus status, {required int limit}) => [
    for (final row in _db.select(
      'SELECT * FROM opportunities WHERE status = ? ORDER BY first_seen DESC, hash LIMIT ?',
      [status.key, limit],
    ))
      _read(row),
  ];

  /// Opportunities first seen since [since] that were not filtered out, oldest first.
  List<StoredOpportunity> keptSince(DateTime since) => [
    for (final row in _db.select(
      'SELECT * FROM opportunities WHERE status != ? AND first_seen >= ? ORDER BY first_seen, hash',
      [OpportunityStatus.filtered.key, _time(since)],
    ))
      _read(row),
  ];

  /// How many opportunities there are in each status, by source id.
  Map<String, Map<OpportunityStatus, int>> counts() {
    final counts = <String, Map<OpportunityStatus, int>>{};
    for (final row in _db.select(
      'SELECT source, status, count(*) AS n FROM opportunities GROUP BY source, status ORDER BY source, status',
    )) {
      final status = OpportunityStatus.fromKey(row['status'] as String);
      (counts[row['source'] as String] ??= {})[status] = row['n'] as int;
    }
    return counts;
  }

  /// Every score of the opportunities with [status], highest first.
  List<int> scores(OpportunityStatus status) => [
    for (final row in _db.select(
      'SELECT score FROM opportunities WHERE status = ? AND score IS NOT NULL ORDER BY score DESC',
      [status.key],
    ))
      row['score'] as int,
  ];

  /// Sets the status of [hash]. Returns false when there is no such opportunity.
  bool setStatus(String hash, OpportunityStatus status, {DateTime? now}) {
    _db.execute('UPDATE opportunities SET status = ?, status_changed_at = ? WHERE hash = ?', [
      status.key,
      _time(now ?? DateTime.now()),
      hash,
    ]);
    return _db.updatedRows == 1;
  }

  /// Saves the score of [hash], from 0 to 100, with its one line reason.
  /// Returns false when there is no such opportunity.
  bool setScore(String hash, int score, String reason) {
    RangeError.checkValueInInterval(score, 0, 100, 'score');
    _db.execute('UPDATE opportunities SET score = ?, score_reason = ? WHERE hash = ?', [score, reason, hash]);
    return _db.updatedRows == 1;
  }

  /// Saves the result of fetching [source], replacing the previous one.
  void recordSourceRun(SourceRun run) {
    _db.execute(
      'INSERT OR REPLACE INTO source_runs (source, ran_at, ok, fetched, added, error) VALUES (?, ?, ?, ?, ?, ?)',
      [run.source, _time(run.ranAt), run.ok ? 1 : 0, run.fetched, run.added, run.error],
    );
  }

  /// The last fetch of every source that has run, by source id.
  Map<String, SourceRun> sourceRuns() => {
    for (final row in _db.select('SELECT * FROM source_runs ORDER BY source'))
      row['source'] as String: SourceRun(
        source: row['source'] as String,
        ranAt: DateTime.parse(row['ran_at'] as String),
        ok: row['ok'] == 1,
        fetched: row['fetched'] as int,
        added: row['added'] as int,
        error: row['error'] as String?,
      ),
  };

  /// How many opportunities the history holds.
  int get count => _db.select('SELECT count(*) AS n FROM opportunities').single['n'] as int;

  void close() => _db.close();

  StoredOpportunity _read(Row row) {
    final currency = row['pay_currency'] as String?;
    final payMin = row['pay_min'] as num?;
    final payMax = row['pay_max'] as num?;
    final raw = row['raw'] as String?;
    return StoredOpportunity(
      opportunity: Opportunity(
        source: row['source'] as String,
        externalId: row['external_id'] as String?,
        kind: OpportunityKind.values.byName(row['kind'] as String),
        title: row['title'] as String,
        organization: row['organization'] as String?,
        url: Uri.parse(row['url'] as String),
        description: row['description'] as String?,
        contractType: ContractType.values.byName(row['contract_type'] as String),
        workModel: WorkModel.values.byName(row['work_model'] as String),
        location: row['location'] as String?,
        pay: currency == null || (payMin == null && payMax == null)
            ? null
            : Pay(
                currency: currency,
                min: _wholeIfExact(payMin),
                max: _wholeIfExact(payMax),
                period: PayPeriod.values.byName(row['pay_period'] as String),
              ),
        deadline: _parseOptional(row['deadline']),
        publishedAt: _parseOptional(row['published_at']),
        raw: raw == null ? null : (jsonDecode(raw) as Map).cast<String, Object?>(),
      ),
      firstSeen: DateTime.parse(row['first_seen'] as String),
      lastSeen: DateTime.parse(row['last_seen'] as String),
      status: OpportunityStatus.fromKey(row['status'] as String),
      statusChangedAt: _parseOptional(row['status_changed_at']),
      score: row['score'] as int?,
      scoreReason: row['score_reason'] as String?,
    );
  }
}

String _time(DateTime time) => time.toUtc().toIso8601String();

/// Deadlines and publish dates keep the time zone they came with, so a date
/// stays on the same calendar day.
String? _optionalTime(DateTime? time) => time?.toIso8601String();

DateTime? _parseOptional(Object? value) => value == null ? null : DateTime.parse(value as String);

/// SQLite returns REAL columns as doubles: give back `5000` rather than `5000.0`.
num? _wholeIfExact(num? value) => value != null && value == value.truncate() ? value.toInt() : value;
