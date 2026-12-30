import 'package:material_ui/material_ui.dart';

/// How many pixels tall a picture shown at [height] has to be decoded: a huge
/// one must not fill the phone's memory.
int pictureHeight(BuildContext context, double height) =>
    (height * MediaQuery.devicePixelRatioOf(context)).ceil();

/// The picture for a player who has none: a light gray tile with a two-tone
/// gray pawn, in the spirit of the default avatar on chess.com's player rows.
/// The pawn is drawn here from scratch.
class PlayerAvatarPlaceholder extends StatelessWidget {
  const PlayerAvatarPlaceholder({
    super.key,
    required this.width,
    required this.height,
    this.radius = 0,
  });

  static const tile = Color(0xFFE7E5E3);
  static const pawn = Color(0xFFBCBBB7);
  static const pawnShade = Color(0xFF8A8987);
  static const _gloss = Color(0xFFE3E2DF);

  final double width;
  final double height;

  /// Corner radius of the tile (0 when a parent already clips it).
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: tile,
      borderRadius: BorderRadius.circular(radius),
    ),
    child: CustomPaint(painter: const _PawnPainter()),
  );
}

class _PawnPainter extends CustomPainter {
  const _PawnPainter();

  /// The pawn's share of the height.
  static const _fill = 0.68;

  // The pawn lives in a 70 wide by 100 tall box.
  static final _collar = RRect.fromRectAndRadius(
    const Rect.fromLTWH(7, 41, 56, 12),
    const Radius.circular(6),
  );

  static final _body = Path()
    ..moveTo(24, 50)
    ..lineTo(46, 50)
    ..cubicTo(46, 63, 50, 71, 60, 77)
    ..cubicTo(67, 81, 69, 87, 67, 92)
    ..quadraticBezierTo(65, 96, 59, 96)
    ..lineTo(11, 96)
    ..quadraticBezierTo(5, 96, 3, 92)
    ..cubicTo(1, 87, 3, 81, 10, 77)
    ..cubicTo(20, 71, 24, 63, 24, 50)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height * _fill / 100;
    canvas.translate(
      (size.width - 70 * scale) / 2,
      (size.height - 100 * scale) / 2,
    );
    canvas.scale(scale);
    final light = Paint()..color = PlayerAvatarPlaceholder.pawn;
    final dark = Paint()..color = PlayerAvatarPlaceholder.pawnShade;

    // Body and collar: light, then a soft curved shadow down the right side.
    final silhouette = Path.combine(
      PathOperation.union,
      _body,
      Path()..addRRect(_collar),
    );
    canvas.drawPath(silhouette, light);
    canvas.save();
    canvas.clipPath(silhouette);
    final shadow = Path()
      ..moveTo(38, 38)
      ..cubicTo(30, 54, 38, 66, 44, 74)
      ..cubicTo(50, 80, 52, 86, 48, 100)
      ..lineTo(80, 100)
      ..lineTo(80, 38)
      ..close();
    canvas.drawPath(shadow, dark);
    // A darker foot, so the base sits on the ground.
    canvas.drawRect(const Rect.fromLTWH(0, 90, 70, 10), dark);
    canvas.restore();

    // Head: a sphere, shadowed crescent on the right, glossy spot on top left.
    canvas.drawCircle(const Offset(35, 23), 18, dark);
    canvas.drawCircle(const Offset(32, 22.5), 16, light);
    canvas.save();
    canvas.translate(26, 15);
    canvas.rotate(-0.6);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 11, height: 6.5),
      Paint()..color = PlayerAvatarPlaceholder._gloss,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PawnPainter old) => false;
}
