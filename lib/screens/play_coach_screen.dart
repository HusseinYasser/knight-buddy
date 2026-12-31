import 'dart:async';
import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_session.dart';
import '../engine/engine_scope.dart';
import '../play/coach_game_controller.dart';
import '../play/coach_level.dart';
import '../theme.dart';
import '../widgets/board_screen_text.dart';
import '../widgets/coach_avatar.dart';
import '../widgets/motion.dart';
import '../widgets/play_board.dart';
import '../widgets/step_arrows.dart';
import 'open_game.dart';
import 'play/play_buttons.dart';
import 'play/play_coach_says.dart';
import 'play/play_header.dart';

const _buttonHeight = 48.0;
const _headerHeight = 52.0;
const _stepsHeight = 48.0;

/// Room for the verdict and four lines of why.
const _saysHeight = 98.0;

/// A game against the coach: the coach speaks above the board, in a space
/// of fixed height, so the board never moves.
class PlayCoachScreen extends StatefulWidget {
  const PlayCoachScreen({
    super.key,
    required this.user,
    required this.level,
    this.pause = const Duration(milliseconds: 700),
    this.random,
  });

  final Side user;
  final CoachLevel level;
  final Duration pause;

  /// For tests.
  final math.Random? random;

  @override
  State<PlayCoachScreen> createState() => _PlayCoachScreenState();
}

class _PlayCoachScreenState extends State<PlayCoachScreen> {
  CoachGameController? _game;
  late final ChessboardController _board;
  late Side _user = widget.user;
  late CoachLevel _level = widget.level;
  String _shownFen = kInitialFEN;
  bool _shownMovable = false;
  bool _closed = false;

  /// How many moves are shown while looking back; null at the latest one.
  int? _back;

  /// The coach's level after the game, once it is over.
  CoachLevel? _newLevel;

  @override
  void initState() {
    super.initState();
    _board = ChessboardController(game: boardData(Chess.initial, player: null));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    CoachAvatar.precache(context);
    if (_game == null) _newGame();
  }

  void _newGame() {
    _game?.dispose();
    _closed = false;
    _back = null;
    _newLevel = null;
    _game = CoachGameController(
      user: _user,
      level: _level,
      startEngine: EngineScope.of(context),
      pause: widget.pause,
      random: widget.random,
    )..addListener(_onGame);
    _game!.start();
    _sync(animate: false);
  }

  @override
  void dispose() {
    _game?.dispose();
    _board.dispose();
    super.dispose();
  }

  void _sync({bool animate = true}) {
    final game = _game!;
    final n = _back ?? game.plies.length;
    final pos = game.positionAt(n);
    // Looking back only shows; moves are played from the latest position.
    final movable = _back == null && game.status == CoachGameStatus.yourMove;
    if (pos.fen == _shownFen && movable == _shownMovable && animate) return;
    _shownFen = pos.fen;
    _shownMovable = movable;
    _board.updatePosition(
      boardData(
        pos,
        last: n == 0 ? null : game.plies[n - 1].move,
        player: movable ? _user : null,
      ),
      animate: animate && !motionReduced(context),
      resetPremove: true,
    );
  }

  /// Shows the position after [n] moves.
  void _show(int n) {
    final all = _game!.plies.length;
    setState(() => _back = n >= all ? null : math.max(0, n));
    _sync();
  }

  void _takeBack() {
    _back = null;
    _game!.takeBack();
  }

  void _onGame() {
    if (!mounted) return;
    _sync();
    final game = _game!;
    if (game.isOver && !_closed) {
      _closed = true;
      _applyResult(game);
    }
    setState(() {});
  }

  void _applyResult(CoachGameController game) {
    HapticFeedback.mediumImpact();
    if (!game.counts) return;
    final next = _level.after(game.result!, helped: game.helped);
    _newLevel = next;
    final store = SessionScope.maybeOf(context)?.coachLevel;
    if (store != null && next != _level) unawaited(store.set(next));
  }

  void _onMove(Move move, {bool? viaDragAndDrop}) {
    if (_game!.play(move)) {
      HapticFeedback.lightImpact();
    } else {
      _sync(animate: false);
    }
  }

