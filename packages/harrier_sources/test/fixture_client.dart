import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Body of a fixture file in test/fixtures.
String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

/// A client that answers from fixtures. [routes] maps a test on the request to
/// the fixture name. Unmatched requests get a 404, and every request is kept in
/// [FixtureClient.requests].
final class FixtureClient {
  FixtureClient(this.routes);

  final Map<bool Function(Uri url), String> routes;
  final requests = <http.Request>[];

  late final http.Client client = MockClient((request) async {
    requests.add(request);
    for (final MapEntry(key: matches, value: name) in routes.entries) {
      if (matches(request.url)) {
        return http.Response.bytes(
          File('test/fixtures/$name').readAsBytesSync(),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
    }
    return http.Response('not found', 404);
  });
}
