import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_sources/harrier_sources.dart';
import 'package:test/test.dart';

import 'fixture_client.dart';

// Fixtures are synthetic, written in the shape of the Algolia HN API's responses.

void main() {
  late FixtureClient fixtures;
  late List<Opportunity> posts;

  setUp(() async {
    fixtures = FixtureClient({
      (url) => url.path == '/api/v1/search_by_date': 'hn_threads.json',
      (url) => url.queryParameters['tags'] == 'comment,story_9001': 'hn_comments_9001.json',
      (url) => url.queryParameters['tags'] == 'comment,story_9003': 'hn_comments_9003.json',
    });
    posts = await HackerNewsSource(client: fixtures.client, clock: () => DateTime.utc(2026, 12, 8)).fetch();
  });

  test('reads only the newest hiring and freelancer threads', () {
    final storyTags = fixtures.requests.skip(1).map((request) => request.url.queryParameters['tags']);
    expect(storyTags, unorderedEquals(['comment,story_9001', 'comment,story_9003']));
  });

  test('ignores threads older than the maximum age', () async {
    final client = FixtureClient({(url) => url.path == '/api/v1/search_by_date': 'hn_threads.json'});
    final old = await HackerNewsSource(client: client.client, clock: () => DateTime.utc(2027, 3, 1)).fetch();
    expect(old, isEmpty);
    expect(client.requests, hasLength(1));
  });

  test('keeps top level posts and skips replies', () {
    expect(posts.map((post) => post.externalId), ['9101', '9102', '9104', '9301']);
  });

  test('maps a hiring post', () {
    final post = posts.first;
    expect(post.source, 'hackernews');
    expect(post.kind, OpportunityKind.job);
    expect(post.title, r'Acme | Senior Flutter Engineer | REMOTE (Worldwide) | Full-time | $150K - $190K');
    expect(post.organization, 'Acme');
    expect(post.url.toString(), 'https://news.ycombinator.com/item?id=9101');
    expect(post.workModel, WorkModel.remote);
    expect(post.location, 'REMOTE (Worldwide)');
    expect(post.pay, const Pay(currency: 'USD', min: 150000, max: 190000, period: PayPeriod.year));
    expect(post.contractType, ContractType.unknown);
    expect(post.description, contains('/Apply at acme.example'));
    expect(post.publishedAt, DateTime.utc(2026, 12, 2, 10));
    expect(post.raw?.containsKey('_tags'), isFalse);
  });

  test('reads onsite, contract and hybrid posts', () {
    expect(posts[1].workModel, WorkModel.onsite);
    expect(posts[1].contractType, ContractType.contractor);
    expect(posts[1].location, 'ONSITE in Berlin (not remote)');
    expect(posts[2].workModel, WorkModel.hybrid);
    expect(posts[2].pay, isNull);
  });

  test('keeps freelancer posts seeking a freelancer, not people seeking work', () {
    final gig = posts.last;
    expect(gig.kind, OpportunityKind.gig);
    expect(gig.contractType, ContractType.freelance);
    expect(gig.organization, isNull);
    expect(gig.pay, const Pay(currency: 'USD', min: 60, max: 60, period: PayPeriod.hour));
    expect(posts.where((post) => post.title.contains('SEEKING WORK')), isEmpty);
  });
}
