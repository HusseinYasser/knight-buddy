import 'coach_request.dart';

/// The coach's explanation of one move.
class CoachExplanation {
  const CoachExplanation(this.text, {this.fromCache = false});

  final String text;

  /// True when this came from a cache and no new request was made.
  final bool fromCache;

  CoachExplanation asCached() => CoachExplanation(text, fromCache: true);
}

/// The coach could not answer. [message] is safe to show to the user.
class CoachException implements Exception {
  const CoachException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Explains a reviewed move in plain words. Implementations: a fake for tests
/// and development, a cache decorator, and (later) a real LLM client.
abstract interface class CoachClient {
  /// Throws [CoachException] if no explanation could be produced.
  Future<CoachExplanation> explain(CoachRequest request);
}
