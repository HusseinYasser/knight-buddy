import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/coach/move_caption.dart';
import 'package:knight_buddy/theme.dart';
import 'package:knight_buddy/widgets/coach_dialogue.dart';
import 'package:knight_buddy/widgets/coach_says.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell/shell_support.dart' as shell;

/// Pictures of coach text with piece icons, saved only when RENDER_DIR is set.
void main() {
  const review = MoveReview(
    ply: 13,
    mover: Side.white,
    playedSan: 'Nxe5',
    quality: MoveQuality.blunder,
    isMiss: false,
    winLoss: 0.31,
    bestWinChance: 0.62,
    playedWinChance: 0.31,
    bestMoveUci: 'g1f3',
  );
  const caption = MoveCaption(
    'You took the pawn with Nxe5, but Qxe5+ wins the knight. Bxe5 was also '
    'possible, and Nf3 would have kept things safe.',
    CaptionTone.problem,
  );

  Widget page(Widget child) => shell.shootable(
    MaterialApp(
      theme: knightBuddyTheme(),
      home: Scaffold(
        body: SafeArea(
          child: Padding(padding: const EdgeInsets.only(top: 40), child: child),
        ),
      ),
    ),
  );

  for (final mover in [Side.white, Side.black]) {
    testWidgets('viewer bubble and details sheet, ${mover.name}', (t) async {
      await shell.useRealFonts(t);
      t.view.physicalSize = const Size(390 * 3, 844 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        page(
          Column(
            children: [
              CoachDialogue(
                moveLabel: '7. Nxe5',
                hint: '',
                review: MoveReview(
                  ply: review.ply,
                  mover: mover,
                  playedSan: review.playedSan,
                  quality: review.quality,
                  isMiss: review.isMiss,
                  winLoss: review.winLoss,
                  bestWinChance: review.bestWinChance,
                  playedWinChance: review.playedWinChance,
                  bestMoveUci: review.bestMoveUci,
                ),
                bestSan: 'Nf3',
                caption: caption,
                mover: mover,
              ),
              const SizedBox(height: 24),
              CoachSays(
                title: 'The solution',
                text: '1. Qxf7+ Kd8 2. Qf8+ Re8 3. Nxe5',
                mover: Side.white,
                movesInTurn: true,
              ),
            ],
          ),
        ),
      );
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull);
      expect(find.byKey(const Key('san-icon-N')), findsWidgets);
      await shell.snapshot(t, 'san-bubble-${mover.name}');

      await t.tap(find.byKey(const Key('coach-bubble')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await shell.snapshot(t, 'san-sheet-${mover.name}');
    });
  }
}
