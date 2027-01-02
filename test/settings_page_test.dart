import 'package:wmusic/core/api/netease_client.dart';
import 'package:wmusic/core/models/app_theme_mode.dart';
import 'package:wmusic/core/models/equalizer_capabilities.dart';
import 'package:wmusic/core/models/equalizer_curve.dart';
import 'package:wmusic/core/models/theme_seed.dart';
import 'package:wmusic/core/utils/storage_paths.dart';
import 'package:wmusic/data/repositories/settings_repository.dart';
import 'package:wmusic/data/services/audio_cache.dart';
import 'package:wmusic/data/services/audio_effects.dart';
import 'package:wmusic/features/profile/profile_page.dart';
import 'package:wmusic/features/settings/about_page.dart';
import 'package:wmusic/features/settings/settings_page.dart';
import 'package:wmusic/state/providers.dart';
import 'package:wmusic/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Records effect requests without touching the playback engine.
class _FakeEffects implements AudioEffects {
  bool volumeLevelingEnabled = false;

  @override
  Future<EqualizerCapabilities> loadCapabilities() async =>
      EqualizerCapabilities.reference;

  @override
  Future<void> setEqualizerCurve(
    EqualizerCurve curve, {
    double preampDecibels = 0,
  }) async {}

  @override
  Future<void> setEqualizerEnabled(bool enabled) async {}

  @override
  Future<void> setLoudnessEnabled(bool enabled) async {}

  @override
  Future<void> setLoudnessGain(double gainDecibels) async {}

  @override
  Future<void> setVolumeLevelingEnabled(bool enabled) async {
    volumeLevelingEnabled = enabled;
  }
}

/// Cache that reports in-memory usage, keeping real file I/O out of widget
/// tests (fake async does not complete dart:io futures).
class _FakeCache extends AudioCache {
  _FakeCache(super.prefs, this.usedBytes);

  int usedBytes;
  bool cleared = false;

  @override
  Future<int> usage() async => usedBytes;

  @override
  Future<void> clear() async {
    cleared = true;
    usedBytes = 0;
  }
}

/// Signed-out NetEase client, so the profile's NetEase card needs no network.
late NeteaseClient _netease;
late _FakeEffects _effects;

Future<SharedPreferences> _freshPrefs() async {
  SharedPreferences.setMockInitialValues({});
  return SharedPreferences.getInstance();
}

Widget _wrap(SharedPreferences prefs, Widget home) => ProviderScope(
  overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    audioEffectsProvider.overrideWithValue(_effects),
    neteaseClientProvider.overrideWithValue(_netease),
    packageInfoProvider.overrideWithValue(
      PackageInfo(
        appName: 'Wmusic',
        packageName: 'thirhythm.wmusic',
        version: '1.4.2',
        buildNumber: '7',
      ),
    ),
  ],
  child: MaterialApp(home: home),
);

/// The brightness the settings dropdown currently shows.
AppThemeMode? _themeDropdownValue(WidgetTester tester) => tester
    .widget<DropdownButton<AppThemeMode>>(
      find.byType(DropdownButton<AppThemeMode>),
    )
    .value;

