import 'package:dartchess/dartchess.dart';

import 'chess_facts.dart';
import 'san_line.dart';

/// One thing a move does, as a verb and the rest of the sentence, so it can be
/// said about "You" ("You take the knight") or about someone else ("Your
/// opponent takes the knight") without a second wording.
class Clause {
  const Clause(
    this.priority,
    this.verb,
    this.rest, {
    required this.topic,
    String? brief,
    this.mergeOnly = false,
    this.squares = const {},
  }) : brief = brief ?? rest;

  /// Higher is more worth saying. Checkmate 100, promotion 95, a capture that
  /// matters 90, check 85, blocking a check 82, attacks 70-80, saving or
  /// protecting a piece 60-72, developing 45, the center 35.
  final int priority;

  /// Base form of the verb: `take`, `give`, `attack`.
  final String verb;
  final String rest;

  /// A shorter [rest], used when two clauses share a sentence.
  final String brief;

  /// What the clause is about, so two clauses about the same thing are not both
  /// said (for example protecting a piece and saving it from a threat).
  final String topic;

  /// True for things the board already shows (taking a pawn, answering a
  /// check). They are only said next to something that follows from them.
  final bool mergeOnly;

  /// Where the pieces stood that an attack, a protection or a rescue is about
  /// (before the move, for the piece that moves away).
  final Set<Square> squares;

  /// Third person: `takes the knight`.
  String get thirdPerson => '${verb}s $rest';

  /// Third person with the short ending: `takes the knight`.
  String get thirdPersonBrief => '${verb}s $brief';

  @override
  String toString() => 'Clause($priority, $verb $rest)';
}

String roleName(Role role) => role.name;

/// What a move does, worked out from the board. Every clause is only produced
/// when it is true in the position, so the caption never teaches something
/// false. Pins and x-rays are ignored (see [threatenedPieces]).
abstract final class MovePurpose {
  /// All the clauses that apply to [uci] played in [fenBefore], best first.
  /// Empty for a quiet move. Returns empty if the move can't be played.
  /// [you] is the side the viewer plays: its pieces are called "your ...".
  static List<Clause> compute(String fenBefore, String uci, {Side? you}) {
    final Position before;
    try {
      before = Chess.fromSetup(Setup.parseFen(fenBefore));
    } on Object {
      return const [];
    }
    final move = parseUciMove(before, uci);
    if (move == null || move is! NormalMove) return const [];
    return computeFor(before, move, you: you);
  }

  /// "your queen" for the viewer's own piece, "the queen" for anyone else's.
  static String ref(Role role, Side owner, Side? you, {Square? at}) {
    final who = you != null && owner == you ? 'your' : 'the';
    return '$who ${roleName(role)}${at == null ? '' : ' on ${at.name}'}';
  }

