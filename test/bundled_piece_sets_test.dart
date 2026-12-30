import 'dart:io';

import 'package:knight_buddy/widgets/piece_style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the builds keep exactly the piece sets the app offers', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    final list = RegExp(r'val bundledPieceSets = listOf\(([^)]*)\)')
        .firstMatch(gradle)!
        .group(1)!;
    final kept = [
      for (final m in RegExp('"([^"]+)"').allMatches(list)) m.group(1)!,
    ];
    // The folder of each offered set, from the path of one of its pictures.
    final folders = [
      for (final set in offeredPieceSets)
        RegExp(r'piece_sets/([^/]+)/')
            .firstMatch(set.assets.values.first.toString())!
            .group(1)!,
    ];
    expect(kept, unorderedEquals(folders));

    // The iPhone and Linux builds have their own list.
    final script = File('tool/drop_unused_art.sh').readAsStringSync();
    final others = RegExp(
      '^keep="([^"]*)"',
      multiLine: true,
    ).firstMatch(script)!.group(1)!;
    expect(others.split(' '), unorderedEquals(folders));
  });

  test(
    'a saved set that is not in the app falls back to the default',
    () async {
      final before = pieceSetNotifier.value;
      // Cardinal was offered (and the default) before the free sets.
      SharedPreferences.setMockInitialValues({'piece-set': 'cardinal'});
      await loadPieceSet();
      expect(pieceSetNotifier.value, before);
    },
  );
}
