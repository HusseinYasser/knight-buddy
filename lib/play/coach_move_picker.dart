import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

import '../analysis/opening_book.dart';
import '../analysis/sacrifice.dart';
import '../coach/san_line.dart' show parseUciMove;
import '../engine/engine_session.dart';
import '../engine/score.dart';
import 'coach_level.dart';

/// How the coach plays at one level.
///
/// Stockfish's own strength limit starts far above a beginner, so the coach is
/// weakened the way people are weak, not by random moves:
///
/// * it looks less far ahead ([depth]), so it misses longer tactics;
/// * among sensible moves it is not picky ([spread]), but it likes natural
///   ones;
/// * now and then it slips ([slip]): it overlooks a chance or drifts. It never
///   loses material on purpose, always takes back, and never slips twice in a
///   row.
class CoachStyle {
  const CoachStyle({
    required this.spread,
    required this.slip,
    required this.depth,
    required this.lines,
  });

  /// The numbers come from games against Stockfish at its lowest strength
  /// (1320) and between levels, see `coach_strength_test.dart`. An estimate.
  factory CoachStyle.forLevel(int level) {
    final at = level.clamp(CoachLevel.min, CoachLevel.max);
    // From 1300 up, slips fade out faster.
    final strong = (1 - (at - 1300) / 800).clamp(0.0, 1.0);
    return CoachStyle(
      spread: 0.04 * math.exp(-(at - 600) / 1000),
      slip: math.min(0.8, 0.6 * math.exp(-(at - 600) / 700)) * strong,
      depth: at < 1800 ? 8 : 10,
      lines: 60,
    );
  }

  /// How much worse than the best a sensible move may be and still have a
  /// fair chance.
  final double spread;

  /// The chance that a move is a slip.
  final double slip;
  final int depth;
  final int lines;

  /// The most a sensible move gives up: less than a mistake.
  static const sensible = 0.10;

  /// The same in pawns, for positions that are decided anyway, where winning
  /// chances no longer tell a good move from a bad one.
  static const sensiblePawns = 1.5;

  /// The most a slip gives up.
  static const worstSlip = 0.35;

  /// No slips in the first moves: a strange opening looks silly, not weak.
  static const slipsFrom = 10;

  /// Moves (of both sides) between one slip and the next.
  static const slipEvery = 4;
}

/// Chooses the coach's moves.
class CoachMovePicker {
  CoachMovePicker({required this.style, math.Random? random, this.book})
    : _random = random ?? math.Random();

  final CoachStyle style;
  final math.Random _random;

  /// Null: the bundled opening book.
  final OpeningBook? book;

  /// The number of the coach's last slip.
  int? _slippedAt;

  /// Picks from [eval], a search of [pos] with many lines. [ply] is the
  /// number of the move about to be played. Null without a legal move in
  /// [eval]. [lastTo] is where the user's last move landed.
  Move? pick({
    required Position pos,
    required PositionEval eval,
    required int ply,
    Square? lastTo,
  }) {
    final side = pos.turn;
    final options = <_Option>[];
    for (final line in eval.lines) {
      if (line.pv.isEmpty) continue;
      final move = parseUciMove(pos, line.pv.first);
      if (move == null || options.any((o) => o.move == move)) continue;
      options.add(_Option(move, line));
    }
    if (options.isEmpty) return null;

    final top = options.first.line.score;
    final opening = book ?? OpeningBook.current;
    for (final o in options) {
      o.loss = moveCost(top, o.line.score, side);
      o.pawns = _pawns(top, side) - _pawns(o.line.score, side);
      o.material = _materialAfter(pos, o.line.pv);
    }
    // At most a pawn less than now, unless even the best move loses more.
    final keeps = math.min(0, options.first.material) - 1;

    // The best move always counts as sensible, so there is always a choice.
    final sensible = [
      for (final o in options)
        if (o == options.first ||
            (o.material >= keeps &&
                o.loss <= CoachStyle.sensible &&
                o.pawns <= CoachStyle.sensiblePawns))
          o,
    ];
    final best = options.first.move;
    final takesBack = lastTo != null && best is NormalMove && best.to == lastTo;
    final slips =
        !takesBack && _maySlip(ply) && _random.nextDouble() < style.slip
        ? _slips(pos, options, sensible, ply, keeps)
        : const <_Option>[];
    final candidates = slips.isEmpty ? sensible : slips;
    if (slips.isNotEmpty) {
      _slippedAt = ply;
    } else {
      for (final o in sensible) {
        o.weight = math.exp(-o.loss / style.spread);
        if (o != options.first) o.weight *= _natural(pos, o.move, ply);
        if (ply <= 16 &&
            o.loss <= 0.06 &&
            opening.isBook(pos.playUnchecked(o.move).fen)) {
          o.weight *= 8;
        }
      }
    }

    final total = candidates.fold<double>(0, (sum, o) => sum + o.weight);
    var at = _random.nextDouble() * total;
    for (final o in candidates) {
      at -= o.weight;
      if (at <= 0) return o.move;
    }
    return candidates.last.move;
  }

