import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:knight_buddy/analysis/analysis_cache.dart';
import 'package:knight_buddy/analysis/game_analysis_controller.dart';
import 'package:knight_buddy/analysis/opening_book.dart';
import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/learning/game_index.dart';
import 'package:knight_buddy/learning/game_profile.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/main.dart';
import 'package:knight_buddy/models/chesscom_game.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/play/coach_level.dart';
import 'package:knight_buddy/puzzles/own_puzzle_builder.dart';
import 'package:knight_buddy/puzzles/puzzle.dart';
import 'package:knight_buddy/puzzles/puzzle_library.dart';
import 'package:knight_buddy/puzzles/puzzle_progress_store.dart';
import 'package:knight_buddy/screens/play_coach_screen.dart';
import 'package:knight_buddy/screens/profile_screen.dart';
import 'package:knight_buddy/screens/puzzle_solver_screen.dart';
import 'package:knight_buddy/screens/time_class_summary_screen.dart';
import 'package:knight_buddy/services/chesscom_client.dart';
import 'package:knight_buddy/widgets/time_control_icons.dart';
import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../shell/shell_support.dart' show useRealFonts;
import 'remembered_engine.dart';

/// Takes the pictures for the README. To make them again (after a change to
/// the logo, the colors or a screen):
///
///     SCREENSHOTS=docs/screenshots flutter test test/screenshots
///
/// SCREENSHOTS is the folder to write to. Without it nothing here runs.
///
/// Everything shown is made up: the player "alice", the opponents and their
/// games (games.json, mostly played by a weakened Stockfish against itself).
/// The judgments are real: the app's own code works them out from Stockfish's
/// answers, kept in engine_answers.json.gz (see [RememberedEngine]).
final _folder = Platform.environment['SCREENSHOTS'];

const _phone = Size(390, 844);
const _sharpness = 2.5;
const _here = 'test/screenshots';

final _answers = EngineAnswers(File('$_here/engine_answers.json.gz'));
final _picture = GlobalKey();

/// One of the games in games.json, as chess.com would send it.
class _Game {
  _Game(Map<String, dynamic> json, int number)
    : white = json['white'] as String,
      black = json['black'] as String,
      result = json['result'] as String,
      type = json['type'] as String,
      moves = json['moves'] as String,
      end = DateTime.now().subtract(
        Duration(minutes: ((json['daysAgo'] as num) * 24 * 60).round()),
      ),
      rating = 824 - 6 * number,
      link = 'https://www.chess.com/game/live/${1000 - number}';

  final String white, black, result, type, moves, link;
  final DateTime end;
  final int rating;

  Side get side => white == 'alice' ? Side.white : Side.black;
  int _ratingOf(String name) =>
      name == 'alice' ? rating : rating - 20 + name.codeUnitAt(0) % 7 * 7;

  String get pgn =>
      '[White "$white"]\n[Black "$black"]\n[Result "$result"]\n'
      '[WhiteElo "${_ratingOf(white)}"]\n[BlackElo "${_ratingOf(black)}"]\n'
      '[TimeControl "$_clock"]\n[Link "$link"]\n'
      '[UTCDate "${_utc.substring(0, 10).replaceAll('-', '.')}"]\n'
      '[UTCTime "${_utc.substring(11, 19)}"]\n\n$moves $result';

  String get _utc => end.toUtc().toIso8601String();
  String get _clock => const {'rapid': '600', 'blitz': '300'}[type] ?? '60';

  Map<String, Object?> get api => {
    'url': link,
    'pgn': pgn,
    'time_class': type,
    'time_control': _clock,
    'end_time': end.millisecondsSinceEpoch ~/ 1000,
    'rated': true,
    'rules': 'chess',
    'white': _player(white, won: result == '1-0', lost: result == '0-1'),
    'black': _player(black, won: result == '0-1', lost: result == '1-0'),
  };

