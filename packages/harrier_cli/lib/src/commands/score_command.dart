import '../runner.dart';
import '../score_waiting.dart';

/// `harrier score`: score the waiting jobs again.
final class ScoreCommand extends HarrierCommand {
  @override
  String get name => 'score';

  @override
  String get description =>
      'Score every waiting job again, after changing the criteria. `harrier run` already scores the new ones.';

  @override
  Future<int> run() async {
    final criteria = loadCriteria();
    final store = openStore();
    try {
      return await scoreWaiting(context, criteria, store, again: true) ? ExitCode.ok : ExitCode.failure;
    } finally {
      store.close();
    }
  }
}
