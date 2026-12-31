import 'dart:async';

import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/main.dart';
import 'package:knight_buddy/puzzles/library_level.dart';
import 'package:knight_buddy/puzzles/puzzle.dart';
import 'package:knight_buddy/puzzles/puzzle_library.dart';
import 'package:knight_buddy/puzzles/puzzle_progress_store.dart';
import 'package:knight_buddy/puzzles/puzzle_theme.dart';
import 'package:knight_buddy/screens/more_screen.dart';
import 'package:knight_buddy/screens/puzzle_solver_screen.dart';
import 'package:knight_buddy/screens/puzzles_screen.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/fake_engine.dart' show likeableEngine;
import '../shell/shell_support.dart' as shell;
import 'library_test.dart' show mateIn2Row, promotionRow, header, fake;
import 'puzzles_support.dart';
import 'puzzles_tab_test.dart' show realProfile, storeWith;

Finder key(String k) => find.byKey(Key(k));

/// A pack with every theme in every band, as small fake puzzles whose single
/// solution (the white king steps a1-a2) is easy to play.
List<Puzzle> bigPack() => [
  for (final t in PuzzleThemes.all)
    for (var i = 0; i < 12; i++)
      fake('${t.name}$i', 600 + i * 100, [t.name, if (i.isEven) 'endgame']),
];

AppSession sessionWith(
  PuzzleLibrary library, {
  ProfileStore? profile,
  PuzzleProgressStore? puzzles,
}) {
  SharedPreferences.setMockInitialValues({});
  return AppSession(
    profile: profile ?? ProfileStore(storage: MemoryProfileStorage()),
    puzzles:
        puzzles ?? PuzzleProgressStore(storage: MemoryPuzzleProgressStorage()),
    library: library,
  );
}

Future<void> openTab(WidgetTester t, AppSession session) async {
  await t.pumpWidget(
    KnightBuddyApp(
      autoCatchUp: false,
      startEngine: () async => likeableEngine(),
      session: session,
      splashDuration: Duration.zero,
    ),
  );
  await t.pumpAndSettle();
  await t.tap(key('nav-puzzles'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 900));
}

Future<void> scrollTo(WidgetTester t, Finder item) async {
  await t.dragUntilVisible(item, key('puzzles-list'), const Offset(0, -200));
  await t.pump();
}

