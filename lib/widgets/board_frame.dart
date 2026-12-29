import 'package:material_ui/material_ui.dart';

import '../look.dart';

/// The look's line around the board, inside [size]: the board gets what is
/// left, so the line covers none of its letters and numbers.
class BoardFrame extends StatelessWidget {
  const BoardFrame({super.key, required this.size, required this.builder});

  final double size;

  /// Builds the board at the size it is given.
  final Widget Function(double size) builder;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(look.boardFrame.width),
    color: look.boardFrame.color,
    child: builder(size - 2 * look.boardFrame.width),
  );
}
