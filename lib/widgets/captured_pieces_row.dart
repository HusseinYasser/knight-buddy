import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'piece_style.dart';
import '../look.dart';

/// The pieces a player has captured, with their material lead (`+3`) after
/// them.
///
/// Everything has a fixed size: the icons are always [icon] dp, and the `+N`
/// has a slot reserved whether or not it shows. When many pieces are captured
/// they overlap more, like chess.com's, instead of shrinking or wrapping.
class CapturedPiecesRow extends StatelessWidget {
  const CapturedPiecesRow({
    super.key,
    required this.pieces,
    required this.pieceColor,
    this.advantage = 0,
  });

  /// Captured roles, already sorted cheapest first.
  final List<Role> pieces;

  /// Colour of the captured pieces (the opponent's colour).
  final Side pieceColor;

  /// Pawns' worth of material the player is ahead by; hidden when 0.
  final int advantage;

  static const double height = 20;
  static const double icon = 17;

  /// Room kept for the `+N`, shown or not.
  static const double advantageSlot = 30;

  /// Distance between the left edges of neighbouring icons: of one type, and
  /// at the start of the next type.
  static const double _sameStep = 9;
  static const double _nextStep = 19;
  static const double _minStep = 3;
  static const double _pillPadding = 4;

  @override
  Widget build(BuildContext context) {
    final roles = pieces;
    final light = pieceColor == Side.black;

    return SizedBox(
      key: const Key('captured-row'),
      height: height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final room = constraints.maxWidth - advantageSlot - 2 * _pillPadding;
          // Natural offsets: same-type pieces overlap, a new type gets a gap.
          final steps = <double>[
            for (var i = 1; i < roles.length; i++)
              roles[i] == roles[i - 1] ? _sameStep : _nextStep,
          ];
          final natural = steps.fold<double>(0, (a, b) => a + b) + icon;
          // Too wide: tighten every step by the same factor, but never change
          // the icon size.
          final squeeze = roles.length < 2 || natural <= room
              ? 1.0
              : math.max(
                  (room - icon) / (natural - icon),
                  _minStep / _sameStep,
                );
          var x = 0.0;
          final lefts = <double>[
            for (var i = 0; i < roles.length; i++)
              i == 0 ? 0.0 : (x += steps[i - 1] * squeeze),
          ];
          final width = roles.isEmpty ? 0.0 : lefts.last + icon;

          return Row(
            children: [
              if (roles.isNotEmpty)
                Container(
                  key: const Key('captured-pieces'),
                  padding: const EdgeInsets.symmetric(horizontal: _pillPadding),
                  decoration: BoxDecoration(
                    // White pieces fade into the paper, so they get a darker
                    // backing.
                    color: light ? null : look.muted,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: SizedBox(
                    width: width,
                    height: icon,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (var i = 0; i < roles.length; i++)
                          Positioned(
                            left: lefts[i],
                            child: Image(
                              key: Key('captured-${roles[i].name}'),
                              image: _asset(roles[i]),
                              width: icon,
                              height: icon,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(width: Space.xs),
              SizedBox(
                width: advantageSlot - Space.xs,
                child: advantage > 0
                    ? Text(
                        '+$advantage',
                        key: const Key('material-advantage'),
                        maxLines: 1,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: Palette.textMuted,
                              fontFeatures: tabularFigures,
                            ),
                      )
                    : null,
              ),
            ],
          );
        },
      ),
    );
  }

  AssetImage _asset(Role role) {
    final kind = PieceKind.values.firstWhere(
      (k) => k.side == pieceColor && k.role == role,
    );
    return pieceSetNotifier.value.assets[kind]!;
  }
}
