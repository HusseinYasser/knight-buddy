import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../look.dart';
import '../theme.dart';
import 'coach_avatar.dart';
import 'coach_dialogue.dart';
import 'motion.dart';

/// The top of Home, as a comic page: one wide panel with the coach, what to do
/// first, then the other things to do.
class LookHero extends StatelessWidget {
  const LookHero({
    super.key,
    this.first,
    required this.onAnalyze,
    required this.onPlay,
    required this.onPuzzles,
  });

  /// What matters most now, right under the coach: practice, or connecting.
  final Widget? first;
  final VoidCallback onAnalyze;
  final VoidCallback onPlay;
  final VoidCallback onPuzzles;

  static TextStyle head(double size, Color color) => TextStyle(
    fontFamily: Look.headFont,
    fontFamilyFallback: Look.headFallback,
    fontSize: size,
    height: 1.12,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.8,
    color: color,
  );

  @override
  Widget build(BuildContext context) {
    Widget panel(
      String key,
      String text,
      IconData icon,
      Color color,
      Color ink,
      VoidCallback onTap,
      double tilt,
    ) => Transform.rotate(
      angle: tilt,
      child: _Tap(
        tapKey: key,
        onTap: onTap,
        child: Container(
          height: 92,
          padding: const EdgeInsets.all(Space.md),
          decoration: ShapeDecoration(color: color, shape: look.cardShape),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: ink, size: 30),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(text, maxLines: 1, style: head(20, ink)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Column(
      key: const Key('home-hero'),
      children: [
        Container(
          height: 190,
          width: double.infinity,
          decoration: ShapeDecoration(
            color: const Color(0xFF7FD1FF),
            shape: look.cardShape,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(look.radiusCard),
            child: Stack(
              children: [
                const Positioned.fill(child: CustomPaint(painter: _Rays())),
                const Positioned(
                  left: 0,
                  bottom: 0,
                  child: CoachFigure(size: 158),
                ),
                Positioned(
                  left: 148,
                  right: Space.md,
                  top: Space.lg,
                  bottom: Space.xl + Space.md,
                  child: CustomPaint(
                    painter: CoachBubblePainter(color: look.bubble),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
                      child: Center(
                        child: FittedBox(
                          child: Text(
                            'One move\nchanged your\nwhole game!\nLet\'s find it.',
                            style: head(22, look.bubbleInk),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Container(
                  margin: const EdgeInsets.all(2),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: look.line, width: 2),
                  ),
                  child: Text('MEANWHILE...', style: head(13, look.text)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.lg),
        if (first case final first?) ...[
          first,
          const SizedBox(height: Space.lg),
        ],
        Row(
          children: [
            Expanded(
              flex: 5,
              child: panel(
                'analyze-game',
                'Analyze a game!',
                Icons.search_rounded,
                look.accent,
                Colors.white,
                onAnalyze,
                -0.012,
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              flex: 4,
              child: panel(
                'play-coach-card',
                'Fight the coach',
                Icons.sports_mma_rounded,
                const Color(0xFFFF9DB0),
                look.text,
                onPlay,
                0.014,
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        _Tap(
          tapKey: 'hero-puzzles',
          onTap: onPuzzles,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.lg,
              vertical: Space.md,
            ),
            decoration: ShapeDecoration(
              color: const Color(0xFF9BE28A),
              shape: look.cardShape,
            ),
            child: Row(
              children: [
                Icon(Icons.extension_rounded, color: look.text, size: 26),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text('Crack a puzzle', style: head(20, look.text)),
                ),
                Text('POW!', style: head(24, look.accentDeep)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Tap extends StatelessWidget {
  const _Tap({required this.tapKey, required this.onTap, required this.child});

  final String tapKey;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: PressScale(
      scale: 0.94,
      child: GestureDetector(
        key: Key(tapKey),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: child,
      ),
    ),
  );
}

/// Sun rays from behind the coach.
class _Rays extends CustomPainter {
  const _Rays();

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width * 0.22, size.height * 0.62);
    final p = Paint()..color = const Color(0x66FFFFFF);
    const n = 18;
    for (var i = 0; i < n; i++) {
      final a = i * 2 * math.pi / n;
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy)
          ..lineTo(c.dx + 700 * math.cos(a), c.dy + 700 * math.sin(a))
          ..lineTo(
            c.dx + 700 * math.cos(a + math.pi / n),
            c.dy + 700 * math.sin(a + math.pi / n),
          )
          ..close(),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_Rays old) => false;
}
