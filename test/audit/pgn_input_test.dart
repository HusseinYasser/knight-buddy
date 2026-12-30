import 'package:knight_buddy/models/parsed_game.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> sans(String pgn) => [
  for (final p in ParsedGame.fromPgn(pgn).plies) p.san,
];

void main() {
  test('of several pasted games only the first is read', () {
    for (final gap in ['\n\n', '\n', '\r\n\r\n']) {
      final pgn =
          '[White "a"]$gap'
          '1. e4 e5 *$gap[White "c"]${gap}1. d4 d5 *';
      final game = ParsedGame.fromPgn(pgn);
      expect([for (final p in game.plies) p.san], ['e4', 'e5']);
      expect(game.white, 'a');
    }
  });

  test('comments, clocks and variations do not cut a game short', () {
    expect(
      sans(
        '[White "a"]\n[Black "b"]\n\n'
        '{[%clk 0:03:00] a comment}\n1. e4 {\n[%clk 0:03:00]} (1. d4 d5) e5 \n'
        '2. Nf3 \$1 Nc6 *',
      ),
      ['e4', 'e5', 'Nf3', 'Nc6'],
    );
  });

  test('other kinds of chess are refused, not judged as standard chess', () {
    for (final variant in [
      'Crazyhouse',
      'Atomic',
      'Chess960',
      'Three-check',
      'Antichess',
    ]) {
      expect(
        () => ParsedGame.fromPgn('[Variant "$variant"]\n\n1. e4 e5 *'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('standard chess'),
          ),
        ),
        reason: variant,
      );
    }
    expect(sans('[Variant "Standard"]\n\n1. e4 e5 *'), ['e4', 'e5']);
    expect(
      sans(
        '[Variant "From Position"]\n'
        '[FEN "4k3/8/8/8/8/8/4P3/4K3 w - - 0 1"]\n\n1. e4 *',
      ),
      ['e4'],
    );
  });
}