  Future<bool> _confirm(String title, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep playing'),
            ),
            TextButton(
              key: const Key('coach-confirm'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(yes),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _resign() async {
    final game = _game!;
    if (await _confirm('Resign this game?', 'Resign') &&
        mounted &&
        identical(game, _game)) {
      game.resign();
    }
  }

  Future<void> _leave() async {
    final navigator = Navigator.of(context);
    if (await _confirm('Leave this game? It will not be saved.', 'Leave') &&
        mounted) {
      navigator.pop();
    }
  }

  void _review() {
    final game = _game!.toGame();
    openGameViewer(context, game: game, pgn: game.toPgn(), orientation: _user);
  }

  void _again() => setState(() {
    _level = _newLevel ?? _level;
    _user = _user.opposite;
    _newGame();
  });

  @override
  Widget build(BuildContext context) {
    final game = _game!;
    final media = MediaQuery.of(context);
    final free = game.isOver || game.plies.isEmpty;
    return PopScope(
      canPop: free,
      onPopInvokedWithResult: (did, _) {
        if (!did) _leave();
      },
      child: BoardScreenText(
        child: Scaffold(
          body: SafeArea(
            bottom: false,
            child: LayoutBuilder(
              builder: (context, box) {
                final fixed =
                    _headerHeight +
                    _saysHeight +
                    Space.md +
                    _stepsHeight +
                    _buttonHeight +
                    Space.md +
                    Space.lg +
                    media.padding.bottom;
                final board = math
                    .min(box.maxWidth, box.maxHeight - fixed)
                    .clamp(160.0, box.maxWidth);
                // Room to spare goes above the coach first, until the board
                // sits in the middle of the whole screen.
                final spare = box.maxHeight - fixed - board;
                final middle =
                    (box.maxHeight - media.padding.top - board) / 2 -
                    _headerHeight -
                    _saysHeight -
                    Space.md;
                final gap = spare <= 0 ? 0.0 : middle.clamp(0.0, spare);
                final column = Column(
                  children: [
                    SizedBox(
                      height: _headerHeight,
                      child: PlayHeader(level: _level),
                    ),
                    SizedBox(height: gap),
                    Padding(
                      padding: const EdgeInsets.only(
                        left: Space.sm,
                        right: Space.lg,
                        bottom: Space.md,
                      ),
                      child: PlayCoachSays(
                        game: game,
                        shown: _back,
                        user: _user,
                        level: _level,
                        newLevel: _newLevel,
                        height: _saysHeight,
                      ),
                    ),
                    PlayBoard(
                      key: const Key('coach-board'),
                      size: board,
                      controller: _board,
                      orientation: _user,
                      onMove: _onMove,
                    ),
                    SizedBox(height: _stepsHeight, child: _steps(game)),
                    const Spacer(),
                    const SizedBox(height: Space.md),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        Space.lg,
                        0,
                        Space.lg,
                        Space.lg + media.padding.bottom,
                      ),
                      child: SizedBox(
                        height: _buttonHeight,
                        child: PlayButtons(
                          game: game,
                          height: _buttonHeight,
                          onReview: _review,
                          onAgain: _again,
                          onTakeBack: _takeBack,
                          onResign: _resign,
                        ),
                      ),
                    ),
                  ],
                );
                // Too low for all of it (a phone on its side): scroll, so the
                // buttons can still be reached.
                final needed = fixed + board;
                if (needed <= box.maxHeight) return column;
                return SingleChildScrollView(
                  child: SizedBox(height: needed, child: column),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// Steps through the moves played so far, without changing the game.
  Widget _steps(CoachGameController game) {
    final n = _back ?? game.plies.length;
    return StepArrows(
      name: 'coach',
      count: game.plies.length,
      shown: _back,
      label: n == 0
          ? 'Start'
          : '${(n + 1) ~/ 2}${n.isOdd ? '.' : '...'} ${game.plies[n - 1].san}',
      onShow: _show,
    );
  }
}
