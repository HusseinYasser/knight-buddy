import '../engine/engine_session.dart';
import '../models/parsed_game.dart';

/// How much the cache holds.
class CacheStats {
  const CacheStats({required this.games, required this.bytes});

  final int games;
  final int bytes;

  static const empty = CacheStats(games: 0, bytes: 0);
}

/// Remembers the engine's verdict on every position of a game, so opening a
/// game that was analysed before does not start the engine again.
///
/// Only complete analyses are kept. A cached result is good for any request at
/// the same depth or shallower.
abstract class AnalysisCache {
  /// The saved evals of [game] (one per position, the start position first),
  /// or null when there is none at [depth] or deeper. Loading a game marks it
  /// as recently used.
  Future<List<PositionEval?>?> load(ParsedGame game, int depth);

  /// Keeps [evals] for [game]. Ignored unless every position is present, or
  /// when a result at least as deep is already saved; with [replace], a result
  /// of the same depth is replaced (by one that says more).
  Future<void> save(
    ParsedGame game,
    int depth,
    List<PositionEval?> evals, {
    bool replace = false,
  });

  /// Forgets everything.
  Future<void> clear();

  Future<CacheStats> stats();
}

/// The cache that remembers nothing (the default, and what tests use).
class NoAnalysisCache implements AnalysisCache {
  const NoAnalysisCache();

  @override
  Future<List<PositionEval?>?> load(ParsedGame game, int depth) async => null;

  @override
  Future<void> save(
    ParsedGame game,
    int depth,
    List<PositionEval?> evals, {
    bool replace = false,
  }) async {}

  @override
  Future<void> clear() async {}

  @override
  Future<CacheStats> stats() async => CacheStats.empty;
}

/// A cache kept in memory, for tests.
class MemoryAnalysisCache implements AnalysisCache {
  final _entries = <String, (int, List<PositionEval?>)>{};

  /// How many loads found something / saves stored something.
  int hits = 0;
  int saves = 0;

  @override
  Future<List<PositionEval?>?> load(ParsedGame game, int depth) async {
    final e = _entries[gameKey(game)];
    if (e == null || e.$1 < depth) return null;
    hits++;
    return List.of(e.$2);
  }

  @override
  Future<void> save(
    ParsedGame game,
    int depth,
    List<PositionEval?> evals, {
    bool replace = false,
  }) async {
    if (evals.any((e) => e == null)) return;
    final key = gameKey(game);
    final old = _entries[key];
    if (old != null && (replace ? old.$1 > depth : old.$1 >= depth)) return;
    _entries[key] = (depth, List.of(evals));
    saves++;
  }

  @override
  Future<void> clear() async => _entries.clear();

  @override
  Future<CacheStats> stats() async =>
      CacheStats(games: _entries.length, bytes: 0);
}

/// A stable id for a game: the same start position and moves always give the
/// same key, wherever the game came from (pasted, or fetched from chess.com).
String gameKey(ParsedGame game) {
  // FNV-1a, 64 bit. Not secret: it only has to be stable and well spread, and
  // a load double-checks the positions anyway.
  var h = 0xcbf29ce484222325;
  void mix(String s) {
    for (final unit in s.codeUnits) {
      h = (h ^ unit) * 0x100000001b3;
    }
  }

  mix(game.startFen);
  for (final p in game.plies) {
    mix(' ');
    mix(p.san);
  }
  return hex64(h);
}

/// [h] as 16 hex digits, treating the 64 bits as unsigned.
String hex64(int h) =>
    (h >>> 32).toRadixString(16).padLeft(8, '0') +
    (h & 0xffffffff).toRadixString(16).padLeft(8, '0');
