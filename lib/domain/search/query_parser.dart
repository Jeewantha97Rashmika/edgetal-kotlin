/// A free-text search query split into a semantic "core" description plus
/// structured filters it recognised — e.g. "Marketing person in Berlin, 5+
/// years" becomes core="Marketing person", location="Berlin", minYears=5.
///
/// Pure regex-based, on-device, no model needed. Deliberately narrow: it only
/// recognises a couple of common phrasings rather than attempting general
/// NLP, so a sentence it doesn't understand just falls through unchanged as
/// the core query (same behaviour as today).
class ParsedSearchQuery {
  const ParsedSearchQuery({required this.coreQuery, this.location, this.minYears});

  final String coreQuery;
  final String? location;
  final int? minYears;

  bool get hasFilters => location != null || minYears != null;
}

class QueryParser {
  // "5+ years", "5 years", "5-7 years", "5 yrs of experience".
  static final _yearsPattern = RegExp(
    r'\b(\d{1,2})\s*\+?\s*(?:-\s*\d{1,2}\s*)?(?:years?|yrs?)\b(?:\s+of\s+experience)?',
    caseSensitive: false,
  );

  // "in Berlin", "based in Berlin", "located in New York", "from Colombo".
  static final _locationPattern = RegExp(
    r'\b(?:based in|located in|in|from)\s+([A-Z][\w]*(?:\s+[A-Z][\w]*)*)',
  );

  static ParsedSearchQuery parse(String query) {
    var remaining = query;
    int? minYears;
    String? location;

    final yearsMatch = _yearsPattern.firstMatch(remaining);
    if (yearsMatch != null) {
      minYears = int.tryParse(yearsMatch.group(1)!);
      remaining = _remove(remaining, yearsMatch);
    }

    final locationMatch = _locationPattern.firstMatch(remaining);
    if (locationMatch != null) {
      location = locationMatch.group(1)!.trim();
      remaining = _remove(remaining, locationMatch);
    }

    final core = remaining
        .replaceAll(RegExp(r'[,.]'), ' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim()
        .replaceAll(RegExp(r'\b(?:with|who|and)$', caseSensitive: false), '')
        .trim();

    return ParsedSearchQuery(
      coreQuery: core.isEmpty ? query : core,
      location: location,
      minYears: minYears,
    );
  }

  static String _remove(String text, Match match) =>
      (text.substring(0, match.start) + text.substring(match.end)).trim();
}
