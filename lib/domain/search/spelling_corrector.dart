import '../../core/utils/levenshtein.dart';
import 'related_terms_service.dart';

/// One word swapped for a known-good spelling, e.g. "markting" → "marketing".
class SpellingFix {
  const SpellingFix(this.original, this.corrected);
  final String original;
  final String corrected;
}

class SpellingCorrectionResult {
  const SpellingCorrectionResult(this.correctedQuery, this.fixes);
  final String correctedQuery;
  final List<SpellingFix> fixes;

  bool get hasFixes => fixes.isNotEmpty;
}

/// Corrects obvious typos in a search query against a small recruiting
/// vocabulary — entirely on-device, no model needed. Deliberately
/// conservative: a word is only corrected when it's close enough to exactly
/// one vocabulary word to be confident, so real (if unusual) terms in a
/// query are left alone rather than mangled.
class SpellingCorrector {
  static const _baseVocabulary = <String>{
    'engineer',
    'engineering',
    'developer',
    'development',
    'manager',
    'management',
    'designer',
    'design',
    'recruiter',
    'recruitment',
    'scientist',
    'science',
    'architect',
    'analyst',
    'analytics',
    'consultant',
    'specialist',
    'director',
    'lead',
    'senior',
    'junior',
    'marketing',
    'backend',
    'frontend',
    'fullstack',
    'devops',
    'mobile',
    'security',
    'finance',
    'sales',
    'product',
    'project',
    'operations',
    'support',
    'quality',
    'testing',
    'research',
    'strategy',
    'content',
    'kotlin',
    'flutter',
    'dart',
    'python',
    'java',
    'javascript',
    'typescript',
    'react',
    'kubernetes',
    'docker',
    'terraform',
    'aws',
    'azure',
    'sql',
    'nosql',
    'figma',
    'accessibility',
  };

  static Set<String> get _vocabulary => {
    ..._baseVocabulary,
    ...RelatedTermsService.vocabularyWords,
  };

  /// Corrects each word in [query] independently. A word stays unchanged
  /// unless it's at least 4 characters, not already in the vocabulary, and
  /// within edit-distance 2 of exactly one vocabulary word (ties are left
  /// alone — better to search literally than guess wrong).
  SpellingCorrectionResult correct(String query) {
    final vocabulary = _vocabulary;
    final words = query.split(RegExp(r'\s+'));
    final fixes = <SpellingFix>[];
    final corrected = <String>[];

    for (final word in words) {
      final bareLower = word.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
      if (bareLower.length < 4 || vocabulary.contains(bareLower)) {
        corrected.add(word);
        continue;
      }

      String? best;
      var bestDistance = 3;
      var tie = false;
      for (final candidate in vocabulary) {
        if ((candidate.length - bareLower.length).abs() > bestDistance) {
          continue;
        }
        final distance = levenshteinDistance(bareLower, candidate);
        if (distance < bestDistance) {
          best = candidate;
          bestDistance = distance;
          tie = false;
        } else if (distance == bestDistance && candidate != best) {
          tie = true;
        }
      }

      if (best != null && bestDistance <= 2 && !tie) {
        fixes.add(SpellingFix(word, best));
        corrected.add(best);
      } else {
        corrected.add(word);
      }
    }

    return SpellingCorrectionResult(corrected.join(' '), fixes);
  }
}
