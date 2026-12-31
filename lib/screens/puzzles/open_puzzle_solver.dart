import 'package:material_ui/material_ui.dart';

import '../../puzzles/puzzle.dart';
import '../puzzle_solver_screen.dart';

/// Opens the trainer on [puzzles].
Future<void> openPuzzleSolver(
  BuildContext context,
  List<Puzzle> puzzles, {
  String title = 'Your mistakes',
}) {
  if (puzzles.isEmpty) return Future.value();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PuzzleSolverScreen(puzzles: puzzles, title: title),
    ),
  );
}

/// How many puzzles a training session has.
const sessionSize = 10;
