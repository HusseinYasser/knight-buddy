import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/engine/engine_scope.dart';
import 'package:knight_buddy/learning/mistake_tag.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/screens/game_viewer.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../coach/real_game_fixture.dart';
import 'learning_support.dart';

void main() {
  group('the viewer feeds the profile', () {
    Future<ProfileStore> open(
      WidgetTester t, {
      String? user,
      Side orientation = Side.black,
      ProfileStore? into,
      bool fromChessCom = true,
    }) async {
      SharedPreferences.setMockInitialValues({'chesscom-user': ?user});
      final store = into ?? ProfileStore(storage: MemoryProfileStorage());
      final session = AppSession(profile: store);
      await session.load();
      await t.pumpWidget(
        SessionScope(
          session: session,
          child: EngineScope(
            startEngine: () async => realGameEngine(),
            child: MaterialApp(
              home: GameViewer(
                game: ParsedGame.fromPgn(realGamePgn),
                initialOrientation: orientation,
                fromChessCom: fromChessCom,
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      return store;
    }

    testWidgets('records the mistakes of the connected player', (t) async {
      final store = await open(t, user: 'TestPlayerTwo');
      final game = store.games.single;
      expect(game.color, Side.black);
      expect([for (final m in game.flagged) m.ply], [4, 12]);
      expect(game.flagged.first.tags, [MistakeTag.hangingPiece]);
      expect(find.byKey(const Key('not-in-profile')), findsNothing);
    });

    testWidgets('the connected name decides the side, not the board', (
      t,
    ) async {
      final store = await open(
        t,
        user: 'TestOpponent',
        orientation: Side.black,
      );
      final game = store.games.single;
      expect(game.color, Side.white);
      expect([for (final m in game.flagged) m.ply], [3, 7, 9, 11, 13]);
    });

    testWidgets('a pasted game is analyzed but never counted', (t) async {
      final store = await open(t, user: 'TestPlayerTwo', fromChessCom: false);
      expect(store.isEmpty, isTrue);
      expect(
        find.text("Pasted games aren't added to your profile."),
        findsOneWidget,
      );
    });

    testWidgets('a game the connected user did not play is not recorded', (
      t,
    ) async {
      final store = await open(t, user: 'someoneelse');
      expect(store.isEmpty, isTrue);
      // The analysis itself ran (the eval is there); only the note says why
      // nothing was added.
      expect(find.byKey(const Key('not-in-profile')), findsOneWidget);
      expect(
        find.text(
          "This game isn't added to your profile: you weren't a player.",
        ),
        findsOneWidget,
      );
    });

    testWidgets('with no account connected nothing is recorded, with a note', (
      t,
    ) async {
      final store = await open(t, orientation: Side.black);
      expect(store.isEmpty, isTrue);
      expect(find.byKey(const Key('not-in-profile')), findsOneWidget);
      expect(find.textContaining('no chess.com account'), findsOneWidget);
    });

    testWidgets('opening the same game again does not count it twice', (
      t,
    ) async {
      final store = await open(t, user: 'TestPlayerTwo');
      await open(t, user: 'TestPlayerTwo', into: store);
      expect(store.games, hasLength(1));
    });

    testWidgets('a viewer with no session still works', (t) async {
      await t.pumpWidget(
        EngineScope(
          startEngine: () async => realGameEngine(),
          child: MaterialApp(
            home: GameViewer(game: ParsedGame.fromPgn(realGamePgn)),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(GameViewer), findsOneWidget);
    });
  });
}
