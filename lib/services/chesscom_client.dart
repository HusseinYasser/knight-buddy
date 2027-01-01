import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/chesscom_game.dart';
import '../models/chesscom_profile.dart';
import '../models/chesscom_stats.dart';

/// Thrown for any problem fetching from chess.com, with a user-facing message.
class ChessComException implements Exception {
  const ChessComException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Minimal client for the chess.com public (read-only) API.
/// Docs: https://www.chess.com/news/view/published-data-api
class ChessComClient {
  ChessComClient({http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  static const _host = 'api.chess.com';
  // chess.com asks API clients to identify themselves. Generic on purpose.
  static const _headers = {'User-Agent': 'KnightBuddy/1.0'};

  static const _unexpected = ChessComException(
    'Unexpected response from chess.com',
  );

  final http.Client _http;

  /// [username] as it goes into an address: only what chess.com allows in a
  /// name, so nothing typed can lead to another page.
  static String _checked(String username) {
    final name = username.trim().toLowerCase();
    if (name.isEmpty) {
      throw const ChessComException('Enter a chess.com username');
    }
    if (!RegExp(r'^[a-z0-9_-]{1,50}$').hasMatch(name)) {
      throw const ChessComException(
        'A chess.com username has only letters, numbers, - and _',
      );
    }
    return name;
  }

  /// A link to a month of games. Links come from chess.com's reply, and only
  /// those that lead back to its API are followed.
  static Uri _archive(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != _host ||
        !uri.path.startsWith('/pub/player/')) {
      throw _unexpected;
    }
    return uri;
  }

  /// Fetches the player's games from their most recent [months] monthly
  /// archives, newest first. Variants and games without a PGN are skipped.
  Future<List<ChessComGame>> fetchRecentGames(
    String username, {
    int months = 2,
  }) async {
    final name = _checked(username);

    final archives = await _getJson(
      Uri.https(_host, '/pub/player/$name/games/archives'),
      notFound: 'No chess.com user named "$username"',
    );
    final listed = archives['archives'];
    if (listed is! List?) throw _unexpected;
    final urls = [
      for (final url in listed ?? const [])
        if (url is String) _archive(url) else throw _unexpected,
    ];
    if (urls.isEmpty) return const [];

    final games = <ChessComGame>[];
    // Archive URLs are chronological; take the last [months] and newest first.
    for (final url in urls.reversed.take(months)) {
      final month = await _getJson(url, notFound: 'Game archive not found');
      final listed = month['games'];
      if (listed is! List?) throw _unexpected;
      for (final g in listed ?? const []) {
        final parsed = ChessComGame.tryParse(g);
        if (parsed != null) games.add(parsed);
      }
    }
    games.sort((a, b) => b.endTime.compareTo(a.endTime));
    return games;
  }

  /// Fetches a player's public profile (avatar, title, name).
  Future<ChessComProfile> fetchProfile(String username) async {
    final name = _checked(username);
    final json = await _getJson(
      Uri.https(_host, '/pub/player/$name'),
      notFound: 'No chess.com user named "$username"',
    );
    return ChessComProfile.fromJson(json);
  }

  /// Fetches a player's current ratings (rapid, blitz, bullet).
  Future<ChessComStats> fetchStats(String username) async {
    final name = _checked(username);
    final json = await _getJson(
      Uri.https(_host, '/pub/player/$name/stats'),
      notFound: 'No chess.com user named "$username"',
    );
    return ChessComStats.fromJson(json);
  }

  Future<Map<String, dynamic>> _getJson(
    Uri uri, {
    required String notFound,
  }) async {
    final http.Response res;
    try {
      res = await _http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const ChessComException('chess.com took too long to respond');
    } on Exception {
      throw const ChessComException(
        'Could not reach chess.com. Check your connection.',
      );
    }
    if (res.statusCode == 404) throw ChessComException(notFound);
    if (res.statusCode == 429) {
      throw const ChessComException('Too many requests. Try again shortly.');
    }
    if (res.statusCode >= 500) {
      throw const ChessComException(
        "chess.com isn't answering right now. Try again in a while.",
      );
    }
    if (res.statusCode != 200) {
      throw ChessComException('chess.com error (HTTP ${res.statusCode})');
    }
    try {
      final body = json.decode(res.body);
      if (body is Map<String, dynamic>) return body;
    } on FormatException {
      // Said below.
    }
    throw _unexpected;
  }
}
