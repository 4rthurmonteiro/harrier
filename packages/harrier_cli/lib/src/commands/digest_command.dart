import 'package:harrier_digest/harrier_digest.dart';
import 'package:harrier_sources/harrier_sources.dart';
import 'package:harrier_store/harrier_store.dart';

import '../runner.dart';

/// `harrier digest`: email the best new opportunities, or print them.
final class DigestCommand extends HarrierCommand {
  DigestCommand() {
    argParser.addFlag('dry-run', negatable: false, help: 'Print the digest instead of sending it.');
  }

  @override
  String get name => 'digest';

  @override
  String get description =>
      'Email the digest through Gmail: at most $digestLimit new opportunities, best first. '
      'Nothing is sent on a day with none.\n'
      'Sent items move to the status sent. Gmail settings come from the environment, see docs/GMAIL.md.';

  @override
  Future<int> run() async {
    final dryRun = argResults!['dry-run'] == true;
    // Read the Gmail settings first, so a broken setup fails even on a quiet day.
    final settings = dryRun ? null : GmailSettings.fromEnvironment(context.environment);
    final criteria = loadCriteria();
    final store = openStore();
    try {
      final now = context.clock();
      final items = selectForDigest(
        store.withStatus(OpportunityStatus.newItem),
        now: now,
        cutoffScore: criteria.cutoffScore,
      );
      if (items.isEmpty) {
        context.out.writeln('Nothing new today: no digest.');
        return ExitCode.ok;
      }
      final names = sourceNames(items.map((item) => item.opportunity.source));
      final subject = digestSubject(items.length, date: now);
      final body = renderPlainDigest(items, date: now, sourceNames: names);
      if (settings == null) {
        context.out
          ..writeln('Subject: $subject')
          ..writeln()
          ..writeln(body);
        return ExitCode.ok;
      }

      final client = context.httpClient();
      try {
        await GmailSender(client, settings).send(subject: subject, body: body);
      } finally {
        client.close();
      }
      for (final item in items) {
        store.setStatus(item.hash, OpportunityStatus.sent, now: now);
      }
      context.out.writeln('Sent the digest with ${items.length} to ${settings.to}.');
      return ExitCode.ok;
    } finally {
      store.close();
    }
  }
}
