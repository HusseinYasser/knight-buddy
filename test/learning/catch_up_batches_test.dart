import 'dart:async';

import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/engine/engine_gate.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/screens/profile_screen.dart';
import 'package:knight_buddy/services/chesscom_client.dart';
import 'package:knight_buddy/widgets/catch_up_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catch_up_test.dart' show manyGames;
import 'learning_support.dart';

void main() {
  const rest = Duration(minutes: 10);

  /// The scope alone, for `testuser` with five games, two in a batch.
  Future<ProfileStore> open(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({'chesscom-user': 'testuser'});
    final store = ProfileStore(storage: MemoryProfileStorage());
    await store.switchTo('testuser');
    final session = AppSession(
      client: ChessComClient(httpClient: manyGames(5)),
      profile: store,
    );
    await session.load();
    await t.pumpWidget(
      CatchUpScope(
        session: session,
        startEngine: () async => realGameEngine(),
        gate: EngineGate(),
        batchSize: 2,
        child: const SizedBox(),
      ),
    );
    return store;
  }

  /// Lets a batch finish, in much less time than the rest between two.
  Future<void> work(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('one batch on opening, another after a while, then no more', (
    t,
  ) async {
    final store = await open(t);
    await work(t);
    expect(store.games, hasLength(2));

    await t.pump(const Duration(minutes: 5));
    await work(t);
    expect(store.games, hasLength(2), reason: 'the phone rests');

    await t.pump(rest);
    await work(t);
    expect(store.games, hasLength(4));

    await t.pump(rest);
    await work(t);
    expect(store.games, hasLength(5));

    // Nothing is left, so nothing more happens.
    await t.pump(rest * 3);
    await work(t);
    expect(store.games, hasLength(5));
  });

  testWidgets('no batch starts while the app is in the background', (t) async {
    final store = await open(t);
    await work(t);
    expect(store.games, hasLength(2));

    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump(rest * 3);
    await work(t);
    expect(store.games, hasLength(2));

    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump(rest);
    await work(t);
    expect(store.games.length, greaterThan(2), reason: 'it goes on');
  });

  testWidgets('a reset while a game is being analysed stays a reset', (
    t,
  ) async {
    t.view.physicalSize = const Size(800, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'chesscom-user': 'testuser'});
    final store = ProfileStore(storage: MemoryProfileStorage());
    final session = AppSession(
      client: ChessComClient(httpClient: manyGames(3)),
      profile: store,
    );
    await session.load();
    // The first game goes through; the second waits in the engine.
    final hold = Completer<void>();
    var starts = 0;
    await t.pumpWidget(
      SessionScope(
        session: session,
        child: CatchUpScope(
          session: session,
          startEngine: () async =>
              realGameEngine(beforeGo: ++starts > 1 ? () => hold.future : null),
          gate: EngineGate(),
          child: const MaterialApp(home: ProfileScreen()),
        ),
      ),
    );
    await work(t);
    expect(store.games, hasLength(1));

    final reset = find.byKey(const Key('profile-reset'));
    await t.ensureVisible(reset);
    await t.tap(reset);
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.byKey(const Key('profile-reset-confirm')));
    await t.pump(const Duration(seconds: 1));
    hold.complete();
    await work(t);
    expect(store.games, isEmpty);

    // A glance at another app does not bring them back either.
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await work(t);
    expect(store.games, isEmpty);

    // The search that was cut off has a time limit; let it run out.
    await t.pump(const Duration(minutes: 2));
  });
}
