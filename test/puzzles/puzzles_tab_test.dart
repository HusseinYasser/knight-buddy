import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/learning/game_profile.dart';
import 'package:knight_buddy/learning/mistake_tag.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/main.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/puzzles/own_puzzle_builder.dart';
import 'package:knight_buddy/puzzles/puzzle_progress_store.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:knight_buddy/services/chesscom_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../coach/real_game_fixture.dart';
import '../engine/fake_engine.dart' show likeableEngine;
import '../shell/shell_support.dart' show fakeChessCom;
import 'puzzles_support.dart';
import '../support/plain_text.dart';

Finder key(String k) => find.byKey(Key(k));

/// The real game's profile, as the app stores it after analysing it.
GameProfile realProfile() => buildGameProfile(
  game: ParsedGame.fromPgn(realGamePgn),
  evals: realGameEvals(),
  user: Side.black,
);

Future<ProfileStore> storeWith(List<GameProfile> games) async {
  final store = ProfileStore(storage: MemoryProfileStorage());
  for (final g in games) {
    await store.record(g, owner: store.bucket);
  }
  return store;
}

Widget app(AppSession session) => KnightBuddyApp(
  autoCatchUp: false,
  startEngine: () async => likeableEngine(),
  session: session,
  splashDuration: Duration.zero,
);

AppSession session(ProfileStore profile, PuzzleProgressStore puzzles) {
  SharedPreferences.setMockInitialValues({});
  return AppSession(profile: profile, puzzles: puzzles);
}

PuzzleProgressStore progress() =>
    PuzzleProgressStore(storage: MemoryPuzzleProgressStorage());

Future<void> openTab(WidgetTester t) async {
  await t.tap(key('nav-puzzles'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 900));
}

