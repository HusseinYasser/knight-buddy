import 'package:material_ui/material_ui.dart';

import '../look.dart';

/// The paper behind every screen: cream with printed dots that grow towards
/// the bottom corner. One ready-made picture, so there is nothing to work out
/// while the app is moving.
class LookBackdrop extends StatelessWidget {
  const LookBackdrop({super.key, required this.child});

  static const asset = 'assets/look/paper.png';

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: look.page,
      image: const DecorationImage(
        image: AssetImage(asset),
        fit: BoxFit.cover,
        alignment: Alignment.bottomRight,
      ),
    ),
    child: child,
  );
}
