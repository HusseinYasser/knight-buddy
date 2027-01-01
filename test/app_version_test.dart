import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:knight_buddy/services/chesscom_client.dart';

/// The app tells chess.com its name and version, and the privacy page says
/// which. Both must follow the version in pubspec.yaml.
void main() {
  final version = RegExp(
    r'^version: (\d+\.\d+)\.',
    multiLine: true,
  ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);

  test('requests carry the version of the app', () async {
    String? sent;
    final client = ChessComClient(
      httpClient: MockClient((request) async {
        sent = request.headers['User-Agent'];
        return http.Response('{"archives": []}', 200);
      }),
    );
    await client.fetchRecentGames('someone');
    expect(sent, 'KnightBuddy/$version');
  });

  test('the documents name the same version', () {
    for (final path in ['docs/PRIVACY.md', 'docs/HOW_IT_WORKS.md']) {
      final named = RegExp(r'KnightBuddy/[\d.]*\d')
          .allMatches(File(path).readAsStringSync())
          .map((m) => m.group(0))
          .toSet();
      expect(named, {'KnightBuddy/$version'}, reason: path);
    }
  });
}
