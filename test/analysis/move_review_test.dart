import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/analysis/opening_book.dart';
import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

// Plies: 1 e2e4, 2 e7e5, 3 g1f3, 4 b8c6.
final game = ParsedGame.fromPgn('1. e4 e5 2. Nf3 Nc6 *');

/// An evaluation of "some position": White's score in centipawns and the
/// engine's preferred move there.
PositionEval ev(int cp, String? best) => PositionEval(
  fen: 'x',
  lines: [EngineLine(multipv: 1, depth: 10, score: Score.cp(cp), pv: const [])],
  bestMove: best,
  depth: 10,
);

List<PositionEval?> evals(List<(int, String?)> list) => [
  for (final (cp, best) in list) ev(cp, best),
];

void main() {
  group('quality', () {
    test('playing the engine\'s move is best, with no loss', () {
      final r = reviewMove(
        ply: 1,
        game: game,
        evals: evals([(30, 'e2e4'), (-20, null)]),
      )!;
      expect(r.quality, MoveQuality.best);
      expect(r.winLoss, 0);
      expect(r.isMiss, isFalse);
      expect(r.playedSan, 'e4');
      expect(r.mover, Side.white);
    });

    test('a different move that loses nothing is excellent, not best', () {
      final r = reviewMove(
        ply: 1,
        game: game,
        evals: evals([(30, 'd2d4'), (30, null)]),
      )!;
      expect(r.quality, MoveQuality.excellent);
    });

    test('a score that rises after the move does not make it best', () {
      final r = reviewMove(
        ply: 1,
        game: game,
        evals: evals([(30, 'd2d4'), (55, null)]),
      )!;
      expect((r.winLoss, r.quality), (0, MoveQuality.excellent));
    });

    PositionEval mate(int n, String? best) => PositionEval(
      fen: 'x',
      lines: [
        EngineLine(multipv: 1, depth: 10, score: Score.mate(n), pv: const []),
      ],
      bestMove: best,
    );
    MoveQuality first(PositionEval before, PositionEval after) =>
        reviewMove(ply: 1, game: game, evals: [before, after])!.quality;

    test('while being mated only the engine\'s move is best', () {
      expect(first(mate(-3, 'd2d4'), mate(-2, null)), MoveQuality.excellent);
      expect(first(mate(-3, 'e2e4'), mate(-3, null)), MoveQuality.best);
      // Lost without a mate in sight: the same.
      expect(first(ev(-900, 'd2d4'), ev(-900, null)), MoveQuality.excellent);
    });

    test('a mate as fast is best, a slower one is excellent', () {
      expect(first(mate(4, 'd2d4'), mate(3, null)), MoveQuality.best);
      expect(first(mate(4, 'd2d4'), mate(4, null)), MoveQuality.excellent);
      expect(first(mate(4, 'd2d4'), mate(9, null)), MoveQuality.excellent);
    });

    test('checkmate is best even when the engine named another move', () {
      final fool = ParsedGame.fromPgn('1. f3 e5 2. g4 Qh4# *');
      final r = reviewMove(
        ply: 4,
        game: fool,
        evals: [
          for (var i = 0; i < 3; i++) ev(0, null),
          mate(-2, 'b8c6'),
          const PositionEval(
            fen: 'x',
            lines: [
              EngineLine(
                multipv: 1,
                depth: 0,
                score: Score.checkmate(Side.black),
                pv: [],
              ),
            ],
          ),
        ],
      )!;
      expect(r.quality, MoveQuality.best);
    });

    test('castling is recognised as the engine\'s move', () {
      final g = ParsedGame.fromPgn('1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. O-O *');
      final r = reviewMove(
        ply: 7,
        game: g,
        evals: [
          for (var i = 0; i < 6; i++) ev(0, null),
          ev(30, 'e1g1'),
          ev(10, null),
        ],
        book: const OpeningBook.empty(),
      )!;
      expect((r.quality, r.winLoss), (MoveQuality.best, 0));
    });

    test('a tiny loss is excellent, not best', () {
      final r = reviewMove(
        ply: 1,
        game: game,
        evals: evals([(30, 'd2d4'), (20, null)]),
      )!;
      expect(r.quality, MoveQuality.excellent);
      expect(r.isGoodMove, isTrue);
      expect(r.bestMoveUci, 'd2d4');
    });

    test('a small loss is good', () {
      final r = reviewMove(
        ply: 1,
        game: game,
        evals: evals([(30, 'd2d4'), (0, null)]),
      )!;
      expect(r.quality, MoveQuality.good);
    });

    test('inaccuracy, mistake and blunder by winning chances lost', () {
      MoveQuality q(int afterCp) => reviewMove(
        ply: 1,
        game: game,
        evals: evals([(30, 'd2d4'), (afterCp, null)]),
      )!.quality;
      expect(q(-45), MoveQuality.inaccuracy); // loses ~7 points
      expect(q(-100), MoveQuality.mistake); // ~12 points
      expect(q(-250), MoveQuality.blunder); // ~24 points
    });

    test('the limits are 2, 5, 10 and 20 points, each opening the next', () {
      expect(qualityForLoss(0), MoveQuality.excellent);
      expect(qualityForLoss(0.0001), MoveQuality.excellent);
      expect(qualityForLoss(0.02), MoveQuality.excellent);
      expect(qualityForLoss(0.0201), MoveQuality.good);
      expect(qualityForLoss(0.0499), MoveQuality.good);
      expect(qualityForLoss(0.05), MoveQuality.inaccuracy);
      expect(qualityForLoss(0.0999), MoveQuality.inaccuracy);
      expect(qualityForLoss(0.10), MoveQuality.mistake);
      expect(qualityForLoss(0.1999), MoveQuality.mistake);
      expect(qualityForLoss(0.20), MoveQuality.blunder);
      // Rounding in the last bit does not move a limit.
      expect(qualityForLoss(0.6 - 0.5), MoveQuality.mistake);
      expect(qualityForLoss(0.7 - 0.5), MoveQuality.blunder);
    });

    test('an opening move can never hide an inaccuracy', () {
      expect(ReviewThresholds.bookLoss, lessThan(ReviewThresholds.inaccuracy));
    });

    test('works for Black, whose chances are the mirror of White\'s', () {
      // After 1.e4 White is +30 (Black 47%). Black's e5 lets White reach +300.
      final r = reviewMove(
        ply: 2,
        game: game,
        evals: evals([(0, null), (30, 'c7c5'), (300, null)]),
      )!;
      expect(r.mover, Side.black);
      expect(r.quality, MoveQuality.blunder);
      expect(r.playedSan, 'e5');
    });

    test('returns null until both positions are analyzed', () {
      expect(
        reviewMove(
          ply: 1,
          game: game,
          evals: [ev(30, 'e2e4'), null, null, null, null],
        ),
        isNull,
      );
      expect(
        reviewMove(
          ply: 2,
          game: game,
          evals: [null, ev(30, 'x'), ev(0, null), null, null],
        ),
        isNotNull,
      );
    });
  });

  group('misses', () {
    test('letting a winning position slip is a miss', () {
      // White is clearly winning (+500) and plays a move leaving only +100.
      final r = reviewMove(
        ply: 1,
        game: game,
        evals: evals([(500, 'd2d4'), (100, null)]),
      )!;
      expect(r.isMiss, isTrue);
      expect(r.quality, MoveQuality.blunder);
      // Still ahead, so it shows as a chance missed, not as a blunder.
      expect(r.mark, MoveMark.miss);
    });

    test('not punishing an opponent mistake is a miss', () {
      // Black's ply-2 move was a mistake (White goes +30 -> +300), but White
      // then plays on at only +100 although +300 was available.
      final r = reviewMove(
        ply: 3,
        game: game,
        evals: evals([(0, null), (30, 'x'), (300, 'd2d4'), (100, null)]),
      )!;
      expect(r.isMiss, isTrue);
      expect(r.quality, MoveQuality.mistake);
      expect(r.mark, MoveMark.miss);
    });

    test('a mistake with no opportunity behind it is not a miss', () {
      final r = reviewMove(
        ply: 1,
        game: game,
        evals: evals([(30, 'd2d4'), (-250, null)]),
      )!;
      expect(r.quality, MoveQuality.blunder);
      expect(r.mark, MoveMark.blunder);
      expect(r.isMiss, isFalse);
    });

    test('a small slip while winning is not a miss', () {
      // +500 -> +400: still winning, and a small loss.
      final r = reviewMove(
        ply: 1,
        game: game,
        evals: evals([(500, 'd2d4'), (400, null)]),
      )!;
      expect(r.isMiss, isFalse);
    });

    test('a big slip that still leaves a won game is not a miss', () {
      // +900 -> +400: loses over 10 points, but 81% is still winning.
      final r = reviewMove(
        ply: 1,
        game: game,
        evals: evals([(900, 'd2d4'), (400, null)]),
      )!;
      expect(r.winLoss, greaterThan(ReviewThresholds.miss));
      expect(r.isMiss, isFalse);
      expect(r.mark, MoveMark.mistake);
    });

    test('no real chance after the opponent\'s mistake: not a miss', () {
      // Black's mistake only brought White back from -300 to -50.
      final r = reviewMove(
        ply: 3,
        game: game,
        evals: evals([(0, null), (-300, 'x'), (-50, 'd2d4'), (-250, null)]),
      )!;
      expect(r.quality, MoveQuality.mistake);
      expect(r.isMiss, isFalse);
    });

    test('a win thrown into a lost game shows as the blunder it is', () {
      final r = reviewMove(
        ply: 1,
        game: game,
        evals: evals([(500, 'd2d4'), (-500, null)]),
      )!;
      expect(r.isMiss, isTrue);
      expect(r.mark, MoveMark.blunder);
    });

    test('playing the best move is never a miss', () {
      final r = reviewMove(
        ply: 1,
        game: game,
        evals: evals([(500, 'e2e4'), (100, null)]),
      )!;
      expect(r.isMiss, isFalse);
      expect(r.quality, MoveQuality.best);
    });

    test('missing a forced mate is a blunder and a miss', () {
      final mate = PositionEval(
        fen: 'x',
        lines: const [
          EngineLine(multipv: 1, depth: 12, score: Score.mate(2), pv: []),
        ],
        bestMove: 'd1h5',
        depth: 12,
      );
      final r = reviewMove(ply: 1, game: game, evals: [mate, ev(0, null)])!;
      expect(r.quality, MoveQuality.blunder);
      expect(r.isMiss, isTrue);
    });
  });

  group('sanForUci', () {
    const start = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';

    test('converts a normal move', () {
      expect(sanForUci(start, 'g1f3'), 'Nf3');
    });

    test('understands the engine\'s castling notation', () {
      expect(sanForUci('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1', 'e1g1'), 'O-O');
      expect(
        sanForUci('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1', 'e1c1'),
        'O-O-O',
      );
    });

    test('returns null for illegal or garbage input', () {
      expect(sanForUci(start, 'e1e5'), isNull);
      expect(sanForUci(start, 'zzzz'), isNull);
      expect(sanForUci('not a fen', 'e2e4'), isNull);
    });
  });
}
