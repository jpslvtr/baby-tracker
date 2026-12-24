import 'package:flutter/material.dart';

// One scale of grays, so that color is left to mean something: an entry's
// type, a line on a graph, or whether something worked.
const background = Color(0xFF111111);
const surface = Color(0xFF1A1A1A);
const foreground = Color(0xFFEEEEEE);
const mutedText = Color(0xFFAAAAAA);
const faintText = Color(0xFF888888);
const disabledText = Color(0xFF555555);
const borderColor = Color(0xFF333333);
const successColor = Color(0xFF6CC070);
const errorColor = Color(0xFFFF6B6B);

const monospaceFont = 'Menlo';

const _titleStyle = TextStyle(
  fontSize: 18,
  fontWeight: FontWeight.w600,
  letterSpacing: -0.3,
  color: foreground,
);

OutlineInputBorder _inputOutline(Color color) => OutlineInputBorder(
  borderRadius: BorderRadius.zero,
  borderSide: BorderSide(color: color),
);

const _square = RoundedRectangleBorder(side: BorderSide(color: borderColor));

final appTheme = ThemeData(
  textTheme: const TextTheme(
    titleLarge: _titleStyle,
    titleMedium: TextStyle(letterSpacing: 0, height: 1.2),
    bodyLarge: TextStyle(letterSpacing: 0, height: 1.2),
    bodyMedium: TextStyle(letterSpacing: 0, height: 1.4),
    labelLarge: TextStyle(letterSpacing: 0, height: 1.2),
  ),
  colorScheme: const ColorScheme.dark(
    primary: foreground,
    onPrimary: background,
    secondary: foreground,
    onSecondary: background,
    surface: background,
    onSurface: foreground,
    error: errorColor,
  ),
  scaffoldBackgroundColor: background,
  appBarTheme: const AppBarTheme(
    backgroundColor: background,
    scrolledUnderElevation: 0,
    titleTextStyle: _titleStyle,
  ),
  dialogTheme: const DialogThemeData(
    backgroundColor: background,
    shape: _square,
    titleTextStyle: _titleStyle,
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: surface,
    shape: _square,
  ),
  popupMenuTheme: const PopupMenuThemeData(color: surface, shape: _square),
  snackBarTheme: const SnackBarThemeData(
    backgroundColor: foreground,
    contentTextStyle: TextStyle(fontSize: 14, color: background),
  ),
  dividerTheme: const DividerThemeData(color: borderColor, thickness: 1),
  inputDecorationTheme: InputDecorationTheme(
    isDense: true,
    hintStyle: const TextStyle(color: faintText),
    contentPadding: const EdgeInsets.all(13),
    border: _inputOutline(borderColor),
    enabledBorder: _inputOutline(borderColor),
    focusedBorder: _inputOutline(foreground),
  ),
);
