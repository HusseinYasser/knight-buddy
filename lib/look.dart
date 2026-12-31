import 'package:material_ui/material_ui.dart';

/// The app's look: a comic book. Thick ink outlines, hard shadows, loud
/// colours on cream paper. Every colour, shape and font size is set here.
class Look {
  const Look({
    required this.page,
    required this.card,
    required this.cardHigh,
    required this.bar,
    required this.line,
    required this.text,
    required this.muted,
    required this.disabled,
    required this.accent,
    required this.accentDeep,
    required this.accentLight,
    required this.accentBright,
    required this.onAccent,
    required this.win,
    required this.loss,
    required this.draw,
    required this.caution,
    required this.cautionText,
    required this.info,
    required this.boardLight,
    required this.boardDark,
    required this.lastMove,
    required this.boardFrame,
    required this.cardShape,
    required this.buttonShape,
    required this.bubble,
    required this.bubbleInk,
    required this.bubbleLine,
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusCard,
    required this.tiles,
  });

  final Color page, card, cardHigh, bar, line, text, muted, disabled;
  final Color accent, accentDeep, accentLight, accentBright, onAccent;

  /// What colours mean: green is good, yellow a mistake, red bad; blue is a
  /// plain number. The red [accent] is for buttons, never for a verdict.
  final Color win, loss, draw, caution, info;

  /// [caution] for small words, which need a darker shade.
  final Color cautionText;
  final Color boardLight, boardDark, lastMove;

  /// A line around the board, so its squares stand out from the page.
  final BorderSide boardFrame;
  final LookShape cardShape, buttonShape;
  final Color bubble, bubbleInk, bubbleLine;
  final double radiusSm, radiusMd, radiusCard;

  /// Colours for tiles that come in a row (the ratings).
  final List<Color> tiles;

  /// For reading.
  static const bodyFont = 'Nunito';

  /// For titles and big numbers. The letters have no digits of their own;
  /// those come from the fallback.
  static const headFont = 'Comic Letters';
  static const headFallback = ['Comic Digits'];

  /// The title letters are small for their size.
  static const headScale = 1.22;
}

const _ink = Color(0xFF17130F);

const look = Look(
  page: Color(0xFFFFF3D1),
  card: Color(0xFFFFFFFF),
  cardHigh: Color(0xFFFFEBB0),
  bar: Color(0xFFFFFFFF),
  line: _ink,
  text: _ink,
  muted: Color(0xFF544B3F),
  disabled: Color(0xFFA79E90),
  accent: Color(0xFFD92F4B),
  accentDeep: Color(0xFFA81C36),
  accentLight: Color(0xFFFF6B7E),
  accentBright: Color(0xFFC5203C),
  onAccent: Color(0xFFFFFFFF),
  win: Color(0xFF11804A),
  loss: Color(0xFFC5203C),
  draw: Color(0xFF6B6357),
  caution: Color(0xFFB87A00),
  cautionText: Color(0xFF8C5D00),
  info: Color(0xFF1F62D8),
  boardLight: Color(0xFFFFFFFF),
  boardDark: Color(0xFF5A9BEF),
  lastMove: Color(0xB3FFD23F),
  boardFrame: BorderSide(color: _ink, width: 3),
  radiusSm: 4,
  radiusMd: 8,
  radiusCard: 10,
  cardShape: LookShape(
    radius: BorderRadius.all(Radius.circular(10)),
    side: BorderSide(color: _ink, width: 2.5),
    shadow: _ink,
    shadowOffset: Offset(4, 4),
  ),
  buttonShape: LookShape(
    radius: BorderRadius.all(Radius.circular(8)),
    side: BorderSide(color: _ink, width: 2.5),
    shadow: _ink,
    shadowOffset: Offset(3, 3),
  ),
  bubble: Color(0xFFFFFFFF),
  bubbleInk: _ink,
  bubbleLine: _ink,
  tiles: [Color(0xFF9BE28A), Color(0xFF7FD1FF), Color(0xFFFF9DB0)],
);

/// The outline of cards and buttons: a rounded box with an ink line and a hard
/// shadow.
class LookShape extends OutlinedBorder {
  const LookShape({
    super.side,
    required this.radius,
    this.shadow,
    this.shadowOffset = Offset.zero,
  });

  final BorderRadius radius;
  final Color? shadow;
  final Offset shadowOffset;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  RRect _r(Rect rect) => radius.toRRect(rect).scaleRadii();

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_r(rect));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect);

  /// Shadow outlines by size: working one out is slow, and cards keep their
  /// size from frame to frame.
  static final _shadows = <(Size, BorderRadius, Offset), Path>{};

  /// The part of the shadow that shows beside a box of [size].
  Path _shadowFor(Size size) {
    if (_shadows.length > 100) _shadows.clear();
    return _shadows.putIfAbsent((size, radius, shadowOffset), () {
      final outer = getOuterPath(Offset.zero & size);
      return Path.combine(
        PathOperation.difference,
        outer.shift(shadowOffset),
        outer,
      );
    });
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (shadow != null) {
      canvas
        ..save()
        ..translate(rect.left, rect.top)
        ..drawPath(_shadowFor(rect.size), Paint()..color = shadow!)
        ..restore();
    }
    if (side.style != BorderStyle.none && side.width > 0) {
      canvas.drawRRect(_r(rect).deflate(side.width / 2), side.toPaint());
    }
  }

  /// [flat] drops the shadow.
  @override
  LookShape copyWith({BorderSide? side, BorderRadius? radius, bool? flat}) =>
      LookShape(
        side: side == null || side == BorderSide.none ? this.side : side,
        radius: radius ?? this.radius,
        shadow: flat ?? false ? null : shadow,
        shadowOffset: shadowOffset,
      );

  @override
  ShapeBorder scale(double t) => this;

  @override
  bool operator ==(Object other) =>
      other is LookShape &&
      other.side == side &&
      other.radius == radius &&
      other.shadow == shadow &&
      other.shadowOffset == shadowOffset;

  @override
  int get hashCode => Object.hash(side, radius, shadow, shadowOffset);
}
