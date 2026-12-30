import 'dart:math';

import 'package:knight_buddy/analysis/opening_book.dart';
import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/play/coach_move_picker.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

PositionEval evalOf(String fen, Map<String, int> white) => PositionEval(
  fen: fen,
  bestMove: white.keys.first,
  depth: 8,
  lines: [
    for (final (i, e) in white.entries.indexed)
      EngineLine(
        multipv: i + 1,
        depth: 8,
        score: Score.cp(e.value),
        pv: [e.key],
      ),
  ],
);

void main() {
  const none = OpeningBook.empty();

  int bestOf(int level, {int n = 1000}) {
    final picker = CoachMovePicker(
      style: CoachStyle.forLevel(level),
      random: Random(1),
      book: none,
    );
    final eval = evalOf(kInitialFEN, {
      'e2e4': 30,
      'a2a3': -70,
      'b2b3': -170,
      'g2g4': -300,
    });
    var best = 0;
    for (var i = 0; i < n; i++) {
      final c = picker.pick(pos: Chess.initial, eval: eval, ply: 30)!;
      if (c.uci == 'e2e4') best++;
    }
    return best;
  }

  test('a higher level finds the best move more often', () {
    final low = bestOf(500);
    final mid = bestOf(1100);
    final high = bestOf(1900);
    printOnFailure('$low $mid $high');
    expect(low, lessThan(mid));
    expect(mid, lessThan(high));
    expect(low, lessThan(550));
    expect(high, greaterThan(950));
  });

  test('the same seed plays the same game', () {
    List<String> run() {
      final p = CoachMovePicker(
        style: CoachStyle.forLevel(600),
        random: Random(5),
        book: none,
      );
      final eval = evalOf(kInitialFEN, {'e2e4': 0, 'd2d4': 0, 'g1f3': 0});
      return [
        for (var i = 0; i < 10; i++)
          p.pick(pos: Chess.initial, eval: eval, ply: 1)!.uci,
      ];
    }

    expect(run(), run());
  });

  // The knight on c3 is attacked by the pawn on d4 and has to move.
  test('a beginner coach does not just leave its pieces', () {
    const fen = '4k3/8/8/8/3p4/2N5/PP6/4K3 w - - 0 1';
    final pos = Chess.fromSetup(Setup.parseFen(fen));
    final eval = evalOf(fen, {
      'c3b5': 250,
      'c3e4': 240,
      'c3d5': 230,
      for (final m in ['a2a3', 'a2a4', 'b2b3', 'b2b4', 'e1e2', 'e1d1', 'e1f1'])
        m: -150,
    });
    final p = CoachMovePicker(
      style: CoachStyle.forLevel(400),
      random: Random(2),
      book: none,
    );
    var left = 0;
    for (var i = 0; i < 1000; i++) {
      final m = p.pick(pos: pos, eval: eval, ply: 1 + 2 * i)!;
      if (!m.uci.startsWith('c3')) left++;
    }
    expect(left, 0);
  });

  test('never hands over the queen, even in a lost game', () {
    // The queen on d4 is attacked by the pawn on e5.
    const fen = 'r3k2r/8/8/4p3/3Q4/8/P7/4K3 w - - 0 1';
    final pos = Chess.fromSetup(Setup.parseFen(fen));
    for (final best in [300, -900]) {
      final p = CoachMovePicker(
        style: CoachStyle.forLevel(400),
        random: Random(4),
        book: none,
      );
      final eval = evalOf(fen, {'d4e5': best, 'a2a3': best - 600});
      for (var i = 0; i < 500; i++) {
        final m = p.pick(pos: pos, eval: eval, ply: 1 + 2 * i)!;
        expect(m.uci, 'd4e5');
      }
    }
  });

  test('never a slip in the first moves', () {
    final p = CoachMovePicker(
      style: CoachStyle.forLevel(400),
      random: Random(3),
      book: none,
    );
    final eval = evalOf(kInitialFEN, {'e2e4': 30, 'd2d4': -170});
    for (var i = 0; i < 300; i++) {
      expect(p.pick(pos: Chess.initial, eval: eval, ply: 1)!.uci, 'e2e4');
    }
  });

  test('always takes back', () {
    // Black has just taken on d5; the pawn on e4 can take back.
    const fen = '4k3/8/8/3n4/4P3/8/PP6/4K3 w - - 0 1';
    final pos = Chess.fromSetup(Setup.parseFen(fen));
    final eval = evalOf(fen, {'e4d5': 300, 'a2a3': 60});
    List<String> play(Square? lastTo) {
      final p = CoachMovePicker(
        style: CoachStyle.forLevel(400),
        random: Random(8),
        book: none,
      );
      return [
        for (var ply = 11; ply < 600; ply += 2)
          p.pick(pos: pos, eval: eval, ply: ply, lastTo: lastTo)!.uci,
      ];
    }

    expect(play(Square.d5), everyElement('e4d5'));
    expect(play(null), contains('a2a3'), reason: 'a chance is overlooked');
  });

  test('a line that loses a piece later on is not a slip', () {
    // a2a3 lets the pawn take the knight one move later.
    const fen = '4k3/8/8/8/3p4/2N5/PP6/4K3 w - - 0 1';
    final pos = Chess.fromSetup(Setup.parseFen(fen));
    final eval = PositionEval(
      fen: fen,
      bestMove: 'c3b5',
      depth: 8,
      lines: const [
        EngineLine(multipv: 1, depth: 8, score: Score.cp(100), pv: ['c3b5']),
        EngineLine(
          multipv: 2,
          depth: 8,
          score: Score.cp(80),
          pv: ['a2a3', 'd4c3'],
        ),
      ],
    );
    final p = CoachMovePicker(
      style: CoachStyle.forLevel(400),
      random: Random(9),
      book: none,
    );
    for (var ply = 11; ply < 600; ply += 2) {
      expect(p.pick(pos: pos, eval: eval, ply: ply)!.uci, 'c3b5');
    }
  });

  test('slips never come close together', () {
    final p = CoachMovePicker(
      style: CoachStyle.forLevel(400),
      random: Random(6),
      book: none,
    );
    // Quiet moves only: nothing is offered, one is simply much worse.
    final eval = evalOf(kInitialFEN, {'e2e4': 30, 'a2a3': -150});
    final slips = <int>[];
    for (var ply = 11; ply < 2000; ply += 2) {
      final m = p.pick(pos: Chess.initial, eval: eval, ply: ply)!;
      if (m.uci == 'a2a3') slips.add(ply);
    }
    expect(slips, isNotEmpty);
    for (var i = 1; i < slips.length; i++) {
      expect(
        slips[i] - slips[i - 1],
        greaterThanOrEqualTo(CoachStyle.slipEvery),
      );
    }
  });

  test('no legal move in the search: no choice', () {
    final p = CoachMovePicker(style: CoachStyle.forLevel(700), book: none);
    expect(
      p.pick(
        pos: Chess.initial,
        eval: evalOf(kInitialFEN, {'e7e5': 0}),
        ply: 1,
      ),
      isNull,
    );
  });

  test('a decided game still tells good from bad', () {
    final small = moveCost(
      const Score.cp(-1200),
      const Score.cp(-1250),
      Side.white,
    );
    final mate = moveCost(
      const Score.cp(-1200),
      const Score.mate(-1),
      Side.white,
    );
    expect(mate, greaterThan(small * 5));
    expect(moveCost(const Score.mate(2), const Score.mate(2), Side.white), 0);
  });
}
