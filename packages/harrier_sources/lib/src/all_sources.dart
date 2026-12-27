import 'package:harrier_core/harrier_core.dart';
import 'package:http/http.dart' as http;

import 'github_jobs.dart';
import 'hacker_news.dart';
import 'himalayas.dart';
import 'remoteok.dart';
import 'remotive.dart';
import 'we_work_remotely.dart';

/// Every source, in the order they run.
///
/// Jobs on Himalayas are searched for [country], or worldwide when null.
/// [githubToken] only raises the rate limit of the GitHub job boards.
List<Source> allSources({
  required http.Client client,
  String? country,
  String? githubToken,
  DateTime Function() clock = DateTime.now,
}) => [
  RemoteOkSource(client: client),
  RemotiveSource(client: client),
  HimalayasSource(client: client, country: country, clock: clock),
  WeWorkRemotelySource(client: client, clock: clock),
  HackerNewsSource(client: client, clock: clock),
  GitHubJobsSource(client: client, token: githubToken, clock: clock),
];

/// Source names by id, for output that names where an item came from.
Map<String, String> sourceNames() {
  final client = http.Client();
  try {
    return {for (final source in allSources(client: client)) source.id: source.name};
  } finally {
    client.close();
  }
}
