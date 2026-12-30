import 'package:knight_buddy/analysis/analysis_cache.dart';
import 'package:knight_buddy/analysis/game_analysis_controller.dart';
import 'package:knight_buddy/engine/engine_session.dart' show PositionEval;
import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/engine/uci_engine.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:flutter_test/flutter_test.dart';

import '../coach/real_game_fixture.dart';
import '../engine/fake_engine.dart';
import '../learning/learning_support.dart';

/// Counts the engines started, and fails when told engines are not allowed.
class _Starts {
  int count = 0;
  bool allowed = true;

  Future<UciEngine> start() async {
    count++;
    if (!allowed) throw StateError('the engine must not start');
    return realGameEngine();
  }
}

void main() {
  final game = ParsedGame.fromPgn(realGamePgn);

  GameAnalysisController controller(_Starts engines, AnalysisCache cache) =>
      GameAnalysisController(
        game: game,
        startEngine: engines.start,
        cache: cache,
      );

  Future<void> finish(GameAnalysisController c) async {
    final done = Future.doWhile(() async {
      await Future<void>.delayed(Duration.zero);
      return c.status != AnalysisStatus.done &&
          c.status != AnalysisStatus.failed;
    });
    await c.start();
    await done;
  }

  test('a miss analyses and saves; a second controller hits and starts '
      'no engine', () async {
    final cache = MemoryAnalysisCache();
    final engines = _Starts();

    final first = controller(engines, cache);
    await finish(first);
    await Future<void>.delayed(Duration.zero); // the save is in the background
    expect(first.status, AnalysisStatus.done);
    expect(engines.count, 1);
    expect(cache.saves, 1);

    engines.allowed = false;
    final second = controller(engines, cache);
    await second.start();

    expect(second.status, AnalysisStatus.done);
    expect(engines.count, 1, reason: 'the cache hit started no engine');
    expect(cache.hits, 1);
    expect(second.completed, second.total);
    expect(second.reviews.where((r) => r != null).length, game.plies.length);
    for (var i = 0; i < first.evals.length; i++) {
      expect(second.evals[i]!.fen, first.evals[i]!.fen);
      expect(second.evals[i]!.score.display, first.evals[i]!.score.display);
    }
    expect(
      [
        for (final r in second.reviews)
          r == null ? null : (r.quality, r.isMiss, r.winLoss),
      ],
      [
        for (final r in first.reviews)
          r == null ? null : (r.quality, r.isMiss, r.winLoss),
      ],
    );
  });

  test(
    'a hit goes straight from idle to done, with no progress shown',
    () async {
      final cache = MemoryAnalysisCache();
      final engines = _Starts();
      await finish(controller(engines, cache));
      await Future<void>.delayed(Duration.zero);

      final seen = <AnalysisStatus>[];
      engines.allowed = false;
      final c = controller(engines, cache);
      c.addListener(() => seen.add(c.status));
      await c.start();

      expect(seen, [AnalysisStatus.done]);
    },
  );

  test('starting twice neither loads twice nor starts an engine', () async {
    final cache = MemoryAnalysisCache();
    final engines = _Starts();
    await finish(controller(engines, cache));
    await Future<void>.delayed(Duration.zero);

    final c = controller(engines..allowed = false, cache);
    await Future.wait([c.start(), c.start()]);

    expect(cache.hits, 1);
  });

  test('a cache that fails is no cache: the game is analyzed', () async {
    final engines = _Starts();
    final c = controller(engines, _BrokenCache());

    await finish(c);

    expect(c.status, AnalysisStatus.done);
    expect(engines.count, 1);
  });

  test('without a cache nothing changes', () async {
    final engines = _Starts();
    final c = GameAnalysisController(game: game, startEngine: engines.start);

    await finish(c);

    expect(c.status, AnalysisStatus.done);
    expect(engines.count, 1);
  });

  test('a saved analysis without second looks shows at once, is completed '
      'by the engine, and then needs none', () async {
    final cache = MemoryAnalysisCache();
    await cache.save(game, 14, realGameEvals());
    final asked = <String>[];
    var starts = 0;
    late FakeEngine engine;
    Future<UciEngine> start() async {
      starts++;
      return engine = FakeEngine(
        onGo: (fen) {
          asked.add(engine.sent.last);
          // Any other move is much worse for the side to move.
          final other = engine.sent.last.split(' ').last;
          return [
            'info depth 14 multipv 1 score cp -900 pv $other',
            'bestmove $other',
          ];
        },
      );
    }

    GameAnalysisController open() =>
        GameAnalysisController(game: game, startEngine: start, cache: cache);

    final c = open();
    final seen = <(AnalysisStatus, bool)>[];
    c.addListener(() => seen.add((c.status, c.isSettled)));
    await c.start();
    expect(seen.first, (AnalysisStatus.done, false));
    expect(seen.last, (AnalysisStatus.done, true));
    expect(asked, isNotEmpty);
    expect(asked.length, lessThan(game.plies.length ~/ 2));
    expect(asked, everyElement(startsWith('go depth 14 searchmoves ')));
    final great = [for (final r in c.reviews) r?.mark]
        .where((m) => m == MoveMark.great)
        .length;
    expect(great, greaterThan(0));
    // The first verdicts did not move.
    final plain = realGameEvals();
    for (var i = 0; i < plain.length; i++) {
      expect(c.evals[i]!.score, plain[i]!.score);
      expect(c.evals[i]!.bestMove, plain[i]!.bestMove);
    }

    await Future<void>.delayed(Duration.zero);
    final again = open();
    await again.start();
    expect(starts, 1);
    expect(again.isSettled, isTrue);
    expect(again.reviews.where((r) => r?.mark == MoveMark.great).length, great);
  });

  test('without an engine a saved analysis is still shown', () async {
    final cache = MemoryAnalysisCache();
    await cache.save(game, 14, realGameEvals());
    final engines = _Starts()..allowed = false;
    final c = controller(engines, cache);
    await c.start();
    expect((c.status, c.isSettled), (AnalysisStatus.done, true));
    expect(c.error, isNull);
  });
}

class _BrokenCache extends NoAnalysisCache {
  @override
  Future<List<PositionEval?>?> load(ParsedGame game, int depth) async =>
      throw StateError('disk on fire');

  @override
  Future<void> save(
    ParsedGame game,
    int depth,
    List<PositionEval?> evals, {
    bool replace = false,
  }) async => throw StateError('disk on fire');
}
