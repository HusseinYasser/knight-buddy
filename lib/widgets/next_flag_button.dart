import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../look.dart';

/// The big green button in the toolbar: a flag, the label ("Next mistake") and
/// a small "N of M" line. The content is centred with room on every side and
/// scales down rather than touching the edges on a narrow screen.
class NextFlagButton extends StatelessWidget {
  const NextFlagButton({
    super.key,
    required this.label,
    required this.counter,
    required this.onPressed,
    this.counterKey = const Key('flag-counter'),
    this.icon = Icons.flag_rounded,
  });

  final IconData icon;

  final String label;
  final String counter;
  final Key counterKey;

  /// Null dims the button.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: Brand.green,
        foregroundColor: Brand.onGreen,
        disabledBackgroundColor: look.cardHigh,
        disabledForegroundColor: look.muted,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        minimumSize: Size.zero,
        shape: look.buttonShape,
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20),
            const SizedBox(width: Space.sm),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                  ),
                ),
                Text(
                  counter,
                  key: counterKey,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    height: 1.1,
                    letterSpacing: 0.2,
                    fontFeatures: tabularFigures,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
