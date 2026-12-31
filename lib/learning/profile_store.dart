import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/parsed_game.dart';
import 'game_index.dart';
import 'game_profile.dart';
import 'profile_buckets.dart';

/// Where the profile's JSON text lives, one document per bucket (one per
/// chess.com account, see [bucketFor]). Swapped for memory in tests.
abstract class ProfileStorage {
  Future<String?> read(String bucket);
  Future<void> write(String bucket, String json);
  Future<void> clear(String bucket);
}

class PrefsProfileStorage implements ProfileStorage {
  const PrefsProfileStorage();

  @override
  Future<String?> read(String bucket) async =>
      (await SharedPreferences.getInstance()).getString(
        bucketKey(profileBaseKey, bucket),
      );

  @override
  Future<void> write(String bucket, String json) async =>
      (await SharedPreferences.getInstance()).setString(
        bucketKey(profileBaseKey, bucket),
        json,
      );

  @override
  Future<void> clear(String bucket) async =>
      (await SharedPreferences.getInstance()).remove(
        bucketKey(profileBaseKey, bucket),
      );
}

class MemoryProfileStorage implements ProfileStorage {
  /// [json] seeds the local bucket (what a store with no account reads).
  MemoryProfileStorage([String? json]) {
    if (json != null) byBucket[localBucket] = json;
  }

  final byBucket = <String, String>{};

  /// The local bucket's document.
  String? get json => byBucket[localBucket];
  set json(String? value) => value == null
      ? byBucket.remove(localBucket)
      : byBucket[localBucket] = value;

  @override
  Future<String?> read(String bucket) async => byBucket[bucket];

  @override
  Future<void> write(String bucket, String value) async =>
      byBucket[bucket] = value;

  @override
  Future<void> clear(String bucket) async => byBucket.remove(bucket);
}

/// The user's long-term record: for each analysed game, which of their moves
/// were flagged and why. Kept on the phone only, one record per chess.com
/// account: [switchTo] changes whose it is.
///
/// Recording is idempotent: a game that is analysed again replaces its own
/// entry, so it is never counted twice. Storage problems are swallowed (the
/// profile still works for the session), like the rest of the app's memory.
class ProfileStore extends ChangeNotifier {
  ProfileStore({ProfileStorage? storage, this.maxGames = 200})
    : _storage = storage ?? const PrefsProfileStorage();

  /// The stored format. Version 2 added the engine line, the evaluation before
  /// the move, the opponent and the PGN to each game. Version 3 added, per
  /// game, the time class, result, accuracy and move counts, and the document's
  /// `index` of every fetched game. Version 1 and 2 records still load (without
  /// the new parts). Any other number is ignored, never overwritten blind.
  static const version = 3;

  /// The newest games the index keeps (it is light, about 100 bytes a game).
  static const maxIndex = 500;

  final ProfileStorage _storage;

  /// The oldest games are dropped beyond this many.
  final int maxGames;

  final _games = <String, GameProfile>{};
  final _index = <String, GameIndexEntry>{};
  Future<void>? _loading;
  Future<void> _writes = Future.value();
  bool _loaded = false;
  String _bucket = localBucket;

  /// Bumped by [switchTo], so a read that finishes for the account we have
  /// already left is thrown away.
  int _generation = 0;

  /// What is saved was written by a newer version of the app: it cannot be
  /// read here, so it is left alone instead of being overwritten.
  bool _newer = false;

  /// False until the saved profile has been read.
  bool get loaded => _loaded;

  /// Whose profile this is now: a lower-case chess.com username, or
  /// [localBucket] with no account.
  String get bucket => _bucket;

  /// Shows [username]'s profile (the local one with none). Nothing is deleted:
  /// the previous account's data stays saved for when it comes back.
  Future<void> switchTo(String? username) {
    final next = bucketFor(username);
    if (next == _bucket && _loading != null) return load();
    _bucket = next;
    _generation++;
    _games.clear();
    _index.clear();
    _loaded = false;
    _newer = false;
    _loading = null;
    notifyListeners();
    return load();
  }

  /// Newest game first.
  List<GameProfile> get games =>
      _games.values.toList()..sort((a, b) => b.playedAt.compareTo(a.playedAt));

  bool contains(String gameId) => _games.containsKey(gameId);
  bool get isEmpty => _games.isEmpty;

  /// True for a game analysed before the summaries existed, which has no
  /// accuracy or move counts yet: analysing it again fills them in.
  bool needsReanalysis(String gameId) =>
      _games[gameId]?.needsReanalysis ?? false;

  /// How many analysed games still lack what the summaries need (their move
  /// counts). Records that only predate the opening-move rule are not waiting:
  /// they show, and are brought up to date when the catch-up gets to them.
  int get reanalysisCount => _games.values.where((g) => !g.hasSummary).length;

  /// Every game the catch-up has seen (analysed or not), newest first.
  List<GameIndexEntry> get index =>
      _index.values.toList()..sort((a, b) => b.endTime.compareTo(a.endTime));

