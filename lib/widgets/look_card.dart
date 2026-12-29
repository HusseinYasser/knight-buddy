import 'package:material_ui/material_ui.dart';

import '../look.dart';

/// A tappable card in the current look. The outline, hard shadow or glow is
/// painted around the card, outside the part that clips the ink ripples.
class LookCard extends StatelessWidget {
  const LookCard({
    super.key,
    this.color,
    this.clipBehavior = Clip.antiAlias,
    this.borderRadius,
    required this.child,
  });

  final Color? color;
  final Clip clipBehavior;

  /// Ignored: the look decides. Kept so cards read like a [Material].
  final BorderRadiusGeometry? borderRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(shape: look.cardShape),
    child: Material(
      color: color ?? look.card,
      shape: look.cardShape.copyWith(flat: true),
      clipBehavior: clipBehavior,
      child: child,
    ),
  );
}
