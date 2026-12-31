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

  test('a rook for a bishop is not a whole rook', () {
    expect(
      say(
        'r3r1k1/ppp2B2/6p1/4N2p/P3Q3/8/2PK2PP/7q b - - 0 24',
        'g8f8',
        'g8h8 f7e8 a8e8 e4g6 e8e5 g6h6 h8g8',
        'f7e8 a8e8 e4f3 f8e7 f3f7 e7d6 f7e8',
        after: -328,
      ),
      'After Kf8, Bxe8 wins a rook for a bishop. Kh8 avoids that.',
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
    expect(r.better(), 'b7 wins a new queen.');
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
}
