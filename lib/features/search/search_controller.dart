import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data/models/resume.dart';
import '../../data/models/search_query.dart';
import '../../data/repository/resume_repository.dart';
import '../../domain/embedding/embedding_provider.dart';
import '../../domain/llm/llm_provider.dart';
import '../../domain/llm/search_agent.dart';
import '../../domain/search/query_normalizer.dart';
import '../../domain/search/query_parser.dart';
import '../../domain/search/related_terms_service.dart';
import '../../domain/search/spelling_corrector.dart';
import '../../domain/search/vector_search_engine.dart';

/// Below this similarity, an AI-assisted result is considered noise rather
/// than a real match — e.g. the offline heuristic echoing a query back
/// unchanged should not surface candidates that only vaguely overlap.
const agenticMinMatchScore = 0.45;

class SearchResultUi {
  SearchResultUi(this.result, this.resume);
  final SearchResult result;
  final Resume? resume;
}

sealed class SearchUiState {
  const SearchUiState();
}

class SearchIdle extends SearchUiState {
  const SearchIdle();
}

class SearchLoading extends SearchUiState {
  const SearchLoading();
}

class SearchAgenticLoading extends SearchUiState {
  const SearchAgenticLoading(this.step);
  final String step;
}

class SearchSuccess extends SearchUiState {
  const SearchSuccess(
    this.results, {
    this.reformulatedQuery,
    this.usedOfflineHeuristic = false,
  });
  final List<SearchResultUi> results;
  final String? reformulatedQuery;

  /// True when [reformulatedQuery] came from the offline mock rather than a
  /// real on-device model — surfaced so the UI can be honest about it.
  final bool usedOfflineHeuristic;
}

class SearchError extends SearchUiState {
  const SearchError(this.message);
  final String message;
}

class SearchModel {
  const SearchModel({
    this.state = const SearchIdle(),
    this.query = '',
    this.baseQuery = '',
    this.executionMs = 0,
    this.resultCount = 0,
    this.searchCount = 0,
    this.relatedTerms = const [],
    this.addedTerms = const [],
    this.rawQuery = '',
    this.spellingFixes = const [],
    this.parsedLocation,
    this.parsedMinYears,
    this.filtersApplied = false,
  });

  final SearchUiState state;
  final String query;

  /// The literal text the user typed, kept stable across repeated "Refine
  /// with AI" passes so reformulation always starts from it instead of
  /// compounding onto a previous reformulation. May be spelling-corrected —
  /// see [rawQuery] for exactly what the user typed.
  final String baseQuery;
  final int executionMs;
  final int resultCount;
  final int searchCount;

  /// Words the user could tap to broaden [baseQuery] — see
  /// [RelatedTermsService].
  final List<String> relatedTerms;

  /// Related terms the user has already tapped in; removable, and appended to
  /// [baseQuery] for the actual search.
  final List<String> addedTerms;

  /// What the user actually typed, before [SpellingCorrector] ran — lets the
  /// UI offer "search instead for ..." with the literal text.
  final String rawQuery;

  /// Typo corrections applied to turn [rawQuery] into [baseQuery]; empty when
  /// nothing needed fixing.
  final List<SpellingFix> spellingFixes;

  /// Location recognised in the query by [QueryParser], e.g. "Berlin" from
  /// "designer in Berlin". Null when nothing was recognised.
  final String? parsedLocation;

  /// Minimum years of experience recognised in the query by [QueryParser].
  final int? parsedMinYears;

  /// True when [parsedLocation]/[parsedMinYears] actually narrowed the
  /// results shown. False means either nothing was parsed, or it was parsed
  /// but matched no candidates — in which case results fall back to the
  /// unfiltered semantic matches rather than showing a dead end.
  final bool filtersApplied;

  SearchModel copyWith({
    SearchUiState? state,
    String? query,
    String? baseQuery,
    int? executionMs,
    int? resultCount,
    int? searchCount,
    List<String>? relatedTerms,
    List<String>? addedTerms,
    String? rawQuery,
    List<SpellingFix>? spellingFixes,
    String? parsedLocation,
    bool clearParsedLocation = false,
    int? parsedMinYears,
    bool clearParsedMinYears = false,
    bool? filtersApplied,
  }) => SearchModel(
    state: state ?? this.state,
    query: query ?? this.query,
    baseQuery: baseQuery ?? this.baseQuery,
    executionMs: executionMs ?? this.executionMs,
    resultCount: resultCount ?? this.resultCount,
    searchCount: searchCount ?? this.searchCount,
    relatedTerms: relatedTerms ?? this.relatedTerms,
    addedTerms: addedTerms ?? this.addedTerms,
    rawQuery: rawQuery ?? this.rawQuery,
    spellingFixes: spellingFixes ?? this.spellingFixes,
    parsedLocation: clearParsedLocation
        ? null
        : (parsedLocation ?? this.parsedLocation),
    parsedMinYears: clearParsedMinYears
        ? null
        : (parsedMinYears ?? this.parsedMinYears),
    filtersApplied: filtersApplied ?? this.filtersApplied,
  );
}

