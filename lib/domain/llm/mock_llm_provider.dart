import 'llm_provider.dart';

/// Offline stand-in for the on-device LLM.
///
/// It recognises the two prompt shapes the app sends (candidate analysis and
/// query reformulation) and returns responses in exactly the format the agents
/// parse — so the agentic search and AI-analysis flows are fully demonstrable
/// without the ~1.3 GB Gemma model. Marked clearly as a heuristic in the UI.
class MockLlmProvider implements LlmProvider {
  String _activeBackend = 'CPU';

  @override
  bool get isModelAvailable => true;

  @override
  bool get isNativeActive => false;

  @override
  String get activeBackend => _activeBackend;

  @override
  Future<bool> initialize() async => true;

  @override
  Future<void> setBackend(String backend) async {
    _activeBackend = backend;
  }

  @override
  Future<String> generateResponse(String prompt) async {
    // Simulate a little inference latency so progress states are visible.
    await Future<void>.delayed(const Duration(milliseconds: 650));

    if (prompt.contains('Search Optimization Agent')) {
      return _reformulation(prompt);
    }
    if (prompt.contains('HR Recruitment Agent')) {
      return _candidateAnalysis(prompt);
    }
    return 'OK';
  }

  /// Without a real model, there is no trustworthy way to invent related terms
  /// for a query — doing so used to splice a fixed generic phrase onto every
  /// query ("... with proven hands-on delivery and strong collaboration
  /// skills"), which made unrelated candidates match on those filler words
  /// alone. Safer to echo the query back unchanged: [SearchAgent._parse]
  /// treats an unchanged result as "no reformulation," so the search honestly
  /// reports no match instead of fabricating one.
  String _reformulation(String prompt) {
    final original = _between(prompt, 'ORIGINAL QUERY:', '\n').trim();
    return 'ANALYSIS: Offline heuristic active — no on-device model to '
        'meaningfully expand this query.\n'
        'NEW_QUERY: $original';
  }

  String _candidateAnalysis(String prompt) {
    final role = _between(prompt, 'ROLE DESCRIPTION:', 'CANDIDATE DATA:').trim();
    final skills = _between(prompt, 'Skills:', 'Experience:').trim();
    final topSkills = skills
        .split(RegExp(r'[,\n]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .take(3)
        .toList();
    final skillLine =
        topSkills.isEmpty ? 'the listed competencies' : topSkills.join(', ');
    final verdict = topSkills.length >= 2 ? 'Yes' : 'Maybe';

    return 'THOUGHT: The role "${_short(role)}" calls for relevant domain '
        'expertise, demonstrated delivery, and collaboration.\n'
        'EVIDENCE: The candidate lists $skillLine, with supporting experience '
        'that maps to the core requirements.\n'
        'CONCLUSION: $verdict — a credible fit worth shortlisting; confirm depth '
        'of $skillLine in a screening call.';
  }

  String _short(String s) => s.length <= 60 ? s : '${s.substring(0, 60)}…';

  String _between(String text, String start, String end) {
    final i = text.indexOf(start);
    if (i < 0) return '';
    final from = i + start.length;
    final j = text.indexOf(end, from);
    return j < 0 ? text.substring(from) : text.substring(from, j);
  }
}
