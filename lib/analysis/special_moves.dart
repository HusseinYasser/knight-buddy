import 'package:dartchess/dartchess.dart';

import '../engine/engine_session.dart';
import '../models/parsed_game.dart';
import 'move_review.dart';
import 'sacrifice.dart';

/// The limits for great and brilliant moves, on the same 0..1 scale of winning
/// chances as [ReviewThresholds].
abstract final class SpecialThresholds {
  /// The move may lose at most this much against the engine's choice.
  static const double nearBest = ReviewThresholds.excellent;

  /// The only good move: every other move loses at least this much.
  static const double onlyMove = ReviewThresholds.mistake;

  /// When the move only takes the chance a mistake gave, the other moves must
  /// still lose at least this much: more than the noise of the search.
  static const double clearlyWorse = ReviewThresholds.inaccuracy;

  /// Won anyway: when another move keeps this much, nothing was special.
  static const double won = ReviewThresholds.winning;

  /// Lost anyway: no move is great when even the best leaves less than this.
  static const double lost = 1 - won;

  /// A sacrifice must leave the mover at least level.
  static const double level = 0.50;
}

/// How the game stands for one side: the bands a great move is critical
/// between. "Winning" starts where a chance does for a miss
/// ([ReviewThresholds.chance], nearly two pawns up), so the move that takes a
/// chance is great exactly where letting it go can be a miss. Losing is the
/// mirror image. We do not adjust for the player's rating.
enum Standing {
  losing,
  equal,
  winning;

  static Standing of(double winChance) => winChance >= ReviewThresholds.chance
      ? winning
      : winChance <= 1 - ReviewThresholds.chance
      ? losing
      : equal;
}

/// Why a move is great or brilliant.
class SpecialMove {
  const SpecialMove(
    this.mark, {
    required this.otherWinChance,
    this.sacrificed,
    this.punishes = false,
  });

  /// [MoveMark.great] or [MoveMark.brilliant].
  final MoveMark mark;

  /// The mover's winning chances with the best of the other moves.
  final double otherWinChance;

  /// The piece given up by a brilliant move.
  final Role? sacrificed;

  /// A great move that takes the chance the opponent's last move gave.
  final bool punishes;
}

/// The move under review with what the checks below need to know about it.
class _Case {
  _Case(this.review, this.game, this.evals)
    : ply = review.ply,
      move = game.plies[review.ply - 1].move,
      before = _at(game, review.ply - 1),
      previous = _lastFree(game, review.ply - 2);

  final MoveReview review;
  final ParsedGame game;
  final List<PositionEval?> evals;
  final int ply;
  final Move move;
  final Position before;

  /// The position after the mover's previous move that was not a check: the
  /// last time the opponent was free to take what they liked.
  final Position? previous;

  static Position? _lastFree(ParsedGame game, int n) {
    for (; n >= 0; n -= 2) {
      final pos = _at(game, n);
      if (!pos.isCheck) return pos;
    }
    return null;
  }

  static Position _at(ParsedGame game, int n) => Chess.fromSetup(
    Setup.parseFen(n == 0 ? game.startFen : game.plies[n - 1].fenAfter),
  );

  bool get hasChoice =>
      before.legalMoves.values.fold<int>(0, (n, to) => n + to.size) > 1;

  bool get isCheckmate => before.playUnchecked(move).isCheckmate;

  bool get takesBack {
    if (ply < 2) return false;
    final theirs = game.plies[ply - 2];
    final (a, b) = (theirs.move, move);
    return theirs.san.contains('x') &&
        a is NormalMove &&
        b is NormalMove &&
        a.to == b.to;
  }

  /// Taking something that was simply there to take.
  late final bool winsMaterial = captureGain(before, move) > 0;

  /// Where the mover stood before the opponent's last move, when that move was
  /// a mistake that put the mover in a better band; null otherwise.
  late final Standing? chanceFrom = () {
    if (ply < 2) return null;
    final loss = winChancesLost(ply - 1, game, evals);
    if (loss == null || loss < ReviewThresholds.mistake) return null;
    final was = Standing.of(
      evals[ply - 2]!.score.winProbabilityFor(review.mover),
    );
    return was.index < Standing.of(review.bestWinChance).index ? was : null;
  }();

  late final Offer? offer = sacrificeOf(before, move, previous: previous);

  bool get sacrifices =>
      review.playedWinChance >= SpecialThresholds.level && offer != null;

  bool get couldBeGreat =>
      review.bestWinChance >= SpecialThresholds.lost &&
      !takesBack &&
      !isCheckmate &&
      (!winsMaterial || chanceFrom != null);
}

/// Whether the engine should also score the second-best move of the position
/// before the reviewed one: the move played was its first choice, and it is
/// great or brilliant if the other moves are clearly worse. False when that
/// was done already, so asking twice never costs a second search.
///
/// [review] is the ordinary verdict on the move.
bool needsSecondLook({
  required MoveReview review,
  required ParsedGame game,
  required List<PositionEval?> evals,
}) {
  final eval = evals[review.ply - 1]!;
  if (eval.secondLook || eval.lines.length > 1) return false;
  final c = _Case(review, game, evals);
  if (review.isBook || review.bestMoveUci != c.move.uci) return false;
  return c.hasChoice && (c.couldBeGreat || c.sacrifices);
}

/// Whether the reviewed move is great or brilliant, or null.
///
/// *Brilliant*: a sound sacrifice of a piece (see [sacrificeOf]) that leaves
/// the mover at least level, when no other move was winning anyway.
///
/// *Great*: the engine's first choice, critical to the outcome. Either the
/// only good move (every other one loses [SpecialThresholds.onlyMove]), or the
/// one that takes the chance the opponent's mistake just gave: it moved the
/// game from losing to equal or from equal to winning (see [Standing]), and no
/// other move keeps that. Never a recapture; taking a piece that was left
/// hanging only counts as taking such a chance.
///
/// chess.com describes both only in general terms; these are our own rules in
/// the same spirit.
SpecialMove? specialMove({
  required MoveReview review,
  required ParsedGame game,
  required List<PositionEval?> evals,
}) {
  if (review.isBook || review.winLoss > SpecialThresholds.nearBest) return null;
  final eval = evals[review.ply - 1]!;
  final playedBest = review.bestMoveUci == game.plies[review.ply - 1].move.uci;

  // The best of the other moves: the engine's first choice when that was not
  // played, else its second, if it was asked for one.
  final double other;
  if (!playedBest) {
    other = review.bestWinChance;
  } else if (eval.lines.length > 1) {
    other = eval.lines[1].score.winProbabilityFor(review.mover);
  } else {
    return null;
  }
  if (other >= SpecialThresholds.won) return null;

  final c = _Case(review, game, evals);
  if (!c.hasChoice) return null;
  if (c.sacrifices) {
    return SpecialMove(
      MoveMark.brilliant,
      otherWinChance: other,
      sacrificed: c.offer!.role,
    );
  }

  if (!playedBest || !c.couldBeGreat) return null;
  // By both searches: before the move, and after it.
  bool losesAtLeast(double limit) =>
      review.bestWinChance - other >= limit &&
      review.playedWinChance - other >= limit;
  final now = Standing.of(review.bestWinChance);
  final punishes =
      c.chanceFrom != null &&
      losesAtLeast(SpecialThresholds.clearlyWorse) &&
      Standing.of(other).index < now.index &&
      Standing.of(review.playedWinChance) == now;
  final only = !c.winsMaterial && losesAtLeast(SpecialThresholds.onlyMove);
  return only || punishes
      ? SpecialMove(MoveMark.great, otherWinChance: other, punishes: punishes)
      : null;
}
