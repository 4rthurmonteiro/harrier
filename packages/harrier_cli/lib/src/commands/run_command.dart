import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_store/harrier_store.dart';

import '../runner.dart';
import '../score_waiting.dart';

/// `harrier run`: collect from every source, keep what is new, filter and score it.
final class RunCommand extends HarrierCommand {
  RunCommand() {
    argParser.addMultiOption('only', help: 'Run only these sources, by id.', valueHelp: 'id');
  }

  /// A company that posts the same job again after this long gets a new chance.
  static const _repeatWindow = Duration(days: 60);

  @override
  String get name => 'run';

  @override
  String get description =>
      'Collect from every source, store what was not seen before, filter it and score what is left.\n'
      'Exits with 1 when a source or the scoring fails; what the others collected is still stored.';

  @override
  Future<int> run() async {
    final criteria = loadCriteria();
    final filter = OpportunityFilter(criteria, clock: context.clock);
    final only = (argResults!['only'] as List<String>).toSet();
    final client = context.httpClient();
    final store = openStore();
    try {
      final sources = buildSources(client, criteria);
      final unknown = only.difference({for (final source in sources) source.id});
      if (unknown.isNotEmpty) {
        throw HarrierCliException(
          'Unknown source ${unknown.join(', ')}. Sources: ${sources.map((source) => source.id).join(', ')}.',
        );
      }

      // The same job often shows up in more than one place: only the first one is kept.
      final since = context.clock().subtract(_repeatWindow);
      final known = {for (final item in store.keptSince(since)) ?sameJobKey(item.opportunity)};

      var failed = 0;
      var kept = 0;
      for (final source in sources) {
        if (only.isNotEmpty && !only.contains(source.id)) continue;
        final ranAt = context.clock();
        final List<Opportunity> fetched;
        try {
          fetched = await source.fetch();
        } on Exception catch (error) {
          failed++;
          store.recordSourceRun(SourceRun(source: source.id, ranAt: ranAt, ok: false, error: '$error'));
          context.err.writeln('failed ${source.name}: $error');
          continue;
        }

        final added = store.addNew(fetched, now: ranAt);
        var passed = 0;
        var repeated = 0;
        for (final opportunity in added) {
          if (filter.check(opportunity).passed) {
            final key = sameJobKey(opportunity);
            if (key == null || known.add(key)) {
              passed++;
              continue;
            }
            repeated++;
          }
          store.setStatus(opportunity.hash, OpportunityStatus.filtered, now: ranAt);
        }
        kept += passed;
        store.recordSourceRun(
          SourceRun(source: source.id, ranAt: ranAt, ok: true, fetched: fetched.length, added: added.length),
        );
        context.out.writeln(
          'ok ${source.name}: ${fetched.length} fetched, ${added.length} new, $passed kept'
          '${repeated == 0 ? '' : ', $repeated already kept from another posting'}',
        );
      }

      final waiting = store.withStatus(OpportunityStatus.newItem).length;
      context.out.writeln(
        '$kept new ${kept == 1 ? 'opportunity' : 'opportunities'} passed the filter. '
        '$waiting waiting in total: see them with `harrier list`.',
      );
      final scoringWorked = await scoreWaiting(context, criteria, store);
      return failed == 0 && scoringWorked ? ExitCode.ok : ExitCode.failure;
    } finally {
      store.close();
      client.close();
    }
  }
}
