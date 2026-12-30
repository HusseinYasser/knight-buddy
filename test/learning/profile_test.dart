import 'dart:convert';

import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/learning/game_profile.dart';
import 'package:knight_buddy/learning/mistake_tag.dart';
import 'package:knight_buddy/learning/profile_stats.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

import '../coach/real_game_fixture.dart';

FlaggedMove move({
  String game = 'g1',
  int ply = 10,
  MoveQuality quality = MoveQuality.blunder,
  bool miss = false,
  List<MistakeTag> tags = const [MistakeTag.hangingPiece],
  GamePhase phase = GamePhase.middlegame,
  int at = 1000,
}) => FlaggedMove(
  gameId: game,
  ply: ply,
  fenBefore: 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
  playedUci: 'a2a3',
  bestUci: 'e2e4',
  evalLossCp: 250,
  winLoss: 0.31,
  quality: quality,
  isMiss: miss,
  tags: tags,
  phase: phase,
  color: Side.black,
  timestamp: at,
);

GameProfile game(
  String id, {
  int at = 1000,
  int moves = 20,
  List<FlaggedMove> flagged = const [],
}) => GameProfile(
  id: id,
  color: Side.black,
  playedAt: at,
  userMoves: moves,
  flagged: flagged,
);

void main() {
  group('game identity', () {
    test('the chess.com link is the id', () {
      final g = ParsedGame.fromPgn(
        '[Link "https://www.chess.com/game/live/42"]\n\n1. e4 e5 *',
      );
      expect(gameIdFor(g), 'https://www.chess.com/game/live/42');
    });

    test('without a link the id is a stable hash of the game', () {
      final a = ParsedGame.fromPgn(realGamePgn);
      final b = ParsedGame.fromPgn(realGamePgn);
      final other = ParsedGame.fromPgn('1. e4 e5 2. Nf3 *');
      expect(gameIdFor(a), gameIdFor(b));
      expect(gameIdFor(a), startsWith('pgn:'));
      expect(gameIdFor(a), isNot(gameIdFor(other)));
      // Fixed value: the id is stored, so it must not change between builds.
      expect(gameIdFor(other), 'pgn:e4499b232dcdc95c');
    });

    test('the played date comes from the tags, newest source first', () {
      final g = ParsedGame.fromPgn(
        '[Date "2026.12.01"]\n[EndDate "2026.12.17"]\n[EndTime "18:22:10"]\n\n'
        '1. e4 e5 *',
      );
      expect(
        gamePlayedAt(g, fallback: DateTime(2000)),
        DateTime.utc(2026, 12, 17, 18, 22, 10),
      );
      final plain = ParsedGame.fromPgn('1. e4 e5 *');
      expect(gamePlayedAt(plain, fallback: DateTime(2000)), DateTime(2000));
    });

    test('the user is the player with the connected name, else nobody', () {
      final g = ParsedGame.fromPgn(realGamePgn);
      expect(userSideFor(g, username: 'testPLAYERtwo'), Side.black);
      expect(userSideFor(g, username: ' TESTOPPONENT '), Side.white);
      // Not a player, or no account: the game is nobody's.
      expect(userSideFor(g, username: 'nobody'), isNull);
      expect(userSideFor(g), isNull);
      expect(userSideFor(g, username: ''), isNull);
    });
  });

  group('building a game profile from an analysis', () {
    final parsed = ParsedGame.fromPgn(realGamePgn);
    final evals = realGameEvals();

    test('Black: 14 judged moves, two flagged, tagged', () {
      final p = buildGameProfile(
        game: parsed,
        evals: evals,
        user: Side.black,
        now: DateTime.utc(2026, 12, 18),
      );
      expect(p.color, Side.black);
      expect(p.userMoves, 14);
      expect([for (final m in p.flagged) m.ply], [4, 12]);
      expect(p.flagged[0].tags, [MistakeTag.hangingPiece]);
      expect(p.flagged[0].quality, MoveQuality.blunder);
      expect(p.flagged[0].serious, isTrue);
      expect(p.flagged[0].playedUci, 'g8h6');
      expect(p.flagged[0].bestUci, 'b8c6');
      expect(p.flagged[0].phase, GamePhase.opening);
      expect(p.flagged[0].color, Side.black);
      expect(p.flagged[0].evalLossCp, greaterThan(100));
      expect(p.flagged[1].tags, [MistakeTag.openingDevelopment]);
      expect(p.playedAt, DateTime.utc(2026, 12, 18).millisecondsSinceEpoch);
    });

    test('White: three inaccuracies, a mistake and the queen blunder', () {
      final p = buildGameProfile(game: parsed, evals: evals, user: Side.white);
      expect(
        {for (final m in p.flagged) m.ply: m.quality},
        {
          3: MoveQuality.inaccuracy,
          7: MoveQuality.inaccuracy,
          9: MoveQuality.inaccuracy,
          11: MoveQuality.mistake,
          13: MoveQuality.blunder,
        },
      );
      expect(
        [for (final m in p.flagged) m.serious],
        [false, false, false, true, true],
      );
      expect(p.flagged.last.tags, [MistakeTag.blunderedQueen]);
      expect(p.flagged.last.isMiss, isTrue);
    });

    test('moves whose positions are not analyzed are not judged', () {
      final partial = [...evals]..[10] = null;
      final p = buildGameProfile(
        game: parsed,
        evals: partial,
        user: Side.black,
      );
      expect(p.userMoves, lessThan(14));
    });
  });

  group('JSON', () {
    test('a flagged move survives a round trip', () {
      final m = move(tags: [MistakeTag.missedFork, MistakeTag.kingSafety]);
      final back = FlaggedMove.fromJson(jsonDecode(jsonEncode(m.toJson())))!;
      expect(back.tags, m.tags);
      expect(back.fenBefore, m.fenBefore);
      expect(back.color, Side.black);
      expect(back.quality, MoveQuality.blunder);
      expect(back.winLoss, closeTo(0.31, 0.001));
      expect(back.phase, GamePhase.middlegame);
    });

    test('a damaged record is skipped, an unknown tag is dropped', () {
      expect(FlaggedMove.fromJson({'g': 1}), isNull);
      expect(FlaggedMove.fromJson('nope'), isNull);
      final json = move().toJson()..['t'] = ['hangingPiece', 'futureTag'];
      expect(FlaggedMove.fromJson(json)!.tags, [MistakeTag.hangingPiece]);
      expect(GameProfile.fromJson({'id': 'x'}), isNull);
    });
  });

  group('ProfileStore', () {
    test('records are idempotent: the same game counts once', () async {
      final store = ProfileStore(storage: MemoryProfileStorage());
      await store.record(
        game('a', flagged: [move(game: 'a')]),
        owner: store.bucket,
      );
      await store.record(
        game(
          'a',
          flagged: [
            move(game: 'a'),
            move(game: 'a', ply: 12),
          ],
        ),
        owner: store.bucket,
      );
      expect(store.games, hasLength(1));
      expect(store.games.single.flagged, hasLength(2));
      expect(store.contains('a'), isTrue);
      expect(store.contains('b'), isFalse);
    });

    test('it is saved and read back, newest game first', () async {
      final storage = MemoryProfileStorage();
      final store = ProfileStore(storage: storage);
      await store.record(game('old', at: 1000), owner: store.bucket);
      await store.record(
        game('new', at: 5000, flagged: [move(game: 'new')]),
        owner: store.bucket,
      );

      final again = ProfileStore(storage: storage);
      expect(again.loaded, isFalse);
      await again.load();
      expect(again.loaded, isTrue);
      expect([for (final g in again.games) g.id], ['new', 'old']);
      expect(again.games.first.flagged.single.tags, [MistakeTag.hangingPiece]);
    });

    test('the oldest games are dropped past the cap', () async {
      final store = ProfileStore(storage: MemoryProfileStorage(), maxGames: 3);
      for (var i = 0; i < 5; i++) {
        await store.record(game('g$i', at: 1000 + i), owner: store.bucket);
      }
      expect([for (final g in store.games) g.id], ['g4', 'g3', 'g2']);
    });

    test(
      'damaged or newer-format storage starts empty, never throws',
      () async {
        for (final raw in ['{{{ not json', '[]', '{"v":99,"games":[]}', null]) {
          final store = ProfileStore(storage: MemoryProfileStorage(raw));
          await store.load();
          expect(store.isEmpty, isTrue, reason: '$raw');
          expect(store.loaded, isTrue);
        }
      },
    );

    test('damaged games are skipped and the rest kept', () async {
      final good = {
        ...game('ok', flagged: [move(game: 'ok')]).toJson(),
        'ow': 'alice',
      };
      final raw = jsonEncode({
        'v': 1,
        'games': [
          good,
          {'id': 5},
          'junk',
        ],
      });
      final store = ProfileStore(
        storage: MemoryProfileStorage()..byBucket['alice'] = raw,
      );
      await store.switchTo('alice');
      expect([for (final g in store.games) g.id], ['ok']);
    });

    test('clear forgets everything, in memory and on disk', () async {
      final storage = MemoryProfileStorage();
      final store = ProfileStore(storage: storage);
      await store.record(game('a'), owner: store.bucket);
      await store.clear();
      expect(store.isEmpty, isTrue);
      expect(storage.json, isNull);
    });

    test('listeners hear about every change', () async {
      final store = ProfileStore(storage: MemoryProfileStorage());
      var calls = 0;
      store.addListener(() => calls++);
      await store.record(game('a'), owner: store.bucket);
      expect(calls, greaterThanOrEqualTo(2)); // loaded, then recorded
    });
  });

  group('ProfileStats', () {
    final games = [
      game(
        'a',
        at: 3000,
        moves: 20,
        flagged: [
          move(game: 'a', tags: [MistakeTag.hangingPiece]),
          move(
            game: 'a',
            ply: 20,
            tags: [MistakeTag.hangingPiece, MistakeTag.missedCapture],
            phase: GamePhase.opening,
          ),
          move(
            game: 'a',
            ply: 30,
            quality: MoveQuality.inaccuracy,
            tags: [MistakeTag.endgameSlip],
            phase: GamePhase.endgame,
          ),
        ],
      ),
      game(
        'b',
        at: 2000,
        moves: 30,
        flagged: [
          move(game: 'b', tags: [MistakeTag.other]),
          move(
            game: 'b',
            ply: 22,
            quality: MoveQuality.mistake,
            tags: [MistakeTag.missedFork],
          ),
        ],
      ),
    ];

    test('counts serious mistakes per tag, phase and quality', () {
      final s = ProfileStats.compute(games);
      expect(s.games, 2);
      expect(s.userMoves, 50);
      expect(s.flaggedMoves, 5);
      expect(s.seriousMoves, 4); // the inaccuracy is kept but not counted
      expect(s.byQuality[MoveQuality.inaccuracy], 1);
      expect(s.byQuality[MoveQuality.blunder], 3);
      expect(s.tags.first.tag, MistakeTag.hangingPiece);
      expect(s.tags.first.count, 2);
      expect(s.tags.first.share, 0.5);
      expect(s.tags.map((t) => t.tag), isNot(contains(MistakeTag.endgameSlip)));
      final opening = s.phases.firstWhere((p) => p.phase == GamePhase.opening);
      expect(opening.count, 1);
      expect(s.phases.fold<double>(0, (n, p) => n + p.share), closeTo(1, 1e-9));
    });

    test('top leaves out "other" unless it is all there is', () {
      final s = ProfileStats.compute(games);
      expect(s.top(3).map((t) => t.tag), [
        MistakeTag.hangingPiece,
        MistakeTag.missedCapture,
        MistakeTag.missedFork,
      ]);
      final onlyOther = ProfileStats.compute([
        game(
          'x',
          flagged: [
            move(tags: [MistakeTag.other]),
          ],
        ),
      ]);
      expect(onlyOther.top(3).single.tag, MistakeTag.other);
    });

    test('only the newest games when asked', () {
      final s = ProfileStats.compute(games, lastGames: 1);
      expect(s.games, 1);
      expect(s.seriousMoves, 2);
    });

    test('an empty profile is empty', () {
      final s = ProfileStats.compute(const []);
      expect(s.isEmpty, isTrue);
      expect(s.top(3), isEmpty);
      expect(s.trend, isNull);
      expect(s.phases.every((p) => p.count == 0 && p.share == 0), isTrue);
    });

    test('a trend needs three games in the last week and three before', () {
      final now = DateTime.utc(2026, 12, 18);
      int day(int ago) =>
          now.subtract(Duration(days: ago)).millisecondsSinceEpoch;
      final few = [
        for (var i = 0; i < 2; i++) game('r$i', at: day(1)),
        for (var i = 0; i < 3; i++) game('e$i', at: day(20 + i)),
      ];
      expect(ProfileStats.compute(few, now: now).trend, isNull);

      final enough = [
        for (var i = 0; i < 3; i++) game('r$i', at: day(1 + i)),
        for (var i = 0; i < 3; i++)
          game(
            'e$i',
            at: day(20 + i),
            flagged: [
              move(game: 'e$i'),
              move(game: 'e$i', ply: 12),
            ],
          ),
      ];
      final t = ProfileStats.compute(enough, now: now).trend!;
      expect(t.recentGames, 3);
      expect(t.recentPerGame, 0);
      expect(t.earlierPerGame, 2);
      expect(t.improving, isTrue);
      expect(t.slipping, isFalse);
    });
  });
}
