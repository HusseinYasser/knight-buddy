import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import 'board_frame.dart';
import 'board_theme.dart';
import 'motion.dart';
import 'piece_style.dart';

/// [last] as it looks on the board after it was played: castling is stored as
/// the king taking its own rook, but the king ends two squares away.
Move? _asSeen(Position after, Move? last) {
  if (last is! NormalMove || after.board.pieceAt(last.to) != null) return last;
  final king = after.board.kingOf(after.turn.opposite);
  return king == null ? last : NormalMove(from: last.from, to: king);
}

/// Where the piece of [move] goes in [before]: for castling, the king's square
/// and not the rook's.
Square destinationOf(Position before, NormalMove move) {
  final after = before.play(move);
  return (_asSeen(after, move)! as NormalMove).to;
}

/// What the board shows for [position]. [player] can move its pieces when it is
/// their turn; with null nobody can.
GameData boardData(Position position, {Move? last, required Side? player}) =>
    GameData(
      fen: position.fen,
      playerSide: switch (player) {
        null => PlayerSide.none,
        Side.white => PlayerSide.white,
        Side.black => PlayerSide.black,
      },
      sideToMove: position.turn,
      validMoves: makeLegalMoves(position),
      lastMove: _asSeen(position, last),
      kingSquareInCheck: position.isCheck
          ? position.board.kingOf(position.turn)
          : null,
    );

/// The board of every screen that has one to play on, in its frame and with
/// the piece set the user chose.
class PlayBoard extends StatelessWidget {
  const PlayBoard({
    super.key,
    required this.size,
    required this.controller,
    required this.orientation,
    required this.onMove,
    this.shapes = const {},
    this.animation = const Duration(milliseconds: 250),
    this.around,
  });

  /// The width and height, with the frame.
  final double size;
  final ChessboardController controller;
  final Side orientation;
  final void Function(Move move, {bool? viaDragAndDrop}) onMove;
  final Set<Shape> shapes;

  /// How long a piece takes to its square (not at all with reduced motion).
  final Duration animation;

  /// Puts something over the board, inside the frame. It is given the board and
  /// its size there.
  final Widget Function(double size, Widget board)? around;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: pieceSetNotifier,
    builder: (context, _) => SizedBox(
      width: size,
      height: size,
      child: BoardFrame(
        size: size,
        builder: (inner) {
          final board = Chessboard(
            size: inner,
            controller: controller,
            orientation: orientation,
            onMove: onMove,
            shapes: shapes,
            settings: ChessboardSettings(
              colorScheme: knightBuddyBoard,
              pieceAssets: pieceSetNotifier.value.assets,
              // a-h and 1-8 inside the squares; they follow the orientation.
              enableCoordinates: true,
              enablePremoves: false,
              animationDuration: motionReduced(context)
                  ? Duration.zero
                  : animation,
            ),
          );
          return around?.call(inner, board) ?? board;
        },
      ),
    ),
  );
}
