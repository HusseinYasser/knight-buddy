import 'dart:async';

import 'package:knight_buddy/engine/uci_engine.dart';
import 'package:knight_buddy/puzzles/puzzle.dart';
import 'package:knight_buddy/puzzles/puzzle_judge.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/fake_engine.dart';

const _fen = '4k3/8/8/8/8/8/4P3/R3K3 w - - 0 1';
const _mateFen = '6k1/5ppp/8/8/8/8/5PPP/R3R1K1 w - - 0 1';

Puzzle puzzle({
  String fen = _fen,
  int? bestCp = 100,
  int? mateIn,
  String played = 'a1a2',
}) => Puzzle(
  id: 'p',
  fen: fen,
  solution: const ['a1a8'],
  source: PuzzleSource.own,
  bestCp: bestCp,
  mateIn: mateIn,
  playedUci: played,
);

/// A judge on a fake engine that answers every search with [info] (given from
/// the side to move's point of view, as UCI does).
({EnginePuzzleJudge judge, FakeEngine engine}) judgeWith(String info) {
  final engine = FakeEngine(
    onGo: (fen) => [
      'info depth 14 multipv 1 score $info pv e2e3',
      'bestmove e2e3',
    ],
  );
  return (
    judge: EnginePuzzleJudge(startEngine: () async => engine),
    engine: engine,
  );
}

Position start([String fen = _fen]) => Chess.fromSetup(Setup.parseFen(fen));

