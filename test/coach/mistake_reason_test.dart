import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knight_buddy/coach/mistake_reason.dart';

String? say(
  String fen,
  String played,
  String best,
  String reply, {
  int before = 0,
  int after = -500,
  Side? you,
}) {
  final side = Chess.fromSetup(Setup.parseFen(fen)).turn;
  final r = MistakeReason.of(
    fenBefore: fen,
    playedUci: played,
    bestLine: best.split(' '),
    replyLine: reply.split(' '),
    cpBefore: before,
    cpAfter: after,
    you: you ?? side,
  );
  if (r == null || !r.concrete) return null;
  return [r.problem(you: you ?? side), ?r.better(you: you ?? side)].join(' ');
}

void main() {
  test('a queen lost to a check that uncovers an attack', () {
    expect(
      say(
        '8/ppp2k2/8/7Q/6P1/5q1P/P6K/8 b - - 5 33',
        'f7f6',
        'f7e6 h5e8 e6d6 e8d8 d6e6 d8g8 e6d7',
        'g4g5 f6e6 h5f3 e6d6 f3f8 d6d7 g5g6',
        after: -1000,
      ),
      'After Kf6, g5+ wins your queen. Ke6 avoids that.',
    );
  });

  test('a piece that only falls some moves later is not named', () {
    // Bg5 attacks the knight; Black gives the other bishop to save it.
    expect(
      say(
        'r1bqk2r/pppp1p1p/2n2np1/2b1p3/2B1P3/2PP1Q2/PP3PPP/RNB1K1NR b KQkq - 0 6',
        'd7d6',
        'h7h6 g1e2 a7a5 h2h3 d7d6 c1e3 c5e3',
        'c1g5 c8f5 b1d2 e8g8 e4f5 d6d5 f5g6',
        before: -22,
        after: -438,
      ),
      'After d6, Bg5 wins a piece. h6 avoids that.',
    );
  });

  test('says how the better move keeps the piece', () {
    expect(
      say(
        '2r2k2/p2n1p2/7p/3q2p1/8/1N2bP2/PPP3PP/1K1R3R b - - 1 24',
        'd7c5',
        'd5c6 b3a1 d7c5 h1e1 e3f4 g2g3 f4e5',
        'd1d5 c5a4 d5d3 e3b6',
        before: 588,
        after: -555,
      ),
      'After Nc5, Rxd5 wins your queen. Qc6 moves your queen out of danger.',
    );
  });

  test('a rook for a knight is not a whole rook', () {
    expect(
      say(
        'rnq1k2r/1p3pp1/2p4p/p2Pp1nP/2P1P1Pb/PP6/2B1NP2/RQB1K1R1 w Qk - 5 27',
        'c2d1',
        'g1g2 a5a4 c2d1 a4b3 e2g3 g7g6 b1b3',
        'g5f3 e1f1 f3g1 e2g1 b8d7 g1f3 h4e7',
        before: 108,
        after: -28,
      ),
      'After Bd1, Nf3+ attacks your king and rook at once and wins a rook for '
      'a knight. Rg2 avoids that.',
    );
  });

  test('a checkmate is not "wins a pawn"', () {
    const fen = '6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1';
    expect(
      say(fen, 'g1f1', 'a1a8', 'g7g6', before: 1000, after: 500),
      'You are still winning after Kf1, but by less. Ra8# is checkmate.',
    );
  });

  test('a checkmate that was allowed', () {
    const fen = 'rnbqkbnr/pppp1ppp/8/4p3/8/5P2/PPPPP1PP/RNBQKBNR w KQkq - 0 2';
    expect(
      say(fen, 'g2g4', 'e2e4 g8f6', 'd8h4', after: -1000),
      'After g4, Qh4# is checkmate. e4 prevents that.',
    );
  });

  test('a new queen that is taken at once is not a new queen', () {
    final text = say(
      '3r4/1p4k1/p7/6Pp/P4R2/1PPp1b2/5P2/1R3K2 b - - 3 44',
      'f3h1',
      'd3d2 f4f3 d2d1q b1d1 d8d1 f1g2',
      'b1b2',
      before: -186,
    );
    expect(text, isNot(contains('queen')));
    expect(text, contains('d2 wins a rook for a bishop and a pawn.'));
  });

  test('a rook that the engine promotes to is a queen for a person', () {
    MistakeReason reason(String fen, String played, String best) =>
        MistakeReason.of(
          fenBefore: fen,
          playedUci: played,
          bestLine: best.split(' '),
          replyLine: const [],
          cpBefore: 900,
        )!;
    final r = reason(
      '7k/8/1P6/8/8/8/8/K5n1 w - - 0 1',
      'a1a2',
      'b6b7 h8g7 b7b8r g7f7',
    );
    expect(r.followUp.last, 'b7b8q');
    expect(r.better(), 'b7 helps a pawn become a queen.');
    // Here a queen would simply be taken: nothing is won.
    final taken = reason(
      'r4k2/5pq1/2np2pp/4P3/4PQ2/2rB2BP/pp3PP1/3RR1K1 b - - 1 28',
      'g6g5',
      'c3d3 d1d3 d6e5 f4d2 b2b1r d3b3 b1e1',
    );
    expect(taken.better() ?? '', isNot(contains('new queen')));
    // But not where a queen would be stalemate.
    final needed = reason(
      'k7/2P5/3K4/8/8/8/8/8 w - - 0 1',
      'd6d5',
      'd6c6 a8a7 c7c8r',
    );
    expect(needed.better(), isNull);
  });

  test('an even trade wins nothing', () {
    const fen = '3rr1k1/5ppp/8/8/8/8/5PPP/3RR1K1 w - - 0 1';
    expect(say(fen, 'h2h3', 'd1d8 e8d8', 'd8d1 e1d1', after: -20), isNull);
  });

  test('nothing is claimed when the engine does not value the pieces', () {
    const fen = '4k3/8/8/3n4/8/8/8/3RK3 w - - 0 1';
    expect(say(fen, 'e1f1', 'd1d5', 'e8e7', before: 500), contains('a knight'));
    expect(say(fen, 'e1f1', 'd1d5', 'e8e7', before: 0), isNull);
  });

  test('a piece that is lost either way is not the reason', () {
    // The knight on a8 cannot be saved by either king move.
    const fen = 'N3r1k1/8/8/8/8/8/8/6K1 w - - 0 1';
    expect(
      say(fen, 'g1f1', 'g1h1 e8a8', 'e8a8', before: -500, after: -650),
      isNull,
    );
  });

  test('whose move it was is said from the reader\'s side', () {
    String at(Side? you) =>
        MistakeReason.standingText('h3', Side.white, 0.8, 0.5, you: you);
    expect(
      at(Side.white),
      'You were winning, and after h3 the game is about equal.',
    );
    expect(at(Side.black), startsWith('Your opponent was winning'));
    expect(at(null), startsWith('White was winning'));
  });

  test('only the piece that was lost is kept by the better move', () {
    // Qxh5 also protects the pawn on f5, but the bishop is what falls.
    expect(
      say(
        '7r/1p1k1n2/1P6/p1p1BP1q/6p1/1P1P1b2/1NP4Q/4RK2 w - - 1 41',
        'f1g1',
        'h2h5 h8h5 b2c4 h5f5 e5c7 f3d5 f1g1',
        'f7e5 h2h5 h8h5 g1f2 h5f5 f2g3 d7d6',
        before: -2,
        after: -430,
      ),
      'After Kg1, Nxe5 wins a piece. Qxh5 avoids that.',
    );
  });

  test('taking a piece for a pawn in the end is said as it is', () {
    expect(
      say(
        '3rk1nr/2p2p2/1p2p1p1/p5PP/P2n4/N4B2/1p2PP2/3RK2R b k - 1 20',
        'b2b1r',
        'd4f3 e2f3 d8d1 e1d1 h8h5 h1g1 g8e7 d1c2',
        'd1b1 d4f3 e2f3 h8h5 h1h5 g6h5 b1c1 d8d7',
        before: 568,
        after: 345,
      ),
      endsWith('Nxf3+ wins a pawn after the trades.'),
    );
  });

  test('a new queen that is taken at once is no new queen', () {
    expect(
      say(
        '3r4/P7/7k/7b/2pr4/4K3/8/R7 w - - 2 64',
        'a1f1',
        'a7a8q d8a8 a1a8 d4d6 a8c8 h5f7 e3f4 h6g7',
        'd4d3 e3f4 d8f8 f4e5 f8f1 a7a8q f1e1 e5f4',
        before: -369,
        after: -900,
      ),
      endsWith('a8=Q wins a rook for a pawn.'),
    );
  });

  test('a queen for a new queen is not won', () {
    expect(
      say(
        '8/8/2p2PQ1/npk4p/2r1p2K/3b4/6P1/8 w - - 1 50',
        'f6f7',
        'g6g5 c5b4 f6f7 e4e3 h4h5 a5b3 f7f8q c4c5',
        'e4e3 h4g3 d3g6 f7f8q c5b6 f8d8 b6b7 g3f3',
        before: 282,
        after: -377,
      ),
      isNull,
    );
  });

  test('the far end of a line does not hide what is won', () {
    // The pawn on g5 falls at once; what comes ten moves later is guesswork.
    expect(
      say(
        '3r1rk1/8/1pq1p3/2pnP1p1/6Q1/2P4P/PP3P2/2KRR3 w - - 0 31',
        'd1d3',
        'g4g5 g8f7 c3c4 f7e8 g5h5 e8e7 h5h4 e7f7 h4h7 f7e8 h7c2 d5b4 c2b1 '
            'c6g2 a2a3 g2f2',
        'd8d7 g4g5 d7g7 g5h4 f8f4 h4d8 g8h7',
        before: 375,
        after: -188,
      ),
      contains('Qxg5+ wins a pawn.'),
    );
  });

  test('a small step over a limit does not turn the game', () {
    String told(double before, double after) => MistakeReason.standingText(
      'h3',
      Side.white,
      before,
      after,
      you: Side.white,
    );
    expect(told(0.66, 0.55), 'h3 made your position worse.');
    expect(told(0.80, 0.63), 'h3 made your position worse.');
    expect(
      told(0.80, 0.50),
      'You were winning, and after h3 the game is about equal.',
    );
    expect(told(0.38, 0.30), 'h3 made your position worse.');
    expect(told(0.62, 0.30), 'h3 gave your opponent a clear advantage.');
    expect(
      told(0.50, 0.30),
      'The game was about equal, and after h3 you are losing.',
    );
  });

  group('"avoids that" is only said when it is so', () {
    test('not when the same piece falls after the better move too', () {
      // Nxf8 takes the rook whatever Black does.
      expect(
        say(
          '1r3rk1/1p1N2b1/p5bp/2p1ppp1/2PnP3/P4PPP/1P5R/R3KBN1 b Q - 3 25',
          'g8h8',
          'f5e4 d7f8 b8f8 f3e4 g6e4 a1c1 e4c6',
          'd7f8 g7f8 e4f5 g6f5 a1d1 f8d6 h2f2',
          before: 159,
          after: -26,
        ),
        isNull,
      );
    });

    test('nor is the loss itself mentioned then', () {
      // The rook on a1 falls after Ndf2 too.
      expect(
        say(
          '1n2q1k1/4rpb1/1P4p1/r2b3p/4N3/Pp1NQ1PP/6B1/R1B1K2R w KQ - 1 29',
          'e3e2',
          'd3f2 g7a1 e1g1 a5a4 e3d3 d5e4 f2e4',
          'd5e4 e1g1 e4g2 e2g2 g7a1 c1d2 a1d4',
          before: -400,
          after: -620,
        ),
        isNot(contains('wins a rook')),
      );
    });

    test('nor when only one of the pieces is saved', () {
      expect(
        say(
          'r1b1k2r/1pp1b3/p3Pp1p/n6n/P1qPN1Pp/2B2Q1P/2P2P2/1R1R1BK1 b - - 4 25',
          'c4a2',
          'c4d5 c3a5 c8e6 d1e1 h8g8 a5c7 f6f5',
          'd4d5 c8e6 d5e6 a2e6 c3a5 h8g8 g1h1',
          before: -330,
          after: -656,
        ),
        'After Qa2, d5 wins a bishop and a knight for two pawns.',
      );
    });

    test('an even trade is not a loss', () {
      // After Rxa3 the rooks are traded; after Nc5 one is lost.
      expect(
        say(
          '6k1/3n4/pp4p1/r2q2p1/3P1rP1/R3Q2P/1K6/2NR4 b - - 1 53',
          'd7c5',
          'a5a3 e3e8 d7f8 b2a3 f4f3 a3b2 d5c4',
          'a3a5 b6a5 e3e8 f4f8 e8g6 g8h8 g6h6',
          before: 287,
          after: 0,
        ),
        endsWith('Rxa3 avoids that.'),
      );
    });
  });

  test('a double attack is explained', () {
    expect(
      say(
        'rnbqkbnr/pppp1ppp/8/4p2Q/4P3/8/PPPP1PPP/RNB1KBNR b KQkq - 1 2',
        'g7g6',
        'b8c6 f1c4 g7g6 h5f3 g8f6 g1e2 f8g7',
        'h5e5 d8e7 e5h8 b8c6 b1c3 g8f6 d2d3',
        before: -24,
        after: -527,
      ),
      'After g6, Qxe5+ attacks your king and rook at once and wins a rook and '
      'a pawn. Nc6 protects your pawn on e5.',
    );
    expect(
      say(
        '6Q1/3k4/2p5/np3P1p/4p2K/2r5/4b1P1/8 w - - 6 46',
        'g8f7',
        'g8g7 d7d6 g7c3 a5b7 c3g7 e2c4 g7b7',
        'd7d6 f7f6 d6d5 f6c3 a5c4 f5f6 d5e6',
        before: 485,
        after: 262,
      ),
      endsWith('Qg7+ attacks the king and rook at once and wins a rook.'),
    );
  });

  test('a piece that is attacked and falls some moves later counts', () {
    final r = MistakeReason.of(
      fenBefore:
          'r2q1rk1/1p2np2/1np1bbp1/p2pp2p/1PP1P2P/P2PBNP1/N1Q1BP2/2R2RK1 w - - '
          '2 18',
      playedUci: 'd3d4',
      bestLine: 'e3g5 b6d7 c1b1 d8b8 g5f6 d7f6 f3g5'.split(' '),
      replyLine: 'd5e4 f3e5 e7f5'.split(' '),
      you: Side.white,
    );
    expect(r!.idea, 'attacks the bishop on f6');
  });

  test('but not when another piece is taken on that square', () {
    // The rook leaves c6, and a knight that comes there is taken.
    final r = MistakeReason.of(
      fenBefore: '1n4k1/8/2r5/8/8/8/3P3P/3K1B2 w - - 0 1',
      playedUci: 'h2h3',
      bestLine: 'f1g2 g8f7 d2d3 c6d6 d3d4 b8c6 g2c6'.split(' '),
      replyLine: const ['g8f7'],
      you: Side.white,
    );
    expect(r!.idea, isNull);
  });

  group('what a line does, in words', () {
    LineOutcome line(String fen, String moves, Side side) =>
        winsBy(Chess.fromSetup(Setup.parseFen(fen)), moves.split(' '), side)!;

    test('a new queen is made, not won', () {
      const fen = '8/P7/7k/8/8/4K3/8/8 w - - 0 1';
      expect(line(fen, 'a7a8q', Side.white).does(), 'makes a new queen');
      expect(
        line(
          '8/8/P7/7k/8/4K3/8/8 w - - 0 1',
          'a6a7 h5g5 a7a8q',
          Side.white,
        ).does(),
        'helps a pawn become a queen',
      );
    });

    test('the piece that is taken first is the one named', () {
      // The knight falls, then bishops are traded.
      final o = line(
        '4kb2/3p4/2n5/4N3/1B6/8/3P4/4K3 w - - 0 1',
        'e5c6 f8b4 c6b4',
        Side.white,
      );
      expect(o.does(), 'wins a knight');
    });
  });
}
