import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../analysis/move_review.dart';
import '../data/app_session.dart';
import '../learning/game_profile.dart';
import '../learning/summary_stats.dart';
import '../models/chesscom_game.dart' show GameOutcome;
import '../models/chesscom_stats.dart';
import '../models/parsed_game.dart';
import '../services/chesscom_client.dart';
import '../theme.dart';
import '../widgets/accuracy_chart.dart';
import '../widgets/catch_up_scope.dart';
import '../widgets/coach_avatar.dart';
import '../widgets/motion.dart';
import '../widgets/move_badge.dart';
import '../widgets/move_quality_style.dart';
import '../widgets/skeleton.dart';
import '../widgets/time_control_icons.dart';
import 'open_game.dart';
import '../look.dart';

/// Opens the summary of [kind] (rapid, blitz or bullet).
Future<void> openTimeClassSummary(
  BuildContext context,
  TimeControlKind kind, {
  ChessComStats? stats,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => TimeClassSummaryScreen(initial: kind, stats: stats),
  ),
);

/// How the user plays one time class: results, the quality of their moves and
/// their accuracy over time.
///
/// The numbers have two bases and the screen says which is which:
/// * results come from every game of the class the app has seen;
/// * move quality and accuracy come only from the games the engine analysed.
class TimeClassSummaryScreen extends StatefulWidget {
  const TimeClassSummaryScreen({
    super.key,
    this.initial = TimeControlKind.rapid,
    this.stats,
  });

  final TimeControlKind initial;

  /// The current ratings, when Home has them.
  final ChessComStats? stats;

  @override
  State<TimeClassSummaryScreen> createState() => _TimeClassSummaryState();
}

class _TimeClassSummaryState extends State<TimeClassSummaryScreen> {
  late TimeControlKind _kind = widget.initial;
  SummaryPeriod _period = SummaryPeriod.last20;
  int? _selected;
  bool _opening = false;

  void _setKind(TimeControlKind kind) => setState(() {
    _kind = kind;
    _selected = null;
  });

  void _setPeriod(SummaryPeriod period) => setState(() {
    _period = period;
    _selected = null;
  });

  int? _rating(TimeClassSummary summary) {
    final s = widget.stats;
    final live = switch (_kind) {
      TimeControlKind.rapid => s?.rapid,
      TimeControlKind.blitz => s?.blitz,
      TimeControlKind.bullet => s?.bullet,
    };
    return live ?? summary.ratingNow;
  }

  /// Looks for new games, silently: the pull does not wait for the analysis.
  Future<void> _refresh() async {
    unawaited(CatchUpScope.maybeOf(context)?.start(force: true));
  }

  /// Opens the analysed game in the viewer: from the saved PGN when there is
  /// one, else from chess.com's recent games.
  Future<void> _openGame(AppSession session, GameProfile game) async {
    if (_opening) return;
    _opening = true;
    final messenger = ScaffoldMessenger.of(context);
    try {
      var pgn = game.pgn;
      final user = session.username;
      if (pgn == null && user != null) {
        final recent = await session.client.fetchRecentGames(user);
        for (final g in recent) {
          if (g.url == game.id) pgn = g.pgn;
        }
      }
      if (!mounted) return;
      if (pgn == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text("Couldn't load this game.")),
        );
        return;
      }
      final parsed = ParsedGame.fromPgn(pgn);
      await openGameViewer(
        context,
        fromChessCom: true,
        game: parsed,
        pgn: pgn,
        orientation: game.color,
        profileLoader: session.client.fetchProfile,
      );
    } on ChessComException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } on FormatException {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't open this game.")),
      );
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final store = session.profile;
    return Scaffold(
      key: const Key('summary-screen'),
      appBar: AppBar(title: const Text('Your games')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListenableBuilder(
                listenable: store,
                builder: (context, _) {
                  if (session.username == null) return const _NoAccount();
                  if (!store.loaded) return const _SummarySkeleton();
                  final summary = summarize(
                    index: store.index,
                    analysed: store.games,
                    timeClass: _kind.name,
                    period: _period,
                  );
                  final picked = _selected;
                  final point =
                      picked != null && picked < summary.accuracy.points.length
                      ? summary.accuracy.points[picked]
                      : null;
                  final children = <Widget>[
                    _KindSwitcher(kind: _kind, onChanged: _setKind),
                    _Header(
                      kind: _kind,
                      rating: _rating(summary),
                      period: _period,
                      onPeriod: _setPeriod,
                    ),
                    if (!summary.hasResults)
                      _EmptyClass(kind: _kind)
                    else ...[
                      _ResultsCard(summary: summary),
                      _QualityCard(summary: summary),
                      _AccuracyCard(
                        summary: summary,
                        selected: _selected,
                        onSelect: (i) => setState(() => _selected = i),
                        onOpen: point == null
                            ? null
                            : () {
                                final g = store.games.firstWhere(
                                  (g) => g.id == point.gameId,
                                );
                                _openGame(session, g);
                              },
                      ),
                    ],
                  ];
                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView.separated(
                      key: const Key('summary-list'),
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                        Space.lg,
                        Space.sm,
                        Space.lg,
                        Space.xl,
                      ),
                      itemCount: children.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: Space.md),
                      itemBuilder: (_, i) => children[i],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _title(TimeControlKind k) => switch (k) {
  TimeControlKind.rapid => 'Rapid',
  TimeControlKind.blitz => 'Blitz',
  TimeControlKind.bullet => 'Bullet',
};

String _percent(double share) => '${(share * 100).round()}%';

class _Card extends StatelessWidget {
  const _Card({super.key, this.title, this.trailing, required this.child});

  final String? title;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.lg),
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainer,
        shape: look.cardShape,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    title!.toUpperCase(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Palette.textMuted,
                      letterSpacing: 1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: Space.md),
          ],
          child,
        ],
      ),
    );
  }
}

