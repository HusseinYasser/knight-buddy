import 'dart:convert';
import 'dart:io';

import 'package:knight_buddy/analysis/analysis_cache.dart';
import 'package:knight_buddy/analysis/analysis_codec.dart';
import 'package:knight_buddy/analysis/file_analysis_cache.dart';
import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';

import '../coach/real_game_fixture.dart';

ParsedGame game(String moves) => ParsedGame.fromPgn(moves);

/// Plausible evals for any game: one line per position, deepening scores.
List<PositionEval?> evalsFor(ParsedGame g, {int depth = 14}) {
  final fens = AnalysisCodec.fensOf(g);
  return [
    for (var i = 0; i < fens.length; i++)
      PositionEval(
        fen: fens[i],
        depth: depth,
        bestMove: 'e2e4',
        lines: [
          EngineLine(
            multipv: 1,
            depth: depth,
            score: Score.cp(i * 10),
            pv: const ['e2e4', 'e7e5'],
          ),
        ],
      ),
  ];
}

void expectSame(List<PositionEval?> a, List<PositionEval?> b) {
  expect(a.length, b.length);
  for (var i = 0; i < a.length; i++) {
    final x = a[i]!;
    final y = b[i]!;
    expect(y.fen, x.fen, reason: 'fen $i');
    expect(y.depth, x.depth, reason: 'depth $i');
    expect(y.bestMove, x.bestMove, reason: 'best $i');
    expect(y.secondLook, x.secondLook, reason: 'second look $i');
    expect(y.lines.length, x.lines.length, reason: 'lines $i');
    for (var k = 0; k < x.lines.length; k++) {
      final l = x.lines[k];
      final m = y.lines[k];
      expect(m.multipv, l.multipv);
      expect(m.depth, l.depth);
      expect(m.pv, l.pv);
      expect(m.score.cp, l.score.cp);
      expect(m.score.mate, l.score.mate);
      expect(m.score.winner, l.score.winner);
    }
  }
}

