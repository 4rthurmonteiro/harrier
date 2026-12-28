/// Matches [term] as whole words, ignoring case.
///
/// Short acronyms like `US` or `EU` keep their case, so `us` in a sentence does
/// not count as the United States.
RegExp wordPattern(String term) {
  final trimmed = term.trim();
  final acronym = trimmed.length <= 4 && trimmed == trimmed.toUpperCase() && trimmed != trimmed.toLowerCase();
  return RegExp(
    '(?<![\\p{L}\\p{N}])${RegExp.escape(trimmed)}(?![\\p{L}\\p{N}])',
    caseSensitive: acronym,
    unicode: true,
  );
}
