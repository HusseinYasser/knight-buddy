import 'dart:io';

import 'package:knight_buddy/analysis/game_analysis_controller.dart';
import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/analysis/opening_book.dart';
import 'package:knight_buddy/engine/process_engine.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:flutter_test/flutter_test.dart';

import '../coach/real_game_fixture.dart';

/// Whole games through the real Stockfish, where it is installed: the famous
/// sacrifices are found, and an ordinary game is not showered with praise.
const _opera =
    '1. e4 e5 2. Nf3 d6 3. d4 Bg4 4. dxe5 Bxf3 5. Qxf3 dxe5 6. Bc4 Nf6 '
    '7. Qb3 Qe7 8. Nc3 c6 9. Bg5 b5 10. Nxb5 cxb5 11. Bxb5+ Nbd7 12. O-O-O '
    'Rd8 13. Rxd7 Rxd7 14. Rd1 Qe6 15. Bxd7+ Nxd7 16. Qb8+ Nxb8 17. Rd8# *';
const _byrneFischer =
    '1. Nf3 Nf6 2. c4 g6 3. Nc3 Bg7 4. d4 O-O 5. Bf4 d5 6. Qb3 dxc4 7. Qxc4 '
    'c6 8. e4 Nbd7 9. Rd1 Nb6 10. Qc5 Bg4 11. Bg5 Na4 12. Qa3 Nxc3 13. bxc3 '
    'Nxe4 14. Bxe7 Qb6 15. Bc4 Nxc3 16. Bc5 Rfe8+ 17. Kf1 Be6 18. Bxb6 *';
const _laskerThomas =
    '1. d4 e6 2. Nf3 f5 3. Nc3 Nf6 4. Bg5 Be7 5. Bxf6 Bxf6 6. e4 fxe4 '
    '7. Nxe4 b6 8. Ne5 O-O 9. Bd3 Bb7 10. Qh5 Qe7 11. Qxh7+ Kxh7 *';

void main() {
  final skip = File('/usr/games/stockfish').existsSync()
      ? null
      : 'Stockfish is not installed';

  setUpAll(
    () => OpeningBook.current = OpeningBook.parse(
      File(OpeningBook.assetPath).readAsStringSync(),
    ),
  );
  tearDownAll(() => OpeningBook.current = const OpeningBook.empty());

  Future<Map<String, MoveMark>> special(String pgn) async {
    final c = GameAnalysisController(
      game: ParsedGame.fromPgn(pgn),
      startEngine: ProcessEngine.start,
    );
    addTearDown(c.dispose);
    await c.start();
    expect(c.status, AnalysisStatus.done);
    return {
      for (final r in c.reviews)
        if (r?.special case final s?)
          '${(r!.ply + 1) ~/ 2}${r.ply.isOdd ? '.' : '...'}${r.playedSan}':
              s.mark,
    };
  }

  test('famous sacrifices are brilliant', () async {
    final opera = await special(_opera);
    expect(opera['10.Nxb5'], MoveMark.brilliant);
    expect(opera['16.Qb8+'], MoveMark.brilliant);
    expect((await special(_byrneFischer))['17...Be6'], MoveMark.brilliant);
    expect((await special(_laskerThomas))['11.Qxh7+'], MoveMark.brilliant);
  }, skip: skip);

  test('an ordinary game has none, and few great moves', () async {
    final found = await special(realGamePgn);
    expect(found.values, isNot(contains(MoveMark.brilliant)));
    for (final black in [false, true]) {
      expect(
        found.keys.where((k) => k.contains('...') == black).length,
        lessThanOrEqualTo(2),
      );
    }
  }, skip: skip);
}
