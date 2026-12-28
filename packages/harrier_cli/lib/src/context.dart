import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

/// Everything a command needs from the outside world, so tests can replace it.
final class CliContext {
  CliContext({
    StringSink? out,
    StringSink? err,
    Map<String, String>? environment,
    String? workingDirectory,
    http.Client Function()? httpClient,
    DateTime Function()? clock,
  }) : out = out ?? stdout,
       err = err ?? stderr,
       environment = environment ?? Platform.environment,
       workingDirectory = workingDirectory ?? Directory.current.path,
       httpClient = httpClient ?? http.Client.new,
       clock = clock ?? DateTime.now;

  final StringSink out;
  final StringSink err;
  final Map<String, String> environment;
  final String workingDirectory;
  final http.Client Function() httpClient;
  final DateTime Function() clock;

  /// Where Harrier keeps its files, `~/.harrier` unless `HARRIER_HOME` is set.
  String get home {
    final override = environment['HARRIER_HOME'];
    if (override != null && override.isNotEmpty) return override;
    final userHome = Platform.isWindows ? environment['USERPROFILE'] : environment['HOME'];
    if (userHome == null || userHome.isEmpty) {
      throw StateError('Cannot find the home directory. Set HARRIER_HOME.');
    }
    return p.join(userHome, '.harrier');
  }

  /// The criteria file: [option] when given, else `criteria.yaml` in the
  /// working directory when there is one, else `criteria.yaml` in [home].
  String criteriaPath(String? option) {
    if (option != null) return p.absolute(workingDirectory, option);
    final local = p.join(workingDirectory, 'criteria.yaml');
    return File(local).existsSync() ? local : p.join(home, 'criteria.yaml');
  }

  /// The program that reads the technologies a posting asks for, see
  /// docs/SCORING.md: `HARRIER_STACK_BIN` when set, else `bin/harrier-stack` in [home].
  String get stackHelperPath {
    final override = environment['HARRIER_STACK_BIN'];
    return override != null && override.isNotEmpty ? override : p.join(home, 'bin', 'harrier-stack');
  }

  /// The history database: [option] when given, else `harrier.db` in [home].
  String databasePath(String? option) =>
      option != null ? p.absolute(workingDirectory, option) : p.join(home, 'harrier.db');
}
