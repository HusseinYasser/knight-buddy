import 'package:dartchess/dartchess.dart';

import '../coach/san_line.dart' show parseUciMove;
import '../models/parsed_game.dart';
import 'puzzle.dart';

/// What happened when the user played a move in a puzzle.
enum PuzzleOutcome {
  /// The move is the one the puzzle asks for (or it checkmates). If the line
  /// goes on, the opponent's reply is waiting in [PuzzleRun.pendingReply].
  correct,

  /// The move is the one the puzzle asks for, and the puzzle is done.
  solved,

  /// Not the move the puzzle has in mind. It may still be as good (see
  /// `PuzzleJudge`); the position has not changed.
  unexpected,
}

/// One go at a [Puzzle]: the position so far and how far along the solution
/// the user is. No widgets and no engine, so it can be tested move by move.
class PuzzleRun {
  PuzzleRun(this.puzzle)
    : _position = Chess.fromSetup(Setup.parseFen(puzzle.fen));

  final Puzzle puzzle;
  Position _position;
  int _step = 0;
  Move? _pendingReply;
  bool _solved = false;
  final _line = <PlyInfo>[];

  /// The moves on the board so far, of both sides, from the puzzle's position.
  List<PlyInfo> get line => List.unmodifiable(_line);

  void _put(Move move) {
    final (after, san) = _position.makeSan(move);
    _position = after;
    _line.add(
      PlyInfo(san: san, move: move, fenAfter: after.fen, ply: _line.length + 1),
    );
  }

  /// Plays a move of the shown solution (see [revealSolution]) on the board.
  void follow(Move move) => _put(move);

  /// Wrong tries, hints and the shown solution: a solve with any of them is
  /// not "clean" and the puzzle comes back sooner.
  int wrongMoves = 0;
  int hintLevel = 0;
  bool hintUsed = false;
  bool solutionShown = false;

  Position get position => _position;
  bool get solved => _solved;
  bool get clean => wrongMoves == 0 && !hintUsed && !solutionShown;

  /// The user's turn to move.
  bool get userToMove => !_solved && _pendingReply == null;

  /// The opponent's reply that follows the user's last move, until it is
  /// played with [playReply].
  Move? get pendingReply => _pendingReply;

  /// The move the puzzle asks for now, or null when the puzzle is done.
  Move? get expectedMove => _solved || _step >= puzzle.solution.length
      ? null
      : parseUciMove(_position, puzzle.solution[_step]);

  /// Whether [move] is what the user played here in their game. Later in the
  /// line the same squares are another move.
  bool isMoveFromGame(Move move) =>
      _line.isEmpty && puzzle.isMoveFromGame(_position, move);

  /// How many of the user's moves have been found.
  int get foundMoves => _solved ? puzzle.userMoves : (_step + 1) ~/ 2;

  /// Checks [move] against the solution. A move that is right (or checkmates)
  /// is played on the board; anything else leaves the position as it was.
  PuzzleOutcome play(Move move) {
    if (!userToMove) return PuzzleOutcome.unexpected;
    final expected = expectedMove;
    final played = _normalized(move);
    if (played == null || !_position.isLegal(played)) {
      return PuzzleOutcome.unexpected;
    }
    final next = _position.play(played);
    final matches = expected != null && _sameMove(expected, played);
    if (!matches && !next.isCheckmate) {
      return PuzzleOutcome.unexpected;
    }

    _put(played);
    hintLevel = 0;
    final done = next.isCheckmate || _step + 1 >= puzzle.solution.length;
    if (done) {
      _solved = true;
      return PuzzleOutcome.solved;
    }
    _pendingReply = parseUciMove(next, puzzle.solution[_step + 1]);
    _step += 2;
    if (_pendingReply == null) {
      // A stored reply that cannot be played: the puzzle simply ends here.
      _solved = true;
      return PuzzleOutcome.solved;
    }
    return PuzzleOutcome.correct;
  }

  /// Plays the opponent's reply and hands the move back to the user.
  /// Returns the move that was played, or null if there was none waiting.
  Move? playReply() {
    final reply = _pendingReply;
    if (reply == null) return null;
    _pendingReply = null;
    _put(reply);
    return reply;
  }

  /// A move the engine judged as good as the solution: the puzzle ends here.
  /// Returns the position after the move, or null if it cannot be played.
  Position? acceptAlternative(Move move) {
    final played = _normalized(move);
    if (!userToMove || played == null || !_position.isLegal(played)) {
      return null;
    }
    _put(played);
    _solved = true;
    return _position;
  }

  /// The first hint for a move shows which piece to move; the second also where
  /// to. Returns the new level (1 or 2).
  int nextHint() {
    hintUsed = true;
    return hintLevel = hintLevel >= 2 ? 2 : hintLevel + 1;
  }

  /// Plays out the rest of the solution on a copy of the board and returns the
  /// moves, so the screen can show them. Marks the puzzle as not clean.
  List<Move> revealSolution() {
    solutionShown = true;
    final out = <Move>[];
    var pos = _position;
    // The reply that is already waiting has not been played on [_position].
    var i = _pendingReply != null ? _step - 1 : _step;
    while (i < puzzle.solution.length) {
      final move = parseUciMove(pos, puzzle.solution[i]);
      if (move == null) break;
      out.add(move);
      pos = pos.play(move);
      i++;
    }
    return out;
  }

  /// Castling can be given as king-takes-rook or as the king's two-square move;
  /// both are the same move once normalised.
  Move? _normalized(Move move) {
    if (move is NormalMove) return _position.normalizeMove(move);
    return move;
  }

  bool _sameMove(Move a, Move b) => a.uci == b.uci;
}
