import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/learning/game_profile.dart';
import 'package:knight_buddy/learning/mistake_tag.dart';
import 'package:knight_buddy/puzzles/own_puzzle_builder.dart';
import 'package:knight_buddy/puzzles/puzzle.dart';
import 'package:knight_buddy/puzzles/puzzle_judge.dart';
import 'package:knight_buddy/puzzles/puzzle_progress_store.dart';
import 'package:knight_buddy/coach/mistake_reason.dart' show winsBy;
import 'package:knight_buddy/screens/puzzle_solver_screen.dart';
import 'package:knight_buddy/screens/solver/puzzle_words.dart'
    show winningMoves;
import 'package:knight_buddy/widgets/play_board.dart' show boardData;
import 'package:chessground/chessground.dart' show Arrow, Chessboard;
import 'package:dartchess/dartchess.dart' show Chess, Move, Setup, Side, Square;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/plain_text.dart';
import 'puzzles_support.dart';

Finder key(String k) => find.byKey(Key(k));

void main() {
  late PuzzleProgressStore store;

  Future<void> open(
    WidgetTester t,
    PuzzleSolverScreen screen, {
    Size size = const Size(390, 844),
  }) async {
    phone(t, size);
    store = PuzzleProgressStore(storage: MemoryPuzzleProgressStorage());
    await t.pumpWidget(host(puzzleSession(puzzles: store), screen));
    await t.pump();
  }

  testWidgets('the board sits in the middle of a phone screen', (t) async {
    await open(
      t,
      PuzzleSolverScreen(puzzles: [backRank()], judge: const StrictJudge()),
    );
    final board = t.getCenter(find.byKey(const Key('puzzle-board')));
    final screen = t.getCenter(find.byType(PuzzleSolverScreen));
    expect(board.dy, closeTo(screen.dy, 15));
  });

  testWidgets('the right move solves the puzzle and is recorded', (t) async {
    await open(
      t,
      PuzzleSolverScreen(puzzles: [backRank()], judge: const StrictJudge()),
    );
    expect(find.text('White to move: find checkmate'), findsOneWidget);
    expect(find.text('From your game vs bob, move 11'), findsOneWidget);
    expect(key('puzzle-next'), findsNothing);

    await tapMove(t, 'a1a8');

    expect(find.text('Solved!'), findsOneWidget);
    expect(findPlainContaining('is checkmate'), findsOneWidget);
    expect(findPlainContaining('In the game you played Kf1'), findsOneWidget);
    expect(key('puzzle-next'), findsOneWidget);
    final p = store.progressOf('g#21');
    expect(p.solved, isTrue);
    expect(p.box, 2);
    expect(p.streak, 1);
  });

  /// White missed a fork: 1.Nc7+ and then the rook on a8. 1.Na3 was played.
  Puzzle fork() => puzzleFromMistake(
    const FlaggedMove(
      gameId: 'g',
      ply: 41,
      fenBefore: 'r3k3/8/8/1N6/8/8/8/4K3 w - - 0 1',
      playedUci: 'b5a3',
      bestUci: 'b5c7',
      pv: ['b5c7', 'e8d7', 'c7a8'],
      replyPv: ['a8a3'],
      explained: true,
      evalBeforeCp: 300,
      evalLossCp: 900,
      winLoss: 0.6,
      quality: MoveQuality.blunder,
      isMiss: false,
      tags: [MistakeTag.missedFork],
      phase: GamePhase.endgame,
      color: Side.white,
      timestamp: 1,
    ),
  )!;

  /// The same fork with a second rook, which takes the knight in the end.
  Puzzle tradedFork() => puzzleFromMistake(
    const FlaggedMove(
      gameId: 'g',
      ply: 43,
      fenBefore: 'r3k2r/8/8/1N6/8/8/8/1R2K1R1 w - - 0 1',
      playedUci: 'b5a3',
      bestUci: 'b5c7',
      pv: ['b5c7', 'e8d7', 'c7a8', 'h8a8'],
      replyPv: ['a8a3'],
      explained: true,
      evalBeforeCp: 500,
      evalLossCp: 900,
      winLoss: 0.6,
      quality: MoveQuality.blunder,
      isMiss: false,
      tags: [MistakeTag.missedFork],
      phase: GamePhase.endgame,
      color: Side.white,
      timestamp: 1,
    ),
  )!;

  /// Both moves of a fork, with the reply in between.
  Future<void> solveFork(WidgetTester t) async {
    await tapMove(t, 'b5c7');
    await t.pump(const Duration(milliseconds: 700));
    await tapMove(t, 'c7a8');
  }

  for (final size in const [Size(411, 914), Size(360, 640), Size(740, 360)]) {
    testWidgets('the coach is above the board, which never moves, on $size', (
      t,
    ) async {
      await open(
        t,
        PuzzleSolverScreen(puzzles: [fork()], judge: FakeJudge()),
        size: size,
      );
      Rect at(String k) => t.getRect(find.byKey(Key(k)));
      final board = at('puzzle-board');
      expect(at('coach-says').bottom, lessThanOrEqualTo(board.top));
      expect(
        at('coach-says').bottom,
        lessThanOrEqualTo(at('puzzle-prompt').top),
      );
      expect(at('puzzle-hint').top, greaterThanOrEqualTo(board.top));

      await solveFork(t); // a longer message
      await t.pump(const Duration(seconds: 3));
      expect(findPlainContaining('wins a rook'), findsOneWidget);
      expect(at('puzzle-board'), board);
      expect(t.takeException(), isNull);
      expect(t.getSize(find.byType(PuzzleSolverScreen)), size);
    });
  }

  testWidgets('a line that wins something: every move is asked for', (t) async {
    await open(t, PuzzleSolverScreen(puzzles: [fork()], judge: FakeJudge()));
    expect(find.text('White to move: find the best 2 moves'), findsOneWidget);
    expect(
      find.text('There are 2 moves to find, one after the other.'),
      findsOneWidget,
    );
    await tapMove(t, 'b5c7');
    expect(find.text('Good. Keep going.'), findsOneWidget);
    expect(store.progressOf('g#41').isNew, isTrue);
    await t.pump(const Duration(milliseconds: 700));
    expect(find.text('Your move again.'), findsOneWidget);
    expect(find.text('White to move: 1 more move to find'), findsOneWidget);
    await tapMove(t, 'c7a8');
    expect(find.text('Solved!'), findsOneWidget);
    expect(find.text('White to move: find the best 2 moves'), findsOneWidget);
    expect(
      findPlain(
        'After Na3, Rxa3 wins your knight. Nc7+ and then Nxa8 wins a rook.',
      ),
      findsOneWidget,
    );
    expect(store.progressOf('g#41').solved, isTrue);
    // Nothing is left to show.
    await t.pump(const Duration(seconds: 3));
    expect(find.text('2. Nxa8'), findsOneWidget);
  });

  testWidgets('another good second move: solved, and it names the pick', (
    t,
  ) async {
    await open(t, PuzzleSolverScreen(puzzles: [fork()], judge: FakeJudge()));
    await tapMove(t, 'b5c7');
    await t.pump(const Duration(milliseconds: 700));
    await tapMove(t, 'c7d5');
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Solved!'), findsOneWidget);
    expect(
      findPlainContaining('Nice, Nd5 is a good move too.'),
      findsOneWidget,
    );
    expect(findPlainContaining("The engine's pick was Nxa8."), findsOneWidget);
    // Nothing about the move from the game.
    expect(findPlainContaining('After Na3'), findsNothing);
  });

  testWidgets('the solution of a longer line plays it once', (t) async {
    await open(
      t,
      PuzzleSolverScreen(puzzles: [tradedFork()], judge: FakeJudge()),
    );
    await t.tap(key('puzzle-solution'));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect(find.text('2... Rxa8'), findsOneWidget);
    expect(store.progressOf('g#43').solved, isFalse);
  });

  testWidgets('a solved puzzle says why, and shows how it goes on', (t) async {
    await open(
      t,
      PuzzleSolverScreen(puzzles: [tradedFork()], judge: FakeJudge()),
    );
    await solveFork(t);
    expect(find.text('2. Nxa8'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    // Only the reply that was not asked for.
    expect(find.text('2... Rxa8'), findsOneWidget);
    // The moves can be stepped through, and the reason comes back.
    await t.tap(key('puzzle-prev'));
    await t.pump();
    expect(find.text('2. Nxa8'), findsWidgets);
    await t.tap(key('puzzle-last'));
    await t.pump();
    expect(
      findPlainContaining('Nc7+ and then Nxa8 wins a rook for a knight'),
      findsOneWidget,
    );
  });

  testWidgets('going on early stops the moves being shown', (t) async {
    await open(
      t,
      PuzzleSolverScreen(
        puzzles: [tradedFork(), backRank()],
        judge: FakeJudge(),
      ),
    );
    await solveFork(t);
    await t.tap(key('puzzle-next'));
    await t.pump(const Duration(seconds: 2));
    expect(find.text('White to move: find checkmate'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
  });

  testWidgets('the move from the game again: it says what is wrong with it', (
    t,
  ) async {
    await open(
      t,
      PuzzleSolverScreen(
        puzzles: [fork()],
        judge: FakeJudge(answer: JudgeAnswer.wrong),
      ),
    );
    await tapMove(t, 'b5a3');
    expect(
      findPlain(
        'You played that in the game. After Na3, Rxa3 wins your knight.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('castling again as in the game: the coach says so', (t) async {
    await open(
      t,
      PuzzleSolverScreen(
        puzzles: const [
          Puzzle(
            id: 'g#7',
            fen: '4k3/8/8/8/8/8/4P3/4K2R w K - 0 1',
            solution: ['h1h8'],
            source: PuzzleSource.own,
            playedUci: 'e1h1',
          ),
        ],
        judge: FakeJudge(answer: JudgeAnswer.wrong),
      ),
    );
    await tapMove(t, 'e1g1');
    await t.pump(const Duration(milliseconds: 100));
    expect(findPlainContaining('what you played in the game'), findsOneWidget);
  });

  testWidgets('later in the line, its squares are just another move', (
    t,
  ) async {
    final p = fork();
    await open(
      t,
      PuzzleSolverScreen(
        puzzles: [
          Puzzle(
            id: p.id,
            fen: p.fen,
            solution: p.solution,
            source: p.source,
            playedUci: 'c7d5',
            mistake: p.mistake,
          ),
        ],
        judge: FakeJudge(answer: JudgeAnswer.wrong),
      ),
    );
    await tapMove(t, 'b5c7');
    await t.pump(const Duration(milliseconds: 700));
    await tapMove(t, 'c7d5');
    await t.pump(const Duration(milliseconds: 100));
    expect(findPlainContaining('You played that'), findsNothing);
    expect(find.text('Look again.'), findsOneWidget);
  });

  testWidgets('when the engine fails, a move is not called wrong and the try '
      'stays clean', (t) async {
    final judge = FakeJudge(answer: JudgeAnswer.unknown);
    await open(t, PuzzleSolverScreen(puzzles: [backRank()], judge: judge));

    await tapMove(t, 'a1a7');
    expect(judge.asked, 1);
    expect(find.text('Not that one'), findsNothing);
    expect(find.text('I could not check that'), findsOneWidget);

    // The board is free again, and the right move is a clean solve.
    await tapMove(t, 'a1a8');
    expect(find.text('Solved!'), findsOneWidget);
    expect(store.progressOf('g#21').streak, 1);
  });

  testWidgets('a wrong move is refused, then the right one is "not clean"', (
    t,
  ) async {
    await open(
      t,
      PuzzleSolverScreen(puzzles: [backRank()], judge: const StrictJudge()),
    );
    await tapMove(t, 'g1f1');
    await t.pump(const Duration(milliseconds: 100));

    expect(find.text('Not that one'), findsOneWidget);
    expect(key('puzzle-next'), findsNothing);
    expect(store.progressOf('g#21').isNew, isTrue);

    await tapMove(t, 'a1a8');
    expect(find.text('Solved'), findsOneWidget); // no "!": it took a retry
    final p = store.progressOf('g#21');
    expect(p.solved, isTrue);
    expect(p.box, 1);
    expect(p.streak, 0);
  });

  testWidgets('a move the judge likes ends the puzzle as solved', (t) async {
    final judge = FakeJudge();
    await open(t, PuzzleSolverScreen(puzzles: [backRank()], judge: judge));
    await tapMove(t, 'g1f1');
    await t.pump(const Duration(milliseconds: 100));

    expect(judge.asked, 1);
    expect(findPlainContaining('Kf1 is a good move too'), findsOneWidget);
    expect(findPlainContaining('Ra8'), findsOneWidget);
    expect(store.progressOf('g#21').solved, isTrue);
    expect(store.progressOf('g#21').box, 2);
  });

  test('a win names the moves it takes, but not simply taking back', () {
    String say(String fen, String line) {
      final moves = line.split(' ');
      final start = Chess.fromSetup(Setup.parseFen(fen));
      return winningMoves(fen, moves, winsBy(start, moves, start.turn)!);
    }

    expect(
      say(
        'r2q1rk1/2p1bppp/p7/n3p3/8/1BPP1b1P/P4PP1/R1BQ1RK1 w - - 0 15',
        'd1f3 a5b3 a2b3',
      ),
      'Qxf3 wins a piece.',
    );
    expect(
      say('r3k3/8/8/1N6/8/8/8/4K3 w - - 0 1', 'b5c7 e8d7 c7a8'),
      'Nc7+ and then Nxa8 wins a rook.',
    );
  });

  testWidgets('a decent move gets a kind word, and a retry', (t) async {
    final judge = FakeJudge(answer: JudgeAnswer.close);
    await open(t, PuzzleSolverScreen(puzzles: [backRank()], judge: judge));
    await tapMove(t, 'g1h1');
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Good try'), findsOneWidget);
    expect(
      find.text('That is a decent move, but there is a better one.'),
      findsOneWidget,
    );
    expect(find.text('Not that one'), findsNothing);
    expect(key('puzzle-hint'), findsOneWidget);
  });

  testWidgets('the arrow for castling shows where the king goes', (t) async {
    await open(
      t,
      PuzzleSolverScreen(
        puzzles: const [
          Puzzle(
            id: 'g#7',
            fen: '4k3/8/8/8/8/8/4P3/4K2R w K - 0 1',
            solution: ['e1h1'],
            source: PuzzleSource.own,
          ),
        ],
        judge: FakeJudge(),
      ),
    );
    await t.tap(key('puzzle-hint'));
    await t.pump();
    await t.tap(key('puzzle-hint'));
    await t.pump();
    final board = t.widget<Chessboard>(find.byType(Chessboard));
    expect(board.shapes.single, isA<Arrow>());
    expect((board.shapes.single as Arrow).dest, Square.g1);
  });

  test('castling marks the squares of the king', () {
    for (final (fen, uci, seen) in [
      ('4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1', 'e1h1', 'e1g1'),
      ('4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1', 'e1a1', 'e1c1'),
      ('4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1', 'h1h7', 'h1h7'),
    ]) {
      final move = Move.parse(uci)!;
      final after = Chess.fromSetup(Setup.parseFen(fen)).play(move);
      expect(boardData(after, last: move, player: null).lastMove!.uci, seen);
    }
  });

  testWidgets('a move that checkmates is accepted without asking', (t) async {
    final judge = FakeJudge(answer: JudgeAnswer.wrong);
    await open(
      t,
      PuzzleSolverScreen(
        puzzles: [
          backRank().copyWith(fen: '6k1/5ppp/8/8/8/8/5PPP/R3R1K1 w - - 0 1'),
        ],
        judge: judge,
      ),
    );
    await tapMove(t, 'e1e8');
    expect(find.text('Solved!'), findsOneWidget);
    expect(judge.asked, 0);
  });

  testWidgets('hints go from the piece to the move', (t) async {
    await open(
      t,
      PuzzleSolverScreen(puzzles: [backRank()], judge: const StrictJudge()),
    );
    await t.tap(key('puzzle-hint'));
    await t.pump();
    expect(find.textContaining('Try moving the piece on a1'), findsOneWidget);
    await t.tap(key('puzzle-hint'));
    await t.pump();
    expect(find.text('Move it as the arrow shows.'), findsOneWidget);

    await tapMove(t, 'a1a8');
    expect(find.text('Solved'), findsOneWidget); // a hint was used
    expect(store.progressOf('g#21').box, 1);
  });

  testWidgets('showing the solution plays it out and counts as given up', (
    t,
  ) async {
    await open(
      t,
      PuzzleSolverScreen(puzzles: [backRank()], judge: const StrictJudge()),
    );
    await t.tap(key('puzzle-solution'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));

    expect(find.text('The solution'), findsOneWidget);
    expect(findPlain('1. Ra8#'), findsNWidgets(2)); // coach and arrows
    expect(key('puzzle-next'), findsOneWidget);
    final p = store.progressOf('g#21');
    expect(p.solved, isFalse);
    expect(p.attempts, 1);
    expect(p.box, 1);
  });

  testWidgets('a mate in two: the reply is played for you', (t) async {
    await open(
      t,
      PuzzleSolverScreen(puzzles: [ladder()], judge: const StrictJudge()),
    );
    expect(find.text('White to move: find checkmate in 2'), findsOneWidget);

    await tapMove(t, 'b1b7');
    expect(find.text('Good. Keep going.'), findsOneWidget);
    expect(key('puzzle-next'), findsNothing);

    await t.pump(const Duration(milliseconds: 700));
    expect(find.text('Your move again.'), findsOneWidget);

    await tapMove(t, 'a2a8');
    expect(find.text('Solved!'), findsOneWidget);
    expect(findPlain('Rb7 starts a forced checkmate in 2.'), findsOneWidget);
    expect(store.progressOf('g#31').solved, isTrue);
  });

  testWidgets('moving while the opponent replies does nothing', (t) async {
    await open(
      t,
      PuzzleSolverScreen(puzzles: [ladder()], judge: const StrictJudge()),
    );
    await tapMove(t, 'b1b7');
    await tapMove(t, 'a2a8'); // too early
    expect(key('puzzle-next'), findsNothing);
    await t.pump(const Duration(milliseconds: 700));
    await tapMove(t, 'a2a8');
    expect(find.text('Solved!'), findsOneWidget);
  });

  testWidgets('black puzzles are shown from black\'s side', (t) async {
    const fen = 'r5k1/5ppp/8/8/8/8/8/6K1 b - - 0 1';
    await open(
      t,
      PuzzleSolverScreen(
        puzzles: [
          backRank().copyWith(fen: fen, solution: const ['a8a1']),
        ],
        judge: const StrictJudge(),
      ),
    );
    expect(find.textContaining('Black to move'), findsOneWidget);
    await tapMove(t, 'a8a1', orientation: Side.black);
    expect(find.text('Solved!'), findsOneWidget);
  });

  testWidgets('a session ends with a summary', (t) async {
    await open(
      t,
      PuzzleSolverScreen(
        puzzles: [backRank(), ladder()],
        judge: const StrictJudge(),
      ),
    );
    expect(find.text('Puzzle 1 of 2'), findsOneWidget);
    await tapMove(t, 'a1a8');
    expect(find.text('Next puzzle'), findsOneWidget);
    await t.tap(key('puzzle-next'));
    await t.pump();
    expect(find.text('Puzzle 2 of 2'), findsOneWidget);

    // Give up on the second one.
    await t.tap(key('puzzle-solution'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 2500));
    expect(find.text('Finish'), findsOneWidget);
    await t.tap(key('puzzle-next'));
    await t.pump();

    expect(key('puzzle-summary'), findsOneWidget);
    expect(find.text('You solved 1 of 2 without any help.'), findsOneWidget);
  });

  testWidgets('"See the game" only appears when the game was kept', (t) async {
    await open(
      t,
      PuzzleSolverScreen(puzzles: [backRank()], judge: const StrictJudge()),
    );
    await tapMove(t, 'a1a8');
    expect(key('puzzle-open-game'), findsNothing);

    // A new session, like a new route in the app: its own screen state.
    await open(
      t,
      PuzzleSolverScreen(
        key: const ValueKey('second-session'),
        puzzles: [backRank(pgn: '1. e4 e5 *')],
        judge: const StrictJudge(),
      ),
    );
    await tapMove(t, 'a1a8');
    expect(key('puzzle-open-game'), findsOneWidget);
  });
}
