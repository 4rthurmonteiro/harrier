import 'dart:convert';

import 'package:http/http.dart' as http;

/// A source could not be read: network error, bad status or unexpected body.
final class SourceException implements Exception {
  SourceException(this.source, this.message, {this.statusCode});

  final String source;
  final String message;

  /// The HTTP status, when that is what went wrong.
  final int? statusCode;

  @override
  String toString() => 'Source `$source` failed: $message';
}

/// Sent with every request, so the services can tell who is calling.
const userAgent = 'harrier (+https://github.com/4rthurmonteiro/harrier)';

/// Gets [url] and decodes its JSON body.
Future<Object?> getJson(
  http.Client client,
  Uri url, {
  required String source,
  Map<String, String> headers = const {},
}) async {
  final body = await getText(client, url, source: source, accept: 'application/json', headers: headers);
  try {
    return jsonDecode(body);
  } on FormatException catch (error) {
    throw SourceException(source, '${url.host} sent a body that is not JSON: ${error.message}');
  }
}

/// Gets [url] and decodes its body as UTF-8.
Future<String> getText(
  http.Client client,
  Uri url, {
  required String source,
  String accept = '*/*',
  Map<String, String> headers = const {},
}) async {
  final http.Response response;
  try {
    response = await client.get(url, headers: {'User-Agent': userAgent, 'Accept': accept, ...headers});
  } on Exception catch (error) {
    throw SourceException(source, 'request to ${url.host} failed: $error');
  }
  if (response.statusCode != 200) {
    throw SourceException(source, '${url.host} answered ${response.statusCode}', statusCode: response.statusCode);
  }
  try {
    return utf8.decode(response.bodyBytes);
  } on FormatException catch (error) {
    throw SourceException(source, '${url.host} sent a body that is not UTF-8: ${error.message}');
  }
}

/// Reads a JSON value that should be a map, or fails with [source] in the message.
Map<String, Object?> asMap(Object? value, String source, String what) {
  if (value is Map<String, Object?>) return value;
  throw SourceException(source, 'expected $what to be an object');
}

/// Reads a JSON value that should be a list, or fails with [source] in the message.
List<Object?> asList(Object? value, String source, String what) {
  if (value is List<Object?>) return value;
  throw SourceException(source, 'expected $what to be a list');
}

/// Text of a JSON value, trimmed, or null when missing or blank.
String? text(Object? value) {
  if (value == null) return null;
  final string = '$value'.trim();
  return string.isEmpty ? null : string;
}
