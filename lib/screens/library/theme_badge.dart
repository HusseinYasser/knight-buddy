import 'package:material_ui/material_ui.dart';

import '../../theme.dart';

/// A small picture for a theme, from the built-in icons.
IconData themeIcon(String name) => switch (name) {
  'hangingPiece' => Icons.pan_tool_alt_outlined,
  'fork' => Icons.call_split_rounded,
  'pin' => Icons.push_pin_outlined,
  'skewer' => Icons.straighten_rounded,
  'discoveredAttack' => Icons.visibility_outlined,
  'deflection' => Icons.alt_route_rounded,
  'attraction' => Icons.my_location_rounded,
  'sacrifice' => Icons.local_fire_department_outlined,
  'trappedPiece' => Icons.lock_outline_rounded,
  'capturingDefender' => Icons.shield_outlined,
  'exposedKing' => Icons.crisis_alert_rounded,
  'quietMove' => Icons.volume_off_outlined,
  'defensiveMove' => Icons.security_rounded,
  'promotion' => Icons.north_rounded,
  'advantage' => Icons.trending_up_rounded,
  'mateIn1' => Icons.looks_one_outlined,
  'mateIn2' => Icons.looks_two_outlined,
  'mateIn3' => Icons.looks_3_outlined,
  'backRankMate' => Icons.view_agenda_outlined,
  'smotheredMate' => Icons.inventory_2_outlined,
  'opening' => Icons.play_circle_outline_rounded,
  'endgame' => Icons.flag_outlined,
  'pawnEndgame' => Icons.arrow_upward_rounded,
  'rookEndgame' => Icons.castle_outlined,
  _ => Icons.extension_outlined,
};

/// A round green badge with the theme's icon.
class ThemeBadge extends StatelessWidget {
  const ThemeBadge({super.key, required this.name, required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Brand.green.withValues(alpha: 0.22),
    ),
    child: Icon(themeIcon(name), size: size * 0.5, color: Brand.greenLight),
  );
}