Future<void> _openCategory(WidgetTester tester, String title) async {
  await tester.tap(find.text(title).first);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    _netease = await NeteaseClient.create(prefs);
    _effects = _FakeEffects();
  });

  test('a stored brightness falls back to the system when unknown', () {
    expect(AppThemeMode.fromStorage(null), AppThemeMode.system);
    expect(AppThemeMode.fromStorage('dark'), AppThemeMode.dark);
    expect(AppThemeMode.fromStorage('sepia'), AppThemeMode.system);
    expect(AppTheme.modeOf(AppThemeMode.light), ThemeMode.light);
    expect(AppTheme.modeOf(AppThemeMode.system), ThemeMode.system);
  });

  testWidgets('the auto open player switch defaults to off and is persisted', (
    tester,
  ) async {
    final prefs = await _freshPrefs();
    await tester.pumpWidget(_wrap(prefs, const SettingsPage()));
    await tester.pumpAndSettle();
    await _openCategory(tester, '播放');

    final switchTile = find.widgetWithText(SwitchListTile, '点击曲目后自动打开播放器');
    expect(tester.widget<SwitchListTile>(switchTile).value, isFalse);

    await tester.tap(switchTile);
    await tester.pumpAndSettle();

    expect(tester.widget<SwitchListTile>(switchTile).value, isTrue);
    expect(SettingsRepository(prefs).loadAutoOpenPlayer(), isTrue);

    // A fresh provider container reads the stored value back.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_wrap(prefs, const SettingsPage()));
    await tester.pumpAndSettle();
    await _openCategory(tester, '播放');

    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, '点击曲目后自动打开播放器'),
          )
          .value,
      isTrue,
    );
  });

  testWidgets('动态取色 defaults to off and is persisted', (tester) async {
    final prefs = await _freshPrefs();
    await tester.pumpWidget(_wrap(prefs, const SettingsPage()));
    await tester.pumpAndSettle();
    await _openCategory(tester, '显示');

    final switchTile = find.widgetWithText(SwitchListTile, '动态取色');
    expect(tester.widget<SwitchListTile>(switchTile).value, isFalse);
    expect(SettingsRepository(prefs).loadDynamicColor(), isFalse);

    await tester.tap(switchTile);
    await tester.pumpAndSettle();

    expect(tester.widget<SwitchListTile>(switchTile).value, isTrue);
    expect(SettingsRepository(prefs).loadDynamicColor(), isTrue);

    // A fresh provider container reads the stored value back.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_wrap(prefs, const SettingsPage()));
    await tester.pumpAndSettle();
    await _openCategory(tester, '显示');

    expect(
      tester
          .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, '动态取色'))
          .value,
      isTrue,
    );
  });

  testWidgets('音量均衡 defaults to off and is persisted', (tester) async {
    final prefs = await _freshPrefs();
    _effects = _FakeEffects();
    await tester.pumpWidget(_wrap(prefs, const SettingsPage()));
    await tester.pumpAndSettle();
    await _openCategory(tester, '播放');

    final switchTile = find.widgetWithText(SwitchListTile, '音量均衡');
    expect(tester.widget<SwitchListTile>(switchTile).value, isFalse);
    expect(SettingsRepository(prefs).loadVolumeLeveling(), isFalse);

    await tester.tap(switchTile);
    await tester.pumpAndSettle();

    expect(tester.widget<SwitchListTile>(switchTile).value, isTrue);
    expect(SettingsRepository(prefs).loadVolumeLeveling(), isTrue);
    expect(_effects.volumeLevelingEnabled, isTrue);

    // A fresh provider container reads the stored value back.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_wrap(prefs, const SettingsPage()));
    await tester.pumpAndSettle();
    await _openCategory(tester, '播放');

    expect(
      tester
          .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, '音量均衡'))
          .value,
      isTrue,
    );
  });

  testWidgets('the download folder is persisted', (tester) async {
    final prefs = await _freshPrefs();
    await tester.pumpWidget(_wrap(prefs, const SettingsPage()));
    await tester.pumpAndSettle();
    await _openCategory(tester, '下载与缓存');

    expect(find.text('下载路径'), findsOneWidget);
    expect(find.text(StoragePaths.defaultMusicDirectory), findsOneWidget);

    await SettingsRepository(prefs).setDownloadDirectory('/sdcard/Download');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_wrap(prefs, const SettingsPage()));
    await tester.pumpAndSettle();
    await _openCategory(tester, '下载与缓存');

    expect(find.text('/sdcard/Download'), findsOneWidget);
  });

  testWidgets('the cache limit is shown from the stored preference', (
    tester,
  ) async {
    final prefs = await _freshPrefs();
    await SettingsRepository(prefs).setAudioCacheLimitMb(512);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioEffectsProvider.overrideWithValue(_effects),
          audioCacheProvider.overrideWithValue(_FakeCache(prefs, 0)),
        ],
        child: const MaterialApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    await _openCategory(tester, '下载与缓存');

    expect(find.text('最大缓存大小'), findsOneWidget);
    expect(find.text('512 MB'), findsOneWidget);
  });

  testWidgets('clearing the cache empties its usage', (tester) async {
    final prefs = await _freshPrefs();
    final cache = _FakeCache(prefs, 1024);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          audioEffectsProvider.overrideWithValue(_effects),
          audioCacheProvider.overrideWithValue(cache),
        ],
        child: const MaterialApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    await _openCategory(tester, '下载与缓存');

    expect(find.text('1.0 KB'), findsOneWidget);

    await tester.tap(find.text('清除'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '清除'));
    await tester.pumpAndSettle();

    expect(cache.cleared, isTrue);
    expect(find.text('0 B'), findsOneWidget);
    expect(find.text('缓存已清除'), findsOneWidget);
  });

  testWidgets('the theme dropdown defaults to the system and is persisted', (
    tester,
  ) async {
    final prefs = await _freshPrefs();
    await tester.pumpWidget(_wrap(prefs, const SettingsPage()));
    await tester.pumpAndSettle();
    await _openCategory(tester, '显示');

    expect(_themeDropdownValue(tester), AppThemeMode.system);

    await tester.tap(find.byType(DropdownButton<AppThemeMode>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppThemeMode.dark.label).last);
    await tester.pumpAndSettle();

    expect(_themeDropdownValue(tester), AppThemeMode.dark);
    expect(SettingsRepository(prefs).loadThemeMode(), AppThemeMode.dark);
    expect(AppTheme.modeOf(AppThemeMode.dark), ThemeMode.dark);

    // A fresh provider container reads the stored value back.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_wrap(prefs, const SettingsPage()));
    await tester.pumpAndSettle();
    await _openCategory(tester, '显示');

    expect(_themeDropdownValue(tester), AppThemeMode.dark);
  });

  testWidgets('我的 leads to the settings page and on to 关于', (tester) async {
    final prefs = await _freshPrefs();
    await tester.pumpWidget(_wrap(prefs, const ProfilePage()));
    await tester.pumpAndSettle();

    // Settings now lives behind the top-right icon button.
    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.text('播放'), findsOneWidget);
    expect(find.text('显示'), findsOneWidget);
    expect(find.text('下载与缓存'), findsOneWidget);
    expect(find.text('隐私'), findsOneWidget);

    await _openCategory(tester, '关于');

    expect(find.byType(AboutPage), findsOneWidget);
  });

  testWidgets('隐私 switches default to on and are persisted', (tester) async {
    final prefs = await _freshPrefs();
    await tester.pumpWidget(_wrap(prefs, const SettingsPage()));
    await tester.pumpAndSettle();
    await _openCategory(tester, '隐私');

    expect(find.text('本地'), findsOneWidget);
    expect(find.text('网易云音乐'), findsOneWidget);
    expect(find.text('哔哩哔哩'), findsNothing);
    expect(find.byType(SwitchListTile), findsNWidgets(4));

    final searchHistoryTile = find.widgetWithText(SwitchListTile, '记录搜索历史');
    expect(tester.widget<SwitchListTile>(searchHistoryTile).value, isTrue);
    await tester.tap(searchHistoryTile);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(searchHistoryTile).value, isFalse);
    expect(SettingsRepository(prefs).loadRecordSearchHistory(), isFalse);

    final neteaseSearchAccountTile = find
        .widgetWithText(SwitchListTile, '搜索时携带账号信息')
        .last;
    await tester.ensureVisible(neteaseSearchAccountTile);
    await tester.pumpAndSettle();
    await tester.tap(neteaseSearchAccountTile);
    await tester.pumpAndSettle();
    expect(SettingsRepository(prefs).loadNeteaseSearchAccount(), isFalse);

    // A fresh provider container reads the stored values back.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_wrap(prefs, const SettingsPage()));
    await tester.pumpAndSettle();
    await _openCategory(tester, '隐私');

    expect(
      tester
          .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, '记录搜索历史'))
          .value,
      isFalse,
    );
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, '搜索时携带账号信息').last,
          )
          .value,
      isFalse,
    );
  });

  testWidgets('关于 lists the version, the developer and the repository', (
    tester,
  ) async {
    final prefs = await _freshPrefs();
    await tester.pumpWidget(_wrap(prefs, const AboutPage()));
    await tester.pumpAndSettle();

    expect(find.text('版本 1.4.2'), findsOneWidget);
    expect(find.text('开发者'), findsOneWidget);
    expect(find.text(AboutPage.developerName), findsOneWidget);
    expect(find.text('开源仓库'), findsOneWidget);
    expect(
      find.text('https://github.com/Thirhythm/flowingpod'),
      findsOneWidget,
    );
    // Both the developer and the repository open a browser.
    expect(find.byIcon(Icons.open_in_new_rounded), findsNWidgets(2));
  });

  testWidgets('settings search jumps straight to a lyric subpage', (
    tester,
  ) async {
    final prefs = await _freshPrefs();
    await tester.pumpWidget(_wrap(prefs, const SettingsPage()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '歌词偏移');
    await tester.pumpAndSettle();

    expect(find.text('播放 › 歌词显示与同步'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, '歌词偏移'));
    await tester.pumpAndSettle();

    expect(find.text('歌词字号'), findsOneWidget);
    expect(find.text('歌词偏移'), findsOneWidget);
    expect(find.text('显示翻译'), findsOneWidget);
  });

  testWidgets('theme seed defaults to brand blue and can be switched', (
    tester,
  ) async {
    final prefs = await _freshPrefs();
    await tester.pumpWidget(_wrap(prefs, const SettingsPage()));
    await tester.pumpAndSettle();
    expect(SettingsRepository(prefs).loadThemeSeed(), ThemeSeed.brand);

    await _openCategory(tester, '显示');
    expect(find.text('品牌蓝'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, '青绿'));
    await tester.pumpAndSettle();

    expect(SettingsRepository(prefs).loadThemeSeed(), ThemeSeed.teal);
  });

  testWidgets('还原所有设置 clears preferences but keeps login data', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'settings_auto_open_player_v1': true,
      'some_login_cookie': 'cookie-value',
      'lyric_font_scale_v1': 1.3,
    });
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(_wrap(prefs, const AboutPage()));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('还原所有设置'), 200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('还原所有设置'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, '还原设置'));
    await tester.pumpAndSettle();

    expect(SettingsRepository(prefs).loadAutoOpenPlayer(), isFalse);
    expect(prefs.getString('some_login_cookie'), 'cookie-value');
    expect(prefs.getDouble('lyric_font_scale_v1'), isNull);
    expect(find.text('所有设置已还原，登录状态已保留，请重启应用后使用'), findsOneWidget);
  });
}
