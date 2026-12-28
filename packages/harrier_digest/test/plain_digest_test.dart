import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_digest/harrier_digest.dart';
import 'package:harrier_store/harrier_store.dart';
import 'package:test/test.dart';

StoredOpportunity _item(
  String id, {
  int? score,
  String? reason,
  DateTime? published,
  Pay? pay,
  ContractType contractType = ContractType.unknown,
  DateTime? deadline,
}) => StoredOpportunity(
  opportunity: Opportunity(
    source: 'remoteok',
    externalId: id,
    kind: OpportunityKind.job,
    title: 'Job $id',
    organization: 'Org $id',
    url: Uri.parse('https://example.com/$id'),
    location: 'Worldwide',
    workModel: WorkModel.remote,
    contractType: contractType,
    pay: pay,
    deadline: deadline,
    publishedAt: published,
  ),
  firstSeen: DateTime.utc(2026, 12, 8),
  lastSeen: DateTime.utc(2026, 12, 8),
  status: OpportunityStatus.newItem,
  score: score,
  scoreReason: reason,
);

void main() {
  group('selectForDigest', () {
    final today = DateTime(2026, 12, 8, 7);

    test('leaves out items whose deadline passed while they waited', () {
      final picked = selectForDigest([
        _item('yesterday', score: 90, deadline: DateTime(2026, 12, 7)),
        _item('today', score: 80, deadline: DateTime(2026, 12, 8)),
        _item('open', score: 70),
      ], now: today);
      expect(picked.map((item) => item.opportunity.externalId), ['today', 'open']);
    });

    test('puts scored items first, best first, then the newest', () {
      final picked = selectForDigest([
        _item('a', published: DateTime.utc(2026, 12, 1)),
        _item('b', score: 70),
        _item('c', published: DateTime.utc(2026, 12, 7)),
        _item('d', score: 90),
      ], now: today);
      expect(picked.map((item) => item.opportunity.externalId), ['d', 'b', 'c', 'a']);
    });

    test('leaves out items below the cutoff but keeps unscored ones', () {
      final picked = selectForDigest(
        [_item('a', score: 40), _item('b', score: 60), _item('c')],
        now: today,
        cutoffScore: 60,
      );
      expect(picked.map((item) => item.opportunity.externalId), ['b', 'c']);
    });

    test('holds at most ten items', () {
      expect(selectForDigest([for (var i = 0; i < 15; i++) _item('$i')], now: today), hasLength(digestLimit));
    });
  });

  test('renders every item with its source, link and short id', () {
    final item = _item(
      '1',
      score: 82,
      reason: 'Staff Flutter, remote',
      contractType: ContractType.pj,
      pay: const Pay(currency: 'BRL', min: 20000, max: 25000, period: PayPeriod.month),
      deadline: DateTime(2027, 1, 15),
    );
    final text = renderPlainDigest(
      [item, _item('2')],
      date: DateTime(2026, 12, 8),
      sourceNames: {'remoteok': 'Remote OK'},
    );
    expect(text, '''
Harrier digest for 2026-12-08: 2 opportunities

1. Job 1
   Score 82: Staff Flutter, remote
   Org 1, via Remote OK
   Worldwide | remote | PJ | BRL 20000 to 25000 per month
   Apply by 2027-01-15
   https://example.com/1
   id ${shortId(item.hash)}

2. Job 2
   Org 2, via Remote OK
   Worldwide | remote
   https://example.com/2
   id ${shortId(_item('2').hash)}''');
  });

  test('says opportunity in the singular for one item', () {
    expect(
      renderPlainDigest([_item('1')], date: DateTime(2026, 12, 8)),
      startsWith('Harrier digest for 2026-12-08: 1 opportunity\n'),
    );
  });
}
