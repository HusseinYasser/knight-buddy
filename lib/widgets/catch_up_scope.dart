import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../analysis/analysis_cache.dart';
import '../data/app_session.dart';
import '../engine/engine_gate.dart';
import '../engine/uci_engine.dart';
import '../learning/background_budget.dart';
import '../learning/profile_catch_up.dart';

/// Owns the [ProfileCatchUp] for the whole app and makes it available to the
/// screens. It starts a catch-up when the app opens with a connected account
/// (and when the app comes back to the foreground), pauses it while the app is
/// in the background, and ends it when the account changes. While the app stays
/// open, games left over get another small batch every [CatchUpScope.nextBatch]
/// until none are left, or enough was done for the day.
class CatchUpScope extends StatefulWidget {
  const CatchUpScope({
    super.key,
    required this.session,
    required this.startEngine,
    required this.gate,
    this.cache,
    this.autoStart = true,
    this.maxGames = 30,
    this.batchSize = 5,
    this.budget,
    this.nextBatch = const Duration(minutes: 10),
    required this.child,
  });

  final AppSession session;

  /// The plain engine starter (the scope wraps it for the gate itself).
  final Future<UciEngine> Function() startEngine;
  final EngineGate gate;

  /// Where the catch-up keeps the analyses it makes.
  final AnalysisCache? cache;

  /// False in tests that must not start analysing on their own.
  final bool autoStart;

  /// How many of the newest games a run analyses on its own.
  final int maxGames;

  /// How many of those one run takes, and how long the phone rests before the
  /// next run.
  final int batchSize;
  final Duration nextBatch;

  /// The limit for a day; null for the usual one.
  final BackgroundBudget? budget;
  final Widget child;

  /// The catch-up, or null when there is no scope (screens built on their own
  /// in tests).
  static ProfileCatchUp? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_CatchUpInherited>()?.notifier;

  @override
  State<CatchUpScope> createState() => _CatchUpScopeState();
}

class _CatchUpScopeState extends State<CatchUpScope>
    with WidgetsBindingObserver {
  late final ProfileCatchUp _catchUp = ProfileCatchUp(
    client: widget.session.client,
    store: widget.session.profile,
    startEngine: widget.startEngine,
    gate: widget.gate,
    cache: widget.cache,
    maxGames: widget.maxGames,
    batchSize: widget.batchSize,
    budget: widget.budget ?? BackgroundBudget(),
    username: () => widget.session.username,
  );
  String? _user;
  Timer? _next;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.session.addListener(_onSession);
    _catchUp.addListener(_plan);
    _onSession();
  }

  /// Plans the next batch when a run is done and left games over. A run that
  /// failed or was cancelled is not followed up until the app is opened again.
  void _plan() {
    if (!widget.autoStart ||
        _catchUp.isPaused ||
        _catchUp.status != CatchUpStatus.done ||
        !_catchUp.hasNextBatch) {
      _next?.cancel();
      _next = null;
      return;
    }
    _next ??= Timer(widget.nextBatch, () {
      _next = null;
      _catchUp.start(force: true);
    });
  }

  /// Reacts to the connected account changing (and to the session finishing
  /// its load, which is when the saved account first becomes known).
  void _onSession() {
    final session = widget.session;
    if (!session.loaded) return;
    final user = session.username?.toLowerCase();
    if (user == _user) return;
    _user = user;
    _catchUp.accountChanged();
    if (user != null && widget.autoStart) _catchUp.start(force: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _catchUp.resume();
        if (widget.autoStart) _catchUp.start();
        _plan();
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _catchUp.pause();
        _plan();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.session.removeListener(_onSession);
    _next?.cancel();
    _catchUp.removeListener(_plan);
    _catchUp.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _CatchUpInherited(notifier: _catchUp, child: widget.child);
}

class _CatchUpInherited extends InheritedNotifier<ProfileCatchUp> {
  const _CatchUpInherited({required super.notifier, required super.child});
}
