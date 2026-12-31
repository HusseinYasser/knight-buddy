import 'dart:convert';

import 'package:knight_buddy/engine/engine_scope.dart';
import 'package:knight_buddy/models/chesscom_game.dart';
import 'package:knight_buddy/screens/chesscom_screen.dart';
import 'package:knight_buddy/services/chesscom_client.dart';
import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'engine/fake_engine.dart';

Map<String, dynamic> game({
  required int endTime,
  String white = 'alice',
  String black = 'bob',
  String whiteResult = 'win',
  String blackResult = 'resigned',
  String rules = 'chess',
  String? pgn,
}) => {
  'url': 'https://www.chess.com/game/live/$endTime',
  // Like real chess.com PGNs, carry the player names in the tags.
  'pgn': pgn ?? '[White "$white"]\n[Black "$black"]\n\n1. e4 e5 2. Nf3 Nc6 1-0',
  'time_class': 'blitz',
  'time_control': '300',
  'end_time': endTime,
  'rated': true,
  'rules': rules,
  'white': {'username': white, 'rating': 1500, 'result': whiteResult},
  'black': {'username': black, 'rating': 1480, 'result': blackResult},
};

MockClient fakeApi({Map<String, dynamic>? months}) => MockClient((req) async {
  final path = req.url.path;
  if (path == '/pub/player/alice/games/archives') {
    return http.Response(
      json.encode({
        'archives': [
          'https://api.chess.com/pub/player/alice/games/2026/10',
          'https://api.chess.com/pub/player/alice/games/2026/11',
        ],
      }),
      200,
    );
  }
  if (path == '/pub/player/alice/games/2026/10') {
    return http.Response(
      json.encode({
        'games': [game(endTime: 100)],
      }),
      200,
    );
  }
  if (path == '/pub/player/alice/games/2026/11') {
    return http.Response(
      json.encode({
        'games': [
          game(endTime: 200),
          game(endTime: 300, rules: 'chess960'),
          game(
            endTime: 400,
            white: 'bob',
            black: 'alice',
            blackResult: 'win',
            whiteResult: 'checkmated',
          ),
        ],
      }),
      200,
    );
  }
  if (path == '/pub/player/bob') {
    return http.Response(
      json.encode({'username': 'bob', 'title': 'GM', 'avatar': null}),
      200,
    );
  }
  if (path == '/pub/player/alice') {
    return http.Response(
      json.encode({
        'username': 'alice',
        'avatar': 'https://images.chesscomfiles.com/a.png',
      }),
      200,
    );
  }
  return http.Response('not found', 404);
});

