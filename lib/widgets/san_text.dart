import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import 'piece_style.dart';

/// One piece of a coach message: plain words, or a move written in SAN.
@immutable
class SanToken {
  const SanToken.text(this.text)
    : piece = null,
      rest = '',
      promotion = null,
      isMove = false;

  /// A move with a piece letter, such as `Nbd7` or `Qxf7+`: the icon stands
  /// for [piece] and [rest] is the notation after the letter (`bd7`, `xf7+`).
  const SanToken.piece(this.text, String this.piece, this.rest)
    : promotion = null,
      isMove = true;

  /// A promotion such as `e8=Q+`: [text] is the part before the piece letter
  /// (`e8=`), [promotion] the letter and [rest] what follows it (`+`).
  const SanToken.promotion(this.text, String this.promotion, this.rest)
    : piece = null,
      isMove = true;

  /// A move without an icon: a pawn move (`e4`, `exd5`) or castling.
  const SanToken.plainMove(this.text)
    : piece = null,
      rest = '',
      promotion = null,
      isMove = true;

  final String text;
  final String? piece;
  final String rest;
  final String? promotion;

  /// True for every kind of move (they tell the two sides apart in a line).
  final bool isMove;

  bool get hasIcon => piece != null || promotion != null;

  @override
  bool operator ==(Object other) =>
      other is SanToken &&
      other.text == text &&
      other.piece == piece &&
      other.rest == rest &&
      other.promotion == promotion &&
      other.isMove == isMove;

  @override
  int get hashCode => Object.hash(text, piece, rest, promotion, isMove);

  @override
  String toString() => piece != null
      ? 'piece($piece|$rest)'
      : promotion != null
      ? 'promotion($text|$promotion|$rest)'
      : isMove
      ? 'move($text)'
      : 'text($text)';
}

// A move with a piece letter. Strict on purpose: a destination square is
// required, so words such as "Be", "Bad", "Nobody" or "Qualify" never match.
// The look-around keeps it from starting or ending inside a longer word.
final _pieceMove = RegExp(
  r'(?<![A-Za-z0-9])([KQRBN])([a-h]?[1-8]?)(x?)([a-h][1-8])(=[QRBN])?([+#]?)(?![A-Za-z0-9])',
);

// A promotion such as e8=Q or exd8=N+.
final _promotion = RegExp(
  r'(?<![A-Za-z0-9])((?:[a-h]x)?[a-h][18]=)([QRBN])([+#]?)(?![A-Za-z0-9])',
);

// Pawn moves and castling, only looked for when a whole line of moves is
// shown, to know whose turn each move is.
final _plainMove = RegExp(
  r'(?<![A-Za-z0-9])(O-O-O|O-O|(?:[a-h]x)?[a-h][1-8][+#]?)(?![A-Za-z0-9])',
);

/// Cuts [text] into plain words and moves.
///
/// With [alsoPlainMoves] pawn moves and castling become tokens too (without an
/// icon), which [SanText.alternating] needs to count the moves of a line.
List<SanToken> tokenizeSan(String text, {bool alsoPlainMoves = false}) {
  final found = <({int start, int end, SanToken token})>[];
  for (final m in _pieceMove.allMatches(text)) {
    final rest = '${m[2]}${m[3]}${m[4]}${m[5] ?? ''}${m[6] ?? ''}';
    found.add((
      start: m.start,
      end: m.end,
      token: SanToken.piece(m[0]!, m[1]!, rest),
    ));
  }
  for (final m in _promotion.allMatches(text)) {
    found.add((
      start: m.start,
      end: m.end,
      token: SanToken.promotion(m[1]!, m[2]!, m[3] ?? ''),
    ));
  }
  if (alsoPlainMoves) {
    for (final m in _plainMove.allMatches(text)) {
      found.add((start: m.start, end: m.end, token: SanToken.plainMove(m[0]!)));
    }
  }
  // Earliest first; at the same place the longer match (a promotion, not just
  // its square) wins.
  found.sort((a, b) {
    final byStart = a.start.compareTo(b.start);
    return byStart != 0 ? byStart : b.end.compareTo(a.end);
  });

  final out = <SanToken>[];
  var at = 0;
  for (final f in found) {
    if (f.start < at) continue; // overlaps one already taken
    if (f.start > at) out.add(SanToken.text(text.substring(at, f.start)));
    out.add(f.token);
    at = f.end;
  }
  if (at < text.length) out.add(SanToken.text(text.substring(at)));
  return out;
}

