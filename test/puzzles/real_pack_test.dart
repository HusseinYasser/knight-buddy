import 'dart:io';

import 'package:knight_buddy/puzzles/puzzle_library.dart';
import 'package:knight_buddy/puzzles/puzzle_run.dart';
import 'package:knight_buddy/puzzles/puzzle_theme.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

/// Checks the bundled pack itself, so a corrupt or cut-off file is caught here
/// and not by a user in the middle of a puzzle.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String text;
  late PackParse parsed;

  setUpAll(() {
    text = File('assets/puzzles/pack_v3.csv').readAsStringSync();
    parsed = parsePack(text);
  });

  test('the pack is declared as an asset and can be read', () async {
    final fromBundle = await rootBundle.loadString(PuzzleLibrary.asset);
    expect(fromBundle, text);
  });

  test('every row is a puzzle whose moves are legal in sequence', () {
    final rows = text.trim().split('\n').length - 1;
    expect(parsed.skipped, 0, reason: 'rows that could not be used');
    expect(parsed.puzzles.length, rows);
    expect(rows, greaterThan(5000));
  });

  test('every puzzle plays through to its end, and mates when it says so', () {
    for (final p in parsed.puzzles) {
      final run = PuzzleRun(p);
      PuzzleOutcome? last;
      var guard = 0;
      while (!run.solved && guard++ < 10) {
        final move = run.expectedMove;
        expect(move, isNotNull, reason: '${p.id} stuck');
        last = run.play(move!);
        if (last == PuzzleOutcome.correct) run.playReply();
      }
      expect(last, PuzzleOutcome.solved, reason: p.id);
      if (p.mateIn != null) {
        expect(run.position.isCheckmate, isTrue, reason: '${p.id} mate');
        expect(p.userMoves, p.mateIn, reason: '${p.id} mate length');
      }
    }
  });

  test('ids are unique and ratings stay inside the pack\'s range', () {
    final ids = <String>{};
    for (final p in parsed.puzzles) {
      expect(ids.add(p.id), isTrue, reason: 'duplicate ${p.id}');
      expect(p.id, startsWith(libraryIdPrefix));
      expect(p.rating, inInclusiveRange(500, 2400));
      expect(p.solution.length.isOdd, isTrue);
      expect(p.userMoves, lessThanOrEqualTo(4));
      expect(p.themes, isNotEmpty);
    }
  });

  test('every theme in the pack has a name in the app, and enough puzzles', () {
    final counts = <String, int>{};
    for (final p in parsed.puzzles) {
      for (final t in p.themes) {
        counts[t] = (counts[t] ?? 0) + 1;
      }
    }
    for (final name in counts.keys) {
      expect(PuzzleThemes.byName(name), isNotNull, reason: 'unnamed $name');
    }
    for (final t in PuzzleThemes.all) {
      expect(counts[t.name] ?? 0, greaterThanOrEqualTo(150), reason: t.name);
    }
  });

  test('no puzzle of the pack before this one went missing', () {
    final ids = {for (final p in parsed.puzzles) p.id};
    final before = File('tool/pack_v2_ids.txt').readAsLinesSync();
    expect(before.length, 3527);
    expect(before.where((id) => !ids.contains('$libraryIdPrefix$id')), isEmpty);
  });

  test('every band has puzzles for every theme', () {
    for (final t in PuzzleThemes.all) {
      for (final band in [(500, 1099), (1100, 1599), (1600, 2400)]) {
        final n = parsed.puzzles
            .where(
              (p) =>
                  p.themes.contains(t.name) &&
                  p.rating! >= band.$1 &&
                  p.rating! <= band.$2,
            )
            .length;
        expect(n, greaterThanOrEqualTo(80), reason: '${t.name} $band');
      }
    }
  });

  test('themes that are not about mates have puzzles without a mate tag '
      'even at the lowest ratings', () {
    // Lichess tags many "hanging piece" (and other) puzzles that end in mate
    // too; a player at 500-800 who picks such a theme must not be handed
    // "find the checkmate" over and over. These are the supplies of
    // puzzles rated 500-800 with no mate tag at all. Four themes are rare in
    // the database at those ratings (the pack takes every one that passes the
    // filters), so their floor is lower, as documented in the README.
    const floors = {
      'trappedPiece': 15,
      'capturingDefender': 18,
      'attraction': 30,
      'sacrifice': 35,
    };
    for (final t in PuzzleThemes.all) {
      if (isMateTheme(t.name)) continue;
      final n = parsed.puzzles
          .where(
            (p) =>
                p.themes.contains(t.name) &&
                !hasMateTheme(p) &&
                p.rating! >= 500 &&
                p.rating! <= 800,
          )
          .length;
      expect(n, greaterThanOrEqualTo(floors[t.name] ?? 40), reason: t.name);
    }
  });

  test('a puzzle without a mate tag never ends in checkmate', () {
    // A mate the database tagged with a pattern the app does not name (or a
    // mate in four) would look like an ordinary puzzle here, and the solver
    // would say "find the best move" for what is really a mating line.
    for (final p in parsed.puzzles.where((p) => !hasMateTheme(p))) {
      final run = PuzzleRun(p);
      var guard = 0;
      while (!run.solved && guard++ < 10) {
        final out = run.play(run.expectedMove!);
        if (out == PuzzleOutcome.correct) run.playReply();
      }
      expect(run.position.isCheckmate, isFalse, reason: '${p.id} hidden mate');
    }
  });

  test('the pack stays small', () {
    expect(text.length, lessThan(3 * 1024 * 1024));
  });
}
