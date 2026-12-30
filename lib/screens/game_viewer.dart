import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../analysis/analysis_cache_scope.dart';
import '../analysis/explore_controller.dart';
import '../analysis/game_analysis_controller.dart';
import '../analysis/move_review.dart';
import '../coach/move_caption.dart';
import '../data/app_session.dart';
import '../engine/engine_scope.dart';
import '../engine/engine_session.dart';
import '../engine/uci_engine.dart';
import '../learning/game_profile.dart';
import '../learning/game_takeaway.dart';
import '../models/captured_pieces.dart';
import '../models/chesscom_profile.dart';
import '../models/parsed_game.dart';
import '../widgets/app_logo.dart';
import '../widgets/board_badge.dart';
import '../widgets/board_theme.dart';
import '../widgets/captured_pieces_row.dart';
import '../widgets/coach_avatar.dart';
import '../widgets/coach_dialogue.dart';
import '../widgets/eval_bar.dart';
import '../widgets/motion.dart';
import '../widgets/move_strip.dart';
import '../widgets/next_flag_button.dart';
import '../widgets/piece_style.dart';
import '../play/coach_game_controller.dart';
import '../puzzles/own_puzzle_builder.dart';
import '../puzzles/puzzle.dart';
import '../theme.dart';
import '../widgets/board_screen_text.dart';
import '../widgets/player_card.dart';
import '../widgets/review_navigator.dart';
import '../widgets/takeaway_sheet.dart';
import 'puzzle_solver_screen.dart';
import 'viewer_layout.dart';
import '../look.dart';
import '../widgets/board_frame.dart';

/// Where the viewer remembers the Engine replies switch of explore mode.
abstract final class GameViewerReplies {
  static const key = 'explore-engine-replies';
}

/// Plays through a parsed game move by move.
class GameViewer extends StatefulWidget {
  const GameViewer({
    super.key,
    required this.game,
    this.initialOrientation = Side.white,
    this.initialIndex = 0,
    this.profileLoader,
    this.fromChessCom = false,
    this.isPuzzle = false,
  });

  final ParsedGame game;

  /// Which side is shown at the bottom when the viewer opens. The user can
  /// flip it with the app bar button.
  final Side initialOrientation;

  /// The half-move shown first (0 = the start position).
  final int initialIndex;

  /// Looks up a player's profile (avatar, title) by username. Optional: only
  /// games from an online source have profiles. Failures are ignored.
  final Future<ChessComProfile> Function(String username)? profileLoader;

  /// The game was fetched from chess.com. Only such games may count in the
  /// profile; pasted ones never do.
  final bool fromChessCom;

  /// The moves of a puzzle, not a game: nothing about it is saved.
  final bool isPuzzle;

  @override
  State<GameViewer> createState() => _GameViewerState();
}

class _GameViewerState extends State<GameViewer> {
  /// 0 = start position, n = after ply n.
  late int _index = widget.initialIndex.clamp(0, widget.game.plies.length);

  late Side _orientation = widget.initialOrientation;

  GameAnalysisController? _analysis;
  AppSession? _session;
  bool _profileRecorded = false;
  final _profiles = <Side, ChessComProfile>{};

  ReviewFilter _filter = ReviewFilter.mistakes;
  bool _bothSides = false;

  /// The board the user can move pieces on (in the game and in a line).
  late final ChessboardController _board;
  String? _boardState;

  /// A side line being explored, or null in the game. [_leftAt] is the game
  /// move the user was on when they left, to come back to.
  ExploreController? _explore;
  int _leftAt = 0;
  bool _replies = true;
  Future<UciEngine> Function()? _startEngine;

  /// Positions (as indexes into the game) right after each flagged move, so
  /// the move strip's highlight, the panel and the board all agree on which
  /// move is being discussed. Only the board's bottom side unless
  /// [_bothSides].
  List<int> _flagged(GameAnalysisController analysis) => [
    for (final r in analysis.reviews)
      if (r != null &&
          (_bothSides || r.mover == _orientation) &&
          switch (_filter) {
            ReviewFilter.mistakes => r.isMistakeOrWorse,
            ReviewFilter.misses => r.isMiss,
            ReviewFilter.great => r.special != null,
            ReviewFilter.good => r.isGoodMove,
          })
        r.ply,
  ];

