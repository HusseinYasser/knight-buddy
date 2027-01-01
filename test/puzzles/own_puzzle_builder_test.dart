import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/learning/game_profile.dart';
import 'package:knight_buddy/learning/mistake_tag.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/puzzles/own_puzzle_builder.dart';
import 'package:knight_buddy/puzzles/puzzle.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';

import '../coach/real_game_fixture.dart';

/// White mates with Ra8# (back rank); instead the user played Kf1.
const _backRank = '6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1';

/// Two rooks: 1.Rb7 Kg8 2.Ra8# is a forced mate in two.
const _ladder = '7k/8/8/8/8/8/R7/1R4K1 w - - 0 1';

/// White to move, level material, both kings safe.
const _quiet = '4k3/8/8/8/8/8/4P3/R3K3 w - - 0 1';

FlaggedMove flagged({
  String fen = _backRank,
  String played = 'g1f1',
  String? best = 'a1a8',
  List<String> pv = const ['a1a8'],
  int loss = 1000,
  double winLoss = 0.5,
  MoveQuality quality = MoveQuality.blunder,
  bool isMiss = false,
  List<MistakeTag> tags = const [MistakeTag.missedMate],
  int? evalBefore = 1000,
  int? mateIn = 1,
  Side color = Side.white,
  int ply = 21,
  bool? explained,
}) => FlaggedMove(
  explained: explained,
  gameId: 'game-1',
  ply: ply,
  fenBefore: fen,
  playedUci: played,
  bestUci: best,
  pv: pv,
  evalBeforeCp: evalBefore,
  mateIn: mateIn,
  evalLossCp: loss,
  winLoss: winLoss,
  quality: quality,
  isMiss: isMiss,
  tags: tags,
  phase: GamePhase.middlegame,
  color: color,
  timestamp: 1000,
);

