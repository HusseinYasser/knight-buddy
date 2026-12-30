import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:knight_buddy/models/chesscom_profile.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/screens/import_screen.dart';
import 'package:knight_buddy/services/chesscom_client.dart';
import 'package:material_ui/material_ui.dart';

/// What comes from outside the app: names that are typed, chess.com's replies
/// and pasted games.
void main() {
  group('usernames', () {
    for (final name in ['../../x', 'a/b', 'a?b', 'a#b', 'a b', 'a%2Fb', 'é']) {
      test('"$name" is refused before anything is asked', () async {
        final client = ChessComClient(
          httpClient: MockClient((_) async => fail('nothing may be asked')),
        );
        for (final ask in [
          client.fetchStats,
          client.fetchProfile,
          client.fetchRecentGames,
        ]) {
          await expectLater(ask(name), throwsA(isA<ChessComException>()));
        }
      });
    }

    test('a real one is asked for as before', () async {
      Uri? asked;
      final client = ChessComClient(
        httpClient: MockClient((r) async {
          asked = r.url;
          return http.Response('{}', 200);
        }),
      );
      await client.fetchStats(' Alice_B-7 ');
      expect('$asked', 'https://api.chess.com/pub/player/alice_b-7/stats');
    });
  });

  group('links to months of games', () {
    for (final link in [
      'http://api.chess.com/pub/player/alice/games/2026/11',
      'https://example.com/pub/player/alice/games/2026/11',
      'https://api.chess.com.example.com/pub/player/alice/games/2026/11',
      'https://api.chess.com@example.com/pub/player/alice/games/2026/11',
      'https://api.chess.com/other',
      '::',
    ]) {
      test('$link is not followed', () async {
        final asked = <Uri>[];
        final client = ChessComClient(
          httpClient: MockClient((r) async {
            asked.add(r.url);
            return http.Response(
              json.encode({
                'archives': [link],
              }),
              200,
            );
          }),
        );
        await expectLater(
          client.fetchRecentGames('alice'),
          throwsA(isA<ChessComException>()),
        );
        expect(asked, hasLength(1), reason: 'only the list itself');
      });
    }
  });

  test('only pictures on the picture server of chess.com are shown', () {
    String? picture(String url) =>
        ChessComProfile.fromJson({'username': 'a', 'avatar': url}).avatarUrl;
    const good = 'https://images.chesscomfiles.com/uploads/v1/user/1.png';
    expect(picture(good), good);
    expect(picture('http://images.chesscomfiles.com/a.png'), isNull);
    expect(picture('https://example.com/a.png'), isNull);
    expect(picture('https://images.chesscomfiles.com.example.com/a'), isNull);
    expect(picture('::'), isNull);
  });

  group('pasted games', () {
    String moves(int count) => [
      for (var i = 1; i <= count; i++) i.isOdd ? '$i. Nf3 Nf6' : '$i. Ng1 Ng8',
    ].join(' ');

    test('up to 600 moves are read, more are refused', () {
      expect(ParsedGame.fromPgn('${moves(600)} *').plies, hasLength(1200));
      expect(
        () => ParsedGame.fromPgn('${moves(601)} *'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('600 moves'),
          ),
        ),
      );
    });

    final huge = '1. e4 {${'x' * ParsedGame.maxLength}} e5 *';

    test('a huge text is refused before it is read', () {
      expect(
        () => ParsedGame.fromPgn(huge),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            ParsedGame.tooLong,
          ),
        ),
      );
    });

    testWidgets('a huge text never reaches the text field', (t) async {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.getData'
            ? <String, Object?>{'text': huge}
            : null,
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await t.pumpWidget(const MaterialApp(home: ImportScreen()));
      final field = find.byKey(const Key('pgn-input'));
      String text() => t.widget<TextField>(field).controller!.text;

      await t.tap(find.text('Paste'));
      await t.pumpAndSettle();
      expect(text(), isEmpty);
      expect(find.text(ParsedGame.tooLong), findsOneWidget);

      // Pasted with the keyboard, over a game that is already there.
      await t.enterText(field, '1. e4 e5 *');
      await t.pumpAndSettle();
      expect(find.text(ParsedGame.tooLong), findsNothing);
      await t.enterText(field, huge);
      await t.pumpAndSettle();
      expect(text(), '1. e4 e5 *');
      expect(find.text(ParsedGame.tooLong), findsOneWidget);
    });
  });
}
