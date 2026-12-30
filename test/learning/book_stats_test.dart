import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/analysis/opening_book.dart';
import 'package:knight_buddy/analysis/opening_book_key.dart';
import 'package:knight_buddy/learning/game_profile.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';

import '../analysis/opening_book_test.dart' show realBook, ev;
import '../coach/real_game_fixture.dart';

/// The user (Black) in the real game, judged with and without the book.
GameProfile profileOf(OpeningBook book) => buildGameProfile(
  game: ParsedGame.fromPgn(realGamePgn),
  evals: realGameEvals(),
  user: Side.black,
  id: 'real',
  book: book,
);

void main() {
  group('opening moves leave the numbers alone', () {
    test('the book moves are counted apart, not as good moves', () {
      final plain = profileOf(const OpeningBook.empty());
      final withBook = profileOf(realBook);

      final c0 = plain.counts!;
      final c1 = withBook.counts!;
      expect(c0.book, 0);
      expect(c1.book, greaterThan(0), reason: '1...e5 is standard');
      // Nothing is lost or invented: the moves moved over to "book".
      expect(c1.total + c1.book, c0.total);
      expect(c1.goodMoves, lessThan(c0.goodMoves));
      // Mistakes and blunders are untouched, so the profile keeps them.
      expect(c1.mistake, c0.mistake);
      expect(c1.blunder, c0.blunder);
      expect(withBook.flagged.length, plain.flagged.length);
    });

    test('the accuracy leaves the opening moves out', () {
      final plain = profileOf(const OpeningBook.empty());
      final withBook = profileOf(realBook);
      expect(plain.accuracy, isNotNull);
      expect(withBook.accuracy, isNotNull);
      // The free early moves no longer lift the score.
      expect(withBook.accuracy, isNot(plain.accuracy));
    });

    test('a book move that is a real error stays a mistake', () {
      // 1. e4 here with the position in the book but a 400cp loss.
      final game = ParsedGame.fromPgn('[White "me"] [Black "you"] 1. e4 e5 *');
      final book = OpeningBook({bookKeyOfFen(game.plies[0].fenAfter)});
      final p = buildGameProfile(
        game: game,
        evals: [ev(30, 'd2d4'), ev(-400, null), ev(-400, null)],
        user: Side.white,
        id: 'g',
        book: book,
      );
      expect(p.counts!.blunder, 1);
      expect(p.counts!.book, 0);
      expect(p.flagged, hasLength(1));
    });
  });

  group('a game with nothing to judge is final', () {
    test('no move by the owner: no accuracy, and no redo ever', () {
      final game = ParsedGame.fromPgn('[White "a"] [Black "b"] 1. e4 *');
      final p = buildGameProfile(
        game: game,
        evals: [ev(30, 'e2e4'), ev(30, null)],
        user: Side.black,
        id: 'g',
        book: const OpeningBook.empty(),
      );
      expect(p.userMoves, 0);
      expect(p.counts!.total, 0);
      expect(p.accuracy, isNull);
      expect(p.needsReanalysis, isFalse);
      expect(GameProfile.fromJson(p.toJson())!.needsReanalysis, isFalse);
    });

    test('only opening moves: counted as book, no accuracy, final', () {
      final game = ParsedGame.fromPgn('[White "a"] [Black "b"] 1. e4 e5 *');
      final book = OpeningBook({
        for (final p in game.plies) bookKeyOfFen(p.fenAfter),
      });
      final p = buildGameProfile(
        game: game,
        evals: [ev(30, 'e2e4'), ev(30, 'e7e5'), ev(30, null)],
        user: Side.black,
        id: 'g',
        book: book,
      );
      expect(p.counts!.book, 1);
      expect(p.counts!.total, 0);
      expect(p.accuracy, isNull);
      expect(p.needsReanalysis, isFalse);
    });
  });

  group('which records are redone', () {
    const counts = QualityCounts(best: 10, good: 10);

    GameProfile record({int? schema, QualityCounts? c = counts}) => GameProfile(
      id: 'g',
      color: Side.black,
      playedAt: 1,
      userMoves: 20,
      flagged: const [],
      accuracy: 80,
      counts: c,
      schema: schema ?? GameProfile.currentSchema,
    );

    test('only records rated by older rules', () {
      expect(record().needsReanalysis, isFalse);
      expect(record(schema: 4).needsReanalysis, isTrue);
      expect(record(schema: 3).needsReanalysis, isTrue);
      expect(record(schema: 2).needsReanalysis, isTrue);
      expect(record(schema: 1, c: null).needsReanalysis, isTrue);
      expect(record(c: null).needsReanalysis, isTrue);
    });

    test('a saved record keeps its schema; an old one is read as old', () {
      expect(GameProfile.fromJson(record().toJson())!.schema, 5);
      expect(GameProfile.fromJson(record(schema: 3).toJson())!.schema, 3);
      final old = record(schema: 2).toJson()..remove('sv');
      expect(GameProfile.fromJson(old)!.schema, 2);
      final older = record(schema: 1, c: null).toJson()
        ..remove('sv')
        ..remove('qc');
      expect(GameProfile.fromJson(older)!.schema, 1);
    });

    test('six-number counts (before opening moves) are still read', () {
      final json = record(schema: 2).toJson()..['qc'] = [10, 10, 0, 0, 0, 0];
      final p = GameProfile.fromJson(json)!;
      expect(p.counts!.book, 0);
      expect(p.counts!.goodMoves, 20);
      expect(QualityCounts(best: 1, book: 2).toJson(), [
        1, 0, 0, 0, 0, 0, 2, 0, 0, 0, //
      ]);
    });

    test('seven-number counts (before excellent moves) are still read', () {
      final json = record(schema: 3).toJson()..['qc'] = [10, 9, 1, 2, 3, 1, 4];
      final c = GameProfile.fromJson(json)!.counts!;
      expect((c.book, c.excellent, c.goodMoves), (4, 0, 19));
    });

    test('excellent moves are kept and are good moves', () {
      const c = QualityCounts(best: 3, excellent: 4, good: 2, blunder: 1);
      expect((c.goodMoves, c.total), (9, 10));
      expect(QualityCounts.fromJson(c.toJson())!.excellent, 4);
      expect((c + c).excellent, 8);
      expect(c.add(MoveQuality.excellent, isMiss: false).excellent, 5);
    });

    test('great and brilliant moves are counted apart, as good moves', () {
      final c = const QualityCounts(best: 3)
          .add(MoveQuality.best, isMiss: false, special: MoveMark.great)
          .add(
            MoveQuality.excellent,
            isMiss: false,
            special: MoveMark.brilliant,
          );
      expect((c.brilliant, c.great, c.best, c.excellent), (1, 1, 3, 0));
      expect((c.goodMoves, c.total), (5, 5));
      final back = QualityCounts.fromJson(c.toJson())!;
      expect((back.brilliant, back.great, back.best), (1, 1, 3));
      // Eight numbers: saved before they existed.
      final old = QualityCounts.fromJson([9, 1, 0, 0, 0, 0, 2, 4])!;
      expect((old.great, old.brilliant, old.goodMoves), (0, 0, 14));
    });

    test('opening moves are not in the total or the good moves', () {
      const c = QualityCounts(best: 3, good: 2, mistake: 1, book: 4);
      expect(c.total, 6);
      expect(c.goodMoves, 5);
    });
  });
}
