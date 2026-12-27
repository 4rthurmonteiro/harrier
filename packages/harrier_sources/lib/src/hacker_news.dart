import 'package:harrier_core/harrier_core.dart';
import 'package:http/http.dart' as http;

import 'fetch.dart';
import 'text.dart';

/// Hacker News monthly "Who is hiring?" and "Freelancer? Seeking freelancer?"
/// threads, read through the Algolia HN Search API.
///
/// Endpoints: `https://hn.algolia.com/api/v1/search_by_date` to find the
/// threads posted by the `whoishiring` account, and `/api/v1/search` with
/// `tags=comment,story_<id>` for their comments. No key. Only top level
/// comments are posts; replies are skipped, and so are freelancer posts that
/// start with SEEKING WORK, since those are people offering work, not gigs.
///
/// Threads older than [maxThreadAge] are ignored: the freelancer thread was not
/// posted every month in 2026, and an old one should not come back.
final class HackerNewsSource implements Source {
  HackerNewsSource({required this._client, this.maxThreadAge = const Duration(days: 45), DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final http.Client _client;
  final DateTime Function() _clock;
  final Duration maxThreadAge;

  static final threadsUrl = Uri.https('hn.algolia.com', '/api/v1/search_by_date', {
    'tags': 'story,author_whoishiring',
    'hitsPerPage': '10',
  });

  static Uri commentsUrl(String storyId) =>
      Uri.https('hn.algolia.com', '/api/v1/search', {'tags': 'comment,story_$storyId', 'hitsPerPage': '1000'});

  @override
  String get id => 'hackernews';

  @override
  String get name => 'Hacker News';

  @override
  Future<List<Opportunity>> fetch() async {
    final threads = await _currentThreads();
    return [
      for (final thread in threads)
        for (final comment in await _topLevelComments(thread.id)) ?_map(comment, thread),
    ];
  }

  /// The newest "Who is hiring?" and "Freelancer?" threads, if recent enough.
  Future<List<_Thread>> _currentThreads() async {
    final body = asMap(await getJson(_client, threadsUrl, source: id), id, 'the thread search');
    final oldest = _clock().toUtc().subtract(maxThreadAge);
    final found = <_ThreadKind, _Thread>{};
    for (final hit in asList(body['hits'], id, '`hits`').whereType<Map<String, Object?>>()) {
      final title = text(hit['title']) ?? '';
      final kind = title.startsWith('Ask HN: Who is hiring?')
          ? _ThreadKind.hiring
          : title.startsWith('Ask HN: Freelancer? Seeking freelancer?')
          ? _ThreadKind.freelancer
          : null;
      final storyId = text(hit['objectID']);
      final created = DateTime.tryParse(text(hit['created_at']) ?? '');
      if (kind == null || storyId == null || created == null || created.isBefore(oldest)) continue;
      // Hits come newest first: keep the first of each kind.
      found.putIfAbsent(kind, () => _Thread(storyId, kind));
    }
    return found.values.toList();
  }

  Future<List<Map<String, Object?>>> _topLevelComments(String storyId) async {
    final body = asMap(await getJson(_client, commentsUrl(storyId), source: id), id, 'the comments');
    return [
      for (final hit in asList(body['hits'], id, '`hits`').whereType<Map<String, Object?>>())
        if ('${hit['parent_id']}' == storyId && text(hit['comment_text']) != null) hit,
    ];
  }

  Opportunity? _map(Map<String, Object?> comment, _Thread thread) {
    final commentId = text(comment['objectID']);
    if (commentId == null) return null;
    final body = htmlToText(text(comment['comment_text'])!);
    final header = body.split('\n').first.trim();
    if (header.isEmpty) return null;
    if (thread.kind == _ThreadKind.freelancer && !RegExp('SEEKING FREELANCER', caseSensitive: false).hasMatch(header)) {
      return null;
    }

    final parts = header.split('|').map((part) => part.trim()).where((part) => part.isNotEmpty).toList();
    final lower = header.toLowerCase();
    final freelance = thread.kind == _ThreadKind.freelancer;
    return Opportunity(
      source: id,
      externalId: commentId,
      kind: freelance ? OpportunityKind.gig : OpportunityKind.job,
      title: _shorten(header, 140),
      organization: parts.length > 1 && !freelance ? parts.first : null,
      url: Uri.https('news.ycombinator.com', '/item', {'id': commentId}),
      description: body,
      contractType: freelance
          ? ContractType.freelance
          : RegExp(r'\bcontract(or)?\b').hasMatch(lower)
          ? ContractType.contractor
          : ContractType.unknown,
      workModel: _workModel(lower),
      location: _location(parts),
      pay: parseSalaryText(header),
      publishedAt: DateTime.tryParse(text(comment['created_at']) ?? ''),
      raw: {
        for (final MapEntry(:key, :value) in comment.entries)
          if (!key.startsWith('_')) key: value,
      },
    );
  }
}

enum _ThreadKind { hiring, freelancer }

final class _Thread {
  const _Thread(this.id, this.kind);
  final String id;
  final _ThreadKind kind;
}

WorkModel _workModel(String header) {
  final hybrid = RegExp(r'\bhybrid\b').hasMatch(header);
  final onsite = RegExp(r'\b(onsite|on-site|in office|in-office)\b').hasMatch(header);
  final remote = RegExp(r'(?<!\b(?:not|no|non)[ -])\bremote\b').hasMatch(header);
  if (hybrid) return WorkModel.hybrid;
  if (remote && !onsite) return WorkModel.remote;
  if (onsite && !remote) return WorkModel.onsite;
  // Both remote and onsite: offered either way, so remote is possible.
  if (remote && onsite) return WorkModel.remote;
  return WorkModel.unknown;
}

String _shorten(String text, int max) => text.length <= max ? text : '${text.substring(0, max - 1).trimRight()}…';

/// The part of the header that says where the work happens, like `REMOTE (US)`.
String? _location(List<String> parts) {
  for (final part in parts) {
    if (RegExp(r'\b(remote|onsite|on-site|hybrid)\b', caseSensitive: false).hasMatch(part)) return part;
  }
  return null;
}
