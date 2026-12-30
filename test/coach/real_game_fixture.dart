import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/score.dart';

/// A real casual game (the user playing Black), analyzed on a phone at depth
/// 14: positions 0..29 are the start and the position after each of the 29
/// moves. The player names are made up. Scores are White's point of view,
/// converted from the engine's side-to-move scores. Used to check the wording
/// of the captions.
const realGamePgn =
    '[White "testopponent"] [Black "TestPlayerTwo"] [Result "*"] '
    '1. e4 e5 2. Qh5 Nh6 3. Qxe5+ Qe7 4. Qxc7 Qxe4+ 5. Be2 Nc6 6. f3 Qe5 7. f4 Qxc7 8. Bb5 Qxf4 9. Nh3 Qb4 10. c4 Nd4 11. Bxd7+ Bxd7 12. Kd1 Qxc4 13. Re1+ Kd8 14. Na3 Bxa3 15. bxa3 *';

/// (fen, best move, centipawns or null, mate or null, engine line)
const _rows = <(String, String, int?, int?, List<String>)>[
  (
    'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
    'e2e4',
    48,
    null,
    ['e2e4', 'c7c5', 'g1f3', 'a7a6'],
  ),
  (
    'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1',
    'e7e6',
    45,
    null,
    ['e7e6', 'g1f3', 'd7d5', 'e4e5'],
  ),
  (
    'rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2',
    'g1f3',
    37,
    null,
    ['g1f3', 'b8c6', 'f1b5', 'a7a6'],
  ),
  (
    'rnbqkbnr/pppp1ppp/8/4p2Q/4P3/8/PPPP1PPP/RNB1KBNR b KQkq - 1 2',
    'b8c6',
    -43,
    null,
    ['b8c6', 'f1c4', 'g7g6', 'h5f3'],
  ),
  (
    'rnbqkb1r/pppp1ppp/7n/4p2Q/4P3/8/PPPP1PPP/RNB1KBNR w KQkq - 2 3',
    'h5e5',
    223,
    null,
    ['h5e5', 'd8e7', 'e5e7', 'f8e7'],
  ),
  (
    'rnbqkb1r/pppp1ppp/7n/4Q3/4P3/8/PPPP1PPP/RNB1KBNR b KQkq - 0 3',
    'd8e7',
    221,
    null,
    ['d8e7', 'e5e7', 'f8e7', 'd2d4'],
  ),
  (
    'rnb1kb1r/ppppqppp/7n/4Q3/4P3/8/PPPP1PPP/RNB1KBNR w KQkq - 1 4',
    'e5e7',
    249,
    null,
    ['e5e7', 'f8e7', 'd2d4', 'h6g4'],
  ),
  (
    'rnb1kb1r/ppQpqppp/7n/8/4P3/8/PPPP1PPP/RNB1KBNR b KQkq - 0 4',
    'e7e4',
    127,
    null,
    ['e7e4', 'e1d1', 'b8c6', 'b1c3'],
  ),
  (
    'rnb1kb1r/ppQp1ppp/7n/8/4q3/8/PPPP1PPP/RNB1KBNR w KQkq - 0 5',
    'e1d1',
    111,
    null,
    ['e1d1', 'b8c6', 'b1c3', 'e4e6'],
  ),
  (
    'rnb1kb1r/ppQp1ppp/7n/8/4q3/8/PPPPBPPP/RNB1K1NR b KQkq - 1 5',
    'b8c6',
    40,
    null,
    ['b8c6', 'g1f3', 'e4c2', 'b1c3'],
  ),
  (
    'r1b1kb1r/ppQp1ppp/2n4n/8/4q3/8/PPPPBPPP/RNB1K1NR w KQkq - 2 6',
    'g1f3',
    48,
    null,
    ['g1f3', 'e4c2', 'b1c3', 'h6f5'],
  ),
  (
    'r1b1kb1r/ppQp1ppp/2n4n/8/4q3/5P2/PPPPB1PP/RNB1K1NR b KQkq - 0 6',
    'e4c2',
    -147,
    null,
    ['e4c2', 'b1c3', 'f8c5', 'c7f4'],
  ),
  (
    'r1b1kb1r/ppQp1ppp/2n4n/4q3/8/5P2/PPPPB1PP/RNB1K1NR w KQkq - 1 7',
    'c7e5',
    193,
    null,
    ['c7e5', 'c6e5', 'd2d4', 'e5c6'],
  ),
  (
    'r1b1kb1r/ppQp1ppp/2n4n/4q3/5P2/8/PPPPB1PP/RNB1K1NR b KQkq - 0 7',
    'e5c7',
    -691,
    null,
    ['e5c7', 'b1c3', 'd7d5', 'c3d5'],
  ),
  (
    'r1b1kb1r/ppqp1ppp/2n4n/8/5P2/8/PPPPB1PP/RNB1K1NR w KQkq - 0 8',
    'b1c3',
    -673,
    null,
    ['b1c3', 'd7d5', 'c3d5', 'c7d8'],
  ),
  (
    'r1b1kb1r/ppqp1ppp/2n4n/1B6/5P2/8/PPPP2PP/RNB1K1NR b KQkq - 1 8',
    'a7a6',
    -758,
    null,
    ['a7a6', 'b5c6', 'd7c6', 'd2d3'],
  ),
  (
    'r1b1kb1r/pp1p1ppp/2n4n/1B6/5q2/8/PPPP2PP/RNB1K1NR w KQkq - 0 9',
    'g1f3',
    -643,
    null,
    ['g1f3', 'a7a6', 'e1g1', 'a6b5'],
  ),
  (
    'r1b1kb1r/pp1p1ppp/2n4n/1B6/5q2/7N/PPPP2PP/RNB1K2R b KQkq - 1 9',
    'f4e4',
    -779,
    null,
    ['f4e4', 'e1d1', 'e4g2', 'h1e1'],
  ),
  (
    'r1b1kb1r/pp1p1ppp/2n4n/1B6/1q6/7N/PPPP2PP/RNB1K2R w KQkq - 2 10',
    'e1g1',
    -673,
    null,
    ['e1g1', 'b4b5', 'b1c3', 'f8c5'],
  ),
  (
    'r1b1kb1r/pp1p1ppp/2n4n/1B6/1qP5/7N/PP1P2PP/RNB1K2R b KQkq - 0 10',
    'b4e7',
    -683,
    null,
    ['b4e7', 'e1d1', 'd7d6', 'h3f2'],
  ),
  (
    'r1b1kb1r/pp1p1ppp/7n/1B6/1qPn4/7N/PP1P2PP/RNB1K2R w KQkq - 1 11',
    'e1g1',
    -625,
    null,
    ['e1g1', 'a7a6', 'h3f4', 'a6b5'],
  ),
  (
    'r1b1kb1r/pp1B1ppp/7n/8/1qPn4/7N/PP1P2PP/RNB1K2R b KQkq - 0 11',
    'c8d7',
    -811,
    null,
    ['c8d7', 'e1g1', 'f7f6', 'b1c3'],
  ),
  (
    'r3kb1r/pp1b1ppp/7n/8/1qPn4/7N/PP1P2PP/RNB1K2R w KQkq - 0 12',
    'e1g1',
    -822,
    null,
    ['e1g1', 'd4e2', 'g1h1', 'd7h3'],
  ),
  (
    'r3kb1r/pp1b1ppp/7n/8/1qPn4/7N/PP1P2PP/RNBK3R b kq - 1 12',
    'b4c4',
    null,
    -8,
    ['b4c4', 'b1c3', 'd7g4', 'd1e1'],
  ),
  (
    'r3kb1r/pp1b1ppp/7n/8/2qn4/7N/PP1P2PP/RNBK3R w kq - 0 13',
    'b1c3',
    null,
    -7,
    ['b1c3', 'd7g4', 'd1e1', 'd4c2'],
  ),
  (
    'r3kb1r/pp1b1ppp/7n/8/2qn4/7N/PP1P2PP/RNBKR3 b kq - 1 13',
    'e8d8',
    null,
    -4,
    ['e8d8', 'e1e8', 'd7e8', 'd2d3'],
  ),
  (
    'r2k1b1r/pp1b1ppp/7n/8/2qn4/7N/PP1P2PP/RNBKR3 w - - 2 14',
    'b1c3',
    null,
    -3,
    ['b1c3', 'd7a4', 'b2b3', 'a4b3'],
  ),
  (
    'r2k1b1r/pp1b1ppp/7n/8/2qn4/N6N/PP1P2PP/R1BKR3 b - - 3 14',
    'd7g4',
    null,
    -2,
    ['d7g4', 'e1e2', 'c4e2'],
  ),
  (
    'r2k3r/pp1b1ppp/7n/8/2qn4/b6N/PP1P2PP/R1BKR3 w - - 0 15',
    'e1e8',
    null,
    -3,
    ['e1e8', 'd7e8', 'd2d3', 'c4c2'],
  ),
  (
    'r2k3r/pp1b1ppp/7n/8/2qn4/P6N/P2P2PP/R1BKR3 b - - 0 15',
    'c4c2',
    null,
    -1,
    ['c4c2'],
  ),
];

/// The engine's verdict on each of the 30 positions.
List<PositionEval?> realGameEvals() => [
  for (final (fen, best, cp, mate, pv) in _rows)
    PositionEval(
      fen: fen,
      bestMove: best,
      depth: 14,
      lines: [
        EngineLine(
          multipv: 1,
          depth: 14,
          score: mate != null ? Score.mate(mate) : Score.cp(cp!),
          pv: pv,
        ),
      ],
    ),
];
