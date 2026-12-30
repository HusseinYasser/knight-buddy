import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:knight_buddy/analysis/opening_book.dart';
import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/process_engine.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/play/coach_game_controller.dart';
import 'package:knight_buddy/play/coach_level.dart';
import 'package:knight_buddy/play/coach_move_picker.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';

/// Whole games against the coach with the real Stockfish: they end, every
/// move is legal, and the review can read them back.
///
/// COACH_SIM sets the number of games (default 2), COACH_DEPTH the depth,
/// COACH_PLIES how long a game may get before the user resigns.
void main() {
  final stockfish = File('/usr/games/stockfish').existsSync();
  final games = int.parse(Platform.environment['COACH_SIM'] ?? '2');
  final depth = int.parse(Platform.environment['COACH_DEPTH'] ?? '10');
  final plies = int.parse(Platform.environment['COACH_PLIES'] ?? '50');

  test(
    'whole games against the coach',
    () async {
      final book = OpeningBook.parse(
        File(OpeningBook.assetPath).readAsStringSync(),
      );
      final reports = await Future.wait([
        for (var g = 0; g < games; g++)
          _play(
            seed: g,
            depth: depth,
            maxPlies: plies,
            book: book,
            level: 600 + 200 * (g % 4),
          ),
      ]);
      // ignore: avoid_print
      print(
        'SIM $games games, ${[for (final r in reports) '${r.moves} moves, '
              '${r.messages} messages']}',
      );
      expect(reports.every((r) => r.moves > 0), isTrue);
    },
    skip: stockfish ? false : 'no stockfish binary found',
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

class _Report {
  int moves = 0;
  int messages = 0;
}

Future<_Report> _play({
  required int seed,
  required int depth,
  required int maxPlies,
  required OpeningBook book,
  required int level,
}) async {
  final report = _Report();
  final me = seed.isEven ? Side.white : Side.black;
  final mind = await EngineSession.start(
    await ProcessEngine.start(),
    hashMb: 16,
  );
  final style = CoachStyle.forLevel(level);
  final user = CoachMovePicker(
    style: style,
    random: Random(seed + 100),
    book: book,
  );
  final game = CoachGameController(
    user: me,
    level: CoachLevel(level),
    startEngine: ProcessEngine.start,
    pause: Duration.zero,
    depth: depth,
    book: book,
    random: Random(seed),
  );
  try {
    game.start();
    while (true) {
      await _until(
        game,
        () => game.isOver || game.status == CoachGameStatus.yourMove,
      );
      if (game.isOver) break;
      if (game.plies.length >= maxPlies) {
        game.resign();
        break;
      }
      final fen = game.fen;
      await mind.setMultiPv(style.lines);
      final wide = await mind.evaluate(fen, depth: style.depth);
      final move = user.pick(
        pos: game.position,
        eval: wide,
        ply: game.plies.length + 1,
      )!;
      expect(game.play(move), isTrue, reason: 'legal move refused in $fen');
      report.moves++;
      await _until(
        game,
        () => game.isOver || game.status == CoachGameStatus.yourMove,
      );
      if (game.remark?.isWarning ?? false) report.messages++;
    }
    // The review can read it back.
    final pgn = game.toGame().toPgn();
    expect(ParsedGame.fromPgn(pgn).plies.length, game.plies.length);
    return report;
  } finally {
    game.dispose();
    await mind.dispose();
  }
}

Future<void> _until(CoachGameController game, bool Function() done) {
  if (done()) return Future.value();
  final ready = Completer<void>();
  void check() {
    if (game.status == CoachGameStatus.engineFailed && !ready.isCompleted) {
      ready.completeError(StateError('the engine failed'));
    }
    if (done() && !ready.isCompleted) ready.complete();
  }

  game.addListener(check);
  return ready.future.whenComplete(() => game.removeListener(check));
}
