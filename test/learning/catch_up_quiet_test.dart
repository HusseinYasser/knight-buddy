import 'dart:async';

import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/main.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/services/chesscom_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'learning_support.dart';
import 'older_games_ui_test.dart' show settle;

/// The whole app with the background catch-up switched ON, for `testuser`.
Future<(AppSession, ProfileStore)> start(
  WidgetTester t, {
  bool two = false,
  bool fail = false,
  Future<void> Function()? hold,
  Future<void> Function(ProfileStore store)? prepare,
}) async {
  SharedPreferences.setMockInitialValues({'chesscom-user': 'testuser'});
  final store = ProfileStore(storage: MemoryProfileStorage());
  await store.switchTo('testuser');
  await prepare?.call(store);
  final session = AppSession(
    client: ChessComClient(
      httpClient: fakeTestUserChessCom(two: two, fail: fail),
    ),
    profile: store,
  );
  await t.pumpWidget(
    KnightBuddyApp(
      startEngine: () async => realGameEngine(beforeGo: hold),
      session: session,
      splashDuration: Duration.zero,
    ),
  );
  return (session, store);
}

void main() {
  /// Nothing on screen talks about the background work.
  void expectSilent() {
    expect(
      find.textContaining(RegExp('analyzing', caseSensitive: false)),
      findsNothing,
    );
    expect(find.textContaining('Checking for new games'), findsNothing);
    expect(find.textContaining("Couldn't check"), findsNothing);
    expect(find.textContaining('not analyzed yet'), findsNothing);
    expect(find.text('Retry'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  }

  Future<void> openProfile(WidgetTester t) async {
    await t.tap(find.byKey(const Key('nav-more')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
    await t.tap(find.byKey(const Key('more-profile')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
  }

  void tall(WidgetTester t) {
    t.view.physicalSize = const Size(390, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  testWidgets('games are analyzed silently, and the results appear', (t) async {
    tall(t);
    final hold = Completer<void>();
    final (_, store) = await start(t, hold: () => hold.future);
    await t.pump(const Duration(milliseconds: 300));
    await t.pump(const Duration(milliseconds: 300));
    expect(store.isEmpty, isTrue, reason: 'still at work');
    expectSilent();

    hold.complete();
    await settle(t);
    expectSilent();
    expect(store.games, hasLength(1));
    // The Home card for the weak spots appears as the game lands.
    expect(find.byKey(const Key('weak-spots-card')), findsOneWidget);
  });

  testWidgets('a failure is silent too, on Home and on the profile', (t) async {
    tall(t);
    await start(t, fail: true);
    await t.pumpAndSettle();
    expectSilent();
    expect(find.byKey(const Key('analyze-game')), findsOneWidget);

    await openProfile(t);
    expect(find.byKey(const Key('profile-error')), findsNothing);

    // Asked for with the button, the outcome is shown.
    await t.tap(find.byKey(const Key('profile-analyze')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('profile-error')), findsOneWidget);
  });

  testWidgets('the profile shows a silent run only once it is asked for', (
    t,
  ) async {
    tall(t);
    final hold = Completer<void>();
    final (_, store) = await start(t, hold: () => hold.future);
    await t.pump(const Duration(milliseconds: 300));
    await openProfile(t);
    expect(find.byKey(const Key('profile-progress')), findsNothing);

    await t.tap(find.byKey(const Key('profile-analyze')));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('profile-progress')), findsOneWidget);

    hold.complete();
    await settle(t);
    expect(find.byKey(const Key('profile-done')), findsOneWidget);
    expect(store.games, hasLength(1));
  });

  testWidgets('with no account connected nothing starts', (t) async {
    SharedPreferences.setMockInitialValues({});
    final store = ProfileStore(storage: MemoryProfileStorage());
    final session = AppSession(
      client: ChessComClient(httpClient: fakeTestUserChessCom()),
      profile: store,
    );
    await t.pumpWidget(
      KnightBuddyApp(
        startEngine: () async => realGameEngine(),
        session: session,
        splashDuration: Duration.zero,
      ),
    );
    await t.pumpAndSettle();
    expect(store.isEmpty, isTrue);
  });
}
