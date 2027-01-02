import 'package:wmusic/core/models/app_theme_mode.dart';
import 'package:material_ui/material_ui.dart';

/// Material 3 theme built around a blue brand seed.
abstract final class AppTheme {
  /// Brand primary `#0061A4`, matching the launcher icon.
  static const Color seed = Color(0xFF0061A4);

  /// Brand secondary `#9FCAFF`, matching the launcher icon glyph.
  static const Color accent = Color(0xFF9FCAFF);

  static ThemeData light({ColorScheme? colorScheme, Color seedColor = seed}) =>
      _build(Brightness.light, colorScheme, seedColor);

  static ThemeData dark({ColorScheme? colorScheme, Color seedColor = seed}) =>
      _build(Brightness.dark, colorScheme, seedColor);

  /// Translates the stored preference into the mode `MaterialApp` expects.
  static ThemeMode modeOf(AppThemeMode preference) => switch (preference) {
    AppThemeMode.system => ThemeMode.system,
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.dark => ThemeMode.dark,
  };

  static ThemeData _build(
    Brightness brightness,
    ColorScheme? colorScheme,
    Color seedColor,
  ) {
    final scheme =
        colorScheme ??
        ColorScheme.fromSeed(seedColor: seedColor, brightness: brightness);
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: scheme.surfaceTint,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 2,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainer,
        elevation: 3,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      sliderTheme: base.sliderTheme.copyWith(
        trackHeight: 3,
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
      cardTheme: base.cardTheme.copyWith(
        clipBehavior: Clip.antiAlias,
        elevation: 0,
      ),
    );
  }
}