  static List<Clause> computeFor(
    Position before,
    NormalMove move, {
    Side? you,
  }) {
    final mover = before.turn;
    final opponent = mover.opposite;
    final facts = MoveFacts.compute(before, move);
    final after = before.play(move);
    final from = move.from;
    final to = facts.to;
    final clauses = <Clause>[];

    if (facts.isCheckmate) {
      clauses.add(const Clause(100, 'deliver', 'checkmate', topic: 'mate'));
    }
    final promotion = facts.promotion;
    if (promotion != null) {
      clauses.add(
        Clause(
          95,
          'promote',
          'the pawn to a ${roleName(promotion)}',
          topic: 'promotion',
        ),
      );
    }

    final captured = facts.captured;
    if (captured != null) {
      final recapturable = after.legalMoves.values.any((s) => s.has(to));
      final valuable = pieceValue(captured) >= 3;
      final trade =
          recapturable &&
          !facts.isCheckmate &&
          pieceValue(captured) == pieceValue(facts.piece);
      // Worth saying on its own: it wins a piece that can't be taken back, or
      // it starts a trade of real pieces. Taking a pawn is on the board.
      final matters = valuable && (!recapturable || trade);
      final what = facts.isEnPassant
          ? 'the pawn en passant'
          : ref(captured, opponent, you);
      clauses.add(
        Clause(
          90,
          'take',
          trade && valuable ? '$what, offering a trade' : what,
          brief: what,
          topic: 'capture',
          mergeOnly: !matters,
        ),
      );
    }

    // Answering a check: the only legal ways are to move the king, capture
    // the checking piece (said by the capture) or block.
    if (before.isCheck && !facts.isCapture) {
      clauses.add(
        facts.piece == Role.king
            ? Clause(
                82,
                'move',
                '${ref(Role.king, mover, you)} out of check',
                topic: 'escape',
                mergeOnly: true,
              )
            : const Clause(
                82,
                'block',
                'the check',
                topic: 'escape',
                mergeOnly: true,
              ),
      );
    }

    if (facts.givesCheck && !facts.isCheckmate) {
      clauses.add(
        Clause(
          85,
          'give',
          facts.opponentReplies == 1
              ? 'check, and the king has only one legal reply'
              : 'check',
          brief: 'check',
          topic: 'check',
        ),
      );
    }

    if (facts.isCastle) {
      clauses.add(
        const Clause(
          50,
          'castle',
          'to tuck the king away safely',
          topic: 'castle',
        ),
      );
    } else {
      _attacks(clauses, before, after, move, facts, mover, you);
      final protectedSquares = _protects(
        clauses,
        before,
        after,
        move,
        facts,
        mover,
        you,
      );
      _savesFromThreat(
        clauses,
        before,
        after,
        move,
        facts,
        mover,
        you,
        protectedSquares,
      );
    }

    // Developing a minor piece from its starting square early in the game.
    final homeRank = mover == Side.white ? Rank.first : Rank.eighth;
    if ((facts.piece == Role.knight || facts.piece == Role.bishop) &&
        from.rank == homeRank &&
        to.rank != homeRank &&
        before.fullmoves <= 12 &&
        !facts.isCapture) {
      clauses.add(
        Clause(45, 'develop', 'the ${roleName(facts.piece)}', topic: 'develop'),
      );
    }

    // A pawn taking the center early.
    const center = {'d4', 'e4', 'd5', 'e5'};
    if (facts.piece == Role.pawn &&
        center.contains(to.name) &&
        !center.contains(from.name) &&
        before.fullmoves <= 8 &&
        !facts.isCapture) {
      clauses.add(
        const Clause(35, 'claim', 'space in the center', topic: 'center'),
      );
    }

    // A pawn that no enemy pawn can stop any more, on its way in the endgame.
    if (facts.piece == Role.pawn &&
        move.promotion == null &&
        !facts.isCapture &&
        _isEndgame(before) &&
        _isPassed(after, to, mover)) {
      clauses.add(
        const Clause(
          30,
          'move',
          'a passed pawn closer to promotion',
          topic: 'passed',
        ),
      );
    }

    clauses.sort((a, b) => b.priority.compareTo(a.priority));
    return clauses;
  }

  /// At most a rook and a minor piece each, or the like.
  static bool _isEndgame(Position pos) {
    var points = 0;
    for (final s in pos.board.occupied.squares) {
      final role = pos.board.roleAt(s)!;
      if (role != Role.king && role != Role.pawn) points += pieceValue(role);
    }
    return points <= 16;
  }

  /// No enemy pawn stands in front of the pawn on [pawn], on its own file or
  /// one beside it.
  static bool _isPassed(Position pos, Square pawn, Side side) {
    for (final s in pos.board.bySide(side.opposite).squares) {
      if (pos.board.roleAt(s) != Role.pawn) continue;
      if ((s.file - pawn.file).abs() > 1) continue;
      if (side == Side.white ? s.rank > pawn.rank : s.rank < pawn.rank) {
        return false;
      }
    }
    return true;
  }