  Map<String, Object?> _player(
    String name, {
    required bool won,
    required bool lost,
  }) => {
    'username': name,
    'rating': _ratingOf(name),
    'result': won
        ? 'win'
        : lost
        ? 'resigned'
        : 'agreed',
  };
}

final _games = [
  for (final (i, g) in (jsonDecode(
    File('$_here/games.json').readAsStringSync(),
  ) as List).indexed)
    _Game(g as Map<String, dynamic>, i),
];

/// A chess.com that knows only alice.
final _chessCom = MockClient((request) async {
  final body = switch (request.url.path) {
    '/pub/player/alice' => {'username': 'alice'},
    '/pub/player/alice/stats' => {
      for (final (type, rating) in [
        ('rapid', 824),
        ('blitz', 806),
        ('bullet', 710),
      ])
        'chess_$type': {
          'last': {'rating': rating},
        },
    },
    '/pub/player/alice/games/archives' => {
      'archives': ['https://api.chess.com/pub/player/alice/games/now'],
    },
    '/pub/player/alice/games/now' => {
      'games': [for (final g in _games) g.api],
    },
    _ => null,
  };
  return body == null
      ? http.Response('{}', 404)
      : http.Response(jsonEncode(body), 200);
});

/// Alice's profile and the saved analyses, made the way the app makes them.
Future<(ProfileStore, AnalysisCache)> _analyzed() async {
  final cache = MemoryAnalysisCache();
  final store = ProfileStore(storage: MemoryProfileStorage());
  await store.switchTo('alice');
  final index = <GameIndexEntry>[];
  for (final g in _games) {
    final game = ParsedGame.fromPgn(g.pgn);
    final analysis = GameAnalysisController(
      game: game,
      startEngine: () async => RememberedEngine(_answers),
      cache: cache,
    );
    await analysis.start();
    expect(analysis.status, AnalysisStatus.done);
    final sent = ChessComGame.tryParse(g.api)!;
    index.add(GameIndexEntry.fromChessCom(sent, 'alice', id: g.link)!);
    await store.record(
      buildGameProfile(
        game: game,
        evals: analysis.evals,
        user: g.side,
        now: g.end,
        timeClass: g.type,
        outcome: sent.outcomeFor('alice'),
      ),
      owner: 'alice',
    );
  }
  await store.recordIndex(index, owner: 'alice');
  return (store, cache);
}

/// chessground writes the board's letters and numbers in Roboto, which Android
/// has and a test does not.
Future<void> _loadBoardFont(WidgetTester t) => t.runAsync(() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  final bytes = File('$root/bin/cache/artifacts/material_fonts/Roboto-Bold.ttf')
      .readAsBytesSync();
  await (FontLoader(
    'Roboto',
  )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
});

/// 256 colors are plenty for these screens and make a file a third of the
/// size. Needs ImageMagick; without it the picture is only larger.
void _shrink(String path) {
  try {
    Process.runSync('convert', [
      path,
      '-strip',
      '+dither',
      '-colors',
      '256',
      '-define',
      'png:exclude-chunks=date,time',
      path,
    ]);
  } on ProcessException {
    // Not installed.
  }
}