void main() {
  group('ChessComGame', () {
    test('computes outcome, opponent and colour for either side', () {
      final asWhite = ChessComGame.tryParse(game(endTime: 1))!;
      expect(asWhite.outcomeFor('alice'), GameOutcome.win);
      expect(asWhite.outcomeFor('BOB'), GameOutcome.loss);
      expect(asWhite.opponentOf('alice'), 'bob');
      expect(asWhite.isWhite('Alice'), isTrue);

      final draw = ChessComGame.tryParse(
        game(endTime: 1, whiteResult: 'agreed', blackResult: 'agreed'),
      )!;
      expect(draw.outcomeFor('alice'), GameOutcome.draw);
    });

    test('skips variants', () {
      expect(
        ChessComGame.tryParse(game(endTime: 1, rules: 'chess960')),
        isNull,
      );
    });
  });

  group('ChessComClient', () {
    test('returns standard games newest first', () async {
      final games = await ChessComClient(httpClient: fakeApi())
          .fetchRecentGames('Alice');
      expect(games.map((g) => g.endTime.millisecondsSinceEpoch ~/ 1000), [
        400,
        200,
        100,
      ]);
    });

    test('only fetches the requested number of months', () async {
      final games = await ChessComClient(httpClient: fakeApi())
          .fetchRecentGames('alice', months: 1);
      expect(games.length, 2);
    });

    test('unknown user gives a friendly error', () async {
      expect(
        ChessComClient(httpClient: fakeApi()).fetchRecentGames('nobody'),
        throwsA(
          isA<ChessComException>().having(
            (e) => e.message,
            'message',
            contains('No chess.com user'),
          ),
        ),
      );
    });

    test('network failure gives a friendly error', () async {
      final client = ChessComClient(
        httpClient: MockClient((_) async => throw http.ClientException('x')),
      );
      expect(
        client.fetchRecentGames('alice'),
        throwsA(isA<ChessComException>()),
      );
    });

    test('empty username is rejected', () {
      expect(
        ChessComClient(httpClient: fakeApi()).fetchRecentGames('  '),
        throwsA(isA<ChessComException>()),
      );
    });
  });

  group('fetchProfile', () {
    test('parses title and avatar', () async {
      final p = await ChessComClient(httpClient: fakeApi()).fetchProfile('Bob');
      expect(p.username, 'bob');
      expect(p.title, 'GM');
      expect(p.avatarUrl, isNull);

      final a = await ChessComClient(httpClient: fakeApi())
          .fetchProfile('alice');
      expect(a.avatarUrl, startsWith('https://'));
    });

    test('unknown user throws a friendly error', () {
      expect(
        ChessComClient(httpClient: fakeApi()).fetchProfile('nobody'),
        throwsA(isA<ChessComException>()),
      );
    });
  });

  group('ChessComScreen', () {
    testWidgets('lists games and opens one in the viewer', (tester) async {
      await tester.pumpWidget(
        EngineScope(
          startEngine: () async => likeableEngine(),
          child: MaterialApp(
            home: ChessComScreen(client: ChessComClient(httpClient: fakeApi())),
          ),
        ),
      );
      await tester.enterText(find.byKey(const Key('username-input')), 'alice');
      await tester.tap(find.byKey(const Key('load-games')));
      await tester.pumpAndSettle();

      expect(find.text('Win'), findsNWidgets(3));
      expect(find.text('vs bob (1480)'), findsNWidgets(2));

      await tester.tap(
        find.byKey(const Key('game-https://www.chess.com/game/live/200')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Start position'), findsOneWidget);
    });

    testWidgets('shows the error for an unknown user', (tester) async {
      await tester.pumpWidget(
        EngineScope(
          startEngine: () async => likeableEngine(),
          child: MaterialApp(
            home: ChessComScreen(client: ChessComClient(httpClient: fakeApi())),
          ),
        ),
      );
      await tester.enterText(find.byKey(const Key('username-input')), 'nobody');
      await tester.tap(find.byKey(const Key('load-games')));
      await tester.pumpAndSettle();
      expect(find.textContaining('No chess.com user'), findsOneWidget);
    });
  });

  testWidgets('opens each game from the user\'s own side', (tester) async {
    Future<Side> openAndGetSide(int endTime) async {
      // Drop any previous app so each open starts from a fresh navigator.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        EngineScope(
          startEngine: () async => likeableEngine(),
          child: MaterialApp(
            home: ChessComScreen(client: ChessComClient(httpClient: fakeApi())),
          ),
        ),
      );
      await tester.enterText(find.byKey(const Key('username-input')), 'alice');
      await tester.tap(find.byKey(const Key('load-games')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(Key('game-https://www.chess.com/game/live/$endTime')),
      );
      await tester.pumpAndSettle();
      return tester.widget<Chessboard>(find.byType(Chessboard)).orientation;
    }

    expect(await openAndGetSide(200), Side.white); // alice was White
    expect(await openAndGetSide(400), Side.black); // alice was Black
  });

  testWidgets('loads player profiles into the viewer cards', (tester) async {
    await tester.pumpWidget(
      EngineScope(
        startEngine: () async => likeableEngine(),
        child: MaterialApp(
          home: ChessComScreen(client: ChessComClient(httpClient: fakeApi())),
        ),
      ),
    );
    await tester.enterText(find.byKey(const Key('username-input')), 'alice');
    await tester.tap(find.byKey(const Key('load-games')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('game-https://www.chess.com/game/live/200')),
    );
    await tester.pumpAndSettle();

    // bob's profile says GM; the badge shows up on his card.
    expect(find.text('GM'), findsOneWidget);
  });

  test('an outage at chess.com is said in plain words', () async {
    for (final status in [500, 503]) {
      final client = ChessComClient(
        httpClient: MockClient((_) async => http.Response('oops', status)),
      );
      await expectLater(
        client.fetchRecentGames('alice'),
        throwsA(
          isA<ChessComException>().having(
            (e) => e.message,
            'message',
            allOf(contains("isn't answering"), isNot(contains('$status'))),
          ),
        ),
      );
    }
  });
}
