import 'package:dartchess/dartchess.dart';

import '../analysis/sacrifice.dart' show bestCaptureGain;
import '../analysis/special_moves.dart' show Standing;
import '../engine/score.dart';
import 'chess_facts.dart' show pieceValue;
import 'move_purpose.dart';
import 'san_line.dart';

/// What a line of moves does to the pieces, seen from one side, once things
/// have calmed down.
class LineOutcome {
  const LineOutcome({
    required this.plies,
    required this.net,
    required this.won,
    required this.lost,
    required this.newQueens,
  });

  /// How many moves of the line it takes.
  final int plies;

  /// Points won, less points lost.
  final int net;

  /// What is left after equal trades are crossed out, dearest first.
  final List<Role> won;
  final List<Role> lost;

  /// Pawns of the winning side that became a queen, and still are one.
  final int newQueens;

  /// "a knight", "a rook for a knight", "a new queen", "material". With
  /// [yours], one piece lost for nothing is "your knight". A knight or bishop
  /// that is not taken [atOnce] is "a piece".
  String what({bool yours = false, bool atOnce = true}) {
    if (newQueens > 0) return 'a new queen';
    String a(Role r) => 'a ${r.name}';
    // Which knight or bishop falls in the end is up to the loser, unless it is
    // taken at once: the one attacked first is often saved by another.
    if (won case [final w] when !atOnce && lost.isEmpty && pieceValue(w) == 3) {
      return 'a piece';
    }
    return switch ((won, lost)) {
      ([final w], []) => yours && w != Role.pawn ? 'your ${w.name}' : a(w),
      ([final w, final x], []) =>
        w == x ? 'two ${w.name}s' : '${a(w)} and ${a(x)}',
      ([final w], [final l]) => '${a(w)} for ${a(l)}',
      ([final w, final x], [final l]) when w != x =>
        '${a(w)} and ${a(x)} for ${a(l)}',
      ([final w], [final l, final m]) when l != m =>
        '${a(w)} for ${a(l)} and ${a(m)}',
      _ => 'material',
    };
  }
}

/// Plays [line] from [start] and says what [side] wins by it, or null when it
/// wins nothing. Only calm positions count (the other side has nothing to take
/// back), and what was won must still be there at the end of the line, so half
/// an exchange is never called a win. More than [maxPlies] moves away is too
/// far to see, and counts as nothing.
LineOutcome? winsBy(
  Position start,
  List<String> line,
  Side side, {
  int maxPlies = 1 << 20,
}) {
  final calm = <LineOutcome>[];
  final taken = {Side.white: <Role>[], Side.black: <Role>[]};
  // The squares of pieces that were pawns when the line began.
  final promoted = <Square, Piece>{};
  var pos = start;
  for (final (i, uci) in line.indexed) {
    final move = parseUciMove(pos, uci);
    if (move is! NormalMove) break;
    final mover = pos.turn;
    final target = pos.board.pieceAt(move.to);
    if (target != null && target.color != mover) {
      // A new queen that is taken at once cost no more than the pawn.
      taken[mover]!.add(
        promoted.remove(move.to) == null ? target.role : Role.pawn,
      );
    } else if (target == null &&
        pos.board.roleAt(move.from) == Role.pawn &&
        move.from.file != move.to.file) {
      taken[mover]!.add(Role.pawn);
    }
    final again = promoted.remove(move.from);
    if (again != null) promoted[move.to] = again;
    if (move.promotion case final role?) {
      promoted[move.to] = Piece(color: mover, role: role, promoted: true);
    }
    int queens(Side s) => promoted.values
        .where((p) => p.color == s && p.role == Role.queen)
        .length;
    pos = pos.play(move);
    // Not while the other side can still take something back, or gives check.
    if (pos.turn == side ? pos.isCheck : bestCaptureGain(pos) > 0) continue;
    calm.add(
      _outcome(
        i + 1,
        taken[side]!,
        taken[side.opposite]!,
        queens(side),
        queens(side.opposite),
      ),
    );
  }
  // What is never given back again: the most, at the first moment it is
  // reached. An earlier win of a whole piece that is at least half of that
  // makes the point sooner.
  LineOutcome? best;
  var least = 1 << 20;
  final kept = <LineOutcome>[];
  for (final o in calm.reversed) {
    if (o.net < least) least = o.net;
    if (o.net == least && o.net > 0) kept.add(o);
  }
  for (final o in kept) {
    if (best == null || o.net >= best.net) best = o;
  }
  for (final o in kept) {
    if (o.net >= 3 && o.net * 2 >= best!.net && o.plies < best.plies) best = o;
  }
  return best == null || best.plies > maxPlies ? null : best;
}

LineOutcome _outcome(
  int plies,
  List<Role> won,
  List<Role> lost,
  int queens,
  int theirQueens,
) {
  int points(List<Role> l) => l.fold(0, (n, r) => n + pieceValue(r));
  final left = [...lost];
  final kept = <Role>[];
  for (final r in won) {
    final i = left.indexWhere((l) => pieceValue(l) == pieceValue(r));
    i < 0 ? kept.add(r) : left.removeAt(i);
  }
  int dearest(Role a, Role b) => pieceValue(b).compareTo(pieceValue(a));
  return LineOutcome(
    plies: plies,
    net: points(won) - points(lost) + 8 * (queens - theirQueens),
    won: kept..sort(dearest),
    lost: left..sort(dearest),
    newQueens: queens > theirQueens ? queens - theirQueens : 0,
  );
}

