import 'dart:async';
import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../analysis/move_review.dart' show MoveMark;
import '../data/app_session.dart';
import '../engine/engine_scope.dart';
import '../play/coach_game_controller.dart';
import '../play/coach_level.dart';
import '../theme.dart';
import '../widgets/board_screen_text.dart';
import '../widgets/board_theme.dart';
import '../widgets/coach_avatar.dart';
import '../widgets/coach_says.dart';
import '../widgets/motion.dart';
import '../widgets/piece_style.dart';
import 'open_game.dart';
import '../look.dart';
import '../widgets/board_frame.dart';

const _buttonHeight = 48.0;
const _stepsHeight = 48.0;

/// Room for the verdict and four lines of why.
const _saysHeight = 98.0;

ButtonStyle get coachFilledButton => FilledButton.styleFrom(
  backgroundColor: Brand.green,
  foregroundColor: Brand.onGreen,
  minimumSize: const Size.fromHeight(_buttonHeight),
  shape: look.buttonShape,
  textStyle: TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w700,
  ),
);

ButtonStyle get _outlined => OutlinedButton.styleFrom(
  foregroundColor: Palette.text,
  minimumSize: const Size.fromHeight(_buttonHeight),
  side: BorderSide(color: look.line),
  shape: look.buttonShape,
  textStyle: TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
  ),
);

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
    _board = ChessboardController(game: _data(Chess.initial, null, false));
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

  GameData _data(Position pos, Move? last, bool movable) => GameData(
    fen: pos.fen,
    playerSide: !movable
        ? PlayerSide.none
        : (_user == Side.white ? PlayerSide.white : PlayerSide.black),
    sideToMove: pos.turn,
    validMoves: makeLegalMoves(pos),
    lastMove: last,
    kingSquareInCheck: pos.isCheck ? pos.board.kingOf(pos.turn) : null,
  );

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
      _data(pos, n == 0 ? null : game.plies[n - 1].move, movable),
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
    final theme = Theme.of(context);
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
                const header = 52.0;
                final fixed =
                    header +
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
                    header -
                    _saysHeight -
                    Space.md;
                final gap = spare <= 0 ? 0.0 : middle.clamp(0.0, spare);
                final column = Column(
                  children: [
                    SizedBox(height: header, child: _header(theme)),
                    SizedBox(height: gap),
                    Padding(
                      padding: const EdgeInsets.only(
                        left: Space.sm,
                        right: Space.lg,
                        bottom: Space.md,
                      ),
                      child: _says(game),
                    ),
                    ListenableBuilder(
                      listenable: pieceSetNotifier,
                      builder: (context, _) => SizedBox(
                        key: const Key('coach-board'),
                        width: board,
                        height: board,
                        child: BoardFrame(
                          size: board,
                          builder: (inner) => Chessboard(
                            size: inner,
                            controller: _board,
                            orientation: _user,
                            onMove: _onMove,
                            settings: ChessboardSettings(
                              colorScheme: knightBuddyBoard,
                              pieceAssets: pieceSetNotifier.value.assets,
                              enableCoordinates: true,
                              enablePremoves: false,
                              animationDuration: motionReduced(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 250),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: _stepsHeight, child: _steps(theme, game)),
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
                        child: _buttons(game),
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

  Widget _says(CoachGameController game) {
    final n = _back;
    final live = n == null;
    // The result has the last word, but looking back still tells the rest.
    final remark = live ? (game.isOver ? null : game.remark) : game.remarkAt(n);
    return CoachSays(
      boxHeight: _saysHeight,
      maxLines: 5,
      title: remark?.title,
      text:
          remark?.text ??
          (live ? _statusLine(game) : 'Nothing to add about this move.'),
      mover: _user,
      mood: live && game.isOver
          ? (game.result == CoachResult.win
                ? CoachMood.celebrating
                : CoachMood.normal)
          : switch (remark?.mark) {
              MoveMark.brilliant ||
              MoveMark.great ||
              MoveMark.best => CoachMood.celebrating,
              MoveMark.inaccuracy => CoachMood.thinking,
              MoveMark.mistake ||
              MoveMark.miss ||
              MoveMark.blunder => CoachMood.worried,
              _ => CoachMood.normal,
            },
    );
  }

  /// Steps through the moves played so far, without changing the game.
  Widget _steps(ThemeData theme, CoachGameController game) {
    final all = game.plies.length;
    final n = _back ?? all;
    Widget step(String key, String tip, IconData icon, int to, bool on) =>
        IconButton(
          key: Key(key),
          tooltip: tip,
          onPressed: on ? () => _show(to) : null,
          icon: Icon(icon),
        );
    final label = n == 0
        ? 'Start'
        : '${(n + 1) ~/ 2}${n.isOdd ? '.' : '...'} ${game.plies[n - 1].san}';
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        step('coach-first', 'Start', Icons.first_page_rounded, 0, n > 0),
        step('coach-prev', 'Back', Icons.chevron_left_rounded, n - 1, n > 0),
        SizedBox(
          width: 104,
          child: Text(
            label,
            key: const Key('coach-step'),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: _back == null ? Palette.textMuted : Palette.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        step(
          'coach-next',
          'Forward',
          Icons.chevron_right_rounded,
          n + 1,
          n < all,
        ),
        step(
          'coach-last',
          'Latest move',
          Icons.last_page_rounded,
          all,
          n < all,
        ),
      ],
    );
  }

  String _statusLine(CoachGameController game) => switch (game.status) {
    CoachGameStatus.yourMove => 'Your move.',
    CoachGameStatus.coachThinking => 'Let me think...',
    CoachGameStatus.engineFailed => 'The chess engine stopped working.',
    CoachGameStatus.over => '${game.ending}${_levelText()}',
  };

  String _levelText() {
    final next = _newLevel;
    if (next == null || next == _level) return '';
    return ' Coach level now ${next.value}';
  }

  Widget _header(ThemeData theme) => Row(
    children: [
      IconButton(
        key: const Key('coach-close'),
        tooltip: 'Close',
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(Icons.close_rounded),
      ),
      Expanded(
        child: Text(
          'Coach · about ${_level.value}',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const SizedBox(width: 48),
    ],
  );

  Widget _buttons(CoachGameController game) {
    final Widget left;
    final Widget right;
    if (game.isOver) {
      left = OutlinedButton(
        key: const Key('coach-review'),
        onPressed: game.plies.isEmpty ? null : _review,
        style: _outlined,
        child: const Text('Review game'),
      );
      right = FilledButton(
        key: const Key('coach-again'),
        onPressed: _again,
        style: coachFilledButton,
        child: const Text('Play again'),
      );
    } else {
      left = OutlinedButton.icon(
        key: const Key('coach-take-back'),
        onPressed: game.canTakeBack ? _takeBack : null,
        icon: const Icon(Icons.undo_rounded, size: 20),
        label: const Text('Take back'),
        style: _outlined,
      );
      right = game.status == CoachGameStatus.engineFailed
          ? FilledButton(
              key: const Key('coach-retry'),
              onPressed: game.retry,
              style: coachFilledButton,
              child: const Text('Try again'),
            )
          : OutlinedButton.icon(
              key: const Key('coach-resign'),
              onPressed: _resign,
              icon: const Icon(Icons.flag_outlined, size: 20),
              label: const Text('Resign'),
              style: _outlined,
            );
    }
    return Row(
      children: [
        Expanded(child: left),
        const SizedBox(width: Space.md),
        Expanded(child: right),
      ],
    );
  }
}
