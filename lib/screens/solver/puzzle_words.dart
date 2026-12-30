import 'package:dartchess/dartchess.dart';

import '../../coach/move_caption.dart';
import '../../models/parsed_game.dart';
import '../../puzzles/puzzle.dart';

/// What the coach asks for at the start of puzzle [p].
String puzzleTask(Puzzle p) {
  if (p.mateIn != null) {
    return p.mateIn == 1
        ? 'Find the checkmate.'
        : 'Find the way to checkmate in ${p.mateIn}.';
  }
  return 'Find the best move.';
}

/// The line above the board: who is to move, and what to find.
String puzzlePrompt(Puzzle p) {
  final side = p.side == Side.white ? 'White to move' : 'Black to move';
  final what = p.mateIn == null
      ? 'find the best move'
      : (p.mateIn == 1 ? 'find checkmate' : 'find checkmate in ${p.mateIn}');
  return '$side: $what';
}

/// Move [n] of [game], as in "12. Nf3".
String stepLabel(ParsedGame game, int n) =>
    '${game.moveNumberOf(n)}${game.moverOf(n) == Side.white ? '.' : '...'} '
    '${game.plies[n - 1].san}';

/// What the coach says about step [n] of the puzzle's moves, while looking back
/// ([playing]: the puzzle is not over yet).
({String title, String text, Side mover}) aboutPuzzleStep(
  int n, {
  required ParsedGame game,
  required Puzzle puzzle,
  required bool playing,
}) {
  if (playing) {
    return (
      title: 'Looking back',
      text: 'Go forward to the latest move to play on.',
      mover: puzzle.side,
    );
  }
  if (n == 0) {
    return (
      title: 'The start',
      text: 'This is the position you had to solve.',
      mover: puzzle.side,
    );
  }
  final mover = game.moverOf(n);
  final said = MoveCaptioner(you: puzzle.side)
      .purposeOnly(
        fenBefore: game.fenBefore(n),
        uci: game.plies[n - 1].move.uci,
        mover: mover,
      )
      ?.text;
  return (
    title: stepLabel(game, n),
    text:
        said ??
        (mover == puzzle.side ? 'Your move.' : "Your opponent's reply."),
    mover: mover,
  );
}
