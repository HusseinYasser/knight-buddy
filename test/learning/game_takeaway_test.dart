import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/learning/game_profile.dart';
import 'package:knight_buddy/learning/game_takeaway.dart';
import 'package:knight_buddy/learning/mistake_tag.dart';

FlaggedMove slip(
  int ply,
  double loss,
  List<MistakeTag> tags, {
  List<String> reply = const [],
  MoveQuality quality = MoveQuality.blunder,
}) => FlaggedMove(
  gameId: 'g',
  ply: ply,
  // White's knight can be taken on e4 after the king steps aside.
  fenBefore: '4k3/8/8/3p4/4N3/8/3P4/K7 w - - 0 1',
  playedUci: 'a1b1',
  bestUci: 'e4c3',
  replyPv: reply,
  evalLossCp: 300,
  winLoss: loss,
  quality: quality,
  isMiss: false,
  tags: tags,
  phase: GamePhase.middlegame,
  color: Side.white,
  timestamp: 0,
);

GameTakeaway takeaway(List<FlaggedMove> moves) => GameTakeaway.of(
  GameProfile(
    id: 'g',
    color: Side.white,
    playedAt: 0,
    userMoves: 30,
    flagged: moves,
  ),
);

void main() {
  const hanging = [MistakeTag.hangingPiece];
  const other = [MistakeTag.other];

  test('the kind of mistake that cost the most is the lesson', () {
    final t = takeaway([
      slip(9, 0.2, hanging),
      slip(15, 0.3, [MistakeTag.missedCapture]),
      slip(21, 0.25, [MistakeTag.blunderedQueen]),
    ]);
    expect(t.lesson, Lesson.protect);
    expect(t.times, 2);
    expect(t.costliest!.ply, 15);
    expect(
      t.text,
      'Twice, your move let your opponent win something. '
      'Before each move, check what your opponent could take or attack after it.',
    );
  });

  test('a small known slip does not explain a game lost by another move', () {
    final t = takeaway([slip(9, 0.1, hanging), slip(21, 0.6, other)]);
    expect(t.lesson, isNull);
    expect(t.costliest!.ply, 21);
    expect(t.title, 'One move to remember');
  });

  test('a piece lost in the engine\'s line counts without a known pattern', () {
    final t = takeaway([
      slip(9, 0.6, other, reply: ['d5e4']),
    ]);
    expect(t.lesson, Lesson.protect);
    expect(t.times, 1);
  });

  test('inaccuracies are not a lesson', () {
    final t = takeaway([
      slip(9, 0.06, hanging, quality: MoveQuality.inaccuracy),
    ]);
    expect(t.mistakes, 0);
    expect(t.costliest, isNull);
    expect(t.title, 'Well played!');
  });

  test('a move with two patterns counts once for each lesson', () {
    final t = takeaway([
      slip(9, 0.4, [MistakeTag.hangingPiece, MistakeTag.blunderedQueen]),
    ]);
    expect(t.times, 1);
    expect(t.text, startsWith('Once, '));
  });

  test('phases and unknown slips never become a lesson', () {
    final taught = {for (final l in Lesson.values) ...l.tags};
    expect(MistakeTag.values.toSet().difference(taught), {
      MistakeTag.openingDevelopment,
      MistakeTag.endgameSlip,
      MistakeTag.other,
    });
  });
}
