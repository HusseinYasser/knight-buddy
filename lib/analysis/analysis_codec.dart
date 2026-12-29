import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart';

import '../engine/engine_session.dart';
import '../engine/score.dart';
import '../models/parsed_game.dart';
import 'analysis_cache.dart' show hex64;

/// Turns a game's evals into the bytes of a cache file and back.
///
/// The file is gzipped JSON. Positions are stored without their FEN (the game
/// has them); [decode] rebuilds them and gives up if the game does not match.
class AnalysisCodec {
  const AnalysisCodec._();

  /// Bumped whenever the layout below changes; older files are then ignored.
  static const version = 1;

  /// The positions of [game] in order: the start, then after every ply.
  static List<String> fensOf(ParsedGame game) => [
    game.startFen,
    for (final p in game.plies) p.fenAfter,
  ];

  /// A checksum of the positions, so a file is only used for the very
  /// positions it was made from.
  static String positionsHash(ParsedGame game) {
    var h = 0xcbf29ce484222325;
    for (final fen in fensOf(game)) {
      for (final unit in fen.codeUnits) {
        h = (h ^ unit) * 0x100000001b3;
      }
      h = (h ^ 0x7c) * 0x100000001b3;
    }
    return hex64(h);
  }

  static List<int> encode(
    ParsedGame game,
    int depth,
    List<PositionEval?> evals, {
    DateTime? now,
  }) {
    final positions = <Object?>[];
    for (final e in evals) {
      positions.add([
        e!.depth,
        e.bestMove ?? '',
        for (final l in e.lines) _line(l),
      ]);
    }
    final json = jsonEncode({
      'v': version,
      'depth': depth,
      'plies': game.plies.length,
      'h': positionsHash(game),
      'savedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
      'p': positions,
      // Positions whose second-best move was looked at. Files without it are
      // from before; they stay valid.
      's': [
        for (var i = 0; i < evals.length; i++)
          if (evals[i]!.secondLook) i,
      ],
    });
    return gzip.encode(utf8.encode(json));
  }

  static String raw(ParsedGame game, int depth, List<PositionEval?> evals) =>
      utf8.decode(gzip.decode(encode(game, depth, evals)));

  /// The evals in [bytes], or null when the file is not a current, complete
  /// analysis of exactly [game]. Also reports the depth it was made at.
  static ({int depth, List<PositionEval> evals})? decode(
    ParsedGame game,
    List<int> bytes,
  ) {
    try {
      final map = jsonDecode(utf8.decode(gzip.decode(bytes)));
      if (map is! Map || map['v'] != version) return null;
      final fens = fensOf(game);
      if (map['plies'] != game.plies.length) return null;
      if (map['h'] != positionsHash(game)) return null;
      final p = map['p'] as List;
      if (p.length != fens.length) return null;
      final looked = {...(map['s'] as List? ?? const []).cast<int>()};
      final evals = <PositionEval>[];
      for (var i = 0; i < p.length; i++) {
        final row = p[i] as List;
        final best = row[1] as String;
        evals.add(
          PositionEval(
            fen: fens[i],
            depth: row[0] as int,
            bestMove: best.isEmpty ? null : best,
            secondLook: looked.contains(i),
            lines: [
              for (var k = 2; k < row.length; k++) _readLine(row[k] as List),
            ],
          ),
        );
        if (evals.last.lines.isEmpty) return null;
      }
      return (depth: map['depth'] as int, evals: evals);
    } on Object {
      return null;
    }
  }

  // [multipv, depth, kind, value, "pv moves"]; kind 0 = centipawns, 1 = mate
  // in N, 2 = checkmate on the board (value 0 = White won, 1 = Black won).
  static List<Object?> _line(EngineLine l) {
    final s = l.score;
    final int kind;
    final int value;
    if (s.winner != null) {
      kind = 2;
      value = s.winner == Side.white ? 0 : 1;
    } else if (s.mate != null) {
      kind = 1;
      value = s.mate!;
    } else {
      kind = 0;
      value = s.cp!;
    }
    return [l.multipv, l.depth, kind, value, l.pv.join(' ')];
  }

  static EngineLine _readLine(List row) {
    final value = row[3] as int;
    final Score score = switch (row[2] as int) {
      0 => Score.cp(value),
      1 => Score.mate(value),
      _ => Score.checkmate(value == 0 ? Side.white : Side.black),
    };
    final pv = row[4] as String;
    return EngineLine(
      multipv: row[0] as int,
      depth: row[1] as int,
      score: score,
      pv: pv.isEmpty ? const [] : pv.split(' '),
    );
  }
}
