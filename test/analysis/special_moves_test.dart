import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/analysis/opening_book.dart';
import 'package:knight_buddy/analysis/opening_book_key.dart';
import 'package:knight_buddy/analysis/sacrifice.dart';
import 'package:knight_buddy/analysis/special_moves.dart';
import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

Position at(String fen) => Chess.fromSetup(Setup.parseFen(fen));

Role? sacrificed(String fen, String uci, {String? previous}) {
  final pos = at(fen);
  final move = pos.normalizeMove(NormalMove.fromUci(uci));
  expect(pos.isLegal(move), isTrue, reason: '$uci in $fen');
  return sacrificeOf(
    pos,
    move,
    previous: previous == null ? null : at(previous),
  )?.role;
}

PositionEval ev(int cp, String? best, {int? second}) => PositionEval(
  fen: 'x',
  bestMove: best,
  depth: 14,
  secondLook: second != null,
  lines: [
    EngineLine(multipv: 1, depth: 14, score: Score.cp(cp), pv: const []),
    if (second != null)
      EngineLine(multipv: 2, depth: 14, score: Score.cp(second), pv: const []),
  ],
);

/// Reviews the last move of [pgn]. Scores are White's, in centipawns: [prior]
/// before the opponent's last move, [before] and [second] for the best two
/// moves, [after] once the move is played (by default the engine's own).
MoveReview last(
  String pgn, {
  required int before,
  int? second,
  int? prior,
  int? after,
  bool isBest = true,
  OpeningBook book = const OpeningBook.empty(),
}) {
  final game = ParsedGame.fromPgn(pgn);
  final n = game.plies.length;
  return reviewMove(
    ply: n,
    game: game,
    evals: [
      for (var i = 0; i < n - 1; i++) ev(prior ?? before, null),
      ev(before, isBest ? game.plies.last.move.uci : 'a1a1', second: second),
      ev(after ?? before, null),
    ],
    book: book,
  )!;
}

