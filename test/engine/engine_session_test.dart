import 'dart:io';

import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/process_engine.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/engine/uci_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_engine.dart';

const startFen = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';
const afterE4 = 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1';

void main() {
  test('handshake sends options and waits for readyok', () async {
    final engine = FakeEngine(onGo: (_) => []);
    final s = await EngineSession.start(engine, hashMb: 16, threads: 2);
    expect(
      engine.sent,
      containsAllInOrder([
        'uci',
        'setoption name Hash value 16',
        'setoption name Threads value 2',
        'isready',
      ]),
    );
    await s.dispose();
    expect(engine.disposed, isTrue);
  });

  test('handshake fails clearly when the engine is silent', () async {
    final engine = _SilentEngine();
    expect(
      EngineSession.start(engine, timeout: const Duration(milliseconds: 50)),
      throwsA(isA<EngineException>()),
    );
  });

  test('keeps White-to-move scores as they are', () async {
    final engine = FakeEngine(
      onGo: (_) => [
        'info depth 1 multipv 1 score cp 10 pv e2e4',
        'info depth 12 multipv 1 score cp 34 pv e2e4 e7e5',
        'bestmove e2e4 ponder e7e5',
      ],
    );
    final s = await EngineSession.start(engine);
    final r = await s.evaluate(startFen, depth: 12);
    expect(r.score, const Score.cp(34));
    expect(r.depth, 12);
    expect(r.bestMove, 'e2e4');
    expect(r.lines.single.pv, ['e2e4', 'e7e5']);
    expect(engine.sent, contains('go depth 12'));
  });

  test('converts Black-to-move scores to White\'s point of view', () async {
    final engine = FakeEngine(
      onGo: (_) => [
        'info depth 10 multipv 1 score cp 30 pv e7e5',
        'bestmove e7e5',
      ],
    );
    final s = await EngineSession.start(engine);
    // Black is better by 30 -> White sees -30.
    expect((await s.evaluate(afterE4)).score, const Score.cp(-30));
  });

  test('converts mate scores by side to move', () async {
    final engine = FakeEngine(
      onGo: (fen) => [
        'info depth 9 multipv 1 score mate 2 pv a1a8',
        'bestmove a1a8',
      ],
    );
    final s = await EngineSession.start(engine);
    expect((await s.evaluate(startFen)).score, const Score.mate(2));
    expect((await s.evaluate(afterE4)).score, const Score.mate(-2));
  });

  test('returns several lines ordered by multipv, deepest per line', () async {
    final engine = FakeEngine(
      onGo: (_) => [
        'info depth 5 multipv 2 score cp 5 pv d2d4',
        'info depth 5 multipv 1 score cp 20 pv e2e4',
        'info depth 6 multipv 2 score cp 8 pv d2d4 d7d5',
        'info depth 6 multipv 1 score cp 25 pv e2e4 e7e5',
        'bestmove e2e4',
      ],
    );
    final s = await EngineSession.start(engine);
    await s.setMultiPv(2);
    final r = await s.evaluate(startFen);
    expect(r.lines.map((l) => l.multipv), [1, 2]);
    expect(r.lines.map((l) => l.score), [
      const Score.cp(25),
      const Score.cp(8),
    ]);
    expect(engine.sent, contains('setoption name MultiPV value 2'));
  });

  test('scores finished games without asking the engine', () async {
    final engine = FakeEngine(onGo: (_) => fail('engine should not be used'));
    final s = await EngineSession.start(engine);

    // Fool's mate: White is checkmated.
    final mated = await s.evaluate(
      'rnb1kbnr/pppp1ppp/8/4p3/6Pq/5P2/PPPPP2P/RNBQKBNR w KQkq - 1 3',
    );
    expect(mated.score.display, '0-1');
    expect(mated.bestMove, isNull);

    final stalemate = await s.evaluate('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1');
    expect(stalemate.score, const Score.cp(0));
    expect(engine.sent.where((c) => c.startsWith('go')), isEmpty);
  });

  test('rejects an invalid FEN', () async {
    final s = await EngineSession.start(FakeEngine(onGo: (_) => []));
    expect(s.evaluate('not a fen'), throwsFormatException);
  });

  test('concurrent evaluations run one at a time, in order', () async {
    final engine = FakeEngine(
      onGo: (fen) => [
        'info depth 4 multipv 1 score cp ${fen == startFen ? 11 : 22} pv a2a3',
        'bestmove a2a3',
      ],
    );
    final s = await EngineSession.start(engine);
    final results = await Future.wait([
      s.evaluate(startFen),
      s.evaluate(afterE4),
    ]);
    expect(results[0].score, const Score.cp(11));
    expect(results[1].score, const Score.cp(-22)); // black to move, flipped
  });

  test('a timeout throws and the session refuses further work', () async {
    final engine = FakeEngine(onGo: (_) => [], answerGo: false);
    final s = await EngineSession.start(engine);
    await expectLater(
      s.evaluate(startFen, timeout: const Duration(milliseconds: 50)),
      throwsA(isA<EngineException>()),
    );
    expect(engine.sent, contains('stop'));
    await expectLater(s.evaluate(startFen), throwsA(isA<EngineException>()));
  });

  test('extra lines are for one search only', () async {
    final engine = likeableEngine();
    final s = await EngineSession.start(engine);
    // The second search is asked for while the first is still running.
    await Future.wait([
      s.evaluate(startFen, lines: 60),
      s.evaluate(afterE4, depth: 9),
    ]);
    final lines = engine.sent.lastIndexWhere((c) => c.contains('MultiPV'));
    expect(engine.sent[lines], 'setoption name MultiPV value 1');
    expect(engine.sent.indexOf('go depth 9'), greaterThan(lines));
  });

  group('real Stockfish (skipped unless a binary is installed)', () {
    final path = [
      Platform.environment['STOCKFISH_PATH'],
      '/usr/games/stockfish',
      '/usr/bin/stockfish',
    ].whereType<String>().where((p) => File(p).existsSync()).firstOrNull;

    test('finds back-rank mate for White and Black', () async {
      final s = await EngineSession.start(
        await ProcessEngine.start(executable: path),
      );
      addTearDown(s.dispose);

      final white = await s.evaluate(
        '6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1',
        depth: 8,
      );
      expect(white.bestMove, 'a1a8');
      expect(white.score, const Score.mate(1));

      final black = await s.evaluate(
        'r5k1/5ppp/8/8/8/8/5PPP/6K1 b - - 0 1',
        depth: 8,
      );
      expect(black.bestMove, 'a8a1');
      expect(black.score, const Score.mate(-1));
    }, skip: path == null ? 'no stockfish binary found' : false);
  });
}

class _SilentEngine implements UciEngine {
  @override
  Stream<String> get output => const Stream.empty();
  @override
  void send(String command) {}
  @override
  Future<void> dispose() async {}
}
