import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Arrows that step back and forward through the moves so far, with the move
/// on the board between them.
class StepArrows extends StatelessWidget {
  const StepArrows({
    super.key,
    required this.name,
    this.forwardName = 'next',
    required this.count,
    required this.shown,
    required this.label,
    required this.onShow,
  });

  /// The start of each part's key: `<name>-first`, `<name>-prev`,
  /// `<name>-step`, `<name>-<forwardName>` and `<name>-last`.
  final String name;
  final String forwardName;

  /// How many moves there are.
  final int count;

  /// How many of them are on the board, or null for all, the latest position.
  final int? shown;

  /// What the move on the board is called.
  final String label;

  /// Shows the position after so many moves. Null turns the arrows off.
  final ValueChanged<int>? onShow;

  @override
  Widget build(BuildContext context) {
    final n = shown ?? count;
    Widget arrow(String key, String tip, IconData icon, int to, bool on) =>
        IconButton(
          key: Key('$name-$key'),
          tooltip: tip,
          onPressed: on && onShow != null ? () => onShow!(to) : null,
          icon: Icon(icon),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        arrow('first', 'Start', Icons.first_page_rounded, 0, n > 0),
        arrow('prev', 'Back', Icons.chevron_left_rounded, n - 1, n > 0),
        SizedBox(
          width: 104,
          child: Text(
            label,
            key: Key('$name-step'),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: shown == null ? Palette.textMuted : Palette.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        arrow(
          forwardName,
          'Forward',
          Icons.chevron_right_rounded,
          n + 1,
          n < count,
        ),
        arrow('last', 'Latest move', Icons.last_page_rounded, count, n < count),
      ],
    );
  }
}
