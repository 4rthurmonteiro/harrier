import 'package:harrier_sources/harrier_sources.dart';

import '../runner.dart';

/// `harrier sources`: every source and how its last fetch went.
final class SourcesCommand extends HarrierCommand {
  @override
  String get name => 'sources';

  @override
  String get description => 'List the sources and the result of their last fetch.';

  @override
  Future<int> run() async {
    final store = openStore();
    try {
      final runs = store.sourceRuns();
      final names = sourceNames(runs.keys);
      final idWidth = names.keys.fold(0, (width, id) => id.length > width ? id.length : width);
      final nameWidth = names.values.fold(0, (width, name) => name.length > width ? name.length : width);
      for (final MapEntry(key: id, value: name) in names.entries) {
        final run = runs[id];
        final last = switch (run) {
          null => 'never run',
          _ when run.ok => 'ok at ${run.ranAt.toUtc().toIso8601String()}: ${run.fetched} fetched, ${run.added} new',
          _ => 'failed at ${run.ranAt.toUtc().toIso8601String()}: ${run.error}',
        };
        context.out.writeln('${id.padRight(idWidth)}  ${name.padRight(nameWidth)}  $last');
      }
      return ExitCode.ok;
    } finally {
      store.close();
    }
  }
}
