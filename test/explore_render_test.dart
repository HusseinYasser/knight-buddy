import 'package:knight_buddy/engine/engine_scope.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/screens/game_viewer.dart';
import 'package:knight_buddy/theme.dart';
import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart' show Move;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'coach/real_game_fixture.dart';
import 'explore_viewer_test.dart' show exploreEngine;
import 'shell/shell_support.dart' as shell;

/// The viewer in the game and in a line, at two phone sizes. The board must
/// not move between the two. Pictures are saved when RENDER_DIR is set.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final size in const [Size(390, 844), Size(411, 914)]) {
    final tag = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('explore mode renders at $tag', (t) async {
      await shell.useRealFonts(t);
      shell.phone(t, size);
      await t.pumpWidget(
        shell.shootable(
          EngineScope(
            startEngine: () async => exploreEngine(),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: knightBuddyTheme(),
              home: GameViewer(game: ParsedGame.fromPgn(realGamePgn)),
            ),
          ),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 10; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await t.pump(const Duration(milliseconds: 100));
        }
        await t.pumpAndSettle();
      }

      await settle();
      await t.tap(find.byKey(const Key('move-4')));
      await settle();
      final boardRect = t.getRect(find.byType(Chessboard));
      await shell.snapshot(t, 'explore_game_$tag');

      // Back before the slip, and the better move instead.
      await t.tap(find.byKey(const Key('move-3')));
      await settle();
      t.widget<Chessboard>(find.byType(Chessboard)).onMove!(
        Move.parse('b8c6')!,
      );
      await settle();
      await t.tap(find.byKey(const Key('explore-play-best')));
      await settle();
      expect(t.getRect(find.byType(Chessboard)), boardRect);
      expect(t.takeException(), isNull);
      await shell.snapshot(t, 'explore_line_$tag');

      // Back on your own move: it has a badge; the engine's replies do not.
      await t.tap(find.byKey(const Key('explore-move-3')));
      await settle();
      expect(t.getRect(find.byType(Chessboard)), boardRect);
      await shell.snapshot(t, 'explore_own_$tag');
    });
  }
}
