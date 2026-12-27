import 'dart:math';

import 'package:harrier_core/harrier_core.dart';

/// A score from 0 to 100 with its one line reason.
final class JobScore {
  const JobScore(this.value, this.reason);

  final int value;
  final String reason;

  @override
  String toString() => '$value: $reason';
}

/// Scores jobs with fixed rules, so the same job always gets the same score.
///
/// Points add up from the title, the skills and the seniority. The total then
/// shrinks when it is not clear that the job is open to the person, and shrinks
/// a lot when the title says the work is on site. See docs/SCORING.md.
final class JobScorer {
  /// Throws [ArgumentError] when [criteria] has no scoring section.
  JobScorer(this.criteria) : _scoring = criteria.scoring ?? (throw ArgumentError('The criteria have no scoring'));

  /// Points for a title group with none set in the criteria.
  static const defaultTitlePoints = 35;

  /// Points when no title matches but a description keyword is in the title.
  static const keywordInTitlePoints = 40;

  /// Points when the job is only here for a keyword in its description.
  static const keywordInDescriptionPoints = 15;

  static const coreSkillPoints = 30;
  static const relatedSkillPoints = 15;
  static const seniorityPoints = 10;

  /// Kept from the total when the posting does not say who it is open to.
  static const unclearLocationFactor = 0.85;

  /// Kept from the total when the title or location says on site.
  static const onSiteFactor = 0.2;

  final Criteria criteria;
  final ScoringCriteria _scoring;

  late final OpportunityFilter _filter = OpportunityFilter(criteria);
  late final _titles = [
    for (final MapEntry(key: group, value: titles) in criteria.titles.entries)
      for (final title in titles)
        (name: title, points: _scoring.titlePoints[group] ?? defaultTitlePoints, pattern: wordPattern(title)),
  ];
  late final _keywords = _patterns(criteria.descriptionKeywords);
  late final _core = _patterns(_scoring.coreSkills);
  late final _related = _patterns(_scoring.relatedSkills);
  late final _seniority = _patterns(criteria.seniority);

  /// Scores [job], which asks for the technologies in [stack].
  JobScore score(Opportunity job, {required List<String> stack}) {
    final (rolePoints, role) = _role(job);
    final skills = [job.title, ...stack];
    final skillPoints = _matches(_core, skills)
        ? coreSkillPoints
        : _matches(_related, skills)
        ? relatedSkillPoints
        : 0;
    final points = rolePoints + skillPoints + (_matches(_seniority, [job.title]) ? seniorityPoints : 0);

    final openTo = _filter.check(job).results.firstWhere((result) => result.rule == 'open_to');
    final onSite = !criteria.workModels.contains(WorkModel.onsite) && _saysOnSite('${job.title} ${job.location ?? ''}');
    final factor = onSite
        ? onSiteFactor
        : openTo.outcome == RuleOutcome.pass
        ? 1.0
        : unclearLocationFactor;

    final reason = [
      role,
      if (stack.isNotEmpty) 'asks for ${stack.join(', ')}',
      onSite ? 'says on site' : openTo.reason,
    ].join('; ');
    return JobScore(min(100, (points * factor).round()), '${reason[0].toUpperCase()}${reason.substring(1)}');
  }

  (int, String) _role(Opportunity job) {
    final matches = _titles.where((title) => title.pattern.hasMatch(job.title));
    if (matches.isNotEmpty) {
      final best = matches.reduce((a, b) => b.points > a.points ? b : a);
      return (best.points, 'title matches `${best.name}`');
    }
    for (final (:name, :pattern) in _keywords) {
      if (pattern.hasMatch(job.title)) return (keywordInTitlePoints, 'title mentions `$name`');
    }
    for (final (:name, :pattern) in _keywords) {
      if (pattern.hasMatch(job.description ?? '')) return (keywordInDescriptionPoints, 'only mentions `$name`');
    }
    return (0, 'no title or keyword matches');
  }

  static List<({String name, RegExp pattern})> _patterns(List<String> terms) => [
    for (final term in terms) (name: term, pattern: wordPattern(term)),
  ];

  static bool _matches(List<({String name, RegExp pattern})> terms, List<String> texts) =>
      terms.any((term) => texts.any(term.pattern.hasMatch));

  /// True for `ONSITE` or `In-Person`, unless remote work is offered too.
  static bool _saysOnSite(String text) => _onSite.hasMatch(text) && !_remote.hasMatch(text);
}

final _onSite = RegExp(r'\b(on[- ]?site|in[- ]person|presencial)\b', caseSensitive: false);
final _remote = RegExp(r'(?<!\bnot )\b(remote|remoto)\b', caseSensitive: false);
