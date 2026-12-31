import 'package:knight_buddy/widgets/eval_bar.dart';
import 'package:knight_buddy/analysis/analysis_cache.dart';
import 'package:knight_buddy/analysis/analysis_cache_scope.dart';
import 'package:knight_buddy/engine/engine_scope.dart';
import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/screens/game_viewer.dart';
import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'coach/real_game_fixture.dart';
import 'engine/fake_engine.dart';
import 'support/plain_text.dart';

/// The real game's verdicts for its own positions; for any other position
/// (a line the user tries) the first legal move in UCI order, scored equal.
FakeEngine exploreEngine() {
  final byFen = <String, PositionEval>{
    for (final e in realGameEvals()) e!.fen: e,
  };
  return FakeEngine(
    onGo: (fen) {
      final known = byFen[fen];
      if (known != null) {
        final white = fen.split(' ')[1] == 'w';
        final score = known.lines.first.score;
        final text = score.mate != null
            ? 'mate ${white ? score.mate : -score.mate!}'
            : 'cp ${white ? score.cp : -score.cp!}';
        return [
          'info depth 14 multipv 1 score $text pv ${known.lines.first.pv.join(' ')}',
          'bestmove ${known.bestMove}',
        ];
      }
      final pos = Chess.fromSetup(Setup.parseFen(fen));
      final moves = [
        for (final from in pos.legalMoves.keys)
          for (final to in pos.legalMoves[from]!.squares)
            NormalMove(from: from, to: to).uci,
      ]..sort();
      final b = moves.isEmpty ? '(none)' : moves.first;
      return ['info depth 14 multipv 1 score cp 0 pv $b', 'bestmove $b'];
    },
  );
}

