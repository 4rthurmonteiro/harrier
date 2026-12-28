import 'package:harrier_core/harrier_core.dart';
import 'package:test/test.dart';

void main() {
  group('Opportunity', () {
    test('defaults unknown fields to unknown', () {
      final opportunity = Opportunity(
        source: 'remoteok',
        kind: OpportunityKind.job,
        title: 'Staff Flutter Engineer',
        url: Uri.parse('https://example.com/jobs/1'),
      );
      expect(opportunity.contractType, ContractType.unknown);
      expect(opportunity.workModel, WorkModel.unknown);
      expect(opportunity.pay, isNull);
      expect(opportunity.deadline, isNull);
    });

    test('is closed only after the last day', () {
      Opportunity until(DateTime? deadline) => Opportunity(
        source: 'x',
        kind: OpportunityKind.job,
        title: 'x',
        url: Uri.parse('https://example.com'),
        deadline: deadline,
      );
      final lastDay = DateTime(2026, 12, 8);
      expect(until(lastDay).isClosedAt(DateTime(2026, 12, 8, 23, 59)), isFalse);
      expect(until(lastDay).isClosedAt(DateTime(2026, 12, 9)), isTrue);
      expect(until(null).isClosedAt(DateTime(2026, 12, 9)), isFalse);
    });

    test('computes its hash from source and external id', () {
      final url = Uri.parse('https://example.com/jobs/1');
      final opportunity = Opportunity(
        source: 'remoteok',
        externalId: '1',
        kind: OpportunityKind.job,
        title: 'AI-Native Software Engineer',
        url: url,
        contractType: ContractType.contractor,
        workModel: WorkModel.remote,
        pay: const Pay(currency: 'USD', min: 8000, max: 10000, period: PayPeriod.month),
      );
      expect(opportunity.hash, opportunityHash(source: 'remoteok', externalId: '1', url: url));
    });

    test('same posting from the same source gives the same hash', () {
      Opportunity make(String link) =>
          Opportunity(source: 'gupy', kind: OpportunityKind.job, title: 'Dev Flutter', url: Uri.parse(link));
      expect(make('https://example.com/vaga/9?utm_source=x').hash, make('https://example.com/vaga/9').hash);
    });
  });

  group('Pay', () {
    test('describes ranges, single amounts and open ends', () {
      expect(const Pay(currency: 'USD', min: 50, max: 80, period: PayPeriod.hour).toString(), 'USD 50 to 80 per hour');
      expect(
        const Pay(currency: 'BRL', min: 15000, max: 15000, period: PayPeriod.month).toString(),
        'BRL 15000 per month',
      );
      expect(const Pay(currency: 'EUR', min: 5000).toString(), 'EUR from 5000');
      expect(const Pay(currency: 'EUR', max: 5000, period: PayPeriod.project).toString(), 'EUR up to 5000 per project');
    });

    test('compares by value', () {
      expect(const Pay(currency: 'USD', min: 1, max: 2), const Pay(currency: 'USD', min: 1, max: 2));
      expect(const Pay(currency: 'USD', min: 1, max: 2), isNot(const Pay(currency: 'EUR', min: 1, max: 2)));
    });
  });
}
