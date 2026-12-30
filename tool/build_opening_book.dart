// Builds assets/openings/book_v1.txt from the Lichess openings dataset
// (https://github.com/lichess-org/chess-openings, CC0).
//
//   for f in a b c d e; do curl -sLO \
//     https://raw.githubusercontent.com/lichess-org/chess-openings/master/$f.tsv; done
//   dart run tool/build_opening_book.dart <dir with the five .tsv> \
//     assets/openings/book_v1.txt
//
// Every line of the dataset is played from the start position; each position
// reached (after every move of the line) goes into the book as a hashed key.
// Names and ECO codes are NOT written: only positions are used. The output is
// sorted, so two runs give identical bytes.
import 'dart:io' as io;

import 'package:knight_buddy/analysis/opening_book_key.dart';
import 'package:dartchess/dartchess.dart';

void main(List<String> args) {
  if (args.length != 2) {
    io.stderr.writeln('usage: build_opening_book <tsv dir> <out file>');
    io.exit(64);
  }
  final keys = <String>{bookKeyOfFen(Chess.initial.fen)};
  var lines = 0;
  var skipped = 0;
  for (final f in ['a', 'b', 'c', 'd', 'e']) {
    final rows = io.File('${args[0]}/$f.tsv').readAsLinesSync();
    for (final row in rows.skip(1)) {
      final cols = row.split('\t');
      if (cols.length < 3) continue;
      lines++;
      var pos = Chess.initial;
      var ok = true;
      for (final raw in cols[2].split(RegExp(r'\s+'))) {
        // Skip move numbers such as "1." or "12...".
        if (raw.isEmpty || RegExp(r'^\d+\.+$').hasMatch(raw)) continue;
        final move = pos.parseSan(raw);
        if (move == null) {
          ok = false;
          break;
        }
        pos = pos.play(move) as Chess;
        keys.add(bookKeyOfFen(pos.fen));
      }
      if (!ok) skipped++;
    }
  }
  final sorted = keys.toList()..sort();
  io.File(args[1]).writeAsStringSync('${sorted.join('\n')}\n');
  io.stdout.writeln(
    '${sorted.length} positions from $lines lines ($skipped had an '
    'unreadable move, their readable part was kept)',
  );
}
