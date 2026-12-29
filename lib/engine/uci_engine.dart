/// A running UCI chess engine: lines in, lines out.
abstract class UciEngine {
  /// Every line the engine prints (without the trailing newline).
  Stream<String> get output;

  /// Sends one UCI command, e.g. `go depth 12`.
  void send(String command);

  /// Shuts the engine down. Safe to call more than once.
  Future<void> dispose();
}

/// The engine could not be started or stopped responding.
class EngineException implements Exception {
  const EngineException(this.message);
  final String message;

  @override
  String toString() => message;
}
