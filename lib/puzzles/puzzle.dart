import 'package:dartchess/dartchess.dart';

import '../analysis/move_review.dart';
import '../coach/san_line.dart' show parseUciMove;
import '../engine/score.dart';
import '../learning/game_profile.dart' show FlaggedMove;
import '../learning/mistake_tag.dart';

/// Where a puzzle comes from.
enum PuzzleSource {
  /// A position from one of the user's own games, where they went wrong.
  own,

  /// A themed puzzle from the bundled library.
  library,
}

/// One position to solve: the side to move (always the user) has to find
/// [solution].
///
/// [solution] alternates the user's move and the opponent's reply, so
/// `solution[0]` is the user's first move, `solution[1]` the reply that is
/// played for them, `solution[2]` the user's next move, and so on. It always
/// has an odd length. Moves are UCI text.
class Puzzle {
  const Puzzle({
    required this.id,
    required this.fen,
    required this.solution,
    required this.source,
    this.tags = const [],
    this.themes = const [],
    this.rating,
    this.mateIn,
    this.bestCp,
    this.gameId,
    this.ply,
    this.opponent,
    this.pgn,
    this.playedUci,
    this.quality,
    this.isMiss = false,
    this.playedAt,
    this.mistake,
  });

  /// Stable across launches, so progress can be kept against it.
  final String id;

  /// The position to solve. The side to move is the user.
  final String fen;
  final List<String> solution;
  final PuzzleSource source;

  /// The patterns behind the original mistake (own puzzles).
  final List<MistakeTag> tags;

  /// Theme names (library puzzles).
  final List<String> themes;
  final int? rating;

  /// Set when the solution is a forced mate: in how many moves.
  final int? mateIn;

  /// How the position stands with best play, in centipawns from the side to
  /// move (a mate counts as 1000). Null when unknown.
  final int? bestCp;

  // --- The user's own game, for own puzzles. ---

  final String? gameId;

  /// 1-based half-move number of the mistake in that game.
  final int? ply;
  final String? opponent;

  /// The game as PGN, so it can be opened at the mistake. Null when it was not
  /// kept.
  final String? pgn;

  /// What the user played instead, and how it was judged.
  final String? playedUci;
  final MoveQuality? quality;
  final bool isMiss;

  /// When that game was played (milliseconds since the epoch).
  final int? playedAt;

  /// The move this puzzle was made from, to explain it afterwards.
  final FlaggedMove? mistake;

  /// The side the user plays in the puzzle.
  Side get side {
    final turn = fen.split(' ').elementAtOrNull(1);
    return turn == 'b' ? Side.black : Side.white;
  }

  /// How many moves the user has to find.
  int get userMoves => (solution.length + 1) ~/ 2;

  /// What the user played in the game, in SAN, or null if unknown.
  String? get playedSan =>
      playedUci == null ? null : sanForUci(fen, playedUci!);

  /// Whether [move] in [position] is the move that was played in the game. True
  /// for the puzzle's own position only, and for castling however it is given.
  bool isMoveFromGame(Position position, Move move) {
    final played = playedUci;
    if (played == null) return false;
    if (position.fen != Chess.fromSetup(Setup.parseFen(fen)).fen) return false;
    final here = move is NormalMove ? position.normalizeMove(move) : move;
    return here == parseUciMove(position, played);
  }

  /// A miss that left the user clearly worse is called the error it is, as in
  /// the game review (see [MoveReview.mark]).
  bool get _threwItAway {
    final m = mistake;
    final before = m?.evalBeforeCp;
    if (m == null || before == null) return false;
    final after = Score.cp(before).winProbabilityFor(Side.white) - m.winLoss;
    return after < ReviewThresholds.stillInTheGame;
  }

  /// What went wrong in the game, for the "From your game" line.
  String? get verdict {
    if (isMiss && !_threwItAway) return 'miss';
    return switch (quality) {
      MoveQuality.blunder => 'blunder',
      MoveQuality.mistake => 'mistake',
      MoveQuality.inaccuracy => 'inaccuracy',
      // The move was fine, but there was a mate.
      _ when tags.contains(MistakeTag.missedMate) => 'missed checkmate',
      _ => null,
    };
  }

  /// A copy with another position and/or solution (for tests and tools).
  Puzzle copyWith({String? fen, List<String>? solution}) => Puzzle(
    id: id,
    fen: fen ?? this.fen,
    solution: solution ?? this.solution,
    source: source,
    tags: tags,
    themes: themes,
    rating: rating,
    mateIn: mateIn,
    bestCp: bestCp,
    gameId: gameId,
    ply: ply,
    opponent: opponent,
    pgn: pgn,
    playedUci: playedUci,
    quality: quality,
    isMiss: isMiss,
    playedAt: playedAt,
    mistake: mistake,
  );

  @override
  bool operator ==(Object other) => other is Puzzle && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
