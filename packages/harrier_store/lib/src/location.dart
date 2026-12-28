import 'dart:io';

import 'package:path/path.dart' as p;

/// Where Harrier keeps its files: `HARRIER_HOME` when set, else `~/.harrier`.
///
/// Throws [StateError] when [environment] does not say where home is.
String harrierHome(Map<String, String> environment) {
  final override = environment['HARRIER_HOME'];
  if (override != null && override.isNotEmpty) return override;
  final userHome = Platform.isWindows ? environment['USERPROFILE'] : environment['HOME'];
  if (userHome == null || userHome.isEmpty) {
    throw StateError('Cannot find the home directory. Set HARRIER_HOME.');
  }
  return p.join(userHome, '.harrier');
}

/// The history database inside [home].
String databasePathIn(String home) => p.join(home, 'harrier.db');
