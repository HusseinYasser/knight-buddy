import 'package:knight_buddy/engine/uci_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses a centipawn info line', () {
    final i = parseInfoLine(
      'info depth 10 seldepth 13 multipv 2 score cp -53 nodes 13533 nps 644428 '
      'hashfull 2 tbhits 0 time 21 pv c7c5 g1f3 d7d6',
    )!;
    expect(i.depth, 10);
    expect(i.multipv, 2);
    expect(i.cp, -53);
    expect(i.mate, isNull);
    expect(i.pv, ['c7c5', 'g1f3', 'd7d6']);
    expect(i.nodes, 13533);
    expect(i.nps, 644428);
  });

  test('parses a mate score and defaults multipv to 1', () {
    final i = parseInfoLine('info depth 5 score mate -3 pv e1e2')!;
    expect(i.mate, -3);
    expect(i.cp, isNull);
    expect(i.multipv, 1);
  });

  test('ignores lines without a usable score', () {
    expect(parseInfoLine('info string NNUE evaluation using nn.nnue'), isNull);
    expect(
      parseInfoLine('info depth 3 currmove e2e4 currmovenumber 1'),
      isNull,
    );
    expect(
      parseInfoLine('info depth 8 score cp 20 lowerbound pv e2e4'),
      isNull,
    );
    expect(parseInfoLine('uciok'), isNull);
    expect(parseInfoLine(''), isNull);
  });

  test('parses bestmove', () {
    expect(parseBestMove('bestmove e2e4 ponder e7e5'), 'e2e4');
    expect(parseBestMove('bestmove (none)'), '');
    expect(parseBestMove('info depth 1'), isNull);
  });
}