void main() {
  late Directory dir;
  var tick = 0;
  // A clock that moves on a minute per call: file times are then in a known
  // order whatever the file system's resolution.
  DateTime clock() => DateTime(2026, 12, 19, 9).add(Duration(minutes: tick++));

  FileAnalysisCache cache({int maxGames = 300, int maxBytes = 1 << 30}) =>
      FileAnalysisCache(
        directory: () async => dir,
        maxGames: maxGames,
        maxBytes: maxBytes,
        clock: clock,
      );

  List<String> names() => [
    for (final e in dir.listSync()) e.path.split(Platform.pathSeparator).last,
  ]..sort();

  setUp(() {
    tick = 0;
    dir = Directory.systemTemp.createTempSync('analysis-cache-test');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  final a = game('1. e4 e5 2. Nf3 Nc6 *');
  final b = game('1. d4 d5 2. c4 c6 *');
  final c = game('1. c4 e5 2. Nc3 Nf6 *');

  group('round trip', () {
    test('the real game comes back identical, mates included', () async {
      final real = ParsedGame.fromPgn(realGamePgn);
      final evals = realGameEvals();
      final k = cache();

      await k.save(real, 14, evals);
      final back = await k.load(real, 14);

      expect(back, isNotNull);
      expectSame(evals, back!);
      expect(
        back.any((e) => e!.lines.any((l) => l.score.isMate)),
        isTrue,
        reason: 'the real game holds mate scores',
      );
    });

    test('every kind of score and several lines survive', () async {
      final g = game('1. f3 e5 2. g4 Qh4# 0-1');
      final fens = AnalysisCodec.fensOf(g);
      final evals = <PositionEval?>[
        PositionEval(
          fen: fens[0],
          depth: 14,
          bestMove: 'e2e4',
          lines: const [
            EngineLine(multipv: 1, depth: 14, score: Score.cp(-35), pv: ['a']),
            EngineLine(multipv: 2, depth: 13, score: Score.cp(12), pv: ['b']),
            EngineLine(
              multipv: 3,
              depth: 14,
              score: Score.mate(-3),
              pv: ['c', 'd', 'e'],
            ),
          ],
        ),
        PositionEval(
          fen: fens[1],
          lines: const [
            EngineLine(multipv: 1, depth: 14, score: Score.mate(2), pv: ['x']),
          ],
        ),
        PositionEval(
          fen: fens[2],
          depth: 14,
          bestMove: 'f1f2',
          lines: const [
            EngineLine(multipv: 1, depth: 14, score: Score.cp(0), pv: []),
          ],
        ),
        PositionEval(
          fen: fens[3],
          depth: 14,
          bestMove: 'g2g3',
          lines: const [
            EngineLine(multipv: 1, depth: 14, score: Score.cp(-900), pv: ['g']),
          ],
        ),
        PositionEval(
          fen: fens[4],
          lines: [
            EngineLine(
              multipv: 1,
              depth: 0,
              score: Score.checkmate(Side.black),
              pv: const [],
            ),
          ],
        ),
      ];
      final k = cache();

      await k.save(g, 14, evals);
      final back = await k.load(g, 14);

      expectSame(evals, back!);
      expect(back[4]!.score.winner, Side.black);
      expect(back[1]!.bestMove, isNull);
    });
  });

  group('depth', () {
    test(
      'a shallower request hits a deeper file, a deeper one misses',
      () async {
        final k = cache();
        await k.save(a, 14, evalsFor(a));

        expect(await k.load(a, 12), isNotNull);
        expect(await k.load(a, 14), isNotNull);
        expect(await k.load(a, 16), isNull);
      },
    );

    test(
      'a deeper analysis replaces a shallower one, not the reverse',
      () async {
        final k = cache();
        await k.save(a, 10, evalsFor(a, depth: 10));
        await k.save(a, 14, evalsFor(a));
        expect(names(), hasLength(1));
        expect(names().single, endsWith('-d14.json.gz'));

        await k.save(a, 10, evalsFor(a, depth: 10)); // already deeper there
        expect(names().single, endsWith('-d14.json.gz'));
      },
    );
  });

  group('files that cannot be trusted', () {
    File only() => File('${dir.path}/${names().single}');

    test('a corrupt file is a miss and is removed', () async {
      final k = cache();
      await k.save(a, 14, evalsFor(a));
      only().writeAsBytesSync([1, 2, 3, 4]);

      expect(await k.load(a, 14), isNull);
      expect(names(), isEmpty);
    });

    test('another layout version is a miss and is removed', () async {
      final k = cache();
      await k.save(a, 14, evalsFor(a));
      final map = jsonDecode(
        utf8.decode(gzip.decode(only().readAsBytesSync())),
      ) as Map<String, dynamic>;
      map['v'] = AnalysisCodec.version + 1;
      only().writeAsBytesSync(gzip.encode(utf8.encode(jsonEncode(map))));

      expect(await k.load(a, 14), isNull);
      expect(names(), isEmpty);
    });

    test('a file made from other positions is a miss', () async {
      // b has as many plies as a, but not the same positions: put a's data
      // under b's name.
      final k = cache();
      await k.save(a, 14, evalsFor(a));
      final source = only();
      final target = File('${dir.path}/${gameKey(b)}-d14.json.gz')
        ..writeAsBytesSync(source.readAsBytesSync());
      source.deleteSync();

      expect(await k.load(b, 14), isNull);
      expect(target.existsSync(), isFalse);
    });

    test('a different number of moves is a miss', () async {
      final k = cache();
      final shorter = game('1. e4 e5 2. Nf3 *');
      await k.save(a, 14, evalsFor(a));
      File('${dir.path}/${gameKey(shorter)}-d14.json.gz')
          .writeAsBytesSync(only().readAsBytesSync());

      expect(await k.load(shorter, 14), isNull);
    });
  });

  test('an incomplete analysis is not saved', () async {
    final k = cache();
    final evals = evalsFor(a)..[2] = null;

    await k.save(a, 14, evals);
    await k.save(a, 14, evalsFor(a).sublist(0, 3)); // too short as well

    expect(names(), isEmpty);
    expect(await k.load(a, 14), isNull);
  });

  group('least recently used goes first', () {
    test('by number of games, and loading a game protects it', () async {
      final k = cache(maxGames: 2);
      await k.save(a, 14, evalsFor(a));
      await k.save(b, 14, evalsFor(b));
      expect(await k.load(a, 14), isNotNull); // a is the freshest now

      await k.save(c, 14, evalsFor(c)); // over the cap: b is the oldest

      expect(await k.load(b, 14), isNull);
      expect(await k.load(a, 14), isNotNull);
      expect(await k.load(c, 14), isNotNull);
      expect(names(), hasLength(2));
    });

    test('by bytes', () async {
      final size = AnalysisCodec.encode(a, 14, evalsFor(a)).length;
      final k = cache(maxBytes: size * 2 + size ~/ 2); // room for two
      await k.save(a, 14, evalsFor(a));
      await k.save(b, 14, evalsFor(b));
      await k.save(c, 14, evalsFor(c));

      expect(await k.load(a, 14), isNull); // the oldest went
      expect(await k.load(b, 14), isNotNull);
      expect(await k.load(c, 14), isNotNull);
    });

    test(
      'the game just saved is kept even if it alone is over the cap',
      () async {
        final k = cache(maxBytes: 10);
        await k.save(a, 14, evalsFor(a));
        expect(await k.load(a, 14), isNotNull);
        await k.save(b, 14, evalsFor(b));
        expect(names(), hasLength(1));
        expect(await k.load(b, 14), isNotNull);
      },
    );
  });

  group('writing', () {
    test('leaves no temporary file, and only whole files are read', () async {
      final k = cache();
      await k.save(a, 14, evalsFor(a));

      expect(names().where((n) => n.endsWith('.tmp')), isEmpty);
      expect(names().single, '${gameKey(a)}-d14.json.gz');
    });

    test(
      'a leftover half-written file is never read and is swept later',
      () async {
        final k = cache();
        final stale = File('${dir.path}/${gameKey(b)}-d14.json.gz.tmp')
          ..writeAsBytesSync([9, 9, 9]);
        stale.setLastModifiedSync(DateTime(2026, 12, 1));

        expect(await k.load(b, 14), isNull); // a .tmp is not a cached game
        await k.save(a, 14, evalsFor(a)); // the sweep happens on a save

        expect(stale.existsSync(), isFalse);
      },
    );
  });

  test('stats count the games and their bytes; clear empties it', () async {
    final k = cache();
    expect((await k.stats()).games, 0);
    await k.save(a, 14, evalsFor(a));
    await k.save(b, 14, evalsFor(b));

    final s = await k.stats();
    expect(s.games, 2);
    expect(s.bytes, greaterThan(100));

    await k.clear();
    expect((await k.stats()).games, 0);
    expect(names(), isEmpty);
  });

  test('a folder that cannot be made just means no cache', () async {
    final k = FileAnalysisCache(
      directory: () async => throw const FileSystemException('no folder'),
    );

    await k.save(a, 14, evalsFor(a)); // must not throw
    expect(await k.load(a, 14), isNull);
    expect((await k.stats()).games, 0);
  });

  test('the same moves give the same key, other moves another one', () {
    expect(gameKey(a), gameKey(game('1. e4 e5 2. Nf3 Nc6 1/2-1/2')));
    expect(gameKey(a), isNot(gameKey(b)));
    expect(gameKey(a), hasLength(16));
  });

  test('size of the real game (printed for the record)', () {
    final real = ParsedGame.fromPgn(realGamePgn);
    final evals = realGameEvals();
    final gz = AnalysisCodec.encode(real, 14, evals).length;
    final raw = AnalysisCodec.raw(real, 14, evals).length;
    // ignore: avoid_print
    print(
      'REAL GAME: ${real.plies.length} plies, ${evals.length} positions, '
      'raw JSON $raw bytes, gzip $gz bytes',
    );
    expect(gz, lessThan(raw));
  });

  test('second looks survive the file, which replaces the plain one', () async {
    final game = ParsedGame.fromPgn(realGamePgn);
    final plain = realGameEvals();
    final c = cache();
    await c.save(game, 14, plain);
    final rich = List.of(plain);
    rich[3] = plain[3]!.withSecondLine(plain[4]!);
    expect(rich[3]!.lines, hasLength(2));
    await c.save(game, 14, rich);
    expectSame((await c.load(game, 14))!, plain);
    await c.save(game, 14, rich, replace: true);
    expectSame((await c.load(game, 14))!, rich);
    expect((await c.stats()).games, 1);
    // Never over a deeper one.
    await c.save(game, 18, plain);
    await c.save(game, 14, rich, replace: true);
    expectSame((await c.load(game, 14))!, plain);
  });
}
