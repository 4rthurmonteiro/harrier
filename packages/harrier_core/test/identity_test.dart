import 'package:harrier_core/harrier_core.dart';
import 'package:test/test.dart';

void main() {
  group('normalizeUrl', () {
    test('lower cases scheme and host and drops www', () {
      expect(normalizeUrl(Uri.parse('HTTPS://WWW.Example.COM/Jobs/42')), 'https://example.com/Jobs/42');
    });

    test('turns http into https and drops default ports', () {
      expect(normalizeUrl(Uri.parse('http://example.com:80/a')), 'https://example.com/a');
      expect(normalizeUrl(Uri.parse('https://example.com:443/a')), 'https://example.com/a');
    });

    test('keeps other ports', () {
      expect(normalizeUrl(Uri.parse('https://example.com:8443/a')), 'https://example.com:8443/a');
    });

    test('drops fragment and trailing slashes', () {
      expect(normalizeUrl(Uri.parse('https://example.com/jobs/42///#apply')), 'https://example.com/jobs/42');
      expect(normalizeUrl(Uri.parse('https://example.com/')), 'https://example.com');
    });

    test('drops tracking parameters and sorts the rest', () {
      final url = Uri.parse('https://example.com/job?utm_source=x&b=2&UTM_Medium=y&a=1&ref=feed&gclid=z');
      expect(normalizeUrl(url), 'https://example.com/job?a=1&b=2');
    });

    test('keeps repeated parameters', () {
      expect(normalizeUrl(Uri.parse('https://example.com/s?tag=b&tag=a')), 'https://example.com/s?tag=a&tag=b');
    });

    test('gives the same text for equivalent links', () {
      final a = Uri.parse('http://www.example.com/jobs/42/?utm_campaign=daily&id=7#top');
      final b = Uri.parse('https://example.com/jobs/42?id=7');
      expect(normalizeUrl(a), normalizeUrl(b));
    });
  });

  group('opportunityHash', () {
    final url = Uri.parse('https://example.com/jobs/42');

    test('is a SHA-256 hex digest', () {
      expect(opportunityHash(source: 'remoteok', url: url), matches(RegExp(r'^[0-9a-f]{64}$')));
    });

    test('uses source and external id when given, ignoring the link', () {
      final a = opportunityHash(source: 'remoteok', externalId: '42', url: url);
      final b = opportunityHash(source: 'remoteok', externalId: '42', url: Uri.parse('https://other.com/x'));
      expect(a, b);
    });

    test('differs between sources with the same external id', () {
      expect(
        opportunityHash(source: 'remoteok', externalId: '42', url: url),
        isNot(opportunityHash(source: 'remotive', externalId: '42', url: url)),
      );
    });

    test('falls back to the normalized link, shared across sources', () {
      final a = opportunityHash(source: 'remoteok', url: Uri.parse('http://www.example.com/jobs/42/?utm_source=a'));
      final b = opportunityHash(source: 'hn', url: url);
      expect(a, b);
    });

    test('treats a blank external id as missing', () {
      expect(opportunityHash(source: 'remoteok', externalId: '  ', url: url), opportunityHash(source: 'x', url: url));
    });

    test('ignores case and spaces in the source id', () {
      expect(
        opportunityHash(source: ' RemoteOK ', externalId: '42', url: url),
        opportunityHash(source: 'remoteok', externalId: '42', url: url),
      );
    });
  });

  group('sameJobKey', () {
    String? key(String title, String? organization, {OpportunityKind kind = OpportunityKind.job}) => sameJobKey(
      Opportunity(source: 'x', kind: kind, title: title, organization: organization, url: Uri.parse('https://x.com')),
    );

    test('ignores case, punctuation and spaces', () {
      expect(key('Desenvolvedor(a) Sênior - React', 'Hause Tech'), key('desenvolvedor a  sênior react', 'HAUSE-TECH'));
    });

    test('tells other titles, companies and languages apart', () {
      expect(key('Engineer', 'Acme'), isNot(key('Engineer', 'Beta')));
      expect(key('Engineer', 'Acme'), isNot(key('Engineer II', 'Acme')));
      expect(key('C++ Developer', 'Acme'), isNot(key('C# Developer', 'Acme')));
    });

    test('is null without a company, and for tenders and grants', () {
      expect(key('Engineer', null), isNull);
      expect(key('Engineer', ' - '), isNull);
      expect(key('Consulting', 'City', kind: OpportunityKind.tender), isNull);
      expect(key('Innovation', 'Fund', kind: OpportunityKind.grant), isNull);
    });
  });
}