/// Why one move was a mistake and another one better, in plain words. Each
/// sentence follows from the board, the engine's two lines played out, or its
/// verdict on the two positions; nothing is guessed.
class MistakeReason {
  const MistakeReason._({
    required this.mover,
    required this.playedSan,
    required this.bestSan,
    required this.replySan,
    required this.loses,
    required this.wins,
    required this.matedIn,
    required this.matesIn,
    required this.saves,
    required this.before,
    required this.after,
    required this.followUp,
  });

  final Side mover;
  final String playedSan;
  final String? bestSan;

  /// The opponent's best answer to the move played.
  final String? replySan;

  /// What the opponent wins after the move played.
  final LineOutcome? loses;

  /// What the better move wins.
  final LineOutcome? wins;

  /// The opponent checkmates in this many moves after the move played.
  final int? matedIn;

  /// The better move checkmates in this many moves.
  final int? matesIn;

  /// How the better move keeps a piece ("protects your pawn on e4, ...").
  final String? saves;

  /// Winning chances with the better move and after the move played, or null
  /// when unknown.
  final double? before;
  final double? after;

  /// The moves after the better one until its point is on the board; empty
  /// when it is there at once, or when the point is what it prevents.
  final List<String> followUp;

  /// Something can be pointed at on the board: pieces won or lost, or a
  /// checkmate.
  bool get concrete =>
      loses != null || wins != null || matedIn != null || matesIn != null;

  /// Works out the reason. [bestLine] starts with the better move and
  /// [replyLine] with the opponent's answer to the move played; both are the
  /// engine's. [cpBefore] and [cpAfter] are its scores for the mover. Null
  /// when the moves do not fit the position.
  static MistakeReason? of({
    required String fenBefore,
    required String playedUci,
    required List<String> bestLine,
    required List<String> replyLine,
    int? cpBefore,
    int? cpAfter,
    Side? you,
  }) {
    final Position start;
    try {
      start = Chess.fromSetup(Setup.parseFen(fenBefore));
    } on Object {
      return null;
    }
    final played = parseUciMove(start, playedUci);
    if (played == null) return null;
    final mover = start.turn;
    final (after, playedSan) = start.makeSan(played);
    bestLine = _withQueens(start, bestLine);
    replyLine = _withQueens(after, replyLine);
    final best = bestLine.isEmpty ? null : parseUciMove(start, bestLine.first);
    final reply = replyLine.isEmpty
        ? null
        : parseUciMove(after, replyLine.first);

    final material = _points(start, mover);
    var wins = best == null
        ? null
        : winsBy(start, bestLine, mover, maxPlies: _farWin);
    // The engine must agree: a win of pieces that it does not value has a
    // catch (they come back later, or the king pays for it).
    if (wins != null &&
        cpBefore != null &&
        cpBefore < (100 * (material + wins.net) - _doubt).clamp(-900, 900)) {
      wins = null;
    }
    // Nor is it a missed win when the move played took as much, and kept it.
    if (wins != null && played is NormalMove) {
      final taken = _taken(start, played);
      final takenBack = reply is NormalMove && reply.to == played.to;
      if (taken > 0 && wins.net <= taken && !takenBack) wins = null;
    }
    final matesIn = best == null ? null : _mateIn(start, bestLine);
    if (matesIn != null) wins = null;
    final matedIn = reply == null ? null : _mateIn(after, replyLine);
    var loses = reply == null || matedIn != null
        ? null
        : winsBy(
            start,
            [playedUci, ...replyLine],
            mover.opposite,
            maxPlies: _farLoss,
          );
    if (loses != null &&
        cpAfter != null &&
        cpAfter > (100 * (material - loses.net) + _doubt).clamp(-900, 900)) {
      loses = null;
    }
    // Pieces that are lost with the better move too explain nothing.
    if (loses != null && best != null) {
      final anyway = winsBy(start, bestLine, mover.opposite);
      if (anyway != null && anyway.net >= loses.net) loses = null;
    }

    double? chance(int? cp) =>
        cp == null ? null : Score.cp(cp).winProbabilityFor(Side.white);
    return MistakeReason._(
      mover: mover,
      playedSan: playedSan,
      bestSan: best == null ? null : start.makeSan(best).$2,
      replySan: reply == null ? null : after.makeSan(reply).$2,
      loses: loses,
      wins: wins,
      matedIn: matedIn,
      matesIn: matesIn,
      saves: best is NormalMove && loses != null
          ? _saves(start, best, you)
          : null,
      before: chance(cpBefore),
      after: chance(cpAfter),
      followUp: wins == null || wins.plies < 2
          ? const []
          : bestLine.sublist(1, wins.plies),
    );
  }

