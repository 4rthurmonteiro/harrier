import 'dart:io';

/// Opens a posting. Returns false when it could not.
typedef OpenLink = Future<bool> Function(Uri url);

/// Opens [url] in the default browser.
///
/// Links come from postings, so anything other than a web page is refused.
Future<bool> openInBrowser(Uri url) async {
  if (!isWebLink(url)) return false;
  final (command, arguments) = switch (Platform.operatingSystem) {
    'macos' => ('open', ['$url']),
    'windows' => ('rundll32', ['url.dll,FileProtocolHandler', '$url']),
    _ => ('xdg-open', ['$url']),
  };
  try {
    return (await Process.run(command, arguments)).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

bool isWebLink(Uri url) => (url.isScheme('https') || url.isScheme('http')) && url.host.isNotEmpty;
