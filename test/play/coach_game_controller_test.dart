import 'dart:async';
import 'dart:math';

import 'package:knight_buddy/analysis/opening_book.dart';
import 'package:knight_buddy/engine/uci_engine.dart';
import 'package:knight_buddy/play/coach_game_controller.dart';
import 'package:knight_buddy/play/coach_level.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/fake_engine.dart';
import 'play_support.dart';

void main() {
  final engines = <FakeEngine>[];
  setUp(engines.clear);

  CoachGameController game(
    Map<String, (String, int)> script, {
    Side user = Side.white,
    Future<UciEngine> Function()? start,
  }) {
    final g = CoachGameController(
      user: user,
      // The strongest coach follows the script.
      level: CoachLevel(2000),
      startEngine:
          start ??
          () async {
            final e = scriptedEngine(script);
            engines.add(e);
            return e;
          },
      pause: Duration.zero,
      book: const OpeningBook.empty(),
      random: Random(1),
    );
    addTearDown(g.dispose);
    return g..start();
  }

  Future<void> settle() => pumpEventQueue(times: 300);
  bool play(CoachGameController g, String san) =>
      g.play(g.position.parseSan(san)!);

  test('the coach opens when the user has Black, and mate ends it', () async {
    final g = game(foolsMate, user: Side.black);
    expect(g.play(const NormalMove(from: Square.e7, to: Square.e5)), isFalse);
    await settle();
    expect(g.plies.single.san, 'f3');
    expect(g.status, CoachGameStatus.yourMove);
    play(g, 'e5');
    await settle();
    play(g, 'Qh4#');
    await settle();
    expect(g.result, CoachResult.win);
    expect(g.ending, contains('You win'));
    expect(g.counts, isTrue);
    expect(g.toGame().headers['Result'], '0-1');
    // The review needs the engine next.
    expect(engines.single.disposed, isTrue);
  });

  test('a serious mistake is said, and a take-back tries again', () async {
    final g = game(knightScript);
    play(g, 'Nc3');
    await settle();
    play(g, 'a3');
    await settle();
    expect(g.fen, knightAttacked);
    // The coach does not warn beforehand.
    expect(g.remark?.isWarning, isFalse);
    play(g, 'a4');
    await settle();
    // What went wrong, and what was better.
    expect(
      g.remark!.text,
      'This allows dxc3, which takes your knight. A better move was Nb1.',
    );
    expect(g.remark!.title, 'Blunder');
    expect(g.remark!.isWarning, isTrue);
    expect(g.plies, hasLength(6));

    g.takeBack();
    await settle();
    expect(g.fen, knightAttacked);
    expect(g.helped, isTrue);
    // The mistake is gone, and so is what was said about it.
    expect(g.remark, isNull);
    play(g, 'Nb1');
    await settle();
    expect(g.remark!.title, 'Best move');
  });

  test('earlier moves keep what was said about them', () async {
    final g = game(knightScript);
    for (final san in ['Nc3', 'a3', 'a4']) {
      play(g, san);
      await settle();
    }
    expect(g.positionAt(0).fen, kInitialFEN);
    expect(g.positionAt(4).fen, knightAttacked);
    expect(g.remarkAt(0)!.text, contains('Good luck'));
    expect(g.remarkAt(5)!.title, 'Blunder');
    // Also once the coach has answered.
    expect(g.remarkAt(6), same(g.remarkAt(5)));
    expect(g.remarkAt(3), isNot(same(g.remarkAt(5))));
    // Looking back changes nothing.
    expect(g.plies, hasLength(6));
  });

  test('a good move is told why as well', () async {
    final g = game(const {});
    play(g, 'e4');
    await settle();
    expect(g.remark!.isWarning, isFalse);
    expect(g.remark!.title, isNotNull);
    expect(g.remark!.text, isNotEmpty);
    expect(g.plies, hasLength(2));
  });

  test('taking back while the coach thinks drops only the user move', () async {
    final g = game(const {});
    play(g, 'e4');
    expect(g.status, CoachGameStatus.coachThinking);
    g.takeBack();
    await settle();
    expect(g.plies, isEmpty);
    expect(g.canTakeBack, isFalse);
    expect(g.status, CoachGameStatus.yourMove);
  });

  test('the same position three times is a draw', () async {
    final script = {
      fenAfter('Nf3'): ('g8f6', 0),
      fenAfter('Nf3 Nf6 Ng1'): ('f6g8', 0),
    };
    final g = game(script);
    for (final san in ['Nf3', 'Ng1', 'Nf3', 'Ng1']) {
      expect(g.isOver, isFalse);
      play(g, san);
      await settle();
    }
    expect(g.result, CoachResult.draw);
    expect(g.ending, contains('three times'));
  });

  test('stalemate is a draw', () async {
    // The shortest known stalemate, with the coach playing along as Black.
    final sans =
        'e3 a5 Qh5 Ra6 Qxa5 h5 h4 Rah6 Qxc7 f6 Qxd7+ Kf7 Qxb7 Qd3 Qxb8 '
                'Qh7 Qxc8 Kg6 Qe6'
            .split(' ');
    final script = <String, (String, int)>{};
    for (var i = 1; i < sans.length; i += 2) {
      final before = fenAfter(sans.take(i).join(' '));
      final pos = Chess.fromSetup(Setup.parseFen(before));
      script[before] = (pos.parseSan(sans[i])!.uci, 0);
    }
    final g = game(script);
    for (var i = 0; i < sans.length; i += 2) {
      play(g, sans[i]);
      await settle();
    }
    expect([for (final p in g.plies) p.san], sans);
    expect(g.result, CoachResult.draw);
    expect(g.ending, contains('Stalemate'));
  });

  test('resigning early ends the game but says nothing of the level', () async {
    final g = game(const {});
    play(g, 'e4');
    await settle();
    g.resign();
    expect(g.result, CoachResult.loss);
    expect(g.counts, isFalse);
    expect(play(g, 'd4'), isFalse);
  });

  test('an engine that will not start can be tried again', () async {
    var tries = 0;
    final g = game(
      const {},
      user: Side.black,
      start: () async {
        if (tries++ == 0) throw const EngineException('no');
        return scriptedEngine(const {});
      },
    );
    await settle();
    expect(g.status, CoachGameStatus.engineFailed);
    await g.retry();
    await settle();
    expect(g.status, CoachGameStatus.yourMove);
    expect(g.plies, hasLength(1));
  });

  test('leaving while the engine starts leaves none running', () async {
    final engine = scriptedEngine(const {});
    final starting = Completer<UciEngine>();
    final g = CoachGameController(
      user: Side.black,
      level: CoachLevel(700),
      startEngine: () => starting.future,
      pause: Duration.zero,
    )..start();
    await settle();
    g.dispose();
    starting.complete(engine);
    await settle();
    expect(engine.disposed, isTrue);
  });

  test('a quick move does not search the same position twice', () async {
    final e = FakeEngine(
      beforeGo: () => Future.delayed(const Duration(milliseconds: 20)),
      onGo: scriptedEngine(const {}).onGo,
    );
    final g = game(const {}, start: () async => e);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    play(g, 'e4');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final start = 'position fen $kInitialFEN';
    expect(e.sent.where((s) => s == start), hasLength(1));
    expect(g.plies, hasLength(2));
  });
}
