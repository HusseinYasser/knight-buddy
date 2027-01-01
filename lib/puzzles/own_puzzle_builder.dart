import 'package:dartchess/dartchess.dart';

import '../coach/mistake_reason.dart' show LineOutcome;
import '../coach/san_line.dart' show parseUciMove;
import '../learning/game_profile.dart';
import '../learning/mistake_tag.dart';
import 'puzzle.dart';

/// Why a flagged move did or did not become a puzzle.
enum PuzzleVerdict {
  accepted,

  /// Only an inaccuracy: not a puzzle.
  notSerious,

  /// The best move was not clearly better than the one played.
  smallLoss,

  /// The engine's move is unknown, or is the move that was played.
  noBestMove,

  /// The stored position or move cannot be replayed.
  illegal,

  /// The user was already winning by a huge margin before the move.
  alreadyWinning,

  /// The user was already lost with the best move too.
  alreadyLost,

  /// Nothing on the board shows why the better move is better, so solving it
  /// would teach nothing.
  unexplained,
}

/// Tuning for [judgeMistake]. A puzzle must be one where the best move is
/// clearly better than the move played. (Other moves that are as good as the
/// best one are accepted by the engine check in the solver, see
/// `PuzzleJudge`, so "not that one" is always fair.)
abstract final class PuzzleRules {
  /// The least the move played cost, in centipawns.
  static const minLossCp = 150;

  /// And the least it cost in winning chances. Higher than a mistake's limit
  /// (0.10): a mistake can be too slight to have one clear answer.
  static const minWinLoss = 0.15;

  /// Already this far ahead with best play: nothing to find.
  static const alreadyWinningCp = 800;

  /// Already this far behind with best play: nothing to save.
  static const alreadyLostCp = -200;

  /// The longest forced mate that is played out move by move.
  static const maxMateMoves = GameProfile.maxMissedMate;

  /// Which wins are played out move by move: more than a pawn (a rook for a
  /// knight counts), or a new queen. Winning one pawn teaches less.
  static bool isWorthPlayingOut(LineOutcome win) =>
      win.net >= 2 || win.newQueens > 0;
}

/// Decides whether [m] makes a good puzzle, and says why not if it does not.
///
/// A missed mate of at most [PuzzleRules.maxMateMoves] moves has a clear goal
/// (checkmate), so it counts however little the move played cost.
PuzzleVerdict judgeMistake(FlaggedMove m) {
  final mate = m.mateIn;
  final shortMate =
      mate != null &&
      mate <= PuzzleRules.maxMateMoves &&
      m.tags.contains(MistakeTag.missedMate);
  if (!m.serious && !shortMate) return PuzzleVerdict.notSerious;

  const decisive = {
    MistakeTag.missedMate,
    MistakeTag.allowedMate,
    MistakeTag.missedCapture,
  };
  final big =
      m.evalLossCp >= PuzzleRules.minLossCp || m.tags.any(decisive.contains);
  if (!shortMate && (!big || m.winLoss < PuzzleRules.minWinLoss)) {
    return PuzzleVerdict.smallLoss;
  }

  final best = m.bestUci;
  if (best == null || best == m.playedUci) return PuzzleVerdict.noBestMove;
  final Position pos;
  try {
    pos = Chess.fromSetup(Setup.parseFen(m.fenBefore));
  } on Object {
    return PuzzleVerdict.illegal;
  }
  if (pos.turn != m.color || parseUciMove(pos, best) == null) {
    return PuzzleVerdict.illegal;
  }

  final before = m.evalBeforeCp;
  if (before != null) {
    if (m.mateIn == null && before > PuzzleRules.alreadyWinningCp) {
      return PuzzleVerdict.alreadyWinning;
    }
    if (before < PuzzleRules.alreadyLostCp) return PuzzleVerdict.alreadyLost;
  }
  if (!shortMate && m.explained == false) return PuzzleVerdict.unexplained;
  return PuzzleVerdict.accepted;
}

