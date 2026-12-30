import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:material_ui/material_ui.dart';

import '../look.dart';

/// Our board: white and sky blue squares. Coordinates are drawn inside the squares in
/// the opposite square colour.
final knightBuddyBoard = ChessboardColorScheme(
  lightSquare: look.boardLight,
  darkSquare: look.boardDark,
  background: SolidColorChessboardBackground(
    lightSquare: look.boardLight,
    darkSquare: look.boardDark,
  ),
  whiteCoordBackground: SolidColorChessboardBackground(
    lightSquare: look.boardLight,
    darkSquare: look.boardDark,
    coordinates: true,
  ),
  blackCoordBackground: SolidColorChessboardBackground(
    lightSquare: look.boardLight,
    darkSquare: look.boardDark,
    coordinates: true,
    orientation: Side.black,
  ),
  lastMove: HighlightDetails(solidColor: look.lastMove),
  selected: HighlightDetails(solidColor: look.accent.withValues(alpha: 0.42)),
  validMoves: look.accentDeep.withValues(alpha: 0.38),
  validPremoves: const Color(0x40203085),
);

/// The engine's best move for the position on the board. Green: blue is lost
/// on the blue squares.
const bestMoveArrowColor = Color(0xE6008A3E);

/// What the engine preferred instead of the move that was just played.
const alternativeArrowColor = Color(0xE6F0641E);
