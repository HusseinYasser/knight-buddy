import 'dart:async';

import 'package:knight_buddy/engine/engine_gate.dart';
import 'package:knight_buddy/engine/uci_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_engine.dart';

/// Counts how many engines exist at once.
class _Counter {
  int live = 0;
  int most = 0;
  final engines = <FakeEngine>[];

  Future<UciEngine> start() async {
    live++;
    if (live > most) most = live;
    final e = FakeEngine(onGo: (_) => const []);
    engines.add(e);
    return _Counted(e, () => live--);
  }
}

class _Counted implements UciEngine {
  _Counted(this._e, this._onDispose);

  final FakeEngine _e;
  final void Function() _onDispose;
  bool _done = false;

  @override
  Stream<String> get output => _e.output;

  @override
  void send(String command) => _e.send(command);

  @override
  Future<void> dispose() async {
    if (_done) return;
    _done = true;
    _onDispose();
    await _e.dispose();
  }
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  test('only one engine exists at a time; the next waits its turn', () async {
    final gate = EngineGate();
    final counter = _Counter();
    final start = gate.wrap(counter.start);

    final first = await start();
    var secondGot = false;
    final second = start().then((e) {
      secondGot = true;
      return e;
    });
    await settle();
    expect(secondGot, isFalse);
    expect(gate.busy, isTrue);
    expect(gate.waiting, 1);

    await first.dispose();
    final e2 = await second;
    expect(secondGot, isTrue);
    expect(counter.most, 1);

    await e2.dispose();
    expect(gate.busy, isFalse);
    expect(counter.live, 0);
  });

  test('disposing twice gives the gate back once', () async {
    final gate = EngineGate();
    final counter = _Counter();
    final start = gate.wrap(counter.start);
    final a = await start();
    final bFuture = start();
    await a.dispose();
    await a.dispose();
    final b = await bFuture;
    // A second dispose of `a` must not release b's turn.
    var cGot = false;
    final cFuture = start().then((e) => cGot = true);
    await a.dispose();
    await settle();
    expect(cGot, isFalse);
    await b.dispose();
    await cFuture;
    expect(cGot, isTrue);
  });

  test('an engine that fails to start gives the gate back', () async {
    final gate = EngineGate();
    final bad = gate.wrap(() async => throw const EngineException('no'));
    await expectLater(bad(), throwsA(isA<EngineException>()));
    expect(gate.busy, isFalse);
    final ok = await gate.wrap(_Counter().start)();
    await ok.dispose();
  });

  test('foreground waiters go before background ones', () async {
    final gate = EngineGate();
    final counter = _Counter();
    final order = <String>[];
    final holder = await gate.wrap(counter.start)();

    final background = gate.wrap(counter.start, background: true);
    final foreground = gate.wrap(counter.start);
    final b = background().then((e) {
      order.add('background');
      return e;
    });
    final f = foreground().then((e) {
      order.add('foreground');
      return e;
    });

    await holder.dispose();
    final fe = await f;
    await settle();
    expect(order, ['foreground']);
    await fe.dispose();
    final be = await b;
    expect(order, ['foreground', 'background']);
    await be.dispose();
    expect(counter.most, 1);
  });

  test(
    'a foreground request asks the running background engine to yield',
    () async {
      final gate = EngineGate();
      final counter = _Counter();
      var asked = 0;
      final background = await gate.wrap(
        counter.start,
        background: true,
        onPreempt: () => asked++,
      )();

      // A background request does not ask anyone to yield.
      unawaited(gate.wrap(counter.start, background: true)());
      await settle();
      expect(asked, 0);

      final fg = gate.wrap(counter.start)();
      await settle();
      expect(asked, 1);

      await background.dispose();
      final fe = await fg;
      await fe.dispose();
    },
  );

  test('a foreground engine is never asked to yield', () async {
    final gate = EngineGate();
    final counter = _Counter();
    var asked = 0;
    final fg = await gate.wrap(counter.start, onPreempt: () => asked++)();
    unawaited(gate.wrap(counter.start)());
    await settle();
    expect(asked, 0);
    await fg.dispose();
  });
}
