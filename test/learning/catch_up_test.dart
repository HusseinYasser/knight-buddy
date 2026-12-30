import 'dart:async';
import 'dart:convert';

import 'package:knight_buddy/analysis/analysis_cache.dart';
import 'package:knight_buddy/analysis/game_analysis_controller.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/engine/engine_gate.dart';
import 'package:knight_buddy/engine/uci_engine.dart';
import 'package:knight_buddy/learning/background_budget.dart';
import 'package:knight_buddy/learning/game_profile.dart';
import 'package:knight_buddy/learning/profile_catch_up.dart';
import 'package:knight_buddy/models/chesscom_game.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/services/chesscom_client.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../coach/real_game_fixture.dart';
import 'learning_support.dart';

/// chess.com for `testuser` with [n] copies of the real game, played one hour
/// apart: game 1 is the oldest, game [n] the newest.
MockClient manyGames(int n, {bool Function()? fail}) => MockClient((req) async {
  if (fail?.call() ?? false) return http.Response('oops', 500);
  http.Response ok(Object body) => http.Response(json.encode(body), 200);
  if (req.url.path == '/pub/player/testuser/games/archives') {
    return ok({
      'archives': ['https://api.chess.com/pub/player/testuser/games/2026/12'],
    });
  }
  if (req.url.path == '/pub/player/testuser/games/2026/12') {
    return ok({
      'games': [
        for (var i = 1; i <= n; i++)
          {
            'url': 'https://www.chess.com/game/live/$i',
            'pgn':
                '[Link "https://www.chess.com/game/live/$i"] '
                '${realGamePgn.replaceAll('TestPlayerTwo', 'testuser')}',
            'time_class': 'blitz',
            'time_control': '300',
            'end_time': 1765000000 + i * 3600,
            'rated': true,
            'rules': 'chess',
            'white': {'username': 'testopponent', 'rating': 500, 'result': 'x'},
            'black': {'username': 'testuser', 'rating': 480, 'result': 'win'},
          },
      ],
    });
  }
  return http.Response('not found', 404);
});

