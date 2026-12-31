import 'package:dartchess/dartchess.dart';

import 'pgn_moves.dart';

/// One half-move of a game with the position reached after it.
class PlyInfo {
  const PlyInfo({
    required this.san,
    required this.move,
    required this.fenAfter,
    required this.ply,
  });

  final String san;
  final Move move;
  final String fenAfter;

  /// 1-based half-move number (1 = White's first move).
  final int ply;
}

/// A PGN game parsed into a list of plies with FENs, ready for playback.
class ParsedGame {
  ParsedGame._({
    required this.headers,
    required this.startFen,
    required this.plies,
  });

  final Map<String, String> headers;
  final String startFen;
  final List<PlyInfo> plies;

  String get white => headers['White'] ?? 'White';
  String get black => headers['Black'] ?? 'Black';

  /// Ratings from the `WhiteElo` / `BlackElo` tags, if present and numeric.
  int? get whiteRating => int.tryParse(headers['WhiteElo'] ?? '');
  int? get blackRating => int.tryParse(headers['BlackElo'] ?? '');

  /// Titles such as `GM` from the `WhiteTitle` / `BlackTitle` tags.
  String? get whiteTitle => _nonEmpty(headers['WhiteTitle']);
  String? get blackTitle => _nonEmpty(headers['BlackTitle']);

  static String? _nonEmpty(String? s) => (s == null || s.isEmpty) ? null : s;

  /// The headers [toPgn] keeps: who played, how it ended and when, and the
  /// start position for games that do not begin from the usual one.
  static const _pgnHeaders = [
    'Event',
    'Site',
    'Date',
    'Round',
    'White',
    'Black',
    'Result',
    'WhiteElo',
    'BlackElo',
    'WhiteTitle',
    'BlackTitle',
    'TimeControl',
    'EndDate',
    'EndTime',
    'UTCDate',
    'UTCTime',
    'Link',
    'SetUp',
    'FEN',
  ];

  /// Half-move [ply] with its number, as in "12. Nf3" or "12... Nf6".
  String labelOf(int ply) =>
      '${moveNumberOf(ply)}${moverOf(ply) == Side.white ? '.' : '...'} '
      '${plies[ply - 1].san}';

  /// The side that made (or makes) the move at [ply] (1-based). Not simply
  /// "odd is White": a game can start from a position with Black to move.
  Side moverOf(int ply) => ply.isOdd ? _startSide : _startSide.opposite;

  /// The number written before the move at [ply] (1-based).
  int moveNumberOf(int ply) {
    final first =
        int.tryParse(startFen.split(' ').elementAtOrNull(5) ?? '') ?? 1;
    return first + (_startSide == Side.white ? ply - 1 : ply) ~/ 2;
  }

  Side get _startSide =>
      startFen.split(' ').elementAtOrNull(1) == 'b' ? Side.black : Side.white;

  /// The position the move at [ply] (1-based) was played from.
  String fenBefore(int ply) => ply == 1 ? startFen : plies[ply - 2].fenAfter;

  /// A compact PGN of this game (no clocks, no comments): small enough to
  /// keep on the phone, and [ParsedGame.fromPgn] reads it back to the same
  /// moves.
  String toPgn() {
    final out = StringBuffer();
    for (final key in _pgnHeaders) {
      final value = headers[key];
      if (value == null || value.isEmpty) continue;
      final clean = value.replaceAll('\\', '').replaceAll('"', "'");
      out.writeln('[$key "$clean"]');
    }
    out.writeln();
    final moves = StringBuffer();
    final startsWithBlack = startFen.split(' ').elementAtOrNull(1) == 'b';
    var number =
        int.tryParse(startFen.split(' ').elementAtOrNull(5) ?? '') ?? 1;
    for (var i = 0; i < plies.length; i++) {
      final white = (i.isEven) != startsWithBlack;
      if (white) {
        moves.write('$number. ');
      } else if (i == 0) {
        moves.write('$number... ');
      }
      moves.write('${plies[i].san} ');
      if (!white) number++;
    }
    moves.write(headers['Result'] ?? '*');
    out.write(moves);
    return out.toString();
  }

