import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../learning/profile_buckets.dart';

/// How a game against the coach ended for the user.
enum CoachResult { win, draw, loss }

/// How strong the coach plays, and how that follows the user's results:
/// 50 points up after a win, 50 down after a loss, unchanged after a draw. A
/// win with moves taken back does not make the coach stronger. The number is
/// meant like a chess.com rating, but it is an estimate.
class CoachLevel {
  const CoachLevel._(this.value);

  factory CoachLevel(int value) => CoachLevel._(value.clamp(min, max));

  /// Where a user with rapid rating [rating] (or none) starts.
  factory CoachLevel.start(int? rating) => CoachLevel(rating ?? defaultStart);

  static const min = 400;
  static const max = 2000;
  static const step = 50;
  static const defaultStart = 700;

  final int value;

  CoachLevel after(CoachResult result, {required bool helped}) =>
      switch (result) {
        CoachResult.win => helped ? this : CoachLevel(value + step),
        CoachResult.draw => this,
        CoachResult.loss => CoachLevel(value - step),
      };

  @override
  bool operator ==(Object other) => other is CoachLevel && other.value == value;

  @override
  int get hashCode => value.hashCode;
}

/// Remembers the coach's level on the phone, one per chess.com account.
/// Storage problems are swallowed, like the rest of the app's memory.
class CoachLevelStore extends ChangeNotifier {
  static const baseKey = 'coach-level';

  String _bucket = localBucket;
  CoachLevel? _level;
  int _generation = 0;

  /// The saved level, or where a user rated [rapid] starts.
  CoachLevel levelFor(int? rapid) => _level ?? CoachLevel.start(rapid);

  /// Reads [username]'s level (the local one with none).
  Future<void> switchTo(String? username) async {
    final generation = ++_generation;
    _bucket = bucketFor(username);
    _level = null;
    CoachLevel? saved;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(
        bucketKey(baseKey, _bucket),
      );
      final json = raw == null ? null : jsonDecode(raw);
      if (json is Map && json['l'] is int) saved = CoachLevel(json['l'] as int);
    } on Object {
      // Start from the rating.
    }
    if (generation != _generation) return;
    _level ??= saved;
    notifyListeners();
  }

  Future<void> set(CoachLevel level) async {
    _level = level;
    final key = bucketKey(baseKey, _bucket);
    notifyListeners();
    try {
      await (await SharedPreferences.getInstance()).setString(
        key,
        jsonEncode({'l': level.value}),
      );
    } on Object {
      // Kept for this session.
    }
  }
}
