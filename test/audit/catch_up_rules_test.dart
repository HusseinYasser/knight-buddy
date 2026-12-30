import 'package:knight_buddy/analysis/analysis_cache.dart';
import 'package:knight_buddy/engine/engine_gate.dart';
import 'package:knight_buddy/learning/profile_catch_up.dart';
import 'package:knight_buddy/learning/profile_stats.dart';
import 'package:knight_buddy/learning/game_profile.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/services/chesscom_client.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';

import '../learning/catch_up_test.dart' show manyGames;
import '../learning/learning_support.dart';

void main() {
  ProfileCatchUp catchUp(ProfileStore store, int games, {int maxGames = 2}) =>
      ProfileCatchUp(
        client: ChessComClient(httpClient: manyGames(games)),
        store: store,
        startEngine: () async => realGameEngine(),
        gate: EngineGate(),
        username: () => 'testuser',
        maxGames: maxGames,
        cache: MemoryAnalysisCache(),
        clock: () => DateTime(2026, 12, 18, 9),
      );

  test(
    'older games the full profile has no room for are not offered',
    () async {
      // Room for 4 games, and chess.com lists 7.
      final store = ProfileStore(storage: MemoryProfileStorage(), maxGames: 4)
        ..switchTo('testuser');
      final c = catchUp(store, 7);
      await c.start();
      expect(store.games, hasLength(2));
      expect(c.moreGames, 2, reason: 'only what still fits');
      await c.start(asked: true);
      expect(store.games, hasLength(4));
      expect(c.moreGames, 0);

      // Asking again has nothing to do, instead of analysing the same games and
      // dropping them again, forever.
      await c.start(asked: true);
      expect(c.total, 0);
      expect(c.moreGames, 0);
    },
  );

  test(
    'after Cancel, coming back to the app does not start it again',
    () async {
      final store = ProfileStore(storage: MemoryProfileStorage())
        ..switchTo('testuser');
      final c = catchUp(store, 3);
      final run = c.start();
      c.cancel();
      await run;
      await c.start(); // what the app does when it comes to the front
      expect(c.status, CatchUpStatus.cancelled);
      await c.start(force: true); // the button still works
      expect(c.status, CatchUpStatus.done);
    },
  );

  test('no big mistakes this week or before is no change', () {
    final now = DateTime.utc(2026, 5, 20);
    final trend = ProfileStats.compute([
      for (final days in [1, 2, 3, 10, 11, 12])
        GameProfile(
          id: '$days',
          color: Side.white,
          playedAt: now.subtract(Duration(days: days)).millisecondsSinceEpoch,
          userMoves: 20,
          flagged: const [],
        ),
    ], now: now).trend!;
    expect(trend.improving, isFalse);
    expect(trend.slipping, isFalse);
  });
}
