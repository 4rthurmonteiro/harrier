import 'package:harrier_core/harrier_core.dart';
import 'package:test/test.dart';

final _criteria = Criteria.parse('''
profile:
  titles:
    mobile: [Flutter, Mobile Engineer]
    ai_native: [Agentic Engineer]
    fde: [FDE]
  description_keywords: [Claude Code, AI-native]
work_model: [remote]
contract_types: [contractor, clt, pj, freelance]
currencies:
  contractor: [USD, EUR]
  freelance: [USD, EUR]
  clt: [BRL]
  pj: [BRL, USD]
  tender: [BRL]
countries: [BR, worldwide]
min_pay:
  freelance_hourly: 40
  contractor_monthly: 6000
  clt_monthly: 15000
''');

final _filter = OpportunityFilter(_criteria, clock: () => DateTime(2026, 12, 8, 10));

Opportunity _job({
  String title = 'Senior Flutter Engineer',
  String? description,
  OpportunityKind kind = OpportunityKind.job,
  ContractType contractType = ContractType.contractor,
  WorkModel workModel = WorkModel.remote,
  String? location = 'Worldwide',
  Pay? pay,
  DateTime? deadline,
}) => Opportunity(
  source: 'test',
  kind: kind,
  title: title,
  url: Uri.parse('https://example.com/1'),
  description: description,
  contractType: contractType,
  workModel: workModel,
  location: location,
  pay: pay,
  deadline: deadline,
);

RuleOutcome _outcome(Opportunity opportunity, String rule) =>
    _filter.check(opportunity).results.singleWhere((result) => result.rule == rule).outcome;

