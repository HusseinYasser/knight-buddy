import 'package:dartchess/dartchess.dart';

/// Converts a line of UCI moves, starting from [fen], to SAN, stopping at the
/// first move that is illegal and after at most [maxPlies] moves.
List<String> uciLineToSan(String fen, List<String> uci, {int maxPlies = 6}) {
  final out = <String>[];
  Position pos;
  try {
    pos = Chess.fromSetup(Setup.parseFen(fen));
  } on Object {
    return out;
  }
  for (final text in uci.take(maxPlies)) {
    final move = parseUciMove(pos, text);
    if (move == null) break;
    final (next, san) = pos.makeSan(move);
    out.add(san);
    pos = next;
  }
  return out;
}

/// Parses a UCI move for [pos] (handling the engine's `e1g1` castling
/// notation) and returns it only if it is legal.
Move? parseUciMove(Position pos, String uci) {
  try {
    var move = Move.parse(uci);
    if (move is NormalMove) move = pos.normalizeMove(move);
    if (move == null || !pos.isLegal(move)) return null;
    return move;
  } on Object {
    return null;
  }
}

/// Formats SAN moves with move numbers, e.g. `14... Bg4+ 15. Re2 Qxe2#`.
/// [fullmove] and [turn] describe the position the first move is played from.
String formatSanLine(
  List<String> san, {
  required int fullmove,
  required Side turn,
}) {
  final parts = <String>[];
  var number = fullmove;
  var side = turn;
  for (var i = 0; i < san.length; i++) {
    if (side == Side.white) {
      parts.add('$number. ${san[i]}');
    } else {
      parts.add(i == 0 ? '$number... ${san[i]}' : san[i]);
      number++;
    }
    side = side.opposite;
  }
  return parts.join(' ');
}
