import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'opportunity.dart';

/// Query parameters that only track where a click came from.
const _trackingParameters = {'ref', 'referrer', 'source', 'src', 'gclid', 'fbclid', 'mc_cid', 'mc_eid'};

bool _isTracking(String name) {
  final lower = name.toLowerCase();
  return lower.startsWith('utm_') || _trackingParameters.contains(lower);
}

/// Normalizes a posting link so that the same page always gives the same text.
///
/// Lower cases the scheme and host, drops `www.`, the default port, the
/// fragment, tracking parameters and a trailing slash, and sorts the remaining
/// query parameters. `http` becomes `https`.
String normalizeUrl(Uri url) {
  var host = url.host.toLowerCase();
  if (host.startsWith('www.')) host = host.substring(4);

  final scheme = url.scheme.toLowerCase() == 'http' ? 'https' : url.scheme.toLowerCase();

  var path = url.path;
  while (path.length > 1 && path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  if (path == '/') path = '';

  final query = [
    for (final MapEntry(:key, :value) in url.queryParametersAll.entries)
      if (!_isTracking(key))
        for (final item in value) '${Uri.encodeQueryComponent(key)}=${Uri.encodeQueryComponent(item)}',
  ]..sort();

  final port = url.hasPort && url.port != 80 && url.port != 443 ? ':${url.port}' : '';
  final buffer = StringBuffer('$scheme://$host$port$path');
  if (query.isNotEmpty) buffer.write('?${query.join('&')}');
  return buffer.toString();
}

/// Stable key for an opportunity, used to deduplicate against the history.
///
/// When the source gives its own id, the key is the source plus that id, which
/// survives link changes. Otherwise it is the normalized link. The result is a
/// SHA-256 hex digest.
String opportunityHash({required String source, required Uri url, String? externalId}) {
  final id = externalId?.trim();
  final key = id != null && id.isNotEmpty ? 'id:${source.trim().toLowerCase()}:$id' : 'url:${normalizeUrl(url)}';
  return sha256.convert(utf8.encode(key)).toString();
}

/// Text that comes out the same for a job posted in more than one place: its
/// title and company, ignoring case, punctuation and spaces.
///
/// Null when there is no company to tell jobs apart, and for tenders and
/// grants, whose titles repeat.
String? sameJobKey(Opportunity opportunity) {
  if (opportunity.kind case OpportunityKind.tender || OpportunityKind.grant) return null;
  final title = _plain(opportunity.title);
  final organization = _plain(opportunity.organization ?? '');
  return title.isEmpty || organization.isEmpty ? null : '$title @ $organization';
}

/// Keeps letters, digits, `+` and `#`, so C, C++ and C# stay different.
String _plain(String text) => text.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}+#]+', unicode: true), ' ').trim();
