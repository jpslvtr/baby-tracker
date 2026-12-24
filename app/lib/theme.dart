import 'package:flutter/material.dart';

const monospaceFont = 'Menlo';

/// An entry type keeps its color in the list and on the graphs.
abstract final class EntryColors {
  static const breastMilk = Color(0xFF4CAF50);
  static const formula = Color(0xFF2196F3);
  static const mixedDiaper = Color(0xFFFF9800);
  static const pump = Color(0xFFE91E63);
  static const sleep = Color(0xFF00897B);
}

const corners = BorderRadius.all(Radius.circular(8));

/// Mostly grays, so that color is left to mean something: an entry's type, a
/// line on a graph, or whether something worked.
class Palette extends ThemeExtension<Palette> {
  const Palette._({
    required this.background,
    required this.surface,
    required this.foreground,
    required this.mutedText,
    required this.faintText,
    required this.disabledText,
    required this.border,
    required this.success,
    required this.error,
    required this.yellow,
  });

  static const dark = Palette._(
    background: Color(0xFF1B1B1B),
    surface: Color(0xFF242424),
    foreground: Color(0xFFEEEEEE),
    mutedText: Color(0xFFB0B0B0),
    faintText: Color(0xFF8E8E8E),
    disabledText: Color(0xFF5C5C5C),
    border: Color(0xFF3A3A3A),
    success: Color(0xFF6CC070),
    error: Color(0xFFFF6B6B),
    yellow: Color(0xFFFFEB3B),
  );

  static const light = Palette._(
    background: Color(0xFFFFFFFF),
    surface: Color(0xFFF5F5F5),
    foreground: Color(0xFF1B1B1B),
    mutedText: Color(0xFF555555),
    faintText: Color(0xFF737373),
    disabledText: Color(0xFFB0B0B0),
    border: Color(0xFFDDDDDD),
    success: Color(0xFF2E7D32),
    error: Color(0xFFC62828),
    // Bright yellow cannot be seen on white.
    yellow: Color(0xFFC9A400),
  );

  final Color background;
  final Color surface;
  final Color foreground;
  final Color mutedText;
  final Color faintText;
  final Color disabledText;
  final Color border;
  final Color success;
  final Color error;
  final Color yellow;

  BoxDecoration get box => outline(border);

  BoxDecoration outline(Color color) => BoxDecoration(
    border: Border.all(color: color),
    borderRadius: corners,
  );

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) =>
      t < 0.5 || other == null ? this : other;
}

extension PaletteOf on BuildContext {
  Palette get colors => Theme.of(this).extension<Palette>()!;
}

final lightTheme = _theme(Palette.light, const ColorScheme.light());
final darkTheme = _theme(Palette.dark, const ColorScheme.dark());

ThemeData _theme(Palette colors, ColorScheme base) {
  final titleStyle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
    color: colors.foreground,
  );
  final outlined = RoundedRectangleBorder(
    side: BorderSide(color: colors.border),
    borderRadius: const BorderRadius.all(Radius.circular(12)),
  );
  OutlineInputBorder inputOutline(Color color) => OutlineInputBorder(
    borderRadius: corners,
    borderSide: BorderSide(color: color),
  );

  return ThemeData(
    extensions: [colors],
    textTheme: TextTheme(
      titleLarge: titleStyle,
      titleMedium: const TextStyle(letterSpacing: 0, height: 1.2),
      bodyLarge: const TextStyle(letterSpacing: 0, height: 1.2),
      bodyMedium: const TextStyle(letterSpacing: 0, height: 1.4),
      labelLarge: const TextStyle(letterSpacing: 0, height: 1.2),
    ),
    colorScheme: base.copyWith(
      primary: colors.foreground,
      onPrimary: colors.background,
      secondary: colors.foreground,
      onSecondary: colors.background,
      surface: colors.background,
      onSurface: colors.foreground,
      error: colors.error,
    ),
    scaffoldBackgroundColor: colors.background,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.background,
      scrolledUnderElevation: 0,
      titleTextStyle: titleStyle,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 60,
      elevation: 0,
      backgroundColor: colors.background,
      indicatorColor: Colors.transparent,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? colors.foreground
              : colors.faintText,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: colors.foreground,
              )
            : TextStyle(fontSize: 11, color: colors.faintText),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.background,
      shape: outlined,
      titleTextStyle: titleStyle,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.border),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(color: colors.surface, shape: outlined),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: colors.foreground,
      contentTextStyle: TextStyle(fontSize: 14, color: colors.background),
    ),
    dividerTheme: DividerThemeData(color: colors.border, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      hintStyle: TextStyle(color: colors.faintText),
      contentPadding: const EdgeInsets.all(13),
      border: inputOutline(colors.border),
      enabledBorder: inputOutline(colors.border),
      focusedBorder: inputOutline(colors.foreground),
    ),
  );
}
