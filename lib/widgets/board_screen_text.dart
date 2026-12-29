import 'package:material_ui/material_ui.dart';

/// Limits how far the phone's text size enlarges [child], a screen built round
/// a board. Its blocks have fixed heights, so that the board never moves and
/// keeps its size; larger text than this would be cut off in them.
class BoardScreenText extends StatelessWidget {
  const BoardScreenText({super.key, required this.child});

  static const maxScale = 1.3;

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      MediaQuery.withClampedTextScaling(maxScaleFactor: maxScale, child: child);
}
