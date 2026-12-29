import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

import '../analysis/move_review.dart';
import '../coach/chess_facts.dart' show pieceValue;
import '../coach/san_line.dart' show parseUciMove;
import '../engine/engine_session.dart';
import '../engine/score.dart';
import '../models/parsed_game.dart';

/// Where in the game a move was played.
enum GamePhase {
  opening('Opening', 'first 10 moves'),
  middlegame('Middlegame', 'most of the pieces still on'),
  endgame('Endgame', 'six pieces or fewer besides kings and pawns');

  const GamePhase(this.label, this.hint);
  final String label;
  final String hint;
}

/// The pattern behind a mistake.
///
/// Every tag is VERIFIED from the position (with dartchess) and the engine's
/// own verdict, never guessed: a move that matches no pattern is [other].
/// The text is descriptive on purpose ("what happened"), so it can never teach
/// a wrong lesson.
///
/// Not implemented, because they cannot be verified robustly from one position
/// and the engine's replies: pins, skewers, discovered attacks, overloaded
/// defenders, back-rank weaknesses (a missed back-rank mate is still caught as
/// [missedMate]), and "missed check" tactics.
enum MistakeTag {
  hangingPiece(
    'Hanging pieces',
    'A piece or pawn was left where it could be taken for free, or for '
        'something worth less.',
  ),
  blunderedQueen(
    'Lost the queen',
    'The queen was lost for much less than it is worth.',
  ),
  missedCapture(
    'Missed free pieces',
    'There was a piece to win, and a different move was played.',
  ),
  missedMate(
    'Missed checkmates',
    'The engine saw a forced checkmate and the move played let it go.',
  ),
  allowedMate(
    'Allowed checkmate',
    'The move played let the opponent force checkmate.',
  ),
  missedFork(
    'Missed forks',
    'A move attacking two pieces at once would have won material.',
  ),
  allowedFork(
    'Allowed forks',
    'The opponent could attack two of your pieces at once.',
  ),
  kingSafety(
    'Early king moves',
    'The king moved off its square and gave up the right to castle.',
  ),
  openingDevelopment('Early game', 'A weaker move in the first 10 moves.'),
  endgameSlip('Endgames', 'A weaker move with few pieces left on the board.'),
  other(
    'Other slips',
    'Weaker moves that do not fit one of the patterns above.',
  );

  const MistakeTag(this.label, this.explanation);

  final String label;
  final String explanation;

  static MistakeTag? byName(String name) {
    for (final t in values) {
      if (t.name == name) return t;
    }
    return null;
  }
}

/// Everything [tagMistake] needs about one move, as plain data.
class MoveContext {
  const MoveContext({
    required this.ply,
    required this.mover,
    required this.fenBefore,
    required this.playedUci,
    required this.quality,
    required this.isMiss,
    required this.scoreBefore,
    required this.scoreAfter,
    this.bestUci,
    this.replyUci,
  });

  /// 1-based half-move number of the move.
  final int ply;
  final Side mover;
  final String fenBefore;
  final String playedUci;
  final MoveQuality quality;
  final bool isMiss;

  /// Engine scores, White's point of view: before the move (best play) and
  /// after the move that was played.
  final Score scoreBefore;
  final Score scoreAfter;

  /// The engine's move in the position before.
  final String? bestUci;

  /// The engine's best reply to the move that was played.
  final String? replyUci;

  /// Builds the context for [ply] from a finished analysis. Null while the
  /// positions around the move are not analyzed yet.
  static MoveContext? fromAnalysis({
    required ParsedGame game,
    required List<PositionEval?> evals,
    required int ply,
    MoveReview? review,
  }) {
    if (ply < 1 || ply > game.plies.length) return null;
    final before = evals[ply - 1];
    final after = evals[ply];
    if (before == null || after == null) return null;
    final r = review ?? reviewMove(ply: ply, game: game, evals: evals);
    if (r == null) return null;
    return MoveContext(
      ply: ply,
      mover: r.mover,
      fenBefore: ply == 1 ? game.startFen : game.plies[ply - 2].fenAfter,
      playedUci: game.plies[ply - 1].move.uci,
      quality: r.quality,
      isMiss: r.isMiss,
      scoreBefore: before.score,
      scoreAfter: after.score,
      bestUci: before.bestMove,
      replyUci: after.bestMove,
    );
  }
}