// Where the coach's sentences name the answer to a move: "After h3, Nxe4 wins",
// "This allows Nxe4", "This lets you play Nxe4", or the coach's own next move
// in a game against it: "Now I can play Nxe4".
final _answer = RegExp(
  r'(?:\bAfter \S+, |\ballows |\blets (?:\S+ ){1,2}play |\bI can play )(?=[KQRBNa-h])',
);

// What belongs to the word before it.
final _closing = RegExp(r'[.,:;!?)]+');

/// Whether [text] has a move that gets a piece icon.
bool hasSanIcons(String text) => tokenizeSan(text).any((t) => t.hasIcon);

/// Coach text in which every move that names a piece (`Nd3`, `Bxe5`, `Qh5+`,
/// `Kf1`, and the piece in `e8=Q`) shows the piece as an icon instead of the
/// letter: [knight icon]d3. Pawn moves and castling stay plain text.
///
/// [mover] is the side whose pieces the icons show (white when unknown), but
/// for a move the sentence names as the answer ("After h3, Nxe4 wins ..."). Use
/// [SanText.alternating] for a line that has both sides' moves in turn.
///
/// With no move in [text] this is exactly a [Text], so it can be dropped in
/// anywhere a Text was.
class SanText extends StatelessWidget {
  const SanText(
    this.text, {
    super.key,
    this.textKey,
    this.mover = Side.white,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  }) : alternate = false;

  /// For a line of moves in turn ("1. e4 e5 2. Nf3"): the first move is
  /// [mover]'s and the sides swap after every move.
  const SanText.alternating(
    this.text, {
    super.key,
    this.textKey,
    this.mover = Side.white,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  }) : alternate = true;

  final String text;

  /// The key of the [Text] that is built, so it can be found like any Text.
  final Key? textKey;

  final Side mover;
  final bool alternate;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  static PieceKind kindOf(String letter, Side side) {
    final white = side == Side.white;
    return switch (letter) {
      'K' => white ? PieceKind.whiteKing : PieceKind.blackKing,
      'Q' => white ? PieceKind.whiteQueen : PieceKind.blackQueen,
      'R' => white ? PieceKind.whiteRook : PieceKind.blackRook,
      'B' => white ? PieceKind.whiteBishop : PieceKind.blackBishop,
      _ => white ? PieceKind.whiteKnight : PieceKind.blackKnight,
    };
  }

  /// How wide the icon of a piece is, next to text of [fontSize].
  static double _iconSize(double fontSize) => fontSize * 1.25;