/// Waits until [done], however slow the machine is. Gives up after ten
/// seconds, and then the test's own expectation says what is wrong.
Future<void> until(bool Function() done) async {
  final clock = Stopwatch()..start();
  while (!done() && clock.elapsed < const Duration(seconds: 10)) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// An engine that counts itself in and out, to prove nothing overlaps.
class _Counted implements UciEngine {
  _Counted(this._inner, this._tally);

  final UciEngine _inner;
  final _Tally _tally;
  bool _done = false;

  @override
  Stream<String> get output => _inner.output;

  @override
  void send(String command) => _inner.send(command);

  @override
  Future<void> dispose() async {
    if (_done) return;
    _done = true;
    _tally.live--;
    await _inner.dispose();
  }
}

class _Tally {
  int live = 0;
  int most = 0;
  int started = 0;

  /// Blocks the `go` of the engines numbered in [blockStarts] (1-based).
  final blockStarts = <int>{};
  final hold = Completer<void>();

  /// Starts (1-based) that fail, like Stockfish still shutting down.
  final failStarts = <int>{};

  Future<UciEngine> start() async {
    started++;
    if (failStarts.contains(started)) {
      throw const EngineException('Could not start Stockfish: one instance');
    }
    live++;
    if (live > most) most = live;
    final blocked = blockStarts.contains(started);
    return _Counted(
      realGameEngine(beforeGo: blocked ? () => hold.future : null),
      this,
    );
  }
}

String idOf(int i) => 'https://www.chess.com/game/live/$i';

void main() {
  late ProfileStore store;
  late _Tally tally;
  late EngineGate gate;
  var now = DateTime(2026, 12, 18, 9);

  ProfileCatchUp catchUp({
    int games = 3,
    int maxGames = 15,
    int batchSize = 15,
    BackgroundBudget? budget,
    String? user = 'testuser',
    bool Function()? fail,
    AnalysisCache? cache,
  }) => ProfileCatchUp(
    client: ChessComClient(httpClient: manyGames(games, fail: fail)),
    store: store,
    startEngine: tally.start,
    gate: gate,
    username: () => user,
    maxGames: maxGames,
    batchSize: batchSize,
    budget: budget,
    retryDelay: Duration.zero,
    cache: cache,
    clock: () => now,
  );

  setUp(() {
    store = ProfileStore(storage: MemoryProfileStorage())..switchTo('testuser');
    tally = _Tally();
    gate = EngineGate();
    now = DateTime(2026, 12, 18, 9);
  });

  test('analyses only the new games and reports progress', () async {
    final c = catchUp(games: 2);
    final seen = <String>[];
    c.addListener(() => seen.add('${c.status.name} ${c.done}/${c.total}'));

    await c.start();

    expect(c.status, CatchUpStatus.done);
    expect((c.done, c.total, c.pending), (2, 2, 0));
    expect(seen, contains('running 0/2'));
    expect(seen, contains('running 1/2'));
    expect(seen.last, 'done 2/2');
    expect(store.games, hasLength(2));
    for (final g in store.games) {
      expect(g.color, Side.black);
      expect([for (final m in g.flagged) m.ply], [4, 12]);
    }
    expect(tally.live, 0);
    expect(gate.busy, isFalse);
  });

  test('games already in the profile are skipped', () async {
    await catchUp(games: 2).start();
    expect(store.games, hasLength(2));

    final again = catchUp(games: 2);
    await again.start();
    expect(again.status, CatchUpStatus.done);
    expect(again.total, 0);
    expect(store.games, hasLength(2));
  });

  test('only the newest games are analyzed on their own; the button goes on '
      'to the older ones, a batch each time', () async {
    final c = catchUp(games: 5, maxGames: 2);

    await c.start();
    expect((c.done, c.total, c.pending, c.moreGames), (2, 2, 0, 3));
    expect({for (final g in store.games) g.id}, {idOf(5), idOf(4)});

    // Another run on its own does nothing: the older games are not its job.
    now = now.add(const Duration(hours: 1));
    await c.start();
    expect((c.total, c.moreGames), (0, 3));
    expect(store.games, hasLength(2));

    await c.start(asked: true);
    expect((c.done, c.total, c.moreGames), (2, 2, 1));
    expect(
      {for (final g in store.games) g.id},
      {idOf(5), idOf(4), idOf(3), idOf(2)},
    );

    await c.start(asked: true);
    expect((c.done, c.total, c.moreGames), (1, 1, 0));
    expect(store.games, hasLength(5));

    await c.start(asked: true);
    expect((c.total, c.moreGames), (0, 0));
  });

  test('a run nobody asked for stops after one batch; the next run takes '
      'the rest, and then there is nothing left', () async {
    final c = catchUp(games: 7, maxGames: 5, batchSize: 3);

    await c.start();
    expect((c.done, c.total, c.pending, c.moreGames), (3, 3, 2, 4));
    expect(c.hasNextBatch, isTrue);
    await c.start(force: true);
    expect((c.done, c.total, c.pending, c.moreGames), (2, 2, 0, 2));
    expect(c.hasNextBatch, isFalse);
    await c.start(force: true);
    expect((c.total, c.pending), (0, 0));
    expect(store.games, hasLength(5));
  });

  test('the button during a silent run: a full run follows it', () async {
    final c = catchUp(games: 7, maxGames: 5, batchSize: 1);
    final silent = c.start();
    await until(() => c.status == CatchUpStatus.running);
    await c.start(asked: true);
    expect(c.isAsked, isTrue);
    await silent;
    expect(store.games, hasLength(6), reason: '1, and then 5');
    expect(c.isAsked, isTrue);
  });

  group('the limit for a day', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    BackgroundBudget budget(int perDay, {bool Function()? battery}) =>
        BackgroundBudget(
          perDay: perDay,
          clock: () => now,
          batteryOk: () async => battery?.call() ?? true,
        );

    test('stops the silent runs until tomorrow, not the button', () async {
      final c = catchUp(games: 9, batchSize: 2, budget: budget(3));
      await c.start(force: true);
      await c.start(force: true);
      expect(store.games, hasLength(3), reason: '2, and then 1');
      expect(c.pending, 6);
      expect(c.hasNextBatch, isFalse);
      await c.start(force: true);
      expect(store.games, hasLength(3));

      // A restarted app has not forgotten.
      final again = catchUp(games: 9, batchSize: 2, budget: budget(3));
      await again.start();
      expect(store.games, hasLength(3));

      now = now.add(const Duration(days: 1));
      await c.start(force: true);
      expect(store.games, hasLength(5));

      await c.start(asked: true);
      expect(store.games, hasLength(9));
    });

    test('a low battery stops it, also in the middle', () async {
      var asked = 0;
      final c = catchUp(
        games: 5,
        batchSize: 4,
        budget: budget(15, battery: () => ++asked <= 2),
      );
      await c.start();
      expect(c.status, CatchUpStatus.done);
      expect(store.games, hasLength(2));
      expect(c.pending, 3);

      await c.start(force: true);
      expect(store.games, hasLength(2), reason: 'still low');
      await c.start(asked: true);
      expect(store.games, hasLength(5), reason: 'the user decides');
    });
  });

  group('records rated by older rules', () {
    Future<void> seedOld(int n) async {
      for (var i = 1; i <= n; i++) {
        await store.record(
          GameProfile(
            id: idOf(i),
            color: Side.black,
            playedAt: i,
            userMoves: 14,
            flagged: const [],
            accuracy: 70,
            counts: const QualityCounts(best: 5, good: 5),
            schema: GameProfile.currentSchema - 1,
          ),
          owner: store.bucket,
        );
      }
    }

    test('are redone from the cache; the engine only looks twice at a few '
        'positions, once', () async {
      await seedOld(2);
      final cache = MemoryAnalysisCache();
      await cache.save(ParsedGame.fromPgn(realGamePgn), 14, realGameEvals());
      final c = catchUp(games: 2, cache: cache);

      await c.start();

      expect(c.status, CatchUpStatus.done);
      expect((c.done, c.total), (2, 2));
      expect(tally.started, 1, reason: 'the second game finds it done');
      expect(store.games.every((g) => !g.needsReanalysis), isTrue);
      expect(
        store.games.every((g) => g.schema == GameProfile.currentSchema),
        isTrue,
      );
    });

    test('need no engine when the cache has the second looks', () async {
      final cache = MemoryAnalysisCache();
      final full = GameAnalysisController(
        game: ParsedGame.fromPgn(realGamePgn),
        startEngine: () async => realGameEngine(),
        cache: cache,
      );
      await full.start();
      await Future<void>.delayed(Duration.zero);
      full.dispose();
      await seedOld(5);

      // All at once, whatever is left of today's limit.
      final c = catchUp(
        games: 5,
        batchSize: 2,
        cache: cache,
        budget: BackgroundBudget(perDay: 0, batteryOk: () async => true),
      );
      await c.start();
      expect((c.status, c.total), (CatchUpStatus.done, 0));
      expect(store.games.where((g) => g.needsReanalysis), isEmpty);
      expect(store.games, hasLength(5));
      expect(tally.started, 0);
      now = now.add(const Duration(hours: 1));
      await c.start();
      expect((c.total, tally.started), (0, 0));
    });

    test('are redone once: the next run has nothing left', () async {
      await seedOld(2);
      final c = catchUp(games: 2);
      await c.start();
      expect(c.total, 2);
      expect(tally.started, 2);

      now = now.add(const Duration(hours: 1));
      await c.start();
      expect((c.status, c.total, c.pending), (CatchUpStatus.done, 0, 0));
      expect(tally.started, 2, reason: 'no engine for a second run');
    });

    test('count against the cap, the rest follow on the next runs', () async {
      await seedOld(3);
      final c = catchUp(games: 3, maxGames: 2);

      await c.start();
      expect((c.total, c.pending), (2, 1));
      expect(store.games.where((g) => g.needsReanalysis), hasLength(1));

      now = now.add(const Duration(hours: 1));
      await c.start();
      expect((c.total, c.pending), (1, 0));
      expect(store.games.where((g) => g.needsReanalysis), isEmpty);

      now = now.add(const Duration(hours: 1));
      await c.start();
      expect(c.total, 0);
    });
  });

  test('a game the connected user did not play is never taken', () async {
    // testuser's archive holds one game between two other people (and one of
    // his own): only his own is analysed and recorded.
    final c = ProfileCatchUp(
      client: ChessComClient(
        httpClient: MockClient((req) async {
          http.Response ok(Object body) =>
              http.Response(json.encode(body), 200);
          if (req.url.path.endsWith('/archives')) {
            return ok({
              'archives': [
                'https://api.chess.com/pub/player/testuser/games/2026/12',
              ],
            });
          }
          Map<String, Object?> game(int i, String pgn) => {
            'url': idOf(i),
            'pgn': pgn,
            'time_class': 'blitz',
            'time_control': '300',
            'end_time': 1765000000 + i,
            'rated': true,
            'rules': 'chess',
            'white': {'username': 'x', 'rating': 500, 'result': 'x'},
            'black': {'username': 'y', 'rating': 500, 'result': 'x'},
          };
          final mine = realGamePgn.replaceAll('TestPlayerTwo', 'testuser');
          final others = mine
              .replaceAll('testopponent', 'carol')
              .replaceAll('testuser', 'dave');
          return ok({
            'games': [
              game(2, '[Link "${idOf(2)}"] $others'),
              game(1, '[Link "${idOf(1)}"] $mine'),
            ],
          });
        }),
      ),
      store: store,
      startEngine: tally.start,
      gate: gate,
      username: () => 'testuser',
    );
    await c.start();
    expect(c.total, 1);
    expect([for (final g in store.games) g.id], [idOf(1)]);
  });

  test('nothing happens with no account', () async {
    final c = catchUp(user: null);
    await c.start();
    expect(c.status, CatchUpStatus.idle);
    expect(tally.started, 0);
  });

  test('a run right after another is skipped unless forced', () async {
    final c = catchUp(games: 1);
    await c.start();
    expect(tally.started, 1);

    now = now.add(const Duration(minutes: 2));
    await c.start();
    expect(c.status, CatchUpStatus.done);

    // Nothing new would have happened anyway; prove it did not even ask.
    var asked = 0;
    final counting = ProfileCatchUp(
      client: ChessComClient(
        httpClient: MockClient((req) async {
          asked++;
          return manyGames(1).get(req.url);
        }),
      ),
      store: store,
      startEngine: tally.start,
      gate: gate,
      username: () => 'testuser',
      clock: () => now,
    );
    await counting.start();
    final first = asked;
    now = now.add(const Duration(minutes: 2));
    await counting.start();
    expect(asked, first, reason: 'throttled');
    await counting.start(force: true);
    expect(asked, greaterThan(first));
    now = now.add(const Duration(minutes: 6));
    final before = asked;
    await counting.start();
    expect(asked, greaterThan(before), reason: 'long enough ago');
  });

  test(
    'a chess.com failure is reported, nothing is stored, retry works',
    () async {
      var failing = true;
      final c = catchUp(fail: () => failing);

      await c.start();
      expect(c.status, CatchUpStatus.failed);
      expect(c.error, contains('chess.com'));
      expect(store.isEmpty, isTrue);

      failing = false;
      await c.start(force: true);
      expect(c.status, CatchUpStatus.done);
      expect(store.games, hasLength(3));
    },
  );

  test(
    'cancel stops it, cuts the game short and keeps what was finished',
    () async {
      tally.blockStarts.add(2); // the second game never finishes
      final c = catchUp(games: 3);

      final run = c.start();
      await until(() => tally.started == 2);
      expect(c.status, CatchUpStatus.running);
      expect(store.games, hasLength(1));
      c.cancel();
      await run;

      expect(c.status, CatchUpStatus.cancelled);
      expect(store.games, hasLength(1));
      await until(() => tally.live == 0);
      expect(tally.live, 0, reason: 'the engine was let go');
    },
  );

  test(
    'changing the account ends the run and nothing lands in the new profile',
    () async {
      tally.blockStarts.add(1);
      final c = catchUp(games: 2);

      final run = c.start();
      await until(() => tally.started == 1);
      expect(c.isBusy, isTrue);

      // The user connects someone else: the profile store follows.
      await store.switchTo('alice');
      c.startOver();
      await run;

      expect(c.status, CatchUpStatus.idle);
      expect(store.isEmpty, isTrue, reason: "alice's profile stays empty");
      await store.switchTo('testuser');
      expect(store.isEmpty, isTrue);
    },
  );

  test('pausing holds the engine back, resuming finishes the run', () async {
    tally.blockStarts.add(1); // the first game is mid-way when we pause
    final c = catchUp(games: 2);

    final run = c.start();
    await until(() => tally.started == 1);
    c.pause();
    await until(() => tally.live == 0);
    expect(c.isPaused, isTrue);
    expect(tally.live, 0, reason: 'the engine is let go while paused');
    final startedWhilePaused = tally.started;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(tally.started, startedWhilePaused, reason: 'nothing starts');
    expect(store.isEmpty, isTrue);

    c.resume();
    await run;
    expect(c.status, CatchUpStatus.done);
    expect(store.games, hasLength(2));
    expect(tally.most, 1);
  });

  test('a game opened in the viewer takes the engine; the catch-up redoes its game after', () async {
    tally.blockStarts.add(1);
    final c = catchUp(games: 2);

    final run = c.start();
    await until(() => tally.live == 1);
    expect(tally.live, 1);

    // The viewer starts its own engine through the same gate.
    final viewer = gate.wrap(tally.start);
    final engine = await viewer();
    expect(tally.live, 1, reason: 'the catch-up let go first');
    expect(store.isEmpty, isTrue, reason: 'the half-done game was not counted');
    expect(c.status, CatchUpStatus.running);

    await engine.dispose();
    await run;
    expect(c.status, CatchUpStatus.done);
    expect(store.games, hasLength(2));
    expect(tally.most, 1, reason: 'never two engines at once');
    expect(tally.live, 0);
  });

  test(
    'every fetched game goes into the index; only new ones are analyzed',
    () async {
      final c = catchUp(games: 5, maxGames: 2);
      await c.start();

      expect(store.games, hasLength(2), reason: 'two analyzed');
      expect(store.index, hasLength(5), reason: 'all five are indexed');
      // The index has the result of the user's games (testuser won them all).
      for (final e in store.index) {
        expect(e.outcome, GameOutcome.win);
        expect(e.color, Side.black);
        expect(e.timeClass, 'blitz');
        expect(e.opponent, 'testopponent');
        expect(e.opponentRating, 500);
        expect(e.ownRating, 480);
      }
      // Newest first, and the analysed games carry chess.com's own fields.
      expect(store.index.first.id, idOf(5));
      for (final g in store.games) {
        expect(g.timeClass, 'blitz');
        expect(g.outcome, GameOutcome.win);
        expect(g.accuracy, isNotNull);
        expect(g.counts!.total, g.userMoves);
        expect(g.needsReanalysis, isFalse);
      }
    },
  );

  test(
    'older records without accuracy are analyzed again, after new games',
    () async {
      await store.record(
        GameProfile(
          id: idOf(1),
          color: Side.black,
          playedAt: 1,
          userMoves: 20,
          flagged: const [],
        ),
        owner: store.bucket,
      );
      expect(store.needsReanalysis(idOf(1)), isTrue);
      expect(store.reanalysisCount, 1);

      final c = catchUp(games: 3, maxGames: 15);
      await c.start();

      expect(c.total, 3, reason: 'two new games and the old record');
      expect(c.reanalysing, 1);
      expect(store.games, hasLength(3));
      expect(store.needsReanalysis(idOf(1)), isFalse);
      expect(store.reanalysisCount, 0);
      expect(
        store.games.firstWhere((g) => g.id == idOf(1)).accuracy,
        isNotNull,
      );

      // Nothing left to redo: a later run has nothing to do.
      now = now.add(const Duration(hours: 1));
      final again = catchUp(games: 3);
      await again.start();
      expect(again.total, 0);
    },
  );

  test('the index survives a restart', () async {
    final storage = MemoryProfileStorage();
    final first = ProfileStore(storage: storage)..switchTo('testuser');
    await first.switchTo('testuser');
    await ProfileCatchUp(
      client: ChessComClient(httpClient: manyGames(3)),
      store: first,
      startEngine: tally.start,
      gate: gate,
      username: () => 'testuser',
      maxGames: 1,
      clock: () => now,
    ).start();

    final second = ProfileStore(storage: storage)..switchTo('testuser');
    await second.switchTo('testuser');
    expect(second.index, hasLength(3));
    expect(second.games, hasLength(1));
    expect(second.index.map((e) => e.id), [idOf(3), idOf(2), idOf(1)]);
  });

  test('a start that fails once is retried, the run still completes', () async {
    tally.failStarts.addAll({1, 2});
    final c = catchUp(games: 2);

    await c.start();

    expect(c.status, CatchUpStatus.done);
    expect(store.games, hasLength(2));
    expect(tally.live, 0);
  });

  test('an engine that never starts ends the run as failed', () async {
    tally.failStarts.addAll({for (var i = 1; i <= 20; i++) i});
    final c = catchUp(games: 1);

    await c.start();

    expect(c.status, CatchUpStatus.failed);
    expect(store.games, isEmpty);
    expect(gate.busy, isFalse);
  });

  test(
    'games analyzed before are taken from the cache: no engine at all',
    () async {
      final cache = MemoryAnalysisCache();
      await catchUp(games: 1, cache: cache).start();
      await Future<void>.delayed(Duration.zero); // the save runs on its own
      expect(tally.started, 1);
      expect(cache.saves, 1);
      final flagged = [for (final m in store.games.single.flagged) m.ply];

      // The profile forgets the game (say, it was reset), the cache remembers.
      store = ProfileStore(storage: MemoryProfileStorage())
        ..switchTo('testuser');
      final again = catchUp(games: 1, cache: cache);
      await again.start();

      expect(again.status, CatchUpStatus.done);
      expect(tally.started, 1, reason: 'the second run started no engine');
      expect(cache.hits, 1);
      expect([for (final m in store.games.single.flagged) m.ply], flagged);
    },
  );

  test('the same moves in one run are analyzed once', () async {
    final cache = MemoryAnalysisCache();

    await catchUp(games: 3, cache: cache).start();

    expect(store.games, hasLength(3));
    expect(tally.started, 1, reason: 'the copies of the game hit the cache');
  });
}
