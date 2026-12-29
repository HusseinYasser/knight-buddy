import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../engine/engine_session.dart';
import '../models/parsed_game.dart';
import 'analysis_cache.dart';
import 'analysis_codec.dart';

/// [AnalysisCache] with one gzipped file per game in the app's cache folder.
/// There is no database: the file name is the index (`<game key>-d<depth>`),
/// and a file's last-modified time is how recently the game was used.
///
/// The cache is kept small, least recently used games first out: at most
/// [maxGames] games and [maxBytes] bytes. Anything that goes wrong (no folder,
/// a damaged file) just means "not cached": the game is analysed again.
class FileAnalysisCache implements AnalysisCache {
  FileAnalysisCache({
    Future<Directory> Function()? directory,
    this.maxGames = 300,
    this.maxBytes = 10 * 1024 * 1024,
    DateTime Function()? clock,
  }) : _directory = directory ?? _defaultDirectory,
       _clock = clock ?? DateTime.now;

  final int maxGames;
  final int maxBytes;
  final Future<Directory> Function() _directory;
  final DateTime Function() _clock;

  static final _name = RegExp(r'^([0-9a-f]{16})-d(\d+)\.json\.gz$');

  static Future<Directory> _defaultDirectory() async {
    final base = await getApplicationCacheDirectory();
    return Directory('${base.path}${Platform.pathSeparator}analysis-v1');
  }

  Directory? _dir;

  Future<Directory> _folder() async {
    final d = _dir ??= await _directory();
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  // One operation at a time, so a save, an eviction and a clear never race.
  Future<void> _tail = Future.value();

  Future<T> _run<T>(Future<T> Function() op, T fallback) {
    final result = _tail.then((_) async {
      try {
        return await op();
      } on Object {
        return fallback;
      }
    });
    _tail = result.then((_) {});
    return result;
  }

  static String _fileName(String key, int depth) => '$key-d$depth.json.gz';

  /// The final files of the folder (not temporary ones).
  Future<List<File>> _files(Directory d) async => [
    await for (final e in d.list())
      if (e is File && _name.hasMatch(_base(e))) e,
  ];

  static String _base(FileSystemEntity e) =>
      e.path.split(Platform.pathSeparator).last;

  @override
  Future<List<PositionEval?>?> load(ParsedGame game, int depth) =>
      _run(() async {
        final d = await _folder();
        final key = gameKey(game);
        final mine = <(File, int)>[];
        for (final f in await _files(d)) {
          final m = _name.firstMatch(_base(f))!;
          if (m.group(1) == key) mine.add((f, int.parse(m.group(2)!)));
        }
        // The deepest first.
        mine.sort((a, b) => b.$2.compareTo(a.$2));
        for (final (file, fileDepth) in mine) {
          if (fileDepth < depth) break;
          final decoded = AnalysisCodec.decode(game, await file.readAsBytes());
          if (decoded == null) {
            // Damaged, from an older layout, or not this game: drop it.
            await _delete(file);
            continue;
          }
          if (decoded.depth < depth) continue;
          await file.setLastModified(_clock()); // used just now
          return List<PositionEval?>.of(decoded.evals);
        }
        return null;
      }, null);

  @override
  Future<void> save(
    ParsedGame game,
    int depth,
    List<PositionEval?> evals, {
    bool replace = false,
  }) => _run(() async {
    if (evals.length != game.plies.length + 1 || evals.any((e) => e == null)) {
      return;
    }
    final d = await _folder();
    final key = gameKey(game);
    final older = <File>[];
    for (final f in await _files(d)) {
      final m = _name.firstMatch(_base(f))!;
      if (m.group(1) != key) continue;
      final saved = int.parse(m.group(2)!);
      if (saved == depth && replace) continue; // written over below
      if (saved >= depth) return; // as deep is already there
      older.add(f);
    }
    final bytes = AnalysisCodec.encode(game, depth, evals, now: _clock());
    final target = '${d.path}${Platform.pathSeparator}${_fileName(key, depth)}';
    // Write beside it and rename: a reader never sees half a file.
    final temp = File('$target.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    final done = await temp.rename(target);
    await done.setLastModified(_clock());
    for (final f in older) {
      await _delete(f); // the deeper result replaces a shallower one
    }
    await _evict(d);
  }, null);

  /// Removes the least recently used games until the cache fits.
  Future<void> _evict(Directory d) async {
    final entries = <(File, int, DateTime)>[];
    for (final f in await _files(d)) {
      final s = await f.stat();
      entries.add((f, s.size, s.modified));
    }
    entries.sort((a, b) => a.$3.compareTo(b.$3)); // oldest first
    var count = entries.length;
    var total = entries.fold<int>(0, (n, e) => n + e.$2);
    for (final (file, size, _) in entries) {
      if (count <= 1 || (count <= maxGames && total <= maxBytes)) break;
      await _delete(file);
      count--;
      total -= size;
    }
    // Leftovers of a write that was cut short.
    await for (final e in d.list()) {
      if (e is File && e.path.endsWith('.tmp')) {
        final age = _clock().difference((await e.stat()).modified);
        if (age > const Duration(minutes: 10)) await _delete(e);
      }
    }
  }

  Future<void> _delete(File f) async {
    try {
      await f.delete();
    } on FileSystemException {
      // Already gone.
    }
  }

  @override
  Future<void> clear() => _run(() async {
    final d = await _folder();
    await for (final e in d.list()) {
      if (e is File) await _delete(e);
    }
  }, null);

  @override
  Future<CacheStats> stats() => _run(() async {
    final d = await _folder();
    var games = 0;
    var bytes = 0;
    for (final f in await _files(d)) {
      games++;
      bytes += await f.length();
    }
    return CacheStats(games: games, bytes: bytes);
  }, CacheStats.empty);
}
