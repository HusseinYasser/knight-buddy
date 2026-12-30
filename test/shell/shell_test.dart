import 'dart:async';
import 'dart:convert';

import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/services/chesscom_client.dart';
import 'package:knight_buddy/widgets/skeleton.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shell_support.dart';

void main() {
  group('bottom navigation', () {
    testWidgets('switches tabs and keeps each tab alive', (tester) async {
      await tester.pumpWidget(testApp(testSession(user: 'alice')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-hero')), findsOneWidget);

      await tester.tap(find.byKey(const Key('nav-puzzles')));
      // The knight bobs forever, so settle by time rather than by quiet.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('puzzles-blurb')), findsOneWidget);

      await tester.tap(find.byKey(const Key('nav-more')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('more-user')), findsOneWidget);

      await tester.tap(find.byKey(const Key('nav-home')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      // Home was not rebuilt from scratch: its data is still there.
      expect(find.byKey(const Key('rating-rapid')), findsOneWidget);
      expect(find.text('624'), findsOneWidget);
    });

    testWidgets('tab targets are at least 48 dp', (tester) async {
      await tester.pumpWidget(testApp(testSession()));
      await tester.pumpAndSettle();
      for (final tab in ['home', 'games', 'puzzles', 'more']) {
        final size = tester.getSize(find.byKey(Key('nav-$tab')));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
    });
  });

  testWidgets('nav bar has no ripple, highlight or scale animation', (
    tester,
  ) async {
    await tester.pumpWidget(testApp(testSession()));
    await tester.pumpAndSettle();
    final bar = find.ancestor(
      of: find.byKey(const Key('nav-home')),
      matching: find.byType(Row),
    );
    expect(
      find.descendant(of: bar, matching: find.byType(InkResponse)),
      findsNothing,
    );
    expect(
      find.descendant(of: bar, matching: find.byType(AnimatedScale)),
      findsNothing,
    );
  });

  group('home', () {
    testWidgets('empty state asks to connect chess.com', (tester) async {
      await tester.pumpWidget(testApp(testSession()));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('connect-card')), findsOneWidget);
      expect(find.byKey(const Key('rating-rapid')), findsNothing);
      expect(
        find.text("We'll turn your mistakes into practice."),
        findsOneWidget,
      );
      // It comes before the general buttons.
      expect(
        tester.getRect(find.byKey(const Key('connect-card'))).bottom,
        lessThan(tester.getRect(find.byKey(const Key('analyze-game'))).top),
      );
    });

    testWidgets('connecting a real user fills in ratings and games', (
      tester,
    ) async {
      phone(tester, const Size(390, 1100));
      await tester.pumpWidget(testApp(testSession()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('home-username')), 'alice');
      await tester.tap(find.byKey(const Key('home-connect')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('connect-card')), findsNothing);
      expect(find.text('624'), findsOneWidget);
      expect(find.text('578'), findsOneWidget);
      expect(find.text('vs bob (494)'), findsOneWidget);
    });

    testWidgets('disconnecting clears the Games tab', (tester) async {
      phone(tester, const Size(390, 1100));
      final session = testSession(user: 'alice');
      await tester.pumpWidget(testApp(session));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav-games')));
      await tester.pumpAndSettle();
      final name = find.byKey(const Key('username-input'));
      expect(tester.widget<TextField>(name).controller!.text, 'alice');
      expect(find.textContaining('bob'), findsWidgets);

      await session.setUsername(null);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(name).controller!.text, isEmpty);
      expect(find.textContaining('bob'), findsNothing);
    });

    testWidgets('the phone\'s clock is dark on the light page', (tester) async {
      await tester.pumpWidget(testApp(testSession()));
      await tester.pumpAndSettle();
      expect(
        SystemChrome.latestStyle?.statusBarIconBrightness,
        Brightness.dark,
      );
    });

    testWidgets('an unknown user shows the error and stays disconnected', (
      tester,
    ) async {
      phone(tester, const Size(390, 844));
      await tester.pumpWidget(testApp(testSession()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('home-username')), 'nobody');
      await tester.tap(find.byKey(const Key('home-connect')));
      await tester.pumpAndSettle();
      expect(find.textContaining('No chess.com user'), findsOneWidget);
      expect(find.byKey(const Key('connect-card')), findsOneWidget);
    });

    testWidgets('shows skeletons while loading, then the data', (tester) async {
      phone(tester, const Size(390, 1100));
      final hold = Completer<void>();
      await tester.pumpWidget(
        testApp(
          testSession(
            user: 'alice',
            api: fakeChessCom(delay: hold.future),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.byKey(const Key('games-loading')), findsOneWidget);
      expect(find.byType(Skeleton), findsWidgets);

      hold.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('games-loading')), findsNothing);
      expect(find.text('vs bob (494)'), findsOneWidget);
    });

    testWidgets('a failing stats call leaves dashes, games still show', (
      tester,
    ) async {
      phone(tester, const Size(390, 1100));
      await tester.pumpWidget(
        testApp(testSession(user: 'alice', api: fakeChessCom(stats: false))),
      );
      await tester.pumpAndSettle();
      expect(find.text('-'), findsNWidgets(3));
      expect(find.text('vs bob (494)'), findsOneWidget);
    });

    testWidgets('an empty month says so', (tester) async {
      phone(tester, const Size(390, 1100));
      await tester.pumpWidget(
        testApp(testSession(user: 'alice', api: fakeChessCom(games: false))),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('games-empty')), findsOneWidget);
    });

    testWidgets('a recent game opens in the viewer from the user\'s side', (
      tester,
    ) async {
      phone(tester, const Size(390, 1100));
      await tester.pumpWidget(testApp(testSession(user: 'alice')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(
          const Key('recent-https://www.chess.com/game/live/1765900000'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Start position'), findsOneWidget);
    });

    testWidgets('opening a game makes a Continue card', (tester) async {
      phone(tester, const Size(390, 1100));
      await tester.pumpWidget(testApp(testSession(user: 'alice')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('continue-card')), findsNothing);
      await tester.tap(
        find.byKey(
          const Key('recent-https://www.chess.com/game/live/1765900000'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('continue-card')), findsOneWidget);
    });

    testWidgets('Analyze a game opens the import screen', (tester) async {
      await tester.pumpWidget(testApp(testSession()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('analyze-game')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pgn-input')), findsOneWidget);
    });
  });

  group('more', () {
    testWidgets('disconnect forgets the user', (tester) async {
      final session = testSession(user: 'alice');
      await tester.pumpWidget(testApp(session));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('nav-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('more-disconnect')));
      await tester.pumpAndSettle();
      expect(session.username, isNull);
      expect(find.byKey(const Key('more-connect')), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('chesscom-user'), isNull);
    });
  });

  group('motion', () {
    testWidgets('skeletons hold still when animations are disabled', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(body: Skeleton(width: 80, height: 12)),
          ),
        ),
      );
      // Would never settle if the shimmer kept repeating.
      await tester.pumpAndSettle();
    });

    testWidgets('splash plays, then hands over to the app', (tester) async {
      await tester.pumpWidget(
        testApp(testSession(), splash: const Duration(milliseconds: 1000)),
      );
      await tester.pump();
      expect(find.text('Learn from every game'), findsOneWidget);
      expect(find.byKey(const Key('home-hero')), findsNothing);
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();
      expect(find.text('Learn from every game'), findsNothing);
      expect(find.byKey(const Key('home-hero')), findsOneWidget);
    });
  });

  group('session', () {
    test('remembers the user and last game across launches', () async {
      SharedPreferences.setMockInitialValues({});
      final a = AppSession(client: ChessComClient(httpClient: fakeChessCom()));
      await a.load();
      await a.setUsername('alice');
      final game = SavedGame(
        white: 'alice',
        black: 'bob',
        result: '1-0',
        pgn: '1. e4 e5',
        bottomIsWhite: true,
        savedAt: DateTime(2026, 12, 1),
        online: true,
      );
      await a.recordGame(game);

      final b = AppSession(client: ChessComClient(httpClient: fakeChessCom()));
      await b.load();
      expect(b.username, 'alice');
      expect(b.lastGame?.white, 'alice');
      expect(b.lastGame?.online, isTrue);
      expect(b.lastGame?.bottomIsWhite, isTrue);
    });

    test('disconnecting forgets the last chess.com game, not a pasted '
        'one', () async {
      SavedGame saved({required bool online}) => SavedGame(
        white: 'alice',
        black: 'bob',
        result: '1-0',
        pgn: '1. e4 e5',
        bottomIsWhite: true,
        savedAt: DateTime(2026, 12, 1),
        online: online,
      );
      for (final online in [true, false]) {
        SharedPreferences.setMockInitialValues({});
        AppSession session() =>
            AppSession(client: ChessComClient(httpClient: fakeChessCom()));
        final a = session();
        await a.load();
        await a.setUsername('alice');
        await a.recordGame(saved(online: online));
        await a.setUsername(null);
        expect(a.lastGame == null, online);
        final b = session();
        await b.load();
        expect(b.lastGame == null, online);
      }
    });

    test('a corrupt saved game is ignored, not fatal', () async {
      SharedPreferences.setMockInitialValues({'last-game': '{not json'});
      final s = AppSession(client: ChessComClient(httpClient: fakeChessCom()));
      await s.load();
      expect(s.loaded, isTrue);
      expect(s.lastGame, isNull);
    });

    test('connect rejects an unknown user without saving it', () async {
      SharedPreferences.setMockInitialValues({});
      final s = AppSession(client: ChessComClient(httpClient: fakeChessCom()));
      await s.load();
      expect(await s.connect('nobody'), contains('No chess.com user'));
      expect(s.username, isNull);
      expect(await s.connect('alice'), isNull);
      expect(s.username, 'alice');
    });
  });

  group('fetchStats', () {
    test('reads the last rating of each time class', () async {
      final stats = await ChessComClient(httpClient: fakeChessCom())
          .fetchStats('alice');
      expect(stats.rapid, 624);
      expect(stats.blitz, 578);
      expect(stats.bullet, isNull);
    });

    test('a server error becomes a ChessComException', () {
      final client = ChessComClient(
        httpClient: MockClient(
          (_) async => http.Response(json.encode({}), 500),
        ),
      );
      expect(client.fetchStats('alice'), throwsA(isA<ChessComException>()));
    });
  });
}
