/// A short, plain-language reason a candidate surfaced for a search — shown
/// on the Candidate Profile's "Why this match" card. The match percentage is
/// shown separately as a badge there, so this stays one confident sentence
/// instead of repeating the number and the matched snippet, and hedging with
/// words like "loose".
String matchExplanation({
  required String segmentType,
  required String segmentText,
}) {
  final section =
      segmentType.trim().isEmpty ? 'profile' : segmentType.trim().toLowerCase();
  final snippet = segmentText.trim();
  final short = snippet.length > 100 ? '${snippet.substring(0, 100)}…' : snippet;
  return 'Matched because their $section includes $short.';
}
