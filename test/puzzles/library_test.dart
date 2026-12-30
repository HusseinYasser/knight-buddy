import 'package:knight_buddy/learning/mistake_tag.dart';
import 'package:knight_buddy/learning/profile_stats.dart';
import 'package:knight_buddy/puzzles/library_level.dart';
import 'package:knight_buddy/puzzles/puzzle.dart';
import 'package:knight_buddy/puzzles/puzzle_library.dart';
import 'package:knight_buddy/puzzles/puzzle_progress_store.dart';
import 'package:knight_buddy/puzzles/puzzle_run.dart';
import 'package:knight_buddy/puzzles/puzzle_theme.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

/// Real rows from the bundled pack (Lichess puzzle database, CC0).
const header = 'id,fen,moves,rating,themes\n';
const mateIn2Row =
    'FN2Pm,8/1p3qbk/p1pr2rp/4p2N/2P1P3/6R1/PPP3PP/5R1K w - - 0 27,'
    'f1f7 d6d1 f7f1 d1f1,503,backRankMate endgame mateIn2';
const promotionRow =
    '5Y41b,3R4/p3P2k/1pb5/8/8/6P1/P1r2P1P/6K1 w - - 4 42,'
    'e7e8q c2c1 d8d1 c1d1 e8e1 d1e1,508,endgame mateIn3';

Puzzle fake(
  String id,
  int rating,
  List<String> themes, {
  String fen = '8/8/8/8/8/8/8/K6k w - - 0 1',
}) => Puzzle(
  id: '$libraryIdPrefix$id',
  fen: fen,
  solution: const ['a1a2'],
  source: PuzzleSource.library,
  themes: themes,
  rating: rating,
);

