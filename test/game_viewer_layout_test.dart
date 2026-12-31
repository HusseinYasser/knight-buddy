import 'dart:io' as io;

import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/widgets/move_strip.dart';
import 'package:knight_buddy/widgets/board_frame.dart';
import 'package:knight_buddy/coach/move_caption.dart';
import 'package:knight_buddy/screens/viewer_layout.dart';
import 'package:knight_buddy/widgets/board_theme.dart';
import 'package:knight_buddy/widgets/captured_pieces_row.dart';
import 'package:knight_buddy/widgets/coach_dialogue.dart';
import 'package:knight_buddy/widgets/eval_bar.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/widgets/next_flag_button.dart';
import 'package:knight_buddy/widgets/piece_style.dart';
import 'package:knight_buddy/widgets/player_card.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'review_viewer_test.dart' show storyApp;
import 'support/plain_text.dart';

/// Flutter's test font (Ahem) is much wider than a real one, which makes text
/// wrap far more than on a phone. Load the real Roboto from the SDK so the
/// layout checks mean something.
bool _fontLoaded = false;
Future<void> useRealFont(WidgetTester t) async {
  if (_fontLoaded) return;
  final root = io.Platform.environment['FLUTTER_ROOT'] ?? '';
  final dir = '$root/bin/cache/artifacts/material_fonts';
  final files = ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf'];
  if (!files.every((f) => io.File('$dir/$f').existsSync())) {
    fail('Roboto not found in $dir (set FLUTTER_ROOT)');
  }
  await t.runAsync(() async {
    final loader = FontLoader('Roboto');
    for (final f in files) {
      loader.addFont(
        Future.value(
          ByteData.sublistView(io.File('$dir/$f').readAsBytesSync()),
        ),
      );
    }
    await loader.load();
  });
  _fontLoaded = true;
}

Future<void> openAt(
  WidgetTester t,
  Size size, {
  int ply = 4,
  ParsedGame? game,
}) async {
  await useRealFont(t);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(storyApp(game: game));
  await t.pumpAndSettle();
  for (var i = 0; i < ply; i++) {
    await t.tap(find.byKey(const Key('next')));
    await t.pump();
  }
  await t.pumpAndSettle();
}

Rect rect(WidgetTester t, Finder f) => t.getRect(f);
Rect keyRect(WidgetTester t, String k) => rect(t, find.byKey(Key(k)));

