import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/coach/chess_facts.dart';
import 'package:knight_buddy/coach/coach_prompt.dart';
import 'package:knight_buddy/coach/coach_request.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

import 'coach_fixtures.dart';

void main() {
  final prompt = CoachPromptBuilder.buildFor(bxa3Request());

  group('system prompt', () {
    test('keeps the coach short, plain and grounded', () {
      final s = prompt.system;
      expect(s, contains('3 to 5 short sentences'));
      expect(s, contains('No markdown'));
      expect(s, contains('WHY'));
      expect(s, contains('Never invent'));
      expect(s, contains('FACTS'));
      expect(s, contains('Do not quote engine scores'));
    });
  });

  group('user prompt for the Bg4+ position', () {
    test('has the position, the move and the verdict', () {
      expect(prompt.user, contains('(FEN): $bg4Fen'));
      expect(prompt.user, contains('Side that moved: Black'));
      expect(prompt.user, contains('Move played: 14... Bxa3'));
      expect(prompt.user, contains('Verdict: Inaccuracy'));
    });

    test('has the engine\'s best move and line in SAN', () {
      expect(prompt.user, contains("best move: Bg4+"));
      expect(prompt.user, contains('14... Bg4+ 15. Re2 Qxe2#'));
      expect(
        prompt.user,
        contains('after the move played: 14... Bxa3 15. bxa3'),
      );
    });

    test('states the win-chance swing in plain terms', () {
      expect(
        prompt.user,
        contains(
          '100% with the best move, 88% after the move played '
          '(a drop of 12 percentage points)',
        ),
      );
    });

    test('lists the computed facts', () {
      final u = prompt.user;
      expect(u, contains('FACTS'));
      expect(u, contains('The move played, Bxa3, captures a knight.'));
      expect(
        u,
        contains(
          'Bg4+, moves a bishop from d7 to g4, gives check '
          'and the opponent has only one legal reply',
        ),
      );
      expect(u, contains('forced checkmate in 2 moves'));
      expect(
        u,
        contains(
          "Black's queen on c4 is attacked by a knight "
          'and is not defended',
        ),
      );
    });

    test('explains why the attacked queen does not matter', () {
      expect(
        prompt.user,
        contains('The best move is a check, so White must answer the check'),
      );
    });

    test('ends with a task suited to a mistake', () {
      expect(prompt.user, contains('say what went wrong'));
    });
  });

  group('audience and voice', () {
    test('defaults to a ~600 beginner', () {
      expect(prompt.user, contains('Audience: a beginner (around 600 rating)'));
    });

    test('adapts to the rating', () {
      String audience(int rating) =>
          CoachPromptBuilder.buildFor(bxa3Request(playerRating: rating)).user;
      expect(audience(650), contains('beginner (about 650 rating)'));
      expect(audience(1000), contains('improving club player (about 1000'));
      expect(audience(1800), contains('experienced player (about 1800'));
    });

    test('speaks to the player, or about the opponent', () {
      expect(prompt.user, contains('say "you"'));
      final opp = CoachPromptBuilder.buildFor(
        bxa3Request(),
        addressPlayer: false,
      );
      expect(opp.user, contains('move by the opponent'));
      expect(opp.user, contains('say "Black"'));
    });
  });

  group('other situations', () {
    test('the best move gets a "why it is good" task and no alternative', () {
      final r = bxa3Request(
        playedUci: 'd7g4',
        playedSan: 'Bg4+',
        quality: MoveQuality.best,
        winLoss: 0,
      );
      final p = CoachPromptBuilder.buildFor(r);
      expect(p.user, contains('Verdict: Best move'));
      expect(p.user, contains('(the move that was played)'));
      expect(p.user, contains("It is the engine's best move."));
      expect(p.user, contains('say why this move is good'));
      expect(p.user, isNot(contains('after the move played:')));
    });

    test('a miss is mentioned in the verdict', () {
      final p = CoachPromptBuilder.buildFor(
        bxa3Request(quality: MoveQuality.mistake, isMiss: true),
      );
      expect(p.user, contains('Verdict: Mistake, and a missed chance'));
    });

    test('a move allowing mate is called out', () {
      final r = CoachRequest(
        ply: 28,
        mover: Side.black,
        moveLabel: '14... Bxa3',
        playedSan: 'Bxa3',
        playedUci: 'f8a3',
        quality: MoveQuality.blunder,
        isMiss: false,
        winLoss: 0.9,
        bestWinChance: 0.9,
        playedWinChance: 0.0,
        fenBefore: bg4Fen,
        fenAfter: bg4Fen,
        scoreBefore: const Score.cp(-300),
        scoreAfter: const Score.mate(2),
        bestMoveUci: 'd7g4',
        bestMoveSan: 'Bg4+',
      );
      final p = CoachPromptBuilder.buildFor(r);
      expect(
        p.user,
        contains(
          'After the move played White has a forced checkmate in 2 moves.',
        ),
      );
    });

    test('a finished game has no best move', () {
      final r = CoachRequest(
        ply: 28,
        mover: Side.black,
        moveLabel: '14... Bg4+',
        playedSan: 'Bg4+',
        playedUci: 'd7g4',
        quality: MoveQuality.best,
        isMiss: false,
        winLoss: 0,
        bestWinChance: 1,
        playedWinChance: 1,
        fenBefore: bg4Fen,
        fenAfter: bg4Fen,
        scoreBefore: const Score.cp(0),
        scoreAfter: const Score.cp(0),
      );
      final p = CoachPromptBuilder.buildFor(r);
      expect(p.user, contains('already over'));
    });

    test('describeMove covers castling, promotion and quiet moves', () {
      MoveFacts facts(String fen, String uci) {
        final pos = Chess.fromSetup(Setup.parseFen(fen));
        return MoveFacts.compute(pos, parseNormalized(pos, uci));
      }

      expect(
        CoachPromptBuilder.describeMove(
          facts('r3k2r/pppppppp/8/8/8/8/PPPPPPPP/R3K2R w KQkq - 0 1', 'e1g1'),
        ),
        'castles',
      );
      expect(
        CoachPromptBuilder.describeMove(
          facts('1n2k3/P7/8/8/8/8/8/4K3 w - - 0 1', 'a7b8q'),
        ),
        'captures a knight and promotes the pawn to a queen, gives check',
      );
      expect(
        CoachPromptBuilder.describeMove(
          facts('4k3/8/8/8/8/8/4P3/4K3 w - - 0 1', 'e2e4'),
        ),
        'moves a pawn from e2 to e4 (no capture, no check)',
      );
    });
  });
}

Move parseNormalized(Position pos, String uci) {
  var move = Move.parse(uci)!;
  if (move is NormalMove) move = pos.normalizeMove(move);
  return move;
}