/// Rapid | Blitz | Bullet, switching in place.
class _KindSwitcher extends StatelessWidget {
  const _KindSwitcher({required this.kind, required this.onChanged});

  final TimeControlKind kind;
  final ValueChanged<TimeControlKind> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        for (final k in TimeControlKind.values) ...[
          if (k != TimeControlKind.values.first)
            const SizedBox(width: Space.sm),
          Expanded(
            child: Semantics(
              button: true,
              selected: k == kind,
              label: _title(k),
              child: GestureDetector(
                key: Key('summary-tab-${k.name}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(k),
                child: AnimatedContainer(
                  duration: motionReduced(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: Space.md),
                  decoration: BoxDecoration(
                    color: k == kind
                        ? Brand.green
                        : theme.colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(Radii.card),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TimeControlIcon(k, size: 22),
                      const SizedBox(width: Space.sm),
                      Flexible(
                        child: Text(
                          _title(k),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: k == kind ? Brand.onGreen : Palette.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The class, its current rating, and the period chips.
class _Header extends StatelessWidget {
  const _Header({
    required this.kind,
    required this.rating,
    required this.period,
    required this.onPeriod,
  });

  final TimeControlKind kind;
  final int? rating;
  final SummaryPeriod period;
  final ValueChanged<SummaryPeriod> onPeriod;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            TimeControlIcon(kind, size: 44),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _title(kind),
                    key: const Key('summary-title'),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    rating == null ? 'No rating yet' : 'Rating $rating',
                    key: const Key('summary-rating'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Palette.textMuted,
                      fontFeatures: tabularFigures,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final p in SummaryPeriod.values)
              ChoiceChip(
                key: Key('summary-period-${p.name}'),
                label: Text(p.label),
                selected: p == period,
                showCheckmark: false,
                selectedColor: Brand.green,
                labelStyle: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: Type.caption + 1,
                  fontWeight: FontWeight.w600,
                  color: p == period ? Brand.onGreen : Palette.text,
                ),
                side: BorderSide.none,
                backgroundColor: theme.colorScheme.surfaceContainer,
                onSelected: (_) => onPeriod(p),
              ),
          ],
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);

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
class _SplitBar extends StatelessWidget {
  const _SplitBar({super.key, required this.parts});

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

class _ResultsCard extends StatelessWidget {
  const _ResultsCard({required this.summary});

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
              _Dot(color),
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
              _percent(share),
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
                    '(${_percent(c.winShare)} wins)',
                    maxLines: 2,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFeatures: tabularFigures,
                    ),
                  ),
          ),
        ],
      ),
    );

    return _Card(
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
          _SplitBar(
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
          _BasisText(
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

class _BasisText extends StatelessWidget {
  const _BasisText(this.text, {required this.textKey});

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

class _QualityCard extends StatelessWidget {
  const _QualityCard({required this.summary});

  final TimeClassSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final q = summary.quality;

    if (!summary.hasQuality) {
      return _Card(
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
                    ? const Center(child: _Dot(bookColor))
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

    return _Card(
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
          _SplitBar(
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
          _BasisText(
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

class _AccuracyCard extends StatelessWidget {
  const _AccuracyCard({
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
      return _Card(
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
    return _Card(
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
          _BasisText(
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

class _EmptyClass extends StatelessWidget {
  const _EmptyClass({required this.kind});

  final TimeControlKind kind;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Card(
      key: const Key('summary-empty-class'),
      child: Column(
        children: [
          const CoachAvatar(size: 96),
          const SizedBox(height: Space.md),
          Text(
            'No ${_title(kind).toLowerCase()} games yet',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Space.sm),
          Text(
            'Play some ${_title(kind).toLowerCase()} games on chess.com, '
            'or pick another period. They show up here after the next '
            'refresh.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: Palette.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoAccount extends StatelessWidget {
  const _NoAccount();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      key: const Key('summary-no-account'),
      padding: const EdgeInsets.all(Space.xl),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CoachAvatar(size: 110),
            const SizedBox(height: Space.lg),
            Text(
              'Connect your chess.com account',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: Space.sm),
            Text(
              'The summaries are built from your own games. Connect your '
              'account in More to see them.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: Palette.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummarySkeleton extends StatelessWidget {
  const _SummarySkeleton();

  @override
  Widget build(BuildContext context) => ListView(
    key: const Key('summary-skeleton'),
    physics: const NeverScrollableScrollPhysics(),
    padding: const EdgeInsets.all(Space.lg),
    children: [
      Skeleton(height: 48, radius: Radii.card),
      SizedBox(height: Space.lg),
      Skeleton(height: 44, width: 180),
      SizedBox(height: Space.lg),
      Skeleton(height: 190, radius: Radii.card),
      SizedBox(height: Space.md),
      Skeleton(height: 230, radius: Radii.card),
      SizedBox(height: Space.md),
      Skeleton(height: 260, radius: Radii.card),
    ],
  );
}
