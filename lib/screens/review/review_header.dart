import 'package:material_ui/material_ui.dart';

import '../../widgets/app_logo.dart';
import '../../theme.dart';

/// The top of the screen: back on the left, the compact logo in the middle,
/// flip on the right. Starts below the status bar with some air, and every
/// icon has a 48dp touch target.
class ReviewHeader extends StatelessWidget {
  const ReviewHeader({super.key, required this.onFlip});

  final VoidCallback onFlip;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.sm, Space.sm, Space.sm, 0),
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                IconButton(
                  key: const Key('back'),
                  tooltip: 'Back',
                  iconSize: 24,
                  constraints: const BoxConstraints.tightFor(
                    width: 48,
                    height: 48,
                  ),
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                const Expanded(child: Center(child: AppLogo(size: 32))),
                IconButton(
                  key: const Key('flip-board'),
                  tooltip: 'Flip board',
                  iconSize: 24,
                  constraints: const BoxConstraints.tightFor(
                    width: 48,
                    height: 48,
                  ),
                  icon: const Icon(Icons.swap_vert),
                  onPressed: onFlip,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
