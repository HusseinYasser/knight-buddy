import 'package:knight_buddy/engine/engine_gate.dart';
import 'package:knight_buddy/engine/engine_scope.dart';
import 'package:knight_buddy/puzzles/puzzle.dart';
import 'package:knight_buddy/puzzles/puzzle_judge.dart';
import 'package:knight_buddy/screens/game_viewer.dart';
import 'package:knight_buddy/screens/puzzle_solver_screen.dart';
import 'package:chessground/chessground.dart' show Chessboard;
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/fake_engine.dart';
import '../shell/shell_support.dart' as shell;
import '../support/plain_text.dart';
import 'puzzles_support.dart';

Finder key(String k) => find.byKey(Key(k));

/// Answers any position with its first legal move.
FakeEngine legalEngine() => FakeEngine(
  onGo: (fen) {
    final pos = Chess.fromSetup(Setup.parseFen(fen));
    final from = pos.legalMoves.entries.firstWhere((e) => e.value.isNotEmpty);
    final uci = '${from.key.name}${from.value.squares.first.name}';
    return ['info depth 14 multipv 1 score cp 500 pv $uci', 'bestmove $uci'];
  },
);

void main() {
  String board(WidgetTester t) => t
      .widget<Chessboard>(find.byType(Chessboard))
      .controller
      .game
      .fen
      .split(' ')
      .first;
  String step(WidgetTester t) => t.widget<Text>(key('puzzle-step')).data!;
  bool on(WidgetTester t, String k) =>
      t.widget<IconButton>(key(k)).onPressed != null;
  Future<void> tap(WidgetTester t, String k) async {
    await t.tap(key(k));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
  }

  Future<void> solveLadder(WidgetTester t) async {
    await tapMove(t, 'b1b7');
    await t.pump(const Duration(milliseconds: 700));
    await tapMove(t, 'a2a8');
    await t.pump(const Duration(milliseconds: 300));
  }

  testWidgets('while solving: look back at the reply, then play on', (t) async {
    phone(t);
    await t.pumpWidget(
      host(
        puzzleSession(),
        PuzzleSolverScreen(puzzles: [ladder()], judge: const StrictJudge()),
      ),
    );
    expect(step(t), 'Start');
    for (final k in ['puzzle-first', 'puzzle-prev', 'puzzle-forward']) {
      expect(on(t, k), isFalse);
    }

    await tapMove(t, 'b1b7');
    expect(on(t, 'puzzle-prev'), isFalse, reason: 'the reply is on its way');
    await t.pump(const Duration(milliseconds: 700));
    expect(step(t), '1... Kg8');
    final latest = board(t);

    await tap(t, 'puzzle-prev');
    expect(step(t), '1. Rb7');
    expect(board(t), '7k/1R6/8/8/8/8/R7/6K1');
    // Nothing can be moved in the past, and trying is not a wrong answer.
    await tapMove(t, 'a2a8');
    expect(board(t), '7k/1R6/8/8/8/8/R7/6K1');
    expect(find.text('Not that one'), findsNothing);

    await tap(t, 'puzzle-forward');
    expect(board(t), latest);
    await tapMove(t, 'a2a8');
    expect(find.text('Solved!'), findsOneWidget); // looking back is no help
  });

  testWidgets('once solved: every move of both sides, explained', (t) async {
    phone(t);
    await t.pumpWidget(
      host(
        puzzleSession(),
        PuzzleSolverScreen(puzzles: [ladder()], judge: const StrictJudge()),
      ),
    );
    await solveLadder(t);
    expect(step(t), '2. Ra8#');

    await tap(t, 'puzzle-first');
    expect(step(t), 'Start');
    expect(board(t), ladderFen.split(' ').first);
    final seen = <String>[];
    while (on(t, 'puzzle-forward')) {
      await tap(t, 'puzzle-forward');
      seen.add(step(t));
    }
    expect(seen, ['1. Rb7', '1... Kg8', '2. Ra8#']);
    expect(find.text('Solved!'), findsOneWidget, reason: 'back at the end');
    expect(key('puzzle-analyze'), findsNothing, reason: 'no engine here');
  });

  testWidgets('the shown solution can be stepped through too', (t) async {
    phone(t);
    await t.pumpWidget(
      host(
        puzzleSession(),
        PuzzleSolverScreen(
          puzzles: [ladder(), backRank()],
          judge: const StrictJudge(),
        ),
      ),
    );
    await t.tap(key('puzzle-solution'));
    await t.pump();
    expect(on(t, 'puzzle-prev'), isFalse, reason: 'still being played');
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 800));
    }
    expect(step(t), '2. Ra8#');
    await tap(t, 'puzzle-prev');
    expect(step(t), '1... Kg8');
    // The next puzzle starts clean.
    await tap(t, 'puzzle-next');
    expect(step(t), 'Start');
    expect(board(t), backRankFen.split(' ').first);
  });

  for (final black in [false, true]) {
    testWidgets('Analyze: any move can be tried and nothing is saved '
        '(${black ? 'black' : 'white'})', (t) async {
      await shell.useRealFonts(t);
      phone(t);
      final gate = EngineGate();
      final session = puzzleSession();
      final puzzle = black
          ? Puzzle(
              id: 'lib#1',
              fen: 'r5k1/5ppp/8/8/8/8/5PPP/6K1 b - - 0 30',
              solution: const ['a8a1'],
              source: PuzzleSource.library,
            )
          : ladder();
      await t.pumpWidget(
        shell.shootable(
          EngineScope(
            startEngine: gate.wrap(() async => legalEngine()),
            child: host(session, PuzzleSolverScreen(puzzles: [puzzle])),
          ),
        ),
      );
      await t.pump();
      Future<void> settle() async {
        for (var i = 0; i < 12; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
          await t.pump(const Duration(milliseconds: 100));
        }
      }

      if (black) {
        await tapMove(t, 'a8a1', orientation: Side.black);
      } else {
        await solveLadder(t);
        await tap(t, 'puzzle-prev');
        await settle();
        await shell.snapshot(t, 'puzzle_step_back');
      }
      await tap(t, black ? 'puzzle-first' : 'puzzle-prev');
      await t.tap(key('puzzle-analyze'));
      await settle();

      final viewer = t.widget<GameViewer>(find.byType(GameViewer));
      expect(viewer.isPuzzle, isTrue);
      expect(find.text('Game takeaway'), findsNothing);
      expect(viewer.initialIndex, black ? 0 : 1);
      expect(viewer.game.startFen, puzzle.fen);
      expect(viewer.game.plies.length, black ? 1 : 3);
      expect(viewer.initialOrientation, puzzle.side);
      expect(find.textContaining('added to'), findsNothing);
      await shell.snapshot(t, 'puzzle_analysis_${black ? 'b' : 'w'}');

      // A different move, for whoever's turn it is, starts a line.
      final b = find.byType(Chessboard);
      final sq = t.getSize(b).width / 8;
      final at = t.getTopLeft(b);
      // White view: h8-h7 is not legal; the king's only move is g8, so go to
      // the start first. Black view: the king steps f8.
      if (!black) {
        await t.longPress(key('prev'));
        await settle();
      }
      // White: g1-f1 (view from White). Black: g8-f8 (view from Black).
      final from = black ? const Offset(1.5, 7.5) : const Offset(6.5, 7.5);
      final to = black ? const Offset(2.5, 7.5) : const Offset(5.5, 7.5);
      await t.tapAt(at + from * sq);
      await t.pump();
      await t.tapAt(at + to * sq);
      await settle();
      expect(key('explore-strip'), findsOneWidget);
      expect(find.text('To puzzle'), findsOneWidget);
      await shell.snapshot(t, 'puzzle_explore_${black ? 'b' : 'w'}');

      expect(session.lastGame, isNull);
      expect(session.profile.isEmpty, isTrue);
      await t.tap(key('explore-back-to-game'));
      await settle();
      await t.tap(key('back'));
      await settle();
      expect(key('puzzle-next'), findsOneWidget);
      expect(findPlainContaining('Rb7'), black ? findsNothing : findsWidgets);
    });
  }
}
