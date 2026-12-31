import 'dart:math' as math;

/// The gaps between the blocks of the portrait game screen.
class ViewerGaps {
  const ViewerGaps({
    required this.evalCoach,
    required this.coachRow,
    required this.rowBoard,
    required this.rowFooter,
  });

  /// Between the eval bar and the coach.
  final double evalCoach;

  /// Between the coach and the opponent's row.
  final double coachRow;

  /// Between a player row and the board (the same above and below).
  final double rowBoard;

  /// Between the bottom player row and the footer.
  final double rowFooter;

  double get total => evalCoach + coachRow + 2 * rowBoard + rowFooter;

  @override
  String toString() =>
      'ViewerGaps(evalCoach: $evalCoach, coachRow: $coachRow, '
      'rowBoard: $rowBoard, rowFooter: $rowFooter)';
}

/// The smallest gaps.
const minViewerGaps = ViewerGaps(
  evalCoach: 8,
  coachRow: 8,
  rowBoard: 12,
  rowFooter: 8,
);

/// The board size and gaps for one screen.
class ViewerMetrics {
  const ViewerMetrics({required this.board, required this.gaps});

  final double board;
  final ViewerGaps gaps;
}

/// Splits the screen's height between the board and the gaps.
///
/// The board has absolute priority: after the fixed blocks (strip, eval bar,
/// coach, two player rows, footer) it takes the full [width]. What is left
/// goes to the gaps, up from their minimum towards their maximum; anything
/// beyond that is air above the footer. Only when even the minimum gaps do not
/// fit does the board give way, shrinking by the shortfall (never below
/// [minBoard]).
ViewerMetrics computeViewerMetrics({
  required double width,
  required double height,
  required double fixed,
  double minBoard = 200,
}) {
  const mins = minViewerGaps;
  const maxs = ViewerGaps(
    evalCoach: 16,
    coachRow: 16,
    rowBoard: 32,
    rowFooter: 40,
  );
  final room = height - fixed; // for the board and the gaps
  final left = room - width; // what the gaps get when the board is full width

  if (left <= mins.total) {
    // Too short: the gaps stay at their minimum and the board shrinks.
    return ViewerMetrics(
      board: math.max(minBoard, room - mins.total),
      gaps: mins,
    );
  }
  final t = ((left - mins.total) / (maxs.total - mins.total)).clamp(0.0, 1.0);
  double lerp(double a, double b) => a + (b - a) * t;
  final gaps = ViewerGaps(
    evalCoach: lerp(mins.evalCoach, maxs.evalCoach),
    coachRow: lerp(mins.coachRow, maxs.coachRow),
    rowBoard: lerp(mins.rowBoard, maxs.rowBoard),
    rowFooter:
        lerp(mins.rowFooter, maxs.rowFooter) + math.max(0.0, left - maxs.total),
  );
  return ViewerMetrics(board: width, gaps: gaps);
}
