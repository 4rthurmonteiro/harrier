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
      for (final MapEntry(key: id, value: name) in sourceNames().entries) {
        final run = runs[id];
        final last = switch (run) {
          null => 'never run',
          _ when run.ok => 'ok at ${run.ranAt.toUtc().toIso8601String()}: ${run.fetched} fetched, ${run.added} new',
          _ => 'failed at ${run.ranAt.toUtc().toIso8601String()}: ${run.error}',
        };
        context.out.writeln('${id.padRight(12)} ${name.padRight(12)} $last');
      }
      return ExitCode.ok;
    } finally {
      store.close();
    }
  }
}
