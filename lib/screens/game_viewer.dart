import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../analysis/analysis_cache_scope.dart';
import '../analysis/explore_controller.dart';
import '../analysis/game_analysis_controller.dart';
import '../analysis/move_review.dart';
import '../data/app_session.dart';
import '../engine/engine_scope.dart';
import '../engine/engine_session.dart';
import '../engine/uci_engine.dart';
import '../learning/game_profile.dart';
import '../learning/game_takeaway.dart';
import '../models/captured_pieces.dart';
import '../models/chesscom_profile.dart';
import '../models/parsed_game.dart';
import '../widgets/board_badge.dart';
import '../widgets/captured_pieces_row.dart';
import '../widgets/coach_avatar.dart';
import '../widgets/eval_bar.dart';
import '../widgets/motion.dart';
import '../widgets/move_strip.dart';
import '../play/coach_game_controller.dart';
import '../puzzles/own_puzzle_builder.dart';
import '../puzzles/puzzle.dart';
import '../theme.dart';
import '../widgets/board_screen_text.dart';
import '../widgets/player_card.dart';
import '../widgets/review_navigator.dart';
import '../widgets/takeaway_sheet.dart';
import '../widgets/piece_style.dart';
import '../widgets/play_board.dart';
import 'puzzle_solver_screen.dart';
import 'review/explore_toolbar.dart';
import 'review/line_strip.dart';
import 'review/review_arrows.dart';
import 'review/review_coach.dart';
import 'review/review_header.dart';
import 'review/review_layout.dart';
import 'review/review_status.dart';
import 'review/review_toolbar.dart';
import 'review/review_words.dart';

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
    this.onMoved,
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

  /// Told the half-move on the board whenever it changes.
  final ValueChanged<int>? onMoved;

  @override
  State<GameViewer> createState() => _GameViewerState();
}

class _GameViewerState extends State<GameViewer> {
  /// 0 = start position, n = after ply n.
  late int _index = widget.initialIndex.clamp(0, widget.game.plies.length);

  late Side _orientation = widget.initialOrientation;

  /// The side the coach talks to and the review is about. Turning the board
  /// does not change who the user is: that is the connected account's side, or
  /// the side of a puzzle or of a game against the coach. In a game between
  /// other people it is whoever is at the bottom.
  Side get _you {
    if (widget.isPuzzle) return widget.initialOrientation;
    final name = _game.headers['Event'] == CoachGameController.coachEvent
        ? CoachGameController.userName
        : _session?.username;
    return userSideFor(_game, username: name) ?? _orientation;
  }

  GameAnalysisController? _analysis;
  AppSession? _session;
  bool _profileRecorded = false;

