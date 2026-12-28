import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:harrier_core/harrier_core.dart';

import 'stack_reader.dart';

/// Reads postings with Apple's on-device model, through the Swift helper in
/// `apple/harrier_stack.swift`. The model has no other interface than Swift.
///
/// The helper gets one JSON object per line and answers one line for each.
final class AppleStackReader implements StackReader {
  AppleStackReader(this.executable, {this.timeout = const Duration(seconds: 90)});

  /// Path of the compiled helper.
  final String executable;

  /// How long to wait for the next answer before giving up.
  final Duration timeout;

  @override
  Stream<StackReading> read(Iterable<Opportunity> opportunities) async* {
    final byHash = {for (final opportunity in opportunities) opportunity.hash: opportunity};
    if (byHash.isEmpty) return;

    final Process process;
    try {
      process = await Process.start(executable, const []);
    } on ProcessException catch (error) {
      throw StackReaderException('cannot start $executable: ${error.message}');
    }
    final problems = process.stderr.transform(utf8.decoder).join();
    final requests = [
      for (final MapEntry(key: hash, value: opportunity) in byHash.entries)
        jsonEncode({'id': hash, 'title': opportunity.title, 'description': opportunity.description ?? ''}),
    ];
    process.stdin.add(utf8.encode('${requests.join('\n')}\n'));
    // A helper that quits early breaks the pipe. Its exit code tells why.
    unawaited(process.stdin.close().then((_) {}, onError: (_) {}));

    try {
      final lines = process.stdout.transform(utf8.decoder).transform(const LineSplitter()).timeout(timeout);
      await for (final line in lines) {
        final reading = _parse(line, byHash);
        if (reading != null) yield reading;
      }
      final code = await process.exitCode;
      if (code != 0) throw StackReaderException('the helper exited with $code: ${(await problems).trim()}');
    } on TimeoutException {
      throw StackReaderException('the helper gave no answer for ${timeout.inSeconds} seconds');
    } finally {
      process.kill();
    }
  }

  StackReading? _parse(String line, Map<String, Opportunity> byHash) {
    final Object? answer;
    try {
      answer = jsonDecode(line);
    } on FormatException {
      throw StackReaderException('the helper answered something that is not JSON: $line');
    }
    if (answer case {'id': final String hash} when byHash.containsKey(hash)) {
      return switch (answer) {
        {'stack': final List<Object?> stack} => StackReading(
          hash,
          _published(stack.whereType<String>(), byHash[hash]!),
        ),
        {'error': final String error} => StackReading.failed(hash, error),
        _ => StackReading.failed(hash, 'the helper gave neither a stack nor an error'),
      };
    }
    return null;
  }

  /// Drops technologies the posting never mentions: a small model makes some up.
  static List<String> _published(Iterable<String> stack, Opportunity opportunity) {
    final posting = _squash('${opportunity.title} ${opportunity.description ?? ''}');
    return [
      for (final name in {for (final name in stack) name.trim()})
        if (_squash(name) case final squashed when squashed.isNotEmpty && posting.contains(squashed)) name,
    ];
  }

  /// `Node.js`, `NodeJS` and `node js` all become `nodejs`.
  static String _squash(String text) => text.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}+#]', unicode: true), '');
}
