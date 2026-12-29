import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../analysis/move_review.dart';
import '../models/parsed_game.dart';
import 'move_badge.dart';

/// The square a move's badge belongs to: where the moved piece landed. For
/// castling, that is the king's new square (the move itself is written as the
/// king taking its own rook).
Square landingSquare(PlyInfo ply) {
  final to = ply.move.to;
  if (ply.san.startsWith('O-O-O')) return Square.fromCoords(File.c, to.rank);
  if (ply.san.startsWith('O-O')) return Square.fromCoords(File.g, to.rank);
  return to;
}

/// Where the badge goes on a board of [board] pixels: centred on the top-right
/// corner of [square] as the board is shown, pushed back inside at the edges.
Rect badgeRect(Square square, Side orientation, double board) {
  final sq = board / 8;
  final size = sq * 0.42;
  final white = orientation == Side.white;
  final column = white ? square.file.value : 7 - square.file.value;
  final row = white ? 7 - square.rank.value : square.rank.value;
  double place(double centre) =>
      (centre - size / 2).clamp(0.0, board - size).toDouble();
  return Rect.fromLTWH(place((column + 1) * sq), place(row * sq), size, size);
}

/// The board with the verdict on the last move at the corner of its square.
/// The badge lets every touch through.
class BoardWithBadge extends StatelessWidget {
  const BoardWithBadge({
    super.key,
    required this.size,
    required this.orientation,
    required this.mark,
    required this.ply,
    required this.child,
  });

  final double size;
  final Side orientation;

  /// Null shows no badge (no verdict yet, or an opening move).
  final MoveMark? mark;
  final PlyInfo? ply;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mark = this.mark;
    final ply = this.ply;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        children: [
          child,
          if (mark != null && ply != null)
            Positioned.fromRect(
              rect: badgeRect(landingSquare(ply), orientation, size),
              child: IgnorePointer(
                child: MoveBadge(
                  mark,
                  key: const Key('board-badge'),
                  size: size / 8 * 0.42,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
