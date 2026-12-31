import 'dart:convert' show LineSplitter;

/// [pgn] (one game) with only its tags, the moves that were played and the
/// result.
///
/// The PGN parser skips whatever it cannot read, or takes the end of it for a
/// pawn move (a Spanish `Cf3` for `f3`), which gives another game than the one
/// that was pasted. So a word among the moves that is not a move throws a
/// [FormatException] that names it. Comments, side lines, clocks and signs may
/// say anything, and so may words before move 1 or after the last move.
String plainPgn(String pgn) {
  var text = pgn
      .replaceAll(_dashes, '-')
      .replaceAll('\u00BD', '1/2')
      .replaceAll(RegExp('[\u200B-\u200D\uFE0E\uFE0F\uFEFF]'), '');
  if (text.contains(RegExp('[\u2654-\u265F]'))) {
    for (final (signs, letter) in _figurines) {
      text = text.replaceAll(RegExp('[$signs]'), letter);
    }
  }
  final out = StringBuffer();
  final words = [
    for (final w in _mainLine(text, tags: out).split(RegExp(r'[\s,]+')))
      if (w.isNotEmpty) w,
  ];
  out.writeln();

  // A title above the moves, such as "Round 3: 1. e4 e5".
  final first = words.indexWhere(_number.hasMatch);
  final title = first > 0 && !words.take(first).any((w) => _isMove(_bare(w)));

  String? unread;
  for (final word in words.skip(title ? first : 0)) {
    if (_results.contains(word)) {
      out.write(word);
      break;
    }
    final w = _bare(word);
    if (_isMove(w)) {
      if (unread != null) throw _cannotRead(unread);
      out.write('${_spelled(w)} ');
    } else if (_nullMoves.contains(w) ||
        w.contains(_letter) && !_fine.hasMatch(w)) {
      if (w.contains(RegExp(r'\d'))) throw _cannotRead(word);
      unread ??= word;
    }
  }
  return out.toString();
}

/// [move] as the rules library wants it: `O-O` for `0-0`, `a8=Q` for `a8Q`.
String _spelled(String move) => _castling.hasMatch(move)
    ? move.replaceAll(_zero, 'O')
    : move.replaceFirstMapped(
        RegExp(r'([18])=?([QRBNqrbn])(?=[+#]*$)'),
        (m) => '${m[1]}=${m[2]!.toUpperCase()}',
      );

FormatException _cannotRead(String word) {
  final shown = word.length > 20 ? '${word.substring(0, 20)}...' : word;
  return FormatException(
    'Cannot read "$shown" as a move. Moves need the English letters K, Q, R, '
    'B and N, as in Nf3.',
  );
}

final _dashes = RegExp('[\u2010-\u2015\u2212]');

const _figurines = [
  ('\u2654\u265A', 'K'),
  ('\u2655\u265B', 'Q'),
  ('\u2656\u265C', 'R'),
  ('\u2657\u265D', 'B'),
  ('\u2658\u265E', 'N'),
  ('\u2659\u265F', ''),
];

const _results = {'1-0', '0-1', '1/2-1/2', '1/2', '*'};

const _nullMoves = {'--', '0000', '@@@@'};

final _tag = RegExp(r'^\s*\[[A-Za-z0-9][\w+#=:-]*\s+"(?:[^"\\]|\\.)*"\]');
final _number = RegExp(r'^\d+[.\u2026]+');
final _zero = RegExp('[o0]');
final _castling = RegExp(r'^[oO0]-[oO0](-[oO0])?[+#]*$');

/// A move as the PGN parser reads it, all of the word and not just a part.
final _piece = RegExp(
  r'^[KQRBN]?[a-h]?[1-8]?[-x]?[a-h][1-8](=?[KQRBNkqrbn])?[+#]*$',
);

/// Letters of any alphabet.
final _letter = RegExp(r'\p{L}', unicode: true);

/// Words that belong between moves: a new move ("N"), "en passant", a time
/// such as "3.5s".
final _fine = RegExp(r'^(T?N|e\.?p|ch|check|mate|\d+([.:]\d+)*s)$');

bool _isMove(String word) => _castling.hasMatch(word) || _piece.hasMatch(word);

/// [word] without a move number in front and signs behind: `1.e4!?$14` is
/// `e4`, `exd6e.p.` is `exd6` and `Pe4+=` is `e4`.
String _bare(String word) => word
    .replaceFirst(_number, '')
    .replaceAll(RegExp(r'\$\d+|[!?]|[\u2190-\u2bff\u00B1]'), '')
    .replaceFirst(RegExp(r'[.;:]+$'), '')
    .replaceFirst(RegExp(r'(?<=[1-8OQRBN0])(\+?/?-|-/?\+|\+?/?=/?\+?)$'), '')
    .replaceFirst(RegExp(r'^P(?=[a-h])'), '')
    .replaceFirst(RegExp(r'(?<=[1-8])e\.?p$'), '');

/// The text of [pgn] outside its tags, comments and side lines. The tags go
/// to [tags].
String _mainLine(String pgn, {required StringBuffer tags}) {
  final moves = StringBuffer();
  var inComment = false;
  var depth = 0;
  for (var line in const LineSplitter().convert(pgn)) {
    if (!inComment) {
      if (line.startsWith('%')) continue; // a note for other programs
      for (Match? tag; (tag = _tag.firstMatch(line)) != null;) {
        tags.writeln(tag![0]!.trim());
        line = line.substring(tag.end);
      }
      if (line.trimLeft().startsWith('[')) continue; // a damaged tag
    }
    for (var i = 0; i < line.length; i++) {
      final c = line[i];
      if (inComment) {
        if (c == '}') inComment = false;
      } else if (c == '{') {
        inComment = true;
        moves.write(' ');
      } else if (c == ';') {
        break; // a comment up to the end of the line
      } else if (c == '(') {
        depth++;
        moves.write(' ');
      } else if (c == ')') {
        if (depth > 0) depth--;
      } else if (depth == 0) {
        moves.write(c);
      }
    }
    moves.writeln();
  }
  return moves.toString();
}
