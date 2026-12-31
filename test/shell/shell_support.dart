import 'dart:convert';
import 'dart:io' as io;
import 'dart:ui' as ui;

import 'package:knight_buddy/analysis/analysis_cache.dart';
import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/main.dart';
import 'package:knight_buddy/services/chesscom_client.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/fake_engine.dart';

/// One finished game in the shape the chess.com API returns it.
Map<String, dynamic> apiGame({
  required int endTime,
  String white = 'alice',
  String black = 'bob',
  String whiteResult = 'win',
  String blackResult = 'resigned',
  String timeClass = 'blitz',
  String timeControl = '300',
  int whiteRating = 1500,
  int blackRating = 1480,
}) => {
  'url': 'https://www.chess.com/game/live/$endTime',
  'pgn':
      '[White "$white"]\n[Black "$black"]\n[Result "1-0"]\n\n'
      '1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 1-0',
  'time_class': timeClass,
  'time_control': timeControl,
  'end_time': endTime,
  'rated': true,
  'rules': 'chess',
  'white': {'username': white, 'rating': whiteRating, 'result': whiteResult},
  'black': {'username': black, 'rating': blackRating, 'result': blackResult},
};

/// A fake chess.com for the user `alice`. Set [stats] to false to make the
/// stats endpoint fail, [games] to false for an empty month, [delay] to hold
/// every answer until the completer completes.
MockClient fakeChessCom({
  bool stats = true,
  bool games = true,
  bool avatar = false,
  Future<void>? delay,
}) => MockClient((req) async {
  if (delay != null) await delay;
  final path = req.url.path;
  http.Response ok(Object body) => http.Response(json.encode(body), 200);
  if (path == '/pub/player/alice') {
    return ok({
      'username': 'alice',
      'avatar': avatar ? 'https://example.invalid/a.png' : null,
    });
  }
  if (path == '/pub/player/alice/stats') {
    if (!stats) return http.Response('oops', 500);
    return ok({
      'chess_rapid': {
        'last': {'rating': 624},
      },
      'chess_blitz': {
        'last': {'rating': 578},
      },
    });
  }
  if (path == '/pub/player/alice/games/archives') {
    return ok({
      'archives': ['https://api.chess.com/pub/player/alice/games/2026/12'],
    });
  }
  if (path == '/pub/player/alice/games/2026/12') {
    if (!games) return ok({'games': <Object>[]});
    return ok({
      'games': [
        apiGame(endTime: 1765900000, blackRating: 494),
        apiGame(
          endTime: 1765800000,
          white: 'testopponent',
          black: 'alice',
          whiteResult: 'checkmated',
          blackResult: 'win',
          timeControl: '600',
          timeClass: 'rapid',
        ),
        apiGame(
          endTime: 1765700000,
          whiteResult: 'agreed',
          blackResult: 'agreed',
          timeControl: '180+2',
        ),
        apiGame(
          endTime: 1765600000,
          white: 'zed',
          black: 'alice',
          whiteResult: 'win',
          blackResult: 'resigned',
          timeControl: '1/86400',
          timeClass: 'daily',
        ),
      ],
    });
  }
  return http.Response('not found', 404);
});

/// A session with a fake chess.com. [user] is what the app "remembers".
AppSession testSession({String? user, MockClient? api}) {
  SharedPreferences.setMockInitialValues({'chesscom-user': ?user});
  return AppSession(client: ChessComClient(httpClient: api ?? fakeChessCom()));
}

/// The whole app with no splash.
Widget testApp(
  AppSession session, {
  Duration splash = Duration.zero,
  AnalysisCache cache = const NoAnalysisCache(),
}) => KnightBuddyApp(
  analysisCache: cache,
  autoCatchUp: false,
  startEngine: () async => likeableEngine(),
  session: session,
  splashDuration: splash,
);

bool _fontsLoaded = false;

/// The test harness draws every glyph as a box unless real fonts are loaded:
/// load the bundled fonts and the Material icon font.
Future<void> useRealFonts(WidgetTester t) async {
  if (_fontsLoaded) return;
  final root = io.Platform.environment['FLUTTER_ROOT'] ?? '';
  ByteData read(String path) =>
      ByteData.sublistView(io.File(path).readAsBytesSync());
  await t.runAsync(() async {
    for (final (family, file) in [
      ('Comic Letters', 'ComicLetters'),
      ('Comic Digits', 'ComicDigits'),
      ('Nunito', 'Nunito'),
    ]) {
      await (FontLoader(
        family,
      )..addFont(Future.value(read('assets/fonts/$file.ttf')))).load();
    }
    final icons = FontLoader('MaterialIcons')
      ..addFont(
        Future.value(
          read(
            '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ),
        ),
      );
    await icons.load();
  });
  _fontsLoaded = true;
}

void phone(WidgetTester t, Size size) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

final _shot = GlobalKey();

/// Wraps [app] so a picture can be taken of it with [snapshot].
Widget shootable(Widget app) => RepaintBoundary(key: _shot, child: app);

/// Saves a PNG of the screen to $RENDER_DIR/[name].png (only when that
/// environment variable is set, so normal test runs write nothing).
Future<void> snapshot(WidgetTester t, String name) async {
  final dir = io.Platform.environment['RENDER_DIR'];
  if (dir == null) return;
  await t.runAsync(() async {
    final boundary =
        _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final bytes = Uint8List.view(data!.buffer);
    io.File('$dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
  });
}

/// [child] with [session] around it, for a screen on its own.
Widget sessionScope(AppSession session, Widget child) =>
    SessionScope(session: session, child: child);
