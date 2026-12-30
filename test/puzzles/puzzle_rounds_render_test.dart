import 'dart:io';

import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/main.dart';
import 'package:knight_buddy/puzzles/puzzle_library.dart';
import 'package:knight_buddy/puzzles/puzzle_progress_store.dart';
import 'package:knight_buddy/screens/puzzle_solver_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/fake_engine.dart' show likeableEngine;
import '../shell/shell_support.dart' as shell;

/// Pictures of the puzzle rounds with the real pack, saved only when
/// RENDER_DIR is set. The asserts keep them honest in a normal run.
void main() {
  Future<void> shot(WidgetTester t, String name) async {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await t.pump(const Duration(milliseconds: 400));
    await shell.snapshot(t, name);
  }

  for (final size in [const Size(390, 844), const Size(411, 914)]) {
    final tag = '${size.width.toInt()}x${size.height.toInt()}';
    testWidgets('puzzle rounds $tag', (t) async {
      await shell.useRealFonts(t);
      shell.phone(t, size);
      SharedPreferences.setMockInitialValues({});
      final session = AppSession(
        profile: ProfileStore(storage: MemoryProfileStorage()),
        puzzles: PuzzleProgressStore(storage: MemoryPuzzleProgressStorage()),
        library: PuzzleLibrary.ready(
          parsePack(File('assets/puzzles/pack_v3.csv').readAsStringSync())
              .puzzles,
        ),
      );
      await t.pumpWidget(
        shell.shootable(
          KnightBuddyApp(
            autoCatchUp: false,
            startEngine: () async => likeableEngine(),
            session: session,
            splashDuration: Duration.zero,
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('nav-puzzles')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 900));
      await t.scrollUntilVisible(
        find.byKey(const Key('recommended-start-hangingPiece')),
        -200,
        scrollable: find.descendant(
          of: find.byKey(const Key('puzzles-list')),
          matching: find.byType(Scrollable),
        ),
      );
      await shot(t, 'rounds-tab-$tag');

      await t.tap(find.byKey(const Key('recommended-start-hangingPiece')));
      await t.pumpAndSettle();
      expect(find.byType(PuzzleSolverScreen), findsOneWidget);
      await shot(t, 'rounds-solver-$tag');

      // Show the solution ten times to reach the round summary.
      for (var i = 0; i < 10; i++) {
        await t.tap(find.byKey(const Key('puzzle-solution')));
        await t.pump(const Duration(seconds: 8));
        await t.tap(find.byKey(const Key('puzzle-next')));
        await t.pump(const Duration(milliseconds: 300));
      }
      expect(find.byKey(const Key('round-summary')), findsOneWidget);
      await shot(t, 'rounds-summary-$tag');
      expect(t.takeException(), isNull);
    });
  }
}
