import 'package:flutter/material.dart';

// The website's colors, from styles.css.
const background = Color(0xFF1E1E1E);
const panelColor = Color(0xFF2A2A2A);
const cardColor = Color(0xFF333333);
const foreground = Color(0xFFEEEEEE);
const mutedText = Color(0xFFAAAAAA);
const faintText = Color(0xFF888888);
const labelColor = Color(0xFFCCCCCC);
const borderColor = Color(0xFF3A3A3A);
const inputColor = Color(0xFF262626);
const inputBorder = Color(0xFF555555);
const accent = Color(0xFF4A90E2);
const accentLight = Color(0xFF5A9FD4);
const accentBackground = Color(0xFF1C2E3F);
const errorText = Color(0xFFFF6B6B);

const buttonFont = '.AppleSystemUIFont';
const monospaceFont = 'Menlo';

OutlineInputBorder _inputOutline(Color color) => OutlineInputBorder(
  borderRadius: BorderRadius.zero,
  borderSide: BorderSide(color: color),
);

// Material spaces letters and lines out more than browsers do.
const _tight = TextStyle(letterSpacing: 0, height: 1.2);

const _square = RoundedRectangleBorder(
  side: BorderSide(color: borderColor, width: 2),
);

final appTheme = ThemeData(
  fontFamily: 'Arial',
  textTheme: const TextTheme(
    titleLarge: _tight,
    titleMedium: _tight,
    bodyLarge: _tight,
    bodyMedium: _tight,
    labelLarge: _tight,
  ),
  colorScheme: ColorScheme.fromSeed(
    seedColor: accent,
    brightness: Brightness.dark,
    primary: accent,
    onPrimary: Colors.white,
    surface: background,
    onSurface: foreground,
    error: errorText,
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: background,
    scrolledUnderElevation: 0,
    titleTextStyle: TextStyle(
      fontFamily: 'Arial',
      fontSize: 20,
      fontWeight: FontWeight.bold,
      color: foreground,
    ),
  ),
  dialogTheme: const DialogThemeData(
    backgroundColor: background,
    shape: _square,
    titleTextStyle: TextStyle(
      fontFamily: 'Arial',
      fontSize: 18,
      fontWeight: FontWeight.bold,
      color: foreground,
    ),
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: panelColor,
    shape: _square,
  ),
  popupMenuTheme: const PopupMenuThemeData(color: cardColor),
  dividerTheme: const DividerThemeData(color: borderColor, thickness: 2),
  inputDecorationTheme: InputDecorationTheme(
    isDense: true,
    filled: true,
    fillColor: inputColor,
    hintStyle: const TextStyle(color: faintText),
    contentPadding: const EdgeInsets.all(13),
    border: _inputOutline(inputBorder),
    enabledBorder: _inputOutline(inputBorder),
    focusedBorder: _inputOutline(accent),
  ),
);