  @override
  void initState() {
    super.initState();
    _board = ChessboardController(game: _gameData());
    SharedPreferences.getInstance().then((prefs) {
      final on = prefs.getBool(GameViewerReplies.key);
      if (on != null && mounted) setState(() => _replies = on);
    }, onError: (_) {});
    final load = widget.profileLoader;
    if (load == null) return;
    for (final side in Side.values) {
      load(_nameOf(side)).then((profile) {
        if (mounted) setState(() => _profiles[side] = profile);
      }, onError: (_) {});
    }
  }

  String _nameOf(Side side) => side == Side.white ? _game.white : _game.black;

  /// [above]: the player is at the bottom of the board, so the captured
  /// pieces go above their name (nearest the board); otherwise below it.
  Widget _card(Side side, Key key, CapturedPieces captured) => PlayerCard(
    key: key,
    captured: CapturedPiecesRow(
      pieces: captured.capturedBy(side),
      pieceColor: side.opposite,
      advantage: captured.advantageOf(side),
    ),
    name: _nameOf(side),
    rating: side == Side.white ? _game.whiteRating : _game.blackRating,
    title:
        _profiles[side]?.title ??
        (side == Side.white ? _game.whiteTitle : _game.blackTitle),
    avatarUrl: _profiles[side]?.avatarUrl,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    CoachAvatar.precache(context);
    _session = SessionScope.maybeOf(context);
    _startEngine = EngineScope.of(context);
    // Created once, the first time the scope is available. start() is
    // idempotent, so calling it on every dependency change is harmless.
    _analysis ??= GameAnalysisController(
      game: _game,
      startEngine: EngineScope.of(context),
      cache: widget.isPuzzle ? null : AnalysisCacheScope.maybeOf(context),
    )..addListener(_onAnalysisChanged);
    _analysis!.start();
  }

  /// When the whole game has been analysed, adds the user's mistakes to the
  /// long-term profile (once; a game is never counted twice anyway).
  void _onAnalysisChanged() {
    final analysis = _analysis;
    final session = _session;
    if (_profileRecorded ||
        analysis == null ||
        session == null ||
        analysis.status != AnalysisStatus.done ||
        !analysis.isSettled) {
      return;
    }
    _profileRecorded = true;
    // Only the connected account's own games from chess.com count; any other
    // game is still fully analysed here, it just is not remembered.
    // Everybody knows that a game against the coach is none of those.
    if (widget.isPuzzle ||
        _game.headers['Event'] == CoachGameController.coachEvent) {
      return;
    }
    if (!widget.fromChessCom) {
      _noteNotRecorded("Pasted games aren't added to your profile.");
      return;
    }
    final user = userSideFor(_game, username: session.username);
    if (user == null) {
      _noteNotRecorded(
        session.username != null
            ? "This game isn't added to your profile: you weren't a player."
            : "This game isn't added to a profile: no chess.com account "
                  'is connected.',
      );
      return;
    }
    session.profile.record(
      buildGameProfile(game: _game, evals: analysis.evals, user: user),
      owner: session.username,
    );
  }

