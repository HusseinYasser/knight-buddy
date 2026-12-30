import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/coach/move_caption.dart';
import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/learning/game_profile.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

/// A game that starts from a position with Black to move at move 20. Black's
/// ...h6 is level, White's Kf1 then throws a winning position away.
const pgn =
    '[White "w"]\n[Black "b"]\n[SetUp "1"]\n'
    '[FEN "6k1/5ppp/8/8/8/8/q4PPP/3QR1K1 b - - 0 20"]\n[Result "0-1"]\n\n'
    '20... h6 21. Kf1 Kh7 0-1';

List<PositionEval> evalsFor(ParsedGame game, List<int> cp) => [
  for (var i = 0; i <= game.plies.length; i++)
    PositionEval(
      fen: i == 0 ? game.startFen : game.plies[i - 1].fenAfter,
      depth: 14,
      bestMove: null,
      lines: [
        EngineLine(multipv: 1, depth: 14, score: Score.cp(cp[i]), pv: const []),
      ],
    ),
];

void main() {
  final game = ParsedGame.fromPgn(pgn);
  final evals = evalsFor(game, const [500, 500, -500, -500]);

  test('the first move belongs to the side that is to move', () {
    final reviews = [
      for (var p = 1; p <= 3; p++)
        reviewMove(ply: p, game: game, evals: evals)!,
    ];
    expect(
      [for (final r in reviews) r.mover],
      [Side.black, Side.white, Side.black],
    );
    expect(reviews[1].quality, MoveQuality.blunder);
    expect(reviews[0].winLoss, 0);
    expect(reviews[2].winLoss, 0);
  });

  test('the caption speaks of the side that moved', () {
    final caption = const MoveCaptioner(you: Side.white).forPly(
      game: game,
      evals: evals,
      ply: 2,
      review: reviewMove(ply: 2, game: game, evals: evals),
    );
    expect(caption!.tone, CaptionTone.problem);
    expect(caption.text, isNot(contains('opponent')));
  });

  test('the profile counts each player\'s own moves', () {
    final white = buildGameProfile(game: game, evals: evals, user: Side.white);
    final black = buildGameProfile(game: game, evals: evals, user: Side.black);
    expect(white.userMoves, 1);
    expect(white.counts!.blunder, 1);
    expect(white.accuracy, lessThan(20));
    expect(black.userMoves, 2);
    expect(black.counts!.blunder, 0);
    expect(black.accuracy, closeTo(100, 0.01));
  });

  test('moves are numbered as in the game', () {
    expect(game.moveNumberOf(1), 20);
    expect(game.moveNumberOf(2), 21);
    expect(game.moveNumberOf(3), 21);
    final usual = ParsedGame.fromPgn('1. e4 e5 2. Nf3 *');
    expect([for (var p = 1; p <= 3; p++) usual.moveNumberOf(p)], [1, 1, 2]);
    expect(usual.moverOf(1), Side.white);
    expect(usual.moverOf(2), Side.black);
  });
}
