import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../../widgets/time_control_icons.dart';

String timeClassTitle(TimeControlKind k) => switch (k) {
  TimeControlKind.rapid => 'Rapid',
  TimeControlKind.blitz => 'Blitz',
  TimeControlKind.bullet => 'Bullet',
};

String percentText(double share) => '${(share * 100).round()}%';

class ColorDot extends StatelessWidget {
  const ColorDot(this.color, {super.key});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// A bar split into coloured parts, each as wide as its count. Parts with a
/// zero count take no room; a tiny one keeps a sliver so it stays visible.
class SplitBar extends StatelessWidget {
  const SplitBar({super.key, required this.parts});

  final List<(int, Color)> parts;
  static const height = 12.0;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final p in parts)
        if (p.$1 > 0) p,
    ];
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: SizedBox(
        height: height,
        child: shown.isEmpty
            ? ColoredBox(color: Surfaces.page)
            : Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, p) in shown.indexed) ...[
                    if (i > 0) const SizedBox(width: 2),
                    Expanded(
                      flex: p.$1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: p.$2),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class BasisText extends StatelessWidget {
  const BasisText(this.text, {super.key, required this.textKey});

  final String text;
  final Key textKey;

  @override
  Widget build(BuildContext context) => Text(
    text,
    key: textKey,
    style: Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: Palette.textMuted, fontStyle: FontStyle.italic),
  );
}
