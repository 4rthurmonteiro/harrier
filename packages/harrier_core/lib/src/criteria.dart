import 'package:yaml/yaml.dart';

import 'opportunity.dart';

/// The criteria file was missing a value or had one of the wrong shape.
final class CriteriaException implements Exception {
  CriteriaException(this.path, this.message);

  /// Where in the file, like `min_pay.clt_monthly`.
  final String path;
  final String message;

  @override
  String toString() => path.isEmpty ? 'Invalid criteria: $message' : 'Invalid criteria at `$path`: $message';
}

/// Minimum pay per contract type. A null value means no minimum.
///
/// Each minimum is in a fixed currency: BRL for CLT and PJ, USD for contractor
/// and freelance work. Pay published in another currency or for another period
/// is not compared, and the filter marks it as unknown.
final class MinPay {
  const MinPay({this.freelanceHourly, this.freelanceProject, this.contractorMonthly, this.cltMonthly, this.pjMonthly});

  final num? freelanceHourly;
  final num? freelanceProject;
  final num? contractorMonthly;
  final num? cltMonthly;
  final num? pjMonthly;
}

/// Companies watched through their public job boards, by board id.
final class WatchedCompanies {
  const WatchedCompanies({this.greenhouse = const [], this.lever = const [], this.ashby = const []});

  final List<String> greenhouse;
  final List<String> lever;
  final List<String> ashby;
}

/// How jobs are scored, from the `scoring` section.
final class ScoringCriteria {
  const ScoringCriteria({this.titlePoints = const {}, this.coreSkills = const [], this.relatedSkills = const []});

  /// The most points a title group can be worth.
  static const maxTitlePoints = 60;

  /// Points per title group of [Criteria.titles], from 0 to [maxTitlePoints].
  final Map<String, int> titlePoints;

  /// Technologies the person works with every day.
  final List<String> coreSkills;

  /// Technologies close to those, worth less.
  final List<String> relatedSkills;
}

/// The cutoff score of a criteria file that sets none.
const defaultCutoffScore = 60;

/// What a person is looking for, read from `criteria.yaml`.
///
/// See `criteria.example.yaml` at the repository root for every key.
final class Criteria {
  Criteria({
    required this.titles,
    required this.descriptionKeywords,
    this.seniority = const [],
    required this.workModels,
    required this.contractTypes,
    required this.currencies,
    required this.countries,
    this.minPay = const MinPay(),
    this.cutoffScore = defaultCutoffScore,
    this.scoring,
    this.watchedCompanies = const WatchedCompanies(),
  });

  /// Parses the text of a criteria file.
  ///
  /// Throws [CriteriaException] with the path of the first bad value.
  factory Criteria.parse(String text) {
    final Object? document;
    try {
      document = loadYaml(text);
    } on YamlException catch (error) {
      throw CriteriaException('', 'not valid YAML: ${error.message}');
    }
    return _Reader(document).criteria();
  }

  /// Title groups, like `ai_native`, each with the titles that match it.
  final Map<String, List<String>> titles;

  /// Words looked for in the description when the title does not match.
  final List<String> descriptionKeywords;

  /// Seniority levels of interest. Used by scoring, not by the filter.
  final List<String> seniority;

  final Set<WorkModel> workModels;

  /// Accepted contract types. Never contains [ContractType.unknown].
  final Set<ContractType> contractTypes;

  /// Accepted ISO 4217 codes per contract type name, plus `tender` and `grant`.
  final Map<String, Set<String>> currencies;

  /// Who the role must be open to: ISO country codes and `worldwide`.
  final Set<String> countries;

  final MinPay minPay;

  /// Items scored below this, from 0 to 100, are not emailed.
  final int cutoffScore;

  /// How to score jobs, or null when the file has no `scoring` section.
  final ScoringCriteria? scoring;

  final WatchedCompanies watchedCompanies;

  /// Every title of every group.
  Iterable<String> get allTitles => titles.values.expand((group) => group);
}

/// Keys that `currencies` accepts besides contract types.
const _currencyKinds = {'tender', 'grant'};

final class _Reader {
  _Reader(this.document);

  final Object? document;

