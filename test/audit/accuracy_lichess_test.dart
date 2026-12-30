// SPDX-License-Identifier: AGPL-3.0-or-later
// This file follows AccuracyPercent.scala of the Lichess server (lila).
// See THIRD_PARTY.md.

import 'dart:math' as math;

import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/learning/accuracy.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lichess's game accuracy written again from its source (lila,
/// AccuracyPercent.scala), without the undocumented "+1" bonus per move.
double lichess(List<int> cps, {required bool white}) {
  double win(int cp) =>
      50 + 50 * (2 / (1 + math.exp(-0.00368208 * cp.clamp(-1000, 1000))) - 1);
  final wins = [for (final c in cps) win(c)];
  final size = ((cps.length - 1) ~/ 10).clamp(2, 8);
  final windows = [
    for (var i = 0; i < math.min(size, wins.length) - 2; i++)
      wins.take(size).toList(),
    for (var i = 0; i + size <= wins.length; i++) wins.sublist(i, i + size),
  ];
  var weighted = 0.0, weights = 0.0, inverse = 0.0, n = 0;
  for (var i = 0; i + 1 < wins.length; i++) {
    if (i.isEven != white) continue;
    final lost = white ? wins[i] - wins[i + 1] : wins[i + 1] - wins[i];
    final acc = lost <= 0
        ? 100.0
        : (103.1668100711649 * math.exp(-0.04354415386753951 * lost) -
                  3.166924740191411)
              .clamp(0.0, 100.0);
    final w = windows[i];
    final mean = w.reduce((a, b) => a + b) / w.length;
    final dev = math.sqrt(
      w.fold(0.0, (s, x) => s + (x - mean) * (x - mean)) / w.length,
    );
    final weight = dev.clamp(0.5, 12.0);
    weighted += acc * weight;
    weights += weight;
    inverse += 1 / math.max(1, acc);
    n++;
  }
  return (weighted / weights + n / inverse) / 2;
}

void main() {
  test('games of every length score what Lichess would give', () {
    final random = math.Random(7);
    for (var moves = 2; moves <= 130; moves++) {
      final cps = [20];
      for (var i = 0; i < moves; i++) {
        final jump = random.nextInt(8) == 0 ? 500 : 60;
        cps.add(cps.last + random.nextInt(2 * jump) - jump);
      }
      final evals = [
        for (final cp in cps)
          PositionEval(
            fen: '',
            lines: [
              EngineLine(
                multipv: 1,
                depth: 14,
                score: Score.cp(cp),
                pv: const [],
              ),
            ],
          ),
      ];
      for (final side in Side.values) {
        expect(
          Accuracy.game(evals, side),
          closeTo(lichess(cps, white: side == Side.white), 0.01),
          reason: '$moves moves, $side',
        );
      }
    }
  });
}
