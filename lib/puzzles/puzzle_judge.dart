import 'dart:async';

import 'package:dartchess/dartchess.dart';

import '../analysis/move_review.dart' show ReviewThresholds;
import '../engine/engine_session.dart';
import '../engine/score.dart';
import '../engine/uci_engine.dart';
import 'puzzle.dart';

/// What a [PuzzleJudge] says about a move that is not the solution.
enum JudgeAnswer {
  /// About as good as the solution.
  good,

  /// A decent move, but not as good as the solution.
  close,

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
///
/// A quick search can be a little wrong, and "not that one" about a good move
/// teaches something wrong. So a move that misses by less than [doubt] gets a
/// deeper look ([depthInDoubt]) before it is refused.
class EnginePuzzleJudge implements PuzzleJudge {
  EnginePuzzleJudge({
    required this.startEngine,
    this.depth = 14,
    this.depthInDoubt = 17,
    this.tolerance = 0.05,
    this.doubt = 0.12,
    this.limit = const Duration(seconds: 10),
  });

  final Future<UciEngine> Function() startEngine;
  final int depth;
  final int depthInDoubt;

  /// How much winning chance the move may give up against the best move.
  final double tolerance;
  final double doubt;

  /// The longest a player waits for an answer. After that nobody knows.
  final Duration limit;

  Future<EngineSession>? _session;
  bool _disposed = false;

  @override
  Future<JudgeAnswer> judge(Puzzle puzzle, Position before, Move played) async {
    if (_disposed) return JudgeAnswer.unknown;
    // The move that went wrong in the game is never "also good".
    if (puzzle.isMoveFromGame(before, played)) return JudgeAnswer.wrong;

    final clock = Stopwatch()..start();
    Duration left() {
      final rest = limit - clock.elapsed;
      return rest.isNegative ? Duration.zero : rest;
    }

    final EngineSession session;
    try {
      session = await (_session ??= startEngine().then(
        (engine) => EngineSession.start(engine),
      )).timeout(left());
    } on TimeoutException {
      // Still starting, or another screen has the engine: maybe next time.
      return JudgeAnswer.unknown;
    } on Object {
      unawaited(release());
      return JudgeAnswer.unknown;
    }

    try {
      if (_disposed) return JudgeAnswer.unknown;
      final mover = before.turn;
      final after = before.play(played);
      Future<Score> look(Position pos, int depth) async =>
          (await session.evaluate(
            pos.fen,
            depth: depth,
            timeout: left(),
          )).score;

      final score = await look(after, depth);
      final mustMate = puzzle.mateIn != null || (puzzle.bestCp ?? 0) >= 1000;
      final chance = _chance(score, mover);
      if (mustMate) {
        return _mates(score, mover)
            ? JudgeAnswer.good
            : _refuse(1 - chance, chance);
      }

      // The stored score is for the start. Further on the engine sees more, so
      // both moves are measured from the position they are played in.
      final first =
          before.fen == Chess.fromSetup(Setup.parseFen(puzzle.fen)).fen;
      final stored = first ? puzzle.bestCp : null;
      final best = stored != null
          ? Score.cp(mover == Side.white ? stored : -stored)
          : await look(before, depth);
      final loss = _chance(best, mover) - chance;
      if (loss <= tolerance) return JudgeAnswer.good;
      if (loss > doubt) return _refuse(loss, chance);
      final bestDeeper = _chance(await look(before, depthInDoubt), mover);
      final deeper = _chance(await look(after, depthInDoubt), mover);
      return bestDeeper - deeper <= tolerance
          ? JudgeAnswer.good
          : _refuse(bestDeeper - deeper, deeper);
    } on Object {
      // Let go of the broken engine, so the next question starts a new one.
      unawaited(release());
      return JudgeAnswer.unknown;
    }
  }

  /// [side]'s winning chances. A forced mate counts as ten pawns, as in the
  /// profile: a move that wins a queen instead is still a good one.
  static double _chance(Score score, Side side) {
    final limit = const Score.cp(1000).winProbabilityFor(Side.white);
    return score.winProbabilityFor(side).clamp(1 - limit, limit);
  }

  /// For a move that is not good enough: it loses [loss] and leaves [chance].
  /// One that is no blunder and keeps the player at least level is decent.
  static JudgeAnswer _refuse(double loss, double chance) =>
      loss < ReviewThresholds.blunder && chance >= 0.5
      ? JudgeAnswer.close
      : JudgeAnswer.wrong;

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
