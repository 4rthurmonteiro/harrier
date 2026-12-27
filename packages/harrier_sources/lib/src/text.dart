import 'package:harrier_core/harrier_core.dart';

const _namedEntities = {
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'nbsp': ' ',
  'ndash': '–',
  'mdash': '—',
  'hellip': '…',
  'rsquo': '’',
  'lsquo': '‘',
  'rdquo': '”',
  'ldquo': '“',
  'euro': '€',
  'pound': '£',
};

/// Decodes HTML entities like `&amp;`, `&#x2F;` and `&#39;`.
String decodeEntities(String input) => input.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);'), (match) {
  final name = match[1]!;
  if (name.startsWith('#x') || name.startsWith('#X')) {
    return String.fromCharCode(int.parse(name.substring(2), radix: 16));
  }
  if (name.startsWith('#')) return String.fromCharCode(int.parse(name.substring(1)));
  return _namedEntities[name.toLowerCase()] ?? match[0]!;
});

/// Turns an HTML fragment into plain text, keeping paragraphs and line breaks.
String htmlToText(String html) {
  var text = html
      .replaceAll(RegExp(r'<(script|style)[^>]*>.*?</\1>', caseSensitive: false, dotAll: true), '')
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</?(p|div|h[1-6]|ul|ol|tr|table|section)[^>]*>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '\n- ')
      .replaceAll(RegExp(r'<[^>]+>'), '');
  text = decodeEntities(text).replaceAll(' ', ' ');
  return text
      .split('\n')
      .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

const _currencySymbols = {
  r'$': 'USD',
  r'US$': 'USD',
  'USD': 'USD',
  '€': 'EUR',
  'EUR': 'EUR',
  r'R$': 'BRL',
  'BRL': 'BRL',
};

/// Reads pay written as text, like `$170k - $200k`, `$50-$75 /hour`,
/// `€4,000/month` or `R$ 15.000`. Returns null when it cannot.
///
/// Without a period, amounts of 10,000 or more are taken as yearly salaries,
/// the usual way they are written in job posts; smaller ones stay unknown.
/// Amounts in BRL are the exception: Brazilian salaries are quoted per month,
/// so without a period they are monthly.
Pay? parseSalaryText(String? input) {
  if (input == null) return null;
  final match = RegExp(r'(US\$|R\$|\$|€|USD|EUR|BRL)\s?(\d[\d.,]*)\s*([kK])?').firstMatch(input);
  if (match == null) return null;
  final currency = _currencySymbols[match[1]!]!;

  num? amount(String digits, String? thousands) {
    final value = _parseNumber(digits, brazilian: currency == 'BRL');
    if (value == null) return null;
    return thousands == null ? value : value * 1000;
  }

  final first = amount(match[2]!, match[3]);
  if (first == null) return null;

  num? second;
  final rest = input.substring(match.end);
  final range = RegExp(r'^\s*(?:-|–|—|to|a|até)\s*(?:US\$|R\$|\$|€|USD|EUR|BRL)?\s?(\d[\d.,]*)\s*([kK])?')
      .firstMatch(rest);
  if (range != null) {
    second = amount(range[1]!, range[2] ?? match[3]);
  }
  // `$57K - $67K`: a k on the second amount applies to the first too.
  var low = first;
  if (range != null && match[3] == null && range[2] != null && first < 1000) low = first * 1000;

  final high = second ?? low;
  return Pay(
    currency: currency,
    min: low,
    max: high,
    period: payPeriodIn(input, currency: currency, highest: high),
  );
}

/// The period named in [input], or else the usual one for an amount like
/// [highest] in [currency]. See [parseSalaryText].
PayPeriod payPeriodIn(String input, {required String currency, required num highest}) => switch (_period(input)) {
  PayPeriod.unknown when currency == 'BRL' && highest >= 1000 => PayPeriod.month,
  PayPeriod.unknown when currency != 'BRL' && highest >= 10000 => PayPeriod.year,
  final period => period,
};

num? _parseNumber(String digits, {required bool brazilian}) {
  var cleaned = digits.replaceAll(RegExp(r'[.,]$'), '');
  if (brazilian) {
    // 15.000,50
    cleaned = cleaned.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(,\d{3})+(\.\d+)?$').hasMatch(cleaned)) {
    // 120,000.00
    cleaned = cleaned.replaceAll(',', '');
  } else {
    // 35,3 written with a decimal comma
    cleaned = cleaned.replaceAll(',', '.');
  }
  return num.tryParse(cleaned);
}

PayPeriod _period(String input) {
  final lower = input.toLowerCase();
  if (RegExp(r'/\s*h(ou)?r|per hour|hourly|an hour|/\s*hora|por hora').hasMatch(lower)) return PayPeriod.hour;
  if (RegExp(r'/\s*day|per day|daily').hasMatch(lower)) return PayPeriod.day;
  // Only right after an amount: `40h/week` says nothing about the pay.
  if (RegExp(r'[\dk]\s*/\s*(week|wk|semana)\b').hasMatch(lower)) return PayPeriod.week;
  if (RegExp(r'/\s*mo(nth)?|per month|monthly|/\s*mês|por mês|mensal').hasMatch(lower)) return PayPeriod.month;
  if (RegExp(r'/\s*y(ea)?r|per year|annual|yearly|/\s*ano|por ano|ao ano|anual').hasMatch(lower)) return PayPeriod.year;
  if (RegExp(r'per project|fixed price|/\s*project').hasMatch(lower)) return PayPeriod.project;
  return PayPeriod.unknown;
}