  /// This game's first [at] plies followed by [moves] (each played from the
  /// position before it): a side line, numbered as if it had been played in
  /// the game, so the move review and captions work on it unchanged.
  ParsedGame branch(int at, List<PlyInfo> moves) {
    final keep = plies.take(at.clamp(0, plies.length)).toList();
    return ParsedGame._(
      headers: headers,
      startFen: startFen,
      plies: [
        ...keep,
        for (var i = 0; i < moves.length; i++)
          PlyInfo(
            san: moves[i].san,
            move: moves[i].move,
            fenAfter: moves[i].fenAfter,
            ply: keep.length + i + 1,
          ),
      ],
    );
  }

  /// A game whose [plies] were played in the app, from the usual start
  /// position or from [startFen].
  factory ParsedGame.fromPlies(
    List<PlyInfo> plies, {
    Map<String, String> headers = const {},
    String startFen = kInitialFEN,
  }) => ParsedGame._(
    headers: headers,
    startFen: startFen,
    plies: List.unmodifiable(plies),
  );

  /// The text of the first game in [pgn]: up to the first tag that comes after
  /// moves. (The PGN parser would otherwise run two games together.)
  static String _firstGame(String pgn) {
    final tag = RegExp(r'^\s*\[\w+\s+"');
    final lines = pgn.split('\n');
    var moves = false;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].replaceFirst('\uFEFF', '').trim();
      if (tag.hasMatch(line)) {
        if (moves) return lines.take(i).join('\n');
      } else if (RegExp(r'^\d+\s*\.').hasMatch(line)) {
        moves = true;
      }
    }
    return pgn;
  }

  /// Another kind of chess, whose rules the engine and the coach do not know.
  static bool _isVariant(String? variant) {
    if (variant == null) return false;
    return Rule.fromPgn(variant) != Rule.chess ||
        RegExp('960|fischer|wild', caseSensitive: false).hasMatch(variant);
  }

  /// The longest text [ParsedGame.fromPgn] reads. A game with comments and
  /// clocks is a few thousand characters; more than this would freeze the
  /// screen.
  static const maxLength = 500000;

  /// The longest game, in half-moves. The longest serious game ever played had
  /// 269 moves.
  static const maxPlies = 1200;

  static const tooLong = 'This is too long. Paste one game at a time.';

  /// Parses the first game in [pgn]. Throws [FormatException] on bad input (a
  /// word that is not a move too, see [plainPgn]), and for anything but standard chess.
  factory ParsedGame.fromPgn(String pgn) {
    if (pgn.length > maxLength) throw const FormatException(tooLong);
    final game = PgnGame.parsePgn(plainPgn(_firstGame(pgn)));
    final variant = game.headers['Variant'];
    if (_isVariant(variant)) {
      throw FormatException(
        'Only standard chess games can be analyzed, not $variant',
      );
    }
    final Position start;
    try {
      start = PgnGame.startingPosition(game.headers);
    } catch (e) {
      throw FormatException('Invalid starting position: $e');
    }

    final plies = <PlyInfo>[];
    var pos = start;
    for (final node in game.moves.mainline()) {
      if (plies.length == maxPlies) {
        throw const FormatException(
          'Games of more than ${maxPlies ~/ 2} moves cannot be analyzed',
        );
      }
      final move = pos.parseSan(node.san);
      if (move == null) {
        throw FormatException(
          'Illegal move "${node.san}" at ply ${plies.length + 1}',
        );
      }
      pos = pos.play(move);
      plies.add(
        PlyInfo(
          san: node.san,
          move: move,
          fenAfter: pos.fen,
          ply: plies.length + 1,
        ),
      );
    }
    if (plies.isEmpty) {
      throw const FormatException('No moves found in PGN');
    }
    return ParsedGame._(
      headers: Map.of(game.headers),
      startFen: start.fen,
      plies: plies,
    );
  }
}
