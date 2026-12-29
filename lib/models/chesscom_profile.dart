/// The public profile of a chess.com player.
class ChessComProfile {
  const ChessComProfile({
    required this.username,
    this.avatarUrl,
    this.title,
    this.name,
  });

  final String username;

  /// Null when the player has no avatar.
  final String? avatarUrl;

  /// `GM`, `IM`, ... or null for untitled players.
  final String? title;

  /// The player's real name, if they shared it.
  final String? name;

  factory ChessComProfile.fromJson(Map<String, dynamic> json) =>
      ChessComProfile(
        username: _text(json['username']) ?? '',
        avatarUrl: _text(json['avatar']),
        title: _text(json['title']),
        name: _text(json['name']),
      );

  static String? _text(Object? value) => value is String ? value : null;
}
