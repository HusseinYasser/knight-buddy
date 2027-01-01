import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../learning/profile_buckets.dart';
import 'library_level.dart';

/// Where the progress JSON text lives, one document per bucket (one per
/// chess.com account, see [bucketFor]). Swapped for memory in tests.
abstract class PuzzleProgressStorage {
  Future<String?> read(String bucket);
  Future<void> write(String bucket, String json);
  Future<void> clear(String bucket);
}

class PrefsPuzzleProgressStorage implements PuzzleProgressStorage {
  const PrefsPuzzleProgressStorage();

  @override
  Future<String?> read(String bucket) async =>
      (await SharedPreferences.getInstance()).getString(
        bucketKey(puzzleBaseKey, bucket),
      );

  @override
  Future<void> write(String bucket, String json) async =>
      (await SharedPreferences.getInstance()).setString(
        bucketKey(puzzleBaseKey, bucket),
        json,
      );

  @override
  Future<void> clear(String bucket) async =>
      (await SharedPreferences.getInstance()).remove(
        bucketKey(puzzleBaseKey, bucket),
      );
}

class MemoryPuzzleProgressStorage implements PuzzleProgressStorage {
  /// [json] seeds the local bucket (what a store with no account reads).
  MemoryPuzzleProgressStorage([String? json]) {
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

/// How one puzzle has gone so far, on a five-box schedule: a puzzle that was
/// not solved cleanly goes back to box 1 and is due again after a few hours; each
/// clean solve moves it up a box and pushes the next visit further away.
class PuzzleProgress {
  const PuzzleProgress({
    this.attempts = 0,
    this.solved = false,
    this.streak = 0,
    this.box = 0,
    this.lastSeen = 0,
    this.due = 0,
    this.solvedAt = 0,
  });

  /// Times it was tried (a try ends when it is solved or given up).
  final int attempts;

  /// Ever solved.
  final bool solved;

  /// Clean solves in a row.
  final int streak;

  /// 0 = never seen; 1 to 5 = the schedule box.
  final int box;

  /// Milliseconds since the epoch.
  final int lastSeen;
  final int due;

  /// When it was last solved (0 = never).
  final int solvedAt;

  bool get isNew => attempts == 0;

  bool isDue(DateTime now) => !isNew && due <= now.millisecondsSinceEpoch;

  /// Time until the next visit, by box (index = box). After a miss it is long
  /// enough that the next session does not start with the same puzzles.
  static const intervals = [
    Duration.zero,
    Duration(hours: 4),
    Duration(days: 1),
    Duration(days: 3),
    Duration(days: 7),
    Duration(days: 21),
  ];

  Map<String, Object?> toJson() => {
    'a': attempts,
    's': solved,
    'k': streak,
    'b': box,
    'l': lastSeen,
    'd': due,
    if (solvedAt > 0) 'o': solvedAt,
  };

  static PuzzleProgress? fromJson(Object? json) {
    if (json is! Map) return null;
    try {
      return PuzzleProgress(
        attempts: json['a'] as int,
        solved: json['s'] as bool,
        streak: json['k'] as int,
        box: (json['b'] as int).clamp(0, 5),
        lastSeen: json['l'] as int,
        due: json['d'] as int,
        // Records from before this was kept: solved when last seen, as far as
        // they can tell.
        solvedAt:
            json['o'] as int? ??
            (json['s'] == true && (json['k'] != 0 || json['a'] == 1)
                ? json['l'] as int
                : 0),
      );
    } on Object {
      return null;
    }
  }
}

/// What the user has done with the puzzles, kept on the phone: the schedule
/// for each puzzle, and the days on which something was solved (for the
/// streak). One record per chess.com account: [switchTo] changes whose it is.
/// Storage problems are swallowed, like the rest of the app's memory.
class PuzzleProgressStore extends ChangeNotifier {
  PuzzleProgressStore({PuzzleProgressStorage? storage})
    : _storage = storage ?? const PrefsPuzzleProgressStorage();

  static const version = 1;

  /// Solving days older than this many are forgotten.
  static const keepDays = 120;

  final PuzzleProgressStorage _storage;
  final _progress = <String, PuzzleProgress>{};
  final _days = <String>{};
  LibraryLevel? _level;
  Future<void>? _loading;
  Future<void> _writes = Future.value();
  bool _loaded = false;
  String _bucket = localBucket;

  /// Bumped by [switchTo], so a read that finishes for the account we have
  /// already left is thrown away.
  int _generation = 0;

  bool get loaded => _loaded;

  /// Whose progress this is now: a lower-case chess.com username, or
  /// [localBucket] with no account.
  String get bucket => _bucket;

  /// Shows [username]'s progress (the local one with none). Nothing is
  /// deleted: the previous account's progress stays saved.
  Future<void> switchTo(String? username) {
    final next = bucketFor(username);
    if (next == _bucket && _loading != null) return load();
    _bucket = next;
    _generation++;
    _progress.clear();
    _days.clear();
    _level = null;
    _loaded = false;
    _loading = null;
    notifyListeners();
    return load();
  }

  PuzzleProgress progressOf(String id) =>
      _progress[id] ?? const PuzzleProgress();

  /// A read-only view for the queue builder.
  Map<String, PuzzleProgress> get all => Map.unmodifiable(_progress);

  /// How hard the library puzzles are for the user now; a new player starts
  /// at [initial] (their rating).
  LibraryLevel levelFor(int initial) => _level ?? LibraryLevel.start(initial);

  /// Moves the library level after one puzzle (see [LibraryLevel]). The change
  /// is visible at once; saving happens in the background.
  Future<void> applyLevelResult({
    required bool clean,
    required int initial,
  }) async {
    if (!_loaded) await _ready();
    _level = levelFor(initial).after(clean: clean);
    notifyListeners();
    return _save();
  }

  /// Puzzles solved at least once.
  int get totalSolved => _progress.values.where((p) => p.solved).length;

  /// Reads the saved progress. Safe to call again; it reads once.
  Future<void> load() => _loading ??= _load();

  /// Waits for the progress shown now, also when [switchTo] is called in the
  /// meantime: a change to one that is not read yet would overwrite it.
  Future<void> _ready() async {
    do {
      await load();
    } while (!_loaded);
  }

  Future<void> _load() async {
    final generation = _generation;
    try {
      await _writes; // what was just recorded has to be in it
      if (generation != _generation) return;
      final raw = await _storage.read(_bucket);
      if (generation != _generation) return;
      if (raw != null) {
        final json = jsonDecode(raw);
        if (json is Map && json['v'] == version) {
          final puzzles = json['p'];
          if (puzzles is Map) {
            for (final e in puzzles.entries) {
              final p = PuzzleProgress.fromJson(e.value);
              if (p != null) _progress['${e.key}'] = p;
            }
          }
          final days = json['d'];
          if (days is List) _days.addAll(days.whereType<String>());
          _level = LibraryLevel.fromJson(json['lv']);
        }
      }
    } on Object {
      // Start empty.
    }
    if (generation != _generation) return;
    _loaded = true;
    notifyListeners();
  }

  /// Records the end of a try on [id]. [solved] is false when the user gave up
  /// (looked at the solution); [clean] is true when there were no wrong moves,
  /// no hints and no solution shown.
  Future<void> record(
    String id, {
    required bool solved,
    required bool clean,
    DateTime? now,
  }) async {
    await _ready();
    final at = now ?? DateTime.now();
    final before = progressOf(id);
    final up = solved && clean;
    final box = up ? (before.box < 1 ? 2 : (before.box + 1).clamp(1, 5)) : 1;
    final due = at.add(PuzzleProgress.intervals[box]);
    _progress[id] = PuzzleProgress(
      attempts: before.attempts + 1,
      solved: before.solved || solved,
      streak: up ? before.streak + 1 : 0,
      box: box,
      lastSeen: at.millisecondsSinceEpoch,
      due: due.millisecondsSinceEpoch,
      solvedAt: solved ? at.millisecondsSinceEpoch : before.solvedAt,
    );
    if (solved) {
      _days.add(_dayKey(at));
      _forgetOldDays(at);
    }
    notifyListeners();
    await _save();
  }

  /// Puzzles solved on [now]'s day.
  int solvedToday(DateTime now) => _progress.values
      .where((p) => p.solvedAt > 0 && _dayKey(_at(p.solvedAt)) == _dayKey(now))
      .length;

  /// Days in a row, up to today (or yesterday, if nothing is solved yet today),
  /// on which at least one puzzle was solved.
  int dayStreak(DateTime now) {
    var day = DateTime(now.year, now.month, now.day);
    if (!_days.contains(_dayKey(day))) {
      day = DateTime(day.year, day.month, day.day - 1);
    }
    var n = 0;
    while (_days.contains(_dayKey(day))) {
      n++;
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return n;
  }

  /// Forgets everything of the current account (other accounts keep theirs).
  Future<void> clear() async {
    await _ready();
    _progress.clear();
    _days.clear();
    _level = null;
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

  void _forgetOldDays(DateTime now) {
    final cutoff = _dayKey(now.subtract(const Duration(days: keepDays)));
    _days.removeWhere((d) => d.compareTo(cutoff) < 0);
  }

  static DateTime _at(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

  static String _dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  Future<void> _save() {
    final text = jsonEncode({
      'v': version,
      'p': {for (final e in _progress.entries) e.key: e.value.toJson()},
      'd': _days.toList()..sort(),
      if (_level != null) 'lv': _level!.toJson(),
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
