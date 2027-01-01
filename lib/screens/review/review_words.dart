import 'package:dartchess/dartchess.dart';

import '../../analysis/game_analysis_controller.dart';
import '../../analysis/move_review.dart';
import '../../coach/move_caption.dart';
import '../../engine/engine_session.dart';
import '../../models/parsed_game.dart';

/// What move [ply] does, in plain words, told to [you]. Works while the
/// analysis is still running (then it only says what the move does).
MoveCaption? captionFor(
  ParsedGame game,
  GameAnalysisController analysis, {
  required int ply,
  required Side you,
}) => MoveCaptioner(you: you).forPly(
  game: game,
  evals: analysis.evals,
  ply: ply,
  review: analysis.reviews[ply],
);

/// "Eval +0.34 • Best: e4 • depth 14" for a position, "Eval 1-0" after mate.
String engineSummary(PositionEval? e) {
  if (e == null) return 'Waiting for the engine...';
  final best = bestMoveSan(e);
  return 'Eval ${e.score.display}'
      '${best != null ? '  •  Best: $best' : ''}'
      '${e.depth > 0 ? '  •  depth ${e.depth}' : ''}';
}

/// The engine's best move for [e], in SAN.
String? bestMoveSan(PositionEval e) {
  final uci = e.bestMove;
  if (uci == null) return null;
  try {
    final pos = Chess.fromSetup(Setup.parseFen(e.fen));
    final move = Move.parse(uci);
    return move == null ? null : pos.makeSan(move).$2;
  } on Object {
    return null;
  }
}

/// The engine's preferred move in SAN, unless it is the move that was played.
String? bestSanIfDifferent(
  MoveReview review,
  PositionEval? eval,
  ParsedGame game,
) {
  final uci = review.bestMoveUci;
  if (uci == null ||
      eval == null ||
      uci == game.plies[review.ply - 1].move.uci) {
    return null;
  }
  return sanForUci(eval.fen, uci);
}
