import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Which time class an icon stands for.
enum TimeControlKind { rapid, blitz, bullet }

/// Small glossy pictures for Rapid (a stopwatch), Blitz (a lightning bolt)
/// and Bullet (a bullet). Drawn here as plain paths with soft gradients.
class TimeControlIcon extends StatelessWidget {
  const TimeControlIcon(this.kind, {super.key, this.size = 42});

  final TimeControlKind kind;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(painter: _IconPainter(kind)),
  );
}

class _IconPainter extends CustomPainter {
  const _IconPainter(this.kind);

  final TimeControlKind kind;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    switch (kind) {
      case TimeControlKind.rapid:
        _stopwatch(canvas);
      case TimeControlKind.blitz:
        _bolt(canvas);
      case TimeControlKind.bullet:
        _bullet(canvas);
    }
  }

  Shader _gradient(Rect r, Color top, Color bottom) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [top, bottom],
  ).createShader(r);

  void _stopwatch(Canvas canvas) {
    const centre = Offset(50, 56);
    const body = Rect.fromLTWH(10, 16, 80, 80);
    // Top button and stem.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(38, 3, 24, 11),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFF3F6B28),
    );
    canvas.drawRect(
      const Rect.fromLTWH(45, 12, 10, 9),
      Paint()..color = const Color(0xFF4E7D32),
    );
    // Little side button, tilted.
    canvas.save();
    canvas.translate(80, 24);
    canvas.rotate(math.pi / 4);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-5, -4, 10, 8),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFF3F6B28),
    );
    canvas.restore();
    // Case.
    canvas.drawCircle(
      centre,
      40,
      Paint()
        ..shader = _gradient(
          body,
          const Color(0xFF8FCB5B),
          const Color(0xFF4A7C2B),
        ),
    );
    // Face.
    canvas.drawCircle(centre, 29, Paint()..color = const Color(0xFFF4F3EF));
    canvas.drawCircle(
      centre,
      29,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0x22000000),
    );
    // Ticks at 12, 3, 6, 9.
    final tick = Paint()
      ..color = const Color(0xFF9A9993)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 4; i++) {
      final a = i * math.pi / 2;
      final dir = Offset(math.sin(a), -math.cos(a));
      canvas.drawLine(centre + dir * 21, centre + dir * 25, tick);
    }
    // Hand.
    canvas.drawLine(
      centre,
      centre + const Offset(11, -15),
      Paint()
        ..color = const Color(0xFF3A3936)
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(centre, 4.5, Paint()..color = const Color(0xFF3A3936));
    // Soft highlight on the case.
    canvas.drawArc(
      const Rect.fromLTWH(16, 22, 68, 68),
      math.pi * 1.05,
      math.pi * 0.45,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = const Color(0x55FFFFFF),
    );
  }

  void _bolt(Canvas canvas) {
    final path = Path()
      ..moveTo(62, 4)
      ..lineTo(22, 54)
      ..lineTo(44, 54)
      ..lineTo(34, 96)
      ..lineTo(80, 40)
      ..lineTo(56, 40)
      ..close();
    // A soft shadow, then the body, then a highlight along the upper edge.
    canvas.drawPath(
      path.shift(const Offset(2, 3)),
      Paint()..color = const Color(0x33000000),
    );
    canvas.drawPath(
      path,
      Paint()
        ..shader = _gradient(
          const Rect.fromLTWH(20, 4, 60, 92),
          const Color(0xFFFFE27A),
          const Color(0xFFF2A81D),
        ),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 3
        ..color = const Color(0xFFFED23E),
    );
    canvas.drawPath(
      Path()
        ..moveTo(60, 10)
        ..lineTo(34, 44)
        ..lineTo(42, 44)
        ..lineTo(64, 14)
        ..close(),
      Paint()..color = const Color(0x66FFFFFF),
    );
  }

  void _bullet(Canvas canvas) {
    canvas.save();
    canvas.translate(50, 50);
    canvas.rotate(math.pi / 4); // points to the upper right
    // Drawn pointing up in a 36 wide x 84 tall box.
    final body = Path()
      ..moveTo(0, -44)
      ..cubicTo(14, -30, 18, -14, 18, 0)
      ..lineTo(18, 30)
      ..quadraticBezierTo(18, 36, 12, 36)
      ..lineTo(-12, 36)
      ..quadraticBezierTo(-18, 36, -18, 30)
      ..lineTo(-18, 0)
      ..cubicTo(-18, -14, -14, -30, 0, -44)
      ..close();
    const box = Rect.fromLTWH(-18, -44, 36, 80);
    canvas.drawPath(
      body.shift(const Offset(3, 3)),
      Paint()..color = const Color(0x33000000),
    );
    canvas.drawPath(
      body,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: const [
            Color(0xFFE59A1C),
            Color(0xFFFFD45A),
            Color(0xFFE08A12),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(box),
    );
    // The casing, a little darker, below the tip.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-18, 12, 36, 7),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0x40A85F00),
    );
    // Base rim.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-18, 30, 36, 8),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFFC8780B),
    );
    // Highlight streak down the left side.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-11, -20, 4, 42),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0x77FFFFFF),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IconPainter old) => old.kind != kind;
}
