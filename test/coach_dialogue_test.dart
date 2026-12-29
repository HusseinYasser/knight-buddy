import 'package:chess_mate/widgets/app_logo.dart';
import 'package:chess_mate/widgets/board_theme.dart';
import 'package:chess_mate/widgets/coach_dialogue.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('before any move the bubble shows the hint', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CoachDialogue(
            moveLabel: 'Start position',
            hint: 'Step through the game.',
            review: null,
            bestSan: null,
            caption: null,
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('coach-hint')), findsOneWidget);
    expect(find.byKey(const Key('review-title')), findsNothing);
    expect(find.text('Start position'), findsOneWidget);
  });

  testWidgets('the logo shows the wordmark unless compact', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AppLogo())));
    expect(find.bySemanticsLabel('Knight Buddy'), findsOneWidget);
    expect(find.byKey(const Key('app-logo-knight')), findsOneWidget);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AppLogo(compact: true))),
    );
    expect(find.bySemanticsLabel('Knight Buddy'), findsOneWidget);
    expect(find.byType(Text), findsNothing);
  });

  test('the board is white and blue', () {
    expect(chessMateBoard.lightSquare, const Color(0xFFFFFFFF));
    expect(chessMateBoard.darkSquare, const Color(0xFF5A9BEF));
  });
}
