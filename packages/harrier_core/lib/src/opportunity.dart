import 'identity.dart';

/// What an opportunity is.
enum OpportunityKind {
  /// A job, full time or part time, of any contract type.
  job,

  /// A freelance gig or short contract.
  gig,

  /// A public tender, like the ones on PNCP.
  tender,

  /// A funding grant or a call for consultants.
  grant,
}

/// How the work is contracted.
enum ContractType {
  /// International contractor, usually paid in USD or EUR.
  contractor,

  /// Brazilian employment contract (CLT).
  clt,

  /// Brazilian company to company contract (PJ).
  pj,

  /// Freelance work, paid by the hour or by the project.
  freelance,

  /// The source does not say.
  unknown,
}

/// Where the work happens.
enum WorkModel { remote, hybrid, onsite, unknown }

/// What a pay amount refers to.
enum PayPeriod { hour, day, week, month, year, project, unknown }

/// What an opportunity pays, as published by the source.
///
/// Amounts are kept in the published [currency], never converted.
final class Pay {
  const Pay({required this.currency, this.min, this.max, this.period = PayPeriod.unknown})
    : assert(min != null || max != null, 'Pay needs at least one amount');

  /// ISO 4217 code in upper case, like `USD`, `EUR` or `BRL`.
  final String currency;

  /// Lowest amount. Equal to [max] when a single amount is published.
  final num? min;

  /// Highest amount. Equal to [min] when a single amount is published.
  final num? max;

  final PayPeriod period;

  @override
  bool operator ==(Object other) =>
      other is Pay && other.currency == currency && other.min == min && other.max == max && other.period == period;

  @override
  int get hashCode => Object.hash(currency, min, max, period);

  @override
  String toString() {
    final amount = switch ((min, max)) {
      (final low?, final high?) when low == high => '$low',
      (final low?, final high?) => '$low to $high',
      (final low?, null) => 'from $low',
      (null, final high?) => 'up to $high',
      (null, null) => '',
    };
    return '$currency $amount${period == PayPeriod.unknown ? '' : ' per ${period.name}'}';
  }
}

/// One opportunity, normalized from any source.
///
/// Every source maps what it collects into this model. Fields a source does not
/// publish stay null or `unknown`: the filter keeps unknown values instead of
/// dropping them.
final class Opportunity {
  Opportunity({
    required this.source,
    required this.kind,
    required this.title,
    required this.url,
    this.externalId,
    this.organization,
    this.description,
    this.contractType = ContractType.unknown,
    this.workModel = WorkModel.unknown,
    this.location,
    this.pay,
    this.deadline,
    this.publishedAt,
    this.raw,
  }) : hash = opportunityHash(source: source, externalId: externalId, url: url);

  /// Id of the source that collected it, like `remoteok` or `pncp`.
  final String source;

  /// Id of the opportunity inside its source, when the source has one.
  final String? externalId;

  final OpportunityKind kind;
  final String title;

  /// Company, agency or funder.
  final String? organization;

  /// Where to read the full posting and apply.
  final Uri url;

  /// Full text, kept for scoring.
  final String? description;

  final ContractType contractType;
  final WorkModel workModel;

  /// Where the role must be based or who it is open to, as published.
  final String? location;

  final Pay? pay;

  /// Last day to apply, when there is one.
  final DateTime? deadline;

  final DateTime? publishedAt;

  /// The source payload as received, for debugging and later reprocessing.
  final Map<String, Object?>? raw;

  /// Stable key used to deduplicate. See [opportunityHash].
  final String hash;

  /// Whether the deadline is before the day of [now]. The last day still counts as open.
  bool isClosedAt(DateTime now) {
    final last = deadline;
    if (last == null) return false;
    return DateTime(last.year, last.month, last.day).isBefore(DateTime(now.year, now.month, now.day));
  }

  @override
  String toString() => 'Opportunity($source, $title, $url)';
}
