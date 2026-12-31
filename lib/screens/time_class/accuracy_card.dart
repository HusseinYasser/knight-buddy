import 'package:material_ui/material_ui.dart';

import '../../widgets/section_card.dart';
import '../../learning/summary_stats.dart';
import '../../models/chesscom_game.dart' show GameOutcome;
import '../../theme.dart';
import '../../widgets/accuracy_chart.dart';
import '../../widgets/coach_avatar.dart';
import '../../look.dart';
import 'summary_parts.dart';

class AccuracyCard extends StatelessWidget {
  const AccuracyCard({
    super.key,
    required this.summary,
    required this.selected,
    required this.onSelect,
    required this.onOpen,
  });

  final TimeClassSummary summary;
  final int? selected;
  final ValueChanged<int> onSelect;
  final VoidCallback? onOpen;

  void _how(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => const _HowAccuracy(),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final acc = summary.accuracy;
    final trailing = IconButton(
      key: const Key('summary-how'),
      tooltip: 'How is accuracy calculated?',
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      icon: const Icon(Icons.info_outline_rounded, size: 20),
      color: Palette.textMuted,
      onPressed: () => _how(context),
    );

    if (summary.analysed < AccuracySummary.minForGraph) {
      final n = summary.analysed;
      return SectionCard(
        key: const Key('summary-accuracy'),
        title: 'Accuracy (app estimate)',
        trailing: trailing,
        child: Column(
          key: const Key('summary-few-analysed'),
          children: [
            const CoachAvatar(size: 84),
            const SizedBox(height: Space.md),
            Text(
              n == 0 ? 'No analyzed games yet' : 'Just getting started',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: Space.sm),
            Text(
              'Based on $n analyzed of ${summary.fetched} '
              '${summary.fetched == 1 ? 'game' : 'games'}. '
              'The graph needs at least ${AccuracySummary.minForGraph} '
              'analyzed games. It fills in by itself.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: Palette.textMuted,
              ),
            ),
            if (acc.average != null) ...[
              const SizedBox(height: Space.md),
              Text(
                'Average so far: ${acc.average!.toStringAsFixed(1)}%',
                key: const Key('summary-average'),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: tabularFigures,
                ),
              ),
            ],
          ],
        ),
      );
    }

    Widget fact(String label, String value, {Key? key}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: Palette.textMuted,
            ),
          ),
          Text(
            value,
            key: key,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: tabularFigures,
            ),
          ),
        ],
      ),
    );

    final picked = selected != null && selected! < acc.points.length
        ? acc.points[selected!]
        : null;
    return SectionCard(
      key: const Key('summary-accuracy'),
      title: 'Accuracy (app estimate)',
      trailing: trailing,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${acc.average!.toStringAsFixed(1)}%',
                key: const Key('summary-average'),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: look.info,
                  fontFeatures: tabularFigures,
                ),
              ),
              const SizedBox(width: Space.sm),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    'on average',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Palette.textMuted,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          Row(
            children: [
              fact(
                'Best game',
                '${acc.best!.accuracy.toStringAsFixed(1)}%',
                key: const Key('summary-best'),
              ),
              fact(
                'Worst game',
                '${acc.worst!.accuracy.toStringAsFixed(1)}%',
                key: const Key('summary-worst'),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          AccuracyChart(
            points: acc.points,
            selected: selected,
            onSelect: onSelect,
          ),
          const SizedBox(height: Space.sm),
          if (picked == null)
            Text(
              'Touch the graph to pick a game. The thick line is the average '
              'of the last 5.',
              key: const Key('summary-chart-hint'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: Palette.textMuted,
              ),
            )
          else
            _PickedGame(point: picked, onOpen: onOpen),
          const SizedBox(height: Space.md),
          BasisText(
            textKey: const Key('summary-basis-accuracy'),
            'From ${summary.analysed} analyzed of ${summary.fetched} '
            '${summary.fetched == 1 ? 'game' : 'games'}.',
          ),
        ],
      ),
    );
  }
}

class _PickedGame extends StatelessWidget {
  const _PickedGame({required this.point, required this.onOpen});

  final AccuracyPoint point;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = switch (point.outcome) {
      GameOutcome.win => ('Won', Palette.win),
      GameOutcome.loss => ('Lost', Palette.loss),
      GameOutcome.draw => ('Drawn', Palette.draw),
      null => null,
    };
    return Container(
      key: const Key('summary-picked'),
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${point.accuracy.toStringAsFixed(1)}%  ·  '
                  '${AccuracyChartPainter.dateLabel(point.time)}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: tabularFigures,
                  ),
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: point.opponent == null
                            ? 'Game'
                            : 'vs ${point.opponent}',
                      ),
                      if (result != null)
                        TextSpan(
                          text: '  ${result.$1}',
                          style: TextStyle(
                            color: result.$2,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Palette.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          FilledButton(
            key: const Key('summary-open-game'),
            onPressed: onOpen,
            style: FilledButton.styleFrom(
              backgroundColor: Brand.green,
              foregroundColor: Brand.onGreen,
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              minimumSize: const Size(0, 40),
              textStyle: TextStyle(
                fontFamily: fontFamily,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const Text('Open'),
          ),
        ],
      ),
    );
  }
}

class _HowAccuracy extends StatelessWidget {
  const _HowAccuracy();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget p(String text) => Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Text(text, style: theme.textTheme.bodyMedium),
    );
    return SafeArea(
      child: SingleChildScrollView(
        key: const Key('summary-how-sheet'),
        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'How is accuracy calculated?',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: Space.md),
            p(
              'For each of your moves, the engine compares your winning '
              'chances before and after it. Keep them, and the move scores '
              '100. Throw them away, and it scores close to 0. The game '
              'score averages your moves, counting the sharp, risky '
              'moments a little more than quiet ones. Standard opening moves '
              'are left out, because there are many equally good ways to '
              'start a game.',
            ),
            p(
              'It uses the method Lichess publishes openly, run by the '
              'engine on your phone. It will not match the number '
              'chess.com shows for the same game, because chess.com uses '
              'its own formula. Use it to see your own trend, not to '
              'compare with other apps.',
            ),
            p('Only games the engine has analyzed count here.'),
          ],
        ),
      ),
    );
  }
}
