import 'dart:io';

import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/widgets/coach_avatar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('coachMoodFor', () {
    test('celebrates a best move, thinks about an inaccuracy', () {
      expect(coachMoodFor(MoveQuality.best), CoachMood.celebrating);
      expect(
        coachMoodFor(MoveQuality.excellent, isSpecial: true),
        CoachMood.celebrating,
      );
      expect(
        coachMoodFor(MoveQuality.best, isSpecial: true, yourMove: false),
        CoachMood.normal,
      );
      expect(coachMoodFor(MoveQuality.inaccuracy), CoachMood.thinking);
    });

    test('is worried about mistakes, blunders and missed chances', () {
      expect(coachMoodFor(MoveQuality.mistake), CoachMood.worried);
      expect(coachMoodFor(MoveQuality.blunder), CoachMood.worried);
      expect(coachMoodFor(MoveQuality.good, isMiss: true), CoachMood.worried);
    });

    test('stays calm for good or quiet moves and when there is no verdict', () {
      expect(coachMoodFor(MoveQuality.excellent), CoachMood.normal);
      expect(coachMoodFor(MoveQuality.good), CoachMood.normal);
      expect(coachMoodFor(null), CoachMood.normal);
      expect(coachMoodFor(null, isMiss: true), CoachMood.normal);
    });

    test("stays calm about the opponent's moves, whatever their quality", () {
      for (final q in MoveQuality.values) {
        expect(coachMoodFor(q, yourMove: false), CoachMood.normal);
      }
      expect(
        coachMoodFor(MoveQuality.blunder, isMiss: true, yourMove: false),
        CoachMood.normal,
      );
    });
  });

  test('the four face images exist and are declared in the pubspec', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final mood in CoachMood.values) {
      final asset = CoachAvatar.assetFor(mood);
      expect(File(asset).existsSync(), isTrue, reason: '$asset is missing');
      expect(pubspec, contains(asset));
    }
  });

  testWidgets('every mood renders at its size without errors', (tester) async {
    for (final mood in CoachMood.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(child: CoachAvatar(mood: mood, size: 80)),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(CoachAvatar)), const Size(80, 80));
      expect(find.bySemanticsLabel('Coach, ${mood.label}'), findsOneWidget);
    }
  });

  testWidgets('changing the mood cross-fades, or switches at once when '
      'animations are off', (tester) async {
    Widget app(CoachMood mood, {bool noAnimations = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: noAnimations),
        child: Scaffold(body: CoachAvatar(mood: mood)),
      ),
    );

    await tester.pumpWidget(app(CoachMood.normal));
    await tester.pumpWidget(app(CoachMood.worried));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byType(Image), findsNWidgets(2)); // mid cross-fade
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(Image), findsOneWidget);

    await tester.pumpWidget(app(CoachMood.normal, noAnimations: true));
    await tester.pumpAndSettle();
    await tester.pumpWidget(app(CoachMood.thinking, noAnimations: true));
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('the free-standing figure fills its box and has no badge', (
    tester,
  ) async {
    for (final mood in CoachMood.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CoachFigure(mood: mood, size: 58)),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(CoachFigure)), const Size(58, 58));
      expect(find.bySemanticsLabel('Coach, ${mood.label}'), findsOneWidget);
    }
    expect(find.byType(ClipOval), findsNothing);
  });
}
