import 'package:material_ui/material_ui.dart';

import '../../analysis/game_analysis_controller.dart';
import '../../widgets/next_flag_button.dart';
import '../../widgets/review_navigator.dart';
import 'review_bar.dart';

/// The bar in the game: Options, a big "next mistake" button ("Try again" when
/// the analysis failed) and the back/forward arrows. Long-pressing an arrow jumps to the first/last move.
class ReviewToolbar extends StatelessWidget {
  const ReviewToolbar({
    super.key,
    required this.analysis,
    required this.filter,
    required this.flagged,
    required this.index,
    required this.last,
    required this.isPuzzle,
    required this.onGoTo,
    required this.onOptions,
    required this.onTakeaway,
  });

  final GameAnalysisController analysis;
  final ReviewFilter filter;

  /// The half-moves the big button visits.
  final List<int> flagged;

  /// The half-move on the board, of [last].
  final int index;
  final int last;
  final bool isPuzzle;
  final ValueChanged<int> onGoTo;
  final VoidCallback onOptions;
  final VoidCallback onTakeaway;

  @override
  Widget build(BuildContext context) {
    final later = flagged.where((i) => i > index);
    final atEnd = index >= last;
    // Nothing left to visit: the review ends with the coach's lesson.
    final takeaway =
        later.isEmpty &&
        filter == ReviewFilter.mistakes &&
        !isPuzzle &&
        analysis.status == AnalysisStatus.done &&
        analysis.isSettled;
    final failed = analysis.status == AnalysisStatus.failed;
    return ReviewBar(
      children: [
        Expanded(
          flex: 3,
          child: ReviewBarButton(
            key: const Key('options'),
            icon: Icons.tune_rounded,
            label: 'Options',
            onTap: onOptions,
          ),
        ),
        Expanded(
          flex: 7,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            child: NextFlagButton(
              key: const Key('next-flag'),
              label: failed
                  ? 'Try again'
                  : takeaway
                  ? 'Game takeaway'
                  : filter.nextLabel,
              icon: failed
                  ? Icons.refresh_rounded
                  : takeaway
                  ? Icons.lightbulb_rounded
                  : Icons.flag_rounded,
              counter: flagCounterText(
                filter: filter,
                total: flagged.length,
                position: flagged.where((i) => i <= index).length,
                analyzing: analysis.status == AnalysisStatus.running,
                failed: failed,
              ),
              onPressed: failed
                  ? analysis.retry
                  : takeaway
                  ? onTakeaway
                  : later.isEmpty
                  ? null
                  : () => onGoTo(later.first),
            ),
          ),
        ),
        Expanded(
          flex: 3,
          child: ReviewBarButton(
            key: const Key('prev'),
            icon: Icons.arrow_back_ios_new_rounded,
            label: 'Back',
            onTap: index > 0 ? () => onGoTo(index - 1) : null,
            onLongPress: index > 0 ? () => onGoTo(0) : null,
          ),
        ),
        Expanded(
          flex: 3,
          child: ReviewBarButton(
            key: const Key('next'),
            icon: Icons.arrow_forward_ios_rounded,
            label: 'Forward',
            onTap: atEnd ? null : () => onGoTo(index + 1),
            onLongPress: atEnd ? null : () => onGoTo(last),
          ),
        ),
      ],
    );
  }
}
