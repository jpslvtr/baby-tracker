import 'package:flutter/material.dart';

const accent = Color(0xFF4A90E2);
const cardColor = Color(0xFF2A2A2A);
const mutedText = Color(0xFFAAAAAA);

final appTheme = ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: accent,
    brightness: Brightness.dark,
    primary: accent,
    onPrimary: Colors.white,
    surface: const Color(0xFF1E1E1E),
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: Color(0xFF1E1E1E),
    centerTitle: true,
  ),
  cardTheme: const CardThemeData(
    color: cardColor,
    margin: EdgeInsets.symmetric(vertical: 5),
  ),
  inputDecorationTheme: const InputDecorationTheme(
    border: OutlineInputBorder(),
    filled: true,
    fillColor: Color(0xFF262626),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
  ),
);
