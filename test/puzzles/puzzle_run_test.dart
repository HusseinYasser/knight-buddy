import 'package:knight_buddy/puzzles/puzzle.dart';
import 'package:knight_buddy/puzzles/puzzle_run.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

import 'puzzles_support.dart' show ladder;

const _ladder = '7k/8/8/8/8/8/R7/1R4K1 w - - 0 1';
const _backRank = '6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1';

Puzzle puzzle(String fen, List<String> solution) =>
    Puzzle(id: 'p', fen: fen, solution: solution, source: PuzzleSource.own);

Move mv(String uci) => Move.parse(uci)!;

void main() {
  group('a one-move puzzle', () {
    test('the solution solves it', () {
      final run = PuzzleRun(puzzle(_backRank, ['a1a8']));
      expect(run.userToMove, isTrue);
      expect(run.expectedMove?.uci, 'a1a8');
      expect(run.play(mv('a1a8')), PuzzleOutcome.solved);
      expect(run.solved, isTrue);
      expect(run.clean, isTrue);
      expect(run.position.isCheckmate, isTrue);
    });

    test('another move is only "unexpected" and changes nothing', () {
      final run = PuzzleRun(puzzle(_backRank, ['a1a8']));
      final fen = run.position.fen;
      expect(run.play(mv('g1f1')), PuzzleOutcome.unexpected);
      expect(run.position.fen, fen);
      expect(run.solved, isFalse);
      expect(run.userToMove, isTrue);
    });

    test('an illegal move is unexpected', () {
      final run = PuzzleRun(puzzle(_backRank, ['a1a8']));
      expect(run.play(mv('a1b2')), PuzzleOutcome.unexpected);
    });

    test('any checkmate counts when the solution is mate in one', () {
      // Two mates are on the board; the puzzle names only one of them.
      const fen = '6k1/5ppp/8/8/8/8/5PPP/R3R1K1 w - - 0 1';
      final run = PuzzleRun(puzzle(fen, ['a1a8']));
      expect(run.play(mv('e1e8')), PuzzleOutcome.solved);
      expect(run.position.isCheckmate, isTrue);
    });
  });

  group('a mate in two', () {
    final line = ['b1b7', 'h8g8', 'a2a8'];

    test('plays the reply for the user, then asks for the last move', () {
      final run = PuzzleRun(puzzle(_ladder, line));
      expect(run.play(mv('b1b7')), PuzzleOutcome.correct);
      expect(run.pendingReply?.uci, 'h8g8');
      expect(run.userToMove, isFalse);
      expect(run.foundMoves, 1);

      expect(run.playReply()?.uci, 'h8g8');
      expect(run.userToMove, isTrue);
      expect(run.expectedMove?.uci, 'a2a8');

      expect(run.play(mv('a2a8')), PuzzleOutcome.solved);
      expect(run.solved, isTrue);
      expect(run.foundMoves, 2);
    });

    test('nothing can be played while the reply is pending', () {
      final run = PuzzleRun(puzzle(_ladder, line))..play(mv('b1b7'));
      expect(run.play(mv('a2a8')), PuzzleOutcome.unexpected);
    });

    test('a wrong second move changes nothing', () {
      final run = PuzzleRun(puzzle(_ladder, line))
        ..play(mv('b1b7'))
        ..playReply();
      final fen = run.position.fen;
      expect(run.play(mv('g1f1')), PuzzleOutcome.unexpected);
      expect(run.position.fen, fen);
    });
  });

  test('castling given as king-takes-rook is the same move', () {
    const fen = 'r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1';
    final run = PuzzleRun(puzzle(fen, ['e1g1']));
    expect(
      run.play(const NormalMove(from: Square.e1, to: Square.h1)),
      PuzzleOutcome.solved,
    );
  });

  test('promotion must name the right piece', () {
    const fen = '8/4P1k1/8/8/8/8/8/6K1 w - - 0 1';
    final run = PuzzleRun(puzzle(fen, ['e7e8q']));
    expect(
      run.play(
        const NormalMove(
          from: Square.e7,
          to: Square.e8,
          promotion: Role.knight,
        ),
      ),
      PuzzleOutcome.unexpected,
    );
    expect(
      run.play(
        const NormalMove(from: Square.e7, to: Square.e8, promotion: Role.queen),
      ),
      PuzzleOutcome.solved,
    );
  });

  group('alternatives', () {
    test('accepting an alternative ends the puzzle on that move', () {
      final run = PuzzleRun(puzzle(_ladder, ['b1b7', 'h8g8', 'a2a8']));
      final after = run.acceptAlternative(mv('a2a7'));
      expect(after, isNotNull);
      expect(run.solved, isTrue);
    });

    test('an illegal alternative is refused', () {
      final run = PuzzleRun(puzzle(_ladder, ['b1b7', 'h8g8', 'a2a8']));
      expect(run.acceptAlternative(mv('a2b3')), isNull);
      expect(run.solved, isFalse);
    });
  });

  group('help', () {
    test('every move gets its own hints, and one is never clean', () {
      final run = PuzzleRun(ladder());
      expect(run.nextHint(), 1);
      run.play(NormalMove.fromUci('b1b7'));
      run.playReply();
      expect(run.nextHint(), 1, reason: 'the piece first, not the answer');
      run.play(NormalMove.fromUci('a2a8'));
      expect(run.solved, isTrue);
      expect(run.clean, isFalse);

      final early = PuzzleRun(ladder())..nextHint();
      early.play(NormalMove.fromUci('b1b7'));
      early.playReply();
      early.play(NormalMove.fromUci('a2a8'));
      expect(early.clean, isFalse);
    });

    test('hints go from the piece to the move, and stay there', () {
      final run = PuzzleRun(puzzle(_backRank, ['a1a8']));
      expect(run.clean, isTrue);
      expect(run.nextHint(), 1);
      expect(run.nextHint(), 2);
      expect(run.nextHint(), 2);
      expect(run.clean, isFalse);
    });

    test('showing the solution gives the whole line and is not clean', () {
      final run = PuzzleRun(puzzle(_ladder, ['b1b7', 'h8g8', 'a2a8']));
      expect(
        [for (final m in run.revealSolution()) m.uci],
        ['b1b7', 'h8g8', 'a2a8'],
      );
      expect(run.clean, isFalse);
    });

    test('the solution after the first move starts from the reply', () {
      final run = PuzzleRun(puzzle(_ladder, ['b1b7', 'h8g8', 'a2a8']))
        ..play(mv('b1b7'));
      expect([for (final m in run.revealSolution()) m.uci], ['h8g8', 'a2a8']);
    });

    test('a wrong move makes the solve not clean', () {
      final run = PuzzleRun(puzzle(_backRank, ['a1a8']))..wrongMoves = 1;
      expect(run.clean, isFalse);
    });
  });
}
