import 'dart:ui' show Color;

/// Brand colour presets used as the Material 3 seed colour.
///
/// The first entry matches the launcher icon palette (primary `#0061A4`,
/// secondary `#9FCAFF`) and stays the default until the user picks another one.
enum ThemeSeed {
  brand('品牌蓝', 0xFF0061A4),
  indigo('靛紫', 0xFF6750A4),
  teal('青绿', 0xFF006A6A),
  green('森绿', 0xFF386A20),
  amber('琥珀', 0xFF7D5700),
  rose('玫红', 0xFFB3276B);

  const ThemeSeed(this.label, this.colorValue);

  /// Chinese label shown in the theme colour picker.
  final String label;

  /// ARGB value stored in preferences and fed to `ColorScheme.fromSeed`.
  final int colorValue;

  Color get color => Color(colorValue);

  /// Preference key inside `SharedPreferences`.
  static const String storageKey = 'settings_theme_seed_v1';

  /// Reads a stored preference, falling back to [ThemeSeed.brand].
  static ThemeSeed fromStorage(String? raw) =>
      values.firstWhere((seed) => seed.name == raw, orElse: () => brand);
}