  /// The moved piece now attacks something worth winning: an undefended
  /// piece, or one worth more than the attacker.
  static void _attacks(
    List<Clause> out,
    Position before,
    Position after,
    NormalMove move,
    MoveFacts facts,
    Side mover,
    Side? you,
  ) {
    final opponent = mover.opposite;
    final to = facts.to;
    final targets = <(Square, Role, bool)>[];
    for (final s in after.board.bySide(opponent).squares) {
      final piece = after.board.pieceAt(s)!;
      if (piece.role == Role.king) continue;
      if (!after.board.attacksTo(s, mover).has(to)) continue;
      // Already attacked by this same piece from where it stood: not new.
      if (before.board.attacksTo(s, mover).has(move.from) && !facts.isCapture) {
        continue;
      }
      final defended = after.board.attacksTo(s, opponent).isNotEmpty;
      final worthIt =
          !defended || pieceValue(facts.piece) < pieceValue(piece.role);
      if (worthIt) targets.add((s, piece.role, defended));
    }
    if (targets.isEmpty) return;
    targets.sort((a, b) => pieceValue(b.$2).compareTo(pieceValue(a.$2)));

    final top = pieceValue(targets.first.$2);
    final priority = top >= 5 ? 80 : 70;
    if (targets.length >= 2) {
      final a = targets[0];
      final b = targets[1];
      final both =
          '${ref(a.$2, opponent, you, at: a.$1)} and '
          '${ref(b.$2, opponent, you, at: b.$1)} at once';
      out.add(
        Clause(
          priority,
          'attack',
          both,
          topic: 'attack',
          squares: {a.$1, b.$1},
        ),
      );
    } else {
      final t = targets.first;
      final what = ref(t.$2, opponent, you, at: t.$1);
      out.add(
        Clause(
          priority,
          'attack',
          // Protection does not help a queen that a pawn attacks.
          t.$3 || pieceValue(facts.piece) < pieceValue(t.$2)
              ? what
              : '$what, which nothing protects',
          brief: what,
          topic: 'attack',
          squares: {t.$1},
        ),
      );
    }
  }

  /// The moved piece now protects a friendly piece that nothing protected.
  /// Returns the squares it speaks about.
  static Set<Square> _protects(
    List<Clause> out,
    Position before,
    Position after,
    NormalMove move,
    MoveFacts facts,
    Side mover,
    Side? you,
  ) {
    final opponent = mover.opposite;
    final to = facts.to;
    final found = <(Square, Role, bool)>[];
    for (final s in after.board.bySide(mover).squares) {
      if (s == to) continue;
      final piece = after.board.pieceAt(s)!;
      if (piece.role == Role.king) continue;
      if (!after.board.attacksTo(s, mover).has(to)) continue;
      // It must have been unprotected before, and not already protected by
      // this piece from where it stood.
      if (before.board.attacksTo(s, mover).isNotEmpty) continue;
      final attackedBefore = before.board.attacksTo(s, opponent).isNotEmpty;
      // Protecting a piece does not help against a cheaper attacker, and a
      // queen that nobody attacks needs no protection.
      if (piece.role == Role.queen && !attackedBefore) continue;
      final value = pieceValue(piece.role);
      if (after.board
          .attacksTo(s, opponent)
          .squares
          .any((a) => pieceValue(after.board.roleAt(a)!) < value)) {
        continue;
      }
      found.add((s, piece.role, attackedBefore));
    }
    if (found.isEmpty) return const {};
    // Pieces that were under attack first, then the most valuable.
    found.sort((a, b) {
      if (a.$3 != b.$3) return a.$3 ? -1 : 1;
      return pieceValue(b.$2).compareTo(pieceValue(a.$2));
    });
    final t = found.first;
    final what = ref(t.$2, mover, you, at: t.$1);
    out.add(
      Clause(
        t.$3 ? 72 : 60,
        'protect',
        t.$3 ? '$what, which was under attack' : what,
        brief: what,
        topic: 'protect',
        squares: {t.$1},
      ),
    );
    return {t.$1};
  }

  /// The move gets a piece out of danger: the moved piece itself, or another
  /// one that was threatened before and is not any more.
  static void _savesFromThreat(
    List<Clause> out,
    Position before,
    Position after,
    NormalMove move,
    MoveFacts facts,
    Side mover,
    Side? you,
    Set<Square> alreadySaid,
  ) {
    final threatsBefore = threatenedPieces(before, mover);
    if (threatsBefore.isEmpty) return;
    final threatsAfter = threatenedPieces(after, mover);
    final stillThreatened = {for (final t in threatsAfter) t.square};

    // The moved piece itself ran away.
    for (final t in threatsBefore) {
      if (t.square == move.from && !stillThreatened.contains(facts.to)) {
        if (facts.isCapture) return;
        out.add(
          Clause(
            68,
            'move',
            '${ref(t.role, mover, you)} out of danger',
            topic: 'save',
            squares: {t.square},
          ),
        );
        return;
      }
    }
    // Another piece is safe now.
    for (final t in threatsBefore) {
      if (t.square == move.from) continue;
      if (stillThreatened.contains(t.square)) continue;
      if (alreadySaid.contains(t.square)) continue;
      out.add(
        Clause(
          68,
          'save',
          ref(t.role, mover, you),
          topic: 'save',
          squares: {t.square},
        ),
      );
      return;
    }
  }
}
