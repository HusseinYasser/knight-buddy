import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../coach/san_line.dart' show parseUciMove;
import 'puzzle.dart';
import 'puzzle_progress_store.dart';
import 'puzzle_theme.dart';

/// The themed puzzles: a small pack built from the Lichess puzzle database
/// (CC0; see assets/puzzles/README.md and tool/build_puzzle_pack.py).
///
/// The pack is read lazily, the first time the Puzzles tab asks, and parsed
/// off the UI thread.
class PuzzleLibrary extends ChangeNotifier {
  PuzzleLibrary({
    Future<String> Function()? readPack,
    Future<PackParse> Function(String text)? parse,
  }) : _readPack = readPack ?? _readAsset,
       _parse = parse ?? ((text) => compute(parsePack, text));

  /// A library that is already loaded (tests, previews).
  PuzzleLibrary.ready(List<Puzzle> puzzles)
    : _readPack = _readAsset,
      _parse = ((text) => compute(parsePack, text)),
      _status = LibraryStatus.ready,
      _loading = Future.value(),
      _puzzles = List.unmodifiable(puzzles) {
    _index();
  }

  static const asset = 'assets/puzzles/pack_v3.csv';

  static Future<String> _readAsset() => rootBundle.loadString(asset);

  final Future<String> Function() _readPack;
  final Future<PackParse> Function(String text) _parse;

  LibraryStatus _status = LibraryStatus.idle;
  List<Puzzle> _puzzles = const [];
  Future<void>? _loading;
  String? _error;
  final _perTheme = <String, int>{};

  LibraryStatus get status => _status;
  bool get isReady => _status == LibraryStatus.ready;
  String? get error => _error;
  List<Puzzle> get puzzles => _puzzles;

  /// Reads the pack once. Calling it again while loading, or after it worked,
  /// does nothing; after a failure use [retry].
  Future<void> load() => _loading ??= _load();

  Future<void> retry() {
    if (_status == LibraryStatus.loading) return _loading!;
    _loading = null;
    return load();
  }

  Future<void> _load() async {
    _status = LibraryStatus.loading;
    _error = null;
    notifyListeners();
    try {
      final text = await _readPack();
      final parsed = await _parse(text);
      if (parsed.puzzles.isEmpty) {
        throw const FormatException('The puzzle pack is empty.');
      }
      _puzzles = List.unmodifiable(parsed.puzzles);
      _index();
      _status = LibraryStatus.ready;
    } on Object catch (e) {
      _status = LibraryStatus.failed;
      _error = e is FormatException ? e.message : 'The puzzles could not load.';
      _loading = null;
    }
    notifyListeners();
  }

  void _index() {
    _perTheme.clear();
    for (final p in _puzzles) {
      for (final t in p.themes) {
        _perTheme[t] = (_perTheme[t] ?? 0) + 1;
      }
    }
  }

  /// How many puzzles the pack holds for [theme].
  int countFor(String theme) => _perTheme[theme] ?? 0;

  /// The puzzles with any of [themes] (all of them when it is empty).
  List<Puzzle> withThemes(Set<String> themes) => themes.isEmpty
      ? _puzzles
      : [
          for (final p in _puzzles)
            if (p.themes.any(themes.contains)) p,
        ];
}

enum LibraryStatus { idle, loading, ready, failed }

/// The result of reading the pack text: the puzzles, and how many rows could
/// not be used (a row whose moves do not play is dropped, never shown).
class PackParse {
  const PackParse(this.puzzles, this.skipped);

  final List<Puzzle> puzzles;
  final int skipped;
}

/// Prefix that keeps library ids apart from the ids of the user's own puzzles
/// in the progress store.
const libraryIdPrefix = 'lc:';

/// Parses the pack text (header, then `id,fen,moves,rating,themes` rows).
///
/// The pack's FEN is the position BEFORE the opponent's first move, so the
/// first move is played here and the puzzle starts after it, with the user to
/// move. Top level so it can run in an isolate.
PackParse parsePack(String text) {
  final puzzles = <Puzzle>[];
  var skipped = 0;
  final lines = text.split('\n');
  for (var i = 1; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty) continue;
    final puzzle = puzzleFromRow(line);
    if (puzzle == null) {
      skipped++;
    } else {
      puzzles.add(puzzle);
    }
  }
  return PackParse(puzzles, skipped);
}

/// One pack row as a puzzle, or null if it is malformed or its moves do not
/// play from the position.
Puzzle? puzzleFromRow(String line) {
  final f = line.split(',');
  if (f.length != 5) return null;
  final rating = int.tryParse(f[3]);
  final moves = f[2].split(' ');
  if (rating == null || moves.length < 2 || moves.length.isOdd) return null;
  try {
    Position pos = Chess.fromSetup(Setup.parseFen(f[1]));
    final first = parseUciMove(pos, moves.first);
    if (first == null) return null;
    pos = pos.play(first);
    final start = pos.fen;
    // Every move of the line has to be playable.
    var check = pos;
    for (final m in moves.skip(1)) {
      final move = parseUciMove(check, m);
      if (move == null) return null;
      check = check.play(move);
    }
    final themes = f[4].split(' ').where((t) => t.isNotEmpty).toList();
    return Puzzle(
      id: '$libraryIdPrefix${f[0]}',
      fen: start,
      solution: moves.skip(1).toList(),
      source: PuzzleSource.library,
      themes: themes,
      rating: rating,
      mateIn: _mateIn(themes),
    );
  } on Object {
    return null;
  }
}

