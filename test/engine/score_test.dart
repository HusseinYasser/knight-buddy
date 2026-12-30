import 'package:knight_buddy/engine/score.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('display formatting', () {
    expect(const Score.cp(34).display, '+0.34');
    expect(const Score.cp(-120).display, '-1.20');
    expect(const Score.cp(0).display, '+0.00');
    expect(const Score.mate(3).display, '#3');
    expect(const Score.mate(-2).display, '#2');
    expect(const Score.checkmate(Side.white).display, '1-0');
    expect(const Score.checkmate(Side.black).display, '0-1');
  });

  test('negation flips the point of view', () {
    expect(const Score.cp(50).negated, const Score.cp(-50));
    expect(const Score.mate(2).negated, const Score.mate(-2));
    expect(
      const Score.checkmate(Side.white).negated,
      const Score.checkmate(Side.black),
    );
  });

  test('win probability is symmetric and bounded', () {
    expect(const Score.cp(0).whiteWinProbability, closeTo(0.5, 1e-9));
    final up = const Score.cp(200).whiteWinProbability;
    final down = const Score.cp(-200).whiteWinProbability;
    expect(up, greaterThan(0.5));
    expect(up + down, closeTo(1.0, 1e-9));
    expect(const Score.mate(4).whiteWinProbability, 1.0);
    expect(const Score.mate(-4).whiteWinProbability, 0.0);
    expect(const Score.checkmate(Side.black).whiteWinProbability, 0.0);
  });
}
