import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/puzzles/puzzle.dart';
import 'package:knight_buddy/puzzles/puzzle_library.dart';
import 'package:knight_buddy/puzzles/puzzle_progress_store.dart';
import 'package:knight_buddy/puzzles/puzzle_theme.dart';
import 'package:knight_buddy/screens/puzzle_solver_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'library_test.dart' show fake;
import 'puzzle_library_ui_test.dart' show key, openTab, scrollTo, sessionWith;
import 'puzzles_support.dart';

/// 25 pin puzzles, rated 600, 610 ... 840 (all inside the Easy band), plus
/// some that are not pins and some above the band.
List<Puzzle> pins() => [
  for (var i = 0; i < 25; i++) fake('pin$i', 600 + i * 10, ['pin']),
  for (var i = 0; i < 5; i++) fake('hard$i', 1700 + i * 10, ['pin']),
  for (var i = 0; i < 5; i++) fake('fork$i', 700 + i, ['fork']),
];

final pinLabel = PuzzleThemes.byName('pin')!.label;

String rated(WidgetTester t) =>
    t.widget<Text>(key('puzzle-context')).data!; // "Rated 600"

/// Solves the puzzle on screen and goes on (the last one says Finish).
Future<void> solveOne(WidgetTester t) async {
  await tapMove(t, 'a1a2');
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(key('puzzle-next'));
  await t.pump(const Duration(milliseconds: 300));
}

/// Plays a whole round and returns the ratings it showed, in order.
Future<List<String>> playRound(WidgetTester t, int n) async {
  final seen = <String>[];
  for (var i = 0; i < n; i++) {
    seen.add(rated(t));
    await solveOne(t);
  }
  return seen;
}

Future<AppSession> openPuzzles(WidgetTester t, List<Puzzle> pack) async {
  phone(t, const Size(390, 1700));
  final session = sessionWith(PuzzleLibrary.ready(pack));
  await openTab(t, session);
  await scrollTo(t, key('library-browse'));
  return session;
}

Future<void> startPin(WidgetTester t, {String? band}) async {
  if (band != null) {
    await t.tap(key('band-$band'));
    await t.pump();
  }
  await scrollTo(t, key('theme-pin'));
  await t.tap(key('theme-pin'));
  await t.pumpAndSettle();
}

