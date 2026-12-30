import 'package:knight_buddy/analysis/game_analysis_controller.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/fake_engine.dart';

void main() {
  test('a finished analysis gives its engine back at once', () async {
    final engine = likeableEngine();
    final c = GameAnalysisController(
      game: ParsedGame.fromPgn('1. e4 e5 *'),
      startEngine: () async => engine,
    );
    addTearDown(c.dispose);
    await c.start();
    expect(c.status, AnalysisStatus.done);
    // The app has one engine: exploring a line needs it next.
    expect(engine.disposed, isTrue);
  });
}