class SearchController extends StateNotifier<SearchModel> {
  SearchController(
    this._repo,
    this._embedder,
    this._engine,
    this._agent,
    this._llm,
    this._relatedTerms,
    this._spelling,
  ) : super(const SearchModel()) {
    _embedder.initialize();
  }

  final ResumeRepository _repo;
  final EmbeddingProvider _embedder;
  final VectorSearchEngine _engine;
  final SearchAgent _agent;
  final LlmProvider _llm;
  final RelatedTermsService _relatedTerms;
  final SpellingCorrector _spelling;

  Future<void> search(
    String query, {
    int topK = 10,
    bool skipSpellingCorrection = false,
    bool skipQueryParsing = false,
  }) async {
    if (query.trim().isEmpty) {
      state = state.copyWith(state: const SearchIdle());
      return;
    }
    final correction = skipSpellingCorrection
        ? SpellingCorrectionResult(query, const [])
        : _spelling.correct(query);
    final parsed = skipQueryParsing
        ? ParsedSearchQuery(coreQuery: correction.correctedQuery)
        : QueryParser.parse(correction.correctedQuery);

    state = state.copyWith(
      state: const SearchLoading(),
      baseQuery: correction.correctedQuery,
      rawQuery: query,
      spellingFixes: correction.fixes,
      relatedTerms: const [],
      addedTerms: const [],
      parsedLocation: parsed.location,
      clearParsedLocation: parsed.location == null,
      parsedMinYears: parsed.minYears,
      clearParsedMinYears: parsed.minYears == null,
    );
    try {
      final poolSize = parsed.hasFilters ? topK * 3 : topK;
      final results = await _runSearch(parsed.coreQuery, poolSize);
      final wrapped = await _wrap(results);
      final filtered = _applyParsedFilters(
        wrapped,
        location: parsed.location,
        minYears: parsed.minYears,
      );
      final finalResults = filtered.matched.take(topK).toList();
      state = state.copyWith(
        state: SearchSuccess(finalResults),
        resultCount: finalResults.length,
        filtersApplied: filtered.applied,
      );
      unawaited(_loadRelatedTerms(parsed.coreQuery));
    } catch (e) {
      state = state.copyWith(state: SearchError(_message(e)));
    }
  }

  /// Re-runs the search using exactly what the user typed, bypassing the
  /// spelling correction they just declined.
  Future<void> searchOriginalSpelling() =>
      search(state.rawQuery, skipSpellingCorrection: true);

  /// Re-runs the search treating the whole query as plain text, ignoring any
  /// location/experience filters [QueryParser] recognised.
  Future<void> searchWithoutFilters() =>
      search(state.rawQuery, skipQueryParsing: true);

  /// Filters wrapped results down to those whose resume text mentions
  /// [location] and/or meets [minYears]. Falls back to the unfiltered list
  /// if the filter would otherwise produce zero results — a recruiter still
  /// gets useful semantic matches rather than a dead end.
  ({List<SearchResultUi> matched, bool applied}) _applyParsedFilters(
    List<SearchResultUi> wrapped, {
    String? location,
    int? minYears,
  }) {
    if (location == null && minYears == null) {
      return (matched: wrapped, applied: false);
    }
    final matched = wrapped.where((r) {
      final resume = r.resume;
      if (resume == null) return false;
      return _matchesFilters(resume, location: location, minYears: minYears);
    }).toList();
    if (matched.isEmpty) return (matched: wrapped, applied: false);
    return (matched: matched, applied: true);
  }

  bool _matchesFilters(Resume resume, {String? location, int? minYears}) {
    final haystack =
        '${resume.summary} ${resume.experience} ${resume.education} '
                '${resume.certifications} ${resume.category} ${resume.rawText}'
            .toLowerCase();
    if (location != null && !haystack.contains(location.toLowerCase())) {
      return false;
    }
    if (minYears != null) {
      final years = _extractMaxYears(haystack);
      if (years == null || years < minYears) return false;
    }
    return true;
  }

  static final _yearsInTextPattern = RegExp(r'(\d{1,2})\+?\s*years?');

  int? _extractMaxYears(String text) {
    int? max;
    for (final m in _yearsInTextPattern.allMatches(text)) {
      final n = int.tryParse(m.group(1)!);
      if (n != null && (max == null || n > max)) max = n;
    }
    return max;
  }

  Future<void> _loadRelatedTerms(String query) async {
    final suggestions = await _relatedTerms.suggest(query);
    // The user may have already started a new search by the time this
    // resolves — don't clobber it with stale suggestions.
    if (state.baseQuery != query) return;
    final fresh = suggestions
        .where(
          (t) =>
              !state.addedTerms.any((a) => a.toLowerCase() == t.toLowerCase()),
        )
        .toList();
    state = state.copyWith(relatedTerms: fresh);
  }

  /// Adds [term] to the query and re-runs the search immediately.
  Future<void> addRelatedTerm(String term) async {
    state = state.copyWith(
      addedTerms: [...state.addedTerms, term],
      relatedTerms: state.relatedTerms.where((t) => t != term).toList(),
    );
    await _rerunWithAddedTerms();
  }