int? _mateIn(List<String> themes) {
  for (final t in themes) {
    switch (t) {
      case 'mateIn1':
        return 1;
      case 'mateIn2':
        return 2;
      case 'mateIn3':
        return 3;
    }
  }
  return null;
}

/// Whether [theme] is about checkmate (mate in N, back-rank mate, ...).
bool isMateTheme(String theme) =>
    theme == 'mate' || theme.startsWith('mateIn') || theme.endsWith('Mate');

/// Whether [p] is tagged with any checkmate theme.
bool hasMateTheme(Puzzle p) => p.themes.any(isMateTheme);

/// The library puzzles to do next, at most [limit].
///
/// Puzzles of the wanted [themes] (any, when empty) that are due again come
/// first, with a new one slipped in after every two of them, like the user's
/// own puzzles. New ones are those never tried, nearest to [target] first, so
/// a puzzle already solved is not offered again until it is due. [band]
/// limits them to one difficulty band. Puzzles in [skip] (already
/// seen in this session) are left out.
List<Puzzle> pickLibrary(
  List<Puzzle> pack,
  Map<String, PuzzleProgress> progress, {
  Set<String> themes = const {},
  required int target,
  Difficulty? band,
  DateTime? now,
  int limit = 10,
  Set<String> skip = const {},
}) {
  final at = now ?? DateTime.now();
  final due = <Puzzle>[];
  final fresh = <Puzzle>[];
  for (final p in pack) {
    if (skip.contains(p.id)) continue;
    if (themes.isNotEmpty && !p.themes.any(themes.contains)) continue;
    // Due ones too: "Hard" must not bring back easy puzzles.
    if (band != null && !band.contains(p.rating ?? target)) continue;
    final state = progress[p.id];
    if (state == null || state.isNew) {
      fresh.add(p);
    } else if (state.isDue(at)) {
      due.add(p);
    }
  }
  due.sort((a, b) {
    final byDue = progress[a.id]!.due.compareTo(progress[b.id]!.due);
    return byDue != 0 ? byDue : a.id.compareTo(b.id);
  });
  int distance(Puzzle p) => ((p.rating ?? target) - target).abs();
  // A theme that is not about mates should not hand out mate puzzles: Lichess
  // tags many "hanging piece" puzzles that end in mate too. They come last.
  final wantsMate = themes.isEmpty || themes.any(isMateTheme);
  int mateLast(Puzzle p) => !wantsMate && hasMateTheme(p) ? 1 : 0;
  fresh.sort((a, b) {
    final byMate = mateLast(a).compareTo(mateLast(b));
    if (byMate != 0) return byMate;
    final byDistance = distance(a).compareTo(distance(b));
    return byDistance != 0 ? byDistance : a.id.compareTo(b.id);
  });

  final out = <Puzzle>[];
  var d = 0;
  var f = 0;
  while (out.length < limit && (d < due.length || f < fresh.length)) {
    final wantNew = (out.length % 3 == 2) || d >= due.length;
    if (wantNew && f < fresh.length) {
      out.add(fresh[f++]);
    } else if (d < due.length) {
      out.add(due[d++]);
    } else {
      out.add(fresh[f++]);
    }
  }
  return out;
}

/// When everything in the chosen themes has been done: the ones seen longest
/// ago, for "practise again".
List<Puzzle> practiceLibraryAgain(
  List<Puzzle> pack,
  Map<String, PuzzleProgress> progress, {
  Set<String> themes = const {},
  Difficulty? band,
  int limit = 10,
  Set<String> skip = const {},
}) {
  final list =
      [
        for (final p in pack)
          if (!skip.contains(p.id) &&
              (themes.isEmpty || p.themes.any(themes.contains)) &&
              (band == null || band.contains(p.rating ?? band.target)))
            p,
      ]..sort((a, b) {
        final wantsMate = themes.isEmpty || themes.any(isMateTheme);
        final ma = !wantsMate && hasMateTheme(a) ? 1 : 0;
        final mb = !wantsMate && hasMateTheme(b) ? 1 : 0;
        if (ma != mb) return ma.compareTo(mb);
        final la = progress[a.id]?.lastSeen ?? 0;
        final lb = progress[b.id]?.lastSeen ?? 0;
        return la != lb ? la.compareTo(lb) : a.id.compareTo(b.id);
      });
  return list.take(limit).toList();
}

/// How many puzzles of [themes] the pack has (inside [band], when one is
/// chosen) and how many of them [progress] says were solved. The one place the
/// numbers on the Puzzles tab come from, so a tile, a card and the solver all
/// say the same thing.
({int total, int solved}) themeCount(
  List<Puzzle> pack,
  Map<String, PuzzleProgress> progress,
  Iterable<String> themes, {
  Difficulty? band,
}) {
  final wanted = themes.toSet();
  var total = 0;
  var solved = 0;
  for (final p in pack) {
    if (wanted.isNotEmpty && !p.themes.any(wanted.contains)) continue;
    if (band != null && !band.contains(p.rating ?? band.target)) continue;
    total++;
    if (progress[p.id]?.solved ?? false) solved++;
  }
  return (total: total, solved: solved);
}
