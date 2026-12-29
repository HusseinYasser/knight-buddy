import 'package:material_ui/material_ui.dart';

/// A small open book, drawn in code: the neutral mark for "opening move".
/// (Not a check or a star: an opening move is neither praised nor faulted.)
class BookGlyph extends StatelessWidget {
  const BookGlyph({super.key, this.size = 12, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _BookPainter(color));
}

class _BookPainter extends CustomPainter {
  const _BookPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w / 12).clamp(1.0, 2.0)
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final fill = Paint()
      ..color = color.withValues(alpha: 0.28)
      ..style = PaintingStyle.fill;

    // Two pages meeting at the spine, a little lifted in the middle.
    final left = Path()
      ..moveTo(w * 0.5, h * 0.30)
      ..quadraticBezierTo(w * 0.28, h * 0.16, w * 0.06, h * 0.22)
      ..lineTo(w * 0.06, h * 0.80)
      ..quadraticBezierTo(w * 0.28, h * 0.74, w * 0.5, h * 0.88)
      ..close();
    final right = Path()
      ..moveTo(w * 0.5, h * 0.30)
      ..quadraticBezierTo(w * 0.72, h * 0.16, w * 0.94, h * 0.22)
      ..lineTo(w * 0.94, h * 0.80)
      ..quadraticBezierTo(w * 0.72, h * 0.74, w * 0.5, h * 0.88)
      ..close();
    canvas
      ..drawPath(left, fill)
      ..drawPath(right, fill)
      ..drawPath(left, stroke)
      ..drawPath(right, stroke);
  }

  @override
  bool shouldRepaint(_BookPainter old) => old.color != color;
}
