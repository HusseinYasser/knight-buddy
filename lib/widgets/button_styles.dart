import 'package:material_ui/material_ui.dart';

import '../look.dart';
import '../theme.dart';

/// The button for what to do next: filled, as wide as it can be unless [width]
/// is given.
ButtonStyle mainButtonStyle({
  required double height,
  double width = double.infinity,
}) => FilledButton.styleFrom(
  backgroundColor: Brand.green,
  foregroundColor: Brand.onGreen,
  minimumSize: Size(width, height),
  shape: look.buttonShape,
  textStyle: TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w700,
  ),
);

/// The button for the other choices: only an outline.
ButtonStyle quietButtonStyle({
  required double height,
  double width = double.infinity,
}) => OutlinedButton.styleFrom(
  foregroundColor: Palette.text,
  minimumSize: Size(width, height),
  side: BorderSide(color: look.line),
  shape: look.buttonShape,
  textStyle: TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
  ),
);
