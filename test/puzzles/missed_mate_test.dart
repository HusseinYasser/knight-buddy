import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/analysis/opening_book.dart';
import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/learning/game_profile.dart';
import 'package:knight_buddy/learning/mistake_tag.dart';
import 'package:knight_buddy/learning/profile_stats.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/puzzles/own_puzzle_builder.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';

const _fen = '6k1/5ppp/8/8/8/8/5PPP/R2Q2K1 w - - 0 1';

PositionEval _eval(String fen, Score score, List<String> pv) => PositionEval(
  fen: fen,
  bestMove: pv.firstOrNull,
  lines: [EngineLine(multipv: 1, depth: 14, score: score, pv: pv)],
);

/// White, a queen and rook up, plays [san] where Ra8 or Qd8 is mate at once.
GameProfile _profile(String san, Score before, Score after) {
  final game = ParsedGame.fromPgn(
    '[White "me"]\n[Black "you"]\n[SetUp "1"]\n[FEN "$_fen"]\n\n1. $san *',
  );
  return buildGameProfile(
    game: game,
    evals: [
      _eval(_fen, before, ['a1a8']),
      _eval(game.plies.first.fenAfter, after, const []),
    ],
    user: Side.white,
    id: 'g',
    book: const OpeningBook.empty(),
  );
}

void main() {
  test('a missed mate in a won game is a puzzle, but not a mistake', () {
    final p = _profile('h3', const Score.mate(1), const Score.cp(1500));
    expect(p.flagged, isEmpty);
    expect(p.missedMates, hasLength(1));
    expect(p.counts!.mistake + p.counts!.blunder + p.counts!.miss, 0);
    final stats = ProfileStats.compute([p]);
    expect(stats.seriousMoves, 0);
    expect(stats.flaggedMoves, 0);
    expect(stats.tags, isEmpty);

    // Also after being saved and loaded.
    final puzzle = ownPuzzles([GameProfile.fromJson(p.toJson())!]).single;
    expect(puzzle.solution, ['a1a8']);
    expect(puzzle.mateIn, 1);
    expect(puzzle.playedSan, 'h3');
    expect(puzzle.verdict, 'missed checkmate');
    expect(puzzle.pgn, isNotNull);
  });

  test('still mating, or mating another way, missed nothing', () {
    for (final (san, after) in [
      ('h3', const Score.mate(2)),
      ('Qd8#', const Score.checkmate(Side.white)),
    ]) {
      final p = _profile(san, const Score.mate(1), after);
      expect(p.missedMates, isEmpty, reason: san);
      expect(ownPuzzles([p]), isEmpty, reason: san);
    }
  });

  test('a long mate is not an easy one', () {
    final p = _profile('h3', const Score.mate(4), const Score.cp(1500));
    expect(p.missedMates, isEmpty);
  });

  test('a missed short mate counts whatever the move was rated', () {
    PuzzleVerdict judge(int mateIn) => judgeMistake(
      FlaggedMove(
        gameId: 'g',
        ply: 1,
        fenBefore: _fen,
        playedUci: 'h2h3',
        bestUci: 'a1a8',
        evalLossCp: 100,
        winLoss: 0.06,
        quality: MoveQuality.inaccuracy,
        isMiss: false,
        tags: const [MistakeTag.missedMate],
        phase: GamePhase.endgame,
        color: Side.white,
        timestamp: 0,
        evalBeforeCp: 1000,
        mateIn: mateIn,
      ),
    );
    expect(judge(1), PuzzleVerdict.accepted);
    expect(judge(3), PuzzleVerdict.accepted);
    expect(judge(4), PuzzleVerdict.notSerious);
  });

  test('records saved before this still load', () {
    final json = _profile(
      'h3',
      const Score.mate(1),
      const Score.cp(1500),
    ).toJson()..remove('mm');
    expect(GameProfile.fromJson(json)!.missedMates, isEmpty);
  });
}
