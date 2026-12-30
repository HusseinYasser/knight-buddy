import 'package:knight_buddy/puzzles/puzzle_library.dart';
import 'package:flutter_test/flutter_test.dart';

import 'library_test.dart' show fake;

void main() {
  // Lichess tags many "hanging piece" puzzles that end in mate as well. Picking
  // that theme must not turn into a list of "find the checkmate".
  final pack = [
    fake('m1', 700, ['hangingPiece', 'mateIn1']),
    fake('m2', 700, ['hangingPiece', 'backRankMate', 'mateIn2']),
    fake('h1', 640, ['hangingPiece', 'advantage']),
    fake('h2', 760, ['hangingPiece', 'endgame']),
    fake('mate', 700, ['mateIn1']),
  ];
  final now = DateTime(2026, 12, 19, 12);

  test('mate themes are recognised', () {
    expect(isMateTheme('mateIn1'), isTrue);
    expect(isMateTheme('backRankMate'), isTrue);
    expect(isMateTheme('smotheredMate'), isTrue);
    expect(isMateTheme('hangingPiece'), isFalse);
    expect(isMateTheme('fork'), isFalse);
  });

  test('a non-mate theme offers the mate-tagged puzzles last', () {
    final picked = pickLibrary(
      pack,
      const {},
      themes: {'hangingPiece'},
      target: 700,
      now: now,
    );
    final ids = picked.map((p) => p.id.substring(3)).toList();
    expect(ids.take(2).toSet(), {'h1', 'h2'});
    expect(ids.skip(2).toSet(), {'m1', 'm2'});
  });

  test('a mate theme and no theme at all still offer mates first-class', () {
    final mates = pickLibrary(
      pack,
      const {},
      themes: {'mateIn1'},
      target: 700,
      now: now,
    );
    expect(mates.map((p) => p.id.substring(3)).toSet(), {'m1', 'mate'});
    final any = pickLibrary(pack, const {}, target: 700, now: now);
    expect(any.length, 5);
  });

  test('"practice again" also keeps mates for the end', () {
    final again = practiceLibraryAgain(
      pack,
      const {},
      themes: {'hangingPiece'},
    );
    final ids = again.map((p) => p.id.substring(3)).toList();
    expect(ids.take(2).toSet(), {'h1', 'h2'});
  });
}
