import 'dart:io';

import 'package:harrier_digest/harrier_digest.dart';
import 'package:path/path.dart' as p;

import '../runner.dart';

/// `harrier notify`: email a short message, such as a failed daily run.
///
/// Uses the same Gmail settings as the digest. The daily script calls it with
/// the end of the log when a step fails.
final class NotifyCommand extends HarrierCommand {
  NotifyCommand() {
    argParser
      ..addOption('subject', abbr: 's', defaultsTo: 'Harrier: the daily run failed', help: 'Subject of the email.')
      ..addOption('message', abbr: 'm', help: 'Text of the email.')
      ..addOption('file', abbr: 'f', help: 'Read the text from this file instead, like the end of a log.');
  }

  @override
  String get name => 'notify';

  @override
  String get description => 'Email a short message through Gmail, like a failed daily run. Uses the digest settings.';

  @override
  Future<int> run() async {
    final args = argResults!;
    final message = args.option('message');
    final file = args.option('file');
    if ((message == null) == (file == null)) usageException('Give either --message or --file.');

    final String body;
    if (file != null) {
      final path = p.absolute(context.workingDirectory, file);
      try {
        body = File(path).readAsStringSync();
      } on FileSystemException catch (error) {
        throw HarrierCliException('Cannot read $path: ${error.message}.');
      }
    } else {
      body = message!;
    }

    final settings = GmailSettings.fromEnvironment(context.environment);
    final client = context.httpClient();
    try {
      await GmailSender(client, settings).send(subject: args.option('subject')!, body: body);
    } finally {
      client.close();
    }
    context.out.writeln('Sent "${args.option('subject')}" to ${settings.to}.');
    return ExitCode.ok;
  }
}
