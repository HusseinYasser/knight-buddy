import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import 'analysis/analysis_cache.dart';
import 'analysis/opening_book.dart';
import 'analysis/analysis_cache_scope.dart';
import 'analysis/file_analysis_cache.dart';
import 'app_shell.dart';
import 'data/app_session.dart';
import 'engine/engine_factory.dart';
import 'engine/engine_gate.dart';
import 'engine/engine_scope.dart';
import 'engine/uci_engine.dart';
import 'screens/splash_screen.dart';
import 'theme.dart';
import 'widgets/catch_up_scope.dart';
import 'widgets/piece_style.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadPieceSet();
  await OpeningBook.load();
  runApp(KnightBuddyApp(analysisCache: FileAnalysisCache()));
}

class KnightBuddyApp extends StatefulWidget {
  const KnightBuddyApp({
    super.key,
    this.startEngine = startPlatformEngine,
    this.session,
    this.splashDuration = const Duration(milliseconds: 1300),
    this.autoCatchUp = true,
    this.catchUpMaxGames = 30,
    this.analysisCache = const NoAnalysisCache(),
  });

  /// How to start the chess engine. Tests pass a fake.
  final Future<UciEngine> Function() startEngine;

  /// What the app remembers (chess.com user, last game). Tests pass one with a
  /// fake chess.com client.
  final AppSession? session;

  /// How long the animated splash plays. Zero skips it.
  final Duration splashDuration;

  /// Whether the app analyses the connected account's new games in the
  /// background when it opens. Tests that must stay quiet turn it off.
  final bool autoCatchUp;

  /// How many of the newest games one catch-up run analyses on its own.
  final int catchUpMaxGames;

  /// Where finished analyses are kept so a game is not analysed twice. Tests
  /// keep the default, which remembers nothing.
  final AnalysisCache analysisCache;

  @override
  State<KnightBuddyApp> createState() => _KnightBuddyAppState();
}

class _KnightBuddyAppState extends State<KnightBuddyApp> {
  late final AppSession _session = widget.session ?? AppSession();

  /// The phone has one engine; the viewer, the puzzle judge and the
  /// background catch-up take turns with it.
  final _gate = EngineGate();

  @override
  void initState() {
    super.initState();
    _session.load();
  }

  /// What screens start engines with: the same starter, in line at the gate.
  late final _foregroundEngine = _gate.wrap(widget.startEngine);

  @override
  Widget build(BuildContext context) {
    return SessionScope(
      session: _session,
      child: CatchUpScope(
        session: _session,
        startEngine: widget.startEngine,
        gate: _gate,
        cache: widget.analysisCache,
        autoStart: widget.autoCatchUp,
        maxGames: widget.catchUpMaxGames,
        child: AnalysisCacheScope(
          cache: widget.analysisCache,
          child: EngineScope(
            startEngine: _foregroundEngine,
            child: MaterialApp(
              title: 'Knight Buddy',
              debugShowCheckedModeBanner: false,
              theme: knightBuddyTheme(),
              builder: (context, child) =>
                  AnnotatedRegion<SystemUiOverlayStyle>(
                    value: systemBars,
                    child: child!,
                  ),
              home: SplashGate(
                duration: widget.splashDuration,
                child: const AppShell(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
