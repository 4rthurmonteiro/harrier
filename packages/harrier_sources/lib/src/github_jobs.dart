import 'package:harrier_core/harrier_core.dart';
import 'package:http/http.dart' as http;

import 'fetch.dart';
import 'text.dart';

/// Brazilian job boards kept as GitHub repositories, one open issue per job.
///
/// Reads the open issues of each repository through the GitHub REST API. The
/// labels say the contract (CLT, PJ, freela) and the work model (remoto,
/// híbrido, presencial). Titles follow `[Location] Role na Company`. No key is
/// needed; set a token to raise the rate limit. See docs/SOURCES.md.
final class GitHubJobsSource implements Source {
  GitHubJobsSource({
    required this._client,
    this.repositories = defaultRepositories,
    this.maxAge = const Duration(days: 45),
    this.token,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final http.Client _client;
  final DateTime Function() _clock;

  /// Repositories as `owner/name`.
  final List<String> repositories;

  /// Issues opened longer ago than this are skipped: some stay open for months
  /// after the job is filled.
  final Duration maxAge;

  /// Optional GitHub token. Without one the API allows 60 requests an hour,
  /// plenty for a daily run.
  final String? token;

  static const defaultRepositories = [
    'backend-br/vagas',
    'frontendbr/vagas',
    'react-brasil/vagas',
    'androiddevbr/vagas',
  ];

  static Uri issuesUrl(String repository) => Uri.https('api.github.com', '/repos/$repository/issues', {
    'state': 'open',
    'sort': 'created',
    'direction': 'desc',
    'per_page': '100',
  });

  @override
  String get id => 'github';

  @override
  String get name => 'GitHub job boards';

  @override
  Future<List<Opportunity>> fetch() async {
    final oldest = _clock().toUtc().subtract(maxAge);
    final jobs = <Opportunity>[];
    for (final repository in repositories) {
      final issues = asList(
        await getJson(
          _client,
          issuesUrl(repository),
          source: id,
          headers: {'X-GitHub-Api-Version': '2022-11-28', 'Authorization': ?(token == null ? null : 'Bearer $token')},
        ),
        id,
        'the issues of $repository',
      );
      for (final issue in issues) {
        if (issue is! Map<String, Object?> || issue.containsKey('pull_request')) continue;
        final job = _map(repository, issue);
        if (job == null) continue;
        final published = job.publishedAt;
        if (published != null && published.isBefore(oldest)) break;
        jobs.add(job);
      }
    }
    return jobs;
  }

  Opportunity? _map(String repository, Map<String, Object?> issue) {
    final number = issue['number'];
    final heading = text(issue['title']);
    final url = text(issue['html_url']);
    if (number is! int || heading == null || url == null) return null;

    final labels = [
      for (final label in issue['labels'] is List ? issue['labels'] as List : const [])
        if (label is Map && label['name'] is String) normalizeLabel(label['name'] as String),
    ];
    if (labels.contains('avisos')) return null;

    final title = parseJobTitle(heading);
    final contracts = {for (final label in labels) ?_contractLabels[label]};
    final workModel = _workModelFrom(labels) ?? _workModelFrom([normalizeLabel(title.location ?? '')]);
    final body = text(issue['body']);
    final created = text(issue['created_at']);
    return Opportunity(
      source: id,
      externalId: '$repository#$number',
      kind: contracts.contains(ContractType.freelance) ? OpportunityKind.gig : OpportunityKind.job,
      title: title.role,
      organization: title.organization,
      url: Uri.parse(url),
      description: body,
      // A post that accepts both CLT and PJ fits either, so it says nothing
      // the filter can use.
      contractType: contracts.length == 1 ? contracts.single : ContractType.unknown,
      workModel: workModel ?? WorkModel.unknown,
      location: _location(title.location),
      pay: body == null ? null : _payLine(body),
      publishedAt: created == null ? null : DateTime.tryParse(created),
      raw: {
        'repository': repository,
        'number': number,
        'labels': [
          for (final label in issue['labels'] as List? ?? const [])
            if (label is Map) label['name'],
        ],
        'user': (issue['user'] as Map?)?['login'],
      },
    );
  }
}

/// A job title split as these boards write it: `[Location] Role na Company`.
typedef JobTitle = ({String role, String? organization, String? location});

/// Splits `[Remoto] Desenvolvedor Pleno na Acme` into its parts. The company
/// comes after the last ` na `, ` no `, ` at ` or ` @ `, or after the last
/// ` - ` when what follows is short. Anything else stays in the role.
JobTitle parseJobTitle(String heading) {
  var rest = heading.trim();
  String? location;
  final bracket = RegExp(r'^\[([^\]]*)\]\s*').firstMatch(rest);
  if (bracket != null) {
    location = bracket[1]!.trim();
    if (location.isEmpty) location = null;
    rest = rest.substring(bracket.end);
  }

  String? organization;
  for (final separator in [' @ ', ' na ', ' no ', ' at ']) {
    final index = rest.toLowerCase().lastIndexOf(separator);
    if (index > 0) {
      organization = rest.substring(index + separator.length).trim();
      rest = rest.substring(0, index).trim();
      break;
    }
  }
  if (organization == null) {
    final index = rest.lastIndexOf(' - ');
    final tail = index > 0 ? rest.substring(index + 3).trim() : '';
    if (tail.isNotEmpty && tail.length <= 30 && !tail.contains(' ')) {
      organization = tail;
      rest = rest.substring(0, index).trim();
    }
  }
  return (
    role: rest,
    organization: organization == null || organization.isEmpty ? null : organization,
    location: location,
  );
}

/// A label without emoji, accents or case: `⚖ PJ` reads `pj`, `🏢 Híbrido` reads `hibrido`.
String normalizeLabel(String label) {
  const accents = {
    'á': 'a',
    'à': 'a',
    'â': 'a',
    'ã': 'a',
    'é': 'e',
    'ê': 'e',
    'í': 'i',
    'ó': 'o',
    'ô': 'o',
    'õ': 'o',
    'ú': 'u',
    'ç': 'c',
  };
  final lower = label.toLowerCase();
  final buffer = StringBuffer();
  for (final char in lower.split('')) {
    buffer.write(accents[char] ?? char);
  }
  return buffer.toString().replaceAll(RegExp(r'[^a-z0-9 ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
}

const _contractLabels = {
  'clt': ContractType.clt,
  'pj': ContractType.pj,
  'freela': ContractType.freelance,
  'freelance': ContractType.freelance,
  'contrato': ContractType.contractor,
  'contractor': ContractType.contractor,
};

WorkModel? _workModelFrom(List<String> labels) {
  for (final label in labels) {
    switch (label) {
      case 'remoto' || 'remote':
        return WorkModel.remote;
      case 'hibrido' || 'hybrid':
        return WorkModel.hybrid;
      case 'presencial' || 'alocado' || 'on site' || 'onsite':
        return WorkModel.onsite;
    }
  }
  return null;
}

/// These boards are Brazilian: a bracket that only names the work model, or a
/// city without a country, means a job in Brazil.
String _location(String? bracket) {
  if (bracket == null) return 'Brasil';
  final word = normalizeLabel(bracket);
  if (_workModelFrom([word]) != null || word == 'flexivel' || word == 'a combinar') return 'Brasil';
  return bracket.contains(',') ? bracket : '$bracket, Brasil';
}

/// Pay read from the first line of the body that states an amount.
Pay? _payLine(String body) {
  for (final line in body.split('\n')) {
    final pay = parseSalaryText(line);
    if (pay != null) return pay;
  }
  return null;
}
