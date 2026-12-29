import 'dart:async';

import 'uci_engine.dart';

/// Lets only one engine run at a time.
///
/// The Stockfish that is built into the phone app can exist once at a time
/// (a second start fails), and the app has several things that want it: the
/// game viewer, the puzzle judge and the background catch-up. Every engine
/// starter goes through [wrap]; a caller waits its turn, and gets the engine
/// when the one before it has disposed of its own.
///
/// Background work gives way: a foreground request that finds a background
/// engine running asks it to stop with its `onPreempt` callback, and when
/// the engine is free it goes to the foreground waiters first.
class EngineGate {
  _Lease? _held;
  final _waiting = <_Waiter>[];

  /// True while some engine (or a start in progress) holds the gate.
  bool get busy => _held != null;

  /// How many callers are waiting for their turn.
  int get waiting => _waiting.length;

  /// [start], but it first waits for the gate, and the engine it returns gives
  /// the gate back when it is disposed.
  Future<UciEngine> Function() wrap(
    Future<UciEngine> Function() start, {
    bool background = false,
    void Function()? onPreempt,
  }) => () async {
    final lease = _Lease(background: background, onPreempt: onPreempt);
    await _acquire(lease);
    try {
      return _LeasedEngine(await start(), () => _release(lease));
    } on Object {
      _release(lease);
      rethrow;
    }
  };

  Future<void> _acquire(_Lease lease) {
    if (_held == null) {
      _held = lease;
      return Future.value();
    }
    final waiter = _Waiter(lease);
    _waiting.add(waiter);
    if (!lease.background && _held!.background) _held!.onPreempt?.call();
    return waiter.turn.future;
  }

  void _release(_Lease lease) {
    if (!identical(_held, lease)) return;
    _held = null;
    if (_waiting.isEmpty) return;
    final next = _waiting.firstWhere(
      (w) => !w.lease.background,
      orElse: () => _waiting.first,
    );
    _waiting.remove(next);
    _held = next.lease;
    next.turn.complete();
  }
}

class _Lease {
  _Lease({required this.background, this.onPreempt});

  final bool background;
  final void Function()? onPreempt;
}

class _Waiter {
  _Waiter(this.lease);

  final _Lease lease;
  final turn = Completer<void>();
}

/// An engine that gives the gate back when it is disposed (once).
class _LeasedEngine implements UciEngine {
  _LeasedEngine(this._inner, this._release);

  final UciEngine _inner;
  final void Function() _release;
  bool _disposed = false;

  @override
  Stream<String> get output => _inner.output;

  @override
  void send(String command) => _inner.send(command);

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      await _inner.dispose();
    } finally {
      _release();
    }
  }
}
