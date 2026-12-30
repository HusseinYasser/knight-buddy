import 'package:dartchess/dartchess.dart';

import '../analysis/move_review.dart';
import '../analysis/special_moves.dart';
import '../engine/engine_session.dart';
import '../engine/score.dart';
import '../models/parsed_game.dart';

/// Everything the coach needs to explain ONE reviewed move. Plain data, so it
/// can be built from a finished analysis and cached or logged easily.
class CoachRequest {
  const CoachRequest({
    required this.ply,
    required this.mover,
    required this.playedSan,
    required this.playedUci,
    required this.quality,
    required this.isMiss,
    this.special,
    required this.winLoss,
    required this.bestWinChance,
    required this.playedWinChance,
    required this.fenBefore,
    required this.fenAfter,
    required this.scoreBefore,
    required this.scoreAfter,
    this.bestMoveUci,
    this.bestMoveSan,
  });

  /// 1-based half-move number.
  final int ply;
  final Side mover;

  final String playedSan;
  final String playedUci;
  final MoveQuality quality;
  final bool isMiss;

  /// Why the move is great or brilliant; null for all others.
  final SpecialMove? special;

  /// Winning chances lost versus the best move, in [0, 1].
  final double winLoss;

  /// The mover's winning chances with the best move / with the move played.
  final double bestWinChance;
  final double playedWinChance;

  final String fenBefore;
  final String fenAfter;

  /// Engine scores from White's point of view: the position before the move
  /// (i.e. with best play) and the position after the move that was played.
  final Score scoreBefore;
  final Score scoreAfter;

  /// The engine's preferred move, null if the game was already over.
  final String? bestMoveUci;
  final String? bestMoveSan;

  bool get playedBest => bestMoveUci == null || bestMoveUci == playedUci;

  /// Builds the request for the move at [ply] from a finished analysis.
  /// Returns null while the positions around that move aren't analyzed yet.
  ///
  /// [review] defaults to [reviewMove]; pass the already computed one to avoid
  /// repeating it.
  static CoachRequest? fromAnalysis({
    required ParsedGame game,
    required List<PositionEval?> evals,
    required int ply,
    MoveReview? review,
  }) {
    if (ply < 1 || ply > game.plies.length) return null;
    final before = evals[ply - 1];
    final after = evals[ply];
    if (before == null || after == null) return null;
    final r = review ?? reviewMove(ply: ply, game: game, evals: evals);
    if (r == null) return null;

    final played = game.plies[ply - 1];
    final fenBefore = ply == 1 ? game.startFen : game.plies[ply - 2].fenAfter;

    final bestUci = r.bestMoveUci;
    final bestSan = bestUci == null ? null : sanForUci(fenBefore, bestUci);

    return CoachRequest(
      ply: ply,
      mover: r.mover,
      playedSan: played.san,
      playedUci: played.move.uci,
      quality: r.quality,
      isMiss: r.isMiss,
      special: r.special,
      winLoss: r.winLoss,
      bestWinChance: r.bestWinChance,
      playedWinChance: r.playedWinChance,
      fenBefore: fenBefore,
      fenAfter: played.fenAfter,
      scoreBefore: before.score,
      scoreAfter: after.score,
      bestMoveUci: bestUci,
      bestMoveSan: bestSan,
    );
  }
}
