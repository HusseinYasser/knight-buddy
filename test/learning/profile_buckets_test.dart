import 'dart:async';
import 'dart:convert';

import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/learning/game_profile.dart';
import 'package:knight_buddy/learning/profile_buckets.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/puzzles/puzzle_progress_store.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

GameProfile game(String id, {int at = 1000}) => GameProfile(
  id: id,
  color: Side.black,
  playedAt: at,
  userMoves: 20,
  flagged: const [],
);

String profileJson(List<GameProfile> games) => jsonEncode({
  'v': 2,
  'games': [for (final g in games) g.toJson()],
});

/// The id of chess.com game [n].
String link(String n) => 'https://www.chess.com/game/live/$n';

/// A record of game [n] as older builds saved it: it names no owner, but its
/// PGN says who played Black.
GameProfile oldGame(String n, {required String black, int at = 1000}) =>
    GameProfile(
      id: link(n),
      color: Side.black,
      playedAt: at,
      userMoves: 20,
      flagged: const [],
      pgn: '[White "someone"]\n[Black "$black"]\n\n1. e4 e5 *',
    );

String puzzleJson(Map<String, int> lastSeen, {List<String> days = const []}) =>
    jsonEncode({
      'v': 1,
      'p': {
        for (final e in lastSeen.entries)
          e.key: {'a': 1, 's': true, 'k': 1, 'b': 2, 'l': e.value, 'd': 9},
      },
      'd': days,
    });

/// Storage whose reads of one bucket wait for a completer.
class _SlowBucket extends MemoryProfileStorage {
  _SlowBucket(this.slow, this.release);

  final String slow;
  final Completer<void> release;

  @override
  Future<String?> read(String bucket) async {
    if (bucket == slow) await release.future;
    return super.read(bucket);
  }
}

