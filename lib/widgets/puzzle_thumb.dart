import 'package:chessground/chessground.dart';
import 'package:material_ui/material_ui.dart';

import '../puzzles/puzzle.dart';
import 'board_theme.dart';
import 'piece_style.dart';

/// A small picture of a puzzle's position, seen from the side that moves.
class PuzzleThumb extends StatelessWidget {
  const PuzzleThumb({super.key, required this.puzzle, this.size = 64});

  final Puzzle puzzle;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: ListenableBuilder(
      listenable: pieceSetNotifier,
      builder: (context, _) => StaticChessboard(
        size: size,
        orientation: puzzle.side,
        fen: puzzle.fen,
        settings: StaticChessboardSettings(
          colorScheme: knightBuddyBoard,
          pieceAssets: pieceSetNotifier.value.assets,
          enableCoordinates: false,
        ),
      ),
    ),
  );
}
