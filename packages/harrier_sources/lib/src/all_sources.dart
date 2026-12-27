import 'package:harrier_core/harrier_core.dart';
import 'package:http/http.dart' as http;

import 'ashby.dart';
import 'company_board.dart';
import 'github_jobs.dart';
import 'greenhouse.dart';
import 'hacker_news.dart';
import 'himalayas.dart';
import 'lever.dart';
import 'remoteok.dart';
import 'remotive.dart';
import 'we_work_remotely.dart';

/// Every source, in the order they run.
///
/// Jobs on Himalayas are searched for [country], or worldwide when null.
/// [githubToken] only raises the rate limit of the GitHub job boards. Each of
/// the [watched] companies is a source of its own.
List<Source> allSources({
  required http.Client client,
  String? country,
  String? githubToken,
  WatchedCompanies watched = const WatchedCompanies(),
  DateTime Function() clock = DateTime.now,
}) => [
  RemoteOkSource(client: client),
  RemotiveSource(client: client),
  HimalayasSource(client: client, country: country, clock: clock),
  WeWorkRemotelySource(client: client, clock: clock),
  HackerNewsSource(client: client, clock: clock),
  GitHubJobsSource(client: client, token: githubToken, clock: clock),
  for (final company in watched.greenhouse) GreenhouseSource(client: client, company: company),
  for (final company in watched.lever) LeverSource(client: client, company: company),
  for (final company in watched.ashby) AshbySource(client: client, company: company),
];

/// Source names by id, for output that names where an item came from.
///
/// Holds every built-in source, plus the company boards among [ids], which
/// depend on the criteria file.
Map<String, String> sourceNames([Iterable<String> ids = const []]) {
  final client = http.Client();
  try {
    return {
      for (final source in allSources(client: client)) source.id: source.name,
      for (final id in ids) id: ?companyBoardName(id),
    };
  } finally {
    client.close();
  }
}
