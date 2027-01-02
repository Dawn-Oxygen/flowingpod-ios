import 'package:wmusic/features/shell/app_shell.dart';
import 'package:wmusic/state/settings_controller.dart';
import 'package:wmusic/theme/app_theme.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Root widget of Wmusic.
class WmusicApp extends ConsumerWidget {
  const WmusicApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(dynamicColorProvider)) return _buildApp(ref);

    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) => _buildApp(
        ref,
        lightColorScheme: lightDynamic?.harmonized(),
        darkColorScheme: darkDynamic?.harmonized(),
      ),
    );
  }

  Widget _buildApp(
    WidgetRef ref, {
    ColorScheme? lightColorScheme,
    ColorScheme? darkColorScheme,
  }) => MaterialApp(
    title: 'Wmusic',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(
      colorScheme: lightColorScheme,
      seedColor: ref.watch(themeSeedProvider).color,
    ),
    darkTheme: AppTheme.dark(
      colorScheme: darkColorScheme,
      seedColor: ref.watch(themeSeedProvider).color,
    ),
    themeMode: AppTheme.modeOf(ref.watch(themeModeProvider)),
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: const AppShell(),
  );
}
