@TestOn('!windows')
library;

import 'dart:io';

import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_scoring/harrier_scoring.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

// A shell script stands in for the Swift helper, which only runs on a Mac.

Opportunity _job(String id, {String title = 'Engineer', String? description}) => Opportunity(
  source: 'test',
  externalId: id,
  kind: OpportunityKind.job,
  title: title,
  url: Uri.parse('https://example.com/$id'),
  description: description,
);

void main() {
  late Directory folder;

  AppleStackReader reader(String script, {Duration timeout = const Duration(seconds: 20)}) {
    final file = File(p.join(folder.path, 'helper'))..writeAsStringSync('#!/bin/sh\n$script\n');
    Process.runSync('chmod', ['+x', file.path]);
    return AppleStackReader(file.path, timeout: timeout);
  }

  setUp(() => folder = Directory.systemTemp.createTempSync('harrier_scoring_test'));
  tearDown(() => folder.deleteSync(recursive: true));

  Matcher fails(String message) =>
      throwsA(isA<StackReaderException>().having((error) => error.message, 'message', contains(message)));

  test('sends each posting as a line of JSON', () async {
    final sent = p.join(folder.path, 'sent');
    final jobs = [_job('1', title: 'Desenvolvedor Sênior', description: 'a\nb'), _job('2')];
    await reader('cat > "$sent"').read(jobs).drain<void>();
    final lines = File(sent).readAsLinesSync();
    expect(lines, hasLength(2));
    expect(lines.first, '{"id":"${jobs.first.hash}","title":"Desenvolvedor Sênior","description":"a\\nb"}');
    expect(lines.last, contains('"description":""'));
  });

  test('gives the stack, without technologies the posting never mentions', () async {
    final job = _job('1', title: 'Flutter Engineer', description: 'NodeJS and C# too.');
    final readings = await reader(
      'cat > /dev/null; echo \'{"id":"${job.hash}","stack":["Flutter","Node.js","C#","Rust","Flutter"," "]}\'',
    ).read([job]).toList();
    expect(readings.single.hash, job.hash);
    expect(readings.single.stack, ['Flutter', 'Node.js', 'C#']);
  });

  test('gives the error of one posting and goes on', () async {
    final (first, second) = (_job('1'), _job('2', description: 'Dart'));
    final readings = await reader(
      'cat > /dev/null; echo \'{"id":"${first.hash}","error":"refused"}\'; '
      'echo \'{"id":"${second.hash}","stack":["Dart"]}\'',
    ).read([first, second]).toList();
    expect(readings.first.error, 'refused');
    expect(readings.first.stack, isNull);
    expect(readings.last.stack, ['Dart']);
  });

  test('does not start the helper with nothing to read', () async {
    expect(await AppleStackReader('/nope').read([]).toList(), isEmpty);
  });

  group('fails', () {
    test('when the helper is missing', () async {
      await expectLater(AppleStackReader('/nope').read([_job('1')]).drain<void>(), fails('cannot start /nope'));
    });

    test('when the helper quits early, with what it said', () async {
      final big = _job('1', description: 'x' * 1000000);
      await expectLater(
        reader('echo "no model" >&2; exit 2').read([big]).drain<void>(),
        fails('exited with 2: no model'),
      );
    });

    test('when the answer is not JSON', () async {
      await expectLater(
        reader('cat > /dev/null; echo hello').read([_job('1')]).drain<void>(),
        fails('not JSON: hello'),
      );
    });

    test('when the helper stops answering, after the readings it gave', () async {
      final job = _job('1', description: 'Dart');
      final readings = <StackReading>[];
      final script = 'echo \'{"id":"${job.hash}","stack":["Dart"]}\'; exec sleep 30';
      await expectLater(
        reader(script, timeout: const Duration(seconds: 1)).read([job]).forEach(readings.add),
        fails('no answer for 1 seconds'),
      );
      expect(readings.single.stack, ['Dart']);
    });
  });
}
