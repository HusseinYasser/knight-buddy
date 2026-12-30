import 'package:knight_buddy/analysis/analysis_cache.dart';
import 'package:knight_buddy/analysis/analysis_cache_scope.dart';
import 'package:knight_buddy/engine/engine_scope.dart';
import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/screens/game_viewer.dart';
import 'package:knight_buddy/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../shell/shell_support.dart' as shell;
import '../support/plain_text.dart';

/// Great and brilliant moves in the viewer, on Morphy's opera game with the
/// scores close to what Stockfish gives. Pictures are saved when RENDER_DIR is
/// set.
void main() {
  final game = ParsedGame.fromPgn(
    '[White "Morphy"] [Black "Duke Karl"] 1. e4 e5 2. Nf3 d6 3. d4 Bg4 '
    '4. dxe5 Bxf3 5. Qxf3 dxe5 6. Bc4 Nf6 7. Qb3 Qe7 8. Nc3 c6 9. Bg5 b5 '
    '10. Nxb5 cxb5 11. Bxb5+ Nbd7 12. O-O-O Rd8 13. Rxd7 Rxd7 14. Rd1 Qe6 *',
  );

  /// The engine agrees with every move; two have a clearly worse runner-up.
  final evals = <PositionEval?>[
    for (var i = 0; i <= game.plies.length; i++)
      PositionEval(
        fen: i == 0 ? game.startFen : game.plies[i - 1].fenAfter,
        bestMove: i < game.plies.length ? game.plies[i].move.uci : 'b5d7',
        depth: 14,
        secondLook: true,
        lines: [
          EngineLine(
            multipv: 1,
            depth: 14,
            score: Score.cp(i < 14 ? 40 : (i < 20 ? 350 : 580)),
            pv: const [],
          ),
          EngineLine(
            multipv: 2,
            depth: 14,
            score: Score.cp(switch (i) {
              18 => 124,
              26 => 180,
              _ => i < 14 ? 30 : (i < 20 ? 340 : 570),
            }),
            pv: const [],
          ),
        ],
      ),
  ];

  for (final size in const [Size(390, 844), Size(411, 914)]) {
    final tag = '${size.width.toInt()}x${size.height.toInt()}';
    testWidgets('great and brilliant at $tag', (t) async {
      await shell.useRealFonts(t);
      shell.phone(t, size);
      final cache = MemoryAnalysisCache();
      await cache.save(game, 14, evals);
      await t.pumpWidget(
        shell.shootable(
          EngineScope(
            startEngine: () => throw StateError('no engine needed'),
            child: AnalysisCacheScope(
              cache: cache,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: knightBuddyTheme(),
                home: GameViewer(game: game),
              ),
            ),
          ),
        ),
      );
      // Let the piece pictures load.
      for (var i = 0; i < 5; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await t.pump();
      }
      await t.pumpAndSettle();

      Future<(String, String)> at(int ply) async {
        await t.ensureVisible(find.byKey(Key('move-$ply')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(Key('move-$ply')));
        await t.pumpAndSettle();
        return (
          plainOf(t.widget<Text>(find.byKey(const Key('review-title')))),
          plainOf(t.widget<Text>(find.byKey(const Key('move-caption')))),
        );
      }

      final (sacTitle, sacText) = await at(19);
      expect(sacTitle, 'Nxb5: Brilliant move');
      expect(sacText, contains('You offer your knight'));
      await shell.snapshot(t, 'special-brilliant-$tag');

      final (title, text) = await at(27);
      expect(title, 'Rd1: Great move');
      expect(text, 'The only good move here: all others are clearly worse.');
      await shell.snapshot(t, 'special-great-$tag');
      await t.tap(find.byKey(const Key('coach-bubble')));
      await t.pumpAndSettle();
      expect(
        plainOf(t.widget<Text>(find.byKey(const Key('review-detail')))),
        contains('the next best move leaves'),
      );
      await shell.snapshot(t, 'special-sheet-$tag');
    });
  }
}