  /// Why this game is not counted in the profile, or null.
  String? _notRecorded;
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
  /// move is being discussed. Only the moves of [_you] unless
  /// [_bothSides].
  List<int> _flagged(GameAnalysisController analysis) => [
    for (final r in analysis.reviews)
      if (r != null &&
          (_bothSides || r.mover == _you) &&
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

  void _noteNotRecorded(String why) {
    if (mounted) setState(() => _notRecorded = why);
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
    widget.onMoved?.call(to);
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
    final pos = Chess.fromSetup(Setup.parseFen(_shownFen));
    final locked = pos.isGameOver || (_explore?.replyPending ?? false);
    return boardData(
      pos,
      last: _shownLastMove,
      player: locked ? null : pos.turn,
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

  @override
  Widget build(BuildContext context) {
    final analysis = _analysis!;
    return BoardScreenText(
      child: Scaffold(
        body: Column(
          children: [
            ReviewHeader(
              onFlip: () =>
                  setState(() => _orientation = _orientation.opposite),
            ),
            Expanded(
              // The toolbar looks after the bottom inset itself; only the sides
              // are kept clear here (a notch in landscape).
              child: SafeArea(
                top: false,
                bottom: false,
                child: ListenableBuilder(
                  // The move strip and the captured pieces follow the piece set.
                  listenable: Listenable.merge([analysis, pieceSetNotifier]),
                  builder: (context, _) => _content(analysis),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The parts of the screen, for the game or for the line being explored.
  Widget _content(GameAnalysisController analysis) {
    final ex = _explore;
    final captured = CapturedPieces.fromFen(_shownFen);
    final eval = ex != null ? ex.eval : analysis.evals[_index];
    final review = ex != null
        ? ex.review
        : (_index > 0 ? analysis.reviews[_index] : null);
    return ReviewLayout(
      moves: ex != null
          ? LineStrip(game: _game, controller: ex)
          : MoveStrip(
              game: _game,
              current: _index,
              reviews: analysis.reviews,
              onTap: _goTo,
            ),
      evalBar: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: EvalBar(
          score: eval?.score,
          orientation: _orientation,
          height: 8,
          slot: reviewEvalHeight,
        ),
      ),
      coach: (height) => ex != null
          ? ExploreCoach(controller: ex, you: _you, height: height)
          : ReviewCoach(
              height: height,
              game: _game,
              analysis: analysis,
              index: _index,
              you: _you,
              isPuzzle: widget.isPuzzle,
              note: _notRecorded,
            ),
      top: (height) => _player(
        _orientation.opposite,
        const Key('card-top'),
        captured,
        height,
      ),
      board: (size) => _boardAt(size, eval, review),
      bottom: (height) =>
          _player(_orientation, const Key('card-bottom'), captured, height),
      status: ex != null
          ? ExploreStatusLine(controller: ex)
          : AnalysisStatusLine(controller: analysis),
      toolbar: ex != null
          ? ExploreToolbar(
              controller: ex,
              replies: _replies,
              isPuzzle: widget.isPuzzle,
              onBackToGame: _backToGame,
              onToggleReplies: _toggleReplies,
            )
          : ReviewToolbar(
              analysis: analysis,
              filter: _filter,
              flagged: _flagged(analysis),
              index: _index,
              last: _game.plies.length,
              isPuzzle: widget.isPuzzle,
              onGoTo: _goTo,
              onOptions: () => _openOptions(analysis),
              onTakeaway: () => _openTakeaway(analysis),
            ),
    );
  }

  /// The board, with the verdict on the last move and the engine's arrows. The
  /// side to move can play on it: a move different from the game's starts a
  /// line from here.
  Widget _boardAt(double size, PositionEval? eval, MoveReview? review) {
    final ex = _explore;
    return PlayBoard(
      size: size,
      controller: _board,
      orientation: _orientation,
      onMove: _onBoardMove,
      animation: const Duration(milliseconds: 220),
      shapes: {
        if (ex?.gameOver == null) ...bestMoveArrow(eval),
        ...alternativeArrow(review),
      },
      around: (inner, board) => BoardWithBadge(
        size: inner,
        orientation: _orientation,
        mark: review?.mark,
        ply: ex != null
            ? (ex.cursor == 0 ? null : ex.line[ex.cursor - 1].ply)
            : (_index == 0 ? null : _game.plies[_index - 1]),
        child: board,
      ),
    );
  }

  /// One player's row. Its height is fixed, so it never moves the board.
  Widget _player(Side side, Key key, CapturedPieces captured, double height) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: SizedBox(
          height: height,
          child: Align(
            alignment: Alignment.centerLeft,
            child: PlayerCard(
              key: key,
              height: height,
              captured: CapturedPiecesRow(
                pieces: captured.capturedBy(side),
                pieceColor: side.opposite,
                advantage: captured.advantageOf(side),
              ),
              name: _nameOf(side),
              rating: side == Side.white
                  ? _game.whiteRating
                  : _game.blackRating,
              title:
                  _profiles[side]?.title ??
                  (side == Side.white ? _game.whiteTitle : _game.blackTitle),
              avatarUrl: _profiles[side]?.avatarUrl,
            ),
          ),
        ),
      );

  /// The coach's lesson from the game, for [_you].
  void _openTakeaway(GameAnalysisController analysis) {
    final side = _you;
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
        costliestLabel: costliest == null ? null : _game.labelOf(costliest.ply),
        costliestText: costliest == null
            ? null
            : captionFor(_game, analysis, ply: costliest.ply, you: side)?.text,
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
          engineSummary: engineSummary(analysis.evals[_index]),
          note: _notRecorded,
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
}
