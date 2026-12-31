import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';

import '../../analysis/move_review.dart';
import '../../engine/engine_session.dart';
import '../../widgets/board_theme.dart';

/// The engine's suggestion for the position on the board, as an arrow.
Set<Shape> bestMoveArrow(PositionEval? eval) {
  final uci = eval?.bestMove;
  if (uci == null) return const {};
  final move = Move.parse(uci);
  if (move is! NormalMove) return const {};
  return {Arrow(color: bestMoveArrowColor, orig: move.from, dest: move.to)};
}

/// When the move just played was a slip, a blue arrow for what the engine
/// preferred instead. (Drawn on the board after the move: the squares still
/// make sense even though the position has changed.)
Set<Shape> alternativeArrow(MoveReview? review) {
  final uci = review?.bestMoveUci;
  if (review == null || uci == null || review.isGoodMove || review.isBook) {
    return const {};
  }
  final move = Move.parse(uci);
  if (move is! NormalMove) return const {};
  return {Arrow(color: alternativeArrowColor, orig: move.from, dest: move.to)};
}
