import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/main.dart';
import 'package:knight_buddy/puzzles/own_puzzle_builder.dart';
import 'package:knight_buddy/puzzles/puzzle_judge.dart';
import 'package:knight_buddy/puzzles/puzzle_progress_store.dart';
import 'package:knight_buddy/screens/puzzle_solver_screen.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/fake_engine.dart' show likeableEngine;
import '../shell/shell_support.dart' as shell;
import 'puzzles_support.dart';
import 'puzzles_tab_test.dart' show realProfile, storeWith;

/// Pictures of the puzzle screens, saved only when RENDER_DIR is set. The
/// asserts keep them honest in a normal run.
void main() {
  Future<void> shot(WidgetTester t, String name) async {
    // Let the pictures (pieces, coach) decode before the photo is taken.
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await t.pump(const Duration(milliseconds: 400));
    await shell.snapshot(t, name);
  }

  for (final size in [const Size(390, 844), const Size(411, 914)]) {
    final tag = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('solver $tag', (t) async {
      await shell.useRealFonts(t);
      shell.phone(t, size);
      final profile = await storeWith([realProfile()]);
      final puzzles = ownPuzzles(profile.games);
      final store = PuzzleProgressStore(storage: MemoryPuzzleProgressStorage());
      SharedPreferences.setMockInitialValues({});
      final session = AppSession(profile: profile, puzzles: store);
      await t.pumpWidget(
        shell.shootable(
          host(
            session,
            PuzzleSolverScreen(puzzles: puzzles, judge: const StrictJudge()),
          ),
        ),
      );
      await shot(t, 'solver_start_$tag');

      // Wrong move, then a hint, then the right one.
      await tapMove(t, 'g8h6', orientation: Side.black);
      await t.pump(const Duration(milliseconds: 100));
      await shot(t, 'solver_wrong_$tag');
      await t.tap(find.byKey(const Key('puzzle-hint')));
      await t.pump();
      await t.tap(find.byKey(const Key('puzzle-hint')));
      await shot(t, 'solver_hint_$tag');
      await tapMove(t, puzzles.first.solution.first, orientation: Side.black);
      await shot(t, 'solver_solved_$tag');
      expect(find.byKey(const Key('puzzle-next')), findsOneWidget);
    });

    testWidgets('puzzles tab $tag', (t) async {
      await shell.useRealFonts(t);
      shell.phone(t, size);
      final profile = await storeWith([realProfile()]);
      final puzzles = ownPuzzles(profile.games);
      final store = PuzzleProgressStore(storage: MemoryPuzzleProgressStorage());
      await store.record(puzzles.last.id, solved: true, clean: true);
      SharedPreferences.setMockInitialValues({});
      final session = AppSession(profile: profile, puzzles: store);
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
      await shot(t, 'home_$tag');
      await t.tap(find.byKey(const Key('nav-puzzles')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 900));
      await shot(t, 'puzzles_$tag');
    });
  }

  testWidgets('puzzles tab empty and summary', (t) async {
    await shell.useRealFonts(t);
    shell.phone(t, const Size(390, 844));
    SharedPreferences.setMockInitialValues({});
    final session = AppSession(
      profile: ProfileStore(storage: MemoryProfileStorage()),
      puzzles: PuzzleProgressStore(storage: MemoryPuzzleProgressStorage()),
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
    await shot(t, 'puzzles_empty');

    await t.pumpWidget(
      shell.shootable(
        host(
          puzzleSession(),
          PuzzleSolverScreen(puzzles: [backRank()], judge: const StrictJudge()),
        ),
      ),
    );
    await t.pump();
    await tapMove(t, 'a1a8');
    await t.tap(find.byKey(const Key('puzzle-next')));
    await t.pump();
    await shot(t, 'solver_summary');
    expect(find.byKey(const Key('puzzle-summary')), findsOneWidget);
  });
}
