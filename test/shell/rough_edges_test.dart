import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/learning/mistake_tag.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/puzzles/puzzle.dart';
import 'package:knight_buddy/puzzles/puzzle_library.dart';
import 'package:knight_buddy/screens/game_viewer.dart';
import 'package:knight_buddy/screens/play_setup_screen.dart';
import 'package:knight_buddy/screens/profile_screen.dart';
import 'package:knight_buddy/screens/puzzle_solver_screen.dart';
import 'package:knight_buddy/screens/solver/session_summary.dart';
import 'package:knight_buddy/screens/time_class/summary_states.dart';
import 'package:knight_buddy/services/chesscom_client.dart';
import 'package:knight_buddy/theme.dart';
import 'package:knight_buddy/widgets/game_row.dart';
import 'package:knight_buddy/models/chesscom_game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../learning/learning_support.dart';
import '../puzzles/puzzles_support.dart' show ladder, ladderFen;
import '../puzzles/puzzles_tab_test.dart' show realProfile;
import 'shell_support.dart';

Finder key(String k) => find.byKey(Key(k));

const _recent = 'recent-https://www.chess.com/game/live/1765900000';

void main() {
  group('Analyze a game', () {
    testWidgets('leads a connected player to their own games', (t) async {
      phone(t, const Size(390, 1100));
      await t.pumpWidget(testApp(testSession(user: 'alice')));
      await t.pumpAndSettle();
      await t.tap(key('analyze-game'));
      await t.pumpAndSettle();
      expect(key('pgn-input'), findsNothing);
      expect(
        key('game-https://www.chess.com/game/live/1765900000'),
        findsOneWidget,
      );

      // A game from anywhere else is one tap away, and the import from there
      // knows who is connected.
      await t.tap(key('paste-game'));
      await t.pumpAndSettle();
      expect(key('pgn-input'), findsOneWidget);
      await t.tap(key('chesscom'));
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(key('username-input')).controller!.text,
        'alice',
      );
      expect(find.byType(GameRow), findsNWidgets(4));
    });
  });

  group('Connect where an account is needed', () {
    Future<AppSession> show(WidgetTester t, Widget screen) async {
      phone(t, const Size(390, 1600));
      final session = testSession();
      await session.load();
      await t.pumpWidget(
        sessionScope(
          session,
          MaterialApp(theme: knightBuddyTheme(), home: screen),
        ),
      );
      await t.pumpAndSettle();
      return session;
    }

    for (final (button, screen) in const [
      ('profile-connect', ProfileScreen()),
      ('summary-connect', Scaffold(body: NoAccount())),
    ]) {
      testWidgets('$button connects on the spot', (t) async {
        final session = await show(t, screen);
        expect(find.text('Connect chess.com'), findsOneWidget);
        await t.tap(key(button));
        await t.pumpAndSettle();
        await t.enterText(key('username-dialog-input'), 'alice');
        await t.tap(key('username-dialog-save'));
        await t.pumpAndSettle();
        expect(session.username, 'alice');
        expect(key('username-dialog-input'), findsNothing);
      });
    }
  });

  group('the username dialog', () {
    Future<void> open(WidgetTester t, MockClient api) async {
      final session = testSession(api: api);
      await t.pumpWidget(testApp(session));
      await t.pumpAndSettle();
      await t.tap(key('nav-more'));
      await t.pumpAndSettle();
      await t.tap(key('more-connect'));
      await t.pumpAndSettle();
    }

    testWidgets('shows that it is looking', (t) async {
      final gate = Completer<void>();
      await open(t, fakeChessCom(delay: gate.future));
      await t.enterText(key('username-dialog-input'), 'alice');
      await t.tap(key('username-dialog-save'));
      await t.pump();
      expect(key('username-dialog-progress'), findsOneWidget);
      expect(
        t.widget<FilledButton>(key('username-dialog-save')).onPressed,
        isNull,
      );
      gate.complete();
      await t.pumpAndSettle();
      expect(key('username-dialog-input'), findsNothing);
      expect(key('more-user'), findsOneWidget);
    });

    testWidgets('stays open with the reason when the name is wrong', (t) async {
      await open(t, fakeChessCom());
      await t.enterText(key('username-dialog-input'), 'alicee');
      await t.tap(key('username-dialog-save'));
      await t.pumpAndSettle();
      expect(key('username-dialog-progress'), findsNothing);
      final field = t.widget<TextField>(key('username-dialog-input'));
      expect(field.decoration!.errorText, isNotEmpty);
      expect(field.controller!.text, 'alicee');
      expect(find.byType(SnackBar), findsNothing);

      await t.enterText(key('username-dialog-input'), 'alice');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(key('more-user'), findsOneWidget);
    });
  });

  group('a weak spot', () {
    Future<void> openWith(
      WidgetTester t,
      ProfileStore store,
      PuzzleLibrary library,
    ) async {
      phone(t, const Size(390, 2400));
      SharedPreferences.setMockInitialValues({'chesscom-user': 'alice'});
      final session = AppSession(
        client: ChessComClient(httpClient: fakeChessCom()),
        profile: store,
        library: library,
      );
      await session.load();
      await t.pumpWidget(
        sessionScope(
          session,
          MaterialApp(theme: knightBuddyTheme(), home: const ProfileScreen()),
        ),
      );
      await t.pumpAndSettle();
    }

    testWidgets('leads to the mistakes of that kind first', (t) async {
      final store = ProfileStore(storage: MemoryProfileStorage());
      await store.switchTo('alice');
      await store.record(realProfile(), owner: 'alice');
      await openWith(t, store, PuzzleLibrary.ready(const []));
      final tag = store.games.single.flagged.first.tags.first;
      await t.tap(key('practice-${tag.name}'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      final solver = t.widget<PuzzleSolverScreen>(
        find.byType(PuzzleSolverScreen),
      );
      expect(solver.title, tag.label);
      expect(solver.puzzles, isNotEmpty);
      expect(solver.puzzles.every((p) => p.tags.contains(tag)), isTrue);
    });

    testWidgets('else to library puzzles on it, and only when there are', (
      t,
    ) async {
      final early = Puzzle(
        id: 'lib:1',
        fen: ladderFen,
        solution: ladder().solution,
        source: PuzzleSource.library,
        themes: const ['opening'],
        rating: 800,
      );
      final store = await populatedStore();
      // Its mistakes have no positions to train on.
      await openWith(t, store, PuzzleLibrary.ready([early]));
      expect(
        key('practice-${MistakeTag.openingDevelopment.name}'),
        findsOneWidget,
      );
      expect(key('profile-tag-hangingPiece'), findsOneWidget);
      expect(key('practice-hangingPiece'), findsNothing);
      await t.tap(key('practice-${MistakeTag.openingDevelopment.name}'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      final solver = t.widget<PuzzleSolverScreen>(
        find.byType(PuzzleSolverScreen),
      );
      expect(solver.puzzles.single.id, 'lib:1');
    });
  });

  group('Continue', () {
    testWidgets('goes back to the move the user was on', (t) async {
      phone(t, const Size(390, 1100));
      final session = testSession(user: 'alice');
      await t.pumpWidget(testApp(session));
      await t.pumpAndSettle();
      await t.tap(key(_recent));
      await t.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await t.tap(key('next'));
        await t.pumpAndSettle();
      }
      await t.tap(key('back'));
      await t.pumpAndSettle();
      await t.tap(key('continue-card'));
      await t.pumpAndSettle();
      expect(t.widget<GameViewer>(find.byType(GameViewer)).initialIndex, 3);
      expect(find.text('Start position'), findsNothing);

      // Also after the app was closed.
      final later = AppSession();
      await later.load();
      expect(later.lastGame!.index, 3);
    });

    test('games saved before this start at the beginning', () async {
      SharedPreferences.setMockInitialValues({
        'last-game':
            '{"white":"a","black":"b","result":"*","pgn":"1. e4 e5",'
            '"bottomIsWhite":true,"savedAt":1765900000000,"online":false}',
      });
      final session = AppSession();
      await session.load();
      expect(session.lastGame!.index, 0);
    });

    test('another game starts at its own beginning', () async {
      SharedPreferences.setMockInitialValues({});
      SavedGame game(String pgn) => SavedGame(
        white: 'a',
        black: 'b',
        result: '*',
        pgn: pgn,
        bottomIsWhite: true,
        savedAt: DateTime(2026, 12),
      );
      final session = AppSession();
      await session.load();
      await session.recordGame(game('1. e4 e5 2. Nf3'));
      await session.rememberPlace(3);
      await session.recordGame(game('1. d4 d5'));
      final later = AppSession();
      await later.load();
      expect(later.lastGame!.pgn, '1. d4 d5');
      expect(later.lastGame!.index, 0);
    });
  });

  testWidgets('a perfect session has nothing that comes back', (t) async {
    Future<void> show({required int clean}) => t.pumpWidget(
      MaterialApp(
        home: SessionSummary(
          solved: 10,
          clean: clean,
          total: 10,
          doneLabel: 'Back',
        ),
      ),
    );
    await show(clean: 10);
    expect(find.textContaining('struggled'), findsNothing);
    await show(clean: 9);
    expect(find.textContaining('struggled'), findsOneWidget);
  });

  testWidgets('Games can be tried again after a failure', (t) async {
    var online = false;
    final good = fakeChessCom();
    final api = MockClient((r) async {
      if (!online) throw http.ClientException('offline');
      return good.get(r.url);
    });
    await t.pumpWidget(testApp(testSession(user: 'alice', api: api)));
    await t.pumpAndSettle();
    await t.tap(key('nav-games'));
    await t.pumpAndSettle();
    expect(key('error'), findsOneWidget);
    online = true;
    await t.tap(key('retry-games'));
    await t.pumpAndSettle();
    expect(key('error'), findsNothing);
    expect(
      key('game-https://www.chess.com/game/live/1765900000'),
      findsOneWidget,
    );
  });

  testWidgets('short words never break in two with very large text', (t) async {
    await useRealFonts(t);
    phone(t, const Size(320, 700));
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    void oneLine(String word) {
      final box = find.descendant(
        of: find.text(word),
        matching: find.byType(RichText),
      );
      final style = t.widget<RichText>(box).text.style!;
      expect(
        t.getSize(box).height,
        lessThan(2 * style.fontSize! * 1.9),
        reason: word,
      );
    }

    await t.pumpWidget(
      MaterialApp(
        theme: knightBuddyTheme(),
        home: const Scaffold(
          body: Column(
            children: [
              ResultChip(GameOutcome.draw),
              ResultChip(GameOutcome.loss),
              ResultChip(null),
            ],
          ),
        ),
      ),
    );
    ['Draw', 'Loss', 'None'].forEach(oneLine);

    final session = testSession(user: 'alice');
    await session.load();
    await t.pumpWidget(
      sessionScope(
        session,
        MaterialApp(theme: knightBuddyTheme(), home: const PlaySetupScreen()),
      ),
    );
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Random'), 100);
    ['White', 'Random', 'Black'].forEach(oneLine);
  });

  testWidgets('the buttons under a game are easy to hit', (t) async {
    phone(t, const Size(390, 1100));
    await t.pumpWidget(testApp(testSession(user: 'alice')));
    await t.pumpAndSettle();
    await t.tap(key(_recent));
    await t.pumpAndSettle();
    for (final k in ['options', 'next-flag', 'prev', 'next']) {
      expect(t.getSize(key(k)).height, greaterThanOrEqualTo(48), reason: k);
    }
  });
}
