import 'opportunity.dart';

/// A place opportunities are collected from: an API, an RSS feed or an email alert.
///
/// Each connector in harrier_sources implements this. A source only collects
/// and maps to [Opportunity]: deduplication, filtering and scoring happen later.
abstract interface class Source {
  /// Short stable id, like `remoteok` or `hn_whoishiring`. Stored with every
  /// opportunity and part of its hash, so it must never change.
  String get id;

  /// Name shown to people, like `RemoteOK`.
  String get name;

  /// Collects the opportunities currently published.
  ///
  /// Throws when the source cannot be read, so the run can report it and carry
  /// on with the other sources.
  Future<List<Opportunity>> fetch();
}
