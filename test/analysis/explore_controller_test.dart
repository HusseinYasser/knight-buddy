import 'package:knight_buddy/analysis/explore_controller.dart';
import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/analysis/opening_book.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/engine/uci_engine.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/fake_engine.dart';

/// The position part of a FEN (no move counters), to look up scripted
/// answers whatever the clocks say.
String key(String fen) => fen.split(' ').take(4).join(' ');

/// An engine that, for every position, recommends [best] when it has an
/// answer scripted, else the first legal move in UCI order; the score is
/// [cp] (from the side to move) when scripted, else 0.
FakeEngine scriptedEngine({
  Map<String, String> best = const {},
  Map<String, int> cp = const {},
  List<String>? searched,
}) => FakeEngine(
  onGo: (fen) {
    searched?.add(fen);
    final pos = Chess.fromSetup(Setup.parseFen(fen));
    final moves = [
      for (final from in pos.legalMoves.keys)
        for (final to in pos.legalMoves[from]!.squares)
          NormalMove(from: from, to: to).uci,
    ]..sort();
    final b = best[key(fen)] ?? (moves.isEmpty ? '(none)' : moves.first);
    final s = cp[key(fen)] ?? 0;
    return ['info depth 14 multipv 1 score cp $s pv $b', 'bestmove $b'];
  },
);

final game = ParsedGame.fromPgn('1. e4 e5 2. Nf3 Nc6 *');

String fenAfter(List<String> sans, {String? from}) {
  Position pos = from == null
      ? Chess.initial
      : Chess.fromSetup(Setup.parseFen(from));
  for (final san in sans) {
    pos = pos.play(pos.parseSan(san)!);
  }
  return pos.fen;
}

ExploreController explore({
  int at = 2,
  FakeEngine? engine,
  bool replies = true,
  Future<UciEngine> Function()? start,
}) {
  final e = engine ?? scriptedEngine();
  final c = ExploreController(
    game: game,
    baseIndex: at,
    gameEvals: List.filled(game.plies.length + 1, null),
    startEngine: start ?? () async => e,
    engineReplies: replies,
    replyPause: Duration.zero,
    book: const OpeningBook.empty(),
  );
  addTearDown(c.dispose);
  return c..start();
}

Move san(ExploreController c, String s) => c.position.parseSan(s)!;

