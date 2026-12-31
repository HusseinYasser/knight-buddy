import 'package:material_ui/material_ui.dart';

import '../../theme.dart';

class LibraryLabel extends StatelessWidget {
  const LibraryLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: Theme.of(context).textTheme.labelSmall?.copyWith(
      color: Palette.textMuted,
      letterSpacing: 1,
      fontWeight: FontWeight.w700,
    ),
  );
}