  /// Reads the saved profile. Safe to call again; it reads once.
  Future<void> load() => _loading ??= _load();

  /// Waits for the profile shown now, also when [switchTo] is called in the
  /// meantime: a change to one that is not read yet would overwrite it.
  Future<void> _ready() async {
    do {
      await load();
    } while (!_loaded);
  }

  Future<void> _load() async {
    final generation = _generation;
    var dropped = false;
    try {
      await _writes; // what was just recorded has to be in it
      if (generation != _generation) return;
      final raw = await _storage.read(_bucket);
      if (generation != _generation) return;
      if (raw != null) {
        final json = jsonDecode(raw);
        final saved = json is Map ? json['v'] : null;
        _newer = saved is int && saved > version;
        if (json is Map && const [1, 2, version].contains(json['v'])) {
          for (final e in (json['index'] as List? ?? const [])) {
            final entry = GameIndexEntry.fromJson(e);
            if (entry != null) _index[entry.id] = entry;
          }
          for (final g in (json['games'] as List? ?? const [])) {
            final game = GameProfile.fromJson(g);
            if (game == null) continue;
            if (_isOwn(game, (g as Map)[_ownerKey])) {
              _games[game.id] = game;
            } else {
              dropped = true;
            }
          }
        }
      }
    } on Object {
      // Start empty.
    }
    if (generation != _generation) return;
    _loaded = true;
    notifyListeners();
    // What does not belong here goes for good. The local bucket is left as it
    // is on disk: its games are checked when they move into an account.
    if (dropped && _bucket != localBucket) await _save();
  }

  /// Whose record it is, in the saved form.
  static const _ownerKey = 'ow';

  /// Whether a saved [game] belongs to this account. Records name their
  /// [owner]; those from before that are only kept when they are shown to be
  /// the account's own chess.com game: it is among the games chess.com listed
  /// for the account, or its PGN has the link and the account as the player.
  bool _isOwn(GameProfile game, Object? owner) {
    if (owner != null) return owner == _bucket;
    if (_bucket == localBucket) return false;
    final listed = _index[game.id];
    if (listed != null) return listed.color == game.color;
    final pgn = game.pgn;
    if (pgn == null || !isChessComLink(game.id)) return false;
    try {
      return userSideFor(ParsedGame.fromPgn(pgn), username: _bucket) ==
          game.color;
    } on FormatException {
      return false;
    }
  }

  /// Adds or replaces the entry for [game], a game of [owner]'s (a chess.com
  /// username). Refused, with false, when this is not [owner]'s profile: the
  /// account may have changed while the game was being analysed.
  Future<bool> record(GameProfile game, {required String? owner}) async {
    await _ready();
    if (bucketFor(owner) != _bucket) return false;
    _games[game.id] = game;
    _trim();
    notifyListeners();
    await _save();
    return true;
  }

  /// Adds or replaces the light entries for the games the catch-up fetched
  /// (one write for the lot). Nothing is analysed by this.
  /// Refused like [record] when this is not [owner]'s profile.
  Future<void> recordIndex(
    Iterable<GameIndexEntry> entries, {
    required String? owner,
  }) async {
    await _ready();
    if (bucketFor(owner) != _bucket) return;
    var changed = false;
    for (final e in entries) {
      final old = _index[e.id];
      if (old == null || old.toJson().toString() != e.toJson().toString()) {
        _index[e.id] = e;
        changed = true;
      }
    }
    if (!changed) return;
    _trimIndex();
    notifyListeners();
    await _save();
  }

  /// Forgets everything of the current account (other accounts keep theirs).
  Future<void> clear() async {
    await _ready();
    _games.clear();
    _index.clear();
    _newer = false;
    notifyListeners();
    final bucket = _bucket;
    _writes = _writes.then((_) async {
      try {
        await _storage.clear(bucket);
      } on Object {
        // Cleared for this session.
      }
    });
    await _writes;
  }

  void _trim() {
    if (_games.length <= maxGames) return;
    final newest = games.take(maxGames);
    final keep = {for (final g in newest) g.id: g};
    _games
      ..clear()
      ..addAll(keep);
  }

  void _trimIndex() {
    if (_index.length <= maxIndex) return;
    final newest = index.take(maxIndex);
    final keep = {for (final e in newest) e.id: e};
    _index
      ..clear()
      ..addAll(keep);
  }

  Future<void> _save() {
    if (_newer) return Future.value();
    final text = jsonEncode({
      'v': version,
      'games': [
        for (final g in games) {...g.toJson(), _ownerKey: _bucket},
      ],
      'index': [for (final e in index) e.toJson()],
    });
    final bucket = _bucket;
    _writes = _writes.then((_) async {
      try {
        await _storage.write(bucket, text);
      } on Object {
        // Kept for this session.
      }
    });
    return _writes;
  }
}
