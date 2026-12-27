// Fetches the sources live and runs the result through the filter with
// criteria.example.yaml. Not part of the tests: run it by hand to check that
// the real APIs still answer in the shape the connectors expect.
//
//   cd packages/harrier_sources && dart run tool/live_check.dart
//
// Pass source ids to check only those, company boards included:
//
//   dart run tool/live_check.dart remoteok greenhouse:gitlab
import 'dart:io';

import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_sources/harrier_sources.dart';
import 'package:http/http.dart' as http;

Future<void> main(List<String> args) async {
  final client = http.Client();
  final filter = OpportunityFilter(Criteria.parse(File('../../criteria.example.yaml').readAsStringSync()));
  final boards = args.isEmpty ? ['greenhouse:gitlab', 'lever:leverdemo', 'ashby:ashby'] : args;
  List<String> companies(String service) => [
    for (final id in boards)
      if (id.startsWith('$service:')) id.substring(service.length + 1),
  ];
  final sources = allSources(
    client: client,
    country: 'BR',
    githubToken: Platform.environment['HARRIER_GITHUB_TOKEN'],
    watched: WatchedCompanies(
      greenhouse: companies('greenhouse'),
      lever: companies('lever'),
      ashby: companies('ashby'),
    ),
  );
  for (final source in sources) {
    if (args.isNotEmpty && !args.contains(source.id)) continue;
    final sw = Stopwatch()..start();
    final List<Opportunity> all;
    try {
      all = await source.fetch();
    } on SourceException catch (error) {
      print('${source.name}: $error');
      exitCode = 1;
      continue;
    }
    final kept = filter.apply(all);
    print('${source.name}: ${all.length} fetched, ${kept.length} kept (${sw.elapsedMilliseconds} ms)');
    int count(bool Function(Opportunity) test) => all.where(test).length;
    print(
      '  with pay: ${count((o) => o.pay != null)}, contract: ${count((o) => o.contractType != ContractType.unknown)}, '
      'location: ${count((o) => o.location != null)}, description: ${count((o) => o.description != null)}, '
      '${[for (final model in WorkModel.values) '${model.name}: ${count((o) => o.workModel == model)}'].join(', ')}',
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