void main() {
  test('a move of the user starts the line; the engine replies', () async {
    final c = explore();
    expect(c.fen, game.plies[1].fenAfter);
    expect(c.play(san(c, 'Bc4')), isTrue);
    await pumpEventQueue();
    expect(c.line, hasLength(2));
    expect(c.line.first.ply.san, 'Bc4');
    expect(c.line.first.byEngine, isFalse);
    expect(c.line.last.byEngine, isTrue);
    expect(c.cursor, 2);
    expect(c.position.turn, Side.white);
  });

  test('with Engine replies off the user moves both sides', () async {
    final c = explore(replies: false);
    c.play(san(c, 'Bc4'));
    await pumpEventQueue();
    expect(c.line, hasLength(1));
    expect(c.position.turn, Side.black);
    expect(c.play(san(c, 'Nf6')), isTrue);
    await pumpEventQueue();
    expect(c.line.map((m) => m.ply.san), ['Bc4', 'Nf6']);
  });

  test('turning replies off cancels a reply on its way', () async {
    final c = explore(engine: scriptedEngine());
    c.replyPause = const Duration(seconds: 5);
    c.play(san(c, 'Bc4'));
    await pumpEventQueue();
    c.engineReplies = false;
    await pumpEventQueue();
    expect(c.line, hasLength(1));
  });

  test('Play best plays the engine move for the side to move', () async {
    final base = game.plies[1].fenAfter;
    final c = explore(
      engine: scriptedEngine(best: {key(base): 'g1f3'}),
      replies: false,
    );
    await pumpEventQueue();
    expect(c.bestMove?.uci, 'g1f3');
    expect(c.playBest(), isTrue);
    expect(c.line.single.ply.san, 'Nf3');
  });

  test('Back takes back the move and the reply together', () async {
    final c = explore();
    c.play(san(c, 'Bc4'));
    await pumpEventQueue();
    expect(c.cursor, 2);
    c.back();
    expect(c.cursor, 0);
    c.forward();
    expect(c.cursor, 2);
    // With replies off, one move at a time.
    c.engineReplies = false;
    c.back();
    expect(c.cursor, 1);
  });

  test('a move from earlier in the line cuts the rest', () async {
    final c = explore(replies: false);
    c.play(san(c, 'Bc4'));
    c.play(san(c, 'Nf6'));
    c.play(san(c, 'd3'));
    c.goTo(1);
    c.play(san(c, 'Bc5'));
    expect(c.line.map((m) => m.ply.san), ['Bc4', 'Bc5']);
    expect(c.cursor, 2);
  });

  test('a losing move is judged like a game move', () async {
    final base = game.plies[1].fenAfter;
    final after = fenAfter(['Qh5'], from: base);
    // Before: equal. After Qh5 (made up): Black is up 6 pawns.
    final c = explore(
      engine: scriptedEngine(
        best: {key(base): 'g1f3'},
        cp: {key(base): 0, key(after): 600},
      ),
      replies: false,
    );
    c.play(san(c, 'Qh5'));
    await pumpEventQueue();
    final r = c.review!;
    expect(r.quality, MoveQuality.blunder);
    expect(r.mover, Side.white);
    expect(r.playedSan, 'Qh5');
    expect(c.lineGame.plies[r.ply - 1].san, 'Qh5');
  });

  test('a mate in the line says who won', () async {
    final c = explore(at: 0, replies: false);
    for (final m in ['f3', 'e5', 'g4', 'Qh4#']) {
      c.play(san(c, m));
    }
    await pumpEventQueue();
    expect(c.gameOver, 'Checkmate. Black wins.');
    expect(c.bestMove, isNull);
    expect(c.eval!.score, const Score.checkmate(Side.black));
    // The last move gets its verdict too, although nothing before it had been
    // looked at yet.
    expect(c.review!.playedSan, 'Qh4#');
  });

  test('a draw in the line is level', () async {
    const ends = {
      // position, last move
      '7k/8/6K1/8/8/8/8/5Q2 w - - 0 1': 'Qf7', // stalemate
      '7k/8/8/8/8/8/6p1/7K w - - 0 1': 'Kxg2', // only the kings are left
      '7k/8/8/8/8/8/8/R6K w - - 99 80': 'Ra2', // fifty moves
    };
    for (final MapEntry(key: fen, value: move) in ends.entries) {
      final c = ExploreController(
        game: ParsedGame.fromPgn('[FEN "$fen"]\n\n1. $move *'),
        baseIndex: 0,
        gameEvals: [null, null],
        startEngine: () async => scriptedEngine(cp: {key(fen): 900}),
        replyPause: Duration.zero,
      );
      addTearDown(c.dispose);
      c.play(san(c, move));
      await pumpEventQueue();
      expect(c.gameOver, isNotNull, reason: move);
      expect(c.eval!.score, const Score.cp(0), reason: move);
      expect(c.replyPending, isFalse, reason: move);
      expect(c.line, hasLength(1), reason: move);
    }
  });

  test('no engine: a calm message, the line still works', () async {
    final c = explore(start: () async => throw const EngineException('x'));
    c.play(san(c, 'Bc4'));
    await pumpEventQueue();
    expect(c.engineError, 'Engine not available');
    expect(c.line, hasLength(1)); // no reply without an engine
    expect(c.replyPending, isFalse); // so the board is not locked
    expect(c.play(san(c, 'Nf6')), isTrue);
    expect(c.replyPending, isFalse);
  });

  test('an illegal move is refused', () {
    final c = explore();
    expect(c.play(NormalMove(from: Square.e2, to: Square.e5)), isFalse);
    expect(c.line, isEmpty);
  });

  test('one search at a time, and the board first', () async {
    final searched = <String>[];
    final c = explore(engine: scriptedEngine(searched: searched));
    await pumpEventQueue();
    expect(searched.first, c.baseFen);
    expect(c.thinking, isFalse);
  });

  test("the engine's replies get no verdict", () async {
    final c = explore();
    c.play(san(c, 'Bc4'));
    await pumpEventQueue();
    expect(c.line.last.byEngine, isTrue);
    expect(c.review, isNull);
    expect(c.lineReviews[c.ply], isNull);
    c.back();
    c.forward();
    c.engineReplies = false;
    c.back(); // now on the user's own move
    expect(c.review, isNotNull);
  });

  test('the line game is numbered like the game', () {
    final c = explore(replies: false);
    c.play(san(c, 'Bc4'));
    c.play(san(c, 'Nf6'));
    final g = c.lineGame;
    expect(g.plies.map((p) => p.san), ['e4', 'e5', 'Bc4', 'Nf6']);
    expect(g.plies.map((p) => p.ply), [1, 2, 3, 4]);
    expect(c.ply, 4);
    expect(c.firstPly, 3);
  });
}
