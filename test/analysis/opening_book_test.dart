import 'dart:io' as io;

import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/analysis/opening_book.dart';
import 'package:knight_buddy/analysis/opening_book_key.dart';
import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

/// The real bundled book (Lichess openings dataset, CC0).
final realBook = OpeningBook.parse(
  io.File('assets/openings/book_v1.txt').readAsStringSync(),
);

String after(String pgn) => ParsedGame.fromPgn('$pgn *').plies.last.fenAfter;

PositionEval ev(int cp, String? best) => PositionEval(
  fen: 'x',
  lines: [EngineLine(multipv: 1, depth: 10, score: Score.cp(cp), pv: const [])],
  bestMove: best,
  depth: 10,
);

void main() {
  group('the bundled book', () {
    test('has thousands of positions and no names', () {
      expect(realBook.length, greaterThan(7000));
      final text = io.File('assets/openings/book_v1.txt').readAsStringSync();
      for (final line in text.trim().split('\n')) {
        expect(RegExp(r'^[0-9a-f]{16}$').hasMatch(line), isTrue, reason: line);
      }
    });

    test('holds the start position and its usual first moves', () {
      expect(realBook.isBook(Chess.initial.fen), isTrue);
      for (final first in ['1. e4', '1. d4', '1. c4', '1. Nf3']) {
        expect(realBook.isBook(after(first)), isTrue, reason: first);
      }
    });

    test('holds known lines, and not made-up play', () {
      expect(realBook.isBook(after('1. e4 e5 2. Nf3 Nc6 3. Bb5')), isTrue);
      expect(realBook.isBook(after('1. d4 Nf6 2. c4 e6 3. Nc3 Bb4')), isTrue);
      // Nothing standard about this.
      expect(
        realBook.isBook(after('1. e4 e5 2. Qh5 Nc6 3. Qxe5+ Nxe5')),
        isFalse,
      );
      expect(realBook.isBook(after('1. a3 h6 2. h3 a6 3. b3 b6')), isFalse);
    });

    test('is found by position, however the moves were ordered', () {
      // The same position by a transposition.
      expect(
        bookKeyOfFen(after('1. e4 e5 2. Nf3 Nc6')),
        bookKeyOfFen(after('1. Nf3 Nc6 2. e4 e5')),
      );
    });

    test('an empty book knows nothing', () {
      expect(const OpeningBook.empty().isBook(after('1. e4')), isFalse);
    });
  });

  group('classification', () {
    final game = ParsedGame.fromPgn('1. e4 e5 2. Nf3 Nc6 *');
    final book = OpeningBook({bookKeyOfFen(game.plies[0].fenAfter)});

    test('the first move e4 is an opening move, not the best move', () {
      final r = reviewMove(
        ply: 1,
        game: game,
        evals: [ev(30, 'e2e4'), ev(30, null)],
        book: book,
      )!;
      expect(r.quality, MoveQuality.book);
      expect(r.isBook, isTrue);
      expect(r.isGoodMove, isFalse);
    });

    test('without the book the same move is best, as before', () {
      final r = reviewMove(
        ply: 1,
        game: game,
        evals: [ev(30, 'e2e4'), ev(30, null)],
        book: const OpeningBook.empty(),
      )!;
      expect(r.quality, MoveQuality.best);
    });

    test('a move that is not the best but loses almost nothing is book', () {
      final r = reviewMove(
        ply: 1,
        game: game,
        evals: [ev(30, 'd2d4'), ev(-5, null)],
        book: book,
      )!;
      expect(r.quality, MoveQuality.book);
    });

    test('a book position reached by a real error is still judged', () {
      // e4 here loses 4 pawns' worth of winning chances: never hidden.
      final r = reviewMove(
        ply: 1,
        game: game,
        evals: [ev(30, 'd2d4'), ev(-400, null)],
        book: book,
      )!;
      expect(r.quality, MoveQuality.blunder);
    });

    test('a loss over the limit is judged, not hidden as book', () {
      final r = reviewMove(
        ply: 1,
        game: game,
        evals: [ev(30, 'd2d4'), ev(-60, null)],
        book: book,
      )!;
      expect(r.quality, MoveQuality.inaccuracy);
    });

    test('a move outside the book is judged as always', () {
      final r = reviewMove(
        ply: 2,
        game: game,
        evals: [ev(30, 'e2e4'), ev(30, 'e7e5'), ev(30, null)],
        book: book, // only the position after 1.e4 is in this tiny book
      )!;
      expect(r.quality, MoveQuality.best);
    });
  });
}
