import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:harrier_app/main.dart';
import 'package:harrier_app/src/open_link.dart';
import 'package:harrier_app/src/widgets.dart';
import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_store/harrier_store.dart';
import 'package:material_ui/material_ui.dart';

Opportunity _job(
  String title, {
  String source = 'remoteok',
  String? organization,
  String? url,
  String? description,
  DateTime? deadline,
}) => Opportunity(
  source: source,
  kind: OpportunityKind.job,
  title: title,
  organization: organization,
  url: Uri.parse(url ?? 'https://example.com/${title.hashCode}'),
  description: description,
  contractType: ContractType.pj,
  workModel: WorkModel.remote,
  location: 'Brazil',
  pay: const Pay(currency: 'BRL', min: 15000, max: 18000, period: PayPeriod.month),
  publishedAt: DateTime(2026, 12, 7),
  deadline: deadline ?? DateTime(2099, 12, 30),
);

/// Three waiting, one emailed and one filtered out.
OpportunityStore _seeded() {
  final store = OpportunityStore.inMemory();
  final jobs = [
    _job('PHP Developer', organization: 'Gamma'),
    _job(
      'Staff Flutter Engineer',
      organization: 'Acme',
      description: 'Own our Dart codebase.',
      url: 'https://acme.dev/1',
    ),
    _job('Unscored Role', source: 'github'),
    _job('Emailed Role'),
    _job('Java Developer', source: 'github'),
  ];
  store
    ..addNew(jobs, now: DateTime.utc(2026, 12, 8))
    ..setScore(jobs[0].hash, 25, 'Only mentions `Claude Code`')
    ..setScore(jobs[1].hash, 95, 'Title matches `Flutter`; asks for Dart')
    ..setStatus(jobs[3].hash, OpportunityStatus.sent)
    ..setStatus(jobs[4].hash, OpportunityStatus.filtered)
    ..recordSourceRun(
      SourceRun(source: 'remoteok', ranAt: DateTime(2026, 12, 8, 7, 30), ok: true, fetched: 3, added: 3),
    )
    ..recordSourceRun(SourceRun(source: 'remotive', ranAt: DateTime(2026, 12, 8, 7, 30), ok: false, error: '503'));
  return store;
}

