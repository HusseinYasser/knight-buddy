import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'motion.dart';
import '../look.dart';

/// A grey placeholder block with a soft shimmer sweeping across it, shown
/// while real content loads. With reduced motion it is just a still block.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width, this.height = 16, this.radius});

  final double? width;
  final double height;
  final double? radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  static Color get _base => look.card;
  static Color get _glow => look.cardHigh;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  bool _running = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = motionReduced(context);
    if (reduced && _running) {
      _controller.stop();
      _running = false;
    } else if (!reduced && !_running) {
      _controller.repeat();
      _running = true;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) {
      final t = _controller.value;
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular((widget.radius ?? Radii.sm)),
          gradient: LinearGradient(
            begin: Alignment(-1.6 + 3.2 * t, 0),
            end: Alignment(-0.4 + 3.2 * t, 0),
            colors: [_base, _glow, _base],
          ),
        ),
      );
    },
  );
}
