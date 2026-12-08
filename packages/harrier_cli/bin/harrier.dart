import 'dart:io';

import 'package:harrier_cli/harrier_cli.dart';

Future<void> main(List<String> args) async {
  final code = await HarrierRunner(CliContext()).run(args);
  await Future.wait([stdout.flush(), stderr.flush()]);
  exit(code);
}
