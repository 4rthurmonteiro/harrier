import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_store/harrier_store.dart';

/// Most items a digest holds.
const digestLimit = 10;

/// Picks what goes in a digest: best score first, then newest, at most [max].
///
/// Items closed by the day of [now] are left out, since they may have waited
/// past their deadline. So are items scored below [cutoffScore]. Unscored items are kept,
/// after the scored ones, since scoring may not be set up.
List<StoredOpportunity> selectForDigest(
  Iterable<StoredOpportunity> candidates, {
  required DateTime now,
  int max = digestLimit,
  int? cutoffScore,
}) {
  final eligible = [
    for (final item in candidates)
      if (!item.opportunity.isClosedAt(now))
        if (cutoffScore == null || item.score == null || item.score! >= cutoffScore) item,
  ];
  eligible.sort((a, b) {
    final byScore = (b.score ?? -1).compareTo(a.score ?? -1);
    if (byScore != 0) return byScore;
    final aDate = a.opportunity.publishedAt ?? a.firstSeen;
    final bDate = b.opportunity.publishedAt ?? b.firstSeen;
    return bDate.compareTo(aDate);
  });
  return eligible.take(max).toList();
}

/// Short id shown next to each item, enough for `harrier mark`.
String shortId(String hash) => hash.substring(0, 8);

/// The email subject for a digest of [count] items.
String digestSubject(int count, {required DateTime date}) =>
    'Harrier: $count new ${count == 1 ? 'opportunity' : 'opportunities'} for ${_day(date)}';

/// The digest as plain text, one block per item.
///
/// [sourceNames] maps source ids to the names shown, like `remoteok` to
/// `Remote OK`. Each item names its source and links to the posting there, as
/// the sources ask.
String renderPlainDigest(
  List<StoredOpportunity> items, {
  required DateTime date,
  Map<String, String> sourceNames = const {},
}) {
  final buffer = StringBuffer()
    ..writeln(
      'Harrier digest for ${_day(date)}: ${items.length} ${items.length == 1 ? 'opportunity' : 'opportunities'}',
    )
    ..writeln();
  for (final (index, item) in items.indexed) {
    final opportunity = item.opportunity;
    final source = sourceNames[opportunity.source] ?? opportunity.source;
    buffer.writeln('${index + 1}. ${opportunity.title}');
    if (item.score != null) {
      buffer.writeln('   Score ${item.score}${item.scoreReason == null ? '' : ': ${item.scoreReason}'}');
    }
    buffer.writeln('   ${[?opportunity.organization, 'via $source'].join(', ')}');
    final details = [
      ?opportunity.location,
      if (opportunity.workModel != WorkModel.unknown) opportunity.workModel.name,
      if (opportunity.contractType != ContractType.unknown) opportunity.contractType.name.toUpperCaseIfAcronym(),
      if (opportunity.pay case final pay?) '$pay',
    ];
    if (details.isNotEmpty) buffer.writeln('   ${details.join(' | ')}');
    if (opportunity.deadline case final deadline?) buffer.writeln('   Apply by ${_day(deadline)}');
    buffer
      ..writeln('   ${opportunity.url}')
      ..writeln('   id ${shortId(item.hash)}')
      ..writeln();
  }
  return buffer.toString().trimRight();
}

String _day(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

extension on String {
  /// `clt` and `pj` read better in capitals.
  String toUpperCaseIfAcronym() => this == 'clt' || this == 'pj' ? toUpperCase() : this;
}