void main() {
  group('bucket names', () {
    test('lower case and trimmed; no account is the local bucket', () {
      expect(bucketFor(' TestPlayerTwo '), 'testplayertwo');
      expect(bucketFor(null), localBucket);
      expect(bucketFor('  '), localBucket);
      // '@' cannot be in a chess.com username, so no account ever lands here.
      expect(localBucket, contains('@'));
    });
  });

  group('one profile per account', () {
    test('two accounts do not mix, and each one comes back', () async {
      final storage = MemoryProfileStorage();
      final store = ProfileStore(storage: storage);

      await store.switchTo('Alice');
      await store.record(game('a1'), owner: store.bucket);
      await store.record(game('a2', at: 2000), owner: store.bucket);

      await store.switchTo('bob');
      expect(store.isEmpty, isTrue);
      await store.record(game('b1'), owner: store.bucket);
      expect([for (final g in store.games) g.id], ['b1']);

      await store.switchTo('alice'); // same account, any case
      expect([for (final g in store.games) g.id], ['a2', 'a1']);

      // Straight from storage too, as another run of the app would read it.
      final again = ProfileStore(storage: storage);
      await again.switchTo('BOB');
      expect([for (final g in again.games) g.id], ['b1']);
    });

    test('a profile refuses the record of another owner', () async {
      final store = ProfileStore(storage: MemoryProfileStorage());
      await store.switchTo('bob');
      // A game of Alice's that finished just after the switch.
      expect(await store.record(game('a1'), owner: 'Alice'), isFalse);
      expect(store.isEmpty, isTrue);
      expect(await store.record(game('b1'), owner: 'Bob'), isTrue);
      expect(store.games.single.id, 'b1');
    });

    test('a saved record that names another owner is dropped', () async {
      final storage = MemoryProfileStorage();
      final alice = ProfileStore(storage: storage);
      await alice.switchTo('alice');
      await alice.record(game('a1'), owner: 'alice');
      storage.byBucket['bob'] = storage.byBucket['alice']!;
      final bob = ProfileStore(storage: storage);
      await bob.switchTo('bob');
      expect(bob.isEmpty, isTrue);
      expect(storage.byBucket['bob'], isNot(contains('a1')));
      expect(storage.byBucket['alice'], contains('a1'));
    });

    test('old records stay only when shown to be the own games', () async {
      const link = 'https://www.chess.com/game/live/';
      String pgn(String white, String black) =>
          '[White "$white"]\n[Black "$black"]\n\n1. e4 e5 *';
      Map<String, Object?> old(String id, String color, {String? pgn}) => {
        'id': id,
        'c': color,
        'at': 1000,
        'n': 20,
        'pg': ?pgn,
        'm': <Object>[],
      };
      final storage = MemoryProfileStorage();
      storage.byBucket['alice'] = jsonEncode({
        'v': 3,
        'games': [
          old('${link}1', 'b'), // listed by chess.com
          old('${link}2', 'w'), // listed, but with the other colour
          old('${link}3', 'w', pgn: pgn('Alice', 'bob')), // named in the PGN
          old('${link}4', 'w', pgn: pgn('carol', 'bob')), // other people
          old('${link}5', 'w'), // nothing to show for it
          old('pgn:123', 'w', pgn: pgn('Alice', 'bob')), // pasted
        ],
        'index': [
          for (final n in [1, 2])
            {'id': '$link$n', 'at': 1, 'tc': 'blitz', 'r': 'w', 'c': 'b'},
        ],
      });
      final store = ProfileStore(storage: storage);
      await store.switchTo('alice');
      expect({for (final g in store.games) g.id}, {'${link}1', '${link}3'});
      // Gone for good, and the ones that stay now name their owner.
      final again = ProfileStore(storage: storage);
      await again.switchTo('alice');
      expect(again.games, hasLength(2));
      expect(storage.byBucket['alice'], isNot(contains('pgn:123')));
      expect(storage.byBucket['alice'], contains('"ow":"alice"'));
    });

    test('no account has its own (local) profile', () async {
      final store = ProfileStore(storage: MemoryProfileStorage());
      await store.switchTo('alice');
      await store.record(game('a1'), owner: store.bucket);
      await store.switchTo(null);
      expect(store.isEmpty, isTrue);
      expect(store.bucket, localBucket);
      await store.record(game('l1'), owner: store.bucket);
      await store.switchTo('alice');
      expect([for (final g in store.games) g.id], ['a1']);
    });

    test('clearing forgets only the current account', () async {
      final store = ProfileStore(storage: MemoryProfileStorage());
      await store.switchTo('alice');
      await store.record(game('a1'), owner: store.bucket);
      await store.switchTo('bob');
      await store.record(game('b1'), owner: store.bucket);
      await store.clear();
      expect(store.isEmpty, isTrue);
      await store.switchTo('alice');
      expect(store.games, hasLength(1));
    });

    test('a slow read for the account we left is thrown away', () async {
      final release = Completer<void>();
      final storage = _SlowBucket('alice', release);
      storage.byBucket['alice'] = profileJson([oldGame('a1', black: 'alice')]);
      storage.byBucket['bob'] = profileJson([oldGame('b1', black: 'bob')]);
      final store = ProfileStore(storage: storage);

      final slow = store.switchTo('alice');
      await store.switchTo('bob');
      expect([for (final g in store.games) g.id], [link('b1')]);

      release.complete();
      await slow;
      expect(store.bucket, 'bob');
      expect(
        [for (final g in store.games) g.id],
        [link('b1')],
        reason: 'not a1',
      );
      expect(store.loaded, isTrue);
    });

    test('puzzle progress is per account as well, level included', () async {
      final storage = MemoryPuzzleProgressStorage();
      final store = PuzzleProgressStore(storage: storage);

      await store.switchTo('alice');
      await store.record('p1', solved: true, clean: true);
      await store.applyLevelResult(clean: true, initial: 620);
      expect(store.totalSolved, 1);

      await store.switchTo('bob');
      expect(store.totalSolved, 0);
      expect(store.progressOf('p1').isNew, isTrue);
      expect(store.levelFor(900).target, 1200);
      await store.record('p2', solved: true, clean: false);

      await store.switchTo('alice');
      expect(store.progressOf('p1').solved, isTrue);
      expect(store.progressOf('p2').isNew, isTrue);
      expect(store.levelFor(900).target, isNot(900));

      await store.clear();
      await store.switchTo('bob');
      expect(store.progressOf('p2').solved, isTrue);
    });
  });

  group('migration of the old single profile', () {
    Future<SharedPreferences> prefs(Map<String, Object> values) async {
      SharedPreferences.setMockInitialValues(values);
      return SharedPreferences.getInstance();
    }

    test('moves to the connected account, once', () async {
      final p = await prefs({
        profileBaseKey: profileJson([game('g1')]),
        puzzleBaseKey: puzzleJson({'p1': 5}, days: ['2026-12-01']),
      });

      await ProfileMigration.run(p, username: 'TestUser');

      expect(p.getString(profileBaseKey), isNull);
      expect(p.getString(puzzleBaseKey), isNull);
      expect(p.getString('mistake-profile:testuser'), contains('"g1"'));
      expect(p.getString('puzzle-progress:testuser'), contains('"p1"'));
      expect(p.getString('mistake-profile:@local'), isNull);

      // Idempotent: nothing changes, even if the old key comes back.
      final before = p.getString('mistake-profile:testuser');
      await p.setString(profileBaseKey, profileJson([game('ghost')]));
      await ProfileMigration.run(p, username: 'testuser');
      await ProfileMigration.run(p, username: 'other');
      expect(p.getString('mistake-profile:testuser'), before);
      expect(p.getString('mistake-profile:other'), isNull);
    });

    test(
      'with no account it goes to local, then to the first account connected',
      () async {
        final p = await prefs({
          profileBaseKey: profileJson([game('g1')]),
          puzzleBaseKey: puzzleJson({'p1': 5}),
        });

        await ProfileMigration.run(p);
        expect(p.getString(profileBaseKey), isNull);
        expect(p.getString('mistake-profile:@local'), contains('"g1"'));
        expect(p.getString('puzzle-progress:@local'), contains('"p1"'));

        // Running again with no account changes nothing.
        await ProfileMigration.run(p);
        expect(p.getString('mistake-profile:@local'), contains('"g1"'));

        await ProfileMigration.run(p, username: 'Alice');
        expect(p.getString('mistake-profile:alice'), contains('"g1"'));
        expect(p.getString('puzzle-progress:alice'), contains('"p1"'));
        expect(p.getString('mistake-profile:@local'), isNull);
        expect(p.getString('puzzle-progress:@local'), isNull);

        // Idempotent.
        final snapshot = p.getString('mistake-profile:alice');
        await ProfileMigration.run(p, username: 'alice');
        expect(p.getString('mistake-profile:alice'), snapshot);
      },
    );

    test('local data is attached to the first account only', () async {
      final p = await prefs({});
      await ProfileMigration.run(p, username: 'alice'); // nothing to attach
      // Later, signed out, something is collected locally ...
      await p.setString('mistake-profile:@local', profileJson([game('l1')]));
      // ... and a second account is connected: it does not get it.
      await ProfileMigration.run(p, username: 'bob');
      expect(p.getString('mistake-profile:bob'), isNull);
      expect(p.getString('mistake-profile:@local'), contains('"l1"'));
    });

    test('data meeting data is merged, nothing is dropped', () async {
      final p = await prefs({
        'mistake-profile:alice': profileJson([game('x', at: 5), game('a')]),
        'puzzle-progress:alice': puzzleJson({'p1': 10, 'p2': 1}, days: ['d1']),
        'mistake-profile:@local': profileJson([game('x', at: 1), game('l')]),
        'puzzle-progress:@local': puzzleJson({'p1': 99, 'p3': 4}, days: ['d2']),
      });
      await p.setBool('profiles-migrated-v1', true);

      await ProfileMigration.run(p, username: 'alice');

      final profile = jsonDecode(p.getString('mistake-profile:alice')!) as Map;
      final games = {
        for (final g in profile['games'] as List) (g as Map)['id']: g['at'],
      };
      expect(games.keys, containsAll(['x', 'a', 'l']));
      expect(games['x'], 5, reason: 'the data already in place wins a tie');

      final puzzles = jsonDecode(p.getString('puzzle-progress:alice')!) as Map;
      final progress = puzzles['p'] as Map;
      expect(progress.keys, containsAll(['p1', 'p2', 'p3']));
      expect((progress['p1'] as Map)['l'], 99, reason: 'seen last wins');
      expect(puzzles['d'], ['d1', 'd2']);
    });

    test('damaged data is kept, not crashed on', () async {
      final p = await prefs({
        profileBaseKey: 'not json',
        'mistake-profile:alice': profileJson([game('a')]),
      });
      await ProfileMigration.run(p, username: 'alice');
      expect(p.getString('mistake-profile:alice'), contains('"a"'));
    });
  });

  group('the session switches accounts', () {
    test(
      'first run after the update: the old profile goes to the account',
      () async {
        SharedPreferences.setMockInitialValues({
          'chesscom-user': 'Alice',
          profileBaseKey: profileJson([
            oldGame('g1', black: 'alice'),
            oldGame('g2', black: 'Alice', at: 2000),
          ]),
          puzzleBaseKey: puzzleJson({'p1': 5}),
        });
        final session = AppSession();
        await session.load();

        expect(session.profile.bucket, 'alice');
        expect(
          [for (final g in session.profile.games) g.id],
          [link('g2'), link('g1')],
        );
        expect(session.puzzles.progressOf('p1').solved, isTrue);
      },
    );

    test(
      'connecting another account shows its own history; the first comes back',
      () async {
        SharedPreferences.setMockInitialValues({
          'chesscom-user': 'alice',
          'mistake-profile:alice': profileJson([oldGame('a1', black: 'alice')]),
          'profiles-migrated-v1': true,
          'local-attached-v1': true,
        });
        final session = AppSession();
        await session.load();
        expect(session.profile.games, hasLength(1));

        var heard = 0;
        session.addListener(() => heard++);
        await session.setUsername('bob');
        expect(session.username, 'bob');
        expect(session.profile.isEmpty, isTrue);
        expect(session.profile.bucket, 'bob');
        expect(heard, 1, reason: 'one notification, after the data matches');
        await session.profile.record(game('b1'), owner: session.profile.bucket);

        // Disconnect: hidden, not deleted.
        await session.setUsername(null);
        expect(session.profile.isEmpty, isTrue);
        expect(session.profile.bucket, localBucket);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('mistake-profile:alice'), contains(link('a1')));
        expect(prefs.getString('mistake-profile:bob'), contains('"b1"'));

        await session.setUsername('Alice');
        expect([for (final g in session.profile.games) g.id], [link('a1')]);
      },
    );

    test(
      'the first account connected receives its own games collected with none',
      () async {
        SharedPreferences.setMockInitialValues({
          profileBaseKey: profileJson([
            oldGame('own', black: 'testuser'),
            oldGame('stranger', black: 'nobody'),
          ]),
        });
        final session = AppSession();
        await session.load();
        expect(session.profile.bucket, localBucket);
        expect(session.profile.isEmpty, isTrue, reason: 'nobody to confirm');

        await session.setUsername('TestUser');
        expect([for (final g in session.profile.games) g.id], [link('own')]);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('mistake-profile:@local'), isNull);

        await session.setUsername('someone');
        expect(session.profile.isEmpty, isTrue);
      },
    );
  });
}
