import 'package:flutter/material.dart';

/// Per-app accent colours keep the four apps distinguishable.
abstract final class AppSeeds {
  static const capture = Color(0xFF2E7D6B);
  static const signal = Color(0xFF3949AB);
  static const crowd = Color(0xFFEF6C00);
  static const sleep = Color(0xFF5E35B1);
}

ThemeData buildTheme(Color seed, Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    visualDensity: VisualDensity.standard,
    cardTheme: const CardThemeData(margin: EdgeInsets.symmetric(vertical: 6)),
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: 16),
    ),
  );
}

/// Pure-black, dim-red theme for bedtime / riding: no blue light and
/// minimal OLED emission.
ThemeData buildNightTheme() {
  const red = Color(0xFF8B1A1A);
  final scheme = const ColorScheme.dark(
    primary: red,
    onPrimary: Colors.black,
    secondary: red,
    surface: Colors.black,
    onSurface: Color(0xFF6E1414),
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.black,
    useMaterial3: true,
  );
}
