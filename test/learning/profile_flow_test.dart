import 'package:chessground/chessground.dart';
import 'package:knight_buddy/screens/review/review_coach.dart';
import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/engine/engine_scope.dart';
import 'package:knight_buddy/learning/mistake_tag.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/puzzles/own_puzzle_builder.dart';
import 'package:knight_buddy/screens/game_viewer.dart';
import 'package:knight_buddy/screens/puzzle_solver_screen.dart';
import 'package:knight_buddy/theme.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../coach/real_game_fixture.dart';
import '../shell/shell_support.dart' as shell;
import 'learning_support.dart';

void main() {
  group('the viewer feeds the profile', () {
    Future<ProfileStore> open(
      WidgetTester t, {
      String? user,
      Side orientation = Side.black,
      ProfileStore? into,
      bool fromChessCom = true,
    }) async {
      SharedPreferences.setMockInitialValues({'chesscom-user': ?user});
      final store = into ?? ProfileStore(storage: MemoryProfileStorage());
      final session = AppSession(profile: store);
      await session.load();
      await t.pumpWidget(
        SessionScope(
          session: session,
          child: EngineScope(
            startEngine: () async => realGameEngine(),
            child: shell.shootable(
              MaterialApp(
                theme: knightBuddyTheme(),
                debugShowCheckedModeBanner: false,
                home: GameViewer(
                  game: ParsedGame.fromPgn(realGamePgn),
                  initialOrientation: orientation,
                  fromChessCom: fromChessCom,
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      return store;
    }

    testWidgets('records the mistakes of the connected player', (t) async {
      final store = await open(t, user: 'TestPlayerTwo');
      final game = store.games.single;
      expect(game.color, Side.black);
      expect([for (final m in game.flagged) m.ply], [4, 12]);
      expect(game.flagged.first.tags, [MistakeTag.hangingPiece]);
      expect(find.byKey(const Key('not-in-profile')), findsNothing);
    });

    testWidgets('the connected name decides the side, not the board', (
      t,
    ) async {
      final store = await open(
        t,
        user: 'TestOpponent',
        orientation: Side.black,
      );
      final game = store.games.single;
      expect(game.color, Side.white);
      expect([for (final m in game.flagged) m.ply], [3, 7, 9, 11, 13]);
    });

    testWidgets('the review ends with a lesson and puzzles from the game', (
      t,
    ) async {
      await shell.useRealFonts(t);
      shell.phone(t, const Size(390, 844));
      final store = await open(t, user: 'TestPlayerTwo');
      final count = ownPuzzles(store.games).length;
      expect(count, greaterThan(0));
      final button = find.byKey(const Key('next-flag'));
      for (var i = 0; i < 20; i++) {
        if (find.text('Game takeaway').evaluate().isNotEmpty) break;
        await t.tap(button);
        await t.pumpAndSettle();
      }
      await t.tap(button);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('takeaway-title')), findsOneWidget);
      final practice = find.byKey(const Key('takeaway-practice'));
      expect(
        find.descendant(of: practice, matching: find.textContaining('$count')),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
      await shell.snapshot(t, 'takeaway');
      await t.ensureVisible(practice);
      await t.tap(practice);
      await t.pumpAndSettle();
      expect(find.byType(PuzzleSolverScreen), findsOneWidget);
      expect(find.text('Puzzle 1 of $count'), findsOneWidget);
      expect(
        t.widget<PuzzleSolverScreen>(find.byType(PuzzleSolverScreen)).doneLabel,
        'Back to the game',
      );
    });

    Future<void> openTakeaway(WidgetTester t) async {
      await t.longPress(find.byKey(const Key('next')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('next-flag')));
      await t.pumpAndSettle();
    }

    testWidgets('the opponent\'s mistakes are never your puzzles', (t) async {
      await open(t, user: 'someoneelse', orientation: Side.white);
      await openTakeaway(t);
      expect(find.text('For testopponent'), findsOneWidget);
      expect(find.byKey(const Key('takeaway-practice')), findsNothing);
    });

    testWidgets('turning the board does not change who you are', (t) async {
      Side you() => t.widget<ReviewCoach>(find.byType(ReviewCoach)).you;
      String counter() =>
          t.widget<Text>(find.byKey(const Key('flag-counter'))).data!;
      Future<void> flip() async {
        await t.tap(find.byKey(const Key('flip-board')));
        await t.pumpAndSettle();
      }

      await open(t, user: 'TestPlayerTwo');
      final before = counter();
      await flip();
      expect(
        t.widget<Chessboard>(find.byType(Chessboard)).orientation,
        Side.white,
      );
      expect(you(), Side.black);
      expect(counter(), before);
      await openTakeaway(t);
      expect(find.text('For TestPlayerTwo'), findsOneWidget);
      expect(find.byKey(const Key('takeaway-practice')), findsOneWidget);

      // Between other people, it is about the player at the bottom.
      await t.pumpWidget(const SizedBox());
      await open(t, user: 'someoneelse');
      expect(you(), Side.black);
      await flip();
      expect(you(), Side.white);
    });

    testWidgets('a game against the coach is yours from any side', (t) async {
      await t.pumpWidget(
        EngineScope(
          startEngine: () async => realGameEngine(),
          child: MaterialApp(
            home: GameViewer(
              game: ParsedGame.fromPgn(
                '[Event "Game against the coach"]\n[White "Coach (800)"]\n'
                '[Black "You"]\n\n1. e4 e5 *',
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.widget<ReviewCoach>(find.byType(ReviewCoach)).you, Side.black);
    });

    testWidgets('a puzzle stays yours when the board is turned', (t) async {
      await t.pumpWidget(
        EngineScope(
          startEngine: () async => realGameEngine(),
          child: MaterialApp(
            home: GameViewer(
              game: ParsedGame.fromPgn(realGamePgn),
              initialOrientation: Side.black,
              isPuzzle: true,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('flip-board')));
      await t.pumpAndSettle();
      expect(t.widget<ReviewCoach>(find.byType(ReviewCoach)).you, Side.black);
    });

    testWidgets('a game the profile does not keep has no practice', (t) async {
      final store = await open(t, user: 'TestPlayerTwo');
      await store.clear();
      await openTakeaway(t);
      expect(find.text('For TestPlayerTwo'), findsOneWidget);
      expect(find.byKey(const Key('takeaway-practice')), findsNothing);
    });

    testWidgets('a quick second tap does not press practice', (t) async {
      shell.phone(t, const Size(390, 844));
      await open(t, user: 'TestPlayerTwo');
      await t.longPress(find.byKey(const Key('next')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('next-flag')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      await t.tapAt(t.getCenter(find.byKey(const Key('takeaway-practice'))));
      await t.pumpAndSettle();
      expect(find.byType(PuzzleSolverScreen), findsNothing);
      expect(find.byKey(const Key('takeaway')), findsOneWidget);
    });

    testWidgets('a pasted game is analyzed but never counted', (t) async {
      final store = await open(t, user: 'TestPlayerTwo', fromChessCom: false);
      expect(store.isEmpty, isTrue);
      expect(
        find.text("Pasted games aren't added to your profile."),
        findsOneWidget,
      );
      // The note leaves the buttons free.
      for (final key in ['options', 'next-flag', 'prev', 'next']) {
        expect(find.byKey(Key(key)).hitTestable(), findsOneWidget, reason: key);
      }
    });

    testWidgets('a game the connected user did not play is not recorded', (
      t,
    ) async {
      final store = await open(t, user: 'someoneelse');
      expect(store.isEmpty, isTrue);
      // The analysis itself ran (the eval is there); only the note says why
      // nothing was added.
      expect(find.byKey(const Key('not-in-profile')), findsOneWidget);
      expect(
        find.text(
          "This game isn't added to your profile: you weren't a player.",
        ),
        findsOneWidget,
      );
    });

    testWidgets('with no account connected nothing is recorded, with a note', (
      t,
    ) async {
      final store = await open(t, orientation: Side.black);
      expect(store.isEmpty, isTrue);
      expect(find.byKey(const Key('not-in-profile')), findsOneWidget);
      expect(find.textContaining('no chess.com account'), findsOneWidget);
    });

    testWidgets('opening the same game again does not count it twice', (
      t,
    ) async {
      final store = await open(t, user: 'TestPlayerTwo');
      await open(t, user: 'TestPlayerTwo', into: store);
      expect(store.games, hasLength(1));
    });

    testWidgets('a viewer with no session still works', (t) async {
      await t.pumpWidget(
        EngineScope(
          startEngine: () async => realGameEngine(),
          child: MaterialApp(
            home: GameViewer(game: ParsedGame.fromPgn(realGamePgn)),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(GameViewer), findsOneWidget);
    });
  });
}
