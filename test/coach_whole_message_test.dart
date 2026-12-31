import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/coach/move_caption.dart';
import 'package:knight_buddy/engine/engine_scope.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/screens/game_viewer.dart';
import 'package:knight_buddy/theme.dart';
import 'package:knight_buddy/widgets/board_frame.dart';
import 'package:knight_buddy/widgets/coach_dialogue.dart';
import 'package:material_ui/material_ui.dart';

import 'screenshots/remembered_engine.dart';
import 'shell/shell_support.dart';

const _here = 'test/screenshots';

/// Kept in the file, so the tests also run where there is no Stockfish.
final _answers = EngineAnswers(File('$_here/engine_answers.json.gz'));

/// One of the analyzed games of the README pictures, as a pasted game.
ParsedGame _game(int i) {
  final all = jsonDecode(File('$_here/games.json').readAsStringSync()) as List;
  final g = all[i] as Map<String, dynamic>;
  return ParsedGame.fromPgn('${g['moves']} ${g['result']}');
}

Finder _key(String k) => find.byKey(Key(k));

/// Opens the game on a phone with a status bar and a gesture bar, analyzed.
Future<void> _open(
  WidgetTester t,
  ParsedGame game,
  Size size,
  double scale,
) async {
  await useRealFonts(t);
  phone(t, size);
  t.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  t.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(
    EngineScope(
      startEngine: () async => RememberedEngine(_answers),
      child: shootable(
        MaterialApp(
          theme: knightBuddyTheme(),
          debugShowCheckedModeBanner: false,
          home: GameViewer(key: UniqueKey(), game: game),
        ),
      ),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pumpAndSettle();
}

/// Whether the coach's message on the screen misses its end.
bool _isCut(WidgetTester t) {
  final text = _key('move-caption');
  if (text.evaluate().isEmpty) return false;
  final paragraph = t.renderObject<RenderParagraph>(
    find.descendant(of: text, matching: find.byType(RichText)).first,
  );
  return paragraph.didExceedMaxLines;
}

void main() {
  tearDownAll(_answers.save);

  // The board's size and place are what they were before the coach got more
  // room: it never pays for a long message.
  for (final (size, scale, board) in const [
    (Size(360, 760), 1.0, 334.0),
    (Size(360, 760), 1.3, 320.0),
    (Size(360, 800), 1.0, 360.0),
    (Size(360, 800), 1.3, 360.0),
    (Size(411, 914), 1.0, 411.0),
    (Size(411, 914), 1.3, 411.0),
  ]) {
    testWidgets('every message is whole and the board stays put at '
        '${size.width}x${size.height}, text x$scale', (t) async {
      final game = _game(0);
      await _open(t, game, size, scale);
      final place = t.getRect(find.byType(BoardFrame));
      expect(place.width, closeTo(board, 0.6));
      var messages = 0;
      for (var ply = 1; ply <= game.plies.length; ply++) {
        await t.tap(_key('next'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
        if (_key('move-caption').evaluate().isNotEmpty) messages++;
        expect(_isCut(t), isFalse, reason: 'half-move $ply');
        expect(_key('coach-more'), findsNothing, reason: 'half-move $ply');
        expect(t.getRect(find.byType(BoardFrame)), place);
        expect(t.takeException(), isNull);
      }
      expect(messages, greaterThan(20));
    });
  }

  testWidgets('a message too long for the bubble says there is more', (
    t,
  ) async {
    await useRealFonts(t);
    phone(t, const Size(320, 568));
    Future<void> say(String text) => t.pumpWidget(
      MaterialApp(
        theme: knightBuddyTheme(),
        home: Scaffold(
          body: CoachDialogue(
            moveLabel: '3. Bb5',
            hint: '',
            bestSan: null,
            review: const MoveReview(
              ply: 5,
              mover: Side.white,
              playedSan: 'Bb5',
              quality: MoveQuality.mistake,
              isMiss: false,
              winLoss: 0.2,
              bestWinChance: 0.6,
              playedWinChance: 0.4,
            ),
            caption: MoveCaption(text, CaptionTone.problem),
          ),
        ),
      ),
    );
    await say('Your bishop can be taken for free.');
    expect(_isCut(t), isFalse);
    expect(_key('coach-more'), findsNothing);

    final long = 'Nxe5 attacks the queen and the rook at once. ' * 6;
    await say(long);
    expect(_isCut(t), isTrue);
    expect(t.takeException(), isNull);
    await t.tap(_key('coach-more'));
    await t.pumpAndSettle();
    expect(_key('sheet-caption'), findsOneWidget);
  });

  for (final size in const [Size(320, 568), Size(640, 360), Size(411, 914)]) {
    testWidgets('why a pasted game is not in the profile covers nothing at '
        '${size.width}x${size.height}', (t) async {
      await t.pumpWidget(const SizedBox());
      final session = testSession(user: 'alice');
      await session.load();
      await useRealFonts(t);
      phone(t, size);
      await t.pumpWidget(
        sessionScope(
          session,
          EngineScope(
            startEngine: () async => RememberedEngine(_answers),
            child: MaterialApp(
              theme: knightBuddyTheme(),
              home: GameViewer(game: _game(0), initialOrientation: Side.white),
            ),
          ),
        ),
      );
      for (var i = 0; i < 40; i++) {
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(SnackBar), findsNothing);
      // The coach says it, whole, at the start of the game.
      final hint = find.descendant(
        of: _key('coach-hint'),
        matching: find.byType(RichText),
      );
      final said = t.renderObject<RenderParagraph>(hint);
      expect(said.text.toPlainText(), contains('added to your profile'));
      expect(said.didExceedMaxLines, isFalse);
      // And in the Options, on any move.
      await t.tap(_key('options'));
      await t.pumpAndSettle();
      expect(_key('options-note'), findsOneWidget);
    });
  }
}
