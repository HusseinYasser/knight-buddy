import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/app_logo.dart';
import '../widgets/motion.dart';
import '../look.dart';

/// Shows a short animated splash (the knight pops in, the name fades up), then
/// cross-fades into [child]. With a zero [duration], or reduced motion, it goes
/// straight to [child].
class SplashGate extends StatefulWidget {
  const SplashGate({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 1300),
  });

  final Widget child;
  final Duration duration;

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  bool _done = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.duration == Duration.zero || motionReduced(context)) {
      _done = true;
    } else {
      _controller.forward().whenComplete(() {
        if (mounted) setState(() => _done = true);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done && widget.duration == Duration.zero) return widget.child;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 380),
      switchInCurve: Curves.easeOut,
      child: _done
          ? KeyedSubtree(key: const ValueKey('app'), child: widget.child)
          : _SplashContent(
              key: const ValueKey('splash'),
              animation: _controller,
            ),
    );
  }
}

class _SplashContent extends StatelessWidget {
  const _SplashContent({super.key, required this.animation});

  final Animation<double> animation;

  Animation<double> _interval(double begin, double end, Curve curve) =>
      CurvedAnimation(
        parent: animation,
        curve: Interval(begin, end, curve: curve),
      );

  @override
  Widget build(BuildContext context) {
    final pop = _interval(0, 0.5, Curves.easeOutBack);
    final logoFade = _interval(0, 0.3, Curves.easeOut);
    final name = _interval(0.35, 0.75, Curves.easeOutCubic);
    final tagline = _interval(0.6, 1, Curves.easeOut);
    final theme = Theme.of(context);
    // The knight sits dead centre at the same size as the native launch
    // screen, so the hand-over from the native splash does not jump.
    const knightHeight = 120.0;
    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: SizedBox.expand(
        child: Stack(
          alignment: Alignment.center,
          children: [
            FadeTransition(
              opacity: logoFade,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.8, end: 1).animate(pop),
                child: const AppLogo(size: knightHeight, compact: true),
              ),
            ),
            Transform.translate(
              offset: const Offset(0, knightHeight / 2 + 44),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FadeTransition(
                    opacity: name,
                    child: SlideTransition(
                      position: Tween(
                        begin: const Offset(0, 0.4),
                        end: Offset.zero,
                      ).animate(name),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'Knight ',
                              style: TextStyle(color: look.text),
                            ),
                            TextSpan(
                              text: 'Buddy',
                              style: TextStyle(color: Brand.greenLight),
                            ),
                          ],
                        ),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  FadeTransition(
                    opacity: tagline,
                    child: Text(
                      'Learn from every game',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Palette.textMuted,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
