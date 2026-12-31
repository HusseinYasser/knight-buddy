import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:stockfish/stockfish.dart';

import 'uci_engine.dart';

/// Stockfish compiled into the app and called over FFI. Android and iOS only:
/// the `stockfish` package ships no native code for other platforms.
class FfiEngine implements UciEngine {
  FfiEngine._(this._engine);

  final Stockfish _engine;
  bool _disposed = false;

  /// How long a start waits for the previous engine to finish shutting down.
  static const _startPatience = Duration(seconds: 6);
  static const _startRetryEvery = Duration(milliseconds: 120);

  /// How long a dispose waits for the native engine to really be gone.
  static const _shutdownPatience = Duration(seconds: 5);

  /// How long the native engine may take to report that it is ready. It never
  /// does when it could not be started, and everything else waits for it.
  static const _startLimit = Duration(seconds: 20);

  /// [create] and [limit] are for tests.
  static Future<FfiEngine> start({
    Future<Stockfish> Function() create = stockfishAsync,
    Duration limit = _startLimit,
  }) async {
    final deadline = DateTime.now().add(_startPatience);
    while (true) {
      try {
        // Resolves once the native engine reports it is ready.
        final starting = create();
        return FfiEngine._(
          await starting.timeout(
            limit,
            onTimeout: () {
              // Should it come after all, it must not keep the only slot.
              starting.then((late) => late.dispose(), onError: (_) {}).ignore();
              throw const EngineException('The engine did not start');
            },
          ),
        );
      } on StateError catch (e) {
        // The package keeps one engine at a time and frees its slot a moment
        // after `quit`, so a start right behind a dispose has to wait a little.
        final busy = e.message.contains('one instance');
        if (!busy || DateTime.now().isAfter(deadline)) {
          throw EngineException('Could not start Stockfish: ${e.message}');
        }
        await Future<void>.delayed(_startRetryEvery);
      }
    }
  }

  @override
  Stream<String> get output => _engine.stdout;

  @override
  void send(String command) {
    if (_disposed) return;
    _engine.stdin = command;
  }

  /// Stops the engine and returns only when the package has let go of it, so
  /// the next engine can be started straight away.
  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final state = _engine.state;
    // `quit` can only be sent to a running engine: let a starting one finish.
    if (state.value == StockfishState.starting) {
      await _until(state, (s) => s != StockfishState.starting);
    }
    if (state.value == StockfishState.ready) {
      try {
        _engine.dispose();
      } on StateError {
        // Already on its way out.
      }
    }
    await _until(
      state,
      (s) => s == StockfishState.disposed || s == StockfishState.error,
    );
  }

  /// Waits (at most [_shutdownPatience]) for [state] to satisfy [test].
  static Future<void> _until(
    ValueListenable<StockfishState> state,
    bool Function(StockfishState) test,
  ) {
    if (test(state.value)) return Future.value();
    final done = Completer<void>();
    void listener() {
      if (test(state.value) && !done.isCompleted) done.complete();
    }

    state.addListener(listener);
    return done.future
        .timeout(_shutdownPatience, onTimeout: () {})
        .whenComplete(() => state.removeListener(listener));
  }
}