/// The puzzle for [m], or null when it is not a good one (see [judgeMistake]).
/// [opponent] and [pgn] describe the game it came from.
Puzzle? puzzleFromMistake(FlaggedMove m, {String? opponent, String? pgn}) {
  if (judgeMistake(m) != PuzzleVerdict.accepted) return null;
  final solution = _solutionFor(m);
  // "Mate in N" is only promised when the whole mating line is the solution.
  final mate = m.mateIn;
  final wholeMate = mate != null && solution.length == 2 * mate - 1;
  return Puzzle(
    id: '${m.gameId}#${m.ply}',
    fen: m.fenBefore,
    solution: solution,
    source: PuzzleSource.own,
    tags: m.tags,
    mateIn: wholeMate ? mate : null,
    bestCp: m.evalBeforeCp,
    gameId: m.gameId,
    ply: m.ply,
    opponent: opponent,
    pgn: pgn,
    playedUci: m.playedUci,
    quality: m.quality,
    isMiss: m.isMiss,
    playedAt: m.timestamp,
    mistake: m,
  );
}

/// Every puzzle in [games], the newest game first.
List<Puzzle> ownPuzzles(Iterable<GameProfile> games) {
  final sorted = [...games]..sort((a, b) => b.playedAt.compareTo(a.playedAt));
  return [
    for (final g in sorted)
      for (final m in [...g.flagged, ...g.missedMates])
        ?puzzleFromMistake(m, opponent: g.opponent, pgn: g.pgn),
  ];
}

/// The engine's move, extended when the line has a clear end: a forced mate of
/// at most [PuzzleRules.maxMateMoves] moves that replays legally and ends in
/// checkmate, or pieces won or a pawn promoted for good (see [_winningLine]).
/// Anything else is a single move: without such an end the alternatives are
/// too often just as good for "not that one" to be fair.
List<String> _solutionFor(FlaggedMove m) {
  final best = m.bestUci!;
  final mate = m.mateIn;
  if (mate == null) return _winningLine(m);
  if (mate > PuzzleRules.maxMateMoves ||
      m.pv.length < 2 * mate - 1 ||
      m.pv.first != best) {
    return [best];
  }
  final line = m.pv.take(2 * mate - 1).toList();
  try {
    Position pos = Chess.fromSetup(Setup.parseFen(m.fenBefore));
    for (final text in line) {
      final move = parseUciMove(pos, text);
      if (move == null) return [best];
      pos = pos.play(move);
    }
    return pos.isCheckmate ? line : [best];
  } on Object {
    return [best];
  }
}

/// The engine's line up to the user's last move that is needed to win
/// something, at most three of theirs (see [MistakeReason.followUp]). When the
/// win is only safe after one more reply, that reply is shown, not asked for.
///
/// Not every win is played out (see [PuzzleRules.isWorthPlayingOut]). Taking
/// back at the end is shown too: there is nothing to find. The user's later
/// moves must all take, check or promote, because a quiet move in the middle is
/// one of many that would do.
List<String> _winningLine(FlaggedMove m) =>
    _winningLines[m] ??= _findWinningLine(m);

/// Worked out once for each mistake: the screens ask for every puzzle again
/// whenever they are drawn.
final _winningLines = Expando<List<String>>();

List<String> _findWinningLine(FlaggedMove m) {
  final best = m.bestUci!;
  final reason = m.reason;
  final win = reason?.wins;
  if (win == null || m.pv.firstOrNull != best) return [best];
  if (!PuzzleRules.isWorthPlayingOut(win)) return [best];

  final line = <({String uci, bool takes, bool forces, Square to})>[];
  Position pos = Chess.fromSetup(Setup.parseFen(m.fenBefore));
  for (final uci in [best, ...reason!.followUp]) {
    final move = parseUciMove(pos, uci);
    if (move is! NormalMove) return [best];
    final pieces = pos.board.occupied.size;
    pos = pos.play(move);
    final takes = pos.board.occupied.size < pieces;
    line.add((
      uci: uci,
      takes: takes,
      forces: takes || pos.isCheck || move.promotion != null,
      to: move.to,
    ));
  }
  // The opponent's last reply only settles the win.
  if (line.length.isEven) line.removeLast();
  bool takesBack(int i) =>
      line[i].takes &&
      line[i - 1].takes &&
      line[i].to == line[i - 1].to &&
      line[i].uci.length == 4;
  while (line.length > 1 && takesBack(line.length - 1)) {
    line.length -= 2;
  }
  for (var i = 2; i < line.length; i += 2) {
    if (!line[i].forces) return [best];
  }
  return [for (final m in line) m.uci];
}
