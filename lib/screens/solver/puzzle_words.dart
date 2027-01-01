import 'package:dartchess/dartchess.dart';

import '../../coach/mistake_reason.dart' show LineOutcome;
import '../../coach/move_caption.dart';
import '../../coach/san_line.dart';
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

/// What [line] from [fen] wins ([wins]), with the user's moves it takes: "Qxd8+
/// and then Nxe5 wins a pawn." Simply taking back at the end is not named.
String winningMoves(String fen, List<String> line, LineOutcome wins) {
  final sans = uciLineToSan(fen, line, maxPlies: wins.plies);
  // Squares are the third and fourth letter of a UCI move.
  String to(int i) => line[i].substring(2, 4);
  var end = sans.length.isEven ? sans.length - 2 : sans.length - 1;
  while (end >= 2 && to(end) == to(end - 1) && sans[end - 1].contains('x')) {
    end -= 2;
  }
  final yours = [for (var i = 0; i <= end; i += 2) sans[i]];
  final what = wins.what(atOnce: wins.plies == 1);
  if (yours.length < 2) return '${yours.firstOrNull ?? 'This'} wins $what.';
  final last = yours.removeLast();
  return '${yours.join(', ')} and then $last wins $what.';
}

/// What the coach says when the user solved the puzzle with [san], a move that
/// is about as good as the engine's [pick]. [fen] is the position it was played
/// in and [uci] the same move.
String anotherGoodMove({
  required String fen,
  required String uci,
  required String san,
  required String pick,
  required Side you,
}) {
  final why = MoveCaptioner(you: you)
      .purposeOnly(fenBefore: fen, uci: uci, mover: you)
      ?.text;
  return [
    'Nice, $san is a good move too.',
    ?why,
    'The engine\'s pick was $pick.',
  ].join(' ');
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
