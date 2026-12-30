import 'package:material_ui/material_ui.dart';

import '../../widgets/section_card.dart';
import '../../learning/summary_stats.dart';
import '../../theme.dart';
import 'summary_parts.dart';

class ResultsCard extends StatelessWidget {
  const ResultsCard({super.key, required this.summary});

  final TimeClassSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = summary.results;
    final games = r.games == 1 ? '1 game' : '${r.games} games';

    Widget stat(String label, int n, double share, Color color) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ColorDot(color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Palette.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              percentText(share),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: tabularFigures,
              ),
            ),
          ),
          Text(
            '$n',
            style: theme.textTheme.bodySmall?.copyWith(
              color: Palette.textMuted,
              fontFeatures: tabularFigures,
            ),
          ),
        ],
      ),
    );

    Widget colourRow(String label, OutcomeCounts c) => Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: Row(
        children: [
          SizedBox(
            width: 78,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: Palette.textMuted,
              ),
            ),
          ),
          Expanded(
            child: c.games == 0
                ? Text(
                    'no games',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Palette.textDisabled,
                    ),
                  )
                : Text(
                    '${c.wins} won, ${c.draws} drawn, ${c.losses} lost '
                    '(${percentText(c.winShare)} wins)',
                    maxLines: 2,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFeatures: tabularFigures,
                    ),
                  ),
          ),
        ],
      ),
    );

    return SectionCard(
      key: const Key('summary-results'),
      title: 'Results',
      trailing: Text(
        games,
        key: const Key('summary-games'),
        style: theme.textTheme.bodySmall?.copyWith(
          color: Palette.textMuted,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SplitBar(
            key: const Key('summary-results-bar'),
            parts: [
              (r.wins, Palette.win),
              (r.draws, Palette.draw),
              (r.losses, Palette.loss),
            ],
          ),
          const SizedBox(height: Space.md),
          Row(
            children: [
              stat('Won', r.wins, r.winShare, Palette.win),
              stat('Drawn', r.draws, r.drawShare, Palette.draw),
              stat('Lost', r.losses, r.lossShare, Palette.loss),
            ],
          ),
          const SizedBox(height: Space.sm),
          colourRow('As White', summary.asWhite),
          colourRow('As Black', summary.asBlack),
          const SizedBox(height: Space.md),
          BasisText(
            textKey: const Key('summary-basis-results'),
            'From ${summary.fetched} '
            '${summary.fetched == 1 ? 'game' : 'games'}, '
            '${summary.period.label.toLowerCase()}.',
          ),
        ],
      ),
    );
  }
}