void main() {
  group('parsing the pack', () {
    test('applies the opponent\'s first move and keeps the rest', () {
      final puzzle = puzzleFromRow(mateIn2Row)!;
      expect(puzzle.id, 'lc:FN2Pm');
      expect(puzzle.source, PuzzleSource.library);
      expect(puzzle.rating, 503);
      expect(puzzle.themes, ['backRankMate', 'endgame', 'mateIn2']);
      expect(puzzle.mateIn, 2);
      // White's Rxf7 has been played: Black is to move and the solution
      // starts with Black's move.
      expect(puzzle.side, Side.black);
      expect(puzzle.solution, ['d6d1', 'f7f1', 'd1f1']);
      expect(puzzle.userMoves, 2);
      expect(puzzle.fen, startsWith('8/1p3Rbk/'));
    });

    test('the solution plays out to the checkmate the theme promises', () {
      for (final row in [mateIn2Row, promotionRow]) {
        final puzzle = puzzleFromRow(row)!;
        final run = PuzzleRun(puzzle);
        PuzzleOutcome? last;
        for (var i = 0; i < puzzle.solution.length; i += 2) {
          final move = run.expectedMove!;
          last = run.play(move);
          if (last == PuzzleOutcome.correct) run.playReply();
        }
        expect(last, PuzzleOutcome.solved, reason: puzzle.id);
        expect(run.position.isCheckmate, isTrue, reason: puzzle.id);
      }
    });

    test('a promotion in the first move is played', () {
      final puzzle = puzzleFromRow(promotionRow)!;
      // 1. e8=Q is the opponent's move; the queen stands on e8.
      expect(puzzle.fen.split(' ').first, contains('3RQ3'));
      expect(puzzle.side, Side.black);
      expect(puzzle.mateIn, 3);
    });

    test('rows that cannot be used are skipped, never shown', () {
      final parsed = parsePack(
        '$header'
        '$mateIn2Row\n'
        'bad,not a fen,e2e4 e7e5,900,fork\n'
        // The first move is illegal from this position.
        'x1,8/1p3qbk/p1pr2rp/4p2N/2P1P3/6R1/PPP3PP/5R1K w - - 0 27,'
        'a1a8 d6d1,900,fork\n'
        // An odd number of moves: the line would not end on the player.
        'x2,8/1p3qbk/p1pr2rp/4p2N/2P1P3/6R1/PPP3PP/5R1K w - - 0 27,'
        'f1f7 d6d1 f7f1,900,fork\n'
        'short,row\n'
        '\n',
      );
      expect(parsed.puzzles.map((p) => p.id), ['lc:FN2Pm']);
      expect(parsed.skipped, 4);
    });

    test(
      'an empty pack is an error for the library, not a blank screen',
      () async {
        final lib = PuzzleLibrary(
          readPack: () async => header,
          parse: (t) async => parsePack(t),
        );
        await lib.load();
        expect(lib.status, LibraryStatus.failed);
        expect(lib.error, isNotNull);
      },
    );

    test(
      'a library that is already ready does not read the pack again',
      () async {
        var changes = 0;
        final lib = PuzzleLibrary.ready([
          fake('a', 600, ['fork']),
        ])..addListener(() => changes++);
        await lib.load();
        expect(lib.isReady, isTrue);
        expect(lib.puzzles.length, 1);
        expect(lib.countFor('fork'), 1);
        expect(changes, 0);
      },
    );

    test('the library loads once, counts themes and can retry', () async {
      var reads = 0;
      var fail = true;
      final lib = PuzzleLibrary(
        readPack: () async {
          reads++;
          if (fail) throw StateError('no asset');
          return '$header$mateIn2Row\n$promotionRow\n';
        },
        parse: (t) async => parsePack(t),
      );
      await lib.load();
      expect(lib.status, LibraryStatus.failed);
      fail = false;
      await lib.retry();
      expect(lib.isReady, isTrue);
      await lib.load();
      expect(reads, 2);
      expect(lib.puzzles.length, 2);
      expect(lib.countFor('endgame'), 2);
      expect(lib.countFor('mateIn3'), 1);
      expect(lib.withThemes({'mateIn3'}).map((p) => p.id), ['lc:5Y41b']);
      expect(lib.withThemes(const {}).length, 2);
    });
  });

  group('picking puzzles', () {
    final pack = [
      fake('a', 600, ['fork']),
      fake('b', 700, ['fork', 'pin']),
      fake('c', 800, ['fork']),
      fake('d', 1700, ['fork']),
      fake('e', 650, ['pin']),
      fake('f', 900, ['pin']),
    ];
    final now = DateTime(2026, 12, 18, 12);

    test('new puzzles nearest the target come first', () {
      final picked = pickLibrary(
        pack,
        const {},
        themes: {'fork'},
        target: 700,
        now: now,
      );
      expect(picked.map((p) => p.id.substring(3)), ['b', 'a', 'c', 'd']);
    });

    test('only the wanted themes are offered; none means any', () {
      final pins = pickLibrary(
        pack,
        const {},
        themes: {'pin'},
        target: 700,
        now: now,
      );
      expect(pins.map((p) => p.id.substring(3)).toSet(), {'b', 'e', 'f'});
      expect(
        pickLibrary(pack, const {}, target: 700, now: now, limit: 99).length,
        6,
      );
    });

    test('a band keeps new puzzles inside its ratings', () {
      final hard = pickLibrary(
        pack,
        const {},
        target: Difficulty.hard.target,
        band: Difficulty.hard,
        now: now,
      );
      expect(hard.map((p) => p.id.substring(3)), ['d']);
      final easy = pickLibrary(
        pack,
        const {},
        target: Difficulty.easy.target,
        band: Difficulty.easy,
        now: now,
        limit: 99,
      );
      expect(easy.map((p) => p.rating).every((r) => r! <= 1099), isTrue);
    });

    test('a band leaves out puzzles of other bands that are due again', () {
      final old = now.subtract(const Duration(days: 30));
      final list = pickLibrary(
        pack,
        {
          for (final p in pack.take(3))
            p.id: PuzzleProgress(
              attempts: 1,
              solved: true,
              lastSeen: old.millisecondsSinceEpoch,
              due: old.millisecondsSinceEpoch,
            ),
        },
        target: Difficulty.hard.target,
        band: Difficulty.hard,
        now: now,
      );
      expect(list.map((p) => p.id.substring(3)), ['d']);
    });

    test('a solved puzzle is not offered again until it is due', () {
      final day = const Duration(days: 1).inMilliseconds;
      final progress = {
        'lc:b': PuzzleProgress(
          attempts: 1,
          solved: true,
          streak: 1,
          box: 2,
          lastSeen: now.millisecondsSinceEpoch,
          due: now.millisecondsSinceEpoch + day,
        ),
      };
      final picked = pickLibrary(
        pack,
        progress,
        themes: {'fork'},
        target: 700,
        now: now,
      );
      expect(picked.map((p) => p.id.substring(3)), ['a', 'c', 'd']);

      // A day later it is due and comes first.
      final later = now.add(const Duration(days: 1, hours: 1));
      final again = pickLibrary(
        pack,
        progress,
        themes: {'fork'},
        target: 700,
        now: later,
      );
      expect(again.first.id, 'lc:b');
    });

    test(
      'puzzles that are due come two to one new, never beyond the limit',
      () {
        final past = now.millisecondsSinceEpoch - 1000;
        PuzzleProgress due(int box) => PuzzleProgress(
          attempts: 1,
          box: box,
          lastSeen: past - 5000,
          due: past,
        );
        final progress = {'lc:a': due(1), 'lc:c': due(1), 'lc:d': due(1)};
        final picked = pickLibrary(
          pack,
          progress,
          themes: {'fork'},
          target: 700,
          now: now,
          limit: 4,
        );
        expect(picked.length, 4);
        // Two due, then a new one, then the last due.
        expect(picked[0].id, isIn(['lc:a', 'lc:c', 'lc:d']));
        expect(picked[1].id, isIn(['lc:a', 'lc:c', 'lc:d']));
        expect(picked[2].id, 'lc:b');
      },
    );

    test('skip leaves out what was just seen', () {
      final picked = pickLibrary(
        pack,
        const {},
        themes: {'fork'},
        target: 700,
        now: now,
        skip: {'lc:b', 'lc:a'},
      );
      expect(picked.map((p) => p.id.substring(3)), ['c', 'd']);
    });

    test('practising again offers the ones seen longest ago', () {
      final progress = {
        'lc:a': const PuzzleProgress(attempts: 1, lastSeen: 300),
        'lc:b': const PuzzleProgress(attempts: 1, lastSeen: 100),
        'lc:c': const PuzzleProgress(attempts: 1, lastSeen: 200),
      };
      final list = practiceLibraryAgain(
        pack,
        progress,
        themes: {'fork'},
        limit: 3,
      );
      expect(list.map((p) => p.id.substring(3)), ['d', 'b', 'c']);
    });
  });

  group('adaptive difficulty', () {
    test('starts above the chess.com rating, kept inside the pack', () {
      expect(LibraryLevel.start(620).target, 920);
      expect(LibraryLevel.start(null).target, 1000);
      expect(LibraryLevel.start(100).target, LibraryLevel.min);
      expect(LibraryLevel.start(2800).target, LibraryLevel.max);
    });

    test('three clean solves in a row make it harder', () {
      var level = LibraryLevel.start(700);
      level = level.after(clean: true);
      level = level.after(clean: true);
      expect(level.target, 1000);
      expect(level.good, 2);
      level = level.after(clean: true);
      expect(level.target, 1100);
      expect(level.good, 0);
    });

    test('two that were not clean in a row make it easier', () {
      var level = LibraryLevel.start(700);
      level = level.after(clean: false);
      expect(level.target, 1000);
      level = level.after(clean: false);
      expect(level.target, 950);
    });

    test('a slip resets the streak of clean solves, and the other way', () {
      var level = LibraryLevel.start(700)..after(clean: true);
      level = level.after(clean: true).after(clean: true);
      expect(level.good, 2);
      level = level.after(clean: false);
      expect(level.good, 0);
      expect(level.bad, 1);
      level = level.after(clean: true);
      expect(level.bad, 0);
      expect(level.target, 1000);
    });

    test('never leaves the range of the pack', () {
      var low = const LibraryLevel(target: LibraryLevel.min);
      low = low.after(clean: false).after(clean: false);
      expect(low.target, LibraryLevel.min);
      var high = const LibraryLevel(target: LibraryLevel.max);
      for (var i = 0; i < 3; i++) {
        high = high.after(clean: true);
      }
      expect(high.target, LibraryLevel.max);
    });

    test('is kept by the progress store, and forgotten with it', () async {
      final storage = MemoryPuzzleProgressStorage();
      final store = PuzzleProgressStore(storage: storage);
      await store.load();
      expect(store.levelFor(620).target, 920);
      for (var i = 0; i < 3; i++) {
        await store.applyLevelResult(clean: true, initial: 620);
      }
      expect(store.levelFor(620).target, 1020);
      // The saved level wins over a new rating.
      expect(store.levelFor(900).target, 1020);

      final again = PuzzleProgressStore(storage: storage);
      await again.load();
      expect(again.levelFor(900).target, 1020);

      await again.clear();
      expect(again.levelFor(900).target, 1200);
    });

    test('a level saved on the old scale moves up once', () {
      final old = LibraryLevel.fromJson({'t': 850, 'g': 1, 'b': 0})!;
      expect(old.target, 1150);
      expect(LibraryLevel.fromJson(old.toJson()), old);
    });

    test('old saved progress without a level still loads', () async {
      final store = PuzzleProgressStore(
        storage: MemoryPuzzleProgressStorage(
          '{"v":1,"p":{"g#1":{"a":1,"s":true,"k":1,"b":2,"l":5,"d":9}},"d":[]}',
        ),
      );
      await store.load();
      expect(store.progressOf('g#1').solved, isTrue);
      expect(store.levelFor(640).target, 940);
    });
  });

  group('themes and weak spots', () {
    test(
      'every theme has a plain name and a sentence, and no opening names',
      () {
        final names = <String>{};
        for (final t in PuzzleThemes.all) {
          expect(names.add(t.name), isTrue, reason: 'duplicate ${t.name}');
          expect(t.label.trim(), isNotEmpty);
          expect(t.blurb.trim(), isNotEmpty);
          expect(t.blurb.length, lessThan(90), reason: t.name);
        }
        expect(PuzzleThemes.byName('fork')!.label, 'Forks');
        expect(PuzzleThemes.byName('nope'), isNull);
        final text = PuzzleThemes.all
            .map((t) => '${t.label} ${t.blurb}')
            .join();
        for (final opening in ['Sicilian', 'Gambit', 'Defense', 'Ruy']) {
          expect(text, isNot(contains(opening)));
        }
      },
    );

    test('every mapped theme exists', () {
      for (final e in tagThemes.entries) {
        for (final name in e.value) {
          expect(
            PuzzleThemes.byName(name),
            isNotNull,
            reason: '${e.key.name} -> $name',
          );
        }
      }
      expect(tagThemes.containsKey(MistakeTag.other), isFalse);
    });

    test('a weak spot leads to its theme, most common first', () {
      final recs = recommendThemes(const [
        TagCount(MistakeTag.missedFork, 5, 0.5),
        TagCount(MistakeTag.hangingPiece, 3, 0.3),
        TagCount(MistakeTag.missedMate, 2, 0.2),
        TagCount(MistakeTag.other, 9, 0.9),
      ]);
      expect(recs.map((r) => r.key), ['fork', 'hangingPiece', 'mateIn1']);
      expect(recs.first.tag, MistakeTag.missedFork);
      expect(recs.first.count, 5);
      // A weak spot with several themes practises all of them.
      expect(recs.last.themes, ['mateIn1', 'mateIn2', 'mateIn3']);
    });

    test('two weak spots with the same first theme give one card', () {
      final recs = recommendThemes(const [
        TagCount(MistakeTag.hangingPiece, 5, 0.5),
        TagCount(MistakeTag.blunderedQueen, 3, 0.3),
      ]);
      expect(recs.first.key, 'hangingPiece');
      expect(recs.where((r) => r.key == 'hangingPiece').length, 1);
      expect(recs.length, 3);
    });

    test('with nothing to go on the cards are starters, not weak spots', () {
      final recs = recommendThemes(const []);
      expect(recs.map((r) => r.key), starterThemes);
      expect(recs.every((r) => r.tag == null), isTrue);
    });

    test('a band holds the ratings it says', () {
      expect(Difficulty.easy.contains(500), isTrue);
      expect(Difficulty.easy.contains(1100), isFalse);
      expect(Difficulty.medium.contains(1100), isTrue);
      expect(Difficulty.hard.contains(2400), isTrue);
      expect(Difficulty.medium.target, 1349);
    });
  });
}
