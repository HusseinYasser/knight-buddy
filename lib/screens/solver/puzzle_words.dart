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
  return _several(p)
      ? 'There are ${p.userMoves} moves to find, one after the other.'
      : 'Find the best move.';
}

/// A line of several moves from the user's own game that wins something. A
/// library puzzle does not say how long it is.
bool _several(Puzzle p) => p.source == PuzzleSource.own && p.userMoves > 1;

/// The line above the board: who is to move, and what to find, after [found] of
/// the user's moves.
String puzzlePrompt(Puzzle p, {int found = 0}) {
  final side = p.side == Side.white ? 'White to move' : 'Black to move';
  final left = p.userMoves - found;
  final mate = p.mateIn == null ? null : p.mateIn! - found;
  final what = switch (mate) {
    null when _several(p) && found > 0 =>
      left == 1 ? '1 more move to find' : '$left more moves to find',
    null when _several(p) => 'find the best $left moves',
    null => 'find the best move',
    1 => 'find checkmate',
    _ => 'find checkmate in $mate',
  };
  return '$side: $what';
}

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
    title: game.labelOf(n),
    text:
        said ??
        (mover == puzzle.side ? 'Your move.' : "Your opponent's reply."),
    mover: mover,
  );
}
