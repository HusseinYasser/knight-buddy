import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

/// An engine evaluation, always from **White's** point of view.
///
/// Either a centipawn score or a forced mate. For mates, a positive number is
/// "White mates in N" and a negative one is "Black mates in N".
class Score {
  const Score.cp(int this.cp) : mate = null, winner = null;

  /// [n] must be non-zero; use [Score.checkmate] for a finished game.
  const Score.mate(int n) : cp = null, mate = n, winner = null;

  /// The game is over: [winner] has checkmated the other side.
  const Score.checkmate(Side this.winner) : cp = null, mate = 0;

  final int? cp;
  final int? mate;
  final Side? winner;

  bool get isMate => mate != null;

  /// Same evaluation seen from the other side.
  Score get negated {
    if (winner != null) return Score.checkmate(winner!.opposite);
    if (mate != null) return Score.mate(-mate!);
    return Score.cp(-cp!);
  }

  /// White's chance of winning in [0, 1], using Lichess' logistic model.
  /// See https://lichess.org/page/accuracy
  double get whiteWinProbability {
    if (mate != null) {
      final whiteWins = mate == 0 ? winner == Side.white : mate! > 0;
      return whiteWins ? 1.0 : 0.0;
    }
    return 0.5 + 0.5 * (2 / (1 + math.exp(-0.00368208 * cp!)) - 1);
  }

  /// [side]'s chance of winning in [0, 1].
  double winProbabilityFor(Side side) =>
      side == Side.white ? whiteWinProbability : 1 - whiteWinProbability;

  /// Short text such as `+0.34`, `-1.20`, `#3` or `1-0`.
  String get display {
    if (winner != null) return winner == Side.white ? '1-0' : '0-1';
    if (mate != null) return mate! > 0 ? '#$mate' : '#${-mate!}';
    final pawns = cp! / 100;
    return '${pawns >= 0 ? '+' : '-'}${pawns.abs().toStringAsFixed(2)}';
  }

  @override
  bool operator ==(Object other) =>
      other is Score &&
      other.cp == cp &&
      other.mate == mate &&
      other.winner == winner;

  @override
  int get hashCode => Object.hash(cp, mate, winner);

  @override
  String toString() => 'Score($display)';
}
