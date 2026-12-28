import 'package:harrier_digest/harrier_digest.dart';
import 'package:harrier_sources/harrier_sources.dart';
import 'package:harrier_store/harrier_store.dart';

import '../runner.dart';

/// `harrier list`: opportunities in the history by status.
final class ListCommand extends HarrierCommand {
  ListCommand() {
    argParser.addOption(
      'status',
      abbr: 's',
      help: 'Which ones to show.',
      allowed: [for (final status in OpportunityStatus.values) status.key],
      defaultsTo: OpportunityStatus.newItem.key,
    );
  }

  @override
  String get name => 'list';

  @override
  String get description => 'List stored opportunities. By default the new ones that passed the filter.';

  @override
  Future<int> run() async {
    final status = OpportunityStatus.fromKey(argResults!['status'] as String);
    final store = openStore();
    try {
      final items = store.withStatus(status);
      if (items.isEmpty) {
        context.out.writeln('No opportunities with status ${status.key}.');
        return ExitCode.ok;
      }
      final names = sourceNames(items.map((item) => item.opportunity.source));
      for (final item in items) {
        final opportunity = item.opportunity;
        final source = names[opportunity.source] ?? opportunity.source;
        final details = [
          ?opportunity.organization,
          source,
          if (opportunity.pay case final pay?) '$pay',
          if (item.score case final score?) 'score $score',
        ];
        context.out
          ..writeln('${shortId(item.hash)}  ${opportunity.title}')
          ..writeln('          ${details.join(' | ')}')
          ..writeln('          ${opportunity.url}');
      }
      context.out.writeln('${items.length} with status ${status.key}.');
      return ExitCode.ok;
    } finally {
      store.close();
    }
  }
}