void main() {
  group('accepted', () {
    test('a missed mate in one becomes a one-move puzzle', () {
      final p = puzzleFromMistake(
        flagged(isMiss: true),
        opponent: 'bob',
        pgn: '1. e4 *',
      )!;
      expect(p.id, 'game-1#21');
      expect(p.fen, _backRank);
      expect(p.solution, ['a1a8']);
      expect(p.mateIn, 1);
      expect(p.side, Side.white);
      expect(p.userMoves, 1);
      expect(p.source, PuzzleSource.own);
      expect(p.opponent, 'bob');
      expect(p.pgn, '1. e4 *');
      expect(p.playedUci, 'g1f1');
      expect(p.playedSan, 'Kf1');
      expect(p.verdict, 'miss');
    });

    test('a miss that threw the game away is a blunder, as in reviews', () {
      Puzzle p(double loss) => puzzleFromMistake(
        flagged(isMiss: true, winLoss: loss, evalBefore: 300, mateIn: null),
      )!;
      expect(p(0.6).verdict, 'blunder');
      expect(p(0.2).verdict, 'miss');
    });

    test('a forced mate in two keeps the whole line', () {
      final p = puzzleFromMistake(
        flagged(
          fen: _ladder,
          played: 'g1f1',
          best: 'b1b7',
          pv: const ['b1b7', 'h8g8', 'a2a8'],
          mateIn: 2,
        ),
      )!;
      expect(p.solution, ['b1b7', 'h8g8', 'a2a8']);
      expect(p.mateIn, 2);
      expect(p.userMoves, 2);
    });

    test('a mating line that does not end in mate is cut to one move', () {
      final p = puzzleFromMistake(
        flagged(
          fen: _ladder,
          best: 'b1b7',
          // The last move is not mate: a damaged or truncated line.
          pv: const ['b1b7', 'h8g8', 'a2a7'],
          mateIn: 2,
        ),
      )!;
      expect(p.solution, ['b1b7']);
      expect(p.mateIn, isNull);
    });

    test('an illegal move inside the line cuts it to one move', () {
      final p = puzzleFromMistake(
        flagged(
          fen: _ladder,
          best: 'b1b7',
          pv: const ['b1b7', 'h8h1', 'a2a8'],
          mateIn: 2,
        ),
      )!;
      expect(p.solution, ['b1b7']);
    });

    test('a long mate is a one-move puzzle, with no "mate in" promise', () {
      final p = puzzleFromMistake(
        flagged(
          fen: _ladder,
          best: 'b1b7',
          pv: const ['b1b7', 'h8g8', 'a2a8', 'g8h7', 'a8a7'],
          mateIn: 5,
        ),
      )!;
      expect(p.solution, ['b1b7']);
      expect(p.mateIn, isNull);
    });

    test('a hanging-piece blunder with a big loss is a puzzle', () {
      final p = puzzleFromMistake(
        flagged(
          fen: _quiet,
          played: 'e2e4',
          best: 'a1a8',
          pv: const ['a1a8'],
          loss: 320,
          tags: const [MistakeTag.hangingPiece],
          evalBefore: 40,
          mateIn: null,
        ),
      )!;
      expect(p.solution, ['a1a8']);
      expect(p.mateIn, isNull);
      expect(p.tags, [MistakeTag.hangingPiece]);
    });

    test('an old record with no line and no evaluation still works', () {
      final p = puzzleFromMistake(
        flagged(
          fen: _quiet,
          best: 'a1a8',
          pv: const [],
          loss: 400,
          tags: const [MistakeTag.hangingPiece],
          evalBefore: null,
          mateIn: null,
        ),
      )!;
      expect(p.solution, ['a1a8']);
    });

    test('a mistake with a very large loss is clear enough', () {
      expect(
        judgeMistake(
          flagged(
            fen: _quiet,
            quality: MoveQuality.mistake,
            loss: 300,
            tags: const [MistakeTag.other],
            evalBefore: 50,
            mateIn: null,
          ),
        ),
        PuzzleVerdict.accepted,
      );
    });

    test('black to move: the puzzle is from black\'s side', () {
      const fen = 'r5k1/5ppp/8/8/8/8/8/6K1 b - - 0 1';
      final p = puzzleFromMistake(
        flagged(
          fen: fen,
          played: 'g8h8',
          best: 'a8a1',
          pv: const ['a8a1'],
          color: Side.black,
        ),
      )!;
      expect(p.side, Side.black);
    });
  });

  group('a line that wins something is played to that point', () {
    List<String> solution(
      String fen,
      List<String> pv, {
      required String played,
      required int cp,
      int? mateIn,
    }) => puzzleFromMistake(
      flagged(
        fen: fen,
        played: played,
        best: pv.first,
        pv: pv,
        loss: 400,
        tags: const [MistakeTag.other],
        evalBefore: cp,
        mateIn: mateIn,
      ),
    )!.solution;

    const fork = 'r3k3/8/8/1N6/8/8/8/4K3 w - - 0 1';

    test('a fork: the check, then the rook', () {
      expect(
        solution(
          fork,
          // The engine's line goes on; the puzzle does not.
          ['b5c7', 'e8d7', 'c7a8', 'd7c6', 'e1e2'],
          played: 'b5a3',
          cp: 300,
        ),
        ['b5c7', 'e8d7', 'c7a8'],
      );
    });

    test('three moves at most', () {
      const fen =
          'r3k2r/1pq2pp1/p1bb1n2/3pN3/P3P2p/2BP3P/2P1QPP1/RN2R1K1 w kq - 0 21';
      const line = ['e5c6', 'd5e4', 'c3f6', 'g7f6', 'e2e4'];
      expect(
        solution(fen, [...line, 'e8f8', 'c6d4'], played: 'g1f1', cp: 458),
        line,
      );
    });

    test('a pawn that promotes', () {
      expect(
        solution(
          '7k/8/1P6/8/8/8/8/K5n1 w - - 0 1',
          ['b6b7', 'h8g7', 'b7b8q', 'g7f7'],
          played: 'a1a2',
          cp: 700,
        ),
        ['b6b7', 'h8g7', 'b7b8q'],
      );
    });

    test('a reply that only settles the win is not asked for', () {
      // Rxa8 takes the knight back: a rook for a knight, one reply later.
      final p = puzzleFromMistake(
        flagged(
          fen: 'r3k2r/8/8/1N6/8/8/8/1R2K1R1 w - - 0 1',
          played: 'b5a3',
          best: 'b5c7',
          pv: const ['b5c7', 'e8d7', 'c7a8', 'h8a8', 'g1g7'],
          tags: const [MistakeTag.missedFork],
          evalBefore: 500,
          mateIn: null,
        ),
      )!;
      expect(p.solution, ['b5c7', 'e8d7', 'c7a8']);
      expect(p.mistake!.reason!.followUp, ['e8d7', 'c7a8', 'h8a8']);
    });

    test('winning one pawn is not played out', () {
      expect(
        solution(
          '8/8/p7/1p3k2/P2Pb2p/1P1pR3/5P2/6K1 w - - 2 53',
          ['f2f3', 'e4d5', 'e3d3', 'b5b4', 'a4a5', 'f5g5', 'g1h2'],
          played: 'e3e1',
          cp: 257,
        ),
        ['f2f3'],
      );
    });

    test('taking back at the end is shown, not asked for', () {
      final p = puzzleFromMistake(
        flagged(
          fen: 'r2q1rk1/2p1bppp/p7/n3p3/8/1BPP1b1P/P4PP1/R1BQ1RK1 w - - 0 15',
          played: 'c1b2',
          best: 'd1f3',
          pv: const ['d1f3', 'a5b3', 'a2b3', 'c7c5', 'f1e1', 'd8d6', 'f3f5'],
          loss: 400,
          tags: const [MistakeTag.other],
          evalBefore: 24,
          mateIn: null,
        ),
      )!;
      expect(p.solution, ['d1f3']);
      expect(p.mistake!.reason!.followUp, ['a5b3', 'a2b3']);
    });

    test('a quiet move on the way: only the first move is asked for', () {
      expect(
        solution(
          'r1bqk2r/pp2bppp/2n5/1N1np3/8/3Q4/PPP1BPPP/RNB2RK1 w kq - 2 10',
          ['d3d5', 'e8g8', 'd5d1', 'd8d1', 'e2d1'],
          played: 'e2f3',
          cp: 300,
        ),
        ['d3d5'],
      );
    });

    test('nothing won, no line or a damaged one: one move', () {
      List<String> s(List<String> pv, {int cp = 300}) => puzzleFromMistake(
        flagged(
          fen: fork,
          played: 'b5a3',
          best: 'b5c7',
          pv: pv,
          tags: const [MistakeTag.missedFork],
          evalBefore: cp,
          mateIn: null,
        ),
      )!.solution;
      expect(s(const []), ['b5c7']);
      expect(s(const ['b5c7', 'e8d7', 'c7e6']), ['b5c7']);
      expect(s(const ['b5c7', 'e8e1', 'c7a8']), ['b5c7']);
      // The engine does not believe in the win.
      expect(s(const ['b5c7', 'e8d7', 'c7a8'], cp: -190), ['b5c7']);
    });
  });

  group('rejected', () {
    PuzzleVerdict verdict(FlaggedMove m) => judgeMistake(m);

    test('a move that nothing on the board explains', () {
      FlaggedMove quiet({bool? explained}) => flagged(
        fen: _quiet,
        played: 'e1f1',
        best: 'a1a7',
        pv: const ['a1a7'],
        tags: const [MistakeTag.other],
        evalBefore: 400,
        loss: 400,
        mateIn: null,
        explained: explained,
      );
      expect(verdict(quiet(explained: false)), PuzzleVerdict.unexplained);
      expect(verdict(quiet(explained: true)), PuzzleVerdict.accepted);
      // Records from before there were reasons keep their puzzles.
      expect(verdict(quiet()), PuzzleVerdict.accepted);
      // A short missed mate explains itself.
      expect(verdict(flagged(explained: false)), PuzzleVerdict.accepted);
    });

    test('an inaccuracy is not a puzzle', () {
      expect(
        verdict(flagged(quality: MoveQuality.inaccuracy, tags: const [])),
        PuzzleVerdict.notSerious,
      );
    });

    test('a small loss is not a puzzle', () {
      expect(
        verdict(
          flagged(
            loss: 90,
            quality: MoveQuality.mistake,
            tags: const [MistakeTag.other],
            mateIn: null,
          ),
        ),
        PuzzleVerdict.smallLoss,
      );
    });

    test('no best move, or the best move was played', () {
      expect(verdict(flagged(best: null)), PuzzleVerdict.noBestMove);
      expect(verdict(flagged(best: 'g1f1')), PuzzleVerdict.noBestMove);
    });

    test('a best move that is not legal is rejected', () {
      expect(verdict(flagged(best: 'a1b2')), PuzzleVerdict.illegal);
      expect(verdict(flagged(fen: 'nonsense')), PuzzleVerdict.illegal);
    });

    test('the wrong side to move is rejected', () {
      expect(verdict(flagged(color: Side.black)), PuzzleVerdict.illegal);
    });

    test('already winning by a huge margin is not a puzzle', () {
      expect(
        verdict(
          flagged(
            fen: _quiet,
            best: 'a1a8',
            loss: 400,
            tags: const [MistakeTag.hangingPiece],
            evalBefore: 950,
            mateIn: null,
          ),
        ),
        PuzzleVerdict.alreadyWinning,
      );
    });

    test('a mate is a puzzle even though the position was winning', () {
      expect(verdict(flagged(evalBefore: 1000)), PuzzleVerdict.accepted);
    });

    test('already lost with the best move too is not a puzzle', () {
      expect(
        verdict(
          flagged(
            fen: _quiet,
            best: 'a1a8',
            loss: 400,
            tags: const [MistakeTag.hangingPiece],
            evalBefore: -450,
            mateIn: null,
          ),
        ),
        PuzzleVerdict.alreadyLost,
      );
    });
  });

  group('storing and reading back', () {
    test('the new fields survive JSON, and old records still read', () {
      final m = flagged(pv: const ['a1a8']);
      final back = FlaggedMove.fromJson(m.toJson())!;
      expect(back.pv, ['a1a8']);
      expect(back.evalBeforeCp, 1000);
      expect(back.mateIn, 1);

      final old = m.toJson()
        ..remove('v')
        ..remove('e')
        ..remove('m');
      final read = FlaggedMove.fromJson(old)!;
      expect(read.pv, isEmpty);
      expect(read.evalBeforeCp, isNull);
      expect(read.mateIn, isNull);
    });

    test('ParsedGame.toPgn reads back to the same game', () {
      final game = ParsedGame.fromPgn(realGamePgn);
      final back = ParsedGame.fromPgn(game.toPgn());
      expect(
        [for (final p in back.plies) p.san],
        [for (final p in game.plies) p.san],
      );
      expect(back.white, 'testopponent');
      expect(back.black, 'TestPlayerTwo');
    });
  });

  group('the real game', () {
    final game = ParsedGame.fromPgn(realGamePgn);
    final profile = buildGameProfile(
      game: game,
      evals: realGameEvals(),
      user: Side.black,
    );

    test('the profile keeps the engine line, the opponent and the PGN', () {
      expect(profile.opponent, 'testopponent');
      expect(profile.pgn, isNotNull);
      final nh6 = profile.flagged.firstWhere((m) => m.ply == 4);
      expect(nh6.pv.first, nh6.bestUci);
      expect(nh6.evalBeforeCp, isNotNull);
    });

    test('which of the user\'s flagged moves become puzzles', () {
      final verdicts = {
        for (final m in profile.flagged) m.ply: judgeMistake(m),
      };
      // ignore: avoid_print
      print('real game verdicts: $verdicts');
      // 4...Nh6 hung the e5 pawn and cost a lot: a puzzle.
      expect(verdicts[4], PuzzleVerdict.accepted);
    });

    test('a mistake too slight to have a clear answer is no puzzle', () {
      FlaggedMove slip(int cp, double winLoss, List<MistakeTag> tags) =>
          flagged(
            loss: cp,
            winLoss: winLoss,
            quality: MoveQuality.mistake,
            tags: tags,
            evalBefore: 100,
            mateIn: null,
          );
      const capture = [MistakeTag.missedCapture];
      const other = [MistakeTag.other];
      // Mistakes start at 10 points of winning chances; puzzles need 15.
      expect(judgeMistake(slip(160, 0.12, other)), PuzzleVerdict.smallLoss);
      expect(judgeMistake(slip(120, 0.11, capture)), PuzzleVerdict.smallLoss);
      expect(judgeMistake(slip(140, 0.16, other)), PuzzleVerdict.smallLoss);
      expect(judgeMistake(slip(170, 0.16, other)), PuzzleVerdict.accepted);
      expect(judgeMistake(slip(140, 0.16, capture)), PuzzleVerdict.accepted);
    });

    test('the puzzle from 4...Nh6 asks for the engine move', () {
      final puzzles = ownPuzzles([profile]);
      final p = puzzles.firstWhere((p) => p.ply == 4);
      expect(p.side, Side.black);
      expect(p.opponent, 'testopponent');
      expect(p.solution.length, 1);
      expect(p.playedSan, 'Nh6');
      expect(p.verdict, 'blunder');
      expect(p.pgn, isNotNull);
    });
  });
}
