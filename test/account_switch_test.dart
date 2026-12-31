import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knight_buddy/learning/game_profile.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/puzzles/puzzle_progress_store.dart';

/// Storage as slow as a phone's.
const _slow = Duration(milliseconds: 5);

class _SlowProfiles extends MemoryProfileStorage {
  @override
  Future<String?> read(String bucket) =>
      Future.delayed(_slow, () => super.read(bucket));
  @override
  Future<void> write(String bucket, String value) =>
      Future.delayed(_slow * 3, () => super.write(bucket, value));
}

class _SlowProgress extends MemoryPuzzleProgressStorage {
  @override
  Future<String?> read(String bucket) =>
      Future.delayed(_slow, () => super.read(bucket));
  @override
  Future<void> write(String bucket, String json) =>
      Future.delayed(_slow * 3, () => super.write(bucket, json));
}

GameProfile _game(String id) => GameProfile(
  id: id,
  color: Side.white,
  playedAt: 1000,
  userMoves: 20,
  flagged: const [],
);

void main() {
  group('quick account changes lose nothing', () {
    test('a game recorded while the account is still being read', () async {
      final storage = _SlowProfiles();
      final store = ProfileStore(storage: storage);
      await store.switchTo('bob');
      await store.record(_game('1'), owner: 'bob');

      store.switchTo('alice').ignore();
      final recorded = store.record(_game('2'), owner: 'bob');
      store.switchTo('bob').ignore();
      expect(await recorded, isTrue);

      final again = ProfileStore(storage: storage);
      await again.switchTo('bob');
      expect(again.games.map((g) => g.id), unorderedEquals(['1', '2']));
    });

    test('a game still being saved when the account comes back', () async {
      final storage = _SlowProfiles();
      final store = ProfileStore(storage: storage);
      await store.switchTo('bob');
      final first = store.record(_game('1'), owner: 'bob');
      await pumpEventQueue(times: 3);
      store.switchTo('alice').ignore();
      await store.switchTo('bob');
      expect(store.contains('1'), isTrue);
      await store.record(_game('2'), owner: 'bob');
      await first;
      final again = ProfileStore(storage: storage);
      await again.switchTo('bob');
      expect(again.games, hasLength(2));
    });

    test('puzzles and their level', () async {
      final storage = _SlowProgress();
      final store = PuzzleProgressStore(storage: storage);
      await store.switchTo('bob');
      await store.record('1', solved: true, clean: true);

      store.switchTo('alice').ignore();
      final recorded = store.record('2', solved: true, clean: true);
      store.switchTo('bob').ignore();
      await recorded;
      store.switchTo('alice').ignore();
      store.switchTo('bob').ignore();
      await store.applyLevelResult(clean: true, initial: 1000);

      final again = PuzzleProgressStore(storage: storage);
      await again.switchTo('bob');
      expect(again.all.keys, unorderedEquals(['1', '2']));
    });
  });
}
