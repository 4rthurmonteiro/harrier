/// One connector per opportunity source. Each connector implements `Source` from harrier_core.
///
/// Connectors only collect and map to `Opportunity`. See docs/SOURCES.md for
/// each endpoint and its terms of use.
library;

export 'src/fetch.dart' show SourceException, userAgent;
export 'src/all_sources.dart';
export 'src/github_jobs.dart';
export 'src/hacker_news.dart';
export 'src/himalayas.dart';
export 'src/remoteok.dart';
export 'src/remotive.dart';
export 'src/text.dart' show htmlToText, parseSalaryText;
export 'src/we_work_remotely.dart';
