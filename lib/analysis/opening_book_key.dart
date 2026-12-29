/// How a position is written in the opening book: the FEN without its move
/// counters (piece placement, side to move, castling, en passant square),
/// hashed to 16 hex digits so the bundled list stays small. Pure Dart, shared
/// by the app and by `tool/build_opening_book.dart`.
String bookKeyOfFen(String fen) {
  final parts = fen.trim().split(RegExp(r'\s+'));
  final key = parts.take(4).join(' ');
  return '${_fnv(key, 0xcbf29ce4)}${_fnv(key, 0x84222325)}';
}

/// FNV-1a over UTF-16 code units, 32 bits, as 8 hex digits (two seeds give 64
/// bits; Dart's own hashCode differs from run to run, so it cannot be stored).
String _fnv(String text, int seed) {
  var hash = seed & 0xffffffff;
  for (final unit in text.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}
