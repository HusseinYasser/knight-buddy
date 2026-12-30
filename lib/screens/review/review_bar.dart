import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../../look.dart';

const reviewBarHeight = 46.0;

/// Extra air between the bar and the phone's own gesture area, on top of the
/// safe-area inset.
const reviewBarLift = 18.0;

/// The bar at the bottom of a review. No band of its own: the buttons sit on
/// the page.
class ReviewBar extends StatelessWidget {
  const ReviewBar({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    // Clear of the phone's own gesture bar or navigation buttons, plus a
    // little air.
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(bottom: reviewBarLift),
        child: SizedBox(
          height: reviewBarHeight,
          child: Row(children: children),
        ),
      ),
    ),
  );
}

/// One slot of the bar: an icon with a small label under it.
class ReviewBarButton extends StatelessWidget {
  const ReviewBarButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.active = false,
  });

  final IconData icon;
  final String label;

  /// Shown in the brand green (a switch that is on).
  final bool active;

  /// Null greys the button out.
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = onTap == null
        ? look.disabled
        : active
        ? look.accent
        : look.muted;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(Radii.md),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 22),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontSize: 10.5,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}
