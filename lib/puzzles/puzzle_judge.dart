import 'package:dartchess/dartchess.dart';

import '../engine/engine_session.dart';
import '../engine/score.dart';
import '../engine/uci_engine.dart';
import 'puzzle.dart';

/// What a [PuzzleJudge] says about a move that is not the solution.
enum JudgeAnswer {
  /// About as good as the solution.
  good,

  /// Clearly worse.
  wrong,

  /// The engine failed, so nobody knows. Never held against the player.
  unknown,
}

/// Decides whether a move other than the solution is still a good answer.
///
/// The profile only keeps the engine's first choice, so a different move
/// can be just as good (for example another way to defend a pawn). Saying
/// "not that one" to such a move would teach something wrong, so the solver
/// asks a judge before it does.
abstract class PuzzleJudge {
  /// Whether [played], from the puzzle's position (or the position [before] it
  /// on the way through a longer line), is about as good as the solution.
  Future<JudgeAnswer> judge(Puzzle puzzle, Position before, Move played);

  Future<void> dispose();
}

/// Accepts nothing but the solution. Used when there is no engine.
class StrictJudge implements PuzzleJudge {
  const StrictJudge();

  @override
  Future<JudgeAnswer> judge(
    Puzzle puzzle,
    Position before,
    Move played,
  ) async => JudgeAnswer.wrong;

  @override
  Future<void> dispose() async {}
}

/// Asks the engine. The move is accepted when the position after it is worth
/// within [tolerance] winning chances of the best move's position, and, when
/// the best move is a forced mate, only if it keeps a forced mate too.
class EnginePuzzleJudge implements PuzzleJudge {
  EnginePuzzleJudge({
    required this.startEngine,
    this.depth = 14,
    this.tolerance = 0.05,
  });

  final Future<UciEngine> Function() startEngine;
  final int depth;

  /// How much winning chance the move may give up against the best move.
  final double tolerance;

  Future<EngineSession>? _session;
  bool _disposed = false;

  @override
  Future<JudgeAnswer> judge(Puzzle puzzle, Position before, Move played) async {
    if (_disposed) return JudgeAnswer.unknown;
    // The move that went wrong in the game is never "also good". Later in the
    // line the same squares are another move.
    final first = before.fen == Chess.fromSetup(Setup.parseFen(puzzle.fen)).fen;
    if (first && puzzle.playedUci == played.uci) {
      return JudgeAnswer.wrong;
    }
    try {
      final session = await (_session ??= startEngine().then(
        (engine) => EngineSession.start(engine),
      ));
      if (_disposed) return JudgeAnswer.unknown;
      final mover = before.turn;
      final after = before.play(played);
      final reply = await session.evaluate(after.fen, depth: depth);

      final mustMate = puzzle.mateIn != null || (puzzle.bestCp ?? 0) >= 1000;
      final score = reply.score;
      if (mustMate) return _answer(_mates(score, mover));

      // The stored score is for the start. Further on the engine sees more, so
      // both moves are measured from the position they are played in.
      final stored = first ? puzzle.bestCp : null;
      final bestWin = stored != null
          ? Score.cp(mover == Side.white ? stored : -stored)
                .winProbabilityFor(mover)
          : (await session.evaluate(
              before.fen,
              depth: depth,
            )).score.winProbabilityFor(mover);
      return _answer(score.winProbabilityFor(mover) >= bestWin - tolerance);
    } on Object {
      // Let go of the broken engine, so the next question starts a new one.
      await release();
      return JudgeAnswer.unknown;
    }
  }

  static JudgeAnswer _answer(bool good) =>
      good ? JudgeAnswer.good : JudgeAnswer.wrong;

  /// Gives the engine back (another screen needs it: the app has only one).
  /// The next question starts it again.
  Future<void> release() async {
    final session = _session;
    _session = null;
    if (session == null) return;
    try {
      await (await session).dispose();
    } on Object {
      // Already gone.
    }
  }

  static bool _mates(Score score, Side mover) {
    if (score.mate == null) return false;
    final whiteMates = score.mate == 0
        ? score.winner == Side.white
        : score.mate! > 0;
    return whiteMates == (mover == Side.white);
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await release();
  }
}
