import 'dart:async';

import 'package:knight_buddy/analysis/game_analysis_controller.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/engine/uci_engine.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/fake_engine.dart';

FakeEngine scripted() => FakeEngine(
  // Every position is "+0.20 for the side to move".
  onGo: (_) => ['info depth 8 multipv 1 score cp 20 pv a2a3', 'bestmove a2a3'],
);

void main() {
  final game = ParsedGame.fromPgn('1. e4 e5 2. Nf3 *');

  test('evaluates every position in order and reports progress', () async {
    final engine = scripted();
    final c = GameAnalysisController(
      game: game,
      startEngine: () async => engine,
    );
    final progress = <int>[];
    c.addListener(() => progress.add(c.completed));

    expect(c.total, 4); // start + 3 plies
    expect(c.status, AnalysisStatus.idle);

    await c.start();

    expect(c.status, AnalysisStatus.done);
    expect(c.completed, 4);
    expect(c.progress, 1.0);
    expect(c.evals.every((e) => e != null), isTrue);
    // Listeners hear about each result as it arrives.
    expect(progress, containsAllInOrder([1, 2, 3, 4]));
    // White to move -> +0.20, Black to move -> flipped to -0.20 for White.
    expect(c.evals[0]!.score, const Score.cp(20));
    expect(c.evals[1]!.score, const Score.cp(-20));
    expect(c.evals[2]!.score, const Score.cp(20));
    // Positions were searched in game order.
    final searched = engine.sent
        .where((s) => s.startsWith('position fen '))
        .map((s) => s.substring('position fen '.length))
        .toList();
    expect(searched, [game.startFen, ...game.plies.map((p) => p.fenAfter)]);
  });

  test('a second start() does nothing', () async {
    final engine = scripted();
    final c = GameAnalysisController(
      game: game,
      startEngine: () async => engine,
    );
    await c.start();
    final goCount = engine.sent.where((s) => s.startsWith('go ')).length;
    await c.start();
    expect(engine.sent.where((s) => s.startsWith('go ')).length, goCount);
  });

  test('an engine that cannot start fails with a readable message', () async {
    final c = GameAnalysisController(
      game: game,
      startEngine: () async =>
          throw const EngineException('Stockfish not found'),
    );
    await c.start();
    expect(c.status, AnalysisStatus.failed);
    expect(c.error, 'Stockfish not found');
    expect(c.completed, 0);
  });

  test(
    'disposing mid-analysis stops searching and shuts the engine down',
    () async {
      final engine = scripted();
      final c = GameAnalysisController(
        game: game,
        startEngine: () async => engine,
      );
      // Dispose as soon as the first result lands, i.e. genuinely mid-run.
      c.addListener(() {
        if (c.completed == 1) scheduleMicrotask(c.dispose);
      });
      await c.start();
      expect(engine.disposed, isTrue);
      expect(c.completed, lessThan(c.total));
    },
  );

  test('an engine that breaks in an unexpected way is a failure too', () async {
    final c = GameAnalysisController(
      game: game,
      startEngine: () async => throw StateError('not ready'),
    );
    await c.start();
    expect(c.status, AnalysisStatus.failed);
    expect(c.error, isNot(contains('not ready')));
  });

  test('a retry goes on where it failed, with one engine at a time', () async {
    final engines = <FakeEngine>[];
    final c = GameAnalysisController(
      game: game,
      startEngine: () async {
        expect(engines.every((e) => e.disposed), isTrue);
        final first = engines.isEmpty;
        var searches = 0;
        final e = FakeEngine(
          onGo: (_) => first && ++searches > 2
              ? throw const EngineException('gone')
              : ['info depth 8 multipv 1 score cp 20 pv a2a3', 'bestmove a2a3'],
        );
        engines.add(e);
        return e;
      },
    );
    await c.start();
    expect(c.status, AnalysisStatus.failed);
    expect(c.completed, 2);

    await Future.wait([c.retry(), c.retry()]);
    expect(c.status, AnalysisStatus.done);
    expect(c.error, isNull);
    expect(c.completed, 4);
    expect(c.reviews.skip(1), everyElement(isNotNull));
    expect(engines, hasLength(2));
    expect(
      engines.last.sent.where((s) => s.startsWith('position ')),
      isNot(contains('position fen ${game.startFen}')),
    );
  });

  test('a retry waits until the failed engine is gone', () async {
    final engines = <_SlowToStop>[];
    var overlapped = false;
    final c = GameAnalysisController(
      game: game,
      startEngine: () async {
        overlapped |= engines.any((e) => !e.disposed);
        final e = _SlowToStop(fails: engines.isEmpty);
        engines.add(e);
        return e;
      },
    );
    final retried = Completer<void>();
    c.addListener(() {
      if (c.status == AnalysisStatus.failed) retried.complete(c.retry());
    });
    await c.start();
    await retried.future;
    expect(c.status, AnalysisStatus.done);
    expect(engines, hasLength(2));
    expect(overlapped, isFalse);
  });
}

class _SlowToStop extends FakeEngine {
  _SlowToStop({required bool fails})
    : super(
        onGo: (_) => fails
            ? throw const EngineException('gone')
            : ['info depth 8 multipv 1 score cp 20 pv a2a3', 'bestmove a2a3'],
      );

  @override
  Future<void> dispose() async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await super.dispose();
  }
}
