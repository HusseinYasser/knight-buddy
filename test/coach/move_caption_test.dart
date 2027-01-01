import 'dart:io';

import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/analysis/special_moves.dart';
import 'package:knight_buddy/coach/coach_request.dart';
import 'package:knight_buddy/coach/move_caption.dart';
import 'package:knight_buddy/coach/move_purpose.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

import 'coach_fixtures.dart';
import 'real_game_fixture.dart';

const start = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';

/// What the move does, with sides called White and Black.
const nothing = '(no caption)';

String says(String fen, String uci, {Side? you}) {
  final mover = fen.split(' ')[1] == 'w' ? Side.white : Side.black;
  return MoveCaptioner(you: you)
          .purposeOnly(fenBefore: fen, uci: uci, mover: mover)
          ?.text ??
      nothing;
}

/// A request for [uci] in [fen] with the given verdict.
CoachRequest request({
  required String fen,
  required String uci,
  required String san,
  required MoveQuality quality,
  required Side mover,
  Score before = const Score.cp(0),
  Score after = const Score.cp(0),
  String? bestUci,
  String? bestSan,
  bool isMiss = false,
  SpecialMove? special,
  double playedWin = 0.6,
}) {
  final pos = Chess.fromSetup(Setup.parseFen(fen));
  final played = parseUci(pos, uci);
  return CoachRequest(
    ply: 1,
    mover: mover,
    playedSan: san,
    playedUci: uci,
    quality: quality,
    isMiss: isMiss,
    winLoss: 0.3,
    bestWinChance: 0.9,
    playedWinChance: playedWin,
    special: special,
    fenBefore: fen,
    fenAfter: pos.play(played).fen,
    scoreBefore: before,
    scoreAfter: after,
    bestMoveUci: bestUci,
    bestMoveSan: bestSan,
  );
}

Move parseUci(Position pos, String uci) {
  var m = Move.parse(uci)!;
  if (m is NormalMove) m = pos.normalizeMove(m);
  return m;
}

/// How many sentences a caption has (ends with . ! or ?), ignoring the dot in
/// "O-O" style notation, which has none.
int sentences(String text) => RegExp(r'[.!?](\s|$)').allMatches(text).length;

const praiseWords = [
  'good move',
  'great',
  'nice',
  'well played',
  'excellent',
  'brilliant',
  'best move',
];

const openingNames = [
  'sicilian',
  'italian',
  'ruy',
  'spanish',
  'gambit',
  'defense',
  'defence',
  'opening',
  "king's indian",
  "queen's",
  'caro',
  'french',
  'scandinavian',
  'english',
  'london',
];

