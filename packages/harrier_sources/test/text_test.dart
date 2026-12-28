import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_sources/harrier_sources.dart';
import 'package:test/test.dart';

void main() {
  group('htmlToText', () {
    test('keeps paragraphs, breaks and list items', () {
      expect(htmlToText('<p>One</p><p>Two<br>Three</p><ul><li>a</li><li>b</li></ul>'), 'One\n\nTwo\nThree\n\n- a\n- b');
    });

    test('decodes named and numeric entities', () {
      expect(htmlToText('R&amp;D &#x2F; Q&#39;s &quot;ok&quot; &nbsp;x'), 'R&D / Q\'s "ok" x');
    });

    test('drops scripts and styles', () {
      expect(htmlToText('<style>p{}</style><p>Text</p><script>alert(1)</script>'), 'Text');
    });
  });

  group('parseSalaryText', () {
    Pay? parse(String text) => parseSalaryText(text);

    test('reads ranges with k and assumes yearly for large amounts', () {
      expect(parse(r'$170k - $200k'), const Pay(currency: 'USD', min: 170000, max: 200000, period: PayPeriod.year));
      expect(parse(r'$57K - $67K'), const Pay(currency: 'USD', min: 57000, max: 67000, period: PayPeriod.year));
      expect(parse(r'OTE $25k - $35k'), const Pay(currency: 'USD', min: 25000, max: 35000, period: PayPeriod.year));
    });

    test('reads a k written only on the second amount', () {
      expect(parse(r'$90-120k'), const Pay(currency: 'USD', min: 90000, max: 120000, period: PayPeriod.year));
    });

    test('reads hourly and monthly rates', () {
      expect(parse(r'$50-$75 /hour'), const Pay(currency: 'USD', min: 50, max: 75, period: PayPeriod.hour));
      expect(parse(r'$14/hour'), const Pay(currency: 'USD', min: 14, max: 14, period: PayPeriod.hour));
      expect(parse(r'$3.5k–$5k/month'), const Pay(currency: 'USD', min: 3500, max: 5000, period: PayPeriod.month));
    });

    test('reads thousands separators and decimal commas', () {
      expect(
        parse(r'$120,000 - $150,000'),
        const Pay(currency: 'USD', min: 120000, max: 150000, period: PayPeriod.year),
      );
      expect(parse(r'$35,3k- $52k'), const Pay(currency: 'USD', min: 35300, max: 52000, period: PayPeriod.year));
    });

    test('reads euros and reais', () {
      expect(parse('€4,000/month'), const Pay(currency: 'EUR', min: 4000, max: 4000, period: PayPeriod.month));
      expect(
        parse(r'R$ 15.000 a R$ 18.000 por mês'),
        const Pay(currency: 'BRL', min: 15000, max: 18000, period: PayPeriod.month),
      );
    });

    test('reads reais without a period as monthly', () {
      expect(parse(r'R$ 12.000'), const Pay(currency: 'BRL', min: 12000, max: 12000, period: PayPeriod.month));
      expect(parse(r'R$ 8.000 - R$ 10.000')?.period, PayPeriod.month);
      expect(parse(r'R$ 150.000 por ano')?.period, PayPeriod.year);
      expect(parse(r'R$ 500')?.period, PayPeriod.unknown);
    });

    test('reads weekly pay, but not weekly hours', () {
      expect(parse(r'$2,000/week'), const Pay(currency: 'USD', min: 2000, max: 2000, period: PayPeriod.week));
      expect(parse('€1.5k / wk')?.period, PayPeriod.week);
      expect(parse(r'R$ 2.500/semana')?.period, PayPeriod.week);
      expect(parse(r'$120k, 40h/week')?.period, PayPeriod.year);
    });

    test('leaves small amounts without a period as unknown', () {
      expect(parse(r'$500')?.period, PayPeriod.unknown);
    });

    test('returns null without an amount', () {
      expect(parse('Competitive'), isNull);
      expect(parse(''), isNull);
      expect(parseSalaryText(null), isNull);
    });
  });
}