void main() {
  test('the strict judge accepts nothing', () async {
    expect(
      await const StrictJudge().judge(
        puzzle(),
        start(),
        const NormalMove(from: Square.e2, to: Square.e3),
      ),
      JudgeAnswer.wrong,
    );
  });

  group('the engine judge', () {
    const move = NormalMove(from: Square.e2, to: Square.e3);

    test('accepts a move about as good as the best one', () async {
      // Best was +1.00 for White; after the move Black (to move) sees -0.95.
      final j = judgeWith('cp -95');
      expect(await j.judge.judge(puzzle(), start(), move), JudgeAnswer.good);
      await j.judge.dispose();
      expect(j.engine.disposed, isTrue);
    });

    test('rejects a move that is clearly worse', () async {
      final j = judgeWith('cp 150'); // Black +1.50: White is worse off.
      expect(await j.judge.judge(puzzle(), start(), move), JudgeAnswer.wrong);
      await j.judge.dispose();
    });

    test('rejects the move that went wrong in the game, unasked', () async {
      final j = judgeWith('cp -95');
      expect(
        await j.judge.judge(puzzle(played: 'e2e3'), start(), move),
        JudgeAnswer.wrong,
      );
      expect(j.engine.sent.where((c) => c.startsWith('go')), isEmpty);
      await j.judge.dispose();
    });

    test('later in the line, the squares of the move from the game are '
        'another move', () async {
      final later = start().play(
        const NormalMove(from: Square.a1, to: Square.a7),
      );
      final again = later.play(
        const NormalMove(from: Square.e8, to: Square.d8),
      );
      final j = judgeWith('cp 0');
      expect(
        await j.judge.judge(puzzle(played: 'e2e3'), again, move),
        JudgeAnswer.good,
      );
      await j.judge.dispose();
    });

    test('later in the line, a move is measured from that position', () async {
      final again = start()
          .play(const NormalMove(from: Square.a1, to: Square.a7))
          .play(const NormalMove(from: Square.e8, to: Square.d8));
      // The start was worth +5.00, but here every move gives +1.00.
      final engine = FakeEngine(
        onGo: (fen) => [
          'info depth 14 multipv 1 score '
              'cp ${fen.contains(' w ') ? 100 : -100} pv e2e3',
          'bestmove e2e3',
        ],
      );
      final judge = EnginePuzzleJudge(startEngine: () async => engine);
      expect(
        await judge.judge(puzzle(bestCp: 500), again, move),
        JudgeAnswer.good,
      );
      expect(
        await judge.judge(puzzle(bestCp: 500), start(), move),
        JudgeAnswer.wrong,
      );
      await judge.dispose();
    });

    /// An engine that answers by depth and by whose turn it is. Scores are
    /// for White, the player.
    FakeEngine byDepth(int Function(int depth, bool before) cp) {
      late final FakeEngine engine;
      return engine = FakeEngine(
        onGo: (fen) {
          final depth = int.parse(engine.sent.last.split(' ')[2]);
          final before = fen.contains(' w ');
          final score = cp(depth, before);
          return [
            'info depth $depth multipv 1 score cp ${before ? score : -score} '
                'pv e2e3',
            'bestmove e2e3',
          ];
        },
      );
    }

    test('a near miss gets a deeper look before it is refused', () async {
      Future<(JudgeAnswer, int)> ask(int quick, int deep) async {
        final engine = byDepth(
          (depth, before) => before ? 100 : (depth <= 14 ? quick : deep),
        );
        final judge = EnginePuzzleJudge(startEngine: () async => engine);
        final answer = await judge.judge(puzzle(), start(), move);
        await judge.dispose();
        return (answer, engine.sent.where((c) => c.startsWith('go')).length);
      }

      // The quick look says 7% worse, the deeper one says as good.
      expect(await ask(20, 95), (JudgeAnswer.good, 3));
      expect(await ask(20, 20), (JudgeAnswer.close, 3));
      // Clearly worse, or clearly fine: no need to look again.
      expect(await ask(-100, 95), (JudgeAnswer.wrong, 1));
      expect(await ask(95, -500), (JudgeAnswer.good, 1));
    });

    test('a decent move that is not the best is "close"', () async {
      Future<JudgeAnswer> ask(int best, int played) async {
        final engine = byDepth((_, before) => before ? best : played);
        final judge = EnginePuzzleJudge(startEngine: () async => engine);
        final p = puzzle(bestCp: best);
        final answer = await judge.judge(p, start(), move);
        await judge.dispose();
        return answer;
      }

      expect(await ask(300, 120), JudgeAnswer.close, reason: 'still better');
      expect(await ask(900, 100), JudgeAnswer.wrong, reason: 'loses too much');
      expect(await ask(50, -60), JudgeAnswer.wrong, reason: 'now worse');
    });

    test('an engine that takes too long means "unknown"', () async {
      final slow = FakeEngine(onGo: (_) => const [], answerGo: false);
      final judge = EnginePuzzleJudge(
        startEngine: () async => slow,
        limit: const Duration(milliseconds: 50),
      );
      expect(await judge.judge(puzzle(), start(), move), JudgeAnswer.unknown);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(slow.disposed, isTrue);

      final never = EnginePuzzleJudge(
        startEngine: () => Completer<UciEngine>().future,
        limit: const Duration(milliseconds: 50),
      );
      expect(await never.judge(puzzle(), start(), move), JudgeAnswer.unknown);
    });

    test(
      'winning a queen is as good as a mate that was not asked for',
      () async {
        final again = start()
            .play(const NormalMove(from: Square.a1, to: Square.a7))
            .play(const NormalMove(from: Square.e8, to: Square.d8));
        final engine = FakeEngine(
          onGo: (fen) => [
            'info depth 14 multipv 1 score '
                '${fen.contains(' w ') ? 'mate 6' : 'cp -720'} pv e2e3',
            'bestmove e2e3',
          ],
        );
        final judge = EnginePuzzleJudge(startEngine: () async => engine);
        expect(await judge.judge(puzzle(), again, move), JudgeAnswer.good);
        await judge.dispose();
      },
    );

    test('castling as in the game is that move, however it is given', () async {
      const fen = '4k3/8/8/8/8/8/4P3/4K2R w K - 0 1';
      final j = judgeWith('cp -95');
      expect(
        await j.judge.judge(
          puzzle(fen: fen, played: 'e1h1'),
          start(fen),
          const NormalMove(from: Square.e1, to: Square.g1),
        ),
        JudgeAnswer.wrong,
      );
      expect(j.engine.sent, isEmpty);
      await j.judge.dispose();
    });

    test('a forced-mate puzzle only accepts another forced mate', () async {
      const mover = NormalMove(from: Square.e1, to: Square.e7);
      // After the move Black is mated in 2 (UCI: Black sees mate -2).
      final yes = judgeWith('mate -2');
      expect(
        await yes.judge.judge(
          puzzle(fen: _mateFen, mateIn: 2, bestCp: 1000),
          start(_mateFen),
          mover,
        ),
        JudgeAnswer.good,
      );
      await yes.judge.dispose();

      // A big advantage that is not a mate is not enough.
      final no = judgeWith('cp -900');
      expect(
        await no.judge.judge(
          puzzle(fen: _mateFen, mateIn: 2, bestCp: 1000),
          start(_mateFen),
          mover,
        ),
        JudgeAnswer.close,
      );
      await no.judge.dispose();
    });

    test(
      'without a stored evaluation it searches the position itself',
      () async {
        final j = judgeWith('cp -95');
        // Both searches answer "-95 for the side to move": the position before
        // is read as -95 for White, the one after as +95 for White.
        expect(
          await j.judge.judge(puzzle(bestCp: null), start(), move),
          JudgeAnswer.good,
        );
        expect(j.engine.sent.where((c) => c.startsWith('go')), hasLength(2));
        await j.judge.dispose();
      },
    );

    test('an engine that fails means "unknown", and a new one is started '
        'for the next question', () async {
      var starts = 0;
      final judge = EnginePuzzleJudge(
        startEngine: () async {
          starts++;
          throw StateError('no engine');
        },
      );
      expect(await judge.judge(puzzle(), start(), move), JudgeAnswer.unknown);
      expect(await judge.judge(puzzle(), start(), move), JudgeAnswer.unknown);
      expect(starts, 2);
    });
  });
}
