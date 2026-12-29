import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

import '../engine/engine_session.dart';
import '../engine/score.dart';
import '../models/parsed_game.dart';
import 'opening_book.dart';
import 'special_moves.dart';

/// How good a move was, from the loss in the mover's winning chances
/// compared with the engine's best move (see [ReviewThresholds]). [best] is
/// kept for the engine's own move (or a checkmate as fast): another move that
/// loses nothing is [excellent]. [book] is a
/// standard opening move that is not a real error: neither praised nor counted
/// (see [OpeningBook]).
///
/// Saved by name: do not rename.
enum MoveQuality { best, excellent, good, inaccuracy, mistake, blunder, book }

/// The one verdict shown for a move, as a badge and a label. It is the
/// [MoveQuality], except that a missed chance that did not leave the mover
/// clearly worse shows as [miss], and that a few best or excellent moves are
/// [great] or [brilliant] (see [specialMove]).
enum MoveMark {
  brilliant,
  great,
  best,
  excellent,
  good,
  inaccuracy,
  mistake,
  miss,
  blunder,
}

/// The engine's verdict on one move that was played.
class MoveReview {
  const MoveReview({
    required this.ply,
    required this.mover,
    required this.playedSan,
    required this.quality,
    required this.isMiss,
    required this.winLoss,
    required this.bestWinChance,
    required this.playedWinChance,
    this.bestMoveUci,
    this.special,
  });

  /// 1-based half-move number this review is about.
  final int ply;
  final Side mover;
  final String playedSan;
  final MoveQuality quality;

  /// The mover had a clear chance (a winning position, or an opponent
  /// mistake to punish) and let most of it go.
  final bool isMiss;

  /// Winning chances lost versus the best move, in [0, 1].
  final double winLoss;

  /// Mover's winning chances had they played the best move / the move played.
  final double bestWinChance;
  final double playedWinChance;

  /// The engine's preferred move in UCI notation (written like the move played
  /// when it is the same one), null if the game was over.
  final String? bestMoveUci;

  /// Why this is a great or brilliant move; null for all others.
  final SpecialMove? special;

  /// Best, or good enough that it lost under 5 points of winning chances.
  bool get isGoodMove =>
      quality == MoveQuality.best ||
      quality == MoveQuality.excellent ||
      quality == MoveQuality.good;

  /// What to show for this move; null for an opening move, which stays
  /// unmarked.
  MoveMark? get mark {
    if (isBook) return null;
    if (special case final s?) return s.mark;
    if (isMiss && playedWinChance >= ReviewThresholds.stillInTheGame) {
      return MoveMark.miss;
    }
    return markForQuality(quality);
  }

  /// A standard opening move (see [OpeningBook]).
  bool get isBook => quality == MoveQuality.book;

  bool get isMistakeOrWorse =>
      quality == MoveQuality.mistake || quality == MoveQuality.blunder;
}

/// The badge for a [quality] on its own; null for an opening move.
MoveMark? markForQuality(MoveQuality quality) => switch (quality) {
  MoveQuality.best => MoveMark.best,
  MoveQuality.excellent => MoveMark.excellent,
  MoveQuality.good => MoveMark.good,
  MoveQuality.inaccuracy => MoveMark.inaccuracy,
  MoveQuality.mistake => MoveMark.mistake,
  MoveQuality.blunder => MoveMark.blunder,
  MoveQuality.book => null,
};

/// Limits, as winning chances lost on a 0..1 scale (0.10 = 10 percentage
/// points). They are chess.com's published ones (support.chess.com article
/// 8572705); unlike chess.com we do not adjust for the player's rating.
///
/// For comparison, Lichess flags at 0.1 / 0.2 / 0.3 on a -1..1 scale, which is
/// 0.05 / 0.10 / 0.15 on this one.
abstract final class ReviewThresholds {
  /// Up to this much lost is an excellent move.
  static const double excellent = 0.02;

  /// An opening move may lose at most this much (about 50 centipawns in an
  /// equal position) to stay an "opening move"; more is judged as any move.
  /// Below [inaccuracy], so an opening move never hides an error.
  static const double bookLoss = 0.045;
  static const double inaccuracy = 0.05;
  static const double mistake = 0.10;
  static const double blunder = 0.20;

  /// Minimum loss for a lost opportunity to count as a miss: a mistake's.
  static const double miss = mistake;

  /// "Winning" for the purpose of a miss: winning chances at or above this. A
  /// move that leaves the mover still winning has missed nothing.
  static const double winning = 0.80;

  /// After an opponent's mistake, the best move must reach at least this much
  /// (nearly two pawns up) for there to have been a chance to miss.
  static const double chance = 0.65;

  /// A miss that leaves less than this is shown as the error it is (usually a
  /// blunder), not as a miss.
  static const double stillInTheGame = 0.40;
}

/// The class of a move, other than the engine's own, that lost [loss] of the
/// mover's winning chances. Never [MoveQuality.best]: a loss of zero says that
/// the scores were level (or both hopeless), not that the move was the best.
MoveQuality qualityForLoss(double loss) {
  // Winning chances are differences of doubles: do not let the last bit
  // decide a limit.
  bool atLeast(double limit) => loss >= limit - 1e-9;
  if (atLeast(ReviewThresholds.blunder)) return MoveQuality.blunder;
  if (atLeast(ReviewThresholds.mistake)) return MoveQuality.mistake;
  if (atLeast(ReviewThresholds.inaccuracy)) return MoveQuality.inaccuracy;
  if (loss > ReviewThresholds.excellent + 1e-9) return MoveQuality.good;
  return MoveQuality.excellent;
}

