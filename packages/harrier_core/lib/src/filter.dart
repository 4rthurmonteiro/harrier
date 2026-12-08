import 'criteria.dart';
import 'opportunity.dart';

/// How an opportunity did on one rule.
enum RuleOutcome {
  pass,
  fail,

  /// The source did not publish what the rule needs. The opportunity is kept.
  unknown,
}

/// The outcome of one rule, with a short reason people can read.
final class RuleResult {
  const RuleResult(this.rule, this.outcome, this.reason);

  /// Rule id, like `work_model`.
  final String rule;
  final RuleOutcome outcome;
  final String reason;

  @override
  String toString() => '$rule: ${outcome.name} ($reason)';
}

/// Every rule's result for one opportunity.
final class FilterVerdict {
  const FilterVerdict(this.opportunity, this.results);

  final Opportunity opportunity;
  final List<RuleResult> results;

  /// True when no rule failed. Unknown values do not drop an opportunity.
  bool get passed => results.every((result) => result.outcome != RuleOutcome.fail);

  Iterable<RuleResult> get failures => results.where((result) => result.outcome == RuleOutcome.fail);

  Iterable<RuleResult> get unknowns => results.where((result) => result.outcome == RuleOutcome.unknown);
}

/// Fixed rules applied before any scoring, from the [Criteria].
///
/// Rules: profile (a title, or a description keyword in an engineering role), work model, contract type,
/// currency, minimum pay, who the role is open to, and deadline.
final class OpportunityFilter {
  OpportunityFilter(this.criteria, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final Criteria criteria;
  final DateTime Function() _clock;

  late final List<RegExp> _titlePatterns = criteria.allTitles.map(_wordPattern).toList();
  late final List<RegExp> _keywordPatterns = criteria.descriptionKeywords.map(_wordPattern).toList();

  FilterVerdict check(Opportunity opportunity) => FilterVerdict(opportunity, [
    _profile(opportunity),
    _workModel(opportunity),
    _contractType(opportunity),
    _currency(opportunity),
    _minPay(opportunity),
    _openTo(opportunity),
    _deadline(opportunity),
  ]);

  /// The opportunities that pass, in the same order.
  List<FilterVerdict> apply(Iterable<Opportunity> opportunities) =>
      [for (final opportunity in opportunities) check(opportunity)].where((verdict) => verdict.passed).toList();

  static bool _isWork(Opportunity opportunity) =>
      opportunity.kind == OpportunityKind.job || opportunity.kind == OpportunityKind.gig;

  RuleResult _profile(Opportunity opportunity) {
    const rule = 'profile';
    if (!_isWork(opportunity)) return const RuleResult(rule, RuleOutcome.pass, 'tenders and grants skip this rule');
    for (final (index, pattern) in _titlePatterns.indexed) {
      if (pattern.hasMatch(opportunity.title)) {
        return RuleResult(rule, RuleOutcome.pass, 'title matches `${criteria.allTitles.elementAt(index)}`');
      }
    }
    final description = opportunity.description;
    if (description != null && _engineeringTitle.hasMatch(opportunity.title)) {
      for (final (index, pattern) in _keywordPatterns.indexed) {
        if (pattern.hasMatch(description)) {
          return RuleResult(rule, RuleOutcome.pass, 'description mentions `${criteria.descriptionKeywords[index]}`');
        }
      }
    }
    return const RuleResult(rule, RuleOutcome.fail, 'no title matches, and no keyword in an engineering role');
  }

  RuleResult _workModel(Opportunity opportunity) {
    const rule = 'work_model';
    final model = opportunity.workModel;
    if (model == WorkModel.unknown) return const RuleResult(rule, RuleOutcome.unknown, 'work model not published');
    return criteria.workModels.contains(model)
        ? RuleResult(rule, RuleOutcome.pass, model.name)
        : RuleResult(rule, RuleOutcome.fail, '${model.name} is not accepted');
  }

  RuleResult _contractType(Opportunity opportunity) {
    const rule = 'contract_type';
    if (!_isWork(opportunity)) return const RuleResult(rule, RuleOutcome.pass, 'tenders and grants skip this rule');
    final type = opportunity.contractType;
    if (type == ContractType.unknown) return const RuleResult(rule, RuleOutcome.unknown, 'contract type not published');
    return criteria.contractTypes.contains(type)
        ? RuleResult(rule, RuleOutcome.pass, type.name)
        : RuleResult(rule, RuleOutcome.fail, '${type.name} is not accepted');
  }

  /// Currencies accepted for this opportunity, or null when the criteria say nothing.
  Set<String>? _acceptedCurrencies(Opportunity opportunity) {
    final currencies = criteria.currencies;
    switch (opportunity.kind) {
      case OpportunityKind.tender:
        return currencies['tender'];
      case OpportunityKind.grant:
        return currencies['grant'];
      case OpportunityKind.job || OpportunityKind.gig:
        if (opportunity.contractType != ContractType.unknown) return currencies[opportunity.contractType.name];
        // Unknown contract type: any currency accepted for an accepted contract type.
        final any = {for (final type in criteria.contractTypes) ...?currencies[type.name]};
        return any.isEmpty ? null : any;
    }
  }

  RuleResult _currency(Opportunity opportunity) {
    const rule = 'currency';
    final pay = opportunity.pay;
    if (pay == null) return const RuleResult(rule, RuleOutcome.unknown, 'pay not published');
    final accepted = _acceptedCurrencies(opportunity);
    if (accepted == null) return RuleResult(rule, RuleOutcome.pass, '${pay.currency}, no currency rule');
    return accepted.contains(pay.currency.toUpperCase())
        ? RuleResult(rule, RuleOutcome.pass, pay.currency)
        : RuleResult(rule, RuleOutcome.fail, '${pay.currency} is not accepted');
  }

  RuleResult _minPay(Opportunity opportunity) {
    const rule = 'min_pay';
    final pay = opportunity.pay;
    if (!_isWork(opportunity)) return const RuleResult(rule, RuleOutcome.pass, 'tenders and grants skip this rule');
    if (pay == null) return const RuleResult(rule, RuleOutcome.unknown, 'pay not published');

    final minPay = criteria.minPay;
    final monthly = switch (pay.period) {
      PayPeriod.month => pay,
      PayPeriod.year => Pay(
        currency: pay.currency,
        min: pay.min == null ? null : pay.min! / 12,
        max: pay.max == null ? null : pay.max! / 12,
        period: PayPeriod.month,
      ),
      _ => null,
    };

    final (num? minimum, String currency, Pay? comparable, String label) = switch (opportunity.contractType) {
      ContractType.freelance when pay.period == PayPeriod.hour => (minPay.freelanceHourly, 'USD', pay, 'per hour'),
      ContractType.freelance when pay.period == PayPeriod.project => (
        minPay.freelanceProject,
        'USD',
        pay,
        'per project',
      ),
      ContractType.contractor => (minPay.contractorMonthly, 'USD', monthly, 'per month'),
      ContractType.clt => (minPay.cltMonthly, 'BRL', monthly, 'per month'),
      ContractType.pj => (minPay.pjMonthly, 'BRL', monthly, 'per month'),
      _ => (null, '', null, ''),
    };

    if (minimum == null) return const RuleResult(rule, RuleOutcome.pass, 'no minimum set');
    if (comparable == null || pay.currency.toUpperCase() != currency) {
      return RuleResult(rule, RuleOutcome.unknown, 'cannot compare $pay with the minimum of $currency $minimum $label');
    }
    final best = comparable.max ?? comparable.min!;
    return best >= minimum
        ? RuleResult(rule, RuleOutcome.pass, 'reaches $currency $minimum $label')
        : RuleResult(rule, RuleOutcome.fail, 'below $currency $minimum $label');
  }

  RuleResult _openTo(Opportunity opportunity) {
    const rule = 'open_to';
    final location = opportunity.location;
    if (location == null || location.trim().isEmpty) {
      return const RuleResult(rule, RuleOutcome.unknown, 'location not published');
    }
    for (final country in criteria.countries) {
      for (final alias in _countryAliases[country] ?? [country]) {
        if (_wordPattern(alias).hasMatch(location)) return RuleResult(rule, RuleOutcome.pass, 'open to `$alias`');
      }
    }
    for (final region in _knownRegions) {
      if (_wordPattern(region).hasMatch(location)) {
        return RuleResult(rule, RuleOutcome.fail, 'limited to `$location`');
      }
    }
    return RuleResult(rule, RuleOutcome.unknown, 'cannot tell who `$location` is open to');
  }

  RuleResult _deadline(Opportunity opportunity) {
    const rule = 'deadline';
    final deadline = opportunity.deadline;
    if (deadline == null) return const RuleResult(rule, RuleOutcome.pass, 'no deadline');
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(deadline.year, deadline.month, deadline.day);
    return day.isBefore(today)
        ? RuleResult(rule, RuleOutcome.fail, 'closed on ${_date(deadline)}')
        : RuleResult(rule, RuleOutcome.pass, 'open until ${_date(deadline)}');
  }
}

String _date(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

/// Matches [term] as whole words, ignoring case.
///
/// Short acronyms like `US` or `EU` keep their case, so `us` in a sentence does
/// not count as the United States.
RegExp _wordPattern(String term) {
  final trimmed = term.trim();
  final acronym = trimmed.length <= 4 && trimmed == trimmed.toUpperCase() && trimmed != trimmed.toLowerCase();
  return RegExp(
    '(?<![\\p{L}\\p{N}])${RegExp.escape(trimmed)}(?![\\p{L}\\p{N}])',
    caseSensitive: acronym,
    unicode: true,
  );
}

/// Titles of engineering roles. A description keyword only counts in one of
/// these, so a sales role at an AI-native company does not pass on its keywords.
final _engineeringTitle = RegExp(
  r'\b(engineer|engineering|developer|dev|programmer|architect|swe|sde|cto|tech lead|coder|'
  r'desenvolvedor|desenvolvedora|engenheiro|engenheira|programador|programadora|arquiteto|arquiteta)s?\b',
  caseSensitive: false,
);

/// Words in a location that mean the role is open to a criteria country.
const _countryAliases = {
  'BR': ['Brazil', 'Brasil', 'LATAM', 'Latin America', 'América Latina', 'South America', 'Americas'],
  'worldwide': ['worldwide', 'anywhere', 'global', 'international', 'any country', 'qualquer lugar'],
};

/// Regions that, when named without any accepted country, mean the role is limited elsewhere.
const _knownRegions = [
  'US',
  'USA',
  'United States',
  'Canada',
  'North America',
  'UK',
  'United Kingdom',
  'Europe',
  'EU',
  'EMEA',
  'APAC',
  'Asia',
  'India',
  'Germany',
  'France',
  'Spain',
  'Portugal',
  'Netherlands',
  'Poland',
  'Australia',
  'Mexico',
  'Argentina',
  'Colombia',
  'Chile',
  'Philippines',
  'Africa',
  'Oceania',
  'New Zealand',
  'Japan',
  'Singapore',
  'Israel',
  'Middle East',
  'Ireland',
  'Italy',
  'Switzerland',
  'Peru',
];
