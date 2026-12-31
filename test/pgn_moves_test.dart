import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knight_buddy/models/parsed_game.dart';

List<String> sans(String pgn) => [
  for (final p in ParsedGame.fromPgn(pgn).plies) p.san,
];

void main() {
  group('a word that is not a move is refused by name', () {
    const cases = {
      '1. d4 d5 2. Cf3 Cf6': 'Cf3', // Spanish
      '1. e4 e5 2. Sf3 Sc6': 'Sf3', // German
      '1. e4 e5 2. \u041Af3': '\u041Af3', // Cyrillic
      '1. e4 Zz9 bad.': 'Zz9',
      '1. e4 e5 2. nf3': 'nf3',
      '1. e4 e5 2. Nf33 Nc6': 'Nf33',
      '1. e4 e5 oops 2. Nf3': 'oops',
      'hello world a4 b5': 'hello',
      '1. e4 -- 2. d4': '--',
      '1. e4 Z0 2. d4': 'Z0',
    };
    for (final MapEntry(key: pgn, value: word) in cases.entries) {
      test(pgn, () {
        expect(
          () => ParsedGame.fromPgn(pgn),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('"$word"'),
            ),
          ),
        );
      });
    }
  });

  group('real ways to write a game still load', () {
    const open = ['e4', 'e5', 'Nf3', 'Nc6'];
    const cases = {
      'plain': '1. e4 e5 2. Nf3 Nc6',
      'no space after the number': '1.e4 e5 2.Nf3 Nc6 1/2-1/2',
      'no numbers': 'e4 e5 Nf3 Nc6',
      'numbers without dots': '1 e4 e5 2 Nf3 Nc6',
      'numbers with brackets': '1) e4 e5 2) Nf3 Nc6',
      'dots before Black': '1. e4 1... e5 2. Nf3 2... Nc6 *',
      'glued dots': '1.e4 1...e5 2.Nf3 2...Nc6',
      'one dots sign': '1. e4 1\u2026 e5 2. Nf3 Nc6',
      'one move a line': '1.\ne4\ne5\n2.\nNf3\nNc6',
      'Windows lines': '[White "a"]\r\n\r\n1. e4 e5\r\n2. Nf3 Nc6 1-0\r\n',
      'chess.com clocks':
          '1. e4 {[%clk 0:02:59.9]} 1... e5 {[%clk 0:03:00]} '
          '2. Nf3 {[%clk 0:02:55]} 2... Nc6 {[%clk 0:02:58.1]} 0-1',
      'Lichess evaluations':
          '1. e4 { [%eval 0.17] [%clk 0:05:00] } 1... e5?! { [%eval 0.9] '
          'Inaccuracy. Cf6 was best. } (1... Nf6 2. e5 Nd5) 2. Nf3 Nc6 1-0',
      'signs': '1. e4! e5?? 2. Nf3!? \$14 Nc6?!\$1 *',
      'evaluation signs': '1. e4 e5= 2. Nf3+= Nc6 \u00B1 \u2A72',
      'side lines in side lines':
          '1. e4 (1. d4 d5 (1... Nf6 2. c4) 2. c4) e5 2. Nf3 Nc6',
      'comment over lines': '1. e4 {Cf3 is\n[not] a\n% move} e5 2. Nf3 Nc6',
      'comment to the end of the line': '1. e4 ; Cf3 1. d4\ne5 2. Nf3 Nc6',
      'escaped line': '% from Cf3\n1. e4 e5\n% Zz9\n2. Nf3 Nc6',
      'title': 'Round 3: 1. e4 e5 2. Nf3 Nc6',
      'words at the end': '1. e4 e5 2. Nf3 Nc6 White resigned',
      'words after the result': '1. e4 e5 2. Nf3 Nc6 1-0 Cf3 Zz9',
      'long dash': '1. e4 e5 2. Nf3 Nc6 1\u20130',
      'half signs': '1. e4 e5 2. Nf3 Nc6 \u00BD-\u00BD',
      'new move': '1. e4 e5 2. Nf3 N Nc6 TN',
      'byte order mark': '\uFEFF[White "a"]\n\n1. e4 e5 2. Nf3 Nc6',
      'figurines': '1. e4 e5 2. \u2658f3 \u265E\uFE0Ec6',
      'pawn figurines': '1. \u2659e4 \u265Fe5 2. \u2658f3 \u265Ec6',
      'pawn letter': '1. Pe4 Pe5 2. Nf3 Nc6',
      'times between moves': '1. e4 0:03 e5 3.5s 2. Nf3 1:02 Nc6 12s',
      'quotes in a tag':
          r'[Event "The \"Big\" 1. d4 [one]"]'
          '\n\n1. e4 e5 2. Nf3 Nc6',
      'damaged tag': '[White "a]\n\n1. e4 e5 2. Nf3 Nc6',
    };
    for (final MapEntry(key: name, value: pgn) in cases.entries) {
      test(name, () => expect(sans(pgn), open));
    }
  });

  test('castling, en passant and promotion in every spelling', () {
    const before = '1. e4 a6 2. e5 d5 3.';
    for (final ep in ['exd6', 'exd6e.p.', 'exd6 e.p.', 'exd6ep', 'exd6 ep']) {
      expect(sans('$before $ep h6').skip(4), ['exd6', 'h6'], reason: ep);
    }
    for (final o in ['O-O', '0-0', 'o-o', 'O-O!']) {
      expect(sans('1. Nf3 a6 2. g3 b6 3. Bg2 c6 4. $o').last, 'O-O');
    }
    const pawn = '[FEN "8/P6k/8/8/8/8/8/K7 w - - 0 1"]\n\n';
    for (final q in ['a8=Q', 'a8Q', 'a8=Q!', 'a8q']) {
      expect(sans('$pawn 1. $q').single, 'a8=Q', reason: q);
    }
  });

  test('text after the result is not part of the game', () {
    final game = ParsedGame.fromPgn('1. e4 e5 0-1 2. Nf3');
    expect(game.plies, hasLength(2));
    expect(game.headers['Result'], '0-1');
  });

  test('random games load the same in every format', () {
    final random = Random(7);
    for (var n = 0; n < 60; n++) {
      Position pos = Chess.initial;
      final moves = <String>[];
      for (var i = 0; i < 80 && !pos.isGameOver; i++) {
        final all = [
          for (final e in pos.legalMoves.entries)
            for (final to in e.value.squares)
              NormalMove(
                from: e.key,
                to: to,
                promotion:
                    pos.board.roleAt(e.key) == Role.pawn &&
                        (to.rank == Rank.first || to.rank == Rank.eighth)
                    ? [Role.queen, Role.rook, Role.bishop, Role.knight][random
                          .nextInt(4)]
                    : null,
              ),
        ];
        final (next, san) = pos.makeSan(all[random.nextInt(all.length)]);
        moves.add(san);
        pos = next;
      }
      String join(String Function(int, String) f) =>
          [for (final (i, m) in moves.indexed) f(i, m)].join(' ');
      for (final text in [
        moves.join(' '),
        join((i, m) => i.isEven ? '${i ~/ 2 + 1}.$m' : m),
        join(
          (i, m) =>
              '${i ~/ 2 + 1}${i.isEven ? '.' : '...'} $m '
              '{[%clk 0:0${i % 10}:01]} \$${i % 6 + 1}',
        ),
        join((i, m) => '$m${['', '!', '??', '!?'][i % 4]} (0-0 Cf3 {(})'),
      ]) {
        expect(sans('[White "a"]\n\n$text 1-0'), moves, reason: text);
      }
    }
  });
}
