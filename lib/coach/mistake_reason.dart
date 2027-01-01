import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

import '../analysis/sacrifice.dart' show bestCaptureGain;
import '../analysis/special_moves.dart' show Standing;
import '../engine/score.dart';
import 'chess_facts.dart' show forkTargets, losesCastlingByKingMove, pieceValue;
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
    this.trades = false,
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

  /// The first move takes more than is won in the end: the rest is traded.
  final bool trades;

  /// What the line does, to follow the move that starts it: "wins a knight",
  /// "makes a new queen". See [what].
  String does({bool yours = false, bool atOnce = true}) {
    if (newQueens > 0) {
      return plies == 1 ? 'makes a new queen' : 'helps a pawn become a queen';
    }
    if (_mixed) return 'comes out ahead in the trades';
    return 'wins ${what(yours: yours, atOnce: atOnce)}';
  }

  /// Too much changes hands to list it.
  bool get _mixed => won.length + lost.length > 4 || won.isEmpty;

  /// "a knight", "a rook for a knight", "material in the trades". With
  /// [yours], one piece lost for nothing is "your knight". A knight or bishop
  /// that is not taken [atOnce] is "a piece".
  String what({bool yours = false, bool atOnce = true}) {
    if (newQueens > 0) return 'a queen by promotion';
    // Which knight or bishop falls in the end is up to the loser, unless it is
    // taken at once: the one attacked first is often saved by another.
    final said = switch ((won, lost)) {
      ([final w], []) when !atOnce && pieceValue(w) == 3 => 'a piece',
      ([final w], []) when yours && w != Role.pawn => 'your ${w.name}',
      _ when _mixed => 'material in the trades',
      (_, []) => _list(won),
      _ => '${_list(won)} for ${_list(lost)}',
    };
    return trades && !_mixed ? '$said after the trades' : said;
  }

  /// "a rook", "two pawns", "a rook and a pawn".
  static String _list(List<Role> roles) {
    final parts = [
      for (final r in roles.toSet())
        switch (roles.where((o) => o == r).length) {
          1 => 'a ${r.name}',
          2 => 'two ${r.name}s',
          3 => 'three ${r.name}s',
          _ => 'four ${r.name}s',
        },
    ];
    if (parts.length == 1) return parts.single;
    return '${parts.take(parts.length - 1).join(', ')} and ${parts.last}';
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
  final queens = {Side.white: 0, Side.black: 0};
  // Where the promoted pieces stand: taking one only takes the pawn back.
  final promoted = <Square>{};
  // What the first move of [side] takes.
  int? opens;
  var pos = start;
  for (final (i, uci) in line.indexed) {
    final move = parseUciMove(pos, uci);
    if (move is! NormalMove) break;
    final mover = pos.turn;
    final target = pos.board.pieceAt(move.to);
    if (target != null && target.color != mover) {
      if (promoted.remove(move.to)) {
        if (target.role == Role.queen) {
          queens[target.color] = queens[target.color]! - 1;
        }
        taken[mover]!.add(Role.pawn);
      } else {
        taken[mover]!.add(target.role);
      }
    } else if (target == null &&
        pos.board.roleAt(move.from) == Role.pawn &&
        move.from.file != move.to.file) {
      taken[mover]!.add(Role.pawn);
    }
    if (mover == side) {
      opens ??= taken[side]!.isEmpty ? 0 : pieceValue(taken[side]!.first);
    }
    if (move.promotion == Role.queen) queens[mover] = queens[mover]! + 1;
    if (promoted.remove(move.from) || move.promotion != null) {
      promoted.add(move.to);
    }
    pos = pos.play(move);
    // Not while the other side can still take something back, or gives check.
    if (pos.turn == side ? pos.isCheck : bestCaptureGain(pos) > 0) continue;
    calm.add(
      _outcome(
        i + 1,
        taken[side]!,
        taken[side.opposite]!,
        queens[side]!,
        queens[side.opposite]!,
        opens ?? 0,
      ),
    );
  }
  // The other side gets a queen in the end: whatever was won, that is no win.
  if (queens[side.opposite]! > queens[side]!) return null;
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
  int opens,
) {
  int points(List<Role> l) => l.fold(0, (n, r) => n + pieceValue(r));
  final left = [...lost];
  final kept = <Role>[];
  // From the last capture back, so that what is left is what fell first: the
  // knight the move takes, not the bishop traded later.
  for (final r in won.reversed) {
    final i = left.indexWhere((l) => pieceValue(l) == pieceValue(r));
    i < 0 ? kept.insert(0, r) : left.removeAt(i);
  }
  int dearest(Role a, Role b) => pieceValue(b).compareTo(pieceValue(a));
  return LineOutcome(
    plies: plies,
    net: points(won) - points(lost) + 8 * (queens - theirQueens),
    won: kept..sort(dearest),
    lost: left..sort(dearest),
    newQueens: queens > theirQueens ? queens - theirQueens : 0,
    trades: plies > 1 && kept.isNotEmpty && opens > pieceValue(kept.first),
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
    required this.avoids,
    required this.fork,
    required this.winsByFork,
    required this.threat,
    required this.idea,
    required this.stuckKing,
  });

  /// A checkmate further away than this explains nothing to a person, so it is
  /// not mentioned.
  static const maxMate = 4;

  /// How much of an engine line is looked at. Its end is guesswork, and what
  /// happens there must not hide what the line is about. Games are saved with
  /// this much, so the review, the takeaway and the puzzles say the same.
  static const maxLine = 7;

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

  /// Whether what the opponent takes now is safe after the better move.
  final bool avoids;

  /// How the opponent wins [loses] when it is by a double attack: "attacks
  /// your king and rook at once".
  final String? fork;

  /// The same for the better move and [wins].
  final String? winsByFork;

  /// What the opponent's best answer attacks ("attacks your queen on d5"), when
  /// the lines show that it matters: the piece has to move, or is taken.
  final String? threat;

  /// The same for the better move.
  final String? idea;

  /// The king moved and can no longer castle.
  final bool stuckKing;

  /// Something can be pointed at on the board: pieces won or lost, or a
  /// checkmate.
  bool get concrete =>
      loses != null || wins != null || matedIn != null || matesIn != null;

  /// Something can be said about the move at all, more than how the game
  /// changed.
  bool get explains => concrete || threat != null || idea != null || stuckKing;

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
    final bestNear = bestLine.take(maxLine).toList();
    final replyNear = replyLine.take(maxLine).toList();
    var wins = best == null
        ? null
        : winsBy(start, bestNear, mover, maxPlies: _farWin);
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
    // Pawns are beside the point on the way to a checkmate.
    if (_matesLate(start, bestLine) && (wins?.net ?? 0) < 3) wins = null;
    final matedIn = reply == null ? null : _mateIn(after, replyLine);
    var loses = reply == null || matedIn != null
        ? null
        : winsBy(
            start,
            [playedUci, ...replyNear],
            mover.opposite,
            maxPlies: _farLoss,
          );
    if (loses != null &&
        cpAfter != null &&
        cpAfter > (100 * (material - loses.net) + _doubt).clamp(-900, 900)) {
      loses = null;
    }
    if (_matesLate(after, replyLine) && (loses?.net ?? 0) < 3) loses = null;
    // Pieces that are lost with the better move too explain nothing.
    if (loses != null && best != null) {
      final anyway = winsBy(start, bestNear, mover.opposite);
      if (anyway != null && anyway.net >= loses.net) loses = null;
    }

    // Nor does a piece that falls after the better move as well. What counts
    // is the dearest that was lost, and the piece the answer takes.
    final lost = loses == null
        ? const <Square>{}
        : _lost(start, played, replyNear, loses);
    int worth(Square s) => pieceValue(start.board.roleAt(s)!);
    final most = lost.fold(0, (n, s) => math.max(n, worth(s)));
    final dearest = {...lost.where((s) => worth(s) == most)};
    final taken = reply is NormalMove && played is NormalMove
        ? (reply.to == played.to ? played.from : reply.to)
        : null;
    final still = best == null
        ? const <Square>{}
        : _falls(start, bestNear, {
            ...dearest,
            if (taken != null &&
                start.board.sideAt(taken) == mover &&
                worth(taken) >= 3)
              taken,
          });
    if (dearest.isNotEmpty && still.containsAll(dearest)) loses = null;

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
          ? _saves(start, best, you, lost)
          : null,
      before: chance(cpBefore),
      after: chance(cpAfter),
      followUp: wins == null || wins.plies < 2
          ? const []
          : bestLine.sublist(1, wins.plies),
      avoids: still.isEmpty,
      fork: reply == null || loses == null
          ? null
          : _fork(after, reply, replyNear.take(loses.plies - 1), you),
      winsByFork: best == null || wins == null
          ? null
          : _fork(start, best, bestNear.take(wins.plies), you),
      threat: reply == null ? null : _attack(after, reply, replyLine, you),
      idea: best == null ? null : _attack(start, best, bestLine, you),
      stuckKing:
          played is NormalMove &&
          losesCastlingByKingMove(start, played, best, start.ply + 1),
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
  /// gets that far and it is near enough to see.
  static int? _mateIn(Position start, List<String> line) {
    final n = _mate(start, line);
    return n == null || n > maxMate ? null : n;
  }

  static bool _matesLate(Position start, List<String> line) =>
      (_mate(start, line) ?? 0) > maxMate;

  static int? _mate(Position start, List<String> line) {
    var pos = start;
    for (final (i, uci) in line.indexed) {
      final move = parseUciMove(pos, uci);
      if (move == null) return null;
      pos = pos.play(move);
      if (pos.isCheckmate) return i.isEven ? i ~/ 2 + 1 : null;
    }
    return null;
  }

  /// How [best] keeps one of the pieces that were [lost]; null when it does
  /// something else about it.
  static String? _saves(
    Position start,
    NormalMove best,
    Side? you,
    Set<Square> lost,
  ) {
    for (final c in MovePurpose.computeFor(start, best, you: you)) {
      if (!c.squares.any(lost.contains)) continue;
      if (c.topic == 'save') return c.thirdPerson;
      if (c.topic == 'protect') return c.thirdPersonBrief;
    }
    return null;
  }

  /// Where the pieces stood before [played] that make up [loses].
  static Set<Square> _lost(
    Position start,
    Move played,
    List<String> replyLine,
    LineOutcome loses,
  ) {
    final mover = start.turn;
    // Where each piece of the mover's came from.
    final from = {for (final s in start.board.bySide(mover).squares) s: s};
    final lost = <Square>{};
    var pos = start;
    for (final uci in [played.uci, ...replyLine].take(loses.plies)) {
      final move = parseUciMove(pos, uci);
      if (move is! NormalMove) break;
      if (pos.turn == mover) {
        final origin = from.remove(move.from);
        if (origin != null) from[move.to] = origin;
      } else {
        final role = pos.board.roleAt(move.to);
        final origin = from.remove(move.to);
        if (origin != null && loses.won.contains(role)) lost.add(origin);
      }
      pos = pos.play(move);
    }
    return lost;
  }

  /// Which of the mover's pieces that stood on [pieces] the opponent also gets
  /// by [line]. An even trade on the spot is not counted.
  static Set<Square> _falls(
    Position start,
    List<String> line,
    Set<Square> pieces,
  ) {
    final mover = start.turn;
    final from = {for (final s in start.board.bySide(mover).squares) s: s};
    final fallen = <Square>{};
    var pos = start;
    // What a piece took on the square where it stands.
    final gained = <Square, int>{};
    for (final (i, uci) in line.indexed) {
      final move = parseUciMove(pos, uci);
      if (move is! NormalMove) break;
      final role = pos.board.roleAt(move.to);
      final next = pos.play(move);
      if (pos.turn == mover) {
        final origin = from.remove(move.from);
        if (origin != null) from[move.to] = origin;
        gained.remove(move.from);
        gained[move.to] = role == null ? 0 : pieceValue(role);
      } else if (role != null) {
        final origin = from.remove(move.to);
        final back = i + 1 < line.length
            ? parseUciMove(next, line[i + 1])
            : null;
        final regained = back is NormalMove && back.to == move.to
            ? pieceValue(next.board.roleAt(move.to)!)
            : 0;
        if (origin != null &&
            pieces.contains(origin) &&
            math.max(gained[move.to] ?? 0, regained) < pieceValue(role)) {
          fallen.add(origin);
        }
      }
      pos = next;
    }
    return fallen;
  }

  /// "attacks your king and rook at once", when [move] does that and the
  /// same piece takes one of them later in [line].
  static String? _fork(
    Position pos,
    Move move,
    Iterable<String> line,
    Side? you,
  ) {
    final targets = forkTargets(pos, move);
    if (targets.length < 2 || move is! NormalMove) return null;
    final after = pos.play(move);
    var now = after;
    var gets = false;
    for (final uci in line.skip(1)) {
      final next = parseUciMove(now, uci);
      if (next is! NormalMove) break;
      if (next.from == move.to) {
        gets = targets.contains(next.to) && now.board.roleAt(next.to) != null;
        break;
      }
      now = now.play(next);
    }
    if (!gets) return null;
    int worth(Square s) => after.board.roleAt(s) == Role.king
        ? 99
        : pieceValue(after.board.roleAt(s)!);
    targets.sort((a, b) => worth(b).compareTo(worth(a)));
    final whose = you == null || you == pos.turn ? 'the' : 'your';
    final [a, b, ...] = [for (final s in targets) after.board.roleAt(s)!.name];
    return 'attacks $whose ${a == b ? 'two ${a}s' : '$a and $b'} at once';
  }

  /// What the first move of [line], [move], attacks: a knight or more that its
  /// owner moves away at once, or that is taken later in the line. An attack
  /// that nobody cares about is no reason for anything.
  static String? _attack(
    Position pos,
    Move move,
    List<String> line,
    Side? you,
  ) {
    if (move is! NormalMove) return null;
    final side = pos.turn;
    final after = pos.play(move);
    for (final c in MovePurpose.computeFor(pos, move, you: you)) {
      if (c.topic != 'attack') continue;
      final targets = {
        for (final s in c.squares)
          if (pieceValue(after.board.roleAt(s)!) >= 3) s,
      };
      if (targets.isEmpty) continue;
      var now = after;
      for (final (i, uci) in line.take(maxLine).skip(1).indexed) {
        final next = parseUciMove(now, uci);
        if (next is! NormalMove) break;
        // The attacker is simply taken.
        if (i == 0 && next.to == move.to) return null;
        final ran = i == 0 && targets.contains(next.from);
        final taken =
            now.turn == side &&
            targets.contains(next.to) &&
            now.board.sideAt(next.to) == side.opposite;
        if (ran || taken) return c.thirdPersonBrief;
        // Another piece may stand there later.
        targets.remove(next.from);
        now = now.play(next);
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
      final wins = l.does(yours: you == mover, atOnce: l.plies == 2);
      return 'After $playedSan, $reply '
          '${fork == null ? wins : '$fork and $wins'}.';
    }
    if (threat case final t? when reply != null && wins == null) {
      return 'After $playedSan, $reply $t.';
    }
    if (stuckKing && matesIn == null && wins == null) {
      return 'After $playedSan, ${_who(you)} can no longer castle.';
    }
    return standing(you: you);
  }

  /// "you", "your opponent", "White".
  String _who(Side? you) => mover == you
      ? 'you'
      : you != null
      ? 'your opponent'
      : mover == Side.white
      ? 'White'
      : 'Black';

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
      final wins = w.does(atOnce: w.plies == 1);
      return '$best ${winsByFork == null ? wins : '$winsByFork and $wins'}.';
    }
    if (matedIn != null) return '$best prevents that.';
    if (loses != null && avoids) {
      return saves == null ? '$best avoids that.' : '$best $saves.';
    }
    if (idea != null) return 'A better move was $best: it $idea.';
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
    final other = isYou
        ? 'your opponent'
        : (you != null ? 'you' : 'the other side');
    final worse = '$san made ${isYou ? 'your' : 'the'} position worse.';
    // A small step over a limit is no turn of the game.
    final big = before - after >= _turn - 1e-9;
    bool level(double c) => c >= _level && c <= 1 - _level;
    return switch ((Standing.of(before), Standing.of(after))) {
      (Standing.winning, Standing.equal) when big && level(after) =>
        '$capital $were winning, and after $san the game is about equal.',
      (Standing.winning, Standing.losing) =>
        '$capital $were winning, and after $san $who $are losing.',
      (Standing.equal, Standing.losing) when big && level(before) =>
        'The game was about equal, and after $san $who $are losing.',
      (Standing.equal, Standing.losing) when big =>
        '$san gave $other a clear advantage.',
      (Standing.winning, Standing.winning) =>
        '$capital $are still winning after $san, but by less.',
      (Standing.losing, _) => '$san made a hard position worse.',
      _ => worse,
    };
  }

  /// From here on, winning chances lost may turn the game.
  static const _turn = 0.15;

  /// "About equal" is between this and its mirror image.
  static const _level = 0.40;
}
