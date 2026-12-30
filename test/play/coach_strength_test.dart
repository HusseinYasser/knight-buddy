import 'dart:io';
import 'dart:math';

import 'package:knight_buddy/analysis/opening_book.dart';
import 'package:knight_buddy/analysis/sacrifice.dart';
import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/process_engine.dart';
import 'package:knight_buddy/learning/mistake_tag.dart' show centipawnLoss;
import 'package:knight_buddy/play/coach_move_picker.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';

/// Coach levels against each other and against Stockfish limited to 1320 (its
/// lowest), to see that a higher level really is stronger. A measurement, not
/// a check: it runs only when COACH_STRENGTH lists pairings, for example
/// `COACH_STRENGTH=600-800,1400-sf flutter test test/play/coach_strength_test.dart`.
///
/// It also counts the pieces (knight or more) each side leaves to be taken for
/// nothing when it did not have to, per game.
final _given = <String, int>{};

void main() {
  final pairs = Platform.environment['COACH_STRENGTH']?.split(',') ?? const [];
  final games = int.parse(Platform.environment['COACH_GAMES'] ?? '10');

  for (final pair in pairs) {
    test('strength $pair', () async {
      final book = OpeningBook.parse(
        File(OpeningBook.assetPath).readAsStringSync(),
      );
      final names = pair.split('-');
      final scores = await Future.wait([
        for (var g = 0; g < games; g++) _game(names, g, book),
      ]);
      final gifts = [
        for (final n in names)
          '$n ${((_given['$pair $n'] ?? 0) / games).toStringAsFixed(1)}',
      ];
      final total = scores.fold<double>(0, (a, s) => a + s);
      final p = (total / games).clamp(0.02, 0.98);
      final elo = -400 * log(1 / p - 1) / ln10;
      // ignore: avoid_print
      print(
        'RESULT $pair: $total/$games (${elo.round()} Elo), '
        'pieces given away per game: $gifts',
      );
    }, timeout: const Timeout(Duration(minutes: 4)));
  }
}

/// The score (1, 0.5, 0) of the first of [names].
Future<double> _game(List<String> names, int seed, OpeningBook book) async {
  final session = await EngineSession.start(
    await ProcessEngine.start(),
    hashMb: 16,
  );
  final limited = await ProcessEngine.start();
  limited
    ..send('setoption name UCI_LimitStrength value true')
    ..send('setoption name UCI_Elo value 1320');
  final sf = await EngineSession.start(limited, hashMb: 16);
  try {
    final pickers = [
      for (final n in names)
        n == 'sf'
            ? null
            : CoachMovePicker(
                style: CoachStyle.forLevel(int.parse(n)),
                random: Random(seed * 7 + n.hashCode),
                book: book,
              ),
    ];
    Position pos = Chess.initial;
    var ply = 1;
    Square? lastTo;
    final first = seed.isEven ? Side.white : Side.black;
    while (!pos.isGameOver && ply <= 240 && pos.halfmoves < 100) {
      final picker = pickers[pos.turn == first ? 0 : 1];
      final Move move;
      if (picker == null) {
        final e = await sf.evaluate(pos.fen, depth: 8);
        final m = Move.parse(e.bestMove!)!;
        move = m is NormalMove ? pos.normalizeMove(m) : m;
      } else {
        await session.setMultiPv(picker.style.lines);
        final e = await session.evaluate(pos.fen, depth: picker.style.depth);
        move = picker.pick(pos: pos, eval: e, ply: ply, lastTo: lastTo)!;
      }
      final offer = sacrificeOf(pos, move);
      if (offer != null) {
        final e = await session.evaluate(pos.fen, depth: 10);
        final after = await session.evaluate(pos.play(move).fen, depth: 10);
        if (centipawnLoss(e.lines.first.score, after.score, pos.turn) >= 200) {
          final key = '${names.join('-')} ${names[pos.turn == first ? 0 : 1]}';
          _given[key] = (_given[key] ?? 0) + 1;
        }
      }
      lastTo = move is NormalMove ? move.to : null;
      pos = pos.play(move);
      ply++;
    }
    if (!pos.isCheckmate) return 0.5;
    return pos.turn == first ? 0 : 1;
  } finally {
    await session.dispose();
    await sf.dispose();
  }
}
