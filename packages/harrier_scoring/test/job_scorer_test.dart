import 'package:harrier_core/harrier_core.dart';
import 'package:harrier_scoring/harrier_scoring.dart';
import 'package:test/test.dart';

const _yaml = '''
profile:
  titles:
    mobile: [Flutter, Mobile Engineer]
    ai: [AI Engineer]
    startup: [Product Engineer]
  description_keywords: [AI-native, Claude Code]
  seniority: [Staff, Senior]
work_model: [remote]
contract_types: [contractor]
currencies:
  contractor: [USD]
countries: [BR, worldwide]
''';

final _scorer = JobScorer(
  Criteria.parse('''
$_yaml
scoring:
  title_points: {mobile: 55, ai: 50}
  core_skills: [Flutter, Dart]
  related_skills: [Kotlin, React Native]
'''),
);

JobScore _score(String title, {String? location = 'Worldwide', String? description, List<String> stack = const []}) =>
    _scorer.score(
      Opportunity(
        source: 'test',
        kind: OpportunityKind.job,
        title: title,
        url: Uri.parse('https://example.com/1'),
        location: location,
        description: description,
      ),
      stack: stack,
    );

void main() {
  test('adds title, skill and seniority points', () {
    expect(_score('Staff Flutter Engineer', stack: ['Dart']).value, 95);
    expect(_score('Mobile Engineer', stack: ['Kotlin']).value, 70);
    expect(_score('AI Engineer', stack: ['Python']).value, 50);
  });

  test('uses the best title that matches, and a default for groups without points', () {
    expect(_score('AI Engineer or Mobile Engineer').value, 55);
    expect(_score('Product Engineer').value, JobScorer.defaultTitlePoints);
  });

  test('core skills win over related ones, and count in the title too', () {
    expect(_score('AI Engineer', stack: ['Kotlin', 'Flutter']).value, 80);
    expect(_score('AI Engineer (React Native)').value, 65);
  });

  test('a keyword is worth more in the title than in the description', () {
    expect(_score('Senior Backend Engineer, AI-Native').value, 50);
    expect(_score('Senior Backend Engineer', description: 'We use Claude Code.').value, 25);
    expect(_score('Backend Engineer').value, 0);
  });

  test('shrinks when it is not clear who the job is open to', () {
    expect(_score('Mobile Engineer', location: null).value, 47);
    expect(_score('Mobile Engineer', location: 'Remote').value, 47);
  });

  test('shrinks a lot when the title or the location says on site', () {
    expect(_score('Acme | Mobile Engineer | ONSITE').value, 11);
    expect(_score('Mobile Engineer', location: 'London, in person, not remote').value, 11);
    expect(_score('Mobile Engineer', location: 'Remote (LATAM) or onsite').value, 55);
  });

  test('explains the score in one line', () {
    expect(
      _score('Senior Mobile Engineer', location: 'LATAM', stack: ['Kotlin', 'Swift']).reason,
      'Title matches `Mobile Engineer`; asks for Kotlin, Swift; open to `LATAM`',
    );
    expect(_score('Mobile Engineer | ONSITE').reason, 'Title matches `Mobile Engineer`; says on site');
    expect(_score('Developer', description: 'Claude Code').reason, startsWith('Only mentions `Claude Code`; '));
  });

  test('needs a scoring section', () {
    expect(() => JobScorer(Criteria.parse(_yaml)), throwsArgumentError);
  });
}
