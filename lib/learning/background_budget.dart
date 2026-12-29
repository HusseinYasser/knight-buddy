import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How much the app may analyse on its own, to spare the phone's battery: a
/// number of games a day, and nothing at all while the battery is low. Runs
/// the user asked for do not go through it.
class BackgroundBudget {
  BackgroundBudget({
    this.perDay = 15,
    DateTime Function()? clock,
    Future<bool> Function()? batteryOk,
  }) : _clock = clock ?? DateTime.now,
       _batteryOk = batteryOk ?? _askPhone;

  final int perDay;
  final DateTime Function() _clock;
  final Future<bool> Function() _batteryOk;

  static const _key = 'background-games';
  static const _channel = MethodChannel('knightbuddy/battery');

  String get _today {
    final d = _clock();
    return '${d.year}-${d.month}-${d.day}';
  }

  Future<int> _used() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      final parts = saved?.split(' ') ?? const [];
      if (parts.length != 2 || parts[0] != _today) return 0;
      return int.tryParse(parts[1]) ?? 0;
    } on Object {
      return 0;
    }
  }

  /// Games that may still be analysed today.
  Future<int> left() async => math.max(0, perDay - await _used());

  /// Counts one game.
  Future<void> spend() async {
    final used = await _used() + 1;
    try {
      await (await SharedPreferences.getInstance()).setString(
        _key,
        '$_today $used',
      );
    } on Object {
      // Not counted: the size of a batch still limits the work.
    }
  }

  /// False in battery saver mode, or below 20% when not charging.
  Future<bool> batteryOk() => _batteryOk();

  static Future<bool> _askPhone() async {
    try {
      return await _channel.invokeMethod<bool>('ok') ?? true;
    } on Object {
      return true; // Not Android: nothing to ask.
    }
  }
}