  /// Removes a previously-added term and re-runs the search.
  Future<void> removeAddedTerm(String term) async {
    state = state.copyWith(
      addedTerms: state.addedTerms.where((t) => t != term).toList(),
    );
    await _rerunWithAddedTerms();
  }

  Future<void> _rerunWithAddedTerms({int topK = 10}) async {
    final composed = state.addedTerms.isEmpty
        ? state.baseQuery
        : '${state.baseQuery} ${state.addedTerms.join(' ')}';
    state = state.copyWith(state: const SearchLoading());
    try {
      final hasFilters =
          state.parsedLocation != null || state.parsedMinYears != null;
      final poolSize = hasFilters ? topK * 3 : topK;
      final results = await _runSearch(composed, poolSize);
      final wrapped = await _wrap(results);
      final filtered = _applyParsedFilters(
        wrapped,
        location: state.parsedLocation,
        minYears: state.parsedMinYears,
      );
      final finalResults = filtered.matched.take(topK).toList();
      state = state.copyWith(
        state: SearchSuccess(finalResults),
        resultCount: finalResults.length,
        filtersApplied: filtered.applied,
      );
    } catch (e) {
      state = state.copyWith(state: SearchError(_message(e)));
    }
  }

  /// [query] should always be the user's original text — pass [state.baseQuery]
  /// on repeat calls (e.g. from [recordFeedback]) rather than a previous
  /// reformulation, or the agent would keep refining its own output.
  Future<void> agenticSearch(
    String query, {
    String? feedback,
    int topK = 10,
  }) async {
    if (query.trim().isEmpty) return;
    try {
      state = state.copyWith(
        state: const SearchAgenticLoading('Performing initial search…'),
        baseQuery: query,
      );
      final initial = await _runSearch(query, topK);
      final topScore = initial.isEmpty ? 0.0 : initial.first.similarityScore;
      final needsReformulation =
          initial.isEmpty || topScore < 0.6 || (feedback?.isNotEmpty ?? false);

      if (!needsReformulation) {
        state = state.copyWith(state: SearchSuccess(await _wrap(initial)));
        return;
      }

      state = state.copyWith(
        state: const SearchAgenticLoading('Reformulating query from results…'),
      );
      final reformulated = await _agent.reformulateQuery(
        query,
        initial,
        userFeedback: feedback,
      );
      final usedOfflineHeuristic = !_llm.isNativeActive;

      state = state.copyWith(
        state: SearchAgenticLoading('Searching with: "$reformulated"'),
      );
      final finalResults = (await _runSearch(
        reformulated,
        topK,
      )).where((r) => r.similarityScore >= agenticMinMatchScore).toList();
      state = state.copyWith(
        state: SearchSuccess(
          await _wrap(finalResults),
          reformulatedQuery: reformulated,
          usedOfflineHeuristic: usedOfflineHeuristic,
        ),
      );
    } catch (e) {
      state = state.copyWith(state: SearchError(_message(e)));
    }
  }

  Future<void> recordFeedback(bool satisfied) async {
    final history = await _repo.getSearchHistory(limit: 1);
    if (history.isEmpty) return;
    final last = history.first..wasUserSatisfied = satisfied;
    await _repo.recordSearchQuery(last);
    if (!satisfied) {
      await agenticSearch(state.baseQuery);
    }
  }

  void clear() => state = const SearchModel();

  Future<List<SearchResult>> _runSearch(String query, int topK) async {
    final sw = Stopwatch()..start();
    final queryEmbedding = await _embedder.embedText(
      QueryNormalizer.normalize(query),
    );
    final candidates = await _repo.getAllEmbeddings();
    if (candidates.isEmpty) {
      throw StateError('No candidates indexed yet. Import resumes first.');
    }
    final results = await _engine.search(
      queryEmbedding,
      candidates,
      topK: topK,
    );
    sw.stop();

    state = state.copyWith(
      query: query,
      executionMs: sw.elapsedMilliseconds,
      resultCount: results.length,
      searchCount: state.searchCount + 1,
    );
    await _repo.recordSearchQuery(
      SearchQuery(
        queryText: query,
        executionTimeMs: sw.elapsedMilliseconds,
        resultCount: results.length,
        topScoreValue: results.isEmpty ? 0 : results.first.similarityScore,
      ),
    );
    return results;
  }

  Future<List<SearchResultUi>> _wrap(List<SearchResult> results) async {
    final out = <SearchResultUi>[];
    for (final r in results) {
      out.add(SearchResultUi(r, await _repo.getResume(r.resumeId)));
    }
    return out;
  }

  String _message(Object e) => e is StateError
      ? e.message
      : e.toString().replaceFirst('Exception: ', '');
}

final searchControllerProvider =
    StateNotifierProvider<SearchController, SearchModel>((ref) {
      ref.watch(libraryRevisionProvider);
      return SearchController(
        ref.watch(resumeRepositoryProvider),
        ref.watch(embeddingProviderProvider),
        ref.watch(vectorSearchEngineProvider),
        ref.watch(searchAgentProvider),
        ref.watch(llmProviderProvider),
        ref.watch(relatedTermsServiceProvider),
        ref.watch(spellingCorrectorProvider),
      );
    });
