import 'dart:io';

import 'package:harrier_core/harrier_core.dart';
import 'package:test/test.dart';

const _minimal = '''
profile:
  titles:
    mobile: [Flutter]
work_model: [remote]
contract_types: [contractor]
currencies:
  contractor: [usd]
countries: [BR]
''';

Matcher _throwsAt(String path) => throwsA(isA<CriteriaException>().having((error) => error.path, 'path', path));

void main() {
  test('parses the example file at the repository root', () {
    final criteria = Criteria.parse(File('../../criteria.example.yaml').readAsStringSync());

    expect(criteria.titles.keys, containsAll(['flutter_mobile', 'ai_native', 'forward_deployed']));
    expect(criteria.allTitles, contains('Agentic Engineer'));
    expect(criteria.descriptionKeywords, contains('Claude Code'));
    expect(criteria.workModels, {WorkModel.remote});
    expect(criteria.contractTypes, {
      ContractType.contractor,
      ContractType.clt,
      ContractType.pj,
      ContractType.freelance,
    });
    expect(criteria.currencies['clt'], {'BRL'});
    expect(criteria.currencies['tender'], {'BRL'});
    expect(criteria.countries, {'BR', 'worldwide'});
    expect(criteria.minPay.cltMonthly, isNull);
    expect(criteria.cutoffScore, 60);
    expect(criteria.watchedCompanies.greenhouse, isEmpty);
    expect(criteria.scoring!.titlePoints.keys, unorderedEquals(criteria.titles.keys));
    expect(criteria.scoring!.coreSkills, contains('Flutter'));
  });

  test('fills defaults for optional keys and upper cases currencies', () {
    final criteria = Criteria.parse(_minimal);
    expect(criteria.descriptionKeywords, isEmpty);
    expect(criteria.seniority, isEmpty);
    expect(criteria.cutoffScore, 60);
    expect(criteria.currencies['contractor'], {'USD'});
    expect(criteria.minPay.contractorMonthly, isNull);
  });

  test('reads minimum pay', () {
    final criteria = Criteria.parse('$_minimal\nmin_pay:\n  clt_monthly: 15000\n  freelance_hourly: 45.5\n');
    expect(criteria.minPay.cltMonthly, 15000);
    expect(criteria.minPay.freelanceHourly, 45.5);
  });

  test('reads the scoring section, and leaves it null when missing', () {
    expect(Criteria.parse(_minimal).scoring, isNull);
    final scoring = Criteria.parse(
      '$_minimal\nscoring:\n  title_points: {mobile: 55}\n  core_skills: [Dart]\n  related_skills: [Swift]\n',
    ).scoring!;
    expect(scoring.titlePoints, {'mobile': 55});
    expect(scoring.coreSkills, ['Dart']);
    expect(scoring.relatedSkills, ['Swift']);
  });

  group('rejects', () {
    test('text that is not YAML', () {
      expect(() => Criteria.parse('profile: [unclosed'), _throwsAt(''));
    });

    test('a missing profile', () {
      expect(() => Criteria.parse('work_model: [remote]'), _throwsAt('profile'));
    });

    test('titles with no entries', () {
      expect(
        () => Criteria.parse(_minimal.replaceFirst('mobile: [Flutter]', 'mobile: []')),
        _throwsAt('profile.titles'),
      );
    });

    test('an unknown contract type, naming its position', () {
      expect(
        () => Criteria.parse(_minimal.replaceFirst('[contractor]', '[contractor, intern]')),
        _throwsAt('contract_types[1]'),
      );
    });

    test('unknown as a contract type', () {
      expect(() => Criteria.parse(_minimal.replaceFirst('[contractor]', '[unknown]')), _throwsAt('contract_types[0]'));
    });

    test('an unknown work model', () {
      expect(() => Criteria.parse(_minimal.replaceFirst('[remote]', '[beach]')), _throwsAt('work_model[0]'));
    });

    test('an unknown currency key', () {
      expect(
        () => Criteria.parse(_minimal.replaceFirst('contractor: [usd]', 'salary: [USD]')),
        _throwsAt('currencies.salary'),
      );
    });

    test('a bad currency code', () {
      expect(() => Criteria.parse(_minimal.replaceFirst('[usd]', '[dollars]')), _throwsAt('currencies.contractor[0]'));
    });

    test('a bad country code', () {
      expect(() => Criteria.parse(_minimal.replaceFirst('[BR]', '[Brazil]')), _throwsAt('countries[0]'));
    });

    test('a negative minimum', () {
      expect(() => Criteria.parse('$_minimal\nmin_pay:\n  pj_monthly: -1\n'), _throwsAt('min_pay.pj_monthly'));
    });

    test('a cutoff outside 0 to 100', () {
      expect(() => Criteria.parse('$_minimal\ncutoff_score: 120\n'), _throwsAt('cutoff_score'));
    });

    test('title points for an unknown group or out of range', () {
      expect(
        () => Criteria.parse('$_minimal\nscoring:\n  title_points: {sales: 10}\n'),
        _throwsAt('scoring.title_points.sales'),
      );
      expect(
        () => Criteria.parse('$_minimal\nscoring:\n  title_points: {mobile: 61}\n'),
        _throwsAt('scoring.title_points.mobile'),
      );
    });

    test('a list item that is not text', () {
      expect(
        () => Criteria.parse(_minimal.replaceFirst('[Flutter]', '[Flutter, {a: b}]')),
        _throwsAt('profile.titles.mobile[1]'),
      );
    });
  });

  test('explains where the problem is', () {
    expect(
      CriteriaException('cutoff_score', 'expected a whole number').toString(),
      'Invalid criteria at `cutoff_score`: expected a whole number',
    );
  });
}