  /// [line] with a queen where a later move promotes to a rook or a bishop. The
  /// engine picks one of those at random when the piece is about to be taken;
  /// nobody else would. The line ends there if it cannot go on with a queen.
  static List<String> _withQueens(Position start, List<String> line) {
    var pos = start;
    final out = <String>[];
    for (final (i, uci) in line.indexed) {
      final move = parseUciMove(pos, uci);
      if (move == null) break;
      if (move case NormalMove(promotion: Role.rook || Role.bishop)
          when i > 0) {
        final queen = move.withPromotion(Role.queen);
        final after = pos.play(queen);
        if (!after.isStalemate) {
          out.add(queen.uci);
          pos = after;
          continue;
        }
      }
      out.add(uci);
      pos = pos.play(move);
    }
    return out;
  }

  /// Three moves of the player's, and three of the opponent's after the one
  /// played: further than that is hard to follow on a board.
  static const _farWin = 5;
  static const _farLoss = 6;

  /// How far the engine's score may be from the count of the pieces.
  static const _doubt = 150;

  /// What [move] takes, in points.
  static int _taken(Position pos, NormalMove move) {
    final target = pos.board.pieceAt(move.to);
    if (target != null) {
      return target.color == pos.turn ? 0 : pieceValue(target.role);
    }
    final enPassant =
        pos.board.roleAt(move.from) == Role.pawn &&
        move.from.file != move.to.file;
    return enPassant ? 1 : 0;
  }

  static int _points(Position pos, Side side) {
    var n = 0;
    for (final (_, piece) in pos.board.pieces) {
      if (piece.role == Role.king) continue;
      n += piece.color == side
          ? pieceValue(piece.role)
          : -pieceValue(piece.role);
    }
    return n;
  }

  /// In how many moves the side to move checkmates by [line], when the line
  /// gets that far.
  static int? _mateIn(Position start, List<String> line) {
    var pos = start;
    for (final (i, uci) in line.indexed) {
      final move = parseUciMove(pos, uci);
      if (move == null) return null;
      pos = pos.play(move);
      if (pos.isCheckmate) return i.isEven ? i ~/ 2 + 1 : null;
    }
    return null;
  }

  static String? _saves(Position start, NormalMove best, Side? you) {
    for (final c in MovePurpose.computeFor(start, best, you: you)) {
      if (c.topic == 'save') return c.thirdPerson;
      if (c.topic == 'protect' && c.rest.contains('under attack')) {
        return c.thirdPerson.replaceFirst(', which was under attack', '');
      }
    }
    return null;
  }

  /// What went wrong. [you] is the side the reader plays.
  String problem({Side? you}) {
    final reply = replySan;
    if (matedIn case final n? when reply != null) {
      return n == 1
          ? 'After $playedSan, $reply is checkmate.'
          : 'After $playedSan, $reply forces checkmate in $n moves.';
    }
    if (loses case final l? when reply != null) {
      return 'After $playedSan, $reply wins ${l.what(yours: you == mover, atOnce: l.plies == 2)}.';
    }
    return standing(you: you);
  }

  /// What the better move does about it, or null when it is unknown.
  String? better({Side? you}) {
    final best = bestSan;
    if (best == null) return null;
    if (matesIn case final n?) {
      return n == 1
          ? '$best is checkmate.'
          : '$best forces checkmate in $n moves.';
    }
    if (wins case final w?) {
      return '$best wins ${w.what(atOnce: w.plies == 1)}.';
    }
    if (matedIn != null) return '$best prevents that.';
    if (loses != null) {
      return saves == null ? '$best avoids that.' : '$best $saves.';
    }
    return null;
  }

  /// How the game changed, from the engine's verdict before and after.
  String standing({Side? you}) {
    final b = before;
    final a = after;
    if (a == null || b == null) return '$playedSan made things worse.';
    return standingText(playedSan, mover, b, a, you: you);
  }

  /// "You were winning, and after h3 the game is about equal.": what [san]
  /// did to [mover]'s winning chances, which were [before] and are [after].
  static String standingText(
    String san,
    Side mover,
    double before,
    double after, {
    Side? you,
  }) {
    final isYou = you == mover;
    final who = isYou
        ? 'you'
        : you != null
        ? 'your opponent'
        : mover == Side.white
        ? 'White'
        : 'Black';
    final capital = who[0].toUpperCase() + who.substring(1);
    final are = isYou ? 'are' : 'is';
    final were = isYou ? 'were' : 'was';
    return switch ((Standing.of(before), Standing.of(after))) {
      (Standing.winning, Standing.equal) =>
        '$capital $were winning, and after $san the game is about equal.',
      (Standing.winning, Standing.losing) =>
        '$capital $were winning, and after $san $who $are losing.',
      (Standing.equal, Standing.losing) =>
        'The game was about equal, and after $san $who $are losing.',
      (Standing.winning, _) =>
        '$capital $are still winning after $san, but by less.',
      (Standing.losing, _) => '$san made a hard position worse.',
      _ => '$san made ${isYou ? 'your' : 'the'} position worse.',
    };
  }
}
