import 'dart:convert';

import 'package:http/http.dart' as http;

/// A failure to send through Gmail, with what Google answered.
final class GmailException implements Exception {
  GmailException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// What sending through Gmail needs, all read from the environment.
///
/// The client id and secret come from an OAuth client in a Google Cloud
/// project with the Gmail API turned on. The refresh token is granted for the
/// `gmail.send` scope. See docs/GMAIL.md.
final class GmailSettings {
  const GmailSettings({
    required this.clientId,
    required this.clientSecret,
    required this.refreshToken,
    required this.to,
  });

  static const clientIdVariable = 'HARRIER_GMAIL_CLIENT_ID';
  static const clientSecretVariable = 'HARRIER_GMAIL_CLIENT_SECRET';
  static const refreshTokenVariable = 'HARRIER_GMAIL_REFRESH_TOKEN';
  static const toVariable = 'HARRIER_DIGEST_TO';

  /// Reads the settings, naming every missing variable at once.
  factory GmailSettings.fromEnvironment(Map<String, String> environment) {
    String? read(String name) {
      final value = environment[name]?.trim();
      return value == null || value.isEmpty ? null : value;
    }

    final clientId = read(clientIdVariable);
    final clientSecret = read(clientSecretVariable);
    final refreshToken = read(refreshTokenVariable);
    final to = read(toVariable);
    final missing = [
      if (clientId == null) clientIdVariable,
      if (clientSecret == null) clientSecretVariable,
      if (refreshToken == null) refreshTokenVariable,
      if (to == null) toVariable,
    ];
    if (missing.isNotEmpty) {
      throw GmailException('Sending needs ${missing.join(', ')} in the environment. See docs/GMAIL.md.');
    }
    return GmailSettings(clientId: clientId!, clientSecret: clientSecret!, refreshToken: refreshToken!, to: to!);
  }

  final String clientId;
  final String clientSecret;
  final String refreshToken;

  /// Where the digest goes. Gmail sends it from the account that granted the
  /// refresh token.
  final String to;
}

/// Sends plain text email through the Gmail API.
final class GmailSender {
  GmailSender(this._client, this._settings);

  static final tokenUrl = Uri.parse('https://oauth2.googleapis.com/token');
  static final sendUrl = Uri.parse('https://gmail.googleapis.com/gmail/v1/users/me/messages/send');

  final http.Client _client;
  final GmailSettings _settings;

  /// Sends [body] to the configured address and returns Gmail's message id.
  Future<String> send({required String subject, required String body}) async {
    final token = await _accessToken();
    final message = buildPlainMessage(to: _settings.to, subject: subject, body: body);
    final response = await _client.post(
      sendUrl,
      headers: {'authorization': 'Bearer $token', 'content-type': 'application/json'},
      body: jsonEncode({'raw': base64Url.encode(utf8.encode(message))}),
    );
    if (response.statusCode != 200) {
      throw GmailException('Gmail refused the message: ${_describe(response)}');
    }
    final id = _field(response, 'id');
    if (id == null) throw GmailException('Gmail answered without a message id.');
    return id;
  }

  /// Trades the refresh token for a short lived access token.
  Future<String> _accessToken() async {
    final response = await _client.post(
      tokenUrl,
      body: {
        'client_id': _settings.clientId,
        'client_secret': _settings.clientSecret,
        'refresh_token': _settings.refreshToken,
        'grant_type': 'refresh_token',
      },
    );
    if (response.statusCode != 200) {
      final hint = _field(response, 'error') == 'invalid_grant'
          ? ' The refresh token was revoked or expired: grant a new one (docs/GMAIL.md).'
          : '';
      throw GmailException('Google refused the credentials: ${_describe(response)}.$hint');
    }
    final token = _field(response, 'access_token');
    if (token == null) throw GmailException('Google answered without an access token.');
    return token;
  }
}

/// An RFC 2822 message with a UTF-8 plain text body, as Gmail's `raw` wants.
String buildPlainMessage({required String to, required String subject, required String body}) {
  final encodedBody = base64.encode(utf8.encode(body.replaceAll('\r\n', '\n').replaceAll('\n', '\r\n')));
  return [
    'To: $to',
    'Subject: ${encodeHeader(subject)}',
    'MIME-Version: 1.0',
    'Content-Type: text/plain; charset=UTF-8',
    'Content-Transfer-Encoding: base64',
    '',
    for (var start = 0; start < encodedBody.length; start += 76)
      encodedBody.substring(start, start + 76 > encodedBody.length ? encodedBody.length : start + 76),
  ].join('\r\n');
}

/// Leaves plain ASCII alone and encodes anything else as RFC 2047.
String encodeHeader(String value) {
  final plain = value.codeUnits.every((unit) => unit >= 0x20 && unit < 0x7f);
  return plain ? value : '=?UTF-8?B?${base64.encode(utf8.encode(value))}?=';
}

String? _field(http.Response response, String name) {
  try {
    final decoded = jsonDecode(response.body);
    return decoded is Map && decoded[name] is String ? decoded[name] as String : null;
  } on FormatException {
    return null;
  }
}

/// Status and Google's own error text, never the request, which holds secrets.
String _describe(http.Response response) {
  try {
    final decoded = jsonDecode(response.body);
    if (decoded is Map) {
      final error = decoded['error'];
      final text = switch (error) {
        {'message': final String message} => message,
        final String code => [code, ?decoded['error_description'] as String?].join(': '),
        _ => null,
      };
      if (text != null) return 'HTTP ${response.statusCode}, $text';
    }
  } on FormatException {
    // Not JSON: fall through to the status alone.
  }
  return 'HTTP ${response.statusCode}';
}