void main() {
  late MemoryAnalysisCache cache;
  late int engines;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    cache = MemoryAnalysisCache();
    engines = 0;
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.pumpAndSettle();
  }

  Future<void> open(WidgetTester t, {bool reduced = false}) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: const Size(390, 844),
          disableAnimations: reduced,
        ),
        child: AnalysisCacheScope(
          cache: cache,
          child: EngineScope(
            startEngine: () async {
              engines++;
              return exploreEngine();
            },
            child: MaterialApp(
              home: GameViewer(game: ParsedGame.fromPgn(realGamePgn)),
            ),
          ),
        ),
      ),
    );
    await settle(t);
  }

  Chessboard board(WidgetTester t) =>
      t.widget<Chessboard>(find.byType(Chessboard));

  Future<void> move(WidgetTester t, String uci) async {
    board(t).onMove!(Move.parse(uci)!);
    await settle(t);
  }

  String fen(WidgetTester t) => board(t).controller.fen;

  int lineLength() => find
      .byWidgetPredicate((w) {
        final k = w.key;
        return k is ValueKey<String> && k.value.startsWith('explore-move-');
      })
      .evaluate()
      .length;

  String lineMove(WidgetTester t, int n) {
    final chip = find.byKey(Key('explore-move-$n'));
    final texts = find.descendant(of: chip, matching: find.byType(Text));
    return texts.evaluate().map((e) => plainOf(e.widget as Text)).join();
  }

  /// Opens the game at 2. Qh5 and plays 2... Nc6 on the board, where the game
  /// went 2... Nh6 (the mistake).
  Future<void> startLine(WidgetTester t) async {
    await t.tap(find.byKey(const Key('move-3')));
    await t.pumpAndSettle();
    await move(t, 'b8c6');
  }

  Offset squareAt(WidgetTester t, String name) {
    final rect = t.getRect(find.byType(Chessboard));
    final square = Square.fromName(name);
    final s = rect.width / 8;
    return rect.topLeft +
        Offset((square.file.value + .5) * s, (7.5 - square.rank.value) * s);
  }

  testWidgets('playing a better move on the board starts a line', (t) async {
    await open(t);
    await startLine(t);

    expect(find.byKey(const Key('explore-strip')), findsOneWidget);
    expect(find.byKey(const Key('move-strip')), findsNothing);
    expect(lineMove(t, 1), contains('c6'));
    // Engine replies is on by default: White has answered.
    expect(lineLength(), 2);
    expect(Chess.fromSetup(Setup.parseFen(fen(t))).turn, Side.black);
  });

  testWidgets('there is no Try button, not even on a mistake', (t) async {
    await open(t);
    await t.tap(find.byKey(const Key('move-4')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('review-title')), findsOneWidget);
    expect(find.textContaining('Try'), findsNothing);
    // The bubble has the whole row beside the coach.
    final card = t.getRect(find.byKey(const Key('coach-card')));
    final bubble = t.getRect(find.byKey(const Key('coach-bubble')));
    expect(card.right - bubble.right, lessThanOrEqualTo(16));

    await t.tap(find.byKey(const Key('coach-bubble')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('sheet-title')), findsOneWidget);
    expect(find.textContaining('Try'), findsNothing);
  });

  testWidgets('tap a piece, see its moves, tap a square: a line starts', (
    t,
  ) async {
    await open(t); // the start position
    await t.tapAt(squareAt(t, 'd2'));
    await t.pump();
    // The dots the board paints on the squares it can go to.
    // ignore: invalid_use_of_internal_member
    expect(board(t).controller.highlightNotifier.moveDests, {
      Square.d3,
      Square.d4,
    });
    await t.tapAt(squareAt(t, 'd4'));
    await settle(t);
    expect(find.byKey(const Key('explore-strip')), findsOneWidget);
    expect(lineMove(t, 1), contains('d4'));
  });

  testWidgets('dragging a piece starts a line too', (t) async {
    await open(t);
    await t.tap(find.byKey(const Key('move-3')));
    await t.pumpAndSettle();
    await t.timedDragFrom(
      squareAt(t, 'b8'),
      squareAt(t, 'c6') - squareAt(t, 'b8'),
      const Duration(milliseconds: 300),
    );
    await settle(t);
    expect(find.byKey(const Key('explore-strip')), findsOneWidget);
    expect(lineMove(t, 1), contains('c6'));
  });

  testWidgets('the game move steps on; another move starts a line', (t) async {
    await open(t);
    await t.tap(find.byKey(const Key('move-2'))); // after 1... e5
    await t.pumpAndSettle();
    final game = ParsedGame.fromPgn(realGamePgn);

    // The game's own 2. Qh5: just the next move of the game.
    await move(t, game.plies[2].move.uci);
    expect(find.byKey(const Key('explore-strip')), findsNothing);
    expect(fen(t), game.plies[2].fenAfter);

    // Back one, and something else: a line.
    await t.tap(find.byKey(const Key('prev')));
    await t.pumpAndSettle();
    await move(t, 'g1f3');
    expect(find.byKey(const Key('explore-strip')), findsOneWidget);
    expect(lineMove(t, 1), contains('f3'));
  });

  testWidgets('To game comes back to the exact move left from', (t) async {
    await open(t);
    await t.tap(find.byKey(const Key('move-3')));
    await t.pumpAndSettle();
    final before = fen(t);
    final title = plainOf(
      t.widget<Text>(find.byKey(const Key('review-title'))),
    );

    await move(t, 'b8c6');
    expect(fen(t), isNot(before));

    await t.tap(find.byKey(const Key('explore-back-to-game')));
    await settle(t);
    expect(find.byKey(const Key('explore-strip')), findsNothing);
    expect(fen(t), before);
    expect(
      plainOf(t.widget<Text>(find.byKey(const Key('review-title')))),
      title,
    );
  });

  testWidgets('with Engine replies off, nothing answers; the switch is kept', (
    t,
  ) async {
    await open(t);
    await startLine(t);
    await t.tap(find.byKey(const Key('explore-engine-replies')));
    await settle(t);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(GameViewerReplies.key), isFalse);

    final n = lineLength();
    // Black to move: play a black move ourselves, and nobody answers.
    final pos = Chess.fromSetup(Setup.parseFen(fen(t)));
    final m = [
      for (final from in pos.legalMoves.keys)
        for (final to in pos.legalMoves[from]!.squares)
          NormalMove(from: from, to: to).uci,
    ]..sort();
    await move(t, m.first);
    expect(lineLength(), n + 1);
  });

  testWidgets('Play best plays the engine move; Back takes the pair back', (
    t,
  ) async {
    await open(t);
    await startLine(t);
    expect(lineLength(), 2);

    await t.tap(find.byKey(const Key('explore-play-best')));
    await settle(t);
    expect(lineLength(), 4); // my best move and the engine's reply
    // One engine for the game's analysis, one for the whole line.
    expect(engines, 2);

    await t.tap(find.byKey(const Key('explore-prev')));
    await settle(t);
    // Back to after the first pair: two moves are still in the line, but
    // the board shows the position after them.
    final again = fen(t);
    await t.tap(find.byKey(const Key('explore-next')));
    await settle(t);
    expect(fen(t), isNot(again));
  });

  testWidgets('exploring saves nothing to the analysis cache', (t) async {
    await open(t);
    final saves = cache.saves;
    await startLine(t);
    await t.tap(find.byKey(const Key('explore-play-best')));
    await settle(t);
    expect(cache.saves, saves);
  });

  testWidgets('reduced motion: the engine answers at once', (t) async {
    await open(t, reduced: true);
    await startLine(t);
    expect(lineLength(), 2);
  });

  testWidgets('a line keeps the board, so the first move slides', (t) async {
    await open(t);
    Element kept(Type type) => t.element(find.byType(type));
    for (final size in const [Size(390, 844), Size(844, 390)]) {
      t.view.physicalSize = size * 3;
      await t.pumpAndSettle();
      final before = [kept(Chessboard), kept(EvalBar)];
      await startLine(t);
      expect([kept(Chessboard), kept(EvalBar)], before, reason: '$size, line');
      await t.tap(find.byKey(const Key('explore-back-to-game')));
      await t.pumpAndSettle();
      expect([kept(Chessboard), kept(EvalBar)], before, reason: '$size, game');
    }
  });

  testWidgets('the board stays in place when a line starts', (t) async {
    await open(t);
    await t.tap(find.byKey(const Key('move-3')));
    await t.pumpAndSettle();
    final rect = t.getRect(find.byType(Chessboard));
    await move(t, 'b8c6');
    expect(t.getRect(find.byType(Chessboard)), rect);
  });

  testWidgets('the badge sits on the move played, flipped or not, and in a '
      'line only on your own moves', (t) async {
    await open(t);
    await t.tap(find.byKey(const Key('move-4'))); // 2... Nh6
    await t.pumpAndSettle();
    final badge = find.byKey(const Key('board-badge'));
    final rect = t.getRect(find.byType(Chessboard));
    // h6 is on the right edge: pushed back inside.
    expect(t.getRect(badge).right, closeTo(rect.right, .01));
    await t.tap(find.byKey(const Key('flip-board')));
    await t.pumpAndSettle();
    // Now h is the first file: the corner between h and g.
    expect(t.getCenter(badge).dx, closeTo(rect.left + rect.width / 8, .01));
    await t.tap(find.byKey(const Key('flip-board')));
    await t.pumpAndSettle();

    await startLine(t);
    expect(badge, findsNothing, reason: 'the engine answered last');
    await t.tap(find.byKey(const Key('explore-move-1')));
    await settle(t);
    expect(badge, findsOneWidget, reason: 'my own move');
  });
}
