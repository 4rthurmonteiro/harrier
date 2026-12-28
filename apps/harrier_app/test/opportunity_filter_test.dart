import 'package:flutter_test/flutter_test.dart';
import 'package:harrier_app/src/opportunity_filter.dart';
import 'package:harrier_app/src/score_chart.dart';
import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_store/harrier_store.dart';

StoredOpportunity _item(String title, {int? score, String source = 'a', DateTime? published}) => StoredOpportunity(
  opportunity: Opportunity(
    source: source,
    kind: OpportunityKind.job,
    title: title,
    url: Uri.parse('https://example.com/$title'),
    publishedAt: published,
  ),
  firstSeen: DateTime(2026, 12, 5),
  lastSeen: DateTime(2026, 12, 5),
  status: OpportunityStatus.newItem,
  score: score,
);

void main() {
  test('sorts by score, then newest, with unscored ones last', () {
    final items = [
      _item('unscored'),
      _item('old', score: 70, published: DateTime(2026, 12)),
      _item('seen', score: 70),
      _item('new', score: 70, published: DateTime(2026, 12, 9)),
      _item('zero', score: 0),
      _item('best', score: 90),
    ];
    expect(
      [for (final item in filterAndSort(items, const ListFilter())) item.opportunity.title],
      ['best', 'new', 'seen', 'old', 'zero', 'unscored'],
    );
  });

  test('a lowest score leaves unscored ones out, and can be cleared', () {
    const filter = ListFilter(minScore: 0, source: 'a');
    expect(filter.matches(_item('x')), isFalse);
    expect(filter.matches(_item('x', score: 0)), isTrue);
    expect(filter.matches(_item('x', score: 0, source: 'b')), isFalse);
    final cleared = filter.copyWith(minScore: () => null, source: () => null);
    expect(cleared.matches(_item('x', source: 'b')), isTrue);
  });

  test('counts scores in bands of ten, with 100 in the last one', () {
    expect(scoreBands([0, 9, 10, 59, 60, 90, 99, 100]), [2, 1, 0, 0, 0, 1, 1, 0, 0, 3]);
    expect(scoreBands([]), List.filled(10, 0));
  });
}