void main() {
  group('board-first layout (portrait)', () {
    for (final size in const [Size(390, 844), Size(360, 760), Size(411, 914)]) {
      testWidgets(
        'the board spans the screen width at ${size.width}x${size.height}',
        (tester) async {
          await openAt(tester, size);
          final board = rect(tester, find.byType(BoardFrame));
          // Edge to edge, whenever the height allows (360x760 is the tight one).
          expect(board.width, greaterThanOrEqualTo(size.width - 100));
          if (size.width >= 390) expect(board.width, size.width);
          expect(board.width, closeTo(board.height, 0.01));
          expect(board.left, greaterThanOrEqualTo(0));
          expect(board.right, lessThanOrEqualTo(size.width));
        },
      );
    }

    for (final size in const [Size(390, 844), Size(411, 914)]) {
      testWidgets(
        'strip, eval bar, coach, board and toolbar fit without scrolling at '
        '${size.width}x${size.height}',
        (tester) async {
          await openAt(tester, size);
          final strip = keyRect(tester, 'move-strip');
          final bar = keyRect(tester, 'eval-bar');
          final coach = keyRect(tester, 'coach-card');
          final board = rect(tester, find.byType(BoardFrame));
          final toolbar = keyRect(tester, 'next-flag');
          // Top to bottom: strip, eval bar, coach dialogue, board, toolbar.
          expect(strip.bottom, lessThanOrEqualTo(bar.top));
          expect(bar.bottom, lessThanOrEqualTo(coach.top));
          expect(coach.bottom, lessThanOrEqualTo(board.top));
          expect(board.bottom, lessThanOrEqualTo(toolbar.top));
          expect(toolbar.bottom, lessThanOrEqualTo(size.height));
          // The whole bar spans the width and so does the board.
          // The bar sits inside the 16dp margins, with the score beside it.
          expect(bar.left, 16);
          expect(bar.right, lessThan(size.width - 16));
          expect(board.width, lessThanOrEqualTo(size.width));
        },
      );
    }

    testWidgets(
      'on a short 360x640 screen the board and toolbar stay visible',
      (tester) async {
        await openAt(tester, const Size(360, 640));
        final board = rect(tester, find.byType(BoardFrame));
        final toolbar = keyRect(tester, 'next-flag');
        expect(board.bottom, lessThanOrEqualTo(toolbar.top));
        // The rest of the page scrolls instead of overflowing.
        expect(find.byKey(const Key('coach-card')), findsOneWidget);
      },
    );

    testWidgets('the move list is at the top, the toolbar at the bottom', (
      tester,
    ) async {
      await openAt(tester, const Size(390, 844));
      final strip = keyRect(tester, 'move-strip');
      final board = rect(tester, find.byType(BoardFrame));
      final toolbar = keyRect(tester, 'next-flag');
      expect(strip.bottom, lessThan(board.top));
      expect(toolbar.top, greaterThan(board.bottom));
    });
  });

  group('stable layout and system insets', () {
    testWidgets('the board never moves, whatever the coach says', (
      tester,
    ) async {
      await openAt(tester, const Size(390, 844), ply: 0);
      final top = rect(tester, find.byType(BoardFrame)).top;
      final slot = keyRect(tester, 'coach-card').height;
      for (var i = 0; i < 6; i++) {
        await tester.tap(find.byKey(const Key('next')));
        await tester.pumpAndSettle();
        expect(rect(tester, find.byType(BoardFrame)).top, top);
        expect(keyRect(tester, 'coach-card').height, slot);
      }
    });

    testWidgets('a very long caption is cut off and the slot keeps its size', (
      tester,
    ) async {
      await useRealFont(tester);
      Widget dialogue(String text) => MaterialApp(
        home: Scaffold(
          body: CoachDialogue(
            moveLabel: '3. Bb5',
            hint: '',
            review: null,
            bestSan: null,
            caption: MoveCaption(text, CaptionTone.neutral),
          ),
        ),
      );
      await tester.pumpWidget(dialogue('Short.'));
      final short = tester.getSize(find.byKey(const Key('coach-card')));
      await tester.pumpWidget(dialogue('A very long sentence. ' * 40));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byKey(const Key('coach-card'))), short);
    });

    for (final size in const [Size(390, 844), Size(411, 914)]) {
      testWidgets(
        'status bar and gesture bar insets leave everything on screen at '
        '${size.width}x${size.height}',
        (tester) async {
          await useRealFont(tester);
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.view.padding = const FakeViewPadding(top: 40, bottom: 34);
          tester.view.viewPadding = const FakeViewPadding(top: 40, bottom: 34);
          addTearDown(tester.view.reset);
          await tester.pumpWidget(storyApp());
          await tester.pumpAndSettle();

          final back = keyRect(tester, 'back');
          expect(
            back.top,
            greaterThanOrEqualTo(40 + 8),
          ); // below the status bar
          expect(back.width, greaterThanOrEqualTo(48));
          expect(back.left, greaterThanOrEqualTo(8));
          final toolbar = keyRect(tester, 'next-flag');
          // Clear of the gesture bar, with a little air.
          expect(toolbar.bottom, lessThanOrEqualTo(size.height - 34 - 16));
          final board = rect(tester, find.byType(BoardFrame));
          expect(board.bottom, lessThanOrEqualTo(toolbar.top));
          expect(board.width, size.width); // edge to edge
          // Nothing to scroll: the content fits.
          final scroll = tester.state<ScrollableState>(
            find.byWidgetPredicate(
              (w) => w is Scrollable && w.axis == Axis.vertical,
            ),
          );
          expect(scroll.position.maxScrollExtent, closeTo(0, 0.01));
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  testWidgets('the Options sheet picks the piece set for the whole screen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => pieceSetNotifier.value = PieceSet.cburnett);
    await openAt(
      tester,
      const Size(390, 844),
      game: ParsedGame.fromPgn('1. e4 d5 2. exd5 Qxd5 3. Nc3 Qa5 *'),
    );
    expect(pieceSetNotifier.value, PieceSet.cburnett);
    await tester.tap(find.byKey(const Key('options')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('piece-set-celtic')));
    await tester.tap(find.byKey(const Key('piece-set-celtic')));
    await tester.pumpAndSettle();
    expect(pieceSetNotifier.value, PieceSet.celtic);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('piece-set'), 'celtic');
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    final board = tester.widget<Chessboard>(find.byType(Chessboard));
    expect(board.settings.pieceAssets, PieceSet.celtic.assets);
    // The pieces in the move strip and the captured ones too.
    for (final part in [MoveStrip, CapturedPiecesRow]) {
      final images = tester.widgetList<Image>(
        find.descendant(of: find.byType(part), matching: find.byType(Image)),
      );
      expect(images, isNotEmpty, reason: '$part');
      for (final image in images) {
        expect(PieceSet.celtic.assets.values, contains(image.image));
      }
    }
  });

  testWidgets('player rows keep clear of the board and their captures', (
    tester,
  ) async {
    await openAt(tester, const Size(390, 844), ply: 4);
    final board = rect(tester, find.byType(BoardFrame));
    expect(
      board.top - keyRect(tester, 'card-top').bottom,
      greaterThanOrEqualTo(12),
    );
    expect(
      keyRect(tester, 'card-bottom').top - board.bottom,
      greaterThanOrEqualTo(12),
    );
    // The captured pieces sit under the opponent's name with air between.
    final name = rect(
      tester,
      find.descendant(
        of: find.byKey(const Key('card-top')),
        matching: find.byKey(const Key('player-name')),
      ),
    );
    final captured = rect(
      tester,
      find.descendant(
        of: find.byKey(const Key('card-top')),
        matching: find.byKey(const Key('captured-row')),
      ),
    );
    expect(captured.top - name.bottom, greaterThanOrEqualTo(8));
    expect(captured.left, name.left);
  });

  testWidgets(
    'footer and move strip sit on the page, with no band of their own',
    (tester) async {
      await openAt(tester, const Size(390, 844));
      for (final key in ['move-strip', 'next-flag']) {
        // Nothing between the widget and the page paints a surface behind it.
        final ancestors = find.ancestor(
          of: find.byKey(Key(key)),
          matching: find.byWidgetPredicate(
            (w) =>
                (w is Material &&
                    w.type != MaterialType.transparency &&
                    w.color != null &&
                    w.color!.a > 0 &&
                    w.elevation > 0) ||
                (w is ColoredBox && w.color.a > 0 && key == 'move-strip'),
          ),
        );
        expect(ancestors, findsNothing, reason: key);
      }
      final toolbar = tester.widget<Material>(
        find
            .ancestor(
              of: find.byKey(const Key('options')),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(toolbar.elevation, 0);
      final avatar = tester.getSize(
        find.descendant(
          of: find.byKey(const Key('card-top')),
          matching: find.byKey(const Key('avatar-placeholder')),
        ),
      );
      expect(avatar, const Size(48, 52));
    },
  );

  group('the Next mistake button', () {
    for (final width in const [360.0, 390.0, 411.0]) {
      for (final enabled in const [true, false]) {
        testWidgets('keeps its text clear of the edges at $width, '
            '${enabled ? 'enabled' : 'disabled'}, two-digit counter', (
          tester,
        ) async {
          await useRealFont(tester);
          // The toolbar gives it 7/16 of the width, less a 6dp margin each side.
          final w = width * 7 / 16 - 12;
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: w,
                    height: 48,
                    child: NextFlagButton(
                      key: const Key('b'),
                      label: 'Next good move',
                      counter: '12 of 15',
                      onPressed: enabled ? () {} : null,
                    ),
                  ),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          final button = tester.getRect(find.byKey(const Key('b')));
          final label = tester.getRect(find.text('Next good move'));
          final counter = tester.getRect(find.text('12 of 15'));
          for (final r in [label, counter]) {
            expect(r.left - button.left, greaterThanOrEqualTo(16));
            expect(button.right - r.right, greaterThanOrEqualTo(16));
            expect(r.top - button.top, greaterThanOrEqualTo(8));
            expect(button.bottom - r.bottom, greaterThanOrEqualTo(8));
          }
        });
      }
    }
  });

  testWidgets('captured icons keep one size whatever is captured', (
    tester,
  ) async {
    Future<Set<double>> sizes(
      List<Role> roles,
      int advantage,
      double width,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: width,
              child: CapturedPiecesRow(
                pieces: roles,
                pieceColor: Side.black,
                advantage: advantage,
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      return {
        for (final w in tester.widgetList<Image>(find.byType(Image))) w.width!,
      };
    }

    final many = [
      ...List.filled(8, Role.pawn),
      ...List.filled(2, Role.knight),
      ...List.filled(2, Role.bishop),
      ...List.filled(2, Role.rook),
      Role.queen,
    ];
    final results = [
      await sizes([Role.pawn], 0, 260),
      await sizes([Role.pawn, Role.knight], 3, 260),
      await sizes(many, 0, 260),
      await sizes(many, 12, 260),
      await sizes(many, 12, 180), // a narrow row squeezes spacing, not icons
    ];
    for (final r in results) {
      expect(r, {CapturedPiecesRow.icon});
    }
    // The +N slot is reserved: the pieces start at the same place with or
    // without it.
    await sizes([Role.pawn], 0, 260);
    final without = tester.getTopLeft(find.byKey(const Key('captured-pawn')));
    await sizes([Role.pawn], 5, 260);
    expect(tester.getTopLeft(find.byKey(const Key('captured-pawn'))), without);
    // And a long row never leaves its box.
    await sizes(many, 12, 180);
    final box = tester.getRect(find.byKey(const Key('captured-row')));
    for (final img in tester.widgetList(find.byType(Image)).toList()) {
      expect(img, isNotNull);
    }
    final pill = tester.getRect(find.byKey(const Key('captured-pieces')));
    expect(pill.right, lessThanOrEqualTo(box.right));
  });

  group('height-adaptive spacing', () {
    const fixed = 270.0 + 34; // blocks that never change, with a 34dp inset

    ViewerMetrics at(double width, double height) => computeViewerMetrics(
      width: width,
      height: height - 96, // header with a 40dp status bar
      fixed: fixed,
    );

    test('taller screens get airier gaps, shorter ones tighter', () {
      final short = at(360, 640).gaps;
      final mid = at(390, 844).gaps;
      final tall = at(411, 914).gaps;
      expect(tall.rowBoard, greaterThanOrEqualTo(mid.rowBoard));
      expect(mid.rowBoard, greaterThanOrEqualTo(short.rowBoard));
      expect(tall.rowFooter, greaterThanOrEqualTo(mid.rowFooter));
      expect(tall.total, greaterThan(short.total));
    });

    test('every gap stays inside its range and the footer gap is >= 8', () {
      for (final h in [640.0, 760.0, 844.0, 914.0, 1000.0]) {
        final g = at(390, h).gaps;
        expect(g.rowBoard, inInclusiveRange(12, 32));
        expect(g.evalCoach, inInclusiveRange(8, 16));
        expect(g.coachRow, inInclusiveRange(8, 16));
        expect(g.rowFooter, greaterThanOrEqualTo(8));
      }
    });

    test('the board keeps priority: the full width at 390x844 and 411x914', () {
      expect(at(390, 844).board, 390);
      expect(at(411, 914).board, 411);
      expect(at(390, 1400).board, 390);
    });

    test('the space used adds up to the height available', () {
      for (final h in [760.0, 844.0, 914.0, 1100.0]) {
        final m = at(390, h);
        expect(m.board + m.gaps.total, closeTo(h - 96 - fixed, 0.01));
      }
    });

    testWidgets('gaps on screen follow the screen height', (tester) async {
      Future<double> gapAt(Size size) async {
        await openAt(tester, size, ply: 2);
        final board = rect(tester, find.byType(BoardFrame));
        return board.top - keyRect(tester, 'card-top').bottom;
      }

      final g844 = await gapAt(const Size(390, 844));
      final g914 = await gapAt(const Size(411, 914));
      expect(g914, greaterThanOrEqualTo(g844));
      expect(g844, greaterThanOrEqualTo(12));
    });

    testWidgets(
      'the eval bar, coach and rows are spaced, the footer gap is >= 8',
      (tester) async {
        await openAt(tester, const Size(390, 844));
        final bar = keyRect(tester, 'eval-bar');
        final coach = keyRect(tester, 'coach-card');
        final top = keyRect(tester, 'card-top');
        final bottom = keyRect(tester, 'card-bottom');
        final toolbar = keyRect(tester, 'next-flag');
        expect(coach.top - bar.bottom, greaterThanOrEqualTo(8));
        expect(top.top - coach.bottom, greaterThanOrEqualTo(8));
        expect(toolbar.top - bottom.bottom, greaterThanOrEqualTo(8));
      },
    );
  });

  testWidgets('the coach slot is compact', (tester) async {
    await openAt(tester, const Size(390, 844));
    // Four small lines and the headline, and no more.
    expect(keyRect(tester, 'coach-card').height, lessThanOrEqualTo(80));
  });

  group('header, strip and board', () {
    testWidgets('the header shows the logo, not the player names', (
      tester,
    ) async {
      await openAt(tester, const Size(390, 844));
      expect(find.byKey(const Key('app-logo')), findsOneWidget);
      final logo = keyRect(tester, 'app-logo');
      expect(logo.center.dx, closeTo(195, 1)); // centred
      expect(find.byKey(const Key('flip-board')), findsOneWidget);
    });

    testWidgets('moves are numbered per pair and knights get an icon', (
      tester,
    ) async {
      await openAt(tester, const Size(390, 844), ply: 0);
      expect(find.text('1.'), findsOneWidget);
      expect(find.text('2.'), findsOneWidget);
      // 1. e4 has no icon; 3. Nf3 has the knight's.
      expect(
        find.descendant(
          of: find.byKey(const Key('move-1')),
          matching: find.byType(Image),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('move-3')),
          matching: find.byKey(const Key('figurine-N')),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the board uses our cream and green squares', (tester) async {
      await openAt(tester, const Size(390, 844));
      final board = tester.widget<Chessboard>(find.byType(Chessboard));
      expect(board.settings.colorScheme, knightBuddyBoard);
    });
  });

  group('no overflow', () {
    for (final size in const [
      Size(390, 844),
      Size(360, 760),
      Size(360, 640),
      Size(411, 914),
      Size(800, 600),
      Size(844, 390),
    ]) {
      testWidgets('on every move at ${size.width}x${size.height}', (
        tester,
      ) async {
        await openAt(tester, size, ply: 0);
        for (var i = 0; i < 6; i++) {
          await tester.tap(find.byKey(const Key('next')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        // The Options sheet fits too.
        await tester.tap(find.byKey(const Key('options')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('filter-mistakes')), findsOneWidget);
      });
    }
  });

  testWidgets('in landscape the board is on the left at full height', (
    tester,
  ) async {
    await openAt(tester, const Size(800, 600));
    final board = rect(tester, find.byType(BoardFrame));
    final coach = keyRect(tester, 'coach-card');
    expect(board.left, 0);
    expect(coach.left, greaterThanOrEqualTo(board.right));
    // As tall as the screen allows (minus the app bar and the eval strip).
    expect(board.height, greaterThan(400));
  });

  group('toolbar', () {
    testWidgets('long-pressing Back / Forward jumps to the first / last move', (
      tester,
    ) async {
      await openAt(tester, const Size(390, 844), ply: 3);
      expect(findPlain('2. Nf3'), findsOneWidget);
      await tester.longPress(find.byKey(const Key('next')));
      await tester.pumpAndSettle();
      expect(find.text('3... a6'), findsOneWidget);
      await tester.longPress(find.byKey(const Key('prev')));
      await tester.pumpAndSettle();
      expect(find.text('Start position'), findsOneWidget);
    });

    testWidgets('Back is greyed out at the start and Forward at the end', (
      tester,
    ) async {
      await openAt(tester, const Size(390, 844), ply: 0);
      InkWell ink(String k) => tester.widget<InkWell>(
        find.descendant(of: find.byKey(Key(k)), matching: find.byType(InkWell)),
      );
      expect(ink('prev').onTap, isNull);
      expect(ink('next').onTap, isNotNull);
      await tester.longPress(find.byKey(const Key('next')));
      await tester.pumpAndSettle();
      expect(ink('prev').onTap, isNotNull);
      expect(ink('next').onTap, isNull);
    });

    testWidgets('the big button names what it jumps to', (tester) async {
      await openAt(tester, const Size(390, 844), ply: 0);
      expect(find.text('Next mistake'), findsOneWidget);
      await tester.tap(find.byKey(const Key('options')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('filter-misses')));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5)); // close the sheet
      await tester.pumpAndSettle();
      expect(find.text('Next miss'), findsOneWidget);
    });
  });

  group('eval bar', () {
    Future<void> pumpBar(WidgetTester t, Score? s, Side o) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              child: EvalBar(score: s, orientation: o),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    testWidgets('shows the score inside the bar and has real height', (
      tester,
    ) async {
      await pumpBar(tester, const Score.cp(120), Side.white);
      expect(tester.getSize(find.byKey(const Key('eval-bar'))).height, 8);
      expect(
        tester.getSize(find.byKey(const Key('eval-bar'))).width,
        greaterThan(200),
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('eval-bar-label'))).data,
        '+1.20',
      );
    });

    testWidgets(
      'your side fills from the left, whichever way the board faces',
      (tester) async {
        Rect lightPart() => tester.getRect(
          find.descendant(
            of: find.byKey(const Key('eval-bar')),
            matching: find.byWidgetPredicate(
              (w) => w is ColoredBox && w.color == const Color(0xFFF2F2F2),
            ),
          ),
        );
        // White is clearly winning.
        await pumpBar(tester, const Score.cp(400), Side.white);
        final bar = tester.getRect(find.byKey(const Key('eval-bar')));
        expect(lightPart().left, bar.left); // white's part starts at the left
        expect(lightPart().width, greaterThan(bar.width * 0.7));
        // Same position, board flipped: white's (the winner's) part is now on
        // the right.
        await pumpBar(tester, const Score.cp(400), Side.black);
        expect(lightPart().right, closeTo(bar.right, 0.5));
      },
    );

    testWidgets('shows a an empty label before the first result', (
      tester,
    ) async {
      await pumpBar(tester, null, Side.white);
      expect(
        tester.widget<Text>(find.byKey(const Key('eval-bar-label'))).data,
        '',
      );
    });

    testWidgets('writes mate as M3 and -M2', (tester) async {
      await pumpBar(tester, const Score.mate(3), Side.white);
      expect(
        tester.widget<Text>(find.byKey(const Key('eval-bar-label'))).data,
        'M3',
      );
      await pumpBar(tester, const Score.mate(-2), Side.white);
      expect(
        tester.widget<Text>(find.byKey(const Key('eval-bar-label'))).data,
        '-M2',
      );
    });
  });

  testWidgets('a player card can show something on its right', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PlayerCard(
            name: 'alice',
            trailing: Text('0:21', key: Key('clock')),
          ),
        ),
      ),
    );
    final name = tester.getRect(find.byKey(const Key('player-name')));
    final clock = tester.getRect(find.byKey(const Key('clock')));
    expect(clock.left, greaterThan(name.right));
  });
}
