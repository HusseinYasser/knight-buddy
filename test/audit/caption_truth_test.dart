import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/coach/move_caption.dart';
import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no trade is offered when the piece cannot legally be taken back', () {
    // From a real game: White's king on b1 would take on c1, but the rook on
    // f1 guards the bishop there.
    final caption = const MoveCaptioner(you: Side.black).purposeOnly(
      fenBefore: '2r5/3R1pk1/8/p3R1bp/Ppp1P3/6P1/1PP5/1KN2r2 b - - 0 33',
      uci: 'g5c1',
      mover: Side.black,
    );
    expect(caption!.text, 'You take the knight.');
  });

  test('a real trade still says so', () {
    final caption = const MoveCaptioner(you: Side.white).purposeOnly(
      fenBefore: '3r4/2k5/8/8/8/8/8/K2R4 w - - 0 1',
      uci: 'd1d8',
      mover: Side.white,
    );
    expect(caption!.text, 'You take the rook, offering a trade.');
  });

  test('there is only one king to be attacked by', () {
    final game = ParsedGame.fromPgn(
      '[SetUp "1"]\n[FEN "8/8/8/8/1k5p/8/P7/K7 w - - 0 1"]\n\n1. a3+ Kb3 *',
    );
    PositionEval at(int i, int cp, String best) => PositionEval(
      fen: i == 0 ? game.startFen : game.plies[i - 1].fenAfter,
      bestMove: best,
      lines: [
        EngineLine(multipv: 1, depth: 14, score: Score.cp(cp), pv: [best]),
      ],
    );
    final evals = [at(0, 0, 'a1b2'), at(1, -600, 'h4h3')];
    final caption = const MoveCaptioner(you: Side.white).forPly(
      game: game,
      evals: evals,
      ply: 1,
      review: reviewMove(ply: 1, game: game, evals: evals),
    );
    expect(caption!.text, contains('attacked by the king'));
  });
}
