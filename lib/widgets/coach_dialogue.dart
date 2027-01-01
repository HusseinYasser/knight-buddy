import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:material_ui/material_ui.dart';

import '../analysis/move_review.dart';
import '../coach/move_caption.dart';
import '../theme.dart';
import 'san_text.dart';
import 'coach_avatar.dart';
import 'move_badge.dart';
import 'move_quality_style.dart';
import '../look.dart';

/// The coach talking: the coach's face on the left and a speech bubble on the
/// right.
///
/// It always takes the same height, whatever is said, so the board never
/// moves. The bubble grows with the message inside that height, and a long
/// message gets slightly smaller letters. If it still does not fit, "More"
/// says so; tapping the bubble opens the full explanation.
class CoachDialogue extends StatelessWidget {
  const CoachDialogue({
    super.key,
    required this.moveLabel,
    required this.hint,
    required this.review,
    required this.bestSan,
    required this.caption,
    this.yourMove = true,
    this.mover = Side.white,
    this.height,
  });

  /// The least height: room for the headline and two lines.
  static double minHeightFor(BuildContext context) =>
      (_avatar + (_title + 2 * 12 * 1.3) * math.max(0, _scaleOf(context) - 1))
          .roundToDouble();

  /// The height in which every message fits on a phone: room for the headline
  /// and four lines of small letters.
  static double fullHeightFor(BuildContext context) {
    final scale = _scaleOf(context);
    return _aroundBody(scale) + 4 * _lineHeight(_small, _tight, scale);
  }

  /// What the bubble needs besides the message: its edges and the headline.
  static double _aroundBody(double scale) =>
      2 * _edge + 1 + (_title * scale).ceilToDouble();

  /// A line of text takes whole pixels.
  static double _lineHeight(double size, double line, double scale) =>
      (size * line * scale).ceilToDouble();

