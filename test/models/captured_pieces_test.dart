import 'package:knight_buddy/data/sample_pgn.dart';
import 'package:knight_buddy/models/captured_pieces.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

const startFen = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';

void main() {
  test('nothing captured at the start', () {
    final c = CapturedPieces.fromFen(startFen);
    expect(c.capturedBy(Side.white), isEmpty);
    expect(c.capturedBy(Side.black), isEmpty);
    expect(c.advantageOf(Side.white), 0);
    expect(c.advantageOf(Side.black), 0);
  });

  test('a pawn capture makes the capturer +1', () {
    // 1. e4 d5 2. exd5
    final c = CapturedPieces.fromFen(
      'rnbqkbnr/ppp1pppp/8/3P4/8/8/PPPP1PPP/RNBQKBNR b KQkq - 0 2',
    );
    expect(c.capturedBy(Side.white), [Role.pawn]);
    expect(c.capturedBy(Side.black), isEmpty);
    expect(c.advantageOf(Side.white), 1);
    expect(c.advantageOf(Side.black), 0);
  });

  test('captured pieces are listed cheapest first, per capturing side', () {
    // Black is missing a pawn and the queen; White is missing a knight.
    final c = CapturedPieces.fromFen(
      'rnb1kbnr/pppppp1p/8/8/8/8/PPPPPPPP/R1BQKBNR w KQkq - 0 1',
    );
    expect(c.capturedBy(Side.white), [Role.pawn, Role.queen]);
    expect(c.capturedBy(Side.black), [Role.knight]);
    // White: +1 pawn +9 queen -3 knight => net 7 ahead.
    expect(c.advantageOf(Side.white), 7);
    expect(c.advantageOf(Side.black), 0);
  });

  test('being ahead is reported for Black too', () {
    // White lost a rook.
    final c = CapturedPieces.fromFen(
      'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/1NBQKBNR w Kkq - 0 1',
    );
    expect(c.capturedBy(Side.black), [Role.rook]);
    expect(c.advantageOf(Side.black), 5);
    expect(c.advantageOf(Side.white), 0);
  });

  test('a promoted pawn is not shown as captured, and counts as material', () {
    // White's h-pawn became a second queen: 7 pawns, 2 queens.
    final c = CapturedPieces.fromFen(
      'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPQ/RNBQKBNR w KQkq - 0 1',
    );
    expect(c.capturedBy(Side.black), isEmpty);
    // +9 for the extra queen, -1 for the missing pawn.
    expect(c.advantageOf(Side.white), 8);
  });

  test('matches the captures in the final position of the Opera Game', () {
    final game = ParsedGame.fromPgn(samplePgn);
    final c = CapturedPieces.fromFen(game.plies.last.fenAfter);
    // White took: e5, b5 and b5 pawns, the d7 knight, f3 bishop, d7 rook.
    expect(c.capturedBy(Side.white), [
      Role.pawn,
      Role.pawn,
      Role.pawn,
      Role.knight,
      Role.bishop,
      Role.rook,
    ]);
    // Black took: one pawn, two knights, a bishop, a rook and the queen.
    expect(c.capturedBy(Side.black), [
      Role.pawn,
      Role.knight,
      Role.knight,
      Role.bishop,
      Role.rook,
      Role.queen,
    ]);
    // White lost 24 points of material, Black 14: Black is 10 ahead on the
    // board, yet White just delivered mate.
    expect(c.advantageOf(Side.black), 10);
    expect(c.advantageOf(Side.white), 0);
  });
}
