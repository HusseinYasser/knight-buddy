import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/coach/move_caption.dart';
import 'package:knight_buddy/play/coach_chat.dart';

MoveReview review(MoveQuality quality) => MoveReview(
  ply: 1,
  mover: Side.white,
  playedSan: 'Ne1',
  isMiss: false,
  quality: quality,
  winLoss: 0.3,
  bestWinChance: 0.6,
  playedWinChance: 0.3,
);

void main() {
  test('a mistake is explained in the words of the review, and no more', () {
    final said = CoachChat.about(
      review(MoveQuality.blunder),
      caption: const MoveCaption(
        'After Ne1, Bg5 attacks your queen on f4. A better move was Bg4.',
        CaptionTone.problem,
      ),
      bestSan: 'Bg4',
      bestDoes: 'gives check',
    );
    expect(
      said!.text,
      'After Ne1, Bg5 attacks your queen on f4. A better move was Bg4.',
    );
    expect(said.isWarning, isTrue);
  });

  test('without an explanation nothing is made up', () {
    expect(
      CoachChat.about(review(MoveQuality.mistake), bestSan: 'Bg4'),
      isNull,
    );
  });

  test('protection is only mentioned where it matters', () {
    // The pawn attacks the queen: what protects her makes no difference.
    expect(
      CoachChat.does(
        '4k3/8/8/3q4/8/2P5/8/4K3 w - - 0 1',
        'c3c4',
        you: Side.black,
      ),
      'attacks your queen on d5',
    );
  });

  test('a protected piece that is still lost is no reason', () {
    // The rook on h5 is attacked by a knight, a cheaper piece, and Kg6 does not
    // change that.
    expect(
      CoachChat.does(
        '8/6k1/8/7r/5N2/8/8/4K3 b - - 0 1',
        'g7h6',
        you: Side.black,
      ),
      isNull,
    );
  });
}
