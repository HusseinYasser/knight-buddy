import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/score.dart';
import '../theme.dart';
import '../look.dart';

/// A thin bar showing who is winning, with the score beside it (`+0.46`,
/// `M3`).
///
/// The bar is split between the two colours by winning chances. The side at
/// the bottom of the board ([orientation]) fills from the left, so "my" colour
/// is always on the same side, whichever way the board is flipped.
class EvalBar extends StatelessWidget {
  const EvalBar({
    super.key,
    required this.score,
    required this.orientation,
    this.height = 8,
    this.slot = 16,
  });

  /// Null while the position hasn't been analyzed yet (bar shows 50/50).
  final Score? score;
  final Side orientation;

  /// Thickness of the bar itself, and of the row it sits in.
  final double height;
  final double slot;

  static const _white = Color(0xFFF2F2F2);
  static Color get _black => look.text;

  /// `+0.46`, `-1.20`, `M3`, `-M2`, or `1-0` when the game is over.
  static String format(Score s) {
    if (s.winner != null) return s.display;
    final m = s.mate;
    if (m != null) return m > 0 ? 'M$m' : '-M${-m}';
    return s.display;
  }

  @override
  Widget build(BuildContext context) {
    final mine = orientation == Side.white ? _white : _black;
    final theirs = orientation == Side.white ? _black : _white;
    final share = score?.winProbabilityFor(orientation) ?? 0.5;
    final label = score == null ? '' : format(score!);

    return SizedBox(
      height: slot,
      child: Row(
        children: [
          Expanded(
            child: Container(
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(height / 2),
                border: Border.all(color: look.text, width: 1),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(height / 2),
                child: SizedBox(
                  key: const Key('eval-bar'),
                  height: height,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: share),
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeOut,
                    builder: (_, s, _) => Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: (s * 1000).round().clamp(0, 1000),
                          child: ColoredBox(color: mine),
                        ),
                        Expanded(
                          flex: ((1 - s) * 1000).round().clamp(0, 1000),
                          child: ColoredBox(color: theirs),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              label,
              key: const Key('eval-bar-label'),
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                height: 1.0,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.2,
                color: look.text,
                fontFeatures: tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
