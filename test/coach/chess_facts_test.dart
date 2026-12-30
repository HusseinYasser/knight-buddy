import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/coach/chess_facts.dart';
import 'package:knight_buddy/coach/coach_request.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

/// Builds a request from just the positions and moves; the rest is filler.
CoachRequest request({
  required String fen,
  required String played,
  String? best,
  Score before = const Score.cp(0),
  Score after = const Score.cp(0),
  Side? mover,
}) {
  final pos = Chess.fromSetup(Setup.parseFen(fen));
  return CoachRequest(
    ply: 1,
    mover: mover ?? pos.turn,
    moveLabel: '1. x',
    playedSan: 'x',
    playedUci: played,
    quality: MoveQuality.good,
    isMiss: false,
    winLoss: 0,
    bestWinChance: 0.5,
    playedWinChance: 0.5,
    fenBefore: fen,
    fenAfter: fen,
    scoreBefore: before,
    scoreAfter: after,
    bestMoveUci: best,
  );
}

void main() {
  // Black to move. Bg4+ is check, White's only reply is Re2, then ...Qxe2#.
  // White's knight on a3 attacks Black's queen on c4.
  const bg4Fen = 'r2k1b1r/pp1b1ppp/7n/8/2qn4/N6N/PP1P2PP/R1BKR3 b - - 3 14';

  group('the Bg4+ position', () {
    final facts = ChessFacts.compute(
      request(
        fen: bg4Fen,
        played: 'f8a3', // Bxa3, what was actually played
        best: 'd7g4',
        before: const Score.mate(-2),
        after: const Score.mate(-3),
      ),
    );

    test('the best move gives check and leaves one reply', () {
      expect(facts.best!.san, 'Bg4+');
      expect(facts.best!.givesCheck, isTrue);
      expect(facts.best!.isCheckmate, isFalse);
      expect(facts.best!.isCapture, isFalse);
      expect(facts.best!.opponentReplies, 1);
    });

    test('the best line forces mate in 2', () {
      expect(facts.bestForcesMateIn, 2);
      expect(facts.playedKeepsMateIn, 3);
      expect(facts.playedAllowsMateIn, isNull);
    });

    test('the played move captures the knight on a3', () {
      expect(facts.played.san, 'Bxa3');
      expect(facts.played.isCapture, isTrue);
      expect(facts.played.captured, Role.knight);
      expect(facts.played.givesCheck, isFalse);
      expect(facts.playedIsBest, isFalse);
    });

    test('Black\'s queen was attacked by a knight before the move', () {
      final queen = facts.moverThreatenedBefore.firstWhere(
        (t) => t.role == Role.queen,
      );
      expect(queen.square.name, 'c4');
      expect(queen.attackers, [Role.knight]);
      expect(queen.defended, isFalse);
    });

    test('the knight on a3 is only a trade, not a free piece', () {
      // The b2 pawn defends it and the attacking bishop is worth the same.
      expect(facts.opponentHangingBefore, isEmpty);
    });
  });

  test('the best move itself being played is detected', () {
    final facts = ChessFacts.compute(
      request(fen: bg4Fen, played: 'd7g4', best: 'd7g4'),
    );
    expect(facts.playedIsBest, isTrue);
    expect(facts.played.givesCheck, isTrue);
  });

  test('checkmate is recognised', () {
    // Fool's mate: Black plays Qh4#.
    final facts = ChessFacts.compute(
      request(
        fen: 'rnbqkbnr/pppp1ppp/8/4p3/6P1/5P2/PPPPP2P/RNBQKBNR b KQkq - 0 2',
        played: 'd8h4',
        best: 'd8h4',
      ),
    );
    expect(facts.played.san, 'Qh4#');
    expect(facts.played.isCheckmate, isTrue);
    expect(facts.played.givesCheck, isTrue);
    expect(facts.played.opponentReplies, 0);
  });

  group('special moves', () {
    test('castling is not a capture and the king lands on g1', () {
      final facts = ChessFacts.compute(
        request(
          fen: 'r3k2r/pppppppp/8/8/8/8/PPPPPPPP/R3K2R w KQkq - 0 1',
          played: 'e1g1', // the engine's notation for kingside castling
        ),
      );
      expect(facts.played.isCastle, isTrue);
      expect(facts.played.isCapture, isFalse);
      expect(facts.played.san, 'O-O');
      expect(facts.played.to.name, 'g1');
    });

    test('queenside castling lands on c1', () {
      final facts = ChessFacts.compute(
        request(
          fen: 'r3k2r/pppppppp/8/8/8/8/PPPPPPPP/R3K2R w KQkq - 0 1',
          played: 'e1c1',
        ),
      );
      expect(facts.played.isCastle, isTrue);
      expect(facts.played.to.name, 'c1');
    });

    test('promotion with capture', () {
      final facts = ChessFacts.compute(
        request(fen: '1n2k3/P7/8/8/8/8/8/4K3 w - - 0 1', played: 'a7b8q'),
      );
      expect(facts.played.promotion, Role.queen);
      expect(facts.played.captured, Role.knight);
      expect(facts.played.givesCheck, isTrue);
    });

    test('en passant captures a pawn', () {
      final facts = ChessFacts.compute(
        request(
          fen: 'rnbqkbnr/ppp1pppp/8/3pP3/8/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 3',
          played: 'e5d6',
        ),
      );
      expect(facts.played.isEnPassant, isTrue);
      expect(facts.played.captured, Role.pawn);
    });
  });

  group('hanging pieces', () {
    test('a move that leaves a bishop undefended and attacked', () {
      // White's Bc4 is attacked by the black pawn on d5 after ...d5? No:
      // here White plays Bb5, where the black pawn on a6 attacks it.
      final facts = ChessFacts.compute(
        request(
          fen: 'rnbqkbnr/1ppppppp/p7/8/2B5/8/PPPPPPPP/RNBQK1NR w KQkq - 0 1',
          played: 'c4b5',
        ),
      );
      final hanging = facts.moverHangingAfter;
      expect(hanging, hasLength(1));
      expect(hanging.single.role, Role.bishop);
      expect(hanging.single.square.name, 'b5');
      expect(hanging.single.attackers, [Role.pawn]);
    });

    test('a defended piece attacked by an equal piece is not hanging', () {
      // The knights are mutually attacking and both defended by pawns.
      final pos = Chess.fromSetup(
        Setup.parseFen('4k3/8/3p1p2/4n3/3N4/2P1P3/8/4K3 w - - 0 1'),
      );
      expect(threatenedPieces(pos, Side.white), isEmpty);
      expect(threatenedPieces(pos, Side.black), isEmpty);
    });

    test('a defended piece attacked by a cheaper piece is hanging', () {
      // The white rook on d4 is defended but attacked by a black pawn.
      final pos = Chess.fromSetup(
        Setup.parseFen('4k3/8/8/4p3/3R4/2P5/8/4K3 w - - 0 1'),
      );
      final threats = threatenedPieces(pos, Side.white);
      expect(threats.single.role, Role.rook);
      expect(threats.single.defended, isTrue);
      expect(threats.single.attackers, [Role.pawn]);
    });

    test('the king is never reported', () {
      final pos = Chess.fromSetup(
        Setup.parseFen('4k3/8/8/8/8/8/4q3/4K3 w - - 0 1'),
      );
      expect(threatenedPieces(pos, Side.white), isEmpty);
    });
  });

  group('mate scores', () {
    test('mate for the opponent after the played move', () {
      final facts = ChessFacts.compute(
        request(
          fen: bg4Fen,
          played: 'f8a3',
          before: const Score.cp(0),
          after: const Score.mate(2), // White mates in 2 -> bad for Black
        ),
      );
      expect(facts.playedAllowsMateIn, 2);
      expect(facts.playedKeepsMateIn, isNull);
      expect(facts.bestForcesMateIn, isNull);
    });

    test('a finished game has no "mate in N"', () {
      final facts = ChessFacts.compute(
        request(
          fen: bg4Fen,
          played: 'd7g4',
          after: const Score.checkmate(Side.black),
        ),
      );
      expect(facts.playedKeepsMateIn, isNull);
      expect(facts.playedAllowsMateIn, isNull);
    });
  });

  test('an illegal played move is rejected', () {
    expect(
      () => ChessFacts.compute(request(fen: bg4Fen, played: 'a1a8')),
      throwsArgumentError,
    );
  });
}