/// Whether [bestUci], as printed by the engine for [fenBefore], is the move
/// [played]. (Castling is e1g1 for the engine and e1h1 here.)
bool _isEngineMove(String fenBefore, String? bestUci, Move played) {
  if (bestUci == null) return false;
  if (bestUci == played.uci) return true;
  // Only castling is written in two ways: from the same square, both times.
  if (played is! NormalMove || !bestUci.startsWith(played.from.name)) {
    return false;
  }
  try {
    final best = NormalMove.fromUci(bestUci);
    final pos = Chess.fromSetup(Setup.parseFen(fenBefore));
    return pos.normalizeMove(best) == played;
  } on Object {
    return false;
  }
}

/// In how many moves [side] checkmates by force, 0 when it is on the board;
/// null without a forced mate.
int? _mateFor(Score score, Side side) {
  if (score.winner != null) return score.winner == side ? 0 : null;
  final mate = score.mate;
  if (mate == null) return null;
  final own = side == Side.white ? mate : -mate;
  return own > 0 ? own : null;
}

/// Reviews the move at [ply] using the evaluations before and after it.
/// Returns null while either position hasn't been analyzed yet.
///
/// `evals[n]` is the evaluation of the position after ply `n` (0 = start).
///
/// Great moves and most brilliant ones need the engine's second-best move
/// ([needsSecondLook]); without it they are just the best move. With [specials]
/// off no move is great or brilliant.
MoveReview? reviewMove({
  required int ply,
  required ParsedGame game,
  required List<PositionEval?> evals,
  OpeningBook? book,
  bool specials = true,
}) {
  final loss = winChancesLost(ply, game, evals);
  if (loss == null) return null;

  final before = evals[ply - 1]!;
  final mover = game.moverOf(ply);
  final played = game.plies[ply - 1];

  final playedBest = _isEngineMove(
    game.fenBefore(ply),
    before.bestMove,
    played.move,
  );
  final winLoss = playedBest ? 0.0 : loss;
  final bestWin = before.score.winProbabilityFor(mover);
  final playedWin = evals[ply]!.score.winProbabilityFor(mover);

  // A checkmate, or a forced one that comes just as soon, is as good as the
  // engine's move.
  final mateBefore = _mateFor(before.score, mover);
  final mateAfter = _mateFor(evals[ply]!.score, mover);
  final matesInTime =
      mateAfter == 0 ||
      (mateBefore != null && mateAfter != null && mateAfter < mateBefore);

  var quality = playedBest || matesInTime
      ? MoveQuality.best
      : qualityForLoss(winLoss);

  // A move into standard opening play that is no real error is just an
  // opening move: there are many equally good ways to start a game.
  if (winLoss <= ReviewThresholds.bookLoss &&
      (book ?? OpeningBook.current).isBook(played.fenAfter)) {
    quality = MoveQuality.book;
  }

  // The opponent's previous move, if it was a mistake we could have punished.
  final opponentLoss = ply >= 2 ? winChancesLost(ply - 1, game, evals) : null;
  final opponentErred =
      opponentLoss != null && opponentLoss >= ReviewThresholds.mistake;

  final hadChance =
      bestWin >= ReviewThresholds.winning ||
      (opponentErred && bestWin >= ReviewThresholds.chance);
  final isMiss =
      hadChance &&
      winLoss >= ReviewThresholds.miss &&
      playedWin < ReviewThresholds.winning;

  MoveReview verdict(SpecialMove? special) => MoveReview(
    ply: ply,
    mover: mover,
    playedSan: played.san,
    quality: quality,
    isMiss: isMiss,
    winLoss: winLoss,
    bestWinChance: bestWin,
    playedWinChance: playedWin,
    bestMoveUci: playedBest ? played.move.uci : before.bestMove,
    special: special,
  );
  final plain = verdict(null);
  if (!specials) return plain;
  final special = specialMove(review: plain, game: game, evals: evals);
  return special == null ? plain : verdict(special);
}

/// Winning chances the mover of [ply] lost versus the engine's best move, or
/// null if the positions around it aren't analyzed yet.
double? winChancesLost(int ply, ParsedGame game, List<PositionEval?> evals) {
  final before = evals[ply - 1];
  final after = evals[ply];
  if (before == null || after == null) return null;
  final played = game.plies[ply - 1].move;
  if (_isEngineMove(game.fenBefore(ply), before.bestMove, played)) return 0;
  final mover = game.moverOf(ply);
  return math.max(
    0.0,
    before.score.winProbabilityFor(mover) -
        after.score.winProbabilityFor(mover),
  );
}

/// Converts a UCI move (as printed by the engine) to SAN in the position
/// [fen], e.g. `g1f3` -> `Nf3`. Handles castling's different notation.
/// Returns null if the move can't be applied.
String? sanForUci(String fen, String uci) {
  try {
    final pos = Chess.fromSetup(Setup.parseFen(fen));
    var move = Move.parse(uci);
    if (move is NormalMove) move = pos.normalizeMove(move);
    if (move == null || !pos.isLegal(move)) return null;
    return pos.makeSan(move).$2;
  } on Object {
    return null;
  }
}
