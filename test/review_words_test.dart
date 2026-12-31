import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/screens/review/review_words.dart';

void main() {
  test('a finished game has a result and no depth', () {
    final mate = PositionEval.over(
      'rnb1kbnr/pppp1ppp/8/4p3/6Pq/5P2/PPPPP2P/RNBQKBNR w KQkq - 1 3',
      const Score.checkmate(Side.black),
    );
    expect(engineSummary(mate), 'Eval 0-1');
  });
}
