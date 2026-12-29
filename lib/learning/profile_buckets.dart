import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Where one player's data lives. The profile and the puzzle progress are kept
/// per chess.com username so that connecting another account shows that
/// account's own history, and connecting the first one again brings the first
/// one's back.
///
/// The "local" bucket holds what was collected with no account connected. It
/// starts with the data from before the profile was per account, and moves
/// into the first account that is connected afterwards (see
/// [ProfileMigration]).
///
/// '@' cannot appear in a chess.com username, so the local bucket never
/// collides with an account.
const localBucket = '@local';

/// The bucket for [username]: lower case, trimmed; [localBucket] without one.
String bucketFor(String? username) {
  final name = username?.trim().toLowerCase();
  return (name == null || name.isEmpty) ? localBucket : name;
}

/// The saved profile and puzzle progress, before and after they became per
/// account. Both are one JSON document per bucket in shared preferences.
const profileBaseKey = 'mistake-profile';
const puzzleBaseKey = 'puzzle-progress';

/// The key of [base] for [bucket], e.g. `mistake-profile:alice`.
String bucketKey(String base, String bucket) => '$base:$bucket';

/// One-time moves of saved data between buckets. Everything here is
/// idempotent: running it again changes nothing, and nothing is ever dropped
/// (when two sets of data meet, they are merged).
class ProfileMigration {
  const ProfileMigration._();

  static const _migratedFlag = 'profiles-migrated-v1';
  static const _attachedFlag = 'local-attached-v1';

  /// Brings the saved data in line with the connected [username] (or none):
  ///
  /// 1. Once ever: the old single profile and puzzle progress (keys without a
  ///    bucket) move to [username]'s bucket, or to the local bucket when no
  ///    account is connected.
  /// 2. Once ever, when the first account is connected: whatever the local
  ///    bucket holds moves into that account's bucket.
  static Future<void> run(SharedPreferences prefs, {String? username}) async {
    final account = (username == null || username.trim().isEmpty)
        ? null
        : bucketFor(username);

    if (prefs.getBool(_migratedFlag) != true) {
      final target = account ?? localBucket;
      for (final base in const [profileBaseKey, puzzleBaseKey]) {
        final old = prefs.getString(base);
        if (old != null) {
          await _moveInto(prefs, base, from: old, to: target);
          await prefs.remove(base);
        }
      }
      await prefs.setBool(_migratedFlag, true);
    }

    if (account != null && prefs.getBool(_attachedFlag) != true) {
      for (final base in const [profileBaseKey, puzzleBaseKey]) {
        final key = bucketKey(base, localBucket);
        final local = prefs.getString(key);
        if (local != null) {
          await _moveInto(prefs, base, from: local, to: account);
          await prefs.remove(key);
        }
      }
      await prefs.setBool(_attachedFlag, true);
    }
  }

  static Future<void> _moveInto(
    SharedPreferences prefs,
    String base, {
    required String from,
    required String to,
  }) async {
    final key = bucketKey(base, to);
    final existing = prefs.getString(key);
    final merged = existing == null
        ? from
        : (base == profileBaseKey
              ? mergeProfileJson(existing, from)
              : mergePuzzleJson(existing, from));
    await prefs.setString(key, merged);
  }

  /// Two saved profiles as one: every game of either, and for a game in both
  /// the one in [a] (the data already in place).
  static String mergeProfileJson(String a, String b) {
    final first = _decode(a);
    final second = _decode(b);
    if (first == null) return b;
    if (second == null) return a;
    final games = <String, Object?>{};
    for (final doc in [second, first]) {
      for (final g in (doc['games'] as List? ?? const [])) {
        if (g is Map && g['id'] is String) games[g['id'] as String] = g;
      }
    }
    var version = 1;
    for (final v in [first['v'], second['v']]) {
      if (v is int && v > version) version = v;
    }
    // The light game index of either, too (an entry in both: [a]'s).
    final index = <String, Object?>{};
    for (final doc in [second, first]) {
      for (final e in (doc['index'] as List? ?? const [])) {
        if (e is Map && e['id'] is String) index[e['id'] as String] = e;
      }
    }
    return jsonEncode({
      'v': version,
      'games': games.values.toList(),
      if (index.isNotEmpty) 'index': index.values.toList(),
    });
  }

  /// Two saved puzzle progresses as one: for a puzzle in both, the one seen
  /// last; the days solved together; the level of [a], else of [b].
  static String mergePuzzleJson(String a, String b) {
    final first = _decode(a);
    final second = _decode(b);
    if (first == null) return b;
    if (second == null) return a;
    final puzzles = <String, Object?>{};
    int seen(Object? p) => p is Map && p['l'] is int ? p['l'] as int : -1;
    for (final doc in [first, second]) {
      final p = doc['p'];
      if (p is! Map) continue;
      for (final e in p.entries) {
        final key = '${e.key}';
        final have = puzzles[key];
        if (have == null || seen(e.value) > seen(have)) puzzles[key] = e.value;
      }
    }
    final days = <String>{
      for (final d in [first['d'], second['d']])
        if (d is List) ...d.whereType<String>(),
    }.toList()..sort();
    final level = first['lv'] ?? second['lv'];
    return jsonEncode({
      'v': first['v'] ?? second['v'] ?? 1,
      'p': puzzles,
      'd': days,
      'lv': ?level,
    });
  }

  static Map<String, dynamic>? _decode(String text) {
    try {
      final json = jsonDecode(text);
      return json is Map<String, dynamic> ? json : null;
    } on Object {
      return null;
    }
  }
}