void main() {
  testWidgets('with no games: a friendly empty state', (t) async {
    phone(t);
    final s = session(
      ProfileStore(storage: MemoryProfileStorage()),
      progress(),
    );
    await t.pumpWidget(app(s));
    await t.pumpAndSettle();
    await openTab(t);

    expect(key('puzzles-empty'), findsOneWidget);
    expect(find.text('Puzzles from your own mistakes'), findsOneWidget);
    expect(key('puzzles-train'), findsNothing);

    await t.tap(key('puzzles-analyze'));
    await t.pumpAndSettle();
    expect(key('profile-screen'), findsOneWidget);
  });

  testWidgets('games without a good puzzle say so', (t) async {
    phone(t);
    // Only an inaccuracy, which is never a puzzle.
    final game = GameProfile(
      id: 'g',
      color: Side.white,
      playedAt: DateTime.now().millisecondsSinceEpoch,
      userMoves: 10,
      flagged: [
        FlaggedMove(
          gameId: 'g',
          ply: 5,
          fenBefore: 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
          playedUci: 'a2a3',
          bestUci: 'e2e4',
          evalLossCp: 60,
          winLoss: 0.1,
          quality: MoveQuality.inaccuracy,
          isMiss: false,
          tags: const [MistakeTag.other],
          phase: GamePhase.opening,
          color: Side.white,
          timestamp: 1,
        ),
      ],
    );
    await t.pumpWidget(app(session(await storeWith([game]), progress())));
    await t.pumpAndSettle();
    await openTab(t);
    expect(find.text('No puzzles yet'), findsOneWidget);
  });

  group('with the real game analyzed', () {
    testWidgets('shows what is waiting, the stats and the puzzles', (t) async {
      phone(t, const Size(390, 1600));
      final profile = await storeWith([realProfile()]);
      final puzzles = ownPuzzles(profile.games);
      await t.pumpWidget(app(session(profile, progress())));
      await t.pumpAndSettle();
      await openTab(t);

      expect(puzzles, hasLength(2));
      expect(find.text('2 puzzles from your own games'), findsOneWidget);
      expect(find.text('2 new'), findsOneWidget);
      expect(find.text('Train now (2)'), findsOneWidget);
      expect(
        find.descendant(of: key('stat-solved'), matching: find.text('0')),
        findsOneWidget,
      );
      for (final p in puzzles) {
        expect(key('puzzle-row-${p.id}'), findsOneWidget);
      }
      expect(find.text('New'), findsNWidgets(2));
      expect(find.text('vs testopponent · move 2'), findsOneWidget);
    });

    testWidgets('Train now opens the trainer with the waiting puzzles', (
      t,
    ) async {
      phone(t, const Size(390, 1600));
      final profile = await storeWith([realProfile()]);
      await t.pumpWidget(app(session(profile, progress())));
      await t.pumpAndSettle();
      await openTab(t);
      await t.tap(key('puzzles-train'));
      await t.pumpAndSettle();
      expect(find.text('Puzzle 1 of 2'), findsOneWidget);
      expect(find.text('Black to move: find the best move'), findsOneWidget);
      expect(
        find.text('From your game vs testopponent, move 2'),
        findsOneWidget,
      );
    });

    testWidgets('Train more goes on with what is left, then stops', (t) async {
      phone(t, const Size(390, 1600));
      final profile = await storeWith([realProfile()]);
      final first = ownPuzzles(profile.games).first;
      final store = progress();
      await t.pumpWidget(app(session(profile, store)));
      await t.pumpAndSettle();
      await openTab(t);
      await t.tap(key('puzzle-row-${first.id}'));
      await t.pumpAndSettle();

      Future<void> wait() async {
        for (var i = 0; i < 10; i++) {
          await t.pump(const Duration(seconds: 1));
        }
      }

      Future<void> giveUp() async {
        await t.tap(key('puzzle-solution'));
        await wait();
        await t.tap(key('puzzle-next'));
        await wait();
      }

      await giveUp();
      expect(find.text('Session done'), findsOneWidget);
      await t.tap(key('puzzle-more'));
      await wait();
      expect(find.text('Puzzle 1 of 1'), findsOneWidget);

      await giveUp();
      expect(store.all, hasLength(2), reason: 'the other one came');
      // Both were missed, and neither comes straight back.
      expect(find.text('Session done'), findsOneWidget);
      expect(key('puzzle-more'), findsNothing);
      await t.tap(key('puzzle-done'));
      await wait();
      expect(key('puzzles-list'), findsOneWidget);
    });

    testWidgets('a row opens just that puzzle', (t) async {
      phone(t, const Size(390, 1600));
      final profile = await storeWith([realProfile()]);
      final first = ownPuzzles(profile.games).first;
      await t.pumpWidget(app(session(profile, progress())));
      await t.pumpAndSettle();
      await openTab(t);
      await t.tap(key('puzzle-row-${first.id}'));
      await t.pumpAndSettle();
      expect(find.text('Puzzle 1 of 1'), findsOneWidget);
    });

    testWidgets('when everything is done and not due: practice again', (
      t,
    ) async {
      phone(t, const Size(390, 1600));
      final profile = await storeWith([realProfile()]);
      final store = progress();
      for (final p in ownPuzzles(profile.games)) {
        await store.record(p.id, solved: true, clean: true);
      }
      await t.pumpWidget(app(session(profile, store)));
      await t.pumpAndSettle();
      await openTab(t);

      expect(find.textContaining('All caught up'), findsOneWidget);
      expect(find.text('Practice again'), findsOneWidget);
      expect(
        find.descendant(of: key('stat-solved'), matching: find.text('2')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: key('stat-streak'), matching: find.text('1')),
        findsOneWidget,
      );
      expect(find.text('Solved'), findsWidgets);
    });
  });

  group('the card on Home', () {
    testWidgets('offers a waiting puzzle and opens the trainer', (t) async {
      phone(t, const Size(390, 1800));
      final profile = await storeWith([realProfile()]);
      await t.pumpWidget(app(session(profile, progress())));
      await t.pumpAndSettle();

      expect(key('practice-mistakes'), findsOneWidget);
      expect(find.text('Practice your\nmistakes'), findsOneWidget);
      expect(find.text('2 ready'), findsOneWidget);
      await t.tap(key('practice-mistakes'));
      await t.pumpAndSettle();
      expect(find.text('Puzzle 1 of 2'), findsOneWidget);
    });

    testWidgets('comes before the general buttons', (t) async {
      phone(t, const Size(390, 1800));
      SharedPreferences.setMockInitialValues({'chesscom-user': 'alice'});
      final profile = ProfileStore(storage: MemoryProfileStorage());
      await t.pumpWidget(
        app(
          AppSession(
            client: ChessComClient(httpClient: fakeChessCom()),
            profile: profile,
            puzzles: progress(),
          ),
        ),
      );
      await t.pumpAndSettle();
      await profile.record(realProfile(), owner: profile.bucket);
      await t.pumpAndSettle();
      expect(key('connect-card'), findsNothing);
      expect(
        t.getRect(key('practice-mistakes')).bottom,
        lessThan(t.getRect(key('analyze-game')).top),
      );
    });

    testWidgets('is hidden when nothing is waiting', (t) async {
      phone(t, const Size(390, 1800));
      final profile = await storeWith([realProfile()]);
      final store = progress();
      for (final p in ownPuzzles(profile.games)) {
        await store.record(p.id, solved: true, clean: true);
      }
      await t.pumpWidget(app(session(profile, store)));
      await t.pumpAndSettle();
      expect(key('practice-mistakes'), findsNothing);
    });

    testWidgets('is hidden before any game is analyzed', (t) async {
      phone(t, const Size(390, 1800));
      await t.pumpWidget(
        app(session(ProfileStore(storage: MemoryProfileStorage()), progress())),
      );
      await t.pumpAndSettle();
      expect(key('practice-mistakes'), findsNothing);
    });
  });

  testWidgets('"See the game" opens the game at the mistake', (t) async {
    phone(t, const Size(390, 1800));
    final profile = await storeWith([realProfile()]);
    final puzzles = ownPuzzles(profile.games);
    final p = puzzles.firstWhere((p) => p.ply == 4);
    await t.pumpWidget(app(session(profile, progress())));
    await t.pumpAndSettle();
    await openTab(t);
    await t.tap(key('puzzle-row-${p.id}'));
    await t.pumpAndSettle();

    await t.tap(key('puzzle-solution'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 1500));
    await t.tap(key('puzzle-open-game'));
    await t.pumpAndSettle();

    // The viewer shows the game with the mistake (4...Nh6) on the board.
    expect(key('card-top'), findsOneWidget);
    expect(findPlain('2... Nh6'), findsWidgets);
  });
}
