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
      await const StrictJudge().isAlsoGood(
        puzzle(),
        start(),
        const NormalMove(from: Square.e2, to: Square.e3),
      ),
      isFalse,
    );
  });

  group('the engine judge', () {
    const move = NormalMove(from: Square.e2, to: Square.e3);

    test('accepts a move about as good as the best one', () async {
      // Best was +1.00 for White; after the move Black (to move) sees -0.95.
      final j = judgeWith('cp -95');
      expect(await j.judge.isAlsoGood(puzzle(), start(), move), isTrue);
      await j.judge.dispose();
      expect(j.engine.disposed, isTrue);
    });

    test('rejects a move that is clearly worse', () async {
      final j = judgeWith('cp 150'); // Black +1.50: White is worse off.
      expect(await j.judge.isAlsoGood(puzzle(), start(), move), isFalse);
      await j.judge.dispose();
    });

    test('rejects the move that went wrong in the game, unasked', () async {
      final j = judgeWith('cp -95');
      expect(
        await j.judge.isAlsoGood(puzzle(played: 'e2e3'), start(), move),
        isFalse,
      );
      expect(j.engine.sent.where((c) => c.startsWith('go')), isEmpty);
      await j.judge.dispose();
    });

    test('a forced-mate puzzle only accepts another forced mate', () async {
      const mover = NormalMove(from: Square.e1, to: Square.e7);
      // After the move Black is mated in 2 (UCI: Black sees mate -2).
      final yes = judgeWith('mate -2');
      expect(
        await yes.judge.isAlsoGood(
          puzzle(fen: _mateFen, mateIn: 2, bestCp: 1000),
          start(_mateFen),
          mover,
        ),
        isTrue,
      );
      await yes.judge.dispose();

      // A big advantage that is not a mate is not enough.
      final no = judgeWith('cp -900');
      expect(
        await no.judge.isAlsoGood(
          puzzle(fen: _mateFen, mateIn: 2, bestCp: 1000),
          start(_mateFen),
          mover,
        ),
        isFalse,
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
          await j.judge.isAlsoGood(puzzle(bestCp: null), start(), move),
          isTrue,
        );
        expect(j.engine.sent.where((c) => c.startsWith('go')), hasLength(2));
        await j.judge.dispose();
      },
    );

    test('an engine that fails means "no"', () async {
      final judge = EnginePuzzleJudge(
        startEngine: () async => throw StateError('no engine'),
      );
      expect(await judge.isAlsoGood(puzzle(), start(), move), isFalse);
    });
  });
}