void main() {
  group('profile', () {
    test('passes on a title match, ignoring case', () {
      expect(_outcome(_job(title: 'Lead FLUTTER developer'), 'profile'), RuleOutcome.pass);
      expect(_outcome(_job(title: 'Agentic Engineer (Claude)'), 'profile'), RuleOutcome.pass);
    });

    test('matches whole words only', () {
      expect(_outcome(_job(title: 'Flutterwave Backend Engineer'), 'profile'), RuleOutcome.fail);
    });

    test('keeps the case of acronyms', () {
      expect(_outcome(_job(title: 'FDE, Applied AI'), 'profile'), RuleOutcome.pass);
      expect(_outcome(_job(title: 'Fde manager'), 'profile'), RuleOutcome.fail);
    });

    test('passes on a description keyword when the title is generic', () {
      final job = _job(title: 'Senior Software Engineer', description: 'We work AI-native with Claude Code daily.');
      final result = _filter.check(job).results.first;
      expect(result.outcome, RuleOutcome.pass);
      expect(result.reason, contains('Claude Code'));
    });

    test('counts a description keyword only in an engineering role', () {
      const description = 'Join our AI-native team. We use Claude Code every day.';
      expect(_outcome(_job(title: 'Account Executive', description: description), 'profile'), RuleOutcome.fail);
      expect(_outcome(_job(title: 'Head of Campaigns', description: description), 'profile'), RuleOutcome.fail);
      expect(_outcome(_job(title: 'Backend Developer', description: description), 'profile'), RuleOutcome.pass);
      expect(_outcome(_job(title: 'Desenvolvedora Full Stack', description: description), 'profile'), RuleOutcome.pass);
    });

    test('fails when nothing matches', () {
      expect(_outcome(_job(title: 'Java Developer', description: 'Spring'), 'profile'), RuleOutcome.fail);
    });

    test('skips tenders and grants', () {
      expect(_outcome(_job(title: 'Pregão eletrônico', kind: OpportunityKind.tender), 'profile'), RuleOutcome.pass);
    });
  });

  group('work model', () {
    test('passes remote, fails onsite, keeps unknown', () {
      expect(_outcome(_job(), 'work_model'), RuleOutcome.pass);
      expect(_outcome(_job(workModel: WorkModel.onsite), 'work_model'), RuleOutcome.fail);
      expect(_outcome(_job(workModel: WorkModel.unknown), 'work_model'), RuleOutcome.unknown);
    });
  });

  group('contract type', () {
    test('passes CLT and PJ, keeps unknown', () {
      expect(_outcome(_job(contractType: ContractType.clt), 'contract_type'), RuleOutcome.pass);
      expect(_outcome(_job(contractType: ContractType.pj), 'contract_type'), RuleOutcome.pass);
      expect(_outcome(_job(contractType: ContractType.unknown), 'contract_type'), RuleOutcome.unknown);
    });

    test('fails a contract type left out of the criteria', () {
      final filter = OpportunityFilter(
        Criteria.parse('''
profile: {titles: {mobile: [Flutter]}}
work_model: [remote]
contract_types: [clt]
currencies: {clt: [BRL]}
countries: [BR]
'''),
      );
      final verdict = filter.check(_job(contractType: ContractType.freelance));
      expect(verdict.passed, isFalse);
      expect(verdict.failures.single.rule, 'contract_type');
    });
  });

  group('currency', () {
    test('follows the contract type', () {
      expect(
        _outcome(
          _job(
            contractType: ContractType.clt,
            pay: const Pay(currency: 'BRL', min: 20000),
          ),
          'currency',
        ),
        RuleOutcome.pass,
      );
      expect(
        _outcome(
          _job(
            contractType: ContractType.clt,
            pay: const Pay(currency: 'USD', min: 5000),
          ),
          'currency',
        ),
        RuleOutcome.fail,
      );
      expect(
        _outcome(
          _job(
            contractType: ContractType.contractor,
            pay: const Pay(currency: 'BRL', min: 5000),
          ),
          'currency',
        ),
        RuleOutcome.fail,
      );
    });

    test('uses the tender currencies for tenders', () {
      final tender = _job(
        kind: OpportunityKind.tender,
        pay: const Pay(currency: 'BRL', max: 80000),
      );
      expect(_outcome(tender, 'currency'), RuleOutcome.pass);
    });

    test('accepts any accepted currency when the contract type is unknown', () {
      final job = _job(
        contractType: ContractType.unknown,
        pay: const Pay(currency: 'BRL', min: 9000),
      );
      expect(_outcome(job, 'currency'), RuleOutcome.pass);
      final yen = _job(
        contractType: ContractType.unknown,
        pay: const Pay(currency: 'JPY', min: 9000),
      );
      expect(_outcome(yen, 'currency'), RuleOutcome.fail);
    });

    test('keeps unpublished pay', () {
      expect(_outcome(_job(), 'currency'), RuleOutcome.unknown);
    });
  });

  group('minimum pay', () {
    test('compares monthly CLT pay in BRL', () {
      Pay brl(num amount) => Pay(currency: 'BRL', min: amount, max: amount, period: PayPeriod.month);
      expect(_outcome(_job(contractType: ContractType.clt, pay: brl(18000)), 'min_pay'), RuleOutcome.pass);
      expect(_outcome(_job(contractType: ContractType.clt, pay: brl(9000)), 'min_pay'), RuleOutcome.fail);
    });

    test('passes when the top of the range reaches the minimum', () {
      const pay = Pay(currency: 'USD', min: 4000, max: 7000, period: PayPeriod.month);
      expect(_outcome(_job(pay: pay), 'min_pay'), RuleOutcome.pass);
    });

    test('compares yearly salaries per month', () {
      const enough = Pay(currency: 'USD', min: 90000, max: 90000, period: PayPeriod.year);
      const low = Pay(currency: 'USD', min: 60000, max: 60000, period: PayPeriod.year);
      expect(_outcome(_job(pay: enough), 'min_pay'), RuleOutcome.pass);
      expect(_outcome(_job(pay: low), 'min_pay'), RuleOutcome.fail);
    });

    test('compares freelance hourly rates', () {
      const pay = Pay(currency: 'USD', min: 30, max: 35, period: PayPeriod.hour);
      expect(_outcome(_job(contractType: ContractType.freelance, pay: pay), 'min_pay'), RuleOutcome.fail);
    });

    test('keeps pay in another currency or period as unknown', () {
      const eur = Pay(currency: 'EUR', min: 3000, period: PayPeriod.month);
      const hourly = Pay(currency: 'USD', min: 50, period: PayPeriod.hour);
      expect(_outcome(_job(pay: eur), 'min_pay'), RuleOutcome.unknown);
      expect(_outcome(_job(pay: hourly), 'min_pay'), RuleOutcome.unknown);
    });

    test('passes when no minimum is set', () {
      const pay = Pay(currency: 'BRL', min: 100, period: PayPeriod.month);
      expect(_outcome(_job(contractType: ContractType.pj, pay: pay), 'min_pay'), RuleOutcome.pass);
    });
  });

  group('open to', () {
    test('passes Brazil, LATAM and worldwide', () {
      for (final location in ['Brasil', 'Remote, Brazil', 'LATAM only', 'Anywhere in the world', 'Americas']) {
        expect(_outcome(_job(location: location), 'open_to'), RuleOutcome.pass, reason: location);
      }
    });

    test('fails a role limited to another region', () {
      for (final location in ['US only', 'Remote (United States)', 'Europe', 'UK or EU', 'Oceania', 'Israel']) {
        expect(_outcome(_job(location: location), 'open_to'), RuleOutcome.fail, reason: location);
      }
    });

    test('does not read us in a sentence as the United States', () {
      expect(_outcome(_job(location: 'Join us remotely'), 'open_to'), RuleOutcome.unknown);
    });

    test('keeps missing locations', () {
      expect(_outcome(_job(location: null), 'open_to'), RuleOutcome.unknown);
    });
  });

  group('deadline', () {
    test('passes today and later, fails earlier days', () {
      expect(_outcome(_job(deadline: DateTime(2026, 12, 8)), 'deadline'), RuleOutcome.pass);
      expect(_outcome(_job(deadline: DateTime(2027, 1, 15)), 'deadline'), RuleOutcome.pass);
      expect(_outcome(_job(deadline: DateTime(2026, 12, 7)), 'deadline'), RuleOutcome.fail);
    });

    test('passes when there is no deadline', () {
      expect(_outcome(_job(), 'deadline'), RuleOutcome.pass);
    });
  });

  group('verdict', () {
    test('keeps an opportunity with unknown values', () {
      final verdict = _filter.check(_job(workModel: WorkModel.unknown, location: null));
      expect(verdict.passed, isTrue);
      expect(verdict.unknowns.map((result) => result.rule), containsAll(['work_model', 'open_to', 'currency']));
    });

    test('apply returns only what passes, in order', () {
      final kept = _filter.apply([
        _job(title: 'Flutter Lead'),
        _job(title: 'Java Developer'),
        _job(title: 'Mobile Engineer'),
      ]);
      expect(kept.map((verdict) => verdict.opportunity.title), ['Flutter Lead', 'Mobile Engineer']);
    });
  });
}
