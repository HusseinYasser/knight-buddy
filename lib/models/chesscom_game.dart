/// Outcome of a game from one player's point of view.
enum GameOutcome { win, loss, draw }

/// A finished game as returned by the chess.com public API.
class ChessComGame {
  const ChessComGame({
    required this.url,
    required this.pgn,
    required this.whiteName,
    required this.blackName,
    required this.whiteRating,
    required this.blackRating,
    required this.whiteResult,
    required this.blackResult,
    required this.timeClass,
    required this.timeControl,
    required this.endTime,
    required this.rated,
  });

  final String url;
  final String pgn;
  final String whiteName;
  final String blackName;
  final int? whiteRating;
  final int? blackRating;

  /// chess.com result code for each side, e.g. `win`, `resigned`, `agreed`.
  final String whiteResult;
  final String blackResult;

  /// `bullet`, `blitz`, `rapid` or `daily`.
  final String timeClass;
  final String timeControl;
  final DateTime endTime;
  final bool rated;

  static const _drawCodes = {
    'agreed',
    'repetition',
    'repeat',
    'stalemate',
    'insufficient',
    '50move',
    'timevsinsufficient',
  };

  /// Parses one entry of the `games` array. Returns null for entries that
  /// are not standard chess or lack a PGN (e.g. variants), or are damaged.
  static ChessComGame? tryParse(Object? json) {
    if (json is! Map) return null;
    try {
      return _parse(json);
    } on TypeError {
      return null;
    }
  }

  static ChessComGame? _parse(Map<Object?, Object?> json) {
    if (json['rules'] != 'chess') return null;
    final pgn = json['pgn'];
    final white = json['white'];
    final black = json['black'];
    final endTime = json['end_time'];
    if (pgn is! String || white is! Map || black is! Map || endTime is! int) {
      return null;
    }
    return ChessComGame(
      url: (json['url'] as String?) ?? '',
      pgn: pgn,
      whiteName: (white['username'] as String?) ?? 'White',
      blackName: (black['username'] as String?) ?? 'Black',
      whiteRating: white['rating'] as int?,
      blackRating: black['rating'] as int?,
      whiteResult: (white['result'] as String?) ?? '',
      blackResult: (black['result'] as String?) ?? '',
      timeClass: (json['time_class'] as String?) ?? '',
      timeControl: (json['time_control'] as String?) ?? '',
      endTime: DateTime.fromMillisecondsSinceEpoch(endTime * 1000, isUtc: true),
      rated: (json['rated'] as bool?) ?? false,
    );
  }

  /// A short label for the time control: `300` -> `5 min`, `180+2` -> `3+2`,
  /// `1/86400` (daily) -> `1 day`.
  String get timeControlLabel {
    final daily = RegExp(r'^1/(\d+)$').firstMatch(timeControl);
    if (daily != null) {
      final days = (int.parse(daily.group(1)!) / 86400).round();
      return days <= 1 ? '1 day' : '$days days';
    }
    final parts = timeControl.split('+');
    final base = int.tryParse(parts.first);
    if (base == null) return timeControl;
    final inc = parts.length > 1 ? int.tryParse(parts[1]) : null;
    if (inc == null || inc == 0) {
      return base % 60 == 0 ? '${base ~/ 60} min' : '$base s';
    }
    return base % 60 == 0 ? '${base ~/ 60}+$inc' : '$base+$inc';
  }

  bool isWhite(String username) =>
      whiteName.toLowerCase() == username.toLowerCase();

  String opponentOf(String username) =>
      isWhite(username) ? blackName : whiteName;

  int? opponentRatingOf(String username) =>
      isWhite(username) ? blackRating : whiteRating;

  /// Null when the game has no result (it was aborted).
  GameOutcome? outcomeFor(String username) {
    final mine = isWhite(username) ? whiteResult : blackResult;
    if (mine == 'win') return GameOutcome.win;
    if (_drawCodes.contains(mine)) return GameOutcome.draw;
    if (mine == 'aborted') return null;
    return GameOutcome.loss;
  }
}
