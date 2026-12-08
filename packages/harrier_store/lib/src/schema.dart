/// Schema migrations, in order. Migration `n` takes the database from version
/// `n` to `n + 1`, tracked in `PRAGMA user_version`.
///
/// Never edit a migration that has shipped: add a new one at the end.
const migrations = <String>[
  // 0 -> 1: opportunities with history, status and score.
  '''
  CREATE TABLE opportunities (
    hash TEXT PRIMARY KEY,
    source TEXT NOT NULL,
    external_id TEXT,
    kind TEXT NOT NULL,
    title TEXT NOT NULL,
    organization TEXT,
    url TEXT NOT NULL,
    description TEXT,
    contract_type TEXT NOT NULL,
    work_model TEXT NOT NULL,
    location TEXT,
    pay_currency TEXT,
    pay_min REAL,
    pay_max REAL,
    pay_period TEXT,
    deadline TEXT,
    published_at TEXT,
    raw TEXT,
    first_seen TEXT NOT NULL,
    last_seen TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'new',
    status_changed_at TEXT,
    score INTEGER,
    score_reason TEXT
  ) STRICT;
  CREATE INDEX opportunities_status ON opportunities (status);
  CREATE INDEX opportunities_first_seen ON opportunities (first_seen);
  ''',
  // 1 -> 2: the last fetch of each source, for `harrier sources`.
  '''
  CREATE TABLE source_runs (
    source TEXT PRIMARY KEY,
    ran_at TEXT NOT NULL,
    ok INTEGER NOT NULL,
    fetched INTEGER NOT NULL,
    added INTEGER NOT NULL,
    error TEXT
  ) STRICT;
  ''',
];

/// The schema version this code writes.
int get schemaVersion => migrations.length;
