/// A player's current ratings per time class, from the chess.com stats API.
/// A rating is null when the player has never played that time class.
class ChessComStats {
  const ChessComStats({this.rapid, this.blitz, this.bullet});

  final int? rapid;
  final int? blitz;
  final int? bullet;

  factory ChessComStats.fromJson(Map<String, dynamic> json) => ChessComStats(
    rapid: _rating(json['chess_rapid']),
    blitz: _rating(json['chess_blitz']),
    bullet: _rating(json['chess_bullet']),
  );

  /// `{"last": {"rating": 624, ...}, ...}` -> 624.
  static int? _rating(Object? mode) {
    if (mode is! Map) return null;
    final last = mode['last'];
    if (last is! Map) return null;
    final rating = last['rating'];
    return rating is int ? rating : null;
  }
}
