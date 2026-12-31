import 'dart:async';

import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/learning/mistake_tag.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/main.dart';
import 'package:knight_buddy/screens/profile_screen.dart';
import 'package:knight_buddy/services/chesscom_client.dart';
import 'package:knight_buddy/widgets/coach_avatar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/fake_engine.dart';
import '../shell/shell_support.dart';
import 'learning_support.dart';

AppSession sessionWith(
  ProfileStore store, {
  String? user = 'alice',
  bool realGame = false,
}) {
  SharedPreferences.setMockInitialValues({'chesscom-user': ?user});
  return AppSession(
    client: ChessComClient(
      httpClient: realGame ? fakeTestUserChessCom() : fakeChessCom(),
    ),
    profile: store,
  );
}

Widget app(
  AppSession session, {
  bool realEngine = false,
  Future<void> Function()? gate,
}) => KnightBuddyApp(
  autoCatchUp: false,
  startEngine: () async =>
      realEngine ? realGameEngine(beforeGo: gate) : likeableEngine(),
  session: session,
  splashDuration: Duration.zero,
);

/// A tall phone, so a lazy list builds all its cards at once.
void tall(WidgetTester t) {
  t.view.physicalSize = const Size(390, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Future<void> openMoreProfile(WidgetTester t) async {
  await t.tap(find.byKey(const Key('nav-more')));
  await t.pump();
  await t.pump(const Duration(milliseconds: 900));
  await t.tap(find.byKey(const Key('more-profile')));
  await t.pumpAndSettle();
}

void main() {
  group('Home card', () {
    testWidgets('is hidden until a game has been analyzed', (t) async {
      tall(t);
      final store = ProfileStore(storage: MemoryProfileStorage());
      await t.pumpWidget(app(sessionWith(store)));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('weak-spots-card')), findsNothing);
    });

    testWidgets('shows the top three patterns and opens the profile', (
      t,
    ) async {
      tall(t);
      final store = await populatedStore();
      await t.pumpWidget(app(sessionWith(store)));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('weak-spots-card')), findsOneWidget);
      expect(find.byKey(const Key('weak-spot-hangingPiece')), findsOneWidget);
      expect(find.text('Hanging pieces'), findsOneWidget);
      // Only three rows, never the whole list.
      final rows = find.byWidgetPredicate(
        (w) => w.key.toString().startsWith("[<'weak-spot-"),
      );
      expect(rows, findsNWidgets(3));

      await t.tap(find.byKey(const Key('weak-spots-card')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('profile-screen')), findsOneWidget);
    });

    testWidgets('appears by itself when a game finishes analyzing', (t) async {
      tall(t);
      final store = ProfileStore(storage: MemoryProfileStorage());
      await t.pumpWidget(app(sessionWith(store)));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('weak-spots-card')), findsNothing);

      final filled = await populatedStore();
      for (final g in filled.games) {
        await store.record(g, owner: store.bucket);
      }
      await t.pumpAndSettle();
      expect(find.byKey(const Key('weak-spots-card')), findsOneWidget);
    });
  });

  group('Profile screen', () {
    testWidgets('More leads to it', (t) async {
      tall(t);
      final store = await populatedStore();
      await t.pumpWidget(app(sessionWith(store)));
      await t.pumpAndSettle();
      await openMoreProfile(t);
      expect(find.byKey(const Key('profile-screen')), findsOneWidget);
    });

    testWidgets('empty: friendly text and a button to analyze', (t) async {
      tall(t);
      final store = ProfileStore(storage: MemoryProfileStorage());
      await t.pumpWidget(app(sessionWith(store)));
      await t.pumpAndSettle();
      await openMoreProfile(t);

      expect(find.byKey(const Key('profile-empty')), findsOneWidget);
      expect(find.text('Nothing here yet'), findsOneWidget);
      expect(find.byKey(const Key('profile-analyze')), findsOneWidget);
      expect(find.byKey(const Key('profile-reset')), findsNothing);
    });

    testWidgets('empty without an account: asks to connect', (t) async {
      tall(t);
      final store = ProfileStore(storage: MemoryProfileStorage());
      await t.pumpWidget(app(sessionWith(store, user: null)));
      await t.pumpAndSettle();
      await openMoreProfile(t);
      expect(find.byKey(const Key('profile-needs-account')), findsOneWidget);
      expect(find.byKey(const Key('profile-analyze')), findsNothing);
    });

    testWidgets('populated: summary, weak spots, phases and trend', (t) async {
      tall(t);
      final store = await populatedStore();
      await t.pumpWidget(app(sessionWith(store)));
      await t.pumpAndSettle();
      await openMoreProfile(t);

      expect(find.byKey(const Key('profile-summary')), findsOneWidget);
      expect(find.text('12 games analyzed'), findsOneWidget);
      expect(find.byKey(const Key('profile-tag-hangingPiece')), findsOneWidget);
      expect(find.text('Hanging pieces'), findsOneWidget);
      expect(
        find.text(
          'A piece or pawn was left where it could be taken for free, or '
          'for something worth less.\n'
          'Before each move, check what your opponent could take or attack '
          'after it.',
        ),
        findsOneWidget,
      );
      // The same habit helps against losing the queen, and is said once.
      expect(find.text(MistakeTag.blunderedQueen.label), findsOneWidget);
      expect(
        find.textContaining('Before each move, check what your opponent'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('profile-phase-opening')), findsOneWidget);
      expect(find.byKey(const Key('profile-phase-middlegame')), findsOneWidget);
      expect(find.byKey(const Key('profile-phase-endgame')), findsOneWidget);
      expect(find.textContaining('Fewer big mistakes lately'), findsOneWidget);
      expect(find.byKey(const Key('profile-reset')), findsOneWidget);
    });

    testWidgets('shows skeletons until the profile has loaded', (t) async {
      tall(t);
      final gate = Completer<String?>();
      final store = ProfileStore(storage: _SlowStorage(gate.future));
      await t.pumpWidget(
        MaterialApp(
          home: SessionScope(
            session: sessionWith(store),
            child: const ProfileScreen(),
          ),
        ),
      );
      await t.pump();
      expect(find.byKey(const Key('profile-loading')), findsOneWidget);
      unawaited(store.load());
      gate.complete(null);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('profile-loading')), findsNothing);
      expect(find.byKey(const Key('profile-empty')), findsOneWidget);
    });

    testWidgets('reset asks first, then forgets everything', (t) async {
      tall(t);
      final store = await populatedStore();
      await t.pumpWidget(app(sessionWith(store)));
      await t.pumpAndSettle();
      await openMoreProfile(t);

      await t.ensureVisible(find.byKey(const Key('profile-reset')));
      await t.tap(find.byKey(const Key('profile-reset')));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(store.games, isNotEmpty);

      await t.ensureVisible(find.byKey(const Key('profile-reset')));
      await t.tap(find.byKey(const Key('profile-reset')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('profile-reset-confirm')));
      await t.pumpAndSettle();
      expect(store.games, isEmpty);
      expect(find.byKey(const Key('profile-empty')), findsOneWidget);
    });
  });

  group('whose profile it is', () {
    testWidgets('the screen names the connected account, with the coach', (
      t,
    ) async {
      tall(t);
      final store = await populatedStore(user: 'alice');
      final session = sessionWith(store);
      await t.pumpWidget(app(session));
      await t.pumpAndSettle();
      await openMoreProfile(t);

      expect(find.byKey(const Key('profile-owner')), findsOneWidget);
      expect(find.text('Profile: alice'), findsOneWidget);
      // The coach's face is on the screen (in the summary card), once.
      expect(find.byType(CoachAvatar), findsOneWidget);
    });

    testWidgets('with no account it says so and shows nothing of another', (
      t,
    ) async {
      tall(t);
      final store = ProfileStore(storage: MemoryProfileStorage());
      final session = sessionWith(store, user: null);
      await t.pumpWidget(app(session));
      await t.pumpAndSettle();
      await openMoreProfile(t);

      expect(find.text('No account connected'), findsOneWidget);
      expect(find.byKey(const Key('profile-needs-account')), findsOneWidget);
    });

    testWidgets('reset says whose profile it forgets and keeps the others', (
      t,
    ) async {
      tall(t);
      final storage = MemoryProfileStorage();
      final store = ProfileStore(storage: storage);
      await store.switchTo('alice');
      for (final g in (await populatedStore(user: 'alice')).games) {
        await store.record(g, owner: store.bucket);
      }
      await store.switchTo('bob');
      for (final g in (await populatedStore(user: 'bob')).games.take(2)) {
        await store.record(g, owner: store.bucket);
      }
      final session = sessionWith(store, user: 'alice');
      await t.pumpWidget(app(session));
      await t.pumpAndSettle();
      await openMoreProfile(t);
      expect(store.bucket, 'alice');

      await t.ensureVisible(find.byKey(const Key('profile-reset')));
      await t.tap(find.byKey(const Key('profile-reset')));
      await t.pumpAndSettle();
      expect(find.textContaining('counted for alice'), findsOneWidget);
      await t.tap(find.byKey(const Key('profile-reset-confirm')));
      await t.pumpAndSettle();
      expect(store.isEmpty, isTrue);

      await store.switchTo('bob');
      expect(store.games, hasLength(2), reason: "bob's profile is untouched");
    });
  });

  group('analyzing recent games from the screen', () {
    testWidgets('fills the profile and says what was added', (t) async {
      tall(t);
      final store = ProfileStore(storage: MemoryProfileStorage());
      final session = sessionWith(store, user: 'testuser', realGame: true);
      await t.pumpWidget(app(session, realEngine: true));
      await t.pumpAndSettle();
      await openMoreProfile(t);

      await t.tap(find.byKey(const Key('profile-analyze')));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('profile-done')), findsOneWidget);
      expect(find.textContaining('Added 1 game.'), findsOneWidget);
      expect(store.games, hasLength(1));
      expect(find.text('1 game analyzed'), findsOneWidget);
      expect(find.byKey(const Key('profile-tag-hangingPiece')), findsOneWidget);
    });

    testWidgets('shows progress and can be cancelled', (t) async {
      tall(t);
      final store = ProfileStore(storage: MemoryProfileStorage());
      final hold = Completer<void>();
      final session = sessionWith(store, user: 'testuser', realGame: true);
      await t.pumpWidget(
        app(session, realEngine: true, gate: () => hold.future),
      );
      await t.pumpAndSettle();
      await openMoreProfile(t);

      await t.tap(find.byKey(const Key('profile-analyze')));
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('profile-progress')), findsOneWidget);
      expect(find.textContaining('Looking through your games'), findsOneWidget);

      await t.tap(find.byKey(const Key('profile-cancel')));
      await t.pumpAndSettle();
      expect(
        find.text('Stopped. Games finished so far are kept.'),
        findsOneWidget,
      );
      expect(store.games, isEmpty);
      hold.complete();
      await t.pumpAndSettle();
      // The cut-short search leaves its own 60 s timeout behind: let it run out.
      await t.pump(const Duration(minutes: 2));
    });

    testWidgets(
      'leaving the screen does not stop it: it runs in the background',
      (t) async {
        tall(t);
        final store = ProfileStore(storage: MemoryProfileStorage());
        final hold = Completer<void>();
        final session = sessionWith(store, user: 'testuser', realGame: true);
        await t.pumpWidget(
          app(session, realEngine: true, gate: () => hold.future),
        );
        await t.pumpAndSettle();
        await openMoreProfile(t);
        await t.tap(find.byKey(const Key('profile-analyze')));
        await t.pump(const Duration(milliseconds: 100));

        await t.pageBack();
        await t.pumpAndSettle();
        expect(store.games, isEmpty);
        hold.complete();
        await t.pumpAndSettle();
        await t.pump(const Duration(minutes: 2));

        expect(store.games, hasLength(1), reason: 'it finished without us');
        expect(t.takeException(), isNull);
      },
    );

    testWidgets('a chess.com problem is shown with a retry', (t) async {
      tall(t);
      final store = ProfileStore(storage: MemoryProfileStorage());
      SharedPreferences.setMockInitialValues({'chesscom-user': 'testuser'});
      final session = AppSession(
        client: ChessComClient(httpClient: fakeTestUserChessCom(fail: true)),
        profile: store,
      );
      await t.pumpWidget(app(session, realEngine: true));
      await t.pumpAndSettle();
      await openMoreProfile(t);
      await t.tap(find.byKey(const Key('profile-analyze')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('profile-error')), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });
  });
}

class _SlowStorage implements ProfileStorage {
  _SlowStorage(this._read);

  final Future<String?> _read;

  @override
  Future<String?> read(String bucket) => _read;

  @override
  Future<void> write(String bucket, String json) async {}

  @override
  Future<void> clear(String bucket) async {}
}
