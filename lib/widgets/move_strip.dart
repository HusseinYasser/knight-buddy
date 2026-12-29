import 'package:dartchess/dartchess.dart' show PieceKind, Side;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';

import '../analysis/move_review.dart';
import '../models/parsed_game.dart';
import '../theme.dart';
import 'move_badge.dart';
import 'piece_style.dart';
import '../look.dart';

/// One scrolling line of moves, written the way chess books and chess.com do:
/// one number per pair of moves ("14. Na3 Bxa3"), with a small piece icon
/// instead of the leading letter. Follows the current move and lets you tap
/// any move to jump to it.
class MoveStrip extends StatefulWidget {
  const MoveStrip({
    super.key,
    required this.game,
    required this.current,
    required this.reviews,
    required this.onTap,
    this.firstPly = 1,
    this.keyPrefix = 'move-',
    this.keyOffset = 0,
    this.leading,
    this.stripKey = const Key('move-strip'),
  });

  static const height = 30.0;

  /// The first ply shown (a side line shows only its own moves).
  final int firstPly;

  /// Each move's key is `keyPrefix` followed by its ply minus [keyOffset].
  final String keyPrefix;
  final int keyOffset;

  /// Shown before the moves, e.g. "From move 12".
  final Widget? leading;
  final Key stripKey;

  final ParsedGame game;

  /// 0 = start position, n = after ply n.
  final int current;

  /// `reviews[n]` is the verdict on ply n, once analyzed.
  final List<MoveReview?> reviews;
  final ValueChanged<int> onTap;

  @override
  State<MoveStrip> createState() => _MoveStripState();
}

class _MoveStripState extends State<MoveStrip> {
  final _keys = <int, GlobalKey>{};

  GlobalKey _keyFor(int ply) => _keys.putIfAbsent(ply, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _scrollToCurrent(animate: false);
  }

  @override
  void didUpdateWidget(MoveStrip old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current) _scrollToCurrent();
  }

  bool _isWhite(PlyInfo p) => widget.game.moverOf(p.ply) == Side.white;

  void _scrollToCurrent({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final atStart = widget.current < widget.firstPly;
      final ctx =
          _keys[atStart ? widget.firstPly : widget.current]?.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: atStart ? 0 : 0.5,
        duration: animate ? const Duration(milliseconds: 200) : Duration.zero,
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plies = widget.game.plies
        .where((p) => p.ply >= widget.firstPly)
        .toList();
    return SizedBox(
      key: widget.stripKey,
      height: MoveStrip.height,
      // Let a mouse drag the strip too (desktop development).
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context)
            .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: Space.md),
          child: Row(
            children: [
              ?widget.leading,
              for (final p in plies)
                Container(
                  key: _keyFor(p.ply),
                  margin: EdgeInsets.only(
                    right: _isWhite(p) ? Space.xs : Space.md,
                  ),
                  child: Row(
                    children: [
                      // One number for White's move and Black's reply; a
                      // line that starts with Black's move says "12...".
                      if (_isWhite(p) || p.ply == widget.firstPly)
                        Padding(
                          padding: const EdgeInsets.only(
                            left: 2,
                            right: 4,
                            bottom: 2,
                          ),
                          child: Text(
                            '${widget.game.moveNumberOf(p.ply)}'
                            '${_isWhite(p) ? '.' : '...'}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontSize: 12.5,
                              color: Palette.textMuted,
                              fontFeatures: tabularFigures,
                            ),
                          ),
                        ),
                      _MoveChip(
                        chipKey: Key(
                          '${widget.keyPrefix}${p.ply - widget.keyOffset}',
                        ),
                        ply: p,
                        isWhite: _isWhite(p),
                        review: widget.reviews[p.ply],
                        selected: p.ply == widget.current,
                        onTap: () => widget.onTap(p.ply),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One move: a piece icon, the rest of the notation and a small quality mark.
class _MoveChip extends StatelessWidget {
  const _MoveChip({
    required this.chipKey,
    required this.ply,
    required this.isWhite,
    required this.review,
    required this.selected,
    required this.onTap,
  });

  final Key chipKey;
  final PlyInfo ply;
  final bool isWhite;
  final MoveReview? review;
  final bool selected;
  final VoidCallback onTap;

  static final _roles = {
    'K': PieceKind.whiteKing,
    'Q': PieceKind.whiteQueen,
    'R': PieceKind.whiteRook,
    'B': PieceKind.whiteBishop,
    'N': PieceKind.whiteKnight,
  };

  /// White's icons are grey and Black's are ink, so the two sides can be told
  /// apart on the paper.
  static Color get _whiteTint => look.muted;
  static Color get _blackTint => look.text;
  static Color get _text => look.text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final san = ply.san;
    final letter = san.isEmpty ? '' : san[0];
    final kind = _roles[letter];
    final rest = kind == null ? san : san.substring(1);
    final mark = _stripMark(review?.mark);
    final style = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12.5,
      color: _text,
      fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
      letterSpacing: 0.1,
      height: 1.2,
    );

    return InkWell(
      key: chipKey,
      borderRadius: BorderRadius.circular(Radii.sm),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          // The current move: a tinted box with a thin underline.
          color: selected ? look.cardHigh : null,
          borderRadius: BorderRadius.circular(Radii.sm),
          border: Border(
            bottom: BorderSide(
              width: 1.5,
              color: selected ? look.accentBright : Colors.transparent,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (kind != null)
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: Image(
                  key: Key('figurine-$letter'),
                  image: pieceSetNotifier.value.assets[kind]!,
                  width: 16,
                  height: 16,
                  color: isWhite ? _whiteTint : _blackTint,
                  colorBlendMode: BlendMode.srcIn,
                ),
              ),
            Text(rest, style: style),
            if (mark != null)
              Padding(
                padding: const EdgeInsets.only(left: 3),
                child: MoveBadge(mark, size: 13),
              ),
          ],
        ),
      ),
    );
  }
}

/// What the strip marks: the best moves and the slips. Good and excellent moves
/// go unmarked here (the coach and the board show them), as do opening moves,
/// or nearly every move would carry a badge.
MoveMark? _stripMark(MoveMark? mark) => switch (mark) {
  MoveMark.good || MoveMark.excellent => null,
  _ => mark,
};