void main() {
  late ProfileStore profile;
  late AnalysisCache cache;
  late List<Puzzle> library;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    if (_folder == null) return;
    await OpeningBook.load();
    (profile, cache) = await _analyzed();
    final pack = File(PuzzleLibrary.asset).readAsStringSync();
    library = parsePack(pack).puzzles;
  });
  tearDownAll(_answers.save);

  /// Waits until the games and pictures are loaded and all is still.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await t.pump(const Duration(milliseconds: 300));
    }
    await t.pumpAndSettle();
  }

  /// Opens the app on Home, as alice has it.
  Future<void> open(WidgetTester t) async {
    await useRealFonts(t);
    await _loadBoardFont(t);
    t.view.devicePixelRatio = _sharpness;
    t.view.physicalSize = _phone * _sharpness;
    // Room for the clock and the gesture bar, as on a phone.
    t.view.padding = const FakeViewPadding(top: 24 * _sharpness);
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'chesscom-user': 'alice'});
    await t.pumpWidget(
      RepaintBoundary(
        key: _picture,
        child: KnightBuddyApp(
          splashDuration: Duration.zero,
          autoCatchUp: false,
          analysisCache: cache,
          startEngine: () async => RememberedEngine(_answers),
          session: AppSession(
            client: ChessComClient(httpClient: _chessCom),
            profile: profile,
            puzzles: PuzzleProgressStore(
              storage: MemoryPuzzleProgressStorage(),
            ),
            library: PuzzleLibrary.ready(library),
          ),
        ),
      ),
    );
    await settle(t);
  }

  Future<void> save(WidgetTester t, String name) async {
    await settle(t);
    expect(t.takeException(), isNull);
    await t.runAsync(() async {
      final page =
          _picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await page.toImage(pixelRatio: _sharpness);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_folder/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(Uint8List.sublistView(png!));
      _shrink('$_folder/$name.png');
    });
  }

  Future<void> tap(WidgetTester t, String key) async {
    final button = find.byKey(Key(key));
    await t.ensureVisible(button);
    await t.pumpAndSettle();
    await t.tap(button);
    await settle(t);
  }

  /// Opens [screen] on top of the app.
  Future<void> go(WidgetTester t, Widget screen) async {
    t
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
    await settle(t);
  }

  Future<void> play(WidgetTester t, String uci) async {
    t.widget<Chessboard>(find.byType(Chessboard)).onMove!(Move.parse(uci)!);
    await settle(t);
  }

  void shot(String name, Future<void> Function(WidgetTester t) steps) =>
      testWidgets(name, (t) async {
        await open(t);
        await steps(t);
        await save(t, name);
      }, skip: _folder == null);

  shot('home', (t) async {});

  // 9. Bg5 forgets that the bishop on d5 is attacked.
  shot('review', (t) async {
    await tap(t, 'nav-games');
    await tap(t, 'game-${_games.first.link}');
    await tap(t, 'move-17');
  });

  // The better move instead, and Stockfish's reply.
  shot('try-a-move', (t) async {
    await tap(t, 'nav-games');
    await tap(t, 'game-${_games.first.link}');
    await tap(t, 'move-16');
    await play(t, 'd5b3');
    await tap(t, 'explore-move-1');
  });

  // The early queen move that every beginner tries.
  shot('coach-game', (t) async {
    await go(
      t,
      PlayCoachScreen(
        user: Side.white,
        level: CoachLevel(800),
        pause: Duration.zero,
        random: Random(1),
      ),
    );
    await play(t, 'e2e4');
    await play(t, 'd1h5');
  });

  shot('puzzle', (t) async {
    // The queen is attacked, and there is a free bishop.
    final puzzles = ownPuzzles(profile.games);
    final first = puzzles.indexWhere(
      (p) => p.fen.startsWith('r2q1rk1/2p1bppp/p7/n3p3'),
    );
    await go(t, PuzzleSolverScreen(puzzles: puzzles.sublist(first, first + 5)));
    await play(t, 'd1f3');
    await play(t, 'a2b3');
  });

  shot('themes', (t) async {
    await tap(t, 'nav-puzzles');
    await t.drag(find.byKey(const Key('puzzles-list')), const Offset(0, -347));
  });

  shot('rapid-summary', (t) async {
    await go(t, const TimeClassSummaryScreen(initial: TimeControlKind.rapid));
    final list = find.byKey(const Key('summary-list'));
    await t.drag(list, const Offset(0, -760));
    await t.pumpAndSettle();
    await t.drag(list, const Offset(0, -36));
  });

  shot('profile', (t) async => go(t, const ProfileScreen()));
}