  /// A brief note (it floats above the buttons and leaves, so the board never
  /// moves) saying why this game is not counted in the profile.
  void _noteNotRecorded(String why) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        key: const Key('not-in-profile'),
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(
          Space.lg,
          0,
          Space.lg,
          _toolbarHeight + _footerLift + Space.sm,
        ),
        content: Text(why),
      ),
    );
  }

  @override
  void dispose() {
    _analysis?.dispose();
    _explore?.dispose();
    _board.dispose();
    super.dispose();
  }

  ParsedGame get _game => widget.game;

  void _goTo(int i) {
    final to = i.clamp(0, _game.plies.length).toInt();
    final step = (to - _index).abs() == 1;
    setState(() => _index = to);
    _syncBoard(animate: step);
  }

  // --- The board and exploring a line ---

  /// The position on the board: the line's when exploring, else the game's.
  String get _shownFen =>
      _explore?.fen ??
      (_index == 0 ? _game.startFen : _game.plies[_index - 1].fenAfter);

  Move? get _shownLastMove => _explore != null
      ? _explore!.lastMove
      : (_index == 0 ? null : _game.plies[_index - 1].move);

  /// The side to move can move its pieces, unless the game (or line) is over
  /// or the engine is about to reply.
  GameData _gameData() {
    final fen = _shownFen;
    final pos = Chess.fromSetup(Setup.parseFen(fen));
    final locked = pos.isGameOver || (_explore?.replyPending ?? false);
    return GameData(
      fen: fen,
      playerSide: locked
          ? PlayerSide.none
          : (pos.turn == Side.white ? PlayerSide.white : PlayerSide.black),
      sideToMove: pos.turn,
      validMoves: makeLegalMoves(pos),
      lastMove: _shownLastMove,
      kingSquareInCheck: pos.isCheck ? pos.board.kingOf(pos.turn) : null,
    );
  }

  void _syncBoard({bool animate = true}) {
    final data = _gameData();
    final state = '${data.fen}|${data.lastMove?.uci}|${data.playerSide}';
    if (state == _boardState) return;
    _boardState = state;
    _board.updatePosition(
      data,
      animate: animate && !motionReduced(context),
      resetPremove: true,
    );
  }

  /// A move on the board. In the game, the game's own next move just steps
  /// forward; any other move leaves the game for a line from here.
  void _onBoardMove(Move move, {bool? viaDragAndDrop}) {
    final ex = _explore;
    if (ex != null) {
      if (ex.play(move)) {
        HapticFeedback.selectionClick();
      } else {
        _boardState = null;
        _syncBoard(animate: false);
      }
      return;
    }
    final pos = Chess.fromSetup(Setup.parseFen(_shownFen));
    final played = move is NormalMove ? pos.normalizeMove(move) : move;
    if (_index < _game.plies.length) {
      final next = _game.plies[_index].move;
      final gameMove = next is NormalMove ? pos.normalizeMove(next) : next;
      if (gameMove.uci == played.uci) {
        _goTo(_index + 1);
        return;
      }
    }
    _startExplore(played);
  }

  /// Leaves the game at the position on the board and plays [first].
  void _startExplore(Move first) {
    final start = _startEngine;
    if (start == null) return;
    final ex = ExploreController(
      game: _game,
      baseIndex: _index,
      gameEvals: _analysis!.evals,
      startEngine: start,
      engineReplies: _replies,
      replyPause: motionReduced(context)
          ? Duration.zero
          : const Duration(milliseconds: 350),
    );
    _leftAt = _index;
    _explore = ex;
    ex.addListener(_onExploreChanged);
    ex.start();
    if (!ex.play(first)) {
      _backToGame();
      return;
    }
    HapticFeedback.selectionClick();
  }

  void _onExploreChanged() {
    if (!mounted) return;
    setState(() {});
    _syncBoard();
  }

  /// Back to the exact game move the user left from. Nothing of the line is
  /// kept.
  void _backToGame() {
    final ex = _explore;
    if (ex == null) return;
    ex.removeListener(_onExploreChanged);
    ex.dispose();
    setState(() {
      _explore = null;
      _index = _leftAt;
    });
    _syncBoard(animate: false);
  }

  void _toggleReplies() {
    final on = !_replies;
    setState(() => _replies = on);
    _explore?.engineReplies = on;
    SharedPreferences.getInstance().then(
      (prefs) => prefs.setBool(GameViewerReplies.key, on),
      onError: (_) => false,
    );
  }

  /// Heights of the fixed pieces around the board, used to keep the board from
  /// outgrowing a short screen. Every block has a fixed height, so the board
  /// sits in the same place on every move.
  static const _cardHeight = PlayerCard.height;
  static const _evalHeight = 14.0; // the slot; the bar itself is thinner
  static const _barThickness = 8.0;
  static const _toolbarHeight = 46.0;

  /// Extra air between the footer and the phone's own gesture area, on top of
  /// the safe-area inset.
  static const _footerLift = 18.0;

  /// The blocks of the portrait layout whose size never changes: the strip,
  /// eval bar, coach, both player rows and the footer. What is left over is
  /// shared between the board and the gaps.
  double _portraitFixed(BuildContext context) =>
      MoveStrip.height +
      Space.xs +
      _evalHeight +
      CoachDialogue.heightFor(context) +
      _cardHeight +
      _cardHeight +
      _toolbarHeight +
      _footerLift +
      MediaQuery.paddingOf(context).bottom;

  @override
  Widget build(BuildContext context) {
    final fen = _shownFen;
    final analysis = _analysis!;
    final ex = _explore;
    final captured = CapturedPieces.fromFen(fen);

    return BoardScreenText(
      child: Scaffold(
        body: Column(
          children: [
            _Header(
              onFlip: () =>
                  setState(() => _orientation = _orientation.opposite),
            ),
            Expanded(
              // The toolbar looks after the bottom inset itself; only the sides
              // are kept clear here (a notch in landscape).
              child: SafeArea(
                top: false,
                bottom: false,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final landscape =
                        constraints.maxWidth > constraints.maxHeight * 1.15;
                    return ListenableBuilder(
                      listenable: Listenable.merge([
                        analysis,
                        pieceSetNotifier,
                      ]),
                      builder: (context, _) {
                        final eval = ex != null
                            ? ex.eval
                            : analysis.evals[_index];
                        final shownReview = ex != null
                            ? ex.review
                            : (_index > 0 ? analysis.reviews[_index] : null);
                        final over = ex?.gameOver != null;

                        // Playable for the side to move: a move different from
                        // the game's starts a line from here.
                        Widget board(double size) => BoardFrame(
                          size: size,
                          builder: (inner) => BoardWithBadge(
                            size: inner,
                            orientation: _orientation,
                            mark: shownReview?.mark,
                            ply: ex != null
                                ? (ex.cursor == 0
                                      ? null
                                      : ex.line[ex.cursor - 1].ply)
                                : (_index == 0
                                      ? null
                                      : _game.plies[_index - 1]),
                            child: Chessboard(
                              size: inner,
                              controller: _board,
                              orientation: _orientation,
                              onMove: _onBoardMove,
                              // a-h and 1-8 labels inside the squares; they follow the
                              // board orientation.
                              settings: ChessboardSettings(
                                colorScheme: knightBuddyBoard,
                                pieceAssets: pieceSetNotifier.value.assets,
                                enableCoordinates: true,
                                enablePremoves: false,
                                animationDuration: motionReduced(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 220),
                              ),
                              shapes: {
                                if (!over) ..._bestMoveArrow(eval),
                                ..._alternativeArrow(shownReview),
                              },
                            ),
                          ),
                        );

                        // Fixed height, so a row never changes the board's position.
                        Widget card(Side side, Key key) => Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Space.lg,
                          ),
                          child: SizedBox(
                            height: _cardHeight,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: _card(side, key, captured),
                            ),
                          ),
                        );

                        final evalBar = Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Space.lg,
                          ),
                          child: EvalBar(
                            score: eval?.score,
                            orientation: _orientation,
                            height: _barThickness,
                            slot: _evalHeight,
                          ),
                        );

                        final topCard = card(
                          _orientation.opposite,
                          const Key('card-top'),
                        );
                        final bottomCard = card(
                          _orientation,
                          const Key('card-bottom'),
                        );
                        final Widget status = ex != null
                            ? _ExploreStatus(controller: ex)
                            : _AnalysisStatus(controller: analysis);
                        final coach = ex != null
                            ? _exploreCoach(ex)
                            : _coachDialogue(analysis);
                        final moves = ex != null
                            ? _lineStrip(ex)
                            : MoveStrip(
                                game: _game,
                                current: _index,
                                reviews: analysis.reviews,
                                onTap: _goTo,
                              );
                        final toolbar = ex != null
                            ? _exploreToolbar(ex)
                            : _toolbar(analysis);

                        if (landscape) {
                          // Board on the left at full height, everything else beside it.
                          // (A low screen gets a small board, never a cut-off one.)
                          // The phone's own bar stays clear, as below the buttons.
                          final bar = MediaQuery.paddingOf(context).bottom;
                          final boardSize = math.max(
                            100.0,
                            math.min(
                              constraints.maxHeight - bar - 2 * _cardHeight,
                              constraints.maxWidth * 0.55,
                            ),
                          );
                          return Row(
                            children: [
                              SizedBox(
                                // Room for a name beside a small board.
                                width: math.max(200, boardSize),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    topCard,
                                    board(boardSize),
                                    bottomCard,
                                    SizedBox(height: bar),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  children: [
                                    moves,
                                    Expanded(
                                      child: SingleChildScrollView(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            const SizedBox(height: Space.md),
                                            evalBar,
                                            const SizedBox(height: Space.md),
                                            coach,
                                            status,
                                          ],
                                        ),
                                      ),
                                    ),
                                    toolbar,
                                  ],
                                ),
                              ),
                            ],
                          );
                        }

                        // Portrait: the board takes the full width unless the screen
                        // is too short for that. The move list is pinned at the top and
                        // the toolbar at the bottom; if the screen is still too short,
                        // the part in between scrolls.
                        final metrics = computeViewerMetrics(
                          width: constraints.maxWidth,
                          height: constraints.maxHeight,
                          fixed: _portraitFixed(context),
                        );
                        final boardSize = metrics.board;
                        final gaps = metrics.gaps;
                        return Column(
                          children: [
                            moves,
                            Expanded(
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const SizedBox(height: Space.xs),
                                    evalBar,
                                    SizedBox(height: gaps.evalCoach),
                                    coach,
                                    SizedBox(height: gaps.coachRow),
                                    topCard,
                                    SizedBox(height: gaps.rowBoard),
                                    Center(child: board(boardSize)),
                                    SizedBox(height: gaps.rowBoard),
                                    bottomCard,
                                    // The engine's progress lives in the gap
                                    // above the footer, so it never moves the
                                    // board.
                                    SizedBox(
                                      height: gaps.rowFooter,
                                      child: Center(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: status,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            toolbar,
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The bottom toolbar: Options, a big "next mistake" button and the
  /// back/forward arrows. Long-pressing an arrow jumps to the first/last move.
  Widget _toolbar(GameAnalysisController analysis) {
    final flagged = _flagged(analysis);
    final later = flagged.where((i) => i > _index);
    final atEnd = _index >= _game.plies.length;
    // Nothing left to visit: the review ends with the coach's lesson.
    final takeaway =
        later.isEmpty &&
        _filter == ReviewFilter.mistakes &&
        !widget.isPuzzle &&
        analysis.status == AnalysisStatus.done &&
        analysis.isSettled;
    // No band of its own: the buttons sit on the page.
    return Material(
      color: Colors.transparent,
      // Clear of the phone's own gesture bar or navigation buttons, plus a
      // little air.
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.only(bottom: _footerLift),
          child: SizedBox(
            height: _toolbarHeight,
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: _ToolbarButton(
                    key: const Key('options'),
                    icon: Icons.tune_rounded,
                    label: 'Options',
                    onTap: () => _openOptions(analysis),
                  ),
                ),
                Expanded(
                  flex: 7,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    child: NextFlagButton(
                      key: const Key('next-flag'),
                      label: takeaway ? 'Game takeaway' : _filter.nextLabel,
                      icon: takeaway
                          ? Icons.lightbulb_rounded
                          : Icons.flag_rounded,
                      counter: flagCounterText(
                        filter: _filter,
                        total: flagged.length,
                        position: flagged.where((i) => i <= _index).length,
                        analyzing: analysis.status == AnalysisStatus.running,
                        failed: analysis.status == AnalysisStatus.failed,
                      ),
                      onPressed: takeaway
                          ? () => _openTakeaway(analysis)
                          : later.isEmpty
                          ? null
                          : () => _goTo(later.first),
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: _ToolbarButton(
                    key: const Key('prev'),
                    icon: Icons.arrow_back_ios_new_rounded,
                    label: 'Back',
                    onTap: _index > 0 ? () => _goTo(_index - 1) : null,
                    onLongPress: _index > 0 ? () => _goTo(0) : null,
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: _ToolbarButton(
                    key: const Key('next'),
                    icon: Icons.arrow_forward_ios_rounded,
                    label: 'Forward',
                    onTap: atEnd ? null : () => _goTo(_index + 1),
                    onLongPress: atEnd ? null : () => _goTo(_game.plies.length),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The coach's lesson from the game, for the side at the bottom.
  void _openTakeaway(GameAnalysisController analysis) {
    final side = _orientation;
    final profile = buildGameProfile(
      game: _game,
      evals: analysis.evals,
      user: side,
    );
    final takeaway = GameTakeaway.of(profile);
    final costliest = takeaway.costliest;
    // Puzzles keep a schedule, so they are only made from the connected
    // account's own games, the ones that count in the profile.
    final own =
        widget.fromChessCom &&
        userSideFor(_game, username: _session?.username) == side &&
        (_session?.profile.contains(profile.id) ?? false);
    final puzzles = own ? ownPuzzles([profile]) : const <Puzzle>[];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => TakeawaySheet(
        takeaway: takeaway,
        mover: side,
        player: _nameOf(side),
        costliestLabel: costliest == null ? null : _label(costliest.ply),
        costliestText: costliest == null
            ? null
            : _captionFor(analysis, ply: costliest.ply)?.text,
        onShowMove: costliest == null
            ? null
            : () {
                Navigator.of(sheetContext).pop();
                _goTo(costliest.ply);
              },
        puzzles: puzzles.length,
        onPractice: puzzles.isEmpty
            ? null
            : () {
                Navigator.of(sheetContext).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PuzzleSolverScreen(
                      puzzles: puzzles,
                      title: 'From this game',
                      doneLabel: 'Back to the game',
                    ),
                  ),
                );
              },
      ),
    );
  }

  /// What to look for with the big button, first/last move shortcuts and what
  /// the engine thinks of the position.
  void _openOptions(GameAnalysisController analysis) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => ReviewOptions(
          engineSummary: _engineSummary(analysis),
          filter: _filter,
          bothSides: _bothSides,
          onPrevious: _flagged(analysis).where((i) => i < _index).isEmpty
              ? null
              : () {
                  Navigator.of(sheetContext).pop();
                  _goTo(_flagged(analysis).where((i) => i < _index).last);
                },
          onFilter: (f) {
            setState(() => _filter = f);
            setSheetState(() {});
          },
          onBothSides: (v) {
            setState(() => _bothSides = v);
            setSheetState(() {});
          },
          onFirst: () {
            Navigator.of(sheetContext).pop();
            _goTo(0);
          },
          onLast: () {
            Navigator.of(sheetContext).pop();
            _goTo(_game.plies.length);
          },
        ),
      ),
    );
  }

  /// "Eval +0.34 • Best: e4 • depth 14" for the position on the board.
  String _engineSummary(GameAnalysisController analysis) {
    final e = analysis.evals[_index];
    if (e == null) return 'Waiting for the engine...';
    final best = _bestMoveSan(e);
    return 'Eval ${e.score.display}'
        '${best != null ? '  •  Best: $best' : ''}'
        '  •  depth ${e.depth}';
  }

  /// The coach: a face with a speech bubble about the move on the board.
  Widget _coachDialogue(GameAnalysisController analysis) {
    final review = _index > 0 ? analysis.reviews[_index] : null;
    return CoachDialogue(
      moveLabel: _index == 0 ? 'Start position' : _label(_index),
      hint: widget.isPuzzle
          ? 'Step through with the arrows, or move any piece to try an idea.'
          : 'Step through the game with the arrows, or tap a move above.',
      review: review,
      bestSan: review == null
          ? null
          : _bestSanIfDifferent(review, analysis.evals[_index - 1]),
      caption: _index > 0 ? _captionFor(analysis) : null,
      yourMove: review == null || review.mover == _orientation,
      mover: review?.mover ?? _game.moverOf(_index),
    );
  }

  /// The coach in a line: the verdict on the move tried, or what to do at
  /// its start, or how the line ended.
  Widget _exploreCoach(ExploreController ex) {
    final review = ex.review;
    final line = ex.lineGame;
    final p = ex.cursor == 0 ? null : line.plies[ex.ply - 1];
    var caption = p == null
        ? null
        : MoveCaptioner(you: _orientation).forPly(
            game: line,
            evals: ex.lineEvals,
            ply: ex.ply,
            review: review,
          );
    final over = ex.gameOver;
    if (over != null) caption = MoveCaption(over, CaptionTone.neutral);
    final before = p == null ? null : ex.lineEvals[ex.ply - 1];
    final byEngine = ex.cursor > 0 && ex.line[ex.cursor - 1].byEngine;
    return CoachDialogue(
      moveLabel: p == null
          ? 'Your line'
          : byEngine
          ? "Engine's reply: ${_labelOf(p)}"
          : _labelOf(p),
      hint: ex.engineError != null
          ? 'Engine not available. You can still move the pieces.'
          : 'Move a piece to try your idea.',
      review: review,
      bestSan: review == null || before == null
          ? null
          : _bestSanIfDifferent(review, before, game: line),
      caption: caption,
      yourMove: review == null || review.mover == _orientation,
      mover: review?.mover ?? (p == null ? Side.white : _game.moverOf(p.ply)),
    );
  }

  /// The line's own moves, in place of the game's, with where it started.
  Widget _lineStrip(ExploreController ex) {
    final number = _game.moveNumberOf(ex.firstPly);
    return MoveStrip(
      stripKey: const Key('explore-strip'),
      game: ex.lineGame,
      current: ex.ply,
      reviews: ex.lineReviews,
      onTap: (ply) => ex.goTo(ply - ex.baseIndex),
      firstPly: ex.firstPly,
      keyPrefix: 'explore-move-',
      keyOffset: ex.baseIndex,
      leading: Padding(
        padding: const EdgeInsets.only(right: Space.sm),
        child: Text(
          'From move $number:',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            fontSize: 12,
            color: look.accentBright,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  /// The toolbar in a line: back to the game, the engine's move, whether the
  /// engine answers, and back/forward inside the line.
  Widget _exploreToolbar(ExploreController ex) {
    final best = ex.bestMove;
    final bestSan = best == null ? null : ex.position.makeSan(best).$2;
    return Material(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.only(bottom: _footerLift),
          child: SizedBox(
            height: _toolbarHeight,
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: _ToolbarButton(
                    key: const Key('explore-back-to-game'),
                    icon: Icons.keyboard_return_rounded,
                    label: widget.isPuzzle ? 'To puzzle' : 'To game',
                    onTap: _backToGame,
                  ),
                ),
                Expanded(
                  flex: 6,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    child: NextFlagButton(
                      key: const Key('explore-play-best'),
                      icon: Icons.bolt_rounded,
                      label: 'Play best',
                      counterKey: const Key('explore-best-move'),
                      counter:
                          bestSan ??
                          (ex.gameOver != null
                              ? 'Game over'
                              : ex.engineError != null
                              ? 'No engine'
                              : 'Thinking...'),
                      onPressed: best == null || ex.replyPending
                          ? null
                          : () {
                              if (ex.playBest()) {
                                HapticFeedback.selectionClick();
                              }
                            },
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: _ToolbarButton(
                    key: const Key('explore-engine-replies'),
                    icon: _replies
                        ? Icons.smart_toy_rounded
                        : Icons.smart_toy_outlined,
                    label: _replies ? 'Replies on' : 'Replies off',
                    active: _replies,
                    onTap: _toggleReplies,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: _ToolbarButton(
                    key: const Key('explore-prev'),
                    icon: Icons.arrow_back_ios_new_rounded,
                    label: 'Back',
                    onTap: ex.cursor > 0 ? ex.back : null,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: _ToolbarButton(
                    key: const Key('explore-next'),
                    icon: Icons.arrow_forward_ios_rounded,
                    label: 'Fwd',
                    onTap: ex.cursor < ex.line.length ? ex.forward : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// What the move at the current position does, in plain words. Works while
  /// the analysis is still running (then it only says what the move does).
  MoveCaption? _captionFor(GameAnalysisController analysis, {int? ply}) =>
      MoveCaptioner(you: _orientation).forPly(
        game: _game,
        evals: analysis.evals,
        ply: ply ?? _index,
        review: analysis.reviews[ply ?? _index],
      );

  /// The engine's best move for [e], in SAN.
  String? _bestMoveSan(PositionEval e) {
    final uci = e.bestMove;
    if (uci == null) return null;
    try {
      final pos = Chess.fromSetup(Setup.parseFen(e.fen));
      final move = Move.parse(uci);
      return move == null ? null : pos.makeSan(move).$2;
    } on Object {
      return null;
    }
  }

  /// The engine's preferred move in SAN, unless it is the move that was played.
  String? _bestSanIfDifferent(
    MoveReview review,
    PositionEval? eval, {
    ParsedGame? game,
  }) {
    final uci = review.bestMoveUci;
    if (uci == null ||
        eval == null ||
        uci == (game ?? _game).plies[review.ply - 1].move.uci) {
      return null;
    }
    return sanForUci(eval.fen, uci);
  }

  /// The engine's suggestion for the position on the board, as an arrow.
  Set<Shape> _bestMoveArrow(PositionEval? eval) {
    final uci = eval?.bestMove;
    if (uci == null) return const {};
    final move = Move.parse(uci);
    if (move is! NormalMove) return const {};
    return {Arrow(color: bestMoveArrowColor, orig: move.from, dest: move.to)};
  }

  /// When the move just played was a slip, a blue arrow for what the engine
  /// preferred instead. (Drawn on the board after the move: the squares still
  /// make sense even though the position has changed.)
  Set<Shape> _alternativeArrow(MoveReview? review) {
    final uci = review?.bestMoveUci;
    if (review == null || uci == null || review.isGoodMove || review.isBook) {
      return const {};
    }
    final move = Move.parse(uci);
    if (move is! NormalMove) return const {};
    return {
      Arrow(color: alternativeArrowColor, orig: move.from, dest: move.to),
    };
  }

  String _label(int ply) => _labelOf(_game.plies[ply - 1]);

  String _labelOf(PlyInfo p) {
    final number = _game.moveNumberOf(p.ply);
    return _game.moverOf(p.ply) == Side.white
        ? '$number. ${p.san}'
        : '$number... ${p.san}';
  }
}

/// One slot of the bottom toolbar: an icon with a small label under it.
class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.active = false,
  });

  final IconData icon;
  final String label;

  /// Shown in the brand green (a switch that is on).
  final bool active;

  /// Null greys the button out.
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = onTap == null
        ? look.disabled
        : active
        ? look.accent
        : look.muted;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(Radii.md),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 22),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontSize: 10.5,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// A slim progress line while the engine is working, or its error. Nothing
/// when everything is analyzed.
class _AnalysisStatus extends StatelessWidget {
  const _AnalysisStatus({required this.controller});

  final GameAnalysisController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (controller.status == AnalysisStatus.failed) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: Text(
          controller.error ?? 'Engine error',
          key: const Key('analysis-error'),
          textAlign: TextAlign.center,
          style: TextStyle(color: theme.colorScheme.error),
        ),
      );
    }
    if (controller.status != AnalysisStatus.running) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 160,
              child: LinearProgressIndicator(
                key: const Key('analysis-progress'),
                value: controller.progress,
                minHeight: 3,
              ),
            ),
            const SizedBox(width: Space.sm),
            Text(
              'Analyzing ${controller.completed}/${controller.total}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: Palette.textMuted,
                fontFeatures: tabularFigures,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// In a line: a quiet "Engine thinking..." while the engine looks at the
/// position, or why there is no engine. Nothing otherwise.
class _ExploreStatus extends StatelessWidget {
  const _ExploreStatus({required this.controller});

  final ExploreController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(color: Palette.textMuted);
    if (controller.engineError != null) {
      return Text(
        'Engine not available',
        key: const Key('explore-engine-error'),
        style: style,
      );
    }
    final e = controller.eval;
    if (!controller.thinking && e == null) return const SizedBox.shrink();
    return Row(
      key: const Key('explore-status'),
      mainAxisSize: MainAxisSize.min,
      children: [
        if (controller.thinking) ...[
          const SizedBox(
            width: 10,
            height: 10,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
          const SizedBox(width: Space.sm),
        ],
        Text(
          controller.thinking
              ? 'Engine thinking...'
              : 'Engine depth ${e!.depth}',
          style: style?.copyWith(fontFeatures: tabularFigures),
        ),
      ],
    );
  }
}

/// The top of the screen: back on the left, the compact logo in the middle,
/// flip on the right. Starts below the status bar with some air, and every
/// icon has a 48dp touch target.
class _Header extends StatelessWidget {
  const _Header({required this.onFlip});

  final VoidCallback onFlip;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.sm, Space.sm, Space.sm, 0),
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                IconButton(
                  key: const Key('back'),
                  tooltip: 'Back',
                  iconSize: 24,
                  constraints: const BoxConstraints.tightFor(
                    width: 48,
                    height: 48,
                  ),
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                const Expanded(child: Center(child: AppLogo(size: 32))),
                IconButton(
                  key: const Key('flip-board'),
                  tooltip: 'Flip board',
                  iconSize: 24,
                  constraints: const BoxConstraints.tightFor(
                    width: 48,
                    height: 48,
                  ),
                  icon: const Icon(Icons.swap_vert),
                  onPressed: onFlip,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