  /// Not right after another slip (a move taken back starts afresh).
  bool _maySlip(int ply) {
    if (ply < CoachStyle.slipsFrom) return false;
    final last = _slippedAt;
    return last == null || ply <= last || ply - last >= CoachStyle.slipEvery;
  }

  /// The chances a person could overlook here, the smaller ones likelier.
  /// Nothing that loses material or leaves a piece to be taken.
  List<_Option> _slips(
    Position pos,
    List<_Option> options,
    List<_Option> sensible,
    int ply,
    int keeps,
  ) {
    final out = <_Option>[];
    for (final o in options) {
      if (sensible.contains(o) ||
          o.loss > CoachStyle.worstSlip ||
          o.material < keeps ||
          sacrificeOf(pos, o.move) != null) {
        continue;
      }
      o.weight = math.exp(-o.loss / 0.12) * _natural(pos, o.move, ply);
      out.add(o);
    }
    return out;
  }
}

/// How likely a person is to think of [move] at all, 0..1: aimless king
/// walks, pieces going home, knights on the rim and early pushes at the edge
/// of the board look odd.
double _natural(Position pos, Move move, int ply) {
  if (move is! NormalMove || pos.isCheck) return 1;
  final piece = pos.board.pieceAt(move.from);
  if (piece == null || pos.board.pieceAt(move.to) != null) return 1;
  final home = piece.color == Side.white ? Rank.first : Rank.eighth;
  final edge = move.to.file == File.a || move.to.file == File.h;
  final early = ply <= 24;
  return switch (piece.role) {
    Role.king => pos.board.queens.isEmpty ? 1 : 0.1,
    Role.pawn => early && (edge || move.to.file == File.g) ? 0.2 : 1,
    Role.rook => early ? 0.3 : 1,
    Role.knight when edge => 0.2,
    _ => move.to.rank == home ? 0.15 : 1,
  };
}

/// What the material balance of the side to move changes by, in points, when
/// [pv] is played.
int _materialAfter(Position pos, List<String> pv) {
  final side = pos.turn;
  final start = _material(pos, side);
  var at = pos;
  for (final uci in pv) {
    final move = parseUciMove(at, uci);
    if (move == null) break;
    at = at.playUnchecked(move);
  }
  return _material(at, side) - start;
}

int _material(Position pos, Side side) {
  var sum = 0;
  for (final (_, piece) in pos.board.pieces) {
    final value = switch (piece.role) {
      Role.pawn => 1,
      Role.knight || Role.bishop => 3,
      Role.rook => 5,
      Role.queen => 9,
      Role.king => 0,
    };
    sum += piece.color == side ? value : -value;
  }
  return sum;
}

/// How much worse [score] is than [best] for [side]: winning chances lost,
/// plus a little for the material itself, so that the coach still tells good
/// from bad when the game is already decided.
double moveCost(Score best, Score score, Side side) {
  final chances = best.winProbabilityFor(side) - score.winProbabilityFor(side);
  final pawns = _pawns(best, side) - _pawns(score, side);
  return math.max(0, chances) + math.max(0, pawns) * 0.012;
}

/// [s] in pawns for [side], a forced mate counting as a great many.
double _pawns(Score s, Side side) {
  final mate = s.mate;
  final double white;
  if (mate == null) {
    white = s.cp!.clamp(-1500, 1500) / 100;
  } else if (mate == 0) {
    white = s.winner == Side.white ? 25 : -25;
  } else {
    // A quicker mate is worth a little more.
    final size = 25 - math.min(mate.abs(), 20) * 0.25;
    white = mate > 0 ? size : -size;
  }
  return side == Side.white ? white : -white;
}

class _Option {
  _Option(this.move, this.line);

  final Move move;
  final EngineLine line;
  double loss = 0;
  double pawns = 0;
  int material = 0;
  double weight = 0;
}
