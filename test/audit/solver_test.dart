import 'package:knight_buddy/engine/engine_gate.dart';
import 'package:knight_buddy/engine/engine_scope.dart';
import 'package:knight_buddy/puzzles/puzzle.dart';
import 'package:knight_buddy/screens/game_viewer.dart';
import 'package:knight_buddy/screens/puzzle_solver_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/fake_engine.dart';
import '../puzzles/puzzles_support.dart';
import '../support/plain_text.dart';

void main() {
  testWidgets('another good second move is compared with the right move', (
    t,
  ) async {
    phone(t);
    await t.pumpWidget(
      host(
        puzzleSession(),
        PuzzleSolverScreen(puzzles: [ladder()], judge: FakeJudge()),
      ),
    );
    await t.pump();
    await tapMove(t, 'b1b7');
    await t.pump(const Duration(milliseconds: 700));
    await tapMove(t, 'g1g2');
    await t.pump(const Duration(milliseconds: 100));
    expect(findPlainContaining('Kg2 is a good move too'), findsOneWidget);
    // The engine wanted Ra8 now; Rb7 was the move before.
    expect(findPlainContaining('Ra8'), findsOneWidget);
    expect(findPlainContaining('Rb7'), findsNothing);
  });

  testWidgets('"See the game" gets the engine the puzzle used', (t) async {
    phone(t);
    final gate = EngineGate();
    var running = 0;
    final start = gate.wrap(() async {
      running++;
      return FakeEngine(
        onGo: (fen) => [
          'info depth 14 multipv 1 score cp 0 pv a2a3',
          'bestmove a2a3',
        ],
      );
    });
    final puzzle = Puzzle(
      id: 'g#2',
      fen: 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1',
      solution: const ['e7e5'],
      source: PuzzleSource.own,
      bestCp: -30,
      ply: 2,
      pgn: '[White "a"]\n[Black "b"]\n\n1. e4 a6 2. d4 *',
      playedUci: 'a7a6',
    );
    await t.pumpWidget(
      EngineScope(
        startEngine: start,
        child: host(puzzleSession(), PuzzleSolverScreen(puzzles: [puzzle])),
      ),
    );
    await t.pump();
    // Another good move: the engine is asked, and says yes.
    await tapMove(t, 'c7c5', orientation: puzzle.side);
    await t.pumpAndSettle();
    expect(running, 1);
    await t.tap(find.byKey(const Key('puzzle-open-game')));
    // Closing an engine needs the real clock.
    for (var i = 0; i < 10; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(GameViewer), findsOneWidget);
    expect(running, 2, reason: 'the game is analyzed');
    expect(gate.waiting, 0, reason: 'nobody is left waiting for the engine');
    expect(find.byKey(const Key('analysis-progress')), findsNothing);
  });
}
