import '../llm/llm_provider.dart';

/// Suggests words a recruiter could add to broaden a search — e.g.
/// "marketing" → SEO, content, campaigns, brand, social media.
///
/// When the real on-device model is active, it's asked directly. Otherwise
/// (no model installed — the common case) this falls back to a small curated
/// synonym table instead of inventing anything: a canned filler phrase here
/// previously caused unrelated candidates to show up as "matches" (see
/// [MockLlmProvider]), so the offline path only ever returns terms it can
/// actually stand behind.
class RelatedTermsService {
  RelatedTermsService(this._llm);

  final LlmProvider _llm;

  static const _synonyms = <String, List<String>>{
    'marketing': ['SEO', 'content', 'campaigns', 'brand', 'social media'],
    'backend': ['API', 'server-side', 'databases', 'microservices', 'REST'],
    'frontend': ['UI', 'React', 'CSS', 'accessibility', 'design systems'],
    'devops': ['CI/CD', 'Kubernetes', 'infrastructure', 'automation', 'cloud'],
    'design': ['UX', 'prototyping', 'Figma', 'user research', 'visual design'],
    'sales': [
      'business development',
      'client relations',
      'negotiation',
      'CRM',
      'lead generation',
    ],
    'data': [
      'analytics',
      'SQL',
      'machine learning',
      'visualization',
      'statistics',
    ],
    'management': [
      'leadership',
      'team building',
      'stakeholder management',
      'planning',
      'delivery',
    ],
    'security': [
      'penetration testing',
      'compliance',
      'risk assessment',
      'encryption',
      'incident response',
    ],
    'finance': [
      'accounting',
      'budgeting',
      'forecasting',
      'financial modeling',
      'audit',
    ],
    'hr': [
      'recruitment',
      'onboarding',
      'employee relations',
      'payroll',
      'talent management',
    ],
    'mobile': ['iOS', 'Android', 'Flutter', 'React Native', 'app development'],
  };

  /// Every single word across [_synonyms]' keys and values, lowercased and
  /// deduped — reused by [SpellingCorrector] as part of its vocabulary so a
  /// corrected query ("marketing", not "markting") also gets good synonym
  /// suggestions.
  static Set<String> get vocabularyWords {
    final words = <String>{};
    for (final entry in _synonyms.entries) {
      words.add(entry.key);
      for (final value in entry.value) {
        words.addAll(value.toLowerCase().split(RegExp(r'[\s/-]+')));
      }
    }
    return words;
  }

  Future<List<String>> suggest(String query) async {
    if (_llm.isNativeActive) {
      try {
        final fromModel = await _askModel(query);
        if (fromModel.isNotEmpty) return fromModel;
      } catch (_) {
        // Fall through to the curated table below.
      }
    }
    return _lookup(query);
  }

  List<String> _lookup(String query) {
    final q = query.toLowerCase();
    final result = <String>{};
    for (final entry in _synonyms.entries) {
      if (q.contains(entry.key)) result.addAll(entry.value);
    }
    return result.take(6).toList();
  }

  Future<List<String>> _askModel(String query) async {
    final response = await _llm.generateResponse('''
You are a Search Term Expansion Agent for talent recruiting.
QUERY: $query
TASK: List up to 5 short related search terms or synonyms a recruiter could
add to broaden this search. Comma separated, no explanation, no numbering.
''');
    return response
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && s.length < 40)
        .take(5)
        .toList();
  }
}
