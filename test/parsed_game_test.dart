import 'package:knight_buddy/data/sample_pgn.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses sample game into 33 plies ending in mate', () {
    final g = ParsedGame.fromPgn(samplePgn);
    expect(g.plies.length, 33);
    expect(g.plies.last.san, 'Rd8#');
    expect(g.white, 'Morphy');
    expect(g.black, 'Duke of Brunswick');
  });

  test('records the FEN after each move', () {
    final g = ParsedGame.fromPgn('1. e4 e5');
    expect(
      g.plies.first.fenAfter,
      'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1',
    );
  });

  test('rejects illegal moves', () {
    expect(() => ParsedGame.fromPgn('1. e4 e4'), throwsFormatException);
  });

  test('rejects empty input', () {
    expect(() => ParsedGame.fromPgn(''), throwsFormatException);
  });

  test('reads ratings and titles from the PGN headers', () {
    final g = ParsedGame.fromPgn(
      '[White "alice"]\n[Black "bob"]\n[WhiteElo "1500"]\n[BlackElo "1480"]\n'
      '[WhiteTitle "GM"]\n\n1. e4 e5 *',
    );
    expect(g.whiteRating, 1500);
    expect(g.blackRating, 1480);
    expect(g.whiteTitle, 'GM');
    expect(g.blackTitle, isNull);
  });

  test('missing or invalid ratings are null', () {
    final g = ParsedGame.fromPgn('[WhiteElo "?"]\n\n1. e4 *');
    expect(g.whiteRating, isNull);
    expect(g.blackRating, isNull);
  });
}
