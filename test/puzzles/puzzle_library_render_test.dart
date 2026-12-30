import 'dart:io';

import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/main.dart';
import 'package:knight_buddy/puzzles/puzzle_library.dart';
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

/// Pictures of the library screens, saved only when RENDER_DIR is set. The
/// asserts keep them honest in a normal run.
void main() {
  Future<void> shot(WidgetTester t, String name) async {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await t.pump(const Duration(milliseconds: 400));
    await shell.snapshot(t, name);
  }

  PuzzleLibrary realLibrary() => PuzzleLibrary.ready(
    parsePack(File('assets/puzzles/pack_v3.csv').readAsStringSync()).puzzles,
  );

  for (final size in [const Size(390, 844), const Size(411, 914)]) {
    final tag = '${size.width.toInt()}x${size.height.toInt()}';

    for (final withGames in [false, true]) {
      final kind = withGames ? 'games' : 'empty';
      testWidgets('puzzles tab $kind $tag', (t) async {
        await shell.useRealFonts(t);
        shell.phone(t, size);
        SharedPreferences.setMockInitialValues({});
        final profile = withGames
            ? await storeWith([realProfile()])
            : ProfileStore(storage: MemoryProfileStorage());
        final session = AppSession(
          profile: profile,
          puzzles: PuzzleProgressStore(storage: MemoryPuzzleProgressStorage()),
          library: realLibrary(),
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
        await shot(t, 'library_tab_${kind}_top_$tag');

        final list = find.byKey(const Key('puzzles-list'));
        await t.drag(list, const Offset(0, -520));
        await t.pump();
        await shot(t, 'library_tab_${kind}_mid_$tag');
        await t.drag(list, const Offset(0, -700));
        await t.pump();
        await shot(t, 'library_tab_${kind}_low_$tag');
        expect(find.byKey(const Key('library-browse')), findsOneWidget);
      });
    }

    testWidgets('library puzzle $tag', (t) async {
      await shell.useRealFonts(t);
      shell.phone(t, size);
      final session = puzzleSession();
      final puzzles = parsePack(
        File('assets/puzzles/pack_v3.csv')
            .readAsLinesSync()
            .where((l) => l.contains('mateIn2') && l.contains('backRank'))
            .take(1)
            .fold('id,fen,moves,rating,themes\n', (a, b) => '$a$b\n'),
      ).puzzles;
      expect(puzzles, isNotEmpty);
      final p = puzzles.first;
      await t.pumpWidget(
        shell.shootable(
          host(
            session,
            PuzzleSolverScreen(
              puzzles: puzzles,
              title: 'Back-rank mates',
              judge: const StrictJudge(),
            ),
          ),
        ),
      );
      await shot(t, 'library_solver_start_$tag');

      // Play the whole solution.
      final side = p.side;
      for (var i = 0; i < p.solution.length; i += 2) {
        await tapMove(t, p.solution[i], orientation: side);
        await t.pump(const Duration(milliseconds: 900));
      }
      expect(find.text('Solved!'), findsWidgets);
      await shot(t, 'library_solver_solved_$tag');
      expect(side, isIn([Side.white, Side.black]));
    });
  }
}
