import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

import 'look.dart';
import 'widgets/motion.dart';

/// The font for reading; titles use [Look.headFont].
const fontFamily = Look.bodyFont;

/// The phone's own bars: dark clock and battery icons, because the page is
/// light, and a bottom bar in the colour of ours.
const systemBars = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: Colors.white,
  systemNavigationBarIconBrightness: Brightness.dark,
);

/// The app's theme, built from [look].
ThemeData knightBuddyTheme() {
  final colors =
      ColorScheme.fromSeed(
        seedColor: look.accent,
        brightness: Brightness.light,
      ).copyWith(
        primary: look.accentBright,
        onPrimary: look.onAccent,
        surface: look.page,
        surfaceContainerLowest: look.page,
        surfaceContainerLow: look.page,
        surfaceContainer: look.card,
        surfaceContainerHigh: look.cardHigh,
        surfaceContainerHighest: look.cardHigh,
        primaryContainer: look.cardHigh,
        onPrimaryContainer: look.text,
        secondaryContainer: look.cardHigh,
        onSecondaryContainer: look.text,
        onSurface: look.text,
        onSurfaceVariant: look.muted,
        outline: look.line,
        outlineVariant: look.line,
      );
  // The title letters come in one, already heavy, weight.
  TextStyle title(double size) => TextStyle(
    fontFamily: Look.headFont,
    fontFamilyFallback: Look.headFallback,
    fontSize: size * Look.headScale,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    height: 1.3,
  );
  final base = ThemeData(
    brightness: Brightness.light,
    fontFamily: fontFamily,
    useMaterial3: true,
  ).textTheme;
  return ThemeData(
    colorScheme: colors,
    // The page itself is drawn by LookBackdrop, behind every screen.
    scaffoldBackgroundColor: Colors.transparent,
    fontFamily: fontFamily,
    textTheme: base
        .copyWith(
          headlineSmall: title(23),
          titleLarge: title(22),
          titleMedium: title(Type.title),
          titleSmall: const TextStyle(
            fontSize: Type.body,
            fontWeight: FontWeight.w800,
            letterSpacing: 0,
            height: 1.3,
          ),
          bodyMedium: const TextStyle(
            fontSize: Type.body,
            letterSpacing: 0,
            height: 1.35,
          ),
          bodySmall: const TextStyle(
            fontSize: Type.caption,
            letterSpacing: 0.1,
            height: 1.3,
          ),
          labelMedium: const TextStyle(
            fontSize: Type.caption,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.2,
            height: 1.2,
          ),
          labelSmall: const TextStyle(
            fontSize: Type.label,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.3,
            height: 1.2,
          ),
        )
        .apply(bodyColor: Palette.text, displayColor: Palette.text),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeSlideTransitionsBuilder(),
        TargetPlatform.linux: FadeSlideTransitionsBuilder(),
        TargetPlatform.windows: FadeSlideTransitionsBuilder(),
        TargetPlatform.macOS: FadeSlideTransitionsBuilder(),
        // iOS keeps the native swipe-back transition.
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    appBarTheme: const AppBarTheme(
      systemOverlayStyle: systemBars,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: look.buttonShape),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: look.text,
        backgroundColor: look.card,
        side: BorderSide(color: look.line, width: 1.5),
        shape: look.buttonShape,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: look.page),
    useMaterial3: true,
  );
}

/// Spacing scale. Everything in the viewer uses these, so the rhythm stays even.
abstract final class Space {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
}

/// Corner radii.
abstract final class Radii {
  static double get sm => look.radiusSm;
  static double get md => look.radiusMd;
  static const double lg = 16;

  /// Cards on the main-menu screens.
  static double get card => look.radiusCard;
}

/// Font sizes used on the game screen.
abstract final class Type {
  static const double label = 11;
  static const double caption = 12;
  static const double body = 14;
  static const double name = 14;
  static const double title = 16;
}

/// Text colours. look_test.dart checks their contrast.
abstract final class Palette {
  static Color get text => look.text;
  static Color get textMuted => look.muted;
  static Color get textDisabled => look.disabled;

  /// Result colours for win / loss / draw chips.
  static Color get win => look.win;
  static Color get loss => look.loss;
  static Color get draw => look.draw;
}

/// Digits of equal width, so scores, ratings and counters do not jiggle.
const tabularFigures = [FontFeature.tabularFigures()];

/// The app's accent colour in its shades. The names are from the green look.
abstract final class Brand {
  static Color get green => look.accent;
  static Color get greenDeep => look.accentDeep;
  static Color get greenLight => look.accentLight;
  static Color get greenBright => look.accentBright;
  static Color get onGreen => look.onAccent;
}

abstract final class Surfaces {
  static Color get page => look.page;
  static Color get card => look.card;
  static Color get bar => look.bar;
}