void main() {
  group('a banded session keeps going', () {
    testWidgets('round after round, no puzzle twice, until the band is used '
        'up', (t) async {
      await openPuzzles(t, pins());
      await startPin(t, band: 'easy');
      expect(find.byType(PuzzleSolverScreen), findsOneWidget);
      expect(find.textContaining('Puzzle 1 of 10'), findsOneWidget);

      final first = await playRound(t, 10);
      expect(key('round-summary'), findsOneWidget);
      expect(find.text('Round 1 done'), findsOneWidget);
      expect(find.text('10 of 10 solved first try'), findsOneWidget);
      expect(find.text('Next 10'), findsOneWidget);

      await t.tap(key('round-next'));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Puzzle 1 of 10'), findsOneWidget);
      final second = await playRound(t, 10);
      expect(find.text('Round 2 done'), findsOneWidget);

      // 25 puzzles in the band: the third round has the last five.
      expect(find.text('Next 5'), findsOneWidget);
      await t.tap(key('round-next'));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Puzzle 1 of 5'), findsOneWidget);
      final third = await playRound(t, 5);

      final all = [...first, ...second, ...third];
      expect(all, hasLength(25));
      expect(all.toSet(), hasLength(25), reason: 'no puzzle came twice');
      // Only the band's puzzles (600-840), never the hard ones.
      for (final r in all) {
        final n = int.parse(r.replaceAll('Rated ', ''));
        expect(n, inInclusiveRange(600, 840));
      }

      // The theme in the band is used up: it says so and offers what next.
      expect(find.text('Round 3 done'), findsOneWidget);
      expect(
        find.text("You've done every $pinLabel puzzle at this level."),
        findsOneWidget,
      );
      expect(key('round-next'), findsNothing);
      expect(key('round-practise'), findsOneWidget);
      expect(key('round-other-level'), findsOneWidget);
    });

    testWidgets('Practice again starts a round of puzzles done before', (
      t,
    ) async {
      await openPuzzles(t, [
        for (var i = 0; i < 12; i++) fake('pin$i', 600 + i * 10, ['pin']),
      ]);
      await startPin(t, band: 'easy');
      await playRound(t, 10);
      await t.tap(key('round-next'));
      await t.pump(const Duration(milliseconds: 300));
      await playRound(t, 2);
      expect(
        find.text("You've done every $pinLabel puzzle at this level."),
        findsOneWidget,
      );

      await t.tap(key('round-practise'));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(PuzzleSolverScreen), findsOneWidget);
      expect(find.textContaining('Puzzle 1 of'), findsOneWidget);
      // The summary's round counter went on.
      await t.tap(key('puzzle-close'));
      await t.pumpAndSettle();
    });

    testWidgets('Stop and Try another level go back to the puzzles', (t) async {
      await openPuzzles(t, pins());
      await startPin(t, band: 'easy');
      await playRound(t, 10);
      await t.tap(key('round-stop'));
      await t.pumpAndSettle();
      expect(find.byType(PuzzleSolverScreen), findsNothing);
      expect(key('library-browse'), findsOneWidget);
    });
  });

  group('For me keeps going too', () {
    testWidgets('a second round follows the first', (t) async {
      await openPuzzles(t, pins());
      await startPin(t);
      final first = await playRound(t, 10);
      expect(find.text('Round 1 done'), findsOneWidget);
      await t.tap(key('round-next'));
      await t.pump(const Duration(milliseconds: 300));
      final second = await playRound(t, 10);
      expect({...first, ...second}, hasLength(20));
    });
  });

  group('the round summary', () {
    testWidgets('counts first-try solves and says how many needed a second '
        'look', (t) async {
      await openPuzzles(t, pins());
      await startPin(t, band: 'easy');
      // Puzzle 1: a hint first, so it does not count as first try.
      await t.tap(key('puzzle-hint'));
      await t.pump();
      await solveOne(t);
      await playRound(t, 9);
      expect(find.text('9 of 10 solved first try'), findsOneWidget);
      expect(find.text('1 needed a second look'), findsOneWidget);
      expect(find.text('10 of 25 $pinLabel puzzles solved'), findsOneWidget);
      expect(find.bySemanticsLabel('Coach, celebrating'), findsOneWidget);
    });

    testWidgets('a rough round gets a thinking coach', (t) async {
      await openPuzzles(t, pins());
      await startPin(t, band: 'easy');
      for (var i = 0; i < 10; i++) {
        await t.tap(key('puzzle-solution'));
        await t.pump(const Duration(seconds: 6));
        await t.tap(key('puzzle-next'));
        await t.pump(const Duration(milliseconds: 300));
      }
      expect(find.text('0 of 10 solved first try'), findsOneWidget);
      expect(find.text('10 needed a second look'), findsOneWidget);
      expect(find.bySemanticsLabel('Coach, thinking'), findsOneWidget);
    });
  });

  group('counts mean the same everywhere', () {
    final pack = pins();
    final solved = PuzzleProgressStore(storage: MemoryPuzzleProgressStorage());

    test('themeCount counts the pack inside the band', () async {
      await solved.record('lc:pin0', solved: true, clean: true);
      await solved.record('lc:pin1', solved: true, clean: true);
      await solved.record('lc:hard0', solved: true, clean: true);
      final all = themeCount(pack, solved.all, ['pin']);
      expect((all.total, all.solved), (30, 3));
      final easy = themeCount(pack, solved.all, ['pin'], band: Difficulty.easy);
      expect((easy.total, easy.solved), (25, 2));
      final hard = themeCount(pack, solved.all, ['pin'], band: Difficulty.hard);
      expect((hard.total, hard.solved), (5, 1));
      expect(themeCount(pack, solved.all, ['nothing']).total, 0);
    });

    test('practice again respects the band', () {
      final list = practiceLibraryAgain(
        pack,
        solved.all,
        themes: {'pin'},
        band: Difficulty.hard,
        limit: 99,
      );
      expect(list, hasLength(5));
      expect(list.every((p) => p.id.contains('hard')), isTrue);
    });

    testWidgets('tiles and cards say "N puzzles · S solved", for the band', (
      t,
    ) async {
      final session = await openPuzzles(t, pack);
      await session.puzzles.record('lc:pin0', solved: true, clean: true);
      await session.puzzles.record('lc:hard0', solved: true, clean: true);
      await t.pump();
      expect(
        t.widget<Text>(key('theme-count-pin')).data,
        '30 puzzles · 2 solved',
      );
      await t.tap(key('band-easy'));
      await t.pump();
      expect(
        t.widget<Text>(key('theme-count-pin')).data,
        '25 puzzles · 1 solved',
      );
      await t.tap(key('band-hard'));
      await t.pump();
      expect(
        t.widget<Text>(key('theme-count-pin')).data,
        '5 puzzles · 1 solved',
      );
      await t.tap(key('band-medium'));
      await t.pump();
      expect(t.widget<Text>(key('theme-count-pin')).data, '0 puzzles');
    });

    testWidgets('a Start button names the round, then Continue', (t) async {
      final session = await openPuzzles(t, [
        for (var i = 0; i < 12; i++) fake('fork$i', 650 + i * 10, ['fork']),
      ]);
      await t.scrollUntilVisible(
        key('recommended-start-fork'),
        -200,
        scrollable: find.descendant(
          of: key('puzzles-list'),
          matching: find.byType(Scrollable),
        ),
      );
      Text label() => t.widget<Text>(
        find.descendant(
          of: key('recommended-start-fork'),
          matching: find.byType(Text),
        ),
      );
      expect(label().data, 'Start 10');
      await session.puzzles.record('lc:fork0', solved: true, clean: true);
      await t.pump();
      expect(label().data, 'Continue');
      expect(
        t.widget<Text>(key('recommended-solved-fork')).data,
        '12 puzzles · 1 solved',
      );
    });
  });
}
