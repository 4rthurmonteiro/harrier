import 'package:harrier_store/harrier_store.dart';

import '../runner.dart';

/// `harrier mark <id> <status>`: record what you did with an opportunity.
final class MarkCommand extends HarrierCommand {
  static const _allowed = {'applied', 'dismissed', 'new'};

  @override
  String get name => 'mark';

  @override
  String get description => 'Mark an opportunity as applied, dismissed or new again, by the id `harrier list` shows.';

  @override
  String get invocation => 'harrier mark <id> <applied|dismissed|new>';

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.length != 2) usageException('Give an id and a status.');
    final [id, statusKey] = rest;
    if (!_allowed.contains(statusKey)) usageException('Status must be one of ${_allowed.join(', ')}.');

    final store = openStore();
    try {
      final matches = store.findByPrefix(id);
      if (matches.isEmpty) throw HarrierCliException('No opportunity with id $id.');
      if (matches.length > 1) {
        throw HarrierCliException('The id $id matches ${matches.length} opportunities. Type more of it.');
      }
      final item = matches.single;
      store.setStatus(item.hash, OpportunityStatus.fromKey(statusKey), now: context.clock());
      context.out.writeln('Marked "${item.opportunity.title}" as $statusKey.');
      return ExitCode.ok;
    } finally {
      store.close();
    }
  }
}
