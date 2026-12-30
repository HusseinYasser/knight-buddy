import 'package:knight_buddy/analysis/game_analysis_controller.dart';
import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/coach/coach_request.dart';
import 'package:knight_buddy/coach/san_line.dart';
import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

PositionEval evalAt(String fen, Score score, List<String> pv) => PositionEval(
  fen: fen,
  bestMove: pv.isEmpty ? null : pv.first,
  depth: 14,
  lines: [EngineLine(multipv: 1, depth: 14, score: score, pv: pv)],
);

void main() {
  group('uciLineToSan', () {
    const start = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';

    test('converts a line and numbers it', () {
      final san = uciLineToSan(start, ['e2e4', 'e7e5', 'g1f3', 'b8c6']);
      expect(san, ['e4', 'e5', 'Nf3', 'Nc6']);
      expect(
        formatSanLine(san, fullmove: 1, turn: Side.white),
        '1. e4 e5 2. Nf3 Nc6',
      );
    });

    test('a line starting with Black gets the dots', () {
      expect(
        formatSanLine(['e5', 'Nf3'], fullmove: 1, turn: Side.black),
        '1... e5 2. Nf3',
      );
    });

    test('stops at an illegal move and at maxPlies', () {
      expect(uciLineToSan(start, ['e2e4', 'e2e4', 'e7e5']), ['e4']);
      expect(uciLineToSan(start, ['e2e4', 'e7e5', 'g1f3'], maxPlies: 2), [
        'e4',
        'e5',
      ]);
    });

    test('understands the engine\'s castling notation', () {
      const fen = 'r3k2r/pppppppp/8/8/8/8/PPPPPPPP/R3K2R w KQkq - 0 1';
      expect(uciLineToSan(fen, ['e1g1']), ['O-O']);
    });

    test('bad FEN gives an empty line', () {
      expect(uciLineToSan('nonsense', ['e2e4']), isEmpty);
    });
  });

  group('CoachRequest.fromAnalysis', () {
    late ParsedGame game;
    late List<PositionEval?> evals;

    setUp(() {
      game = ParsedGame.fromPgn('1. e4 e5 2. Nf3 Nc6 3. Bb5 *');
      final fens = [game.startFen, for (final p in game.plies) p.fenAfter];
      evals = [
        evalAt(fens[0], const Score.cp(30), ['e2e4', 'e7e5']),
        evalAt(fens[1], const Score.cp(-30), ['e7e5', 'g1f3']),
        evalAt(fens[2], const Score.cp(30), ['g1f3', 'b8c6', 'f1b5']),
        evalAt(fens[3], const Score.cp(-25), ['b8c6', 'f1b5', 'a7a6']),
        evalAt(fens[4], const Score.cp(35), ['f1b5', 'g8f6']),
        null, // the last position isn't analyzed yet
      ];
    });

    test('White\'s move: label, lines and scores', () {
      final r = CoachRequest.fromAnalysis(game: game, evals: evals, ply: 3)!;
      expect(r.mover, Side.white);
      expect(r.moveLabel, '2. Nf3');
      expect(r.playedSan, 'Nf3');
      expect(r.playedUci, 'g1f3');
      expect(r.playedBest, isTrue);
      expect(r.bestMoveSan, 'Nf3');
      expect(r.bestLineText, '2. Nf3 Nc6 3. Bb5');
      // The played line is the move plus the engine's continuation after it.
      expect(r.playedLineText, '2. Nf3 Nc6 3. Bb5 a6');
      expect(r.scoreBefore, const Score.cp(30));
      expect(r.scoreAfter, const Score.cp(-25));
      expect(r.fenBefore, game.plies[1].fenAfter);
      expect(r.fenAfter, game.plies[2].fenAfter);
    });

    test('Black\'s move gets the dots', () {
      final r = CoachRequest.fromAnalysis(game: game, evals: evals, ply: 4)!;
      expect(r.mover, Side.black);
      expect(r.moveLabel, '2... Nc6');
    });

    test('the first move starts from the start position', () {
      final r = CoachRequest.fromAnalysis(game: game, evals: evals, ply: 1)!;
      expect(r.fenBefore, game.startFen);
      expect(r.moveLabel, '1. e4');
    });

    test('takes the review and rating it is given', () {
      const review = MoveReview(
        ply: 3,
        mover: Side.white,
        playedSan: 'Nf3',
        quality: MoveQuality.blunder,
        isMiss: true,
        winLoss: 0.4,
        bestWinChance: 0.9,
        playedWinChance: 0.5,
      );
      final r = CoachRequest.fromAnalysis(
        game: game,
        evals: evals,
        ply: 3,
        review: review,
        playerRating: 640,
      )!;
      expect(r.quality, MoveQuality.blunder);
      expect(r.isMiss, isTrue);
      expect(r.winLoss, 0.4);
      expect(r.playerRating, 640);
    });

    test('is null until both positions are analyzed, or out of range', () {
      expect(
        CoachRequest.fromAnalysis(game: game, evals: evals, ply: 5),
        isNull,
      );
      expect(
        CoachRequest.fromAnalysis(game: game, evals: evals, ply: 0),
        isNull,
      );
      expect(
        CoachRequest.fromAnalysis(game: game, evals: evals, ply: 6),
        isNull,
      );
    });

    test('fromController reads the live analysis', () {
      final controller = GameAnalysisController(
        game: game,
        startEngine: () async => throw StateError('not needed'),
      );
      addTearDown(controller.dispose);
      for (var i = 0; i < evals.length; i++) {
        controller.evals[i] = evals[i];
      }
      final r = CoachRequest.fromController(controller, 4, playerRating: 700)!;
      expect(r.moveLabel, '2... Nc6');
      expect(r.playerRating, 700);
      expect(CoachRequest.fromController(controller, 5), isNull);
    });
  });
}
