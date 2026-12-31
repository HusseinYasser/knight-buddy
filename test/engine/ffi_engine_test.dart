import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:knight_buddy/engine/ffi_engine.dart';
import 'package:knight_buddy/engine/uci_engine.dart';
import 'package:stockfish/stockfish.dart';

class _Native extends Fake implements Stockfish {
  bool disposed = false;

  @override
  void dispose() => disposed = true;
}

void main() {
  test('a native engine that never gets ready is given up on', () async {
    final starting = Completer<Stockfish>();
    await expectLater(
      FfiEngine.start(
        create: () => starting.future,
        limit: const Duration(milliseconds: 20),
      ).timeout(const Duration(seconds: 2)),
      throwsA(isA<EngineException>()),
    );
    // One that comes too late is stopped, so the next one can start.
    final late = _Native();
    starting.complete(late);
    await pumpEventQueue();
    expect(late.disposed, isTrue);
  });
}
