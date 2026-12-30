import 'package:knight_buddy/analysis/opening_book.dart';
import 'package:knight_buddy/engine/engine_scope.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/screens/game_viewer.dart';
import 'package:knight_buddy/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../coach/real_game_fixture.dart';
import '../learning/learning_support.dart';
import '../shell/shell_support.dart' as shell;
import '../support/plain_text.dart';
import 'opening_book_test.dart' show realBook;

/// The viewer on the real game with the real opening book: the first moves are
/// "opening moves" (a neutral label, no "Best move"), the slip is still
/// flagged. Pictures are saved when RENDER_DIR is set.
void main() {
  setUp(() => OpeningBook.current = realBook);
  tearDown(() => OpeningBook.current = const OpeningBook.empty());

  for (final size in const [Size(390, 844), Size(411, 914)]) {
    final tag = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('opening moves in the viewer, plies 1-6 at $tag', (t) async {
      await shell.useRealFonts(t);
      shell.phone(t, size);
      await t.pumpWidget(
        shell.shootable(
          EngineScope(
            startEngine: () async => realGameEngine(),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: knightBuddyTheme(),
              home: GameViewer(game: ParsedGame.fromPgn(realGamePgn)),
            ),
          ),
        ),
      );
      for (var i = 0; i < 8; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await t.pump(const Duration(milliseconds: 200));
      }
      await t.pumpAndSettle();

      // The bubble's title: the review headline, or only the move when the
      // move has no label (opening moves).
      String title() {
        final review = find.byKey(const Key('review-title'));
        if (review.evaluate().isNotEmpty) {
          return plainOf(t.widget<Text>(review));
        }
        return plainOf(t.widget<Text>(find.byKey(const Key('current-move'))));
      }

      Future<String> at(int ply) async {
        await t.ensureVisible(find.byKey(Key('move-$ply')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(Key('move-$ply')));
        await t.pumpAndSettle();
        expect(
          plainOf(t.widget<Text>(find.byKey(const Key('current-move')))),
          startsWith('${(ply + 1) ~/ 2}.'),
        );
        await shell.snapshot(t, 'book-viewer-ply$ply-$tag');
        return title();
      }

      // 1. e4 (best by the engine, but one of many good openings): no label,
      // no mark in the move strip, no repeated sentence.
      final first = await at(1);
      expect(first, isNot(contains('Opening move')));
      expect(first, isNot(contains('Best')));
      expect(find.byKey(const Key('review-title')), findsNothing);
      expect(find.byKey(const Key('board-badge')), findsNothing);
      expect(find.byKey(const Key('coach-badge')), findsNothing);
      expect(find.textContaining('standard opening move'), findsNothing);

      // 1... e5: the same quiet treatment.
      final second = await at(2);
      expect(second, isNot(contains('Opening move')));
      for (final ply in [3, 4, 5, 6, 11, 12, 13, 15, 16]) {
        await at(ply);
      }
      // 2... Nh6 hangs the e5 pawn: judged as ever, with its badges.
      final nh6 = await at(4);
      expect(find.byKey(const Key('board-badge')), findsOneWidget);
      expect(find.byKey(const Key('coach-badge')), findsOneWidget);

      // The full explanation and the filters carry the badges too.
      await t.tap(find.byKey(const Key('coach-bubble')));
      await t.pumpAndSettle();
      await shell.snapshot(t, 'book-viewer-sheet-$tag');
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('options')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await shell.snapshot(t, 'book-viewer-options-$tag');
      expect(nh6, contains('Blunder'));
    });
  }
}
