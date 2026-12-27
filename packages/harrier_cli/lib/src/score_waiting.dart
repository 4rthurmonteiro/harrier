import 'dart:io';

import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_scoring/harrier_scoring.dart';
import 'package:harrier_store/harrier_store.dart';

import 'context.dart';

/// Scores the jobs waiting for a digest that have no score yet, or all of them
/// when [again] is true. Returns false when scoring was meant to work and did not.
///
/// Scoring is optional: without a `scoring` section or without the helper it
/// says so and leaves the jobs unscored. A posting that cannot be read stays
/// unscored too, and the next run tries it again.
Future<bool> scoreWaiting(CliContext context, Criteria criteria, OpportunityStore store, {bool again = false}) async {
  if (criteria.scoring == null) {
    context.out.writeln('Not scored: the criteria file has no `scoring` section.');
    return true;
  }
  final helper = context.stackHelperPath;
  if (!File(helper).existsSync()) {
    context.out.writeln('Not scored: no helper at $helper. See docs/SCORING.md.');
    return true;
  }

  final jobs = {
    for (final item in store.withStatus(OpportunityStatus.newItem))
      if (again || item.score == null)
        if (item.opportunity.kind case OpportunityKind.job || OpportunityKind.gig) item.hash: item.opportunity,
  };
  if (jobs.isEmpty) return true;

  final scorer = JobScorer(criteria);
  var scored = 0;
  var aboveCutoff = 0;
  String? problem;
  try {
    await for (final reading in AppleStackReader(helper).read(jobs.values)) {
      final stack = reading.stack;
      if (stack == null) {
        problem ??= reading.error;
        continue;
      }
      final score = scorer.score(jobs[reading.hash]!, stack: stack);
      store.setScore(reading.hash, score.value, score.reason);
      scored++;
      if (score.value >= criteria.cutoffScore) aboveCutoff++;
    }
  } on StackReaderException catch (error) {
    context.err.writeln('failed scoring, after $scored of ${jobs.length}: $error');
    return false;
  }

  context.out.writeln(
    'Scored $scored of ${jobs.length}: $aboveCutoff at or above the cutoff of ${criteria.cutoffScore}.',
  );
  if (scored == jobs.length) return true;
  final missing = '${jobs.length - scored} could not be read and stay unscored: ${problem ?? 'no answer'}';
  // One odd posting is normal. None read at all means that scoring is broken.
  (scored == 0 ? context.err : context.out).writeln(missing);
  return scored > 0;
}
