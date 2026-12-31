import 'package:material_ui/material_ui.dart';

import '../../widgets/section_card.dart';
import '../../analysis/move_review.dart';
import '../../learning/summary_stats.dart';
import '../../theme.dart';
import '../../widgets/move_badge.dart';
import '../../widgets/move_quality_style.dart';
import '../../look.dart';
import 'summary_parts.dart';

class QualityCard extends StatelessWidget {
  const QualityCard({super.key, required this.summary});

  final TimeClassSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final q = summary.quality;

    if (!summary.hasQuality) {
      return SectionCard(
        key: const Key('summary-quality'),
        title: 'Move quality',
        child: Text(
          'No analyzed games in this period yet. Once the engine has '
          'looked at some of them, you will see your good moves, mistakes '
          'and blunders here.',
          style: theme.textTheme.bodyMedium?.copyWith(color: Palette.textMuted),
        ),
      );
    }

    Widget big(String label, int n, Color color) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '$n',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: color,
                fontFeatures: tabularFigures,
              ),
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: Palette.textMuted,
            ),
          ),
        ],
      ),
    );

    String perGame(int n) => '${summary.perGame(n).toStringAsFixed(1)} a game';

    // Of the moves judged; the rows that are not part of those (missed
    // chances, opening moves) have none.
    String share(int n) {
      final pct = q.total == 0 ? 0.0 : n * 100 / q.total;
      return n > 0 && pct < 1 ? '<1%' : '${pct.round()}%';
    }

    Widget row(String label, int n, MoveMark? mark, {bool part = true}) =>
        Padding(
          padding: const EdgeInsets.only(top: Space.sm),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 18,
                child: mark == null
                    ? const Center(child: ColorDot(bookColor))
                    : ExcludeSemantics(child: MoveBadge(mark, size: 18)),
              ),
              const SizedBox(width: Space.sm),
              Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
              Text(
                '$n',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: tabularFigures,
                ),
              ),
              SizedBox(
                width: 44,
                child: part
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          share(n),
                          maxLines: 1,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontFeatures: tabularFigures,
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: Space.sm),
              SizedBox(
                width: 76,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    perGame(n),
                    maxLines: 1,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Palette.textMuted,
                      fontFeatures: tabularFigures,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

    return SectionCard(
      key: const Key('summary-quality'),
      title: 'Move quality',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              big('Good moves', q.goodMoves, look.win),
              big('Mistakes', q.mistake, look.caution),
              big('Blunders', q.blunder, look.loss),
            ],
          ),
          const SizedBox(height: Space.md),
          SplitBar(
            key: const Key('summary-quality-bar'),
            parts: [
              (q.brilliant, MoveMark.brilliant.color),
              (q.great, MoveMark.great.color),
              (q.best, MoveMark.best.color),
              (q.excellent, MoveMark.excellent.color),
              (q.good, MoveMark.good.color),
              (q.inaccuracy, MoveMark.inaccuracy.color),
              (q.mistake, MoveMark.mistake.color),
              (q.blunder, MoveMark.blunder.color),
            ],
          ),
          const SizedBox(height: Space.sm),
          if (q.brilliant > 0)
            row('Brilliant', q.brilliant, MoveMark.brilliant),
          if (q.great > 0) row('Great', q.great, MoveMark.great),
          row('Best', q.best, MoveMark.best),
          row('Excellent', q.excellent, MoveMark.excellent),
          row('Good', q.good, MoveMark.good),
          row('Inaccuracies', q.inaccuracy, MoveMark.inaccuracy),
          row('Mistakes', q.mistake, MoveMark.mistake),
          row('Blunders', q.blunder, MoveMark.blunder),
          if (q.miss > 0)
            row('Missed chances', q.miss, MoveMark.miss, part: false),
          if (q.book > 0) ...[
            // Muted: opening moves are shown, but they count in nothing above.
            row('Opening moves', q.book, null, part: false),
            Padding(
              key: const Key('summary-book-note'),
              padding: const EdgeInsets.only(top: Space.sm),
              child: Text(
                'Standard opening moves are not counted as good moves or in '
                'the accuracy.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: Palette.textMuted,
                ),
              ),
            ),
          ],
          if (summary.topTags.isNotEmpty) ...[
            const SizedBox(height: Space.md),
            Text(
              'Most common slips',
              style: theme.textTheme.labelMedium?.copyWith(
                color: Palette.textMuted,
              ),
            ),
            const SizedBox(height: Space.xs + 2),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                for (final t in summary.topTags)
                  Container(
                    key: Key('summary-tag-${t.tag.name}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.md,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(Radii.lg),
                    ),
                    child: Text(
                      '${t.tag.label}  ${t.count}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: tabularFigures,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: Space.md),
          BasisText(
            textKey: const Key('summary-basis-quality'),
            'From ${summary.analysed} analyzed '
            '${summary.analysed == 1 ? 'game' : 'games'} '
            '(${summary.movesJudged} of your moves).',
          ),
        ],
      ),
    );
  }
}
