import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/learning/accuracy.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

PositionEval evScore(Score score) => PositionEval(
  fen: 'x',
  depth: 14,
  bestMove: 'e2e4',
  lines: [
    EngineLine(multipv: 1, depth: 14, score: score, pv: const ['e2e4']),
  ],
);

PositionEval ev(int cpWhite) => evScore(Score.cp(cpWhite));

void main() {
  group('win percent', () {
    test('equal is 50, symmetric, saturating', () {
      expect(Accuracy.winPercent(0), closeTo(50, 1e-9));
      expect(
        Accuracy.winPercent(300) + Accuracy.winPercent(-300),
        closeTo(100, 1e-9),
      );
      expect(Accuracy.winPercent(1000), greaterThan(97));
      expect(Accuracy.winPercent(5000), Accuracy.winPercent(1000));
    });

    test('matches the Lichess value for +100 centipawns (about 59%)', () {
      expect(Accuracy.winPercent(100), closeTo(59.1, 0.2));
    });
  });

  group('move accuracy', () {
    test('keeping the chances (or gaining) is 100', () {
      expect(Accuracy.move(50, 50), closeTo(100, 0.01));
      expect(Accuracy.move(50, 70), 100);
    });

    test('a big drop is low, a small drop is high', () {
      expect(Accuracy.move(80, 20), lessThan(15));
      expect(Accuracy.move(55, 52), greaterThan(85));
      expect(Accuracy.move(50, 0), greaterThanOrEqualTo(0));
    });

    test('the more is lost, the lower the accuracy', () {
      var last = 101.0;
      for (var drop = 0.0; drop <= 100; drop += 5) {
        final a = Accuracy.move(100, 100 - drop);
        expect(a, lessThanOrEqualTo(last));
        last = a;
      }
    });
  });

  group('game accuracy', () {
    // White plays moves 1, 3, 5, ... Black 2, 4, ...
    test('a game of perfect moves scores 100', () {
      final evals = [for (var i = 0; i < 12; i++) ev(i.isEven ? 20 : 20)];
      expect(Accuracy.game(evals, Side.white), closeTo(100, 0.01));
      expect(Accuracy.game(evals, Side.black), closeTo(100, 0.01));
    });

    test('a blunder drags the blunderer down, not the other side', () {
      // White's third move (ply 5) drops the eval from +20 to -600.
      final evals = [
        for (var i = 0; i <= 4; i++) ev(20),
        for (var i = 5; i <= 12; i++) ev(-600),
      ];
      final white = Accuracy.game(evals, Side.white)!;
      final black = Accuracy.game(evals, Side.black)!;
      expect(white, lessThan(black));
      expect(black, greaterThan(90));
      expect(white, lessThan(90));
    });

    test('mates count as +-1000, a mate against you is a huge drop', () {
      final evals = [
        ev(20),
        ev(20),
        ev(20),
        evScore(const Score.mate(-2)),
        evScore(const Score.mate(-1)),
      ];
      expect(Accuracy.game(evals, Side.white)!, lessThan(60));
    });

    test('unanalyzed positions are skipped; nothing judged is null', () {
      expect(Accuracy.game([ev(0)], Side.white), isNull);
      expect(Accuracy.game([ev(0), null, null], Side.white), isNull);
      final partial = [ev(0), ev(0), null, ev(0)];
      expect(Accuracy.game(partial, Side.white), isNotNull);
    });

    test('stays within 0..100 whatever the swings', () {
      final wild = [for (var i = 0; i < 40; i++) ev(i.isEven ? 900 : -900)];
      for (final side in Side.values) {
        final a = Accuracy.game(wild, side)!;
        expect(a, inInclusiveRange(0, 100));
      }
    });
  });
}