/// The phase of the game for the move number [ply], judged from [board].
/// Like Lichess: six or fewer knights, bishops, rooks and queens is an
/// endgame; otherwise the first ten moves are the opening.
GamePhase gamePhase(Board board, int ply) {
  final pieces =
      board.knights.size +
      board.bishops.size +
      board.rooks.size +
      board.queens.size;
  if (pieces <= 6) return GamePhase.endgame;
  return ply <= 20 ? GamePhase.opening : GamePhase.middlegame;
}

/// Same, from a FEN. Falls back to the move number if the FEN is unreadable.
GamePhase gamePhaseOfFen(String fen, int ply) {
  try {
    return gamePhase(Setup.parseFen(fen).board, ply);
  } on Object {
    return ply <= 20 ? GamePhase.opening : GamePhase.middlegame;
  }
}

/// Winning chances lost by a move, as centipawns from the mover's side, with
/// forced mates counted as 1000. Never negative.
int centipawnLoss(Score before, Score after, Side mover) {
  int cp(Score s) {
    final int v;
    if (s.mate != null) {
      final whiteWins = s.mate == 0 ? s.winner == Side.white : s.mate! > 0;
      v = whiteWins ? 1000 : -1000;
    } else {
      v = s.cp!.clamp(-1000, 1000);
    }
    return mover == Side.white ? v : -v;
  }

  return math.max(0, cp(before) - cp(after));
}

/// The patterns behind [c]'s move, most telling first. Empty if the move was
/// not a mistake of any size (best, good). A flagged move that matches no
/// pattern gets its game phase (opening / endgame) or [MistakeTag.other].
///
/// Tactical tags need a mistake, blunder or miss; checkmate tags need only the
/// engine's mate scores; the early-game and endgame tags apply to any flagged
/// move that matched no pattern above.
List<MistakeTag> tagMistake(MoveContext c) {
  final flagged =
      c.isMiss ||
      c.quality == MoveQuality.inaccuracy ||
      c.quality == MoveQuality.mistake ||
      c.quality == MoveQuality.blunder;
  if (!flagged) return const [];
  if (c.bestUci != null && c.bestUci == c.playedUci) return const [];
  try {
    return _tag(c);
  } on Object {
    return const [MistakeTag.other];
  }
}

List<MistakeTag> _tag(MoveContext c) {
  final mover = c.mover;
  final opponent = mover.opposite;
  final before = Chess.fromSetup(Setup.parseFen(c.fenBefore));
  final played = parseUciMove(before, c.playedUci);
  if (played is! NormalMove) return const [MistakeTag.other];

  // Checkmate: the engine's own scores are the proof.
  final tags = <MistakeTag>[];
  if (mateInFor(c.scoreBefore, mover) != null &&
      mateInFor(c.scoreAfter, mover) == null) {
    tags.add(MistakeTag.missedMate);
  }
  if (mateInFor(c.scoreAfter, opponent) != null &&
      mateInFor(c.scoreBefore, opponent) == null) {
    tags.add(MistakeTag.allowedMate);
  }
  if (tags.isNotEmpty) return tags;

  final serious =
      c.isMiss ||
      c.quality == MoveQuality.mistake ||
      c.quality == MoveQuality.blunder;

  if (serious) {
    final after = before.play(played);
    final best = c.bestUci == null ? null : parseUciMove(before, c.bestUci!);
    final reply = c.replyUci == null ? null : parseUciMove(after, c.replyUci!);
    final gained = _capturedValue(before, played);

    // The engine's reply takes one of our pieces for profit.
    var replyCaptures = false;
    if (reply is NormalMove) {
      final target = after.board.pieceAt(reply.to);
      final capturer = after.board.pieceAt(reply.from);
      if (target != null && target.color == mover && capturer != null) {
        replyCaptures = true;
        final value = pieceValue(target.role);
        final defended = after.board.attacksTo(reply.to, mover).isNotEmpty;
        final profitable = !defended || pieceValue(capturer.role) < value;
        final net = value - gained;
        if (profitable && target.role == Role.queen && net >= 3) {
          tags.add(MistakeTag.blunderedQueen);
        } else if (profitable &&
            target.role != Role.queen &&
            target.role != Role.king &&
            net >= (value >= 3 ? 2 : 1)) {
          tags.add(MistakeTag.hangingPiece);
        }
      }
    }

    // A piece the engine wanted us to take, for free or for profit.
    var missedCapture = false;
    if (best is NormalMove) {
      final victim = before.board.pieceAt(best.to);
      final taker = before.board.pieceAt(best.from);
      if (victim != null &&
          victim.color == opponent &&
          victim.role != Role.king &&
          taker != null) {
        final value = pieceValue(victim.role);
        final defended = before.board.attacksTo(best.to, opponent).isNotEmpty;
        final wins = !defended || pieceValue(taker.role) < value;
        if (wins && value >= 3 && value > gained) {
          tags.add(MistakeTag.missedCapture);
          missedCapture = true;
        }
      }
    }

    if (!missedCapture &&
        best != null &&
        forkTargets(before, best).length >= 2) {
      tags.add(MistakeTag.missedFork);
    }
    if (reply is NormalMove &&
        !replyCaptures &&
        after.board.pieceAt(reply.to) == null &&
        forkTargets(after, reply).length >= 2) {
      tags.add(MistakeTag.allowedFork);
    }

    if (_losesCastlingByKingMove(before, played, best, c.ply)) {
      tags.add(MistakeTag.kingSafety);
    }
  }

  if (tags.isNotEmpty) return tags;
  return switch (gamePhase(before.board, c.ply)) {
    GamePhase.opening => const [MistakeTag.openingDevelopment],
    GamePhase.endgame => const [MistakeTag.endgameSlip],
    GamePhase.middlegame => const [MistakeTag.other],
  };
}

