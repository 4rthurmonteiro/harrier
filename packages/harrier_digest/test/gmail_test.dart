import 'dart:convert';

import 'package:harrier_digest/harrier_digest.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const _settings = GmailSettings(
  clientId: 'client',
  clientSecret: 'secret',
  refreshToken: 'refresh',
  to: 'me@example.com',
);

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

/// Decodes the `raw` message a send request carries.
String _rawMessage(http.Request request) =>
    utf8.decode(base64Url.decode((jsonDecode(request.body) as Map)['raw'] as String));

/// Decodes the base64 body of a message built by [buildPlainMessage].
String _body(String message) => utf8.decode(base64.decode(message.split('\r\n\r\n').last.replaceAll('\r\n', '')));

void main() {
  group('GmailSettings.fromEnvironment', () {
    test('reads every variable', () {
      final settings = GmailSettings.fromEnvironment({
        'HARRIER_GMAIL_CLIENT_ID': 'id',
        'HARRIER_GMAIL_CLIENT_SECRET': 'secret',
        'HARRIER_GMAIL_REFRESH_TOKEN': 'token',
        'HARRIER_DIGEST_TO': ' me@example.com ',
      });
      expect(settings.clientId, 'id');
      expect(settings.to, 'me@example.com');
    });

    test('names every missing variable', () {
      expect(
        () => GmailSettings.fromEnvironment({'HARRIER_GMAIL_CLIENT_ID': 'id', 'HARRIER_DIGEST_TO': ''}),
        throwsA(
          isA<GmailException>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('HARRIER_GMAIL_CLIENT_SECRET, HARRIER_GMAIL_REFRESH_TOKEN, HARRIER_DIGEST_TO'),
              isNot(contains('CLIENT_ID,')),
            ),
          ),
        ),
      );
    });
  });

  group('buildPlainMessage', () {
    test('has the headers and a base64 UTF-8 body', () {
      final message = buildPlainMessage(to: 'me@example.com', subject: 'Hello', body: 'Olá\nmundo');
      expect(message, startsWith('To: me@example.com\r\nSubject: Hello\r\nMIME-Version: 1.0\r\n'));
      expect(message, contains('Content-Type: text/plain; charset=UTF-8\r\nContent-Transfer-Encoding: base64\r\n'));
      expect(_body(message), 'Olá\r\nmundo');
    });

    test('wraps the body at 76 characters', () {
      final message = buildPlainMessage(to: 'a@b.c', subject: 's', body: 'x' * 500);
      final lines = message.split('\r\n\r\n').last.split('\r\n');
      expect(lines.length, greaterThan(1));
      expect(lines.every((line) => line.length <= 76), isTrue);
      expect(_body(message), 'x' * 500);
    });

    test('encodes a subject that is not ASCII', () {
      expect(encodeHeader('Harrier: 2 new'), 'Harrier: 2 new');
      expect(encodeHeader('Licitação'), '=?UTF-8?B?${base64.encode(utf8.encode('Licitação'))}?=');
    });
  });

  group('GmailSender', () {
    test('trades the refresh token and sends the message', () async {
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        return request.url == GmailSender.tokenUrl
            ? _json({'access_token': 'access', 'expires_in': 3599, 'token_type': 'Bearer'})
            : _json({'id': 'msg1', 'threadId': 't1'});
      });

      final id = await GmailSender(client, _settings).send(subject: 'Subject', body: 'Body');

      expect(id, 'msg1');
      final [token, send] = requests;
      expect(token.bodyFields, {
        'client_id': 'client',
        'client_secret': 'secret',
        'refresh_token': 'refresh',
        'grant_type': 'refresh_token',
      });
      expect(send.url, GmailSender.sendUrl);
      expect(send.headers['authorization'], 'Bearer access');
      final message = _rawMessage(send);
      expect(message, contains('To: me@example.com\r\n'));
      expect(_body(message), 'Body');
    });

    test('explains a revoked refresh token without leaking secrets', () async {
      final client = MockClient(
        (request) async =>
            _json({'error': 'invalid_grant', 'error_description': 'Token has been expired or revoked.'}, 400),
      );
      expect(
        () => GmailSender(client, _settings).send(subject: 's', body: 'b'),
        throwsA(
          isA<GmailException>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('HTTP 400, invalid_grant: Token has been expired or revoked.'),
              contains('grant a new one'),
              isNot(contains('secret')),
              isNot(contains('refresh_token')),
            ),
          ),
        ),
      );
    });

    test('reports a refused message', () async {
      final client = MockClient(
        (request) async => request.url == GmailSender.tokenUrl
            ? _json({'access_token': 'access'})
            : _json({
                'error': {'code': 403, 'message': 'Request had insufficient authentication scopes.'},
              }, 403),
      );
      expect(
        () => GmailSender(client, _settings).send(subject: 's', body: 'b'),
        throwsA(
          isA<GmailException>().having(
            (e) => e.message,
            'message',
            'Gmail refused the message: HTTP 403, Request had insufficient authentication scopes.',
          ),
        ),
      );
    });
  });
}
