import 'dart:io';
import 'dart:math';

import 'package:knight_buddy/analysis/opening_book.dart';
import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/main.dart';
import 'package:knight_buddy/services/chesscom_client.dart';
import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/fake_engine.dart';
import '../learning/learning_support.dart';
import '../shell/shell_support.dart';

/// Uses the whole app at random, the way an impatient child would: taps,
/// chess moves, scrolling, typing, going back, turning the phone. Any error or
/// layout problem fails the test, with the steps that led to it.
///
/// More of it: RANDOM_SEEDS=10-40 RANDOM_STEPS=400 flutter test this_file
final _env = Platform.environment;

/// Plays random legal moves with random scores.
FakeEngine _engine(Random r) {
  late final FakeEngine e;
  return e = FakeEngine(
    onGo: (fen) {
      final pos = Chess.fromSetup(
        Setup.parseFen(fen),
        ignoreImpossibleCheck: true,
      );
      final words = e.sent.last.split(' ');
      final only = words.contains('searchmoves')
          ? words.sublist(words.indexOf('searchmoves') + 1).toSet()
          : null;
      final moves = [
        for (final m in _moves(pos))
          if (only == null || only.contains(m.uci)) m.uci,
      ]..shuffle(r);
      if (moves.isEmpty) return ['bestmove (none)'];
      final lines = moves.take(only == null ? 2 : 1).toList();
      final top = r.nextInt(1200) - 600;
      return [
        for (final (i, m) in lines.indexed)
          'info depth 14 multipv ${i + 1} score '
              '${r.nextInt(12) == 0 ? 'mate ${r.nextInt(4) + 1}' : 'cp ${top - 80 * i}'} pv $m',
        'bestmove ${lines.first}',
      ];
    },
  );
}

List<NormalMove> _moves(Position pos) => [
  for (final e in pos.legalMoves.entries)
    for (final to in e.value.squares)
      NormalMove(
        from: e.key,
        to: to,
        promotion:
            pos.board.roleAt(e.key) == Role.pawn &&
                (to.rank == Rank.first || to.rank == Rank.eighth)
            ? Role.queen
            : null,
      ),
];