  static double _scaleOf(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(12) / 12;

  static const _avatar = 58.0;

  /// The headline's line.
  static const _title = 13 * 1.2;

  /// The smallest letters at the normal text size, and how close their lines
  /// are.
  static const _small = 11.0;
  static const _tight = 1.2;

  /// Between the bubble's edge and the text.
  static const _edge = 2.0;

  /// The height to stay in, whatever is said; [fullHeightFor] when null.
  final double? height;

  static Color get bubbleColor => look.bubble;
  static Color get ink => look.bubbleInk;
  static Color get mutedInk => look.bubbleInk.withValues(alpha: 0.72);

  /// "14... Bxa3", or "Start position".
  final String moveLabel;

  /// Shown at the start position, when there is no move to talk about.
  final String hint;

  /// The verdict on the move on the board (null at the start, or while the
  /// engine is still working).
  final MoveReview? review;

  /// The engine's preferred move in SAN, when it differs from the one played.
  final String? bestSan;
  final MoveCaption? caption;

  /// False when the move on the board was the opponent's, so the coach keeps a
  /// calm face instead of reacting to it.
  final bool yourMove;

  /// The side that played the move on the board: its pieces are the icons
  /// shown for the moves in the messages.
  final Side mover;

  CoachMood get _mood => coachMoodFor(
    review?.quality,
    isMiss: review?.isMiss ?? false,
    isSpecial: review?.special != null,
    yourMove: yourMove,
  );

  static String _pct(double v) => '${(v * 100).round()}%';

  /// "Bxa3: Best move", "Nh6: Mistake" (the badge beside it has the symbol).
  String? get _headline {
    final r = review;
    // An opening move gets no label in the bubble: the move alone.
    final mark = r?.mark;
    if (r == null || mark == null) return null;
    return '${r.playedSan}: ${mark.label}';
  }

  /// The engine's side of the story, for the full explanation.
  String? get _detail {
    final r = review;
    if (r == null) return null;
    if (r.quality == MoveQuality.book) {
      return 'A standard opening move: many first moves are equally good. '
          'Winning chances ${_pct(r.playedWinChance)}';
    }
    if (r.special case final s? when s.mark == MoveMark.great) {
      return '${_topChoice(r)} Winning chances ${_pct(r.playedWinChance)}; '
          'the next best move leaves ${_pct(s.otherWinChance)}.';
    }
    if (r.quality == MoveQuality.best) {
      return '${_topChoice(r)} Winning chances ${_pct(r.playedWinChance)}';
    }
    if (r.isGoodMove) {
      return '${bestSan != null ? 'The engine slightly preferred $bestSan, but this is fine. ' : ''}'
          'Winning chances ${_pct(r.playedWinChance)}';
    }
    return '${bestSan != null ? 'Best was $bestSan. ' : ''}'
        'Winning chances ${_pct(r.bestWinChance)} → ${_pct(r.playedWinChance)} '
        '(−${_pct(r.winLoss)})';
  }

  /// The one line under the headline: what the move does, else the engine's
  /// short answer.
  String get _body {
    if (caption != null) return caption!.text;
    final r = review;
    if (r == null) return hint;
    if (r.quality == MoveQuality.book) return 'Standard opening play.';
    if (r.quality == MoveQuality.best) return _topChoice(r);
    if (r.isGoodMove) {
      return bestSan == null
          ? 'Nearly as good as the best move.'
          : 'The engine slightly preferred $bestSan.';
    }
    return bestSan == null ? 'There was a better move.' : 'Best was $bestSan.';
  }

  /// A best move is the engine's own, or another that loses nothing.
  String _topChoice(MoveReview r) => bestSan == null
      ? "The engine's top choice."
      : "Just as good as the engine's choice, $bestSan.";

  /// The largest letters with which the message fits in [height], and in how
  /// many lines. With larger text on the phone the letters may shrink more:
  /// they stay larger than normal.
  ({double size, double line, int? lines, bool cut}) _fit(
    TextStyle style,
    TextScaler scaler, {
    required double width,
    required double height,
  }) {
    final scale = scaler.scale(12) / 12;
    final smallest = scale > 1.15 ? _small - 1 : _small;
    var room = 1;
    for (final (size, line) in [
      (12.0, 1.3),
      (11.5, 1.25),
      (_small, _tight),
      if (smallest < _small) (smallest, _tight),
    ]) {
      room = math.max(1, height ~/ _lineHeight(size, line, scale));
      final needed = SanText.heightOf(
        _body,
        style: style.copyWith(fontSize: size, height: line),
        scaler: scaler,
        maxWidth: width,
      );
      if (needed <= height) {
        return (size: size, line: line, lines: null, cut: false);
      }
    }
    return (size: smallest, line: _tight, lines: room, cut: true);
  }

  bool get _hasMore => review != null || caption != null;

  void _openDetails(BuildContext context) {
    final theme = Theme.of(context);
    final r = review!;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.xs,
            Space.lg,
            Space.lg,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CoachAvatar(mood: _mood, size: 64),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (r.mark case final mark?)
                          Padding(
                            padding: const EdgeInsets.only(right: Space.sm),
                            child: MoveBadge(mark, size: 22),
                          ),
                        Expanded(
                          child: SanText(
                            '$moveLabel  ·  ${_headline ?? bookLabel}',
                            mover: mover,
                            textKey: const Key('sheet-title'),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (caption != null) ...[
                      const SizedBox(height: Space.sm),
                      SanText(
                        caption!.text,
                        mover: mover,
                        textKey: const Key('sheet-caption'),
                      ),
                    ],
                    const SizedBox(height: Space.sm),
                    SanText(
                      _detail!,
                      mover: mover,
                      textKey: const Key('review-detail'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (r.isMiss) ...[
                      const SizedBox(height: Space.sm),
                      Text(
                        'Missed chance: a stronger move was available',
                        key: const Key('review-miss'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: MoveMark.miss.textColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = review;
    final headline = _headline;
    final scale = _scaleOf(context);
    final slot = height ?? fullHeightFor(context);
    final bodyStyle = DefaultTextStyle.of(context).style
        .merge(theme.textTheme.bodyMedium?.copyWith(color: ink));

    Widget bubbleContent(
      ({double size, double line, int? lines, bool cut}) fit,
    ) => Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (r?.mark case final mark?)
              Padding(
                padding: const EdgeInsets.only(right: Space.sm - 2),
                child: MoveBadge(mark, size: 15, key: const Key('coach-badge')),
              ),
            Expanded(
              child: SanText(
                headline ?? moveLabel,
                mover: mover,
                textKey: headline == null
                    ? const Key('current-move')
                    : const Key('review-title'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: ink,
                  fontSize: 13,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (headline != null)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 96),
                child: SanText(
                  moveLabel,
                  mover: mover,
                  textKey: const Key('current-move'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: mutedInk,
                    fontSize: Type.caption,
                    fontFeatures: tabularFigures,
                  ),
                ),
              ),
            if (fit.cut && r != null)
              Padding(
                padding: const EdgeInsets.only(left: Space.sm),
                child: Text(
                  'More',
                  key: const Key('coach-more'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: look.info,
                    fontSize: Type.caption,
                    fontWeight: FontWeight.w800,
                    decoration: TextDecoration.underline,
                    decorationColor: look.info,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 1),
        SanText(
          _body,
          mover: mover,
          textKey: caption != null
              ? const Key('move-caption')
              : (r == null ? const Key('coach-hint') : null),
          maxLines: fit.lines,
          overflow: fit.cut ? TextOverflow.ellipsis : null,
          style: bodyStyle.copyWith(fontSize: fit.size, height: fit.line),
        ),
      ],
    );

    final bubble = CustomPaint(
      painter: CoachBubblePainter(color: bubbleColor),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          CoachBubblePainter.tailWidth + Space.md,
          _edge,
          Space.md,
          _edge,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) => bubbleContent(
            _fit(
              bodyStyle,
              MediaQuery.textScalerOf(context),
              width: constraints.maxWidth,
              height: slot - _aroundBody(scale),
            ),
          ),
        ),
      ),
    );

    return SizedBox(
      key: const Key('coach-card'),
      height: slot,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            CoachFigure(mood: _mood, size: _avatar),
            const SizedBox(width: 0),
            Expanded(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  key: const Key('coach-bubble'),
                  customBorder: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      CoachBubblePainter.radius,
                    ),
                  ),
                  onTap: _hasMore && r != null
                      ? () => _openDetails(context)
                      : null,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: math.min(slot, minHeightFor(context)),
                    ),
                    child: bubble,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A soft, generously rounded speech bubble with a curved tail on the left
/// that points at the coach, and a faint shadow.
class CoachBubblePainter extends CustomPainter {
  const CoachBubblePainter({required this.color});

  final Color color;

  static const radius = 18.0;
  static const tailWidth = 8.0;

  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(tailWidth, 0, size.width - tailWidth, size.height),
      const Radius.circular(radius),
    );
    final cy = size.height / 2;
    // A little curved beak, a touch below the middle where the coach's face
    // is.
    final tail = Path()
      ..moveTo(tailWidth + 1, cy - 7)
      ..cubicTo(tailWidth - 3, cy - 5, 1, cy - 1, 0, cy + 3)
      ..cubicTo(3, cy + 5, tailWidth - 2, cy + 7, tailWidth + 1, cy + 8)
      ..close();
    final path = Path.combine(
      PathOperation.union,
      Path()..addRRect(body),
      tail,
    );
    canvas.drawShadow(path, const Color(0x66000000), 3, false);
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..color = look.bubbleLine
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
  }

  @override
  bool shouldRepaint(CoachBubblePainter old) => old.color != color;
}