void main() {
  late OpportunityStore store;
  late List<Uri> opened;
  var opens = true;

  setUp(() {
    store = _seeded();
    opened = [];
    opens = true;
  });
  tearDown(() => store.close());

  Future<void> pumpApp(WidgetTester tester, {Size size = const Size(1400, 900)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      HarrierApp(
        databasePath: 'memory',
        store: store,
        openLink: (url) async {
          opened.add(url);
          return opens;
        },
      ),
    );
  }

  List<String> titles(WidgetTester tester) => [
    for (final tile in tester.widgetList<ListTile>(find.byType(ListTile))) (tile.title! as Text).data!,
  ];

  testWidgets('without a history, says how to start', (tester) async {
    await tester.pumpWidget(const HarrierApp(databasePath: '/nonexistent/harrier.db'));
    expect(find.textContaining('No history at /nonexistent/harrier.db yet'), findsOneWidget);
    await tester.tap(find.text('Check again'));
    await tester.pump();
    expect(find.textContaining('harrier run'), findsOneWidget);
  });

  testWidgets('says why a history cannot be opened', (tester) async {
    final file = File('${Directory.systemTemp.createTempSync('harrier_app_test').path}/harrier.db')
      ..writeAsStringSync('this is not a database, only some text that is long enough');
    addTearDown(() => file.parent.deleteSync(recursive: true));
    await tester.pumpWidget(HarrierApp(databasePath: file.path));
    expect(find.textContaining('Could not open ${file.path}'), findsOneWidget);
  });

  testWidgets('lists what is waiting, best score first and unscored last', (tester) async {
    await pumpApp(tester);
    expect(titles(tester), ['Staff Flutter Engineer', 'PHP Developer', 'Unscored Role']);
    expect(find.text('Waiting 3'), findsOneWidget);
    expect(find.text('Filtered out 1'), findsOneWidget);
    expect(find.text('Acme  ·  Remote OK  ·  BRL 15000 to 18000 per month'), findsOneWidget);
  });

  testWidgets('filters by status, cutoff, source and text', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('cutoff-filter')));
    await tester.pump();
    expect(titles(tester), ['Staff Flutter Engineer']);
    await tester.tap(find.byKey(const Key('cutoff-filter')));
    await tester.pump();

    await tester.tap(find.byKey(const Key('source-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('GitHub job boards').last);
    await tester.pumpAndSettle();
    expect(titles(tester), ['Unscored Role']);
    await tester.tap(find.byKey(const Key('source-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All sources').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('search')), 'DART acme');
    await tester.pump();
    expect(titles(tester), ['Staff Flutter Engineer']);
    await tester.enterText(find.byKey(const Key('search')), 'nothing like this');
    await tester.pump();
    expect(find.text('Nothing matches these filters.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('search')), '');

    await tester.tap(find.byKey(const Key('status-filtered')));
    await tester.pump();
    expect(titles(tester), ['Java Developer']);
    await tester.tap(find.byKey(const Key('status-applied')));
    await tester.pump();
    expect(find.textContaining('Nothing here'), findsOneWidget);
  });

  testWidgets('shows the selected one and opens its posting', (tester) async {
    await pumpApp(tester);
    expect(find.text('Select an opportunity to read it.'), findsOneWidget);
    await tester.tap(find.text('Staff Flutter Engineer'));
    await tester.pump();
    expect(find.text('Title matches Flutter; asks for Dart'), findsOneWidget);
    expect(find.text('Own our Dart codebase.'), findsOneWidget);
    expect(find.text('Acme, via Remote OK'), findsOneWidget);
    expect(find.text('PJ'), findsOneWidget);
    expect(find.text('Apply by'), findsOneWidget);
    expect(find.text('2099-12-30'), findsOneWidget);

    await tester.tap(find.text('Open posting'));
    await tester.pump();
    expect(opened, [Uri.parse('https://acme.dev/1')]);
    expect(find.textContaining('Could not open'), findsNothing);

    opens = false;
    await tester.tap(find.text('Open posting'));
    await tester.pumpAndSettle();
    expect(find.text('Could not open https://acme.dev/1'), findsOneWidget);
  });

  testWidgets('names company boards and says when a job is closed', (tester) async {
    store
      ..addNew([_job('Late Role', source: 'greenhouse:acme', organization: 'Acme', deadline: DateTime(2020))])
      ..recordSourceRun(SourceRun(source: 'greenhouse:acme', ranAt: DateTime(2026, 12, 8), ok: true));
    await pumpApp(tester);
    await tester.tap(find.text('Late Role'));
    await tester.pump();
    expect(find.text('Acme, via Greenhouse (acme)'), findsOneWidget);
    expect(find.text('Closed on'), findsOneWidget);
    expect(find.text('Apply by'), findsNothing);
  });

  testWidgets('marks one as applied, goes to the next and can undo', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Staff Flutter Engineer'));
    await tester.pump();
    await tester.tap(find.text('I applied'));
    await tester.pumpAndSettle();
    expect(titles(tester), ['PHP Developer', 'Unscored Role']);
    expect(find.text('Applied 1'), findsOneWidget);
    expect(find.text('Only mentions Claude Code'), findsOneWidget, reason: 'the next one is selected');
    expect(store.withStatus(OpportunityStatus.applied).single.opportunity.title, 'Staff Flutter Engineer');

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.withStatus(OpportunityStatus.applied), isEmpty);
    expect(titles(tester).first, 'Staff Flutter Engineer');
    expect(find.text('Applied 0'), findsOneWidget);
  });

  testWidgets('dismisses from another status, and brings back to waiting', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('status-sent')));
    await tester.pump();
    await tester.tap(find.text('Emailed Role'));
    await tester.pump();
    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('status-dismissed')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Emailed Role'));
    await tester.pump();
    expect(find.text('Dismiss'), findsNothing);
    await tester.tap(find.text('Back to waiting'));
    await tester.pumpAndSettle();
    expect(find.text('Waiting 4'), findsOneWidget);
  });

  testWidgets('reads the history again when the window comes back', (tester) async {
    await pumpApp(tester);
    store.addNew([_job('New Role')]);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(titles(tester), contains('New Role'));
  });

  testWidgets('the overview shows figures, scores and sources', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester);
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    expect(find.text('Waiting, 60 or more'), findsOneWidget);
    expect(find.text('Cutoff 60'), findsOneWidget);
    expect(find.bySemanticsLabel('Score 90 to 100: 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Score 20 to 29: 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Score 50 to 59: 0'), findsOneWidget);
    expect(find.text('Worked on 2026-12-08 at 07:30: 3 fetched, 3 new'), findsOneWidget);
    expect(find.text('Failed on 2026-12-08 at 07:30: 503'), findsOneWidget);
    expect(find.text('1 of 2 passed the filter'), findsOneWidget);
    expect(find.text('Never run'), findsWidgets);
    semantics.dispose();
  });

  testWidgets('fits small and large windows, in light and dark', (tester) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    for (final brightness in Brightness.values) {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      for (final size in const [Size(700, 700), Size(1100, 700), Size(2200, 1300)]) {
        await pumpApp(tester, size: size);
        await tester.tap(find.text('Opportunities').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('PHP Developer').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Overview').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$brightness at $size');
      }
    }
  });

  testWidgets('a score is filled from the cutoff up', (tester) async {
    Future<Color?> fill(int? score) async {
      await tester.pumpWidget(MaterialApp(home: ScoreBadge(score: score, cutoff: 60)));
      final box = tester.widget<Container>(
        find.descendant(of: find.byType(ScoreBadge), matching: find.byType(Container)),
      );
      return (box.decoration! as BoxDecoration).color;
    }

    final below = await fill(59);
    expect(await fill(60), isNot(below));
    expect(await fill(null), below);
  });

  test('only web pages are opened', () async {
    expect(isWebLink(Uri.parse('https://example.com/a?b=1&c=2')), isTrue);
    for (final link in [
      'file:///etc/passwd',
      'mailto:me@example.com',
      'javascript:alert(1)',
      '/relative',
      'https:///x',
    ]) {
      expect(isWebLink(Uri.parse(link)), isFalse, reason: link);
    }
    expect(await openInBrowser(Uri.parse('file:///etc/passwd')), isFalse);
  });

  test('the cutoff comes from the criteria file, or is the default', () {
    final folder = Directory.systemTemp.createTempSync('harrier_app_test');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File('${folder.path}/criteria.yaml');
    expect(cutoffIn(file.path), defaultCutoffScore);
    file.writeAsStringSync(
      File('../../criteria.example.yaml').readAsStringSync().replaceFirst('cutoff_score: 60', 'cutoff_score: 45'),
    );
    expect(cutoffIn(file.path), 45);
    file.writeAsStringSync('profile: [unclosed');
    expect(cutoffIn(file.path), defaultCutoffScore);
  });
}
