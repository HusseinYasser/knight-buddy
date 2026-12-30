import 'package:knight_buddy/learning/mistake_tag.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:flutter_test/flutter_test.dart';

import '../coach/real_game_fixture.dart';

/// The real 29-move game, analysed on a phone, run through the tagger. Each
/// expectation was checked by hand against the position.
void main() {
  final game = ParsedGame.fromPgn(realGamePgn);
  final evals = realGameEvals();

  Map<int, List<MistakeTag>> flagged() {
    final out = <int, List<MistakeTag>>{};
    for (var ply = 1; ply <= game.plies.length; ply++) {
      final context = MoveContext.fromAnalysis(
        game: game,
        evals: evals,
        ply: ply,
      )!;
      final tags = tagMistake(context);
      if (tags.isNotEmpty) out[ply] = tags;
    }
    return out;
  }

  test('only the moves the review flagged are tagged', () {
    expect(flagged().keys, [3, 4, 7, 9, 11, 12, 13]);
  });

  test('4...Nh6 left the e5 pawn for Qxe5+: a hanging pawn', () {
    expect(flagged()[4], [MistakeTag.hangingPiece]);
  });

  test('6...Qe5 is an opening slip no pattern explains: said plainly', () {
    expect(flagged()[12], [MistakeTag.openingDevelopment]);
  });

  test('7.f4?? let ...Qxc7 take the undefended queen', () {
    expect(flagged()[13], [MistakeTag.blunderedQueen]);
  });

  test('6.f3 left the c2 pawn for ...Qxc2: a hanging pawn', () {
    expect(flagged()[11], [MistakeTag.hangingPiece]);
  });

  test('the mate-in-2 that was only played slower is not flagged', () {
    // 14...Bxa3 keeps a forced mate (in 3 instead of 2): it stays "best".
    expect(flagged().containsKey(28), isFalse);
  });
}
