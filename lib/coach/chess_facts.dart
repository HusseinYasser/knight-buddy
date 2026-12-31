import 'package:dartchess/dartchess.dart';

import '../engine/score.dart';
import 'coach_request.dart';
import 'san_line.dart';

/// Rough piece values used to decide whether a piece is "hanging".
int pieceValue(Role role) => switch (role) {
  Role.pawn => 1,
  Role.knight => 3,
  Role.bishop => 3,
  Role.rook => 5,
  Role.queen => 9,
  Role.king => 100,
};

/// What a single move does, computed from the board.
class MoveFacts {
  const MoveFacts({
    required this.san,
    required this.uci,
    required this.piece,
    required this.from,
    required this.to,
    required this.captured,
    required this.isEnPassant,
    required this.promotion,
    required this.isCastle,
    required this.givesCheck,
    required this.isCheckmate,
    required this.opponentReplies,
  });

  final String san;
  final String uci;
  final Role piece;
  final Square from;
  final Square to;

  /// The piece that was taken, null if the move is not a capture.
  final Role? captured;
  final bool isEnPassant;

  /// The piece a pawn became, null if the move is not a promotion.
  final Role? promotion;
  final bool isCastle;
  final bool givesCheck;
  final bool isCheckmate;

  /// How many legal moves the opponent has after this one.
  final int opponentReplies;

  bool get isCapture => captured != null;

  static MoveFacts compute(Position pos, Move move) {
    final (next, san) = pos.makeSan(move);
    final normal = move as NormalMove;
    final piece = pos.board.pieceAt(normal.from)!;
    final target = pos.board.pieceAt(normal.to);

    // After normalization castling is "king takes own rook".
    final isCastle =
        piece.role == Role.king &&
        target != null &&
        target.color == piece.color &&
        target.role == Role.rook;
    final isEnPassant =
        piece.role == Role.pawn &&
        target == null &&
        normal.from.file != normal.to.file;
    final Role? captured = isCastle
        ? null
        : isEnPassant
        ? Role.pawn
        : target?.role;

    return MoveFacts(
      san: san,
      uci: move.uci,
      piece: piece.role,
      from: normal.from,
      to: isCastle ? _castleKingSquare(normal) : normal.to,
      captured: captured,
      isEnPassant: isEnPassant,
      promotion: normal.promotion,
      isCastle: isCastle,
      givesCheck: next.isCheck,
      isCheckmate: next.isCheckmate,
      opponentReplies: next.legalMoves.values.fold(0, (n, s) => n + s.size),
    );
  }

  /// Where the king ends up when castling (g or c file).
  static Square _castleKingSquare(NormalMove m) {
    final kingSide = m.to.file > m.from.file;
    final file = kingSide ? File.g : File.c;
    return Square.fromName('${file.name}${m.from.rank.name}');
  }
}

/// A piece in danger: attacked, and either not defended or attacked by
/// something worth less than it.
class PieceThreat {
  const PieceThreat({
    required this.square,
    required this.role,
    required this.attackers,
    required this.defended,
  });

  final Square square;
  final Role role;

  /// Roles of the attacking pieces, cheapest first.
  final List<Role> attackers;
  final bool defended;

  @override
  String toString() =>
      'PieceThreat($role ${square.name}, attackers $attackers, defended: $defended)';
}

/// Facts about one reviewed move, computed from the position and the engine
/// scores so the coach never has to guess them.
///
/// Simplifications: a piece counts as defended if any friendly piece attacks
/// its square, and pins or x-rays are ignored.
class ChessFacts {
  const ChessFacts({
    required this.mover,
    required this.played,
    required this.best,
    required this.playedIsBest,
    required this.bestForcesMateIn,
    required this.playedKeepsMateIn,
    required this.playedAllowsMateIn,
    required this.opponentHangingBefore,
  });

  final Side mover;
  final MoveFacts played;

  /// The engine's move, null if the game was already over.
  final MoveFacts? best;
  final bool playedIsBest;

  /// After the best move the mover mates in this many moves, if forced.
  final int? bestForcesMateIn;

  /// After the move played, the mover still mates in this many moves.
  final int? playedKeepsMateIn;

  /// After the move played, the opponent mates in this many moves.
  final int? playedAllowsMateIn;

  /// The opponent's pieces the mover could have won before the move.
  final List<PieceThreat> opponentHangingBefore;

  /// Computes the facts for [request]. Throws [ArgumentError] if the request's
  /// moves don't fit its positions.
  static ChessFacts compute(CoachRequest request) {
    final before = Chess.fromSetup(Setup.parseFen(request.fenBefore));
    final mover = request.mover;

    final playedMove = parseUciMove(before, request.playedUci);
    if (playedMove == null) {
      throw ArgumentError('Illegal played move ${request.playedUci}');
    }
    final played = MoveFacts.compute(before, playedMove);

    MoveFacts? best;
    final bestUci = request.bestMoveUci;
    if (bestUci != null) {
      final bestMove = parseUciMove(before, bestUci);
      if (bestMove == null) throw ArgumentError('Illegal best move $bestUci');
      best = MoveFacts.compute(before, bestMove);
    }

    return ChessFacts(
      mover: mover,
      played: played,
      best: best,
      playedIsBest: request.playedBest,
      bestForcesMateIn: _mateFor(request.scoreBefore, mover),
      playedKeepsMateIn: _mateFor(request.scoreAfter, mover),
      playedAllowsMateIn: _mateFor(request.scoreAfter, mover.opposite),
      opponentHangingBefore: threatenedPieces(before, mover.opposite),
    );
  }

  /// Moves until [side] gives checkmate by force, from [score], or null.
  static int? _mateFor(Score score, Side side) {
    final mate = score.mate;
    if (mate == null || mate == 0) return null;
    if (side == Side.white && mate > 0) return mate;
    if (side == Side.black && mate < 0) return -mate;
    return null;
  }
}

/// [owner]'s pieces (never the king) that the other side attacks and that are
/// undefended or attacked by a cheaper piece. Most valuable first.
List<PieceThreat> threatenedPieces(Position pos, Side owner) {
  final threats = <PieceThreat>[];
  for (final square in pos.board.bySide(owner).squares) {
    final piece = pos.board.pieceAt(square)!;
    if (piece.role == Role.king) continue;

    final attackerSquares = pos.board.attacksTo(square, owner.opposite);
    if (attackerSquares.isEmpty) continue;
    final attackers = [
      for (final a in attackerSquares.squares) pos.board.pieceAt(a)!.role,
    ]..sort((a, b) => pieceValue(a).compareTo(pieceValue(b)));
    final defended = pos.board.attacksTo(square, owner).isNotEmpty;

    if (!defended || pieceValue(attackers.first) < pieceValue(piece.role)) {
      threats.add(
        PieceThreat(
          square: square,
          role: piece.role,
          attackers: attackers,
          defended: defended,
        ),
      );
    }
  }
  threats.sort((a, b) => pieceValue(b.role).compareTo(pieceValue(a.role)));
  return threats;
}

/// True if [move] is a king move (not castling) that throws away every
/// castling right the mover still had, while the engine wanted something else,
/// before the middlegame is over (move 25).
bool losesCastlingByKingMove(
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
