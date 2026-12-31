import 'package:knight_buddy/coach/move_caption.dart';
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
}