void main() {
  final range = (_env['RANDOM_SEEDS'] ?? '1-4').split('-').map(int.parse);
  final steps = int.parse(_env['RANDOM_STEPS'] ?? '120');
  final seen = <String, int>{};

  for (var seed = range.first; seed <= range.last; seed++) {
    testWidgets('random use, seed $seed', (t) async {
      final r = Random(seed);
      await useRealFonts(t);
      await t.runAsync(OpeningBook.load);
      const sizes = [Size(411, 860), Size(360, 640), Size(390, 844)];
      phone(t, sizes[seed % 3]);
      final known = r.nextInt(4) > 0;
      final store = await populatedStore(user: 'alice');
      SharedPreferences.setMockInitialValues({
        'chesscom-user': ?(known ? 'alice' : null),
      });
      await t.pumpWidget(
        KnightBuddyApp(
          splashDuration: Duration.zero,
          startEngine: () async => _engine(r),
          session: AppSession(
            client: ChessComClient(httpClient: fakeChessCom()),
            profile: store,
          ),
        ),
      );
      final trail = <String>[];
      // Errors with where in the app they came from.
      final errors = <String>[];
      final report = FlutterError.onError;
      FlutterError.onError = (d) => errors.add(
        '${d.exception}\n${d.toString().split('\n').where((l) => l.contains('/lib/')).take(6).join('\n')}',
      );
      addTearDown(() => FlutterError.onError = report);
      Future<void> settle() async {
        for (var i = 0; i < 1 + r.nextInt(6); i++) {
          await t.pump(Duration(milliseconds: 20 + r.nextInt(400)));
        }
      }

      void check() {
        final thrown = t.takeException();
        if (thrown != null) errors.add('$thrown');
        if (errors.isEmpty) return;
        FlutterError.onError = report;
        fail(
          'seed $seed, step ${trail.length}, ${t.view.physicalSize}: '
          '${errors.first}\n'
          'last steps: ${trail.reversed.take(6).toList().reversed.join(' > ')}',
        );
      }

      await settle();
      for (var i = 0; i < steps; i++) {
        for (final e in find.byType(Scaffold).hitTestable().evaluate()) {
          e.visitAncestorElements((a) {
            final n = '${a.widget.runtimeType}';
            if (!n.endsWith('Screen') && n != 'GameViewer') return true;
            seen[n] = (seen[n] ?? 0) + 1;
            return false;
          });
        }
        final boards = find.byType(Chessboard).hitTestable().evaluate();
        final pick = r.nextInt(100);
        if (boards.isNotEmpty && pick < 45) {
          final board = boards.first.widget as Chessboard;
          final box = t.getRect(find.byWidget(board));
          final cell = box.width / 8;
          Offset at(Square s) => board.orientation == Side.white
              ? box.topLeft +
                    Offset((s.file + .5) * cell, (7.5 - s.rank) * cell)
              : box.topLeft +
                    Offset((7.5 - s.file) * cell, (s.rank + .5) * cell);
          final fen = board.controller.fen.split(' ').first;
          final side = r.nextBool() ? 'w' : 'b';
          var moves = <NormalMove>[];
          for (final turn in [side, side == 'w' ? 'b' : 'w']) {
            try {
              moves = _moves(
                Chess.fromSetup(
                  Setup.parseFen('$fen $turn - - 0 1'),
                  ignoreImpossibleCheck: true,
                ),
              );
            } on Exception {
              continue;
            }
            if (moves.isNotEmpty) break;
          }
          if (moves.isNotEmpty) {
            final m = moves[r.nextInt(moves.length)];
            trail.add('play ${m.uci}');
            if (r.nextBool()) {
              await t.tapAt(at(m.from));
              await t.pump(const Duration(milliseconds: 50));
              await t.tapAt(at(m.to));
            } else {
              await t.dragFrom(at(m.from), at(m.to) - at(m.from));
            }
          }
        } else if (pick < 82) {
          final targets = find
              .byWidgetPredicate(
                (w) =>
                    w is GestureDetector && w.onTap != null ||
                    w is InkResponse && w.onTap != null ||
                    w is EditableText,
              )
              .hitTestable()
              .evaluate()
              .toList();
          if (targets.isEmpty) continue;
          final e = targets[r.nextInt(targets.length)];
          String? label;
          void look(Element c) {
            final w = c.widget;
            if (label == null && w is Text) label = w.data;
            if (label == null) c.visitChildren(look);
          }

          look(e);
          trail.add('tap ${label ?? e.widget.key ?? e.widget.runtimeType}');
          final box = e.renderObject! as RenderBox;
          await t.tapAt(box.localToGlobal(box.size.center(Offset.zero)));
          if (e.widget is EditableText) {
            await t.pump();
            const texts = ['alice', 'nobody', '', '1. e4 e5 2. Qh5', 'é♞ 💥'];
            final text = texts[r.nextInt(texts.length)];
            trail.add('type "$text"');
            t.testTextInput.enterText(text);
          }
        } else if (pick < 92) {
          final size = t.view.physicalSize;
          trail.add('scroll');
          await t.flingFrom(
            size.center(Offset.zero),
            Offset(0, r.nextBool() ? -300 : 300),
            1500,
          );
        } else if (pick < 97) {
          trail.add('back');
          if (Navigator.of(t.element(find.byType(Scaffold).first)).canPop()) {
            await t.binding.handlePopRoute();
          }
        } else {
          final s = t.view.physicalSize;
          t.view.physicalSize = Size(s.height, s.width);
          trail.add('turn the phone');
        }
        await settle();
        check();
      }
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
      check();
      FlutterError.onError = report;
    });
  }
  tearDownAll(() {
    // ignore: avoid_print
    if (_env.containsKey('RANDOM_SEEDS')) print('SCREENS $seen');
  });
}
