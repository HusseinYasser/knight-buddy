import 'package:flutter/services.dart';

import 'opening_book_key.dart';

/// The positions of standard opening play (from the Lichess openings dataset,
/// CC0; only the positions are kept, never the names). A move that leads to
/// one of them, and is not a real error, is just an "opening move": there are
/// many equally good ways to start a game, so it is neither "best" nor "good"
/// and does not count in the statistics.
class OpeningBook {
  const OpeningBook(this._keys);

  /// A book that knows nothing (nothing is an opening move).
  const OpeningBook.empty() : _keys = const {};

  final Set<String> _keys;

  int get length => _keys.length;
  bool get isEmpty => _keys.isEmpty;

  /// Whether the position [fenAfterMove] (the position after a move) is in
  /// the book.
  bool isBook(String fenAfterMove) =>
      _keys.contains(bookKeyOfFen(fenAfterMove));

  /// Parses the bundled text: one hashed position key per line.
  static OpeningBook parse(String text) => OpeningBook({
    for (final line in text.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  });

  static const assetPath = 'assets/openings/book_v1.txt';

  /// The book the app uses when nothing else is given. Empty until [load] has
  /// run (the app loads it before it starts; tests that want the real book
  /// load it too).
  static OpeningBook current = const OpeningBook.empty();

  /// Reads the bundled book and makes it [current].
  static Future<OpeningBook> load({AssetBundle? bundle}) async {
    final text = await (bundle ?? rootBundle).loadString(assetPath);
    return current = parse(text);
  }
}
