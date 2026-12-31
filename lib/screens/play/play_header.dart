import 'package:material_ui/material_ui.dart';

import '../../play/coach_level.dart';

/// The top of a game against the coach: a way out, and how strong the coach is.
class PlayHeader extends StatelessWidget {
  const PlayHeader({super.key, required this.level});

  final CoachLevel level;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        key: const Key('coach-close'),
        tooltip: 'Close',
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(Icons.close_rounded),
      ),
      Expanded(
        child: Text(
          'Coach · about ${level.value}',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      const SizedBox(width: 48),
    ],
  );
}