void main() {
  group('Puzzles tab: library sections', () {
    testWidgets('starters, band chips and every theme tile', (t) async {
      phone(t, const Size(390, 1600));
      final session = sessionWith(PuzzleLibrary.ready(bigPack()));
      await openTab(t, session);

      // Your own puzzles come first, and have their say.
      expect(key('puzzles-empty'), findsOneWidget);
      expect(key('library-recommended'), findsOneWidget);
      for (final name in starterThemes) {
        expect(key('recommended-$name'), findsOneWidget);
        expect(key('recommended-start-$name'), findsOneWidget);
      }
      expect(find.text('A good place to start'), findsNWidgets(3));
      expect(key('recommended-solved-fork'), findsOneWidget);
      expect(find.text('12 puzzles'), findsWidgets);

      await scrollTo(t, key('library-browse'));
      expect(key('band-me'), findsOneWidget);
      for (final b in Difficulty.values) {
        expect(key('band-${b.name}'), findsOneWidget);
        expect(
          t.getSize(key('band-${b.name}')).height,
          greaterThanOrEqualTo(48),
        );
      }
      expect(find.textContaining('about 1000 on Lichess'), findsOneWidget);
      for (final theme in PuzzleThemes.all) {
        await scrollTo(t, key('theme-${theme.name}'));
        expect(key('theme-${theme.name}'), findsOneWidget);
      }
    });

    testWidgets('recommendations follow the weak spots in your games', (
      t,
    ) async {
      phone(t, const Size(390, 1600));
      final profile = await storeWith([realProfile()]);
      final session = sessionWith(
        PuzzleLibrary.ready(bigPack()),
        profile: profile,
      );
      await openTab(t, session);

      // The real game: a hanging pawn and an early slip.
      expect(key('recommended-hangingPiece'), findsOneWidget);
      expect(
        find.descendant(
          of: key('recommended-hangingPiece'),
          matching: find.text('Came up once in your games'),
        ),
        findsOneWidget,
      );
      expect(key('recommended-opening'), findsOneWidget);
      // A starter fills the third card.
      expect(key('recommended-fork'), findsOneWidget);
    });

    testWidgets('picking a band changes what it says', (t) async {
      phone(t, const Size(390, 1600));
      final session = sessionWith(PuzzleLibrary.ready(bigPack()));
      await openTab(t, session);
      await scrollTo(t, key('library-bands'));

      await t.tap(key('band-hard'));
      await t.pump();
      expect(find.textContaining('Puzzles rated 1600 to 2400'), findsOneWidget);
      await t.tap(key('band-easy'));
      await t.pump();
      expect(find.textContaining('Puzzles rated 500 to 1099'), findsOneWidget);
      await t.tap(key('band-me'));
      await t.pump();
      expect(find.textContaining('around your level'), findsOneWidget);
    });

    testWidgets('while it loads there is a skeleton, then the sections', (
      t,
    ) async {
      phone(t, const Size(390, 1600));
      final gate = Completer<String>();
      final library = PuzzleLibrary(
        readPack: () => gate.future,
        parse: (text) async => parsePack(text),
      );
      final session = sessionWith(library);
      await openTab(t, session);
      await scrollTo(t, key('library-loading'));
      expect(key('library-loading'), findsOneWidget);
      expect(key('library-recommended'), findsNothing);

      gate.complete('$header$mateIn2Row\n$promotionRow\n');
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(library.isReady, isTrue);
      expect(key('library-loading'), findsNothing);
      expect(key('library-recommended'), findsOneWidget);
    });

    testWidgets('a pack that cannot load says so and can be tried again', (
      t,
    ) async {
      phone(t, const Size(390, 1600));
      var fail = true;
      final library = PuzzleLibrary(
        readPack: () async {
          if (fail) throw StateError('missing');
          return '$header$mateIn2Row\n$promotionRow\n';
        },
        parse: (text) async => parsePack(text),
      );
      final session = sessionWith(library);
      await openTab(t, session);

      await scrollTo(t, key('library-error'));
      expect(find.text('The puzzle library did not load'), findsOneWidget);
      expect(
        find.textContaining('Your own puzzles above still work'),
        findsOneWidget,
      );

      fail = false;
      await t.tap(key('library-retry'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(key('library-error'), findsNothing);
      expect(key('library-recommended'), findsOneWidget);
    });
  });

  group('Starting and solving library puzzles', () {
    testWidgets('Start opens a session on that theme, in the band, with a '
        'rating shown until it is solved', (t) async {
      phone(t, const Size(390, 1600));
      final session = sessionWith(PuzzleLibrary.ready(bigPack()));
      await openTab(t, session);

      await t.tap(key('recommended-start-fork'));
      await t.pumpAndSettle();
      expect(find.byType(PuzzleSolverScreen), findsOneWidget);
      expect(find.text('Forks'), findsOneWidget);
      expect(find.textContaining('Puzzle 1 of 10'), findsOneWidget);
      // Nearest the starting level (1000) first.
      expect(find.text('Rated 1000'), findsOneWidget);
      // What it is about is not given away yet.
      expect(key('puzzle-themes'), findsNothing);
    });

    testWidgets('a theme tile in a band only offers that band', (t) async {
      phone(t, const Size(390, 1600));
      final session = sessionWith(PuzzleLibrary.ready(bigPack()));
      await openTab(t, session);
      await scrollTo(t, key('band-hard'));
      await t.tap(key('band-hard'));
      await t.pump();
      await scrollTo(t, key('theme-pin'));
      await t.tap(key('theme-pin'));
      await t.pumpAndSettle();

      final rated = find.textContaining('Rated ');
      expect(rated, findsOneWidget);
      final rating = int.parse(
        (t.widget(rated) as Text).data!.replaceFirst('Rated ', ''),
      );
      expect(Difficulty.hard.contains(rating), isTrue);
    });

    testWidgets('the engine is never asked about a library puzzle; the '
        'themes show once it is solved', (t) async {
      phone(t, const Size(390, 1000));
      final puzzles = parsePack('$header$mateIn2Row\n').puzzles;
      final judge = FakeJudge();
      final session = puzzleSession();
      await t.pumpWidget(
        host(
          session,
          PuzzleSolverScreen(
            puzzles: puzzles,
            judge: judge,
            title: 'Mate in 2',
          ),
        ),
      );
      expect(find.text('Rated 503'), findsOneWidget);
      expect(find.text('Black to move: find checkmate in 2'), findsOneWidget);

      // A move that is not the solution is wrong, even though this judge
      // would have said yes to anything.
      await tapMove(t, 'd6d5', orientation: Side.black);
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('Not that one'), findsOneWidget);
      expect(judge.asked, 0);

      await tapMove(t, 'd6d1', orientation: Side.black);
      await t.pump(const Duration(milliseconds: 900));
      await tapMove(t, 'd1f1', orientation: Side.black);
      await t.pump();
      expect(find.text('Solved'), findsOneWidget);
      expect(key('puzzle-themes'), findsOneWidget);
      expect(key('puzzle-theme-backRankMate'), findsOneWidget);
      expect(find.text('Back-rank mates'), findsOneWidget);
      expect(find.text('Mate in 2'), findsWidgets);
      // The solver never offers the user's own game for a library puzzle.
      expect(key('puzzle-open-game'), findsNothing);
      // And the schedule has it, under its own id.
      expect(session.puzzles.progressOf('lc:FN2Pm').solved, isTrue);
    });

    testWidgets('three clean solves make the next puzzle harder', (t) async {
      phone(t, const Size(390, 1000));
      final session = sessionWith(PuzzleLibrary.ready(bigPack()));
      await openTab(t, session);
      await t.tap(key('recommended-start-fork'));
      await t.pumpAndSettle();
      final store = session.puzzles;
      expect(store.levelFor(700).target, 1000);

      for (var i = 1; i <= 3; i++) {
        expect(find.textContaining('Puzzle $i of 10'), findsOneWidget);
        await tapMove(t, 'a1a2');
        await t.pump(const Duration(milliseconds: 300));
        expect(find.text('Solved!'), findsOneWidget);
        if (i < 3) {
          await t.tap(key('puzzle-next'));
          await t.pump(const Duration(milliseconds: 300));
        }
      }
      // The third clean solve raised the level, before the next is chosen.
      expect(store.levelFor(700).target, 1100);

      final used = {
        for (final p in session.library.puzzles)
          if (store.progressOf(p.id).attempts > 0) p.id,
      };
      final expected = pickLibrary(
        session.library.puzzles,
        store.all,
        themes: {'fork'},
        target: 1100,
        limit: 1,
        skip: used,
      ).first;
      await t.tap(key('puzzle-next'));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Puzzle 4 of 10'), findsOneWidget);
      expect(find.text('Rated ${expected.rating}'), findsOneWidget);
      expect(expected.rating, 1200);

      // The rest of the round never shows a puzzle twice.
      final shown = <String>[];
      for (var i = 4; i <= 10; i++) {
        expect(find.textContaining('Puzzle $i of 10'), findsOneWidget);
        shown.add(t.widget<Text>(key('puzzle-context')).data!);
        await tapMove(t, 'a1a2');
        await t.pump(const Duration(milliseconds: 300));
        if (i < 10) {
          await t.tap(key('puzzle-next'));
          await t.pump(const Duration(milliseconds: 300));
        }
      }
      expect(shown.toSet().length, shown.length);
    });

    testWidgets('help makes it easier after two in a row, and a fixed band '
        'leaves the level alone', (t) async {
      phone(t, const Size(390, 1000));
      final session = sessionWith(PuzzleLibrary.ready(bigPack()));
      await openTab(t, session);
      await t.tap(key('recommended-start-fork'));
      await t.pumpAndSettle();
      for (var i = 1; i <= 2; i++) {
        await t.tap(key('puzzle-solution'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 1500));
        if (i < 2) {
          await t.tap(key('puzzle-next'));
          await t.pump(const Duration(milliseconds: 300));
        }
      }
      expect(session.puzzles.levelFor(700).target, 950);

      // Leave, and play in a fixed band: the level stays at 950.
      await t.tap(key('puzzle-close'));
      await t.pumpAndSettle();
      await scrollTo(t, key('band-easy'));
      await t.tap(key('band-easy'));
      await t.pump();
      await scrollTo(t, key('theme-pin'));
      await t.tap(key('theme-pin'));
      await t.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await tapMove(t, 'a1a2');
        await t.pump(const Duration(milliseconds: 300));
        if (i < 2) {
          await t.tap(key('puzzle-next'));
          await t.pump(const Duration(milliseconds: 300));
        }
      }
      expect(session.puzzles.levelFor(700).target, 950);
    });

    testWidgets('a theme that has all been solved can be practiced again', (
      t,
    ) async {
      phone(t, const Size(390, 1000));
      final pack = [
        fake('only', 700, ['pin']),
      ];
      final progress = PuzzleProgressStore(
        storage: MemoryPuzzleProgressStorage(),
      );
      await progress.record(
        'lc:only',
        solved: true,
        clean: true,
        now: DateTime.now(),
      );
      final session = sessionWith(PuzzleLibrary.ready(pack), puzzles: progress);
      await session.profile.load();
      await t.pumpWidget(host(session, const Scaffold(body: PuzzlesScreen())));
      await t.pumpAndSettle();
      await scrollTo(t, key('theme-pin'));
      await t.tap(key('theme-pin'));
      await t.pumpAndSettle();
      expect(find.byType(PuzzleSolverScreen), findsOneWidget);
      expect(find.textContaining('Puzzle 1 of 1'), findsOneWidget);
    });
  });

  group('The rating puzzles start from', () {
    test('the session remembers the rapid rating, and forgets it with the '
        'account', () async {
      SharedPreferences.setMockInitialValues({});
      final session = AppSession(
        profile: ProfileStore(storage: MemoryProfileStorage()),
        puzzles: PuzzleProgressStore(storage: MemoryPuzzleProgressStorage()),
      );
      await session.load();
      expect(session.rapidRating, isNull);
      await session.setUsername('alice');
      await session.rememberRapid(624);
      expect(session.rapidRating, 624);

      final again = AppSession(
        profile: ProfileStore(storage: MemoryProfileStorage()),
        puzzles: PuzzleProgressStore(storage: MemoryPuzzleProgressStorage()),
      );
      await again.load();
      expect(again.rapidRating, 624);

      await again.setUsername('bob');
      expect(again.rapidRating, isNull);
      await again.rememberRapid(null);
      expect(again.rapidRating, isNull);
    });

    testWidgets('Home tells the session, and puzzles start there', (t) async {
      shell.phone(t, const Size(390, 844));
      final session = shell.testSession(user: 'alice');
      await t.pumpWidget(shell.testApp(session));
      await t.pumpAndSettle();
      expect(session.rapidRating, 624);
      expect(
        session.puzzles.levelFor(session.rapidRating!).target,
        LibraryLevel.start(624).target,
      );
    });
  });

  group('More: credit', () {
    testWidgets('the Lichess puzzle database is credited with its license', (
      t,
    ) async {
      phone(t, const Size(390, 1200));
      await t.pumpWidget(
        host(puzzleSession(), const Scaffold(body: MoreScreen())),
      );
      await t.pumpAndSettle();
      expect(key('about-puzzles'), findsOneWidget);
      expect(find.textContaining('Lichess puzzle database'), findsOneWidget);
      expect(find.textContaining('CC0'), findsOneWidget);
    });
  });
}