void main() {
  group('what a move does', () {
    test('developing a knight', () {
      expect(says(start, 'g1f3'), 'White develops the knight.');
      expect(says(start, 'b8c6', you: Side.black), isNot(contains('White')));
    });

    test('two short facts share one sentence', () {
      expect(
        says(
          'rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2',
          'g1f3',
        ),
        'Attacks the pawn on e5 and develops the knight.',
      );
    });

    test('protecting a pawn, whether or not it was under attack', () {
      expect(
        says(
          'rnbqkbnr/pppp1ppp/8/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R b KQkq - 1 2',
          'b8c6',
        ),
        'Protects the pawn on e5 and develops the knight.',
      );
      expect(
        says(
          'rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 2',
          'b8c6',
        ),
        'Protects the pawn on e5 and develops the knight.',
      );
    });

    test('castling', () {
      expect(
        says(
          'r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 6 5',
          'e1g1',
        ),
        'White castles to tuck the king away safely.',
      );
    });

    test('taking a pawn is on the board, so it is not narrated', () {
      const fen =
          'rnbqkbnr/ppp2ppp/8/3pp3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 0 3';
      expect(says(fen, 'f3e5'), nothing);
      expect(
        says(
          'rnbqkbnr/ppp1pppp/8/8/3pP3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 3',
          'd4e3',
        ),
        nothing,
      );
    });

    test('taking a piece is said when it starts a trade', () {
      expect(
        says('k7/1p6/2n5/1B6/8/8/8/K7 w - - 0 1', 'b5c6'),
        startsWith('White takes the knight, offering a trade.'),
      );
    });

    test('check with only one legal reply', () {
      expect(
        says(bg4Fen, 'd7g4'),
        'Black gives check, and the king has only one legal reply.',
      );
    });

    test('checkmate says it all', () {
      expect(
        says(
          'r1bqkbnr/pppp1ppp/2n5/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 4 4',
          'h5f7',
        ),
        'White delivers checkmate.',
      );
    });

    test('promotion with check', () {
      expect(
        says('k7/4P3/8/8/8/8/8/4K3 w - - 0 1', 'e7e8q'),
        'Promotes the pawn to a queen and gives check.',
      );
    });

    test('a fork names both pieces', () {
      expect(
        says('q3r3/1p6/8/3N4/8/7k/8/6K1 w - - 0 1', 'd5c7'),
        'White attacks the queen on a8 and the rook on e8 at once.',
      );
    });

    test('check and an attack on a rook', () {
      expect(
        says('r3k3/8/8/3N4/8/8/8/4K3 w - - 0 1', 'd5c7'),
        'Gives check and attacks the rook on a8.',
      );
    });

    test('moving an attacked piece out of danger', () {
      expect(
        says(
          'rnbqkbnr/ppp1pppp/8/3p4/4N3/8/PPPPPPPP/R1BQKBNR w KQkq - 0 2',
          'e4c3',
        ),
        'White moves the knight out of danger.',
      );
    });

    test('blocking a check and attacking at once', () {
      expect(
        says(
          'rnbqkbnr/pppp1ppp/8/4Q3/8/8/PPPP1PPP/RNB1KBNR b KQkq - 0 3',
          'd8e7',
          you: Side.black,
        ),
        'Blocks the check and attacks the queen on e5.',
      );
    });

    test('taking the piece that attacked your queen saves the queen', () {
      expect(
        says(bg4Fen, 'f8a3', you: Side.black),
        'Takes the knight and saves your queen.',
      );
    });

    test('claiming the center', () {
      expect(says(start, 'e2e4'), 'White claims space in the center.');
    });

    test('a quiet move has nothing to say', () {
      expect(says(start, 'a2a3'), nothing);
    });

    test('speaking to the player, about the opponent, or by colour', () {
      expect(says(start, 'g1f3', you: Side.white), 'You develop the knight.');
      expect(
        says(start, 'g1f3', you: Side.black),
        'Your opponent develops the knight.',
      );
      expect(says(start, 'g1f3'), 'White develops the knight.');
    });

    test('it names the viewer\'s own pieces as "your"', () {
      expect(
        says(
          'rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 2',
          'b8c6',
          you: Side.black,
        ),
        'Protects your pawn on e5 and develops the knight.',
      );
    });

    test('an illegal move gives an empty list, not a crash', () {
      expect(MovePurpose.compute(start, 'e2e5'), isEmpty);
      expect(MovePurpose.compute('nonsense', 'e2e4'), isEmpty);
    });
  });

  group('caption follows the verdict', () {
    const captioner = MoveCaptioner(you: Side.black);

    MoveCaption? caption(CoachRequest r, {String? replyUci}) =>
        captioner.fromRequest(r, replyUci: replyUci);

    test('your own best move says why it is good, in one sentence', () {
      final c = caption(
        request(
          fen: 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1',
          uci: 'e7e5',
          san: 'e5',
          quality: MoveQuality.best,
          mover: Side.black,
          bestUci: 'e7e5',
          bestSan: 'e5',
        ),
      )!;
      expect(c.tone, CaptionTone.praise);
      expect(c.text, 'You claim space in the center.');
    });

    test('the opponent is never praised, only described', () {
      final c = caption(
        request(
          fen: start,
          uci: 'g1f3',
          san: 'Nf3',
          quality: MoveQuality.best,
          mover: Side.white,
          bestUci: 'g1f3',
          bestSan: 'Nf3',
        ),
      )!;
      expect(c.tone, CaptionTone.neutral);
      expect(c.text, 'Your opponent develops the knight.');
    });

    test('a quiet best move has no caption at all', () {
      final c = caption(
        request(
          fen: start,
          uci: 'a2a3',
          san: 'a3',
          quality: MoveQuality.best,
          mover: Side.white,
        ),
      );
      expect(c, isNull);
    });

    test('a good (not best) move is plain, without praise', () {
      final c = caption(
        request(
          fen: start,
          uci: 'g1f3',
          san: 'Nf3',
          quality: MoveQuality.good,
          mover: Side.white,
          bestUci: 'e2e4',
          bestSan: 'e4',
        ),
      )!;
      expect(c.tone, CaptionTone.neutral);
      expect(c.text, 'Your opponent develops the knight.');
    });

    test('an inaccuracy names the more accurate move gently', () {
      final c = caption(
        request(
          fen: start,
          uci: 'a2a3',
          san: 'a3',
          quality: MoveQuality.inaccuracy,
          mover: Side.white,
          bestUci: 'e2e4',
          bestSan: 'e4',
        ),
      )!;
      expect(c.tone, CaptionTone.note);
      expect(
        c.text,
        'A more accurate move was e4: it claims space in the center.',
      );
    });

    test(
      'a blunder that skips a forced mate: two sentences, problem first',
      () {
        final c = caption(
          request(
            fen: bg4Fen,
            uci: 'h8g8',
            san: 'Rg8',
            quality: MoveQuality.blunder,
            mover: Side.black,
            before: const Score.mate(-2),
            after: const Score.cp(900),
            bestUci: 'd7g4',
            bestSan: 'Bg4+',
          ),
          replyUci: 'a3c4',
        )!;
        expect(c.tone, CaptionTone.problem);
        expect(
          c.text,
          'Missed a forced checkmate in 2 moves: Bg4+ is check, and the king '
          'has only one legal reply. This allows Nxc4, which takes your queen.',
        );
      },
    );

    test('without the engine reply no reason is guessed', () {
      final c = caption(
        request(
          fen: bg4Fen,
          uci: 'h8g8',
          san: 'Rg8',
          quality: MoveQuality.mistake,
          mover: Side.black,
          bestUci: 'd7g4',
          bestSan: 'Bg4+',
          after: const Score.cp(500),
        ),
      )!;
      expect(
        c.text,
        'You were winning, and after Rg8 the game is about equal. '
        'A better move was Bg4+.',
      );
      expect(c.vague, isTrue);
    });

    test('walking into a forced mate says so', () {
      final c = caption(
        request(
          fen: start,
          uci: 'f2f3',
          san: 'f3',
          quality: MoveQuality.blunder,
          mover: Side.white,
          after: const Score.mate(-2),
          bestUci: 'e2e4',
          bestSan: 'e4',
        ),
      )!;
      expect(
        c.text,
        'This lets you force checkmate in 2 moves. A better move was e4.',
      );
    });

    test('with no concrete reason it says how the game changed', () {
      final c = caption(
        request(
          fen: start,
          uci: 'a2a3',
          san: 'a3',
          quality: MoveQuality.mistake,
          mover: Side.white,
          bestUci: 'e2e4',
          bestSan: 'e4',
        ),
      )!;
      expect(
        c.text,
        'Your opponent was winning, and after a3 the game is about equal. '
        'A better move was e4.',
      );
      expect(c.vague, isTrue);
    });

    test(
      'a mistake or blunder is never praised and has at most 2 sentences',
      () {
        for (final q in [MoveQuality.mistake, MoveQuality.blunder]) {
          for (final (fen, uci, san, mover, bestUci, bestSan) in [
            (start, 'g1f3', 'Nf3', Side.white, 'e2e4', 'e4'),
            (start, 'e2e4', 'e4', Side.white, 'd2d4', 'd4'),
            (bg4Fen, 'd7g4', 'Bg4+', Side.black, 'f8a3', 'Bxa3'),
            (bg4Fen, 'f8a3', 'Bxa3', Side.black, 'd7g4', 'Bg4+'),
          ]) {
            final c = caption(
              request(
                fen: fen,
                uci: uci,
                san: san,
                quality: q,
                mover: mover,
                bestUci: bestUci,
                bestSan: bestSan,
              ),
            )!;
            final text = c.text.toLowerCase();
            for (final w in praiseWords) {
              expect(text, isNot(contains(w)), reason: '$q $san: ${c.text}');
            }
            expect(c.tone, CaptionTone.problem);
            expect(sentences(c.text), lessThanOrEqualTo(2), reason: c.text);
          }
        }
      },
    );

    test('a faster mate follows the purpose in one compact line', () {
      final c = caption(
        request(
          fen: bg4Fen,
          uci: 'f8a3',
          san: 'Bxa3',
          quality: MoveQuality.best,
          mover: Side.black,
          before: const Score.mate(-2),
          after: const Score.mate(-3),
          bestUci: 'd7g4',
          bestSan: 'Bg4+',
        ),
      )!;
      expect(
        c.text,
        'Takes the knight and saves your queen. Bg4+ mated faster, in 2 moves.',
      );
      expect(c.tone, CaptionTone.praise);
    });

    test('no review yet: only what the move does, neutral', () {
      final c = captioner.purposeOnly(
        fenBefore: start,
        uci: 'g1f3',
        mover: Side.white,
      )!;
      expect(c.tone, CaptionTone.neutral);
      expect(c.text, 'Your opponent develops the knight.');
      expect(
        captioner.purposeOnly(fenBefore: start, uci: 'a2a3', mover: Side.white),
        isNull,
      );
    });

    test('the caption never has numbers from the engine or opening names', () {
      for (final uci in ['e2e4', 'g1f3', 'a2a3', 'd2d4', 'b1c3']) {
        for (final q in MoveQuality.values) {
          final c = caption(
            request(
              fen: start,
              uci: uci,
              san: uci,
              quality: q,
              mover: Side.white,
              bestUci: 'e2e4',
              bestSan: 'e4',
            ),
          );
          final text = (c?.text ?? '').toLowerCase();
          expect(text, isNot(contains('%')));
          if (q == MoveQuality.book) {
            // Opening moves only say what the move does: no label, no praise.
            expect(c?.tone ?? CaptionTone.neutral, CaptionTone.neutral);
            expect(text, isNot(contains('opening move')));
          }
          for (final name in openingNames) {
            expect(text, isNot(contains(name)), reason: c?.text);
          }
        }
      }
    });
  });

  group('forPly on a real game', () {
    final game = ParsedGame.fromPgn(realGamePgn);
    final evals = realGameEvals();
    const captioner = MoveCaptioner(you: Side.black);
    final reviews = [
      null,
      for (var p = 1; p <= game.plies.length; p++)
        reviewMove(ply: p, game: game, evals: evals),
    ];

    MoveCaption? caption(int ply) => captioner.forPly(
      game: game,
      evals: evals,
      ply: ply,
      review: reviews[ply],
    );

    test('the game has 29 moves and most get a short caption', () {
      expect(game.plies.length, 29);
      final said = [for (var p = 1; p <= 29; p++) caption(p)].nonNulls.toList();
      expect(said.length, greaterThan(15));
      for (final c in said) {
        expect(c.text, isNotEmpty);
        expect(sentences(c.text), lessThanOrEqualTo(3), reason: c.text);
      }
    });

    test('the targets the user asked for', () {
      expect(caption(2)!.text, 'You claim space in the center.');
      expect(caption(10)!.text, 'Saves your bishop and develops the knight.');
      expect(caption(15), isNull); // 8.Bb5: a quiet best move
      expect(
        caption(28)!.text,
        'Takes the knight and saves your queen. '
        'Bg4+ mated faster, in 2 moves.',
      );
    });

    test('opponent moves are never praised', () {
      for (var p = 1; p <= 29; p += 2) {
        final c = caption(p);
        if (c != null) expect(c.tone, isNot(CaptionTone.praise));
      }
    });

    test('no caption of a mistake or blunder praises it', () {
      for (var p = 1; p <= 29; p++) {
        final r = reviews[p]!;
        if (!r.isMistakeOrWorse) continue;
        for (final w in praiseWords) {
          expect(caption(p)!.text.toLowerCase(), isNot(contains(w)));
        }
      }
    });

    test('no opening names anywhere', () {
      for (var p = 1; p <= 29; p++) {
        final text = (caption(p)?.text ?? '').toLowerCase();
        for (final name in openingNames) {
          expect(text, isNot(contains(name)), reason: 'ply $p: $text');
        }
      }
    });

    test('works with no review (analysis still running)', () {
      final c = captioner.forPly(game: game, evals: evals, ply: 3)!;
      expect(c.tone, CaptionTone.neutral);
      expect(c.text, isNotEmpty);
    });

    test('outside the game there is no caption', () {
      expect(captioner.forPly(game: game, evals: evals, ply: 0), isNull);
      expect(captioner.forPly(game: game, evals: evals, ply: 30), isNull);
    });

    test('prints the captions for review', () {
      if (Platform.environment['PRINT_CAPTIONS'] == null) return;
      for (var p = 1; p <= 29; p++) {
        final r = reviews[p]!;
        final n = (p + 1) ~/ 2;
        final label = p.isOdd ? '$n.' : '$n...';
        // ignore: avoid_print
        print(
          '$label ${game.plies[p - 1].san} [${r.quality.name}'
          '${r.isMiss ? ', miss' : ''}] ${caption(p)?.text ?? '(no caption)'}',
        );
      }
    });
  });

  group('great and brilliant moves', () {
    MoveCaption? special(SpecialMove s, double win, {Side? you = Side.white}) =>
        MoveCaptioner(you: you).fromRequest(
          request(
            fen: start,
            uci: 'e2e4',
            san: 'e4',
            quality: MoveQuality.best,
            mover: Side.white,
            special: s,
            playedWin: win,
          ),
        );
    SpecialMove great(double other, {bool punishes = false}) =>
        SpecialMove(MoveMark.great, otherWinChance: other, punishes: punishes);

    test('say what the numbers bear out', () {
      String text(SpecialMove s, double win) => special(s, win)!.text;
      expect(text(great(0.5), 0.7), 'The only move that keeps your advantage.');
      expect(text(great(0.2), 0.5), 'The only move that keeps you level.');
      expect(
        text(great(0.66), 0.78),
        'The only good move here: all others are clearly worse.',
      );
      expect(
        text(great(0.5, punishes: true), 0.7),
        'The only move that makes the most of the mistake.',
      );
      const queen = SpecialMove(
        MoveMark.brilliant,
        otherWinChance: 0.5,
        sacrificed: Role.queen,
      );
      expect(
        text(queen, 0.7),
        'You offer your queen, and you are winning even if it is taken.',
      );
      expect(
        text(queen, 0.52),
        'You offer your queen, and it holds up even if it is taken.',
      );
      expect(special(queen, 0.7)!.tone, CaptionTone.praise);
    });

    test('are only praised when they are yours', () {
      for (final you in [Side.black, null]) {
        final c = special(great(0.5), 0.7, you: you);
        expect(c?.text ?? '', isNot(contains('only move')));
        expect(c?.tone ?? CaptionTone.neutral, CaptionTone.neutral);
      }
    });
  });

  group('a trade is not a win', () {
    String text({
      required String fen,
      required String uci,
      required String best,
      required String bestSan,
      required List<String> bestLine,
      required List<String> replyLine,
      required int cpBefore,
      required int cpAfter,
      MoveQuality quality = MoveQuality.mistake,
    }) {
      final pos = Chess.fromSetup(Setup.parseFen(fen));
      final sign = pos.turn == Side.white ? 1 : -1;
      return MoveCaptioner(you: pos.turn)
          .fromRequest(
            request(
              fen: fen,
              uci: uci,
              san: pos.makeSan(parseUci(pos, uci)).$2,
              quality: quality,
              mover: pos.turn,
              before: Score.cp(sign * cpBefore),
              after: Score.cp(sign * cpAfter),
              bestUci: best,
              bestSan: bestSan,
            ),
            replyUci: replyLine.first,
            bestLine: bestLine,
            replyLine: replyLine,
          )!
          .text;
    }

    test('when the queen is taken back', () {
      // Bxd8 Nxe3 takes both queens.
      final t = text(
        fen:
            'r2qkb1r/pp1b1ppp/3p4/n1p3B1/4P1n1/2N1QN2/PPP2PPP/R3KB1R '
            'w KQkq - 2 12',
        uci: 'e3f4',
        best: 'g5d8',
        bestSan: 'Bxd8',
        bestLine: ['g5d8', 'g4e3', 'd8a5', 'e3c2', 'e1d2', 'c2a1'],
        replyLine: ['f7f6', 'g5h4', 'g7g5', 'f3g5', 'f8h6'],
        cpBefore: 300,
        cpAfter: 0,
      );
      expect(t, contains('Bxd8'));
      expect(t, isNot(contains('won a queen')));
    });

    test('when the move played took the same piece', () {
      final t = text(
        fen: 'r1bqkbnr/p4ppp/2p5/4p3/B7/2N2n2/PPPP1PPP/R1BQK2R w KQkq - 0 8',
        uci: 'g2f3',
        best: 'd1f3',
        bestSan: 'Qxf3',
        bestLine: ['d1f3', 'c8d7', 'e1g1', 'd8f6', 'f3e3', 'g8h6', 'd2d4'],
        replyLine: ['d8c7', 'd1e2', 'c8e6', 'a4b3', 'e6b3', 'a2b3', 'f8d6'],
        cpBefore: 304,
        cpAfter: 50,
      );
      expect(t, contains('Qxf3'));
      expect(t, isNot(contains('won')));
      expect(t, isNot(contains('wins')));
    });

    test('when a queen is offered for a queen', () {
      // h6 Bxc7 hxg5.
      final t = text(
        fen:
            'r1b2rk1/ppq3pp/4pn2/2p3Q1/2PpPB2/3P4/PP4PP/R1N1KB1R '
            'b KQ - 4 16',
        uci: 'h7h6',
        best: 'c7b6',
        bestSan: 'Qb6',
        bestLine: ['c7b6', 'c1b3', 'e6e5', 'f4d2', 'f6g4', 'f1e2', 'h7h6'],
        replyLine: ['f4c7', 'h6g5', 'c7d6', 'f8f7', 'f1e2', 'f6d7', 'e4e5'],
        cpBefore: -316,
        cpAfter: -500,
      );
      expect(t, isNot(contains('takes your queen')));
      expect(t, isNot(contains('nothing protects')));
    });

    test('but a piece that is really won or lost is still named', () {
      // d3 passes up Nxc5.
      expect(
        text(
          fen:
              'r2qk2r/pppb1ppp/2n2n2/1Bb5/N1Pp4/8/PP1P1PPP/RNBQ1RK1 '
              'w kq - 2 9',
          uci: 'd2d3',
          best: 'a4c5',
          bestSan: 'Nxc5',
          bestLine: ['a4c5', 'c6e5', 'd1e2', 'e8g8', 'e2e5', 'c7c6'],
          replyLine: ['c5e7', 'b1d2', 'a7a6', 'b5c6', 'd7c6', 'f1e1', 'e8g8'],
          cpBefore: 478,
          cpAfter: 50,
        ),
        contains('Nxc5 would have won an undefended bishop.'),
      );
      // Bc5 leaves the bishop to Nxc5.
      expect(
        text(
          fen:
              'r2qkb1r/pppb1ppp/2n2n2/1B6/N1Pp4/8/PP1P1PPP/RNBQ1RK1 '
              'b kq - 1 8',
          uci: 'f8c5',
          best: 'a7a6',
          bestSan: 'a6',
          bestLine: ['a7a6', 'b5c6', 'd7c6', 'b2b3', 'f8e7', 'f1e1', 'e8g8'],
          replyLine: ['a4c5', 'c6e5', 'd1e2', 'e8g8', 'e2e5', 'c7c6'],
          cpBefore: 172,
          cpAfter: -478,
        ),
        contains('This allows Nxc5, which takes your bishop.'),
      );
    });
  });

  group('the reason comes from the engine\'s lines', () {
    String? told(
      String fen,
      String uci, {
      required int before,
      required int after,
      required String best,
      required String reply,
      MoveQuality quality = MoveQuality.blunder,
      double bestWin = 0.55,
      double playedWin = 0.3,
      Score? scoreBefore,
    }) {
      final pos = Chess.fromSetup(Setup.parseFen(fen));
      final sign = pos.turn == Side.white ? 1 : -1;
      final bestUci = best.split(' ').first;
      return MoveCaptioner(you: pos.turn)
          .fromRequest(
            CoachRequest(
              ply: 1,
              mover: pos.turn,
              playedSan: pos.makeSan(parseUci(pos, uci)).$2,
              playedUci: uci,
              quality: quality,
              isMiss: false,
              winLoss: bestWin - playedWin,
              bestWinChance: bestWin,
              playedWinChance: playedWin,
              fenBefore: fen,
              fenAfter: pos.play(parseUci(pos, uci)).fen,
              scoreBefore: scoreBefore ?? Score.cp(before * sign),
              scoreAfter: Score.cp(after * sign),
              bestMoveUci: bestUci,
              bestMoveSan: pos.makeSan(parseUci(pos, bestUci)).$2,
            ),
            replyUci: reply.split(' ').first,
            bestLine: best.split(' '),
            replyLine: reply.split(' '),
          )
          ?.text;
    }

    test('a pawn that is merely attacked is not the problem', () {
      // The queen attacks the pawn on d3, but she is pinned to her king.
      expect(
        told(
          '1n2kb1r/r2nqppp/b7/p1pp4/P7/3P1N1P/RP1NQPP1/2B1KB1R w Kk - 2 14',
          'f3h4',
          before: -160,
          after: -315,
          best: 'e2e7 f8e7 d3d4 c5c4 b2b3 b8c6 b3c4 c6b4',
          reply: 'd7e5 e1d1 e5d3 e2e7 f8e7 f1d3 a6d3 a2a3',
        ),
        isNot(contains('attacked by')),
      );
    });

    test('it says what the reply attacks when that matters', () {
      expect(
        told(
          'r1bq1rk1/3nbpp1/pp5p/2pp3B/5Q2/2P2NP1/PP2PP1P/RNBR2K1 w - - 2 16',
          'f3e1',
          before: 354,
          after: 119,
          best: 'h5g4 g7g5 f4d2 d7f6 g4c8 d8c8 g1g2 f8e8',
          reply: 'e7g5 f4f3 g5c1 d1c1 d8g5 c1d1 d7f6 c3c4',
        ),
        'After Ne1, Bg5 attacks your queen on f4. A better move was Bg4.',
      );
    });

    test('a piece that falls after the better move too is no reason', () {
      expect(
        told(
          '3r3B/1p1k1p1p/1P1p3n/8/1p3P2/4P1Pb/4p3/RN2K1R1 w Q - 1 29',
          'a1a7',
          before: 450,
          after: 240,
          quality: MoveQuality.mistake,
          bestWin: 0.84,
          playedWin: 0.71,
          best: 'g1h1 h3g4 h1h6 d8h8 b1d2 h8e8 e3e4 e8c8',
          reply: 'd8h8 g1h1 h3f5 b1d2 h6g4 e3e4 f5e4 d2e4',
        ),
        'You are still winning after Ra7, but by less. A better move was Rh1: '
        'it attacks the bishop on h3.',
      );
    });

    test('a queen and a pawn attacked at once count too', () {
      expect(
        told(
          'rnbqkbnr/ppp1pppp/3p4/8/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2',
          'd1h5',
          before: 60,
          after: 80,
          best: 'd2d4 g8f6 b1c3',
          reply: 'g8f6 h5f3 b8c6',
        ),
        'After Qh5, Nf6 attacks your queen on h5 and your pawn on e4 at once. '
        'A better move was d4.',
      );
    });

    test('or what the better move attacks', () {
      expect(
        told(
          '2q1k2r/npp1ppb1/4bnpp/8/3PP2N/NP4P1/5P1P/B2QKB1R w Kk - 5 18',
          'd1c2',
          before: 139,
          after: 15,
          best: 'd4d5 e6g4 f2f3 g6g5 h4g2 g4h5 h2h4 h5g6',
          reply: 'e8g8 f1g2 e6h3 e1g1 h3g2 h4g2 e7e6 g2e3',
        ),
        'Qc2 made your position worse. '
        'A better move was d5: it attacks the bishop on e6.',
      );
    });

    test('a king that loses castling is a reason', () {
      expect(
        told(
          'rnb2k1r/1pp1qpb1/5n2/p2Pp2p/7Q/PPN1P1P1/3PBP1R/R1B1K1N1 w Q - 0 13',
          'e1f1',
          before: 214,
          after: 88,
          best: 'a3a4 e7d7 c1a3 f8g8 g1f3 f6g4 h2h1 b8a6',
          reply: 'c7c6 a3a4 f6d5 c3d5 e7h4 h2h4 c6d5 c1a3',
        ),
        'After Kf1, you can no longer castle. A better move was a4.',
      );
    });

    test('a checkmate too far away to see is not mentioned', () {
      final said = told(
        '3r4/5pp1/R3k3/6p1/2q4P/2P2bP1/4N3/2K5 b - - 3 34',
        'd8d6',
        before: 0,
        after: 615,
        scoreBefore: const Score.mate(-9),
        best: 'c4a6 e2d4 d8d4 c3d4 a6e2 d4d5 f3d5 c1b1',
        reply: 'e2d4 c4d4 c3d4 d6a6 h4g5 a6a2 d4d5 e6d6',
      );
      expect(said, isNot(contains('checkmate')));
      expect(said, contains('Qxa6'));
    });
  });

  group('a passed pawn on its way', () {
    test('is what a quiet pawn move is about in the endgame', () {
      expect(
        says('8/p7/7p/P6P/5P2/2k5/4K3/8 w - - 0 1', 'f4f5'),
        contains('passed pawn closer to promotion'),
      );
    });

    test('but not with an enemy pawn in front, or many pieces left', () {
      expect(says('8/p5p1/8/P7/5P2/2k5/4K3/8 w - - 0 1', 'f4f5'), nothing);
      expect(
        says('r2qk3/p7/8/P7/5P2/8/8/R2QK3 w - - 0 1', 'f4f5'),
        isNot(contains('passed pawn')),
      );
    });
  });
}