  /// How tall [text] is at [maxWidth], its icons included. [style] is
  /// the complete style, with the font.
  static double heightOf(
    String text, {
    required TextStyle style,
    required TextScaler scaler,
    required double maxWidth,
  }) {
    double widthOf(String part) {
      final painter = TextPainter(
        text: TextSpan(text: part, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    final fontSize = style.fontSize ?? 14;
    // An icon is enlarged with the text round it.
    final scale = scaler.scale(fontSize) / fontSize;
    final spans = <InlineSpan>[];
    final icons = <PlaceholderDimensions>[];
    final tokens = tokenizeSan(text);
    var closing = '';
    for (final (i, t) in tokens.indexed) {
      if (!t.hasIcon) {
        spans.add(TextSpan(text: t.text.substring(closing.length)));
        closing = '';
        continue;
      }
      // The full stop after a move stays on its line, as in [build].
      final next = tokens.elementAtOrNull(i + 1);
      closing = next == null || next.isMove
          ? ''
          : _closing.matchAsPrefix(next.text)?[0] ?? '';
      final words = t.piece != null
          ? 1 + widthOf(t.rest)
          : widthOf(t.text) + (t.rest.isEmpty ? 0 : widthOf(t.rest));
      spans.add(
        const WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: SizedBox.shrink(),
        ),
      );
      icons.add(
        PlaceholderDimensions(
          size: Size(
            (_iconSize(fontSize) + words + widthOf(closing)) * scale,
            fontSize * scale,
          ),
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          baselineOffset: fontSize * scale * 0.95,
        ),
      );
    }
    final painter = TextPainter(
      text: TextSpan(style: style, children: spans),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    );
    if (icons.isNotEmpty) painter.setPlaceholderDimensions(icons);
    painter.layout(maxWidth: maxWidth);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = tokenizeSan(text, alsoPlainMoves: alternate);
    if (!tokens.any((t) => t.hasIcon)) {
      return Text(
        text,
        key: textKey,
        style: style,
        maxLines: maxLines,
        overflow: overflow,
        textAlign: textAlign,
      );
    }
    // A WidgetSpan does not inherit the text style: give it the same one.
    final base = DefaultTextStyle.of(context).style.merge(style);
    final fontSize = base.fontSize ?? 14;
    final size = _iconSize(fontSize);
    // In the layout an icon is only as tall as a capital letter, so it does
    // not stretch the line: the picture overflows that box upwards.
    final slot = fontSize * 0.95;

    // The piece pictures leave a little room under the feet: lower them so
    // the pieces stand on the text's baseline.
    Widget icon(String letter, Side side) => Baseline(
      baseline: slot,
      baselineType: TextBaseline.alphabetic,
      child: SizedBox(
        width: size,
        height: slot,
        child: OverflowBox(
          alignment: Alignment.bottomCenter,
          minHeight: size,
          maxHeight: size,
          minWidth: size,
          maxWidth: size,
          child: ValueListenableBuilder(
            valueListenable: pieceSetNotifier,
            builder: (_, set, _) {
              final image = set.assets[kindOf(letter, side)]!;
              final piece = Image(
                key: Key('san-icon-$letter'),
                image: image,
                width: size,
                height: size,
              );
              return Transform.translate(
                offset: Offset(0, size * 0.13),
                child: side == Side.white
                    ? SizedBox(
                        width: size,
                        height: size,
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.center,
                          children: [
                            // A plain copy a little larger, behind: the outline.
                            Transform.scale(
                              scale: 1.16,
                              child: Image(
                                image: image,
                                width: size,
                                height: size,
                                color: const Color(0xFF3A3834),
                                colorBlendMode: BlendMode.srcIn,
                              ),
                            ),
                            piece,
                          ],
                        ),
                      )
                    : piece,
              );
            },
          ),
        ),
      ),
    );

    final spans = <InlineSpan>[];
    var side = mover;
    final answers = alternate
        ? const <int>{}
        : {for (final m in _answer.allMatches(text)) m.end};
    var end = 0;
    var closing = '';
    for (final (i, t) in tokens.indexed) {
      final start = end;
      end += t.promotion == null
          ? t.text.length
          : t.text.length + 1 + t.rest.length;
      if (!t.isMove) {
        final rest = t.text.substring(closing.length);
        if (rest.isNotEmpty) spans.add(TextSpan(text: rest));
        closing = '';
        continue;
      }
      final now = answers.contains(start) ? mover.opposite : side;
      if (alternate) side = side == Side.white ? Side.black : Side.white;
      if (!t.hasIcon) {
        spans.add(TextSpan(text: t.text));
        continue;
      }
      // The icon and the rest of the move are one unit, with the full stop or
      // comma after it: no line break between.
      final next = tokens.elementAtOrNull(i + 1);
      closing = next == null || next.isMove
          ? ''
          : _closing.matchAsPrefix(next.text)?[0] ?? '';
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          // The span is already enlarged with the user's text size: its own
          // texts must not be enlarged a second time.
          child: MediaQuery.withNoTextScaling(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                if (t.piece != null) ...[
                  icon(t.piece!, now),
                  const SizedBox(width: 1),
                  Text('${t.rest}$closing', style: base),
                ] else ...[
                  Text(t.text, style: base),
                  icon(t.promotion!, now),
                  if (t.rest.isNotEmpty || closing.isNotEmpty)
                    Text('${t.rest}$closing', style: base),
                ],
              ],
            ),
          ),
        ),
      );
    }
    // Text that ends with an icon is laid out too tall when [maxLines] is
    // reached: an invisible character at the end prevents that.
    if (spans.last is WidgetSpan) spans.add(const TextSpan(text: '\u200B'));
    return Text.rich(
      TextSpan(style: style, children: spans),
      key: textKey,
      // Screen readers get the move as it is written, not the icon.
      semanticsLabel: text,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }
}