/// Moves until [side] gives checkmate by force, from [score], or null.
int? mateInFor(Score score, Side side) {
  final mate = score.mate;
  if (mate == null || mate == 0) return null;
  if (side == Side.white && mate > 0) return mate;
  if (side == Side.black && mate < 0) return -mate;
  return null;
}

/// Value of what [move] captures (0 if nothing; en passant is a pawn).
int _capturedValue(Position pos, NormalMove move) {
  final piece = pos.board.pieceAt(move.from);
  final target = pos.board.pieceAt(move.to);
  if (piece == null) return 0;
  if (target == null) {
    final enPassant = piece.role == Role.pawn && move.from.file != move.to.file;
    return enPassant ? 1 : 0;
  }
  if (target.color == piece.color) return 0; // castling
  return pieceValue(target.role);
}

/// True if [move] is a king move (not castling) that throws away every
/// castling right the mover still had, while the engine wanted something else,
/// before the middlegame is over (move 25).
bool _losesCastlingByKingMove(
  Position before,
  NormalMove move,
  Move? best,
  int ply,
) {
  final piece = before.board.pieceAt(move.from);
  if (piece == null || piece.role != Role.king || ply > 50) return false;
  final target = before.board.pieceAt(move.to);
  if (target != null && target.color == piece.color) return false; // castling
  final side = piece.color;
  final hadRight =
      before.castles.rookOf(side, CastlingSide.king) != null ||
      before.castles.rookOf(side, CastlingSide.queen) != null;
  if (!hadRight) return false;
  if (best is NormalMove &&
      before.board.pieceAt(best.from)?.role == Role.king) {
    return false;
  }
  return true;
}

/// The enemy pieces [move] attacks at once when it forks them: at least a
/// piece worth winning (undefended, or worth more than the attacker) or the
/// king. The forking piece must itself be safe from a profitable capture.
/// Returns the attacked squares; two or more is a fork.
List<Square> forkTargets(Position pos, Move move) {
  if (move is! NormalMove || !pos.isLegal(move)) return const [];
  final piece = pos.board.pieceAt(move.from);
  if (piece == null) return const [];
  final onto = pos.board.pieceAt(move.to);
  if (onto != null && onto.color == piece.color) return const []; // castling

  final next = pos.play(move);
  final role = move.promotion ?? piece.role;
  final moved = Piece(color: piece.color, role: role);
  final enemy = piece.color.opposite;

  // The forking piece must not simply be taken.
  for (final entry in next.legalMoves.entries) {
    if (!entry.value.has(move.to)) continue;
    final capturer = next.board.pieceAt(entry.key);
    if (capturer == null) continue;
    final undefended = next.board.attacksTo(move.to, piece.color).isEmpty;
    if (undefended || pieceValue(capturer.role) < pieceValue(role)) {
      return const [];
    }
  }

  final attacked = attacks(
    moved,
    move.to,
    next.board.occupied,
  ).intersect(next.board.bySide(enemy));
  final targets = <Square>[];
  for (final sq in attacked.squares) {
    final t = next.board.pieceAt(sq)!;
    if (t.role == Role.king) {
      targets.add(sq);
      continue;
    }
    final value = pieceValue(t.role);
    final undefended = next.board.attacksTo(sq, enemy).isEmpty;
    if (value >= 3 && (undefended || value > pieceValue(role))) {
      targets.add(sq);
    }
  }
  return targets;
}
