import 'package:harrier_store/harrier_store.dart';

/// What the list shows, besides the status.
final class ListFilter {
  const ListFilter({this.source, this.minScore, this.query = ''});

  /// Source id, or null for every source.
  final String? source;

  /// Lowest score shown, or null to show unscored ones too.
  final int? minScore;

  /// Text looked for in the title, the organization and the reason.
  final String query;

  ListFilter copyWith({String? Function()? source, int? Function()? minScore, String? query}) => ListFilter(
    source: source == null ? this.source : source(),
    minScore: minScore == null ? this.minScore : minScore(),
    query: query ?? this.query,
  );

  bool matches(StoredOpportunity item) {
    final opportunity = item.opportunity;
    if (source != null && opportunity.source != source) return false;
    if (minScore != null && (item.score ?? -1) < minScore!) return false;
    final words = query.toLowerCase().split(RegExp(r'\s+')).where((word) => word.isNotEmpty);
    final text = '${opportunity.title} ${opportunity.organization ?? ''} ${item.scoreReason ?? ''}'.toLowerCase();
    return words.every(text.contains);
  }
}

/// The [items] that match, best score first, then newest. Unscored ones go last.
List<StoredOpportunity> filterAndSort(Iterable<StoredOpportunity> items, ListFilter filter) =>
    items.where(filter.matches).toList()..sort((a, b) {
      final byScore = (b.score ?? -1).compareTo(a.score ?? -1);
      return byScore != 0 ? byScore : publishedOrSeen(b).compareTo(publishedOrSeen(a));
    });

DateTime publishedOrSeen(StoredOpportunity item) => item.opportunity.publishedAt ?? item.firstSeen;

/// `2026-12-08`.
String day(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