void main() {
  group('a sacrifice', () {
    test('is a piece given up in earnest', () {
      // Morphy's 10.Nxb5 and 16.Qb8+ (Paris, 1858).
      expect(
        sacrificed(
          'rn2kb1r/p3qppp/2p2n2/1p2p1B1/2B1P3/1QN5/PPP2PPP/R3K2R w KQkq - 0 10',
          'c3b5',
        ),
        Role.knight,
      );
      expect(
        sacrificed(
          '4kb1r/p2n1ppp/4q3/4p1B1/4P3/1Q6/PPP2PPP/2KR4 w k - 0 16',
          'b3b8',
        ),
        Role.queen,
      );
      // Bxh7+: a bishop for a pawn.
      expect(
        sacrificed(
          'rnbq1rk1/pppnbppp/4p3/3pP3/3P4/2NB1N2/PPP2PPP/R1BQK2R w KQ - 0 7',
          'd3h7',
        ),
        Role.bishop,
      );
    });

    test('may be a piece left where it can be taken', () {
      // Legal's 5.Nxe5 leaves the queen on d1.
      expect(
        sacrificed(
          'rn1qkbnr/ppp2p1p/3p2p1/4p3/2B1P1b1/2N2N2/PPPP1PPP/R1BQK2R w KQkq - 0 5',
          'f3e5',
        ),
        Role.queen,
      );
    });

    test('is not a trade, a pawn or a rook for a minor piece', () {
      // 4.Bxc6 in the Ruy Lopez.
      expect(
        sacrificed(
          'r1bqkbnr/1ppp1ppp/p1n5/1B2p3/4P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 0 4',
          'b5c6',
        ),
        isNull,
      );
      // 2.f4, the King's Gambit pawn.
      expect(
        sacrificed(
          'rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2',
          'f2f4',
        ),
        isNull,
      );
      // Rxf6 gxf6.
      expect(
        sacrificed('6k1/5ppp/5n2/8/5R2/8/5PPP/6K1 w - - 0 1', 'f4f6'),
        isNull,
      );
    });

    test('is not a piece that was lost anyway', () {
      // The knight in the corner cannot be saved.
      expect(sacrificed('Nk6/pp6/8/8/8/8/5PPP/6K1 w - - 0 1', 'h2h3'), isNull);
    });

    test('is not made again by leaving the piece there', () {
      const before = '6k1/5ppp/8/8/3p4/2N5/5PPP/6K1 w - - 0 2';
      const then = '6k1/5ppp/8/8/3p4/2N5/5PPP/6K1 b - - 0 1';
      expect(sacrificed(before, 'g2g3'), Role.knight);
      expect(sacrificed(before, 'g2g3', previous: then), isNull);
    });
  });

  group('great', () {
    // Black's only good answer to the threat on f7.
    const only = '1. e4 e5 2. Qh5 Nc6 3. Bc4 g6 *';

    test('is the only good move', () {
      final r = last(only, before: 0, second: 900);
      expect(r.mark, MoveMark.great);
      expect(r.quality, MoveQuality.best);
      expect(r.isGoodMove, isTrue);
      expect(r.special!.punishes, isFalse);
    });

    test('needs the second look, and a clear gap', () {
      expect(last(only, before: 0).mark, MoveMark.best);
      expect(last(only, before: 0, second: 90).mark, MoveMark.best);
      expect(last(only, before: 0, second: 120).mark, MoveMark.great);
    });

    test('is not given when the engine preferred another move', () {
      final r = last(only, before: 0, second: 900, isBest: false);
      expect(r.mark, MoveMark.excellent);
    });

    test('is not given when won or lost either way', () {
      expect(last(only, before: -1500, second: -400).mark, MoveMark.best);
      expect(last(only, before: 400, second: 1500).mark, MoveMark.best);
    });

    test('is never an opening move, a recapture or a forced move', () {
      final game = ParsedGame.fromPgn(only);
      final keys = bookKeyOfFen(game.plies.last.fenAfter);
      expect(
        last(only, before: 0, second: 900, book: OpeningBook.parse(keys)).mark,
        isNull,
      );
      expect(
        last('1. e4 d5 2. exd5 Qxd5 *', before: 0, second: 300).mark,
        MoveMark.best,
      );
      // 1...Kg8 is the only legal move.
      expect(
        last(
          '[SetUp "1"] [FEN "7k/8/3Q2K1/8/8/8/8/8 w - - 0 1"] '
          '1. Qf6+ Kg8 *',
          before: 0,
          second: 900,
        ).mark,
        MoveMark.best,
      );
    });

    // 2...Nh6 leaves the pawn on e5.
    const chance = '1. e4 e5 2. Qh5 Nh6 3. Qxe5+ *';

    test('is the one move that takes the chance a mistake gave', () {
      final r = last(chance, prior: 0, before: 250, second: 120);
      expect(r.mark, MoveMark.great);
      expect(r.special!.punishes, isTrue);
      // From losing to level counts as well.
      expect(
        last(chance, prior: -300, before: 0, second: -200).mark,
        MoveMark.great,
      );
    });

    test('is not just taking what hangs', () {
      // No mistake before it.
      expect(
        last(chance, prior: 250, before: 250, second: 0).mark,
        MoveMark.best,
      );
      // Another move keeps the win too.
      expect(
        last(chance, prior: 0, before: 350, second: 200).mark,
        MoveMark.best,
      );
      // The mistake did not change how the game stands.
      expect(
        last(chance, prior: 200, before: 500, second: 100).mark,
        MoveMark.best,
      );
    });

    test('a chance is winning exactly where a miss begins', () {
      expect(Standing.of(ReviewThresholds.chance), Standing.winning);
      expect(Standing.of(ReviewThresholds.chance - 0.01), Standing.equal);
      expect(Standing.of(1 - ReviewThresholds.chance), Standing.losing);
    });
  });

  group('brilliant', () {
    const legal = '1. e4 e5 2. Nf3 d6 3. Bc4 Bg4 4. Nc3 g6 5. Nxe5 *';

    test('is a sound sacrifice', () {
      final r = last(legal, before: 170, second: 60);
      expect(r.mark, MoveMark.brilliant);
      expect(r.special!.sacrificed, Role.queen);
    });

    test('may be another move than the engine\'s, if just as good', () {
      final r = last(legal, before: 170, isBest: false);
      expect(r.mark, MoveMark.brilliant);
      expect(r.quality, MoveQuality.excellent);
      expect(
        last(legal, before: 170, after: 100, isBest: false).mark,
        isNot(MoveMark.brilliant),
      );
    });

    test('is not given when worse afterwards, or winning anyway', () {
      expect(last(legal, before: -100, second: -110).mark, MoveMark.best);
      expect(last(legal, before: 900, second: 500).mark, MoveMark.best);
    });

    test('a sacrifice that keeps nothing is simply an error', () {
      final r = last(legal, before: 170, after: -600, isBest: false);
      expect(r.mark, MoveMark.blunder);
    });
  });

  test('the second look is asked for once, and only where it matters', () {
    final game = ParsedGame.fromPgn('1. e4 e5 2. Qh5 Nc6 3. Bc4 g6 *');
    bool needs(PositionEval before) {
      final evals = <PositionEval?>[
        for (var i = 0; i < 5; i++) ev(0, null),
        before,
        ev(0, null),
      ];
      final review = reviewMove(ply: 6, game: game, evals: evals)!;
      return needsSecondLook(review: review, game: game, evals: evals);
    }

    expect(needs(ev(0, 'g7g6')), isTrue);
    expect(needs(ev(0, 'g7g6', second: 10)), isFalse);
    expect(needs(ev(0, 'd8e7')), isFalse, reason: 'not the best move');
    // The engine had no second move to give: still not asked again.
    final asked = ev(0, 'g7g6').withSecondLine(ev(0, null));
    expect(asked.lines, hasLength(1));
    expect(needs(asked), isFalse);
  });
}
