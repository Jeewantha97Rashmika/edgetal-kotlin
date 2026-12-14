/// Expands common recruiting abbreviations and split compound words before
/// a query is embedded — e.g. "back end dev" → "backend developer".
///
/// The embedder (hashing fallback, and most lightweight on-device models)
/// matches on literal tokens, so "back end dev" shares almost no vocabulary
/// with a resume that says "Backend Developer" even though they mean the
/// same thing. This only rewrites the text handed to the embedder; what the
/// user typed and sees on screen is untouched. Deliberately a small curated
/// table rather than general NLP — only unambiguous, common cases.
class QueryNormalizer {
  // Split compound words, normalised to how they're usually written in
  // resumes — "back end" / "back-end" → "backend", etc.
  static final _compoundPatterns = <RegExp, String>{
    RegExp(r'\bback[\s-]end\b', caseSensitive: false): 'backend',
    RegExp(r'\bfront[\s-]end\b', caseSensitive: false): 'frontend',
    RegExp(r'\bfull[\s-]stack\b', caseSensitive: false): 'fullstack',
    RegExp(r'\bdata[\s-]base\b', caseSensitive: false): 'database',
  };

  // Whole-word abbreviations expanded to their full term.
  static const _abbreviations = <String, String>{
    'dev': 'developer',
    'devs': 'developers',
    'eng': 'engineer',
    'engr': 'engineer',
    'mgr': 'manager',
    'sr': 'senior',
    'jr': 'junior',
    'admin': 'administrator',
    'mktg': 'marketing',
    'sw': 'software',
    'qa': 'quality assurance',
    'ux': 'user experience',
    'ui': 'user interface',
    'hr': 'human resources',
  };

  static String normalize(String query) {
    var result = query;
    _compoundPatterns.forEach((pattern, replacement) {
      result = result.replaceAll(pattern, replacement);
    });

    final words = result.split(RegExp(r'\s+'));
    final expanded = words.map((word) {
      final bareLower = word.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
      final replacement = _abbreviations[bareLower];
      return replacement ?? word;
    });

    return expanded.join(' ');
  }
}