  Criteria criteria() {
    final root = _map(document, '');
    final profile = _map(root['profile'], 'profile');

    final titles = <String, List<String>>{};
    final titleGroups = _map(profile['titles'], 'profile.titles');
    for (final MapEntry(:key, :value) in titleGroups.entries) {
      titles['$key'] = _strings(value, 'profile.titles.$key');
    }
    if (titles.values.every((group) => group.isEmpty)) {
      throw CriteriaException('profile.titles', 'needs at least one title');
    }

    final contractTypes = {
      for (final (index, name) in _strings(root['contract_types'], 'contract_types').indexed)
        _enum(ContractType.values, name, 'contract_types[$index]', exclude: ContractType.unknown),
    };
    if (contractTypes.isEmpty) throw CriteriaException('contract_types', 'needs at least one contract type');

    final workModels = {
      for (final (index, name) in _strings(root['work_model'], 'work_model').indexed)
        _enum(WorkModel.values, name, 'work_model[$index]', exclude: WorkModel.unknown),
    };
    if (workModels.isEmpty) throw CriteriaException('work_model', 'needs at least one work model');

    final currencies = <String, Set<String>>{};
    final allowedKeys = {for (final type in ContractType.values) type.name, ..._currencyKinds}
      ..remove(ContractType.unknown.name);
    for (final MapEntry(:key, :value) in _map(root['currencies'], 'currencies').entries) {
      final path = 'currencies.$key';
      if (!allowedKeys.contains(key)) {
        throw CriteriaException(path, 'unknown key, expected one of ${allowedKeys.join(', ')}');
      }
      currencies['$key'] = {
        for (final (index, code) in _strings(value, path).indexed) _currency(code, '$path[$index]'),
      };
    }

    final countries = {for (final code in _strings(root['countries'], 'countries')) code.trim()};
    for (final (index, code) in countries.indexed) {
      if (code != 'worldwide' && !RegExp(r'^[A-Z]{2}$').hasMatch(code)) {
        throw CriteriaException('countries[$index]', 'expected a two letter country code or `worldwide`, got `$code`');
      }
    }
    if (countries.isEmpty) throw CriteriaException('countries', 'needs at least one country');

    final minPay = _optionalMap(root['min_pay'], 'min_pay');
    final watched = _optionalMap(root['watched_companies'], 'watched_companies');

    final cutoff = root['cutoff_score'] ?? defaultCutoffScore;
    if (cutoff is! int || cutoff < 0 || cutoff > 100) {
      throw CriteriaException('cutoff_score', 'expected a whole number from 0 to 100, got `$cutoff`');
    }

    return Criteria(
      titles: titles,
      descriptionKeywords: _optionalStrings(profile['description_keywords'], 'profile.description_keywords'),
      seniority: _optionalStrings(profile['seniority'], 'profile.seniority'),
      workModels: workModels,
      contractTypes: contractTypes,
      currencies: currencies,
      countries: countries,
      minPay: MinPay(
        freelanceHourly: _amount(minPay['freelance_hourly'], 'min_pay.freelance_hourly'),
        freelanceProject: _amount(minPay['freelance_project'], 'min_pay.freelance_project'),
        contractorMonthly: _amount(minPay['contractor_monthly'], 'min_pay.contractor_monthly'),
        cltMonthly: _amount(minPay['clt_monthly'], 'min_pay.clt_monthly'),
        pjMonthly: _amount(minPay['pj_monthly'], 'min_pay.pj_monthly'),
      ),
      cutoffScore: cutoff,
      scoring: root['scoring'] == null ? null : _scoring(_map(root['scoring'], 'scoring'), titles.keys),
      watchedCompanies: WatchedCompanies(
        greenhouse: _optionalStrings(watched['greenhouse'], 'watched_companies.greenhouse'),
        lever: _optionalStrings(watched['lever'], 'watched_companies.lever'),
        ashby: _optionalStrings(watched['ashby'], 'watched_companies.ashby'),
      ),
    );
  }

  ScoringCriteria _scoring(Map<Object?, Object?> section, Iterable<String> groups) {
    const max = ScoringCriteria.maxTitlePoints;
    final titlePoints = <String, int>{};
    for (final MapEntry(:key, :value) in _optionalMap(section['title_points'], 'scoring.title_points').entries) {
      final path = 'scoring.title_points.$key';
      if (!groups.contains(key)) {
        throw CriteriaException(path, 'unknown title group, expected one of ${groups.join(', ')}');
      }
      if (value is! int || value < 0 || value > max) {
        throw CriteriaException(path, 'expected a whole number from 0 to $max, got `$value`');
      }
      titlePoints['$key'] = value;
    }
    return ScoringCriteria(
      titlePoints: titlePoints,
      coreSkills: _optionalStrings(section['core_skills'], 'scoring.core_skills'),
      relatedSkills: _optionalStrings(section['related_skills'], 'scoring.related_skills'),
    );
  }

  Map<Object?, Object?> _map(Object? value, String path) {
    if (value is Map) return value;
    if (value == null) throw CriteriaException(path, 'is missing');
    throw CriteriaException(path, 'expected a map');
  }

  Map<Object?, Object?> _optionalMap(Object? value, String path) => value == null ? const {} : _map(value, path);

  List<String> _strings(Object? value, String path) {
    if (value == null) throw CriteriaException(path, 'is missing');
    if (value is! List) throw CriteriaException(path, 'expected a list');
    return [
      for (final (index, item) in value.indexed)
        if (item is String && item.trim().isNotEmpty)
          item.trim()
        else
          throw CriteriaException('$path[$index]', 'expected text, got `$item`'),
    ];
  }

  List<String> _optionalStrings(Object? value, String path) => value == null ? const [] : _strings(value, path);

  T _enum<T extends Enum>(List<T> values, String name, String path, {required T exclude}) {
    for (final value in values) {
      if (value != exclude && value.name == name.toLowerCase()) return value;
    }
    final names = values.where((value) => value != exclude).map((value) => value.name).join(', ');
    throw CriteriaException(path, 'unknown value `$name`, expected one of $names');
  }

  String _currency(String code, String path) {
    final upper = code.toUpperCase();
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(upper)) {
      throw CriteriaException(path, 'expected a three letter currency code, got `$code`');
    }
    return upper;
  }

  num? _amount(Object? value, String path) {
    if (value == null) return null;
    if (value is num && value >= 0) return value;
    throw CriteriaException(path, 'expected a positive number or null, got `$value`');
  }
}
