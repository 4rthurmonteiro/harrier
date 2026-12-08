import 'package:harrier_digest/harrier_digest.dart';
import 'package:harrier_store/harrier_store.dart';

import '../runner.dart';

/// `harrier digest`: build the daily digest from the new opportunities.
final class DigestCommand extends HarrierCommand {
  DigestCommand() {
    argParser.addFlag('dry-run', negatable: false, help: 'Print the digest instead of sending it.');
  }

  @override
  String get name => 'digest';

  @override
  String get description =>
      'Build the digest: at most $digestLimit new opportunities, best first. Nothing is sent on a day with none.\n'
      'Sending through Gmail is not built yet, so for now only --dry-run works.';

  @override
  Future<int> run() async {
    if (argResults!['dry-run'] != true) {
      throw HarrierCliException('Sending the digest through Gmail is not built yet. Use --dry-run to print it.');
    }
    final criteria = loadCriteria();
    final names = sourceNames();
    final store = openStore();
    try {
      final items = selectForDigest(store.withStatus(OpportunityStatus.newItem), cutoffScore: criteria.cutoffScore);
      if (items.isEmpty) {
        context.out.writeln('Nothing new today: no digest.');
        return ExitCode.ok;
      }
      context.out.writeln(renderPlainDigest(items, date: context.clock(), sourceNames: names));
      return ExitCode.ok;
    } finally {
      store.close();
    }
  }
}
