import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../analysis/move_review.dart';
import 'move_quality_style.dart';

/// The round coloured badge for a verdict, with its symbol: a star for the best
/// move, a thumb up, a check, a cross, or the usual chess annotation.
/// Drawn in code, so it is sharp at every size.
class MoveBadge extends StatelessWidget {
  const MoveBadge(this.mark, {super.key, this.size = 16});

  final MoveMark mark;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: mark.label,
    child: CustomPaint(size: Size.square(size), painter: _BadgePainter(mark)),
  );
}

class _BadgePainter extends CustomPainter {
  const _BadgePainter(this.mark);

  final MoveMark mark;

  /// Around white symbols, so they also read on the light greens. The same on
  /// every side, so it never makes a symbol look off-centre.
  static const _edge = Color(0x59000000);

  /// On the yellow badge a white symbol is lost: it gets a dark one.
  static const _darkInk = Color(0xFF3B2F00);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    canvas
      ..drawCircle(Offset(s / 2, s / 2), s / 2, Paint()..color = mark.color)
      ..save()
      ..scale(s);
    final symbol = _Symbol.of(mark);
    if (mark == MoveMark.inaccuracy) {
      symbol.paint(canvas, _darkInk);
    } else {
      symbol
        ..paint(canvas, _edge, grow: 0.03)
        ..paint(canvas, Colors.white);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BadgePainter old) => old.mark != mark;
}

/// A symbol as shapes in a badge of size 1, centred by what is actually drawn.
/// (Text would be centred by its line box, which is not where the ink is.)
class _Symbol {
  _Symbol._(this._fill, this._stroke, this._width);

  /// Filled shapes, and lines drawn [_width] thick with round ends.
  final Path _fill;
  final Path _stroke;
  final double _width;

  static final _cache = <MoveMark, _Symbol>{};

  static _Symbol of(MoveMark mark) => _cache[mark] ??= switch (mark) {
    MoveMark.best => _Symbol._(_star(), Path(), 0)._centred(),
    MoveMark.excellent => _Symbol._(_thumb(), Path(), 0)._centred(),
    MoveMark.good => _Symbol._(
      Path(),
      Path()
        ..moveTo(0.28, 0.53)
        ..lineTo(0.44, 0.68)
        ..lineTo(0.72, 0.35),
      0.13,
    )._centred(),
    MoveMark.miss => _Symbol._(
      Path(),
      Path()
        ..moveTo(0.33, 0.33)
        ..lineTo(0.67, 0.67)
        ..moveTo(0.67, 0.33)
        ..lineTo(0.33, 0.67),
      0.13,
    )._centred(),
    _ => _annotation(mark.symbol!)._centred(),
  };

  void paint(Canvas canvas, Color color, {double grow = 0}) {
    // One path for each kind and one opaque layer, so overlaps never show.
    final layered = color.a < 1;
    if (layered) {
      canvas.saveLayer(
        const Rect.fromLTWH(0, 0, 1, 1),
        Paint()..color = Colors.black.withValues(alpha: color.a),
      );
    }
    final solid = color.withValues(alpha: 1);
    canvas.drawPath(_fill, Paint()..color = solid);
    final pen = Paint()
      ..color = solid
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (grow > 0) canvas.drawPath(_fill, pen..strokeWidth = grow * 2);
    if (_width > 0) {
      canvas.drawPath(_stroke, pen..strokeWidth = _width + grow * 2);
    }
    if (layered) canvas.restore();
  }

  /// The box around the ink. Measured along the outlines: a path's own bounds
  /// include the control points of its curves.
  Rect get _ink {
    Rect? box;
    void measure(Path path, double margin) {
      for (final m in path.computeMetrics()) {
        for (var i = 0; i <= 100; i++) {
          final p = m.getTangentForOffset(m.length * i / 100)!.position;
          final r = Rect.fromCircle(center: p, radius: margin);
          box = box?.expandToInclude(r) ?? r;
        }
      }
    }

    measure(_fill, 0);
    measure(_stroke, _width / 2);
    return box!;
  }

  _Symbol _centred() {
    final by = const Offset(0.5, 0.5) - _ink.center;
    return _Symbol._(_fill.shift(by), _stroke.shift(by), _width);
  }

  /// "!", "?" and their pairs.
  static _Symbol _annotation(String text) {
    // Pairs are a little smaller, to fit the circle.
    final h = text.length == 1 ? 0.62 : 0.54;
    final width = h * 0.19;
    final dot = h * 0.12;
    final fill = Path();
    final stroke = Path();
    var x = 0.0;
    for (final char in text.split('')) {
      final isQuestion = char == '?';
      final glyph = isQuestion ? h * 0.60 : dot * 2;
      final mid = x + glyph / 2;
      final end = h * 0.64; // of the stem, above the dot
      if (isQuestion) {
        final r = (glyph - width) / 2;
        final centre = Offset(mid, width / 2 + r);
        stroke
          ..addArc(
            Rect.fromCircle(center: centre, radius: r),
            math.pi * 1.04,
            math.pi * 1.22,
          )
          ..quadraticBezierTo(mid, h * 0.48, mid, end - width / 2);
      } else {
        stroke
          ..moveTo(mid, width / 2)
          ..lineTo(mid, end - width / 2);
      }
      fill.addOval(Rect.fromCircle(center: Offset(mid, h - dot), radius: dot));
      x += glyph + h * 0.12;
    }
    return _Symbol._(fill, stroke, width);
  }

  static Path _star() {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? 0.345 : 0.155;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = Offset(0.5 + r * math.cos(a), 0.51 + r * math.sin(a));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  /// A cuff and a hand with the thumb up.
  static Path _thumb() => Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(0.21, 0.46, 0.34, 0.76),
        const Radius.circular(0.03),
      ),
    )
    ..moveTo(0.39, 0.47)
    ..lineTo(0.50, 0.25)
    ..quadraticBezierTo(0.54, 0.17, 0.60, 0.22)
    ..quadraticBezierTo(0.65, 0.27, 0.62, 0.35)
    ..lineTo(0.59, 0.44)
    ..lineTo(0.74, 0.44)
    ..quadraticBezierTo(0.82, 0.45, 0.80, 0.53)
    ..lineTo(0.75, 0.69)
    ..quadraticBezierTo(0.73, 0.76, 0.65, 0.76)
    ..lineTo(0.39, 0.76)
    ..close();
}
