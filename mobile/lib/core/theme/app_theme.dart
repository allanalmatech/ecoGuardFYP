import 'package:flutter/material.dart';

import 'tokens.dart';

/// Builds the Material theme. [highContrast] darkens secondary text and
/// borders for people with low vision or a washed-out screen in sunlight.
ThemeData buildTheme({bool highContrast = false}) {
  final soft = highContrast ? Eco.ink : Eco.inkSoft;
  final border = highContrast ? Eco.ink : Eco.lineStrong;
  final scheme = const ColorScheme.light(
    primary: Eco.green,
    onPrimary: Colors.white,
    secondary: Eco.water,
    onSecondary: Colors.white,
    surface: Eco.paper,
    onSurface: Eco.ink,
    error: Eco.laterite,
    onError: Colors.white,
  ).copyWith(outline: border, onSurfaceVariant: soft);

  OutlineInputBorder field(Color c, [double w = 1.5]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Eco.mist,
    fontFamily: Eco.body,
    splashFactory: InkSparkle.splashFactory,
    textTheme: TextTheme(
      displaySmall: EcoText.hero,
      headlineSmall: EcoText.title,
      titleLarge: EcoText.title,
      titleMedium: EcoText.heading,
      bodyLarge: EcoText.body,
      bodyMedium: EcoText.body,
      bodySmall: EcoText.soft.copyWith(color: soft),
      labelLarge: EcoText.label,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Eco.mist,
      foregroundColor: Eco.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: EcoText.heading,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Eco.raised,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: field(border),
      enabledBorder: field(border),
      focusedBorder: field(Eco.water, 3),
      errorBorder: field(Eco.laterite, 2),
      focusedErrorBorder: field(Eco.laterite, 3),
      labelStyle: EcoText.soft.copyWith(color: soft),
      hintStyle: EcoText.soft.copyWith(color: soft),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Eco.ink,
      contentTextStyle: EcoText.body.copyWith(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: const DividerThemeData(color: Eco.line, thickness: 1, space: 1),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
  );
}
