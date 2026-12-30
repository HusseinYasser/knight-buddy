import 'dart:async';
import 'dart:convert';

import 'package:knight_buddy/engine/uci_engine.dart';
import 'package:knight_buddy/learning/game_index.dart';
import 'package:knight_buddy/learning/profile_catch_up.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/models/chesscom_game.dart';
import 'package:knight_buddy/screens/chesscom_screen.dart';
import 'package:knight_buddy/services/chesscom_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import '../shell/shell_support.dart';

/// chess.com whose games endpoint answers with [month], and every other with
/// [other] when that is given.
MockClient chessCom(Object? month, {Object? other}) => MockClient((req) async {
  if (other != null) return http.Response(json.encode(other), 200);
  return http.Response(
    json.encode(
      req.url.path.endsWith('/archives')
          ? {
              'archives': [
                'https://api.chess.com/pub/player/alice/games/2026/12',
              ],
            }
          : month,
    ),
    200,
  );
});

void main() {
  group('a game that was aborted', () {
    final game = ChessComGame.tryParse(
      apiGame(endTime: 5, whiteResult: 'aborted', blackResult: 'aborted'),
    )!;

    test('is nobody\'s loss', () {
      expect(game.outcomeFor('alice'), isNull);
      expect(game.outcomeFor('bob'), isNull);
    });

    test('is left out of the results', () {
      expect(GameIndexEntry.fromChessCom(game, 'alice'), isNull);
    });
  });

  test('an abandoned game is a loss for the one who left', () {
    final game = ChessComGame.tryParse(
      apiGame(endTime: 5, whiteResult: 'win', blackResult: 'abandoned'),
    )!;
    expect(game.outcomeFor('alice'), GameOutcome.win);
    expect(game.outcomeFor('bob'), GameOutcome.loss);
  });

  group('answers of an unexpected shape', () {
    test('are reported in plain words', () async {
      final wrong = <Object?>[
        [1, 2, 3],
        'text',
        {'archives': 'none'},
        {
          'archives': [1, 2],
        },
      ];
      for (final body in wrong) {
        final client = ChessComClient(httpClient: chessCom(null, other: body));
        await expectLater(
          client.fetchRecentGames('alice'),
          throwsA(isA<ChessComException>()),
          reason: '$body',
        );
      }
      final list = ChessComClient(httpClient: chessCom(null, other: [1]));
      await expectLater(
        list.fetchProfile('alice'),
        throwsA(isA<ChessComException>()),
      );
      await expectLater(
        list.fetchStats('alice'),
        throwsA(isA<ChessComException>()),
      );
    });

    test('one damaged game does not hide the others', () async {
      final client = ChessComClient(
        httpClient: chessCom({
          'games': [
            7,
            {...apiGame(endTime: 2), 'white': 'alice'},
            {
              ...apiGame(endTime: 3),
              'white': {'username': 'alice', 'rating': '1500', 'result': 4},
            },
            apiGame(endTime: 4),
          ],
        }),
      );
      final games = await client.fetchRecentGames('alice');
      expect(games.map((g) => g.endTime.millisecondsSinceEpoch), [4000]);
    });
  });

  test('the background analysis never stays stuck on an odd answer', () async {
    final c = ProfileCatchUp(
      client: ChessComClient(httpClient: chessCom(null, other: [1])),
      store: ProfileStore(storage: MemoryProfileStorage())..switchTo('alice'),
      startEngine: () async => throw const EngineException('no engine'),
      username: () => 'alice',
    );
    await c.start();
    expect(c.status, CatchUpStatus.failed);
    expect(c.isBusy, isFalse);
  });

  testWidgets('a slow answer for one player never replaces the next one\'s', (
    t,
  ) async {
    final slow = Completer<void>();
    final client = ChessComClient(
      httpClient: MockClient((req) async {
        final name = req.url.pathSegments[2];
        if (name == 'alice') await slow.future;
        if (req.url.path.endsWith('/archives')) {
          return http.Response(
            json.encode({
              'archives': ['https://api.chess.com/pub/player/$name/games/1/2'],
            }),
            200,
          );
        }
        return http.Response(
          json.encode({
            'games': [
              apiGame(endTime: 9, white: name, black: 'rival-of-$name'),
            ],
          }),
          200,
        );
      }),
    );
    Widget app(String user) => MaterialApp(
      home: ChessComScreen(client: client, initialUsername: user),
    );
    await t.pumpWidget(app('alice'));
    await t.pump();
    await t.pumpWidget(app('carol')); // the account changed meanwhile
    await t.pumpAndSettle();
    expect(find.textContaining('rival-of-carol'), findsOneWidget);

    slow.complete();
    await t.pumpAndSettle();
    expect(find.textContaining('rival-of-carol'), findsOneWidget);
    expect(find.textContaining('rival-of-alice'), findsNothing);
  });
}
