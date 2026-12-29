// SPDX-License-Identifier: AGPL-3.0-or-later
// This file follows AccuracyPercent.scala of the Lichess server (lila).
// See THIRD_PARTY.md.

import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

import '../engine/engine_session.dart';
import 'game_profile.dart' show scoreForSide;

/// "Accuracy (app estimate)": how close the user's moves were to the engine's
/// choice, as one number from 0 to 100 per game.
///
/// This follows the method Lichess documents openly
/// (https://lichess.org/page/accuracy). It is **not** chess.com's number:
/// chess.com uses its own formula, so the two will not match exactly. Used
/// for the user's own trend over time, which is what the graph shows.
///
/// For every move of the user's:
/// 1. winning chances before and after the move, in percent, from the mover's
///    side: `50 + 50 * (2 / (1 + exp(-0.00368208 * cp)) - 1)`, where `cp` is
///    the engine score clamped to +-1000 centipawns (a forced mate counts as
///    +-1000);
/// 2. the move's accuracy is
///    `103.1668 * exp(-0.04354 * (before - after)) - 3.1669`, clamped to
///    0..100 (a move that keeps or raises the chances scores 100).
///
/// The game's accuracy is the mean of two averages of the user's move
/// accuracies:
/// * the **volatility-weighted mean**: each move weighs the standard deviation
///   (clamped to 0.5..12) of the winning chances in a sliding window of the
///   game around it, so moves in sharp, swingy moments count more than moves
///   in a calm position (the window is `moves / 10` positions wide, between 2 and 8);
/// * the **harmonic mean**, which punishes a few terrible moves harder than
///   an ordinary mean would (an accuracy under 1 counts as 1, so a move of 0
///   does not divide by zero).
///
/// How the windows are laid out follows Lichess's own code (lila,
/// AccuracyPercent.scala, AGPL-3.0-or-later): see THIRD_PARTY.md.
abstract final class Accuracy {
  /// Winning chances in percent (0..100) for a score of [cp] centipawns, from
  /// the side the score is given for. Clamped to +-1000 centipawns first.
  static double winPercent(int cp) {
    final c = cp.clamp(-1000, 1000);
    return 50 + 50 * (2 / (1 + math.exp(-0.00368208 * c)) - 1);
  }

  /// One move's accuracy, 0..100, from the winning chances (percent, the
  /// mover's side) before and after it.
  static double move(double winBefore, double winAfter) {
    final raw = 103.1668 * math.exp(-0.04354 * (winBefore - winAfter)) - 3.1669;
    return raw.clamp(0.0, 100.0);
  }

  /// The game accuracy of [user] over [evals] (`evals[n]` is the evaluation
  /// of the position after ply `n`, 0 being the start; null while not
  /// analysed), or null when none of the user's moves could be judged. Plies
  /// in [skipPlies] (the opening moves) are left out. [first] made the first move.
  static double? game(
    List<PositionEval?> evals,
    Side user, {
    Set<int> skipPlies = const {},
    Side first = Side.white,
  }) {
    // Winning chances of White at every position, in percent.
    final white = <double?>[
      for (final e in evals)
        e == null ? null : winPercent(scoreForSide(e.score, Side.white).$1),
    ];
    final moves = evals.length - 1;
    if (moves < 1) return null;

    // The volatility weight of each move: the spread of the winning chances
    // in the window of positions around it (positions that were not analysed
    // count as the previous known value).
    final filled = <double>[];
    var last = 50.0;
    for (final w in white) {
      last = w ?? last;
      filled.add(last);
    }
    final size = (moves ~/ 10).clamp(2, 8);
    final windows = <List<double>>[
      for (var i = 0; i < math.max(0, math.min(size, filled.length) - 2); i++)
        filled.sublist(0, math.min(size, filled.length)),
      for (var i = 0; i + size <= filled.length; i++)
        filled.sublist(i, i + size),
    ];

    final accuracies = <double>[];
    final weights = <double>[];
    for (var ply = 1; ply <= moves; ply++) {
      final mover = ply.isOdd ? first : first.opposite;
      if (mover != user || skipPlies.contains(ply)) continue;
      final before = evals[ply - 1];
      final after = evals[ply];
      if (before == null || after == null) continue;
      final winBefore = winPercent(scoreForSide(before.score, user).$1);
      final winAfter = winPercent(scoreForSide(after.score, user).$1);
      accuracies.add(move(winBefore, winAfter));
      final w = ply - 1 < windows.length
          ? _deviation(windows[ply - 1]).clamp(0.5, 12.0)
          : 0.5;
      weights.add(w);
    }
    if (accuracies.isEmpty) return null;

    var sum = 0.0;
    var weightSum = 0.0;
    var inverse = 0.0;
    for (var i = 0; i < accuracies.length; i++) {
      sum += accuracies[i] * weights[i];
      weightSum += weights[i];
      inverse += 1 / math.max(accuracies[i], 1.0);
    }
    final weighted = sum / weightSum;
    final harmonic = accuracies.length / inverse;
    return ((weighted + harmonic) / 2).clamp(0.0, 100.0);
  }

  static double _deviation(List<double> xs) {
    if (xs.isEmpty) return 0;
    final mean = xs.reduce((a, b) => a + b) / xs.length;
    var variance = 0.0;
    for (final x in xs) {
      variance += (x - mean) * (x - mean);
    }
    return math.sqrt(variance / xs.length);
  }
}
