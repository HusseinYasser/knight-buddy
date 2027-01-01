import 'package:knight_buddy/coach/chess_facts.dart' show forkTargets;
import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/learning/mistake_tag.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

/// A flagged move in [fen], with the engine's verdict spelled out.
MoveContext ctx(
  String fen, {
  required String played,
  required String? best,
  String? reply,
  Side mover = Side.white,
  MoveQuality quality = MoveQuality.blunder,
  bool isMiss = false,
  Score before = const Score.cp(0),
  Score after = const Score.cp(-300),
  int ply = 59,
}) => MoveContext(
  ply: ply,
  mover: mover,
  fenBefore: fen,
  playedUci: played,
  quality: quality,
  isMiss: isMiss,
  scoreBefore: before,
  scoreAfter: after,
  bestUci: best,
  replyUci: reply,
);

void main() {
  group('hanging pieces', () {
    test('a knight moved to a square a pawn attacks, with no defender', () {
      // Nc3-b5?? and ...axb5.
      final tags = tagMistake(
        ctx(
          '4k3/8/p7/8/8/2N5/8/4K3 w - - 0 30',
          played: 'c3b5',
          best: 'e1d2',
          reply: 'a6b5',
        ),
      );
      expect(tags, [MistakeTag.hangingPiece]);
    });

    test('not when the piece is defended and the trade is even', () {
      // Nc3-e4 is attacked by the knight on c5 but defended by the d3 pawn.
      final tags = tagMistake(
        ctx(
          '4k3/8/8/2n5/8/2NP4/8/4K3 w - - 0 1',
          played: 'c3e4',
          best: 'e1d2',
          reply: 'c5e4',
        ),
      );
      expect(tags, isNot(contains(MistakeTag.hangingPiece)));
    });

    test('not when the move itself won back most of the piece', () {
      // Nxd5 takes a knight; ...exd5 is an even trade, not a hung piece.
      final tags = tagMistake(
        ctx(
          '4k3/8/4p3/3n4/8/2N5/8/4K3 w - - 0 1',
          played: 'c3d5',
          best: 'e1d2',
          reply: 'e6d5',
        ),
      );
      expect(tags, isNot(contains(MistakeTag.hangingPiece)));
    });

    test('a pawn left undefended against a queen', () {
      final tags = tagMistake(
        ctx(
          '4k3/8/8/4p2Q/8/8/8/4K3 b - - 0 1',
          played: 'e8d7',
          best: 'e5e4',
          reply: 'h5e5',
          mover: Side.black,
          quality: MoveQuality.mistake,
        ),
      );
      expect(tags, [MistakeTag.hangingPiece]);
    });

    test('a pawn that another pawn defends is not hanging', () {
      final tags = tagMistake(
        ctx(
          '4k3/8/3p4/4p2Q/8/8/8/4K3 b - - 0 1',
          played: 'e8d7',
          best: 'e5e4',
          reply: 'h5e5',
          mover: Side.black,
          quality: MoveQuality.mistake,
        ),
      );
      expect(tags, isNot(contains(MistakeTag.hangingPiece)));
    });

    test('not when the engine does not take the piece', () {
      final tags = tagMistake(
        ctx(
          '4k3/8/p7/8/8/2N5/8/4K3 w - - 0 30',
          played: 'c3b5',
          best: 'e1d2',
          reply: 'e8d7',
        ),
      );
      expect(tags, isNot(contains(MistakeTag.hangingPiece)));
    });
  });

  group('the queen', () {
    const fen = '4k3/8/2p5/3p4/8/8/3Q4/4K3 w - - 0 1';

    test('taking a defended pawn with the queen', () {
      final tags = tagMistake(
        ctx(fen, played: 'd2d5', best: 'e1f1', reply: 'c6d5'),
      );
      expect(tags, [MistakeTag.blunderedQueen]);
    });

    test('an inaccuracy never gets a tactical tag', () {
      final tags = tagMistake(
        ctx(
          fen,
          played: 'd2d5',
          best: 'e1f1',
          reply: 'c6d5',
          quality: MoveQuality.inaccuracy,
        ),
      );
      expect(tags, [MistakeTag.endgameSlip]);
    });
  });

  group('checkmate', () {
    test('missed: the engine had a forced mate and the move let it go', () {
      final tags = tagMistake(
        ctx(
          '6k1/5ppp/8/8/8/8/8/R3K3 w - - 0 1',
          played: 'e1d2',
          best: 'a1a8',
          before: const Score.mate(1),
          after: const Score.cp(500),
        ),
      );
      expect(tags, [MistakeTag.missedMate]);
    });

    test('still a mate, only slower: not a missed mate', () {
      final tags = tagMistake(
        ctx(
          '6k1/5ppp/8/8/8/8/8/R3K3 w - - 0 1',
          played: 'e1d2',
          best: 'a1a8',
          quality: MoveQuality.inaccuracy,
          before: const Score.mate(1),
          after: const Score.mate(3),
        ),
      );
      expect(tags, isNot(contains(MistakeTag.missedMate)));
    });

    test('allowed: the opponent can now force mate', () {
      final tags = tagMistake(
        ctx(
          'r5k1/5ppp/8/8/8/8/1R3PPP/6K1 w - - 0 1',
          played: 'b2b7',
          best: 'b2b1',
          after: const Score.mate(-1),
        ),
      );
      expect(tags, [MistakeTag.allowedMate]);
    });

    test('already being mated before the move: not "allowed"', () {
      final tags = tagMistake(
        ctx(
          'r5k1/5ppp/8/8/8/8/1R3PPP/6K1 w - - 0 1',
          played: 'b2b7',
          best: 'b2b1',
          before: const Score.mate(-2),
          after: const Score.mate(-1),
        ),
      );
      expect(tags, isNot(contains(MistakeTag.allowedMate)));
    });
  });

  group('captures', () {
    test('missed a rook that nobody defended', () {
      final tags = tagMistake(
        ctx(
          '4k3/8/8/3r4/8/8/3Q4/4K3 w - - 0 1',
          played: 'd2d3',
          best: 'd2d5',
          reply: 'd5a5',
        ),
      );
      expect(tags, [MistakeTag.missedCapture]);
    });

    test('a capture that only trades equal defended pieces is not "free"', () {
      // Qxd5 would lose the queen to the c6 pawn: the best move is elsewhere.
      final tags = tagMistake(
        ctx(
          '4k3/8/2p5/3p4/8/8/3Q4/4K3 w - - 0 1',
          played: 'd2d3',
          best: 'd2d5',
          reply: 'c6d5',
        ),
      );
      expect(tags, isNot(contains(MistakeTag.missedCapture)));
    });
  });

  group('forks', () {
    const forkFen = '4k3/8/8/8/3q1r2/8/8/4K1N1 w - - 0 1';

    test('forkTargets finds a knight forking a queen and a rook', () {
      final pos = Chess.fromSetup(Setup.parseFen(forkFen));
      final targets = forkTargets(pos, Move.parse('g1e2')!);
      expect(targets.map((s) => s.name).toSet(), {'d4', 'f4'});
    });

    test(
      'forkTargets is empty when the forking knight would just be taken',
      () {
        const guarded = '4k3/8/8/8/3q1r2/3p4/8/4K1N1 w - - 0 1';
        final pos = Chess.fromSetup(Setup.parseFen(guarded));
        expect(forkTargets(pos, Move.parse('g1e2')!), isEmpty);
      },
    );

    test('missed: the engine move was the fork', () {
      final tags = tagMistake(ctx(forkFen, played: 'e1e2', best: 'g1e2'));
      expect(tags, [MistakeTag.missedFork]);
    });

    test('allowed: the opponent forks king and queen with a knight', () {
      final tags = tagMistake(
        ctx(
          '4k3/8/8/4n3/8/8/3Q3P/6K1 w - - 0 1',
          played: 'h2h3',
          best: 'd2d8',
          reply: 'e5f3',
        ),
      );
      expect(tags, [MistakeTag.allowedFork]);
    });
  });

  group('king safety', () {
    test('an early king move that gives up castling', () {
      final tags = tagMistake(
        ctx(
          'rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2',
          played: 'e1e2',
          best: 'g1f3',
          reply: 'g8f6',
          quality: MoveQuality.mistake,
          ply: 3,
        ),
      );
      expect(tags, [MistakeTag.kingSafety]);
    });

    test('not when the engine wanted a king move too', () {
      final tags = tagMistake(
        ctx(
          '4k3/8/8/8/8/8/8/R3K2R w KQ - 0 20',
          played: 'e1d2',
          best: 'e1f1',
          quality: MoveQuality.mistake,
          ply: 39,
        ),
      );
      expect(tags, isNot(contains(MistakeTag.kingSafety)));
    });

    test('castling itself is never an early king move', () {
      final tags = tagMistake(
        ctx(
          'r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 0 5',
          played: 'e1g1',
          best: 'd2d3',
          quality: MoveQuality.mistake,
          ply: 9,
        ),
      );
      expect(tags, isNot(contains(MistakeTag.kingSafety)));
    });
  });

  group('phases and the rest', () {
    test('a quiet slip in the first ten moves', () {
      final tags = tagMistake(
        ctx(
          'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
          played: 'a2a3',
          best: 'e2e4',
          quality: MoveQuality.inaccuracy,
          ply: 1,
        ),
      );
      expect(tags, [MistakeTag.openingDevelopment]);
    });

    test('a quiet slip with few pieces left', () {
      final tags = tagMistake(
        ctx(
          '8/8/4k3/8/8/4K3/4P3/8 w - - 0 50',
          played: 'e3d3',
          best: 'e3f3',
          quality: MoveQuality.inaccuracy,
          ply: 99,
        ),
      );
      expect(tags, [MistakeTag.endgameSlip]);
    });

    test('a middlegame slip that matches nothing is "other"', () {
      final tags = tagMistake(
        ctx(
          'r1bq1rk1/ppp2ppp/2np1n2/2b1p3/2B1P3/2NP1N2/PPP2PPP/R1BQ1RK1 w - - 0 7',
          played: 'a2a3',
          best: 'c1g5',
          quality: MoveQuality.inaccuracy,
          ply: 30,
        ),
      );
      expect(tags, [MistakeTag.other]);
    });

    test('good moves and the engine move get no tags', () {
      const fen = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';
      expect(
        tagMistake(
          ctx(fen, played: 'a2a3', best: 'e2e4', quality: MoveQuality.good),
        ),
        isEmpty,
      );
      expect(
        tagMistake(
          ctx(fen, played: 'e2e4', best: 'e2e4', quality: MoveQuality.blunder),
        ),
        isEmpty,
      );
    });

    test('unreadable input falls back to "other", never throws', () {
      expect(tagMistake(ctx('not a fen', played: 'e2e4', best: 'd2d4')), [
        MistakeTag.other,
      ]);
    });

    test('every tag has a label and a plain explanation', () {
      for (final t in MistakeTag.values) {
        expect(t.label, isNotEmpty);
        expect(t.explanation.length, greaterThan(20));
        expect(MistakeTag.byName(t.name), t);
      }
    });
  });

  group('phase and loss helpers', () {
    test('gamePhase', () {
      Board board(String fen) => Setup.parseFen(fen).board;
      expect(
        gamePhase(
          board('rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1'),
          4,
        ),
        GamePhase.opening,
      );
      expect(
        gamePhase(
          board('rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1'),
          30,
        ),
        GamePhase.middlegame,
      );
      expect(
        gamePhase(board('8/8/4k3/8/8/4K3/4P3/8 w - - 0 50'), 5),
        GamePhase.endgame,
      );
    });

    test('centipawnLoss counts from the mover and caps mates', () {
      expect(
        centipawnLoss(const Score.cp(100), const Score.cp(-50), Side.white),
        150,
      );
      expect(
        centipawnLoss(const Score.cp(100), const Score.cp(-50), Side.black),
        0,
      );
      expect(
        centipawnLoss(const Score.mate(2), const Score.cp(300), Side.white),
        700,
      );
      expect(
        centipawnLoss(const Score.cp(0), const Score.mate(-1), Side.white),
        1000,
      );
    });
  });
}
