// Fetches every source live and runs the result through the filter with
// criteria.example.yaml. Not part of the tests: run it by hand to check that
// the real APIs still answer in the shape the connectors expect.
//
//   cd packages/harrier_sources && dart run tool/live_check.dart
import 'dart:io';

import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_sources/harrier_sources.dart';
import 'package:http/http.dart' as http;

Future<void> main() async {
  final client = http.Client();
  final filter = OpportunityFilter(Criteria.parse(File('../../criteria.example.yaml').readAsStringSync()));
  for (final source in <Source>[
    RemoteOkSource(client: client),
    RemotiveSource(client: client),
    HimalayasSource(client: client),
    WeWorkRemotelySource(client: client),
    HackerNewsSource(client: client),
    GitHubJobsSource(client: client, token: Platform.environment['HARRIER_GITHUB_TOKEN']),
  ]) {
    final sw = Stopwatch()..start();
    final all = await source.fetch();
    final kept = filter.apply(all);
    print('${source.name}: ${all.length} fetched, ${kept.length} kept (${sw.elapsedMilliseconds} ms)');
    final withPay = all.where((o) => o.pay != null).length;
    print(
      '  with pay: $withPay, contract: ${all.where((o) => o.contractType != ContractType.unknown).length}, location: ${all.where((o) => o.location != null).length}',
    );
    for (final v in kept.take(4)) {
      final o = v.opportunity;
      print(
        '  + ${o.title} | ${o.organization} | ${o.location} | ${o.pay} | ${o.contractType.name}/${o.workModel.name}',
      );
      print('    ${v.results.map((r) => '${r.rule}:${r.outcome.name}').join(' ')}');
    }
  }
  client.close();
}
