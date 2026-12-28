import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_digest/harrier_digest.dart';
import 'package:harrier_sources/harrier_sources.dart';
import 'package:harrier_store/harrier_store.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'commands/digest_command.dart';
import 'commands/list_command.dart';
import 'commands/mark_command.dart';
import 'commands/notify_command.dart';
import 'commands/run_command.dart';
import 'commands/score_command.dart';
import 'commands/sources_command.dart';
import 'context.dart';

/// Exit codes, following sysexits where one fits.
abstract final class ExitCode {
  static const ok = 0;
  static const failure = 1;
  static const usage = 64;
}

/// The `harrier` command line.
final class HarrierRunner extends CommandRunner<int> {
  HarrierRunner(this.context)
    : super('harrier', 'Collects paid opportunities every day and keeps only the ones worth your time.') {
    argParser
      ..addOption(
        'criteria',
        abbr: 'c',
        help: 'Path to the criteria file. Default: ./criteria.yaml, else criteria.yaml in HARRIER_HOME.',
      )
      ..addOption('db', help: 'Path to the history database. Default: harrier.db in HARRIER_HOME (~/.harrier).');
    addCommand(RunCommand());
    addCommand(SourcesCommand());
    addCommand(ListCommand());
    addCommand(ScoreCommand());
    addCommand(MarkCommand());
    addCommand(DigestCommand());
    addCommand(NotifyCommand());
  }

  final CliContext context;

  @override
  Future<int> run(Iterable<String> args) async {
    try {
      return await super.run(args) ?? ExitCode.ok;
    } on UsageException catch (error) {
      context.err
        ..writeln(error.message)
        ..writeln()
        ..writeln(error.usage);
      return ExitCode.usage;
    } on CriteriaException catch (error) {
      context.err.writeln(error);
      return ExitCode.failure;
    } on HarrierCliException catch (error) {
      context.err.writeln(error.message);
      return ExitCode.failure;
    } on GmailException catch (error) {
      context.err.writeln(error.message);
      return ExitCode.failure;
    }
  }
}

/// A problem the person can fix, reported without a stack trace.
final class HarrierCliException implements Exception {
  HarrierCliException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Base for Harrier commands: shared access to the context, criteria and store.
abstract class HarrierCommand extends Command<int> {
  HarrierRunner get harrier => runner! as HarrierRunner;
  CliContext get context => harrier.context;

  /// Reads and validates the criteria file.
  Criteria loadCriteria() {
    final path = context.criteriaPath(globalResults?['criteria'] as String?);
    final file = File(path);
    if (!file.existsSync()) {
      throw HarrierCliException(
        'No criteria file at $path.\n'
        'Copy criteria.example.yaml from the Harrier repository there, or pass --criteria.',
      );
    }
    return Criteria.parse(file.readAsStringSync());
  }

  /// Opens the history, creating its folder when needed. Close it when done.
  OpportunityStore openStore() {
    final path = context.databasePath(globalResults?['db'] as String?);
    Directory(p.dirname(path)).createSync(recursive: true);
    return OpportunityStore.open(path);
  }

  /// Every source. Jobs on Himalayas are searched for [country], or worldwide when null.
  List<Source> buildSources(http.Client client, {String? country}) => [
    RemoteOkSource(client: client),
    RemotiveSource(client: client),
    HimalayasSource(client: client, country: country, clock: context.clock),
    WeWorkRemotelySource(client: client, clock: context.clock),
    HackerNewsSource(client: client, clock: context.clock),
    GitHubJobsSource(client: client, token: context.environment['HARRIER_GITHUB_TOKEN'], clock: context.clock),
  ];

  /// The first country in the criteria, `worldwide` aside.
  String? searchCountry(Criteria criteria) => criteria.countries.where((code) => code != 'worldwide').firstOrNull;

  /// Source names by id, for output that names where an item came from.
  Map<String, String> sourceNames() {
    final client = context.httpClient();
    try {
      return {for (final source in buildSources(client)) source.id: source.name};
    } finally {
      client.close();
    }
  }
}
